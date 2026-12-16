local K=Kestrel
local Players=game:GetService('Players')
local P=Players.LocalPlayer
K.catalog={}
for _,group in ipairs(require(game.ReplicatedStorage.Shared.Core.Economy).Catalogue()) do
    for _,item in ipairs(group.Items or {}) do K.catalog[item.Id]=item end
end
function K.data() return K.s.DataController.GetLocalData().Data end
function K.pending(id)
    local count=0
    for _,order in ipairs(K.data().Economy.Orders or {}) do if order.Id==id then count+=order.Count end end
    return count
end
function K.buy(id,count,reserve)
    if K.pending(id)>0 then return false end
    local item=K.catalog[id]
    if not item then return false end
    count=math.min(count,25,math.floor((K.data().Economy.Cash-(reserve or 100000))/item.Price))
    if count<1 then return false end
    local ok,code=K.call('ShopIntent','Buy',id,count)
    K.note('Buy '..count..' '..id,ok,code)
    return ok
end
function K.doors()
    local building=K.lot().Building
    for _,name in ipairs({'DockDoor','EntryDoor'}) do
        local door=building:FindFirstChild(name)
        if door and not door:GetAttribute('Open') then
            local p=door:GetPivot().Position
            P.Character:PivotTo(CFrame.new(p.X,3.3,p.Z+4))
            task.wait(.25)
            K.net:FindFirstChild('RE/DoorIntent'):FireServer(door)
            task.wait(.5)
        end
    end
end
function K.aircons()
    local out={}
    for _,v in ipairs(K.lot().Cables:GetChildren()) do if v:GetAttribute('Kind')=='RoomAC' then table.insert(out,v) end end
    return out
end
function K.ensureCooling(targetNodes)
    local pads=K.lot().Building:FindFirstChild('CoolingPads')
    if not pads then return false end
    local acs=K.aircons()
    local need=math.clamp(math.ceil((targetNodes*2200+6000-16000)/21000),1,3)
    local used={}
    for _,ac in ipairs(acs) do
        for i=1,4 do
            local pad=pads:FindFirstChild('Pad'..i)
            if pad then
                local delta=ac:GetPivot().Position-pad.WorldPosition
                if Vector2.new(delta.X,delta.Z).Magnitude<1 then used[i]=ac end
            end
        end
    end
    for _,ac in ipairs(acs) do
        if not ac:GetAttribute('Venting') then
            local slot
            for i=1,4 do if not used[i] or used[i]==ac then slot=i break end end
            if slot then
                local plug
                for _,v in ipairs(ac:GetDescendants()) do if v:GetAttribute('Kind')=='Plug' then plug=v break end end
                if not plug then return false end
                if plug:GetAttribute('Port') then
                    K.near(plug)
                    local ok,code=K.call('PowerIntent','Take',plug:GetAttribute('Uid'))
                    if not ok then error('AC unplug: '..tostring(code)) end
                    K.call('PowerIntent','PutDown',plug:GetAttribute('Uid'))
                end
                K.near(ac)
                local ok,code=K.call('PowerIntent','Take',ac:GetAttribute('Uid'))
                if not ok then error('AC take: '..tostring(code)) end
                local cf=pads['Pad'..slot].WorldCFrame*CFrame.Angles(0,math.pi,0)*CFrame.new(0,ac.Root.Size.Y/2,0)
                K.near(cf.Position)
                ok,code=K.call('PowerIntent','PutDown',ac:GetAttribute('Uid'),cf)
                if not ok then error('AC place: '..tostring(code)) end
                K.near(plug)
                K.call('PowerIntent','Take',plug:GetAttribute('Uid'))
                local outlet=K.lot().Building:FindFirstChild('AcPad'..slot,true)
                K.near(outlet)
                ok,code=K.call('PowerIntent','Plug',plug:GetAttribute('Uid'),outlet,'1')
                if not ok then error('AC plug: '..tostring(code)) end
                if not ac:GetAttribute('Switch') then K.near(ac) K.call('PowerIntent','Switch',ac:GetAttribute('Uid')) end
                used[slot]=ac
                task.wait(1.1)
            end
        elseif not ac:GetAttribute('Switch') then
            K.near(ac) K.call('PowerIntent','Switch',ac:GetAttribute('Uid'))
        end
    end
    if #acs<need then K.buy('RoomAC',need-#acs,50000) return false end
    local ready=0
    for _,ac in ipairs(acs) do if ac:GetAttribute('Venting') and ac:GetAttribute('Powered') and ac:GetAttribute('Switch') then ready+=1 end end
    return ready>=need
end
function K.contractors()
    if K.data().Premises.Tier~='SmallWarehouse' then return end
    if P:GetAttribute('ContractorJob') and P:GetAttribute('ContractorJob')~='' then return end
    local owned=','..(P:GetAttribute('ContractorOwned') or '')..','
    for _,id in ipairs({'Main144','DropB1','DropB2','DropB3','DropB4'}) do
        if not owned:find(','..id..',',1,true) then
            local price=require(game.ReplicatedStorage.Balancing.Core.Contractor).Jobs[id].Price
            if K.data().Economy.Cash>=price+100000 then
                local ok,code=K.call('ContractorIntent','Order',id)
                K.note('Contractor '..id,ok,code)
            end
            break
        end
    end
end
function K.racks()
    local out={}
    for _,v in ipairs(K.lot().Objects:GetChildren()) do if v:GetAttribute('PartId')=='RackR4' then table.insert(out,v) end end
    return out
end
function K.placeRacks()
    local rackCore=require(game.ReplicatedStorage.Shared.Core.Rack)
    local bays=K.lot().Building:FindFirstChild('RackBays')
    if not bays then return end
    local used={}
    for _,rack in ipairs(K.racks()) do if rack:GetAttribute('Bay') then used[rack:GetAttribute('Bay')]=true end end
    local free={}
    for _,bay in ipairs(bays:GetChildren()) do if bay:GetAttribute('Live') and not used[bay:GetAttribute('Bay')] then table.insert(free,bay) end end
    table.sort(free,function(a,b) return a.Name<b.Name end)
    for _,rack in ipairs(K.racks()) do
        if not rack:GetAttribute('Bolted') and #free>0 and rack:GetAttribute('Uid')~=K.reservedRackUid then
            if not K.unstackDelivery(rack) then continue end
            local bay=table.remove(free,1)
            local localPos=K.lot().Origin.CFrame:PointToObjectSpace(bay.Position)
            local frame=rackCore.BayFrame({Row=bay:GetAttribute('Row'),X=localPos.X,Z=localPos.Z,Back=bay:GetAttribute('Back')})
            if frame then
                local cf=K.lot().Origin.CFrame*CFrame.new(frame.X,localPos.Y-bay.Size.Y/2+rack.Root.Size.Y/2,frame.Z)*CFrame.Angles(0,math.rad(frame.Yaw),0)
                K.near(rack)
                local ok,code=K.call('PartIntent','Take',rack:GetAttribute('Uid'))
                if not ok then error('Rack take: '..tostring(code)) end
                K.approachPlacement(rack,cf)
                ok,code=K.call('PartIntent','PutDown',rack:GetAttribute('Uid'),cf)
                if not ok then error('Rack place: '..tostring(code)) end
            end
        end
    end
    local rackId=K.preferred and K.preferred.rackId or 'RackR4'
    if #free>0 and K.pending(rackId)==0 then K.buy(rackId,1,200000) end
end
function K.link(id,source,sourcePort,sink,sinkPort)
    local destination=sink:FindFirstChild('Port_'..sinkPort,true)
    local origin=source:FindFirstChild('Port_'..sourcePort,true)
    if not origin or not destination then return false end
    K.badLooseCables=K.badLooseCables or {}
    K.lastLink={id=id,source=source.Name,sourcePort=sourcePort,sink=sink.Name,sinkPort=sinkPort,time=os.time()}
    if destination and destination:GetAttribute('Plugged') then return true end
    for _,c in ipairs(K.lot().Cables:GetChildren()) do
        if c:GetAttribute('CableId')==id and not c:GetAttribute('Fixed') and not K.badLooseCables[c:GetAttribute('Uid')] then
            local a,b=c:FindFirstChild('EndA'),c:FindFirstChild('EndB')
            if a and b and not a:GetAttribute('Port') and not b:GetAttribute('Port') and a:GetAttribute('State')=='Loose' and b:GetAttribute('State')=='Loose' and (origin.WorldPosition-b:GetPivot().Position).Magnitude+1<=(c:GetAttribute('Length') or 0) then
                K.near(a)
                local ok,code=K.call('PowerIntent','Take',a:GetAttribute('Uid'))
                if not ok then error('Cable take: '..tostring(code)) end
                K.closeReach(origin)
                ok,code=K.call('PowerIntent','Plug',a:GetAttribute('Uid'),source,sourcePort)
                if not ok and origin:GetAttribute('Plugged')==a:GetAttribute('Uid') then ok=true end
                if not ok and code=='NotHeld' and a:GetAttribute('State')=='Loose' and not a:GetAttribute('Port') and not b:GetAttribute('Port') then
                    K.badLooseCables[c:GetAttribute('Uid')]=true
                    K.note('Loose cable relocation skipped; using stocked leads',false,c:GetAttribute('Uid'))
                    continue
                end
                if not ok then error('Cable source: '..tostring(code)) end
                K.closeReach(destination)
                ok,code=K.call('PowerIntent','Plug',b:GetAttribute('Uid'),sink,sinkPort)
                if not ok then error('Cable sink: '..tostring(code)) end
                return true
            end
        end
    end
    for _,box in ipairs(K.lot().Objects:GetChildren()) do
        if box:GetAttribute('Contains')==id and (box:GetAttribute('Count') or 0)>0 then
            if not K.unstackDelivery(box) then continue end
            K.near(box)
            local ok,code=K.call('PartIntent','Take',box:GetAttribute('Uid'))
            if not ok then error('Lead box take: '..tostring(code)) end
            K.closeReach(origin)
            local first,reason,tail=K.call('PowerIntent','PlugFrom',box:GetAttribute('Uid'),source,sourcePort)
            if not first then error('Lead source: '..tostring(reason)) end
            K.closeReach(destination)
            ok,code=K.call('PowerIntent','Plug',tail,sink,sinkPort)
            if not ok then K.call('PowerIntent','PutBack') error('Lead sink: '..tostring(code)) end
            local slots={PatchPower=1,PatchNet=2,NetLeadLong=3,RackCord=4}
            K.dropBox(box,slots[id] or 1)
            return true
        end
    end
    K.buy(id,4,50000)
    return false
end
function K.rackFeeds()
    local router=K.lot().Building:FindFirstChild('Router',true)
    for _,rack in ipairs(K.racks()) do
        local bay=rack:GetAttribute('Bay')
        if bay then
            local power=rack:FindFirstChild('Port_PduIn',true)
            local outlets=K.lot().Building:FindFirstChild('Outlets')
            local outlet=outlets and outlets:FindFirstChild('Drop'..bay)
            if power and not power:GetAttribute('Plugged') and outlet then K.link('RackCord',outlet,'1',rack,'PduIn') end
            local uplink=rack:FindFirstChild('Port_Up1',true)
            if uplink and not uplink:GetAttribute('Plugged') and router then
                for _,port in ipairs(router:GetDescendants()) do
                    if port.Name:match('^Port_%d+$') and not port:GetAttribute('Plugged') then K.link('NetLeadLong',router,port.Name:sub(6),rack,'Up1') break end
                end
            end
        end
    end
end
function K.nodeFeeds()
    for _,node in ipairs(K.nodes()) do
        local rack=K.find(node:GetAttribute('On'))
        if rack and node:GetAttribute('Rail') then
            for _,spec in ipairs({{'Power','Pdu','PatchPower'},{'Net','Net','PatchNet'}}) do
                local sink=node:FindFirstChild('Port_'..spec[1],true)
                if sink and not sink:GetAttribute('Plugged') then
                    local nearest
                    for _,port in ipairs(rack:GetDescendants()) do
                        if port.Name:match('^Port_'..spec[2]..'%d+$') and not port:GetAttribute('Plugged') then
                            if not nearest or (port.WorldPosition-sink.WorldPosition).Magnitude<(nearest.WorldPosition-sink.WorldPosition).Magnitude then nearest=port end
                        end
                    end
                    if nearest then K.link(spec[3],rack,nearest.Name:sub(6),node,spec[1]) end
                end
            end
            if not node:GetAttribute('Running') and node:GetAttribute('Need')~='Overheated' then
                K.near(node)
                local ok,code=K.call('PartIntent','Power',node:GetAttribute('Uid'))
                K.note('Power '..node:GetAttribute('Uid'),ok,code)
            end
        end
    end
end
return 'Progress helpers installed'
