local K=Kestrel
K.retired=K.retired or {}
K.sales=K.sales or {}
local Economy=require(game.ReplicatedStorage.Shared.Core.Economy)
function K.detach(host)
    local ends={}
    for _,port in ipairs(host:GetDescendants()) do
        local uid=port:GetAttribute('Plugged')
        if uid then
            ends[port.Name:sub(6)]=uid
            local plug=K.find(uid)
            if plug then
                K.near(plug)
                local ok,code=K.call('PowerIntent','Unplug',uid)
                if not ok then error('Detach: '..tostring(code)) end
            end
        end
    end
    return ends
end
function K.sellMachine(node,reason)
    local uid=node:GetAttribute('Uid')
    if node:GetAttribute('SellLock') then return false,'Locked' end
    if node:GetAttribute('Running') then
        K.near(node)
        local ok,code=K.call('PartIntent','Power',uid)
        if not ok then return false,code end
    end
    K.detach(node)
    K.near(node)
    local ok,amount=K.call('ShopIntent','Sell',uid)
    K.note('Sell '..uid..': '..reason,ok,amount)
    if ok then
        if K.find(uid) then error('Sale acknowledged but machine still exists') end
        table.insert(K.sales,{uid=uid,amount=amount,reason=reason,time=os.time()})
    end
    return ok,amount
end
function K.retireLegacy()
    local onlineTF=0
    for _,n in ipairs(K.nodes()) do if n:GetAttribute('Running') then onlineTF+=n:GetAttribute('ComputeTF') or 0 end end
    if onlineTF<=0 or not K.preferred then return end
    for _,node in ipairs(K.lot().Objects:GetChildren()) do
        local row=K.machine.Part(node:GetAttribute('PartId'))
        if row and row.Kind=='Case' and row.Form~='Server' and not node:GetAttribute('SellLock') then
            local summary=K.summary(node)
            if onlineTF>=summary.Compute*10 and K.preferred.summary.Compute>=summary.Compute*2 then
                local ok,code=K.sellMachine(node,'obsolete desktop; replacement fleet online')
                if not ok then error('Retire desktop: '..tostring(code)) end
            end
        end
    end
end
function K.storageSpot(model)
    local root=model:FindFirstChild('Root')
    if not root then error('No root for temporary storage') end
    local params=OverlapParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={model,game.Players.LocalPlayer.Character}
    local floors={}
    for _,part in ipairs(K.lot().Building:GetDescendants()) do
        if part:IsA('BasePart') and part.CanCollide and part.Name:lower():find('floor') and part.Size.X>10 and part.Size.Z>10 and part.Size.Y<2 then table.insert(floors,part) end
    end
    for _,floor in ipairs(floors) do
        local stepX=math.max(root.Size.X+1,4)
        local stepZ=math.max(root.Size.Z+1,4)
        for x=-floor.Size.X/2+stepX,floor.Size.X/2-stepX,stepX do
            for z=-floor.Size.Z/2+stepZ,floor.Size.Z/2-stepZ,stepZ do
                if K.cooperate then K.cooperate() end
                local cf=floor.CFrame*CFrame.new(x,floor.Size.Y/2+root.Size.Y/2+.03,z)
                local clear=true
                for _,part in ipairs(workspace:GetPartBoundsInBox(cf,root.Size*.98,params)) do
                    if part.CanCollide or part.Name=='Root' and part.Parent:GetAttribute('Kind') then clear=false break end
                end
                if clear then
                    local avatar=CFrame.new(cf.Position+Vector3.new(0,3,-1))
                    for _,part in ipairs(workspace:GetPartBoundsInBox(avatar,Vector3.new(2.5,5,2.5),params)) do
                        if part.CanCollide then clear=false break end
                    end
                end
                if clear then return cf end
            end
        end
    end
    error('No clear temporary storage position')
end
function K.park(node)
    local uid=node:GetAttribute('Uid')
    if node:GetAttribute('Running') then K.near(node) K.call('PartIntent','Power',uid) end
    local ends=K.detach(node)
    local cf=K.storageSpot(node)
    K.near(node)
    local ok,code=true,nil
    if node:GetAttribute('State')~='Held' or node:GetAttribute('Holder')~=game.Players.LocalPlayer.UserId then ok,code=K.call('PartIntent','Take',uid) end
    if not ok then error('Park take: '..tostring(code)) end
    K.approachPlacement(node,cf)
    ok,code=K.call('PartIntent','PutDown',uid,cf)
    if not ok then error('Park placement: '..tostring(code)) end
    K.retired[uid]=true
    return ends
end
function K.slotReplacement(old,newNode,sellAfter)
    local rack=K.find(old:GetAttribute('On'))
    local rail=old:GetAttribute('Rail')
    if not rack or not rail then return false,'Not racked' end
    local oldTF=K.summary(old).Compute
    local newTF=K.summary(newNode).Compute
    if newTF<oldTF then return false,'Compute regression' end
    local replacement={old={old:GetAttribute('Uid')},new=newNode:GetAttribute('Uid'),rack=rack:GetAttribute('Uid'),rail=rail,stage='Park old node'}
    K.recovery=replacement
    local ends=K.park(old)
    replacement.stage='Mount replacement'
    K.near(newNode)
    local ok,code=K.call('PartIntent','Take',newNode:GetAttribute('Uid'))
    if not ok then error('Replacement take: '..tostring(code)) end
    K.approachRack(newNode,rack,rail)
    ok,code=K.call('PartIntent','Rack',newNode:GetAttribute('Uid'),rack:GetAttribute('Uid'),rail)
    if not ok then error('Replacement mount: '..tostring(code)) end
    for name,eid in pairs(ends) do
        local sink=newNode:FindFirstChild('Port_'..name,true)
        local plug=K.find(eid)
        if sink and plug and sink:GetAttribute('PortType')==plug:GetAttribute('PortType') then
            K.near(plug)
            ok,code=K.call('PowerIntent','Take',eid)
            if not ok then error('Replacement cable take: '..tostring(code)) end
            K.near(sink.WorldPosition)
            ok,code=K.call('PowerIntent','Plug',eid,newNode,name)
            if not ok then error('Replacement cable: '..tostring(code)) end
        elseif plug then
            local cable=K.find(plug:GetAttribute('Cable'))
            local opposite=cable and (plug:GetAttribute('End')=='A' and cable:FindFirstChild('EndB') or cable:FindFirstChild('EndA'))
            if opposite and opposite:GetAttribute('Port') then K.near(opposite) K.call('PowerIntent','Unplug',opposite:GetAttribute('Uid')) end
        end
    end
    replacement.stage='Validate replacement boot'
    K.generalFeeds()
    task.wait(1.2)
    if not newNode:GetAttribute('Running') or (newNode:GetAttribute('ComputeTF') or 0)<oldTF then
        error('Replacement did not reach old compute; old hardware retained')
    end
    if sellAfter then
        local sold,price=K.sellMachine(old,'upgraded in the same rack slot')
        if not sold then error('Old node retained: '..tostring(price)) end
    end
    K.recovery=nil
    K.note('Replacement slot '..rack:GetAttribute('Bay')..'/'..rail,true,newTF-oldTF)
    return true,{rack=rack:GetAttribute('Uid'),rail=rail,oldTF=oldTF,newTF=newTF,oldRetained=not sellAfter}
end
function K.replacementPlan()
    local profile=K.preferred
    if not profile then return nil end
    local best
    for _,old in ipairs(K.nodes()) do
        if old:GetAttribute('Rail') and not old:GetAttribute('SellLock') then
            local summary=K.summary(old)
            local rack=K.find(old:GetAttribute('On'))
            if rack and profile.summary.Compute>summary.Compute*1.25 then
                local value=0
                local function price(part)
                    value+=Economy.SellPrice(part.Id) or 0
                    for _,child in pairs(part.Sockets or {}) do price(child) end
                end
                price(K.tree(old))
                local gain=profile.summary.Compute-summary.Compute
                local cost=math.max(profile.price-value,1)
                local delta=profile.summary.Draw-summary.Draw
                local plan=K.plan()
                local compatible=rack:GetAttribute('PartId')==profile.rackId
                local fits=plan.powerLoad+delta<plan.powerCapacity*.9 and plan.heat+delta<plan.cooling*.9
                local score=gain/cost
                if fits and compatible and (not best or score>best.score) then best={old=old,score=score,estimatedTradeIn=value,computeGain=gain,powerDelta=delta,rack=rack,rail=old:GetAttribute('Rail')} end
            end
        end
    end
    K.lastReplacement=best and {old=best.old:GetAttribute('Uid'),target=profile.id,gain=best.computeGain,estimatedTradeIn=best.estimatedTradeIn,powerDelta=best.powerDelta} or nil
    return best
end
function K.replaceObsolete()
    if K.recovery then return false end
    local profile=K.preferred
    if not profile then return false end
    for _,rack in ipairs(K.racks()) do
        if rack:GetAttribute('PartId')==profile.rackId and rack:GetAttribute('Bolted') then
            local used=0
            for _,node in ipairs(K.nodes()) do if node:GetAttribute('On')==rack:GetAttribute('Uid') and node:GetAttribute('Rail') then used+=1 end end
            local row=K.catalog[profile.rackId]
            if used<(row and row.Row and row.Row.Rails or 4) then return false end
        end
    end
    local choice=K.replacementPlan()
    if not choice then return false end
    local ready
    for _,node in ipairs(K.nodes()) do
        if node:GetAttribute('PartId')==profile.caseId and not node:GetAttribute('Rail') then
            local complete=true
            for _,part in ipairs(profile.bom) do if not K.hasPath(node,part.path) then complete=false break end end
            if complete then ready=node break end
        end
    end
    if not ready then
        if K.allowed(profile.unlock,false) then K.buy(profile.id,1,100000) else K.prototype(profile) end
        return false
    end
    return K.slotReplacement(choice.old,ready,true)
end
function K.detachBoth(host)
    local ends=K.detach(host)
    for _,uid in pairs(ends) do
        local plug=K.find(uid)
        local cable=plug and K.find(plug:GetAttribute('Cable'))
        local other=cable and (plug:GetAttribute('End')=='A' and cable:FindFirstChild('EndB') or cable:FindFirstChild('EndA'))
        if other and other:GetAttribute('Port') then
            K.near(other)
            local ok,code=K.call('PowerIntent','Unplug',other:GetAttribute('Uid'))
            if not ok then error('Detach obsolete feed: '..tostring(code)) end
        end
    end
end
function K.cableStock(id)
    for _,box in ipairs(K.lot().Objects:GetChildren()) do if box:GetAttribute('Contains')==id and (box:GetAttribute('Count') or 0)>0 then return true end end
    for _,c in ipairs(K.lot().Cables:GetChildren()) do
        if c:GetAttribute('CableId')==id and not c:GetAttribute('Fixed') then
            local a,b=c:FindFirstChild('EndA'),c:FindFirstChild('EndB')
            if a and b and not a:GetAttribute('Port') and not b:GetAttribute('Port') then return true end
        end
    end
    return false
end
local function resumeRackReplacement()
    local rec=K.recovery
    if not rec or rec.kind~='rack' then return false end
    if K.maintainPower and not K.maintainPower() then return false end
    local rack=K.find(rec.newRack)
    local node=K.find(rec.newNode)
    if not rack or not node then error('Reserved replacement hardware missing; old assets retained') end
    if rack:GetAttribute('Bay')~=rec.bay or node:GetAttribute('On')~=rec.newRack then
        local oldRack=K.find(rec.oldRack)
        local known={}
        for _,entry in ipairs(rec.oldNodes) do known[entry.uid]=true end
        for _,old in ipairs(K.nodes()) do
            if old:GetAttribute('On')==rec.oldRack and not known[old:GetAttribute('Uid')] then
                table.insert(rec.oldNodes,{uid=old:GetAttribute('Uid'),rail=old:GetAttribute('Rail')})
            end
        end
        rec.stage='Parking original rack hardware'
        for _,entry in ipairs(rec.oldNodes) do
            local old=K.find(entry.uid)
            if old and not K.retired[entry.uid] then K.park(old) end
        end
        if oldRack and not K.retired[rec.oldRack] then K.detachBoth(oldRack) K.park(oldRack) end
        if rack:GetAttribute('Bay')~=rec.bay then
            local bays=K.lot().Building:FindFirstChild('RackBays')
            local bay
            if bays then for _,part in ipairs(bays:GetChildren()) do if part:GetAttribute('Bay')==rec.bay then bay=part break end end end
            if not bay or not bay:GetAttribute('Live') then error('Reserved bay is not available') end
            local localPos=K.lot().Origin.CFrame:PointToObjectSpace(bay.Position)
            local f=require(game.ReplicatedStorage.Shared.Core.Rack).BayFrame({Row=bay:GetAttribute('Row'),X=localPos.X,Z=localPos.Z,Back=bay:GetAttribute('Back')})
            if not f then error('Reserved bay frame unavailable') end
            local cf=K.lot().Origin.CFrame*CFrame.new(f.X,localPos.Y-bay.Size.Y/2+rack.Root.Size.Y/2,f.Z)*CFrame.Angles(0,math.rad(f.Yaw),0)
            if rack:GetAttribute('State')~='Held' then
                K.near(rack)
                local ok,code=K.call('PartIntent','Take',rec.newRack)
                if not ok then error('Reserved rack pickup: '..tostring(code)) end
            end
            K.approachPlacement(rack,cf)
            local ok,code=K.call('PartIntent','PutDown',rec.newRack,cf)
            if not ok then error('Reserved rack placement: '..tostring(code)) end
        end
        if node:GetAttribute('On')~=rec.newRack then
            if node:GetAttribute('State')~='Held' then
                K.near(node)
                local ok,code=K.call('PartIntent','Take',rec.newNode)
                if not ok then error('Reserved node pickup: '..tostring(code)) end
            end
            K.approachRack(node,rack,1)
            local ok,code=K.call('PartIntent','Rack',rec.newNode,rec.newRack,1)
            if not ok then error('Reserved node mount: '..tostring(code)) end
        end
    end
    K.openBoxes()
    local fed=true
    local types={}
    for _,port in ipairs(K.ports(rack,'Sink')) do if K.portConnected(port) then types[port:GetAttribute('PortType')]=true end end
    for _,port in ipairs(K.ports(rack,'Sink')) do
        local kind=port:GetAttribute('PortType')
        if not types[kind] and K.connectPort(rack,port,nil) then types[kind]=true end
    end
    for _,port in ipairs(K.ports(rack,'Sink')) do if not types[port:GetAttribute('PortType')] then fed=false end end
    for _,port in ipairs(K.ports(node,'Sink')) do if not K.connectPort(node,port,rack) then fed=false end end
    if not fed or not rack:GetAttribute('PduLive') or not rack:GetAttribute('Uplinked') or K.summary(node).Liquid and not rack:GetAttribute('CoolantLive') then
        rec.stage='Waiting for replacement feeds or delivery'
        K.stage=rec.stage
        return false
    end
    if not node:GetAttribute('Running') then
        K.near(node)
        local ok,code=K.call('PartIntent','Power',node:GetAttribute('Uid'))
        K.note('Boot reserved rack replacement',ok,code)
        if not ok then rec.stage='Waiting for replacement boot: '..tostring(code) K.stage=rec.stage return false end
    end
    task.wait(1.2)
    if not node:GetAttribute('Running') or (node:GetAttribute('ComputeTF') or 0)<rec.minCompute then
        rec.stage='Waiting for verified replacement compute'
        K.stage=rec.stage
        return false
    end
    rec.stage='Selling verified obsolete rack hardware'
    for _,entry in ipairs(rec.oldNodes) do
        local old=K.find(entry.uid)
        if old then
            local sold,why=K.sellMachine(old,'rack type replaced in the same bay')
            if not sold then error('Old rack node retained: '..tostring(why)) end
        end
    end
    local oldRack=K.find(rec.oldRack)
    if oldRack then
        local sold,why=K.sellMachine(oldRack,'compatible upgraded rack occupies the same bay')
        if not sold then error('Old rack retained: '..tostring(why)) end
    end
    local bay=rec.bay
    local caseId=node:GetAttribute('PartId')
    K.recovery=nil
    K.reservedNodeUid=nil
    K.reservedRackUid=nil
    K.note('Rack upgrade '..bay,true,caseId)
    return true
end
function K.resumeRackReplacement()
    local ok,result=pcall(resumeRackReplacement)
    if ok then K.lastRecoveryError=nil return result end
    local message=tostring(result)
    if K.recovery and (message:find('TooFar',1,true) or message:find('Covered',1,true) or message:find('HandsFull',1,true) or message:find('Shut',1,true)) then
        K.lastRecoveryError=message
        K.recovery.stage='Retrying interrupted rack action: '..message
        K.stage=K.recovery.stage
        K.note('Controller error',false,message)
        return false
    end
    error(message,0)
end
function K.replaceRackType()
    if K.recovery then
        if K.recovery.kind=='rack' then return K.resumeRackReplacement() end
        return false
    end
    local profile=K.preferred
    local bays=K.lot().Building:FindFirstChild('RackBays')
    if not profile or not bays then return false end
    local candidate
    for _,rack in ipairs(K.racks()) do
        if rack:GetAttribute('Bolted') and rack:GetAttribute('PartId')~=profile.rackId and not rack:GetAttribute('SellLock') then
            local nodes,compute,draw={},0,0
            for _,node in ipairs(K.nodes()) do
                if node:GetAttribute('On')==rack:GetAttribute('Uid') and node:GetAttribute('Rail') then
                    local summary=K.summary(node)
                    table.insert(nodes,{node=node,rail=node:GetAttribute('Rail')})
                    compute+=summary.Compute
                    draw+=summary.Draw
                end
            end
            if profile.summary.Compute>=compute*1.25 and (not candidate or compute<candidate.compute) then candidate={rack=rack,nodes=nodes,compute=compute,draw=draw,bay=rack:GetAttribute('Bay')} end
        end
    end
    if not candidate then return false end
    local plan=K.plan()
    local delta=profile.summary.Draw-candidate.draw
    if plan.powerLoad+delta>plan.powerCapacity*.9 or plan.heat+delta>plan.cooling*.9 then return false end
    K.openBoxes()
    K.prototype(profile)
    local ready
    for _,node in ipairs(K.nodes()) do
        if node:GetAttribute('PartId')==profile.caseId and not node:GetAttribute('Rail') then
            local complete=true
            for _,part in ipairs(profile.bom) do if not K.hasPath(node,part.path) then complete=false break end end
            if complete then ready=node break end
        end
    end
    if not ready then
        if K.allowed(profile.unlock,false) then K.buy(profile.id,1,100000) end
        return false
    end
    K.reservedNodeUid=ready:GetAttribute('Uid')
    local newRack
    for _,rack in ipairs(K.racks()) do if rack:GetAttribute('PartId')==profile.rackId and not rack:GetAttribute('Bolted') then newRack=rack break end end
    if not newRack then K.buy(profile.rackId,1,100000) return false end
    K.reservedRackUid=newRack:GetAttribute('Uid')
    if not K.unstackDelivery(ready) or not K.unstackDelivery(newRack) then return false end
    local bay
    for _,part in ipairs(bays:GetChildren()) do if part:GetAttribute('Bay')==candidate.bay then bay=part break end end
    if not bay or not bay:GetAttribute('Live') then return false end
    local localPos=K.lot().Origin.CFrame:PointToObjectSpace(bay.Position)
    local f=require(game.ReplicatedStorage.Shared.Core.Rack).BayFrame({Row=bay:GetAttribute('Row'),X=localPos.X,Z=localPos.Z,Back=bay:GetAttribute('Back')})
    if not f then return false end
    local cf=K.lot().Origin.CFrame*CFrame.new(f.X,localPos.Y-bay.Size.Y/2+newRack.Root.Size.Y/2,f.Z)*CFrame.Angles(0,math.rad(f.Yaw),0)
    local prepared=true
    for _,sink in ipairs(K.ports(newRack,'Sink')) do
        local kind=sink:GetAttribute('PortType')
        local position=cf:PointToWorldSpace(newRack:GetPivot():PointToObjectSpace(sink.WorldPosition))
        local possible
        for _,source in ipairs(K.lot().Building:GetDescendants()) do
            if source:IsA('Attachment') and source:GetAttribute('PortType')==kind and source:GetAttribute('PortRole')=='Source' then
                local host=K.hostOf(source)
                local upgrade=host and host:GetAttribute('Upgrade')
                local installed=not upgrade or (','..(game.Players.LocalPlayer:GetAttribute('ContractorOwned') or '')..','):find(','..upgrade..',',1,true)
                if host and host:GetAttribute('HostKind')~='Rack' and installed and host:GetAttribute('Live')~=false and host:GetAttribute('LoopLive')~=false then
                    local id=K.cableFor(kind,(source.WorldPosition-position).Magnitude)
                    if id then possible=id break end
                end
            end
        end
        if not possible then return false end
        if not K.cableStock(possible) then K.buy(possible,4,50000) prepared=false end
    end
    for _,sink in ipairs(K.ports(ready,'Sink')) do
        local id=K.cableFor(sink:GetAttribute('PortType'),2)
        if not id then return false end
        if not K.cableStock(id) then K.buy(id,4,50000) prepared=false end
    end
    if not prepared then return false end
    K.recovery={kind='rack',stage='Replace rack type',oldRack=candidate.rack:GetAttribute('Uid'),newRack=newRack:GetAttribute('Uid'),newNode=ready:GetAttribute('Uid'),minCompute=candidate.compute,oldNodes={},bay=candidate.bay}
    for _,entry in ipairs(candidate.nodes) do table.insert(K.recovery.oldNodes,{uid=entry.node:GetAttribute('Uid'),rail=entry.rail}) end
    return K.resumeRackReplacement()
end
local oldNodes=K.nodes
function K.nodes()
    local out={}
    for _,node in ipairs(oldNodes()) do if not K.retired[node:GetAttribute('Uid')] then table.insert(out,node) end end
    return out
end
local oldRacks=K.racks
function K.racks()
    local out={}
    for _,rack in ipairs(oldRacks()) do if not K.retired[rack:GetAttribute('Uid')] then table.insert(out,rack) end end
    return out
end
local previousStep=K.step
function K.step()
    K.retireLegacy()
    if K.tier()~='SmallWarehouse' and K.infrastructureReady(K.preferred) then
        if not K.replaceObsolete() then K.replaceRackType() end
    end
    return previousStep()
end
return 'Obsolete desktop sales and compatible slot replacements installed'
