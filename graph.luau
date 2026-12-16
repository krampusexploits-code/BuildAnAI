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
    local tier=K.tier()
    local earlyPower=(tier=='Garage' or tier=='Apartment') and sink:GetAttribute('PortType')=='Power' and K.earlySourceRoom
    local owned=','..(P:GetAttribute('ContractorOwned') or '')..','
    for _,port in ipairs(K.lot():GetDescendants()) do
        if K.cooperate then K.cooperate() end
        if port:IsA('Attachment') and port:GetAttribute('PortRole')=='Source' and port:GetAttribute('PortType')==sink:GetAttribute('PortType') and not port:GetAttribute('Plugged') then
            local host=K.hostOf(port)
            if host and host~=K.hostOf(sink) then
                local kind=host:GetAttribute('HostKind')
                local upgrade=host:GetAttribute('Upgrade')
                local eligible=kind~='Machine' and kind~='Plug' and (not upgrade or owned:find(','..upgrade..',',1,true))
                if not ownRack and kind=='Rack' then eligible=false end
                if ownRack and kind=='Rack' and host~=ownRack then eligible=false end
                if host:GetAttribute('Live')==false or host:GetAttribute('LoopLive')==false then eligible=false end
                if eligible and earlyPower and not earlyPower(host,port,sink) then eligible=false end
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
function K.portConnected(sink)
    local plug=K.find(sink:GetAttribute('Plugged'))
    local cable=plug and K.find(plug:GetAttribute('Cable'))
    local other=cable and (plug:GetAttribute('End')=='A' and cable:FindFirstChild('EndB') or cable:FindFirstChild('EndA'))
    local host,name=K.portOwner(other and other:GetAttribute('Port'))
    local port=host and name and host:FindFirstChild('Port_'..name,true)
    return port and port:GetAttribute('Plugged')==other:GetAttribute('Uid') or false,plug,cable,other
end
function K.connectPort(host,sink,ownRack)
    local connected,plug,cable,other=K.portConnected(sink)
    if connected then return true end
    local source=K.sourceFor(sink,ownRack)
    if not source then return false end
    if other and not other:GetAttribute('Port') and (source.port.WorldPosition-sink.WorldPosition).Magnitude+1<=(cable:GetAttribute('Length') or 0) then
        if K.releaseHeldBox then K.releaseHeldBox() end
        local ok,code=true,nil
        if other:GetAttribute('State')~='Held' then
            K.closeReach(other)
            ok,code=K.call('PowerIntent','Take',other:GetAttribute('Uid'))
        end
        if not ok then error('Reconnect pickup: '..tostring(code)) end
        K.closeReach(source.port)
        ok,code=K.call('PowerIntent','Plug',other:GetAttribute('Uid'),source.host,source.port.Name:sub(6))
        K.note('Reconnect migrated '..sink:GetAttribute('PortType'),ok,code)
        if not ok then error('Reconnect source: '..tostring(code)) end
        return K.portConnected(sink)
    end
    if plug then
        if K.releaseHeldBox then K.releaseHeldBox() end
        K.closeReach(plug)
        local ok,code=K.call('PowerIntent','Unplug',plug:GetAttribute('Uid'))
        if not ok then error('Release incomplete cable: '..tostring(code)) end
    end
    return K.link(source.cable,source.host,source.port.Name:sub(6),host,sink.Name:sub(6))
end
function K.generalFeeds()
    local initial=K.plan()
    local limit=(initial.powerCapacity or math.huge)*.9
    local load=initial.powerLoad or 0
    if load>limit then
        for _,node in ipairs(K.nodes()) do
            if load<=limit then break end
            if node:GetAttribute('Running') then
                K.near(node)
                local ok,code=K.call('PartIntent','Power',node:GetAttribute('Uid'))
                K.note('Shed load until electrical service is ready',ok,code)
                if ok then load-=K.summary(node).Draw end
            end
        end
    end
    if K.feedBatches then K.feedBatches() else
    for _,rack in ipairs(K.racks()) do
        if K.cooperate then K.cooperate() end
        if rack:GetAttribute('Bolted') then
            local connectedTypes={}
            for _,port in ipairs(K.ports(rack,'Sink')) do if K.portConnected(port) then connectedTypes[port:GetAttribute('PortType')]=true end end
            for _,port in ipairs(K.ports(rack,'Sink')) do
                local kind=port:GetAttribute('PortType')
                if not connectedTypes[kind] and K.connectPort(rack,port,nil) then connectedTypes[kind]=true end
            end
        end
    end
    end
    local thermal=K.plan()
    local committed=thermal.heat
    local committedPower=thermal.powerLoad or 0
    local powerLimit=(thermal.powerCapacity or math.huge)*.9
    for _,node in ipairs(K.nodes()) do
        if K.cooperate then K.cooperate() end
        local rack=K.find(node:GetAttribute('On'))
        if rack and node:GetAttribute('Rail') then
            local fed=true
            for _,port in ipairs(K.ports(node,'Sink')) do
                if K.feedBatches then
                    if not K.portConnected(port) then fed=false end
                elseif not K.connectPort(node,port,rack) then fed=false end
            end
            if fed and not node:GetAttribute('Running') and rack:GetAttribute('PduLive') and rack:GetAttribute('Uplinked') and (not K.summary(node).Liquid or rack:GetAttribute('CoolantLive')==true) and (P:GetAttribute('HeatSpeed') or 1)>0 and committed+K.summary(node).Draw+1000<=thermal.cooling*.9 and committedPower+K.summary(node).Draw<=powerLimit then
                K.near(node)
                local ok,code=K.call('PartIntent','Power',node:GetAttribute('Uid'))
                K.note('Adaptive power '..node:GetAttribute('Uid'),ok,code)
                if ok then committed+=K.summary(node).Draw committedPower+=K.summary(node).Draw end
            end
            if node:GetAttribute('Running') then
                local profile=K.profileFor(node)
                if profile then K.localUnlock[profile.class]=true end
            end
        end
    end
end
function K.infrastructureReady(profile)
    if not profile or not profile.summary.Liquid then return true end
    for _,p in ipairs(K.lot().Building:GetDescendants()) do
        if p:GetAttribute('HostKind')=='CoolantTap' and (p:GetAttribute('LoopLive')==true or p:GetAttribute('Live')==true) then return true end
    end
    return false
end
function K.advancedStep()
    if K.recovery then K.stage=K.recovery.stage or 'Completing reserved rack replacement' return end
    if K.maintainPower and not K.maintainPower() then return end
    local profile=K.preferred
    if not profile then K.stage='No unlocked machine profile' return end
    if K.prefetchFleet and K.tier()=='DesertHall' then K.prefetchFleet(profile,K.plan()) end
    K.mountAll()
    K.generalFeeds()
    local plan=K.plan()
    K.nextContractor(plan)
    if plan.temp>28 then K.stage='Cooling before new load' return end
    if not K.infrastructureReady(profile) then
        local job=P:GetAttribute('ContractorJob')
        if type(job)=='string' and job:find('Loop',1,true) then
            K.openBoxes()
            K.prototype(profile)
            K.placeRacks()
            K.mountAll()
            K.stage='Preparing liquid hardware while the cooling loop is installed'
        elseif type(job)=='string' and job~='' then
            K.stage='Installing '..job..': '..tostring(P:GetAttribute('ContractorPhase') or 'in progress')
        else
            K.stage='Existing fleet earning; saving for liquid cooling loop'
        end
        return
    end
    K.openBoxes()
    K.stage='Calculating '..profile.class..' bill of materials'
    K.prototype(profile)
    K.placeRacks()
    K.mountAll()
    K.generalFeeds()
    plan=K.plan()
    local slots=0
    local railUsage={}
    for _,node in ipairs(K.nodes()) do
        local uid=node:GetAttribute('On')
        if uid and node:GetAttribute('Rail') then railUsage[uid]=(railUsage[uid] or 0)+1 end
        if K.cooperate then K.cooperate() end
    end
    for _,rack in ipairs(K.racks()) do
        if rack:GetAttribute('PartId')==profile.rackId and rack:GetAttribute('Bolted') and rack:GetAttribute('PduLive') then
            local row=K.catalog[profile.rackId]
            local free=row and row.Row and row.Row.Rails or 4
            free-=railUsage[rack:GetAttribute('Uid')] or 0
            slots+=math.max(free,0)
        end
    end
    if K.prefetchFleet and K.tier()=='DesertHall' then
        K.prefetchFleet(profile,plan)
    elseif slots>0 and K.allowed(profile.unlock,false) and plan.coolingShortfall<=0 and plan.powerShortfall<=0 then
        K.buy(profile.id,math.min(slots,4),math.max(100000,K.data().Economy.Cash*.05))
    end
    K.stage='Adaptive '..profile.class..': power, cooling, slots and funds checked'
    local activeJob=P:GetAttribute('ContractorJob')
    if type(activeJob)=='string' and activeJob~='' and activeJob:find('Pod',1,true) and plan.freeBays==0 then
        local job=require(game.ReplicatedStorage.Balancing.Core.Contractor).Jobs[activeJob]
        K.stage='Waiting for new rack bays: '..tostring(job and job.Name or activeJob)..' ('..tostring(P:GetAttribute('ContractorPhase') or 'in progress')..')'
    else
        for _,order in ipairs(K.data().Economy.Orders or {}) do
            if order.Wait=='Dock' then K.stage='Clearing dock space for queued deliveries' break end
        end
    end
end
return 'Generic port graph and advanced machine assembly installed'
