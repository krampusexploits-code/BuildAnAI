local K=Kestrel
local P=game.Players.LocalPlayer
function K.closeReach(target)
    local pos=target
    if typeof(target)=='Instance' then
        if target:IsA('Attachment') then pos=target.WorldPosition
        elseif target:IsA('BasePart') then pos=target.Position
        else pos=target:GetPivot().Position end
    end
    local destination=pos+Vector3.new(0,3,-1)
    if typeof(target)=='Instance' and target:IsA('Attachment') then
        local floorY=K.lot().Origin.Position.Y
        for _,floor in ipairs(K.lot().Building:GetDescendants()) do
            if floor:IsA('BasePart') and floor.CanCollide and floor.Name:lower():find('floor') then
                local localPos=floor.CFrame:PointToObjectSpace(pos)
                local top=floor.Position.Y+floor.Size.Y/2
                if math.abs(localPos.X)<=floor.Size.X/2 and math.abs(localPos.Z)<=floor.Size.Z/2 and top<=pos.Y+1 then floorY=math.max(floorY,top) end
            end
        end
        local host=K.hostOf and K.hostOf(target)
        local root=host and (host:IsA('BasePart') and host or host:FindFirstChild('Root') or host:IsA('Model') and host.PrimaryPart)
        local center=root and root.Position or target.Parent:IsA('BasePart') and target.Parent.Position
        local away=center and Vector3.new(pos.X-center.X,0,pos.Z-center.Z) or Vector3.zero
        if away.Magnitude<.05 then
            local look=target.WorldCFrame.LookVector
            away=Vector3.new(look.X,0,look.Z)
        end
        if away.Magnitude<.05 then away=Vector3.new(0,0,-1) end
        local offset=away.Unit*1.8
        destination=Vector3.new(pos.X+offset.X,math.max(floorY+3.3,pos.Y-2),pos.Z+offset.Z)
    end
    if K.positionAt then K.positionAt(CFrame.new(destination),.3)
    else P.Character:PivotTo(CFrame.new(destination)) task.wait(.3) end
end
local portOwnerLot
local buildingPortOwners={}
function K.portOwner(path)
    if type(path)~='string' then return nil end
    local first=path:match('^[^/]+')
    local lot=K.lot()
    if lot~=portOwnerLot then
        portOwnerLot=lot
        buildingPortOwners={}
        for _,v in ipairs(lot.Building:GetDescendants()) do
            if v:GetAttribute('HostKind') then buildingPortOwners[v.Name]=v end
            if K.cooperate then K.cooperate() end
        end
    end
    local host=buildingPortOwners[first]
    if host and not host:IsDescendantOf(lot) then host=nil buildingPortOwners[first]=nil end
    if not host then
        local added=lot.Building:FindFirstChild(first,true)
        if added and added:GetAttribute('HostKind') then host=added buildingPortOwners[first]=added end
    end
    if not host then host=K.find(first) end
    return host,path:match('[^/]+$')
end
function K.faultDestination(plug)
    local cable=K.find(plug:GetAttribute('Cable'))
    local opposite=cable and (plug:GetAttribute('End')=='A' and cable:FindFirstChild('EndB') or cable:FindFirstChild('EndA'))
    local otherHost,otherName=K.portOwner(opposite and opposite:GetAttribute('Port'))
    if not otherHost then return nil end
    local otherPort=otherHost:FindFirstChild('Port_'..otherName,true)
    if not otherPort then return nil end
    local wanted=otherPort:GetAttribute('PortRole')=='Source' and 'Sink' or 'Source'
    local best,bestScore
    for _,port in ipairs(K.lot():GetDescendants()) do
        if port:IsA('Attachment') and port:GetAttribute('PortRole')==wanted and port:GetAttribute('PortType')==plug:GetAttribute('PortType') then
            local host=K.hostOf(port)
            if host and host~=otherHost then
                local eligible=true
                if otherHost:GetAttribute('HostKind')=='Rack' and plug:GetAttribute('PortType')=='Net' then
                    eligible=host:GetAttribute('HostKind')=='Machine' and host:GetAttribute('On')==otherHost:GetAttribute('Uid')
                elseif otherHost:GetAttribute('HostKind')=='Machine' and wanted=='Source' then
                    local rack=otherHost:GetAttribute('On')
                    if rack and host:GetAttribute('HostKind')=='Rack' then eligible=host:GetAttribute('Uid')==rack end
                end
                local distance=(port.WorldPosition-otherPort.WorldPosition).Magnitude
                if distance+1>(cable:GetAttribute('Length') or 0) then eligible=false end
                local existing=K.find(port:GetAttribute('Plugged'))
                local exchange=false
                if existing and wanted=='Sink' and eligible then
                    local c=K.find(existing:GetAttribute('Cable'))
                    local e=c and (existing:GetAttribute('End')=='A' and c:FindFirstChild('EndB') or c:FindFirstChild('EndA'))
                    local source=K.portOwner(e and e:GetAttribute('Port'))
                    exchange=source==otherHost and c~=cable
                end
                if eligible and (not existing or exchange) then
                    local serial=existing and tonumber((existing:GetAttribute('Cable') or ''):match('%d+')) or 0
                    local score=existing and (1000000-serial) or distance
                    if not bestScore or score<bestScore then bestScore=score best={host=host,port=port,exchange=exchange and existing or nil} end
                end
            end
        end
    end
    return best
end
function K.repairCord(plug)
    local target=K.faultDestination(plug)
    if not target then K.note('Fault has no compatible destination',false,plug:GetAttribute('Uid')) return false end
    local uid=plug:GetAttribute('Uid')
    for _,v in ipairs(K.lot():GetDescendants()) do
        if v:GetAttribute('State')=='Held' and v:GetAttribute('Holder')==P.UserId and v~=plug then return false end
    end
    local rest=plug:GetAttribute('Rest') or CFrame.new(plug:GetPivot().Position)
    if plug:GetAttribute('State')~='Held' then
        K.closeReach(plug)
        local ok,code=K.call('PowerIntent','Take',uid)
        if not ok then error('Fault pickup: '..tostring(code)) end
    end
    K.recovery={kind='cord',uid=uid,host=target.host:GetAttribute('Uid'),port=target.port.Name}
    local replaced,sourceEnd,sourceHost,sourceName
    if target.exchange then
        replaced=target.exchange
        local c=K.find(replaced:GetAttribute('Cable'))
        sourceEnd=replaced:GetAttribute('End')=='A' and c:FindFirstChild('EndB') or c:FindFirstChild('EndA')
        sourceHost,sourceName=K.portOwner(sourceEnd:GetAttribute('Port'))
        for _,e in ipairs({replaced,sourceEnd}) do
            if e:GetAttribute('Port') then
                K.closeReach(e)
                local ok,code=K.call('PowerIntent','Unplug',e:GetAttribute('Uid'))
                if not ok then error('Detach alternate repair cord: '..tostring(code)) end
            end
        end
    end
    K.closeReach(target.port)
    local ok,code=K.call('PowerIntent','Plug',uid,target.host,target.port.Name:sub(6))
    if not ok then
        K.closeReach(rest.Position)
        local dropped=K.call('PowerIntent','PutDown',uid,rest)
        if dropped and replaced and sourceHost then
            K.closeReach(sourceEnd)
            local taken=K.call('PowerIntent','Take',sourceEnd:GetAttribute('Uid'))
            if taken then
                K.closeReach(sourceHost)
                local restored=K.call('PowerIntent','Plug',sourceEnd:GetAttribute('Uid'),sourceHost,sourceName)
                if restored then K.closeReach(target.port) K.call('PowerIntent','Plug',replaced:GetAttribute('Uid'),target.host,target.port.Name:sub(6)) end
            end
        end
        error('Fault reconnection rejected: '..tostring(code)..'; previous cable restoration attempted')
    end
    task.wait(1)
    if plug:GetAttribute('Glitch')==true then error('Cord connected, but server has not cleared its fault') end
    K.recovery=nil
    K.note('Loose cord repaired and verified',true,uid)
    return true
end
function K.fixGlitch()
    if K.maintainPower and not K.maintainPower() then return false end
    for _,v in ipairs(K.lot():GetDescendants()) do
        if v:GetAttribute('Glitch')==true and v:GetAttribute('Kind')=='Plug' then K.repairCord(v) end
    end
    if P:GetAttribute('Glitch')=='PowerBlip' then
        local circuit=tonumber(P:GetAttribute('GlitchTarget'))
        local panel=K.lot().Building:FindFirstChild('Panel')
        if circuit and panel then
            local pos=panel:GetPivot().Position
            P.Character:PivotTo(CFrame.new(pos.X,3.3,pos.Z+2))
            task.wait(.3)
            local ok,code=K.call('BreakerIntent',circuit,true)
            K.note('Reset breaker',ok,code)
        end
    end
end
function K.upgradeStatus()
    local nextTier=require(game.ReplicatedStorage.Shared.Core.Moving).Next(K.tier())
    local price=nextTier and require(game.ReplicatedStorage.Shared.Core.Moving).Price(nextTier)
    if not price then return nil end
    local cash=K.data().Economy.Cash
    local net=(P:GetAttribute('IncomePerMin') or 0)-(P:GetAttribute('BillPerMin') or 0)-(P:GetAttribute('StaffWage') or 0)
    local gap=math.max(0,price+1000000-cash)
    K.upgradeGate={currentHardware=K.preferred and K.preferred.id,nextBase=nextTier,basePrice=price,cash=cash,shortfall=gap,netPerMinute=net,etaMinutes=net>0 and gap/net or nil}
    return string.format('Hardware capped here. %s: $%.1fm / $%.0fm%s',nextTier,cash/1000000,price/1000000,net>0 and string.format(' (~%.0f min)',gap/net) or '')
end
local previousStep=K.step
function K.step()
    local result=previousStep()
    if not K.lastError and K.tier()=='SmallWarehouse' then
        local plan=K.plan()
        if plan.freeSlots==0 and plan.freeBays==0 then K.stage=K.upgradeStatus() or K.stage end
    end
    return result
end
return 'Physical fault repair and visible upgrade gates installed'
