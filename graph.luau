local K=Kestrel
local P=game.Players.LocalPlayer
local Core=game.ReplicatedStorage.Shared.Core
function K.hostOf(port)
    local node=port.Parent
    while node and node~=K.lot() do if node:GetAttribute('HostKind') then return node end node=node.Parent end
end
function K.ports(host,role)
    local out={}
    for _,v in ipairs(host:GetDescendants()) do
        if v:IsA('Attachment') and v:GetAttribute('PortType') and v:GetAttribute('PortRole')==role then table.insert(out,v) end
    end
    return out
end
function K.cableFor(kind,distance)
    local best
    for id,item in pairs(K.catalog) do
        local row=item.Row
        if item.Kind=='Cable' and row and row.Type==kind and (row.Length or 0)>=distance+1 and K.allowed(item.Unlock,false) then
            if not best or item.Price<best.price then best={id=id,price=item.Price} end
        end
    end
    return best and best.id
end
function K.sourceFor(sink,ownRack)
    local best,bestScore
    local owned=','..(P:GetAttribute('ContractorOwned') or '')..','
    for _,port in ipairs(K.lot():GetDescendants()) do
        if port:IsA('Attachment') and port:GetAttribute('PortRole')=='Source' and port:GetAttribute('PortType')==sink:GetAttribute('PortType') and not port:GetAttribute('Plugged') then
            local host=K.hostOf(port)
            if host and host~=K.hostOf(sink) then
                local kind=host:GetAttribute('HostKind')
                local upgrade=host:GetAttribute('Upgrade')
                local eligible=kind~='Machine' and kind~='Plug' and (not upgrade or owned:find(','..upgrade..',',1,true))
                if not ownRack and kind=='Rack' then eligible=false end
                if ownRack and kind=='Rack' and host~=ownRack then eligible=false end
                if host:GetAttribute('Live')==false or host:GetAttribute('LoopLive')==false then eligible=false end
                if eligible then
                    local distance=(port.WorldPosition-sink.WorldPosition).Magnitude
                    local cable=K.cableFor(sink:GetAttribute('PortType'),distance)
                    if cable then
                        local score=distance+(ownRack and host~=ownRack and 1000 or 0)
                        if not bestScore or score<bestScore then bestScore=score best={host=host,port=port,cable=cable} end
                    end
                end
            end
        end
    end
    return best
end
function K.connectPort(host,sink,ownRack)
    if sink:GetAttribute('Plugged') then return true end
    local source=K.sourceFor(sink,ownRack)
    if not source then return false end
    return K.link(source.cable,source.host,source.port.Name:sub(6),host,sink.Name:sub(6))
end
function K.generalFeeds()
    for _,rack in ipairs(K.racks()) do
        if rack:GetAttribute('Bolted') then
            local connectedTypes={}
            for _,port in ipairs(K.ports(rack,'Sink')) do if port:GetAttribute('Plugged') then connectedTypes[port:GetAttribute('PortType')]=true end end
            for _,port in ipairs(K.ports(rack,'Sink')) do
                local kind=port:GetAttribute('PortType')
                if not connectedTypes[kind] and K.connectPort(rack,port,nil) then connectedTypes[kind]=true end
            end
        end
    end
    for _,node in ipairs(K.nodes()) do
        local rack=K.find(node:GetAttribute('On'))
        if rack and node:GetAttribute('Rail') then
            for _,port in ipairs(K.ports(node,'Sink')) do K.connectPort(node,port,rack) end
            if not node:GetAttribute('Running') and (P:GetAttribute('HeatSpeed') or 1)>0 then
                K.near(node)
                local ok,code=K.call('PartIntent','Power',node:GetAttribute('Uid'))
                K.note('Adaptive power '..node:GetAttribute('Uid'),ok,code)
            end
            if node:GetAttribute('Running') then
                local profile=K.profileFor(node)
                if profile then K.localUnlock[profile.class]=true end
            end
        end
    end
end
function K.advancedStep()
    local profile=K.preferred
    if not profile then K.stage='No unlocked machine profile' return end
    local plan=K.plan()
    K.nextContractor(plan)
    if plan.temp>28 then K.stage='Cooling before new load' return end
    K.openBoxes()
    K.stage='Calculating '..profile.class..' bill of materials'
    K.prototype(profile)
    K.placeRacks()
    K.mountAll()
    K.generalFeeds()
    plan=K.plan()
    local slots=0
    for _,rack in ipairs(K.racks()) do
        if rack:GetAttribute('PartId')==profile.rackId and rack:GetAttribute('Bolted') and rack:GetAttribute('PduLive') then
            local row=K.catalog[profile.rackId]
            local free=row and row.Row and row.Row.Rails or 4
            for _,node in ipairs(K.nodes()) do if node:GetAttribute('On')==rack:GetAttribute('Uid') and node:GetAttribute('Rail') then free-=1 end end
            slots+=math.max(free,0)
        end
    end
    if slots>0 and K.allowed(profile.unlock,false) and plan.coolingShortfall<=0 and plan.powerShortfall<=0 then
        K.buy(profile.id,math.min(slots,4),math.max(100000,K.data().Economy.Cash*.05))
    end
    K.stage='Adaptive '..profile.class..': power, cooling, slots and funds checked'
end
return 'Generic port graph and advanced machine assembly installed'
