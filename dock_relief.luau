local K=Kestrel
local P=game.Players.LocalPlayer
function K.containerOf(item)
    local seen={}
    for _=1,20 do
        local uid=item:GetAttribute('On')
        if not uid or seen[uid] then return nil end
        seen[uid]=true
        item=K.find(uid)
        if not item then return nil end
        if item:GetAttribute('PartId')=='Box_Container' then return item end
    end
end
function K.unloadDockNode(node,container)
    K.ensureAccessible(node)
    local rec=K.dockUnloadPending
    if rec and rec.uid==node:GetAttribute('Uid') and node:GetAttribute('State')=='Loose' and not K.containerOf(node) and (node:GetPivot().Position-rec.cf.Position).Magnitude<1.5 then
        K.dockUnloadPending=nil
        return true
    end
    if not rec or rec.uid~=node:GetAttribute('Uid') then
        if not K.unstackDelivery(node) then return false end
        rec={uid=node:GetAttribute('Uid'),container=container and container:GetAttribute('Uid'),cf=K.storageSpot(node)}
        K.dockUnloadPending=rec
    end
    if node:GetAttribute('State')~='Held' then
        K.near(node)
        local ok,code=K.call('PartIntent','Take',rec.uid)
        if not ok then
            K.dockUnloadPending=nil
            K.note('Dock unload pickup deferred',false,code)
            return false
        end
    end
    K.approachPlacement(node,rec.cf)
    local ok,code=K.call('PartIntent','PutDown',rec.uid,rec.cf)
    if not ok and node:GetAttribute('State')=='Loose' and (node:GetPivot().Position-rec.cf.Position).Magnitude<1.5 then ok=true end
    if not ok then error('Dock storage placement: '..tostring(code)) end
    K.dockUnloadPending=nil
    K.dockUnloadCount=(K.dockUnloadCount or 0)+1
    K.note('Unload blocked dock machine',true,rec.uid)
    return true
end
function K.relieveDock(limit)
    local pending=K.dockUnloadPending
    if pending then
        local node=K.find(pending.uid)
        if node then K.unloadDockNode(node,K.find(pending.container)) else K.dockUnloadPending=nil end
    end
    local waiting=false
    for _,order in ipairs(K.data().Economy.Orders or {}) do
        if order.Wait=='Dock' and (not order.Site or order.Site==P:GetAttribute('SiteLive')) then waiting=true end
    end
    local docked=0
    local containers={}
    for _,name in ipairs({'Dock1','Dock2'}) do
        local dock=K.lot().Building:FindFirstChild(name)
        local uid=dock and dock:GetAttribute('Container')
        local container=uid and K.find(uid)
        if container and (container:GetAttribute('Items') or 0)>0 then docked+=1 containers[uid]={model=container,nodes={}} end
    end
    if docked<2 then return 0 end
    local mounted={}
    local candidates=K.nodes()
    for _,node in ipairs(candidates) do
        local uid=node:GetAttribute('On')
        if uid and node:GetAttribute('Rail') then mounted[uid]=(mounted[uid] or 0)+1 end
    end
    local slots=0
    local occupiedBays={}
    for _,rack in ipairs(K.racks()) do
        if rack:GetAttribute('Bolted') then
            local bay=rack:GetAttribute('Bay')
            if bay then occupiedBays[bay]=true end
            local item=K.catalog[rack:GetAttribute('PartId')]
            slots+=math.max(0,(item and item.Row and item.Row.Rails or 4)-(mounted[rack:GetAttribute('Uid')] or 0))
        else table.insert(candidates,rack) end
    end
    local freeBays=0
    local bays=K.lot().Building:FindFirstChild('RackBays')
    for _,bay in ipairs(bays and bays:GetChildren() or {}) do
        if bay:GetAttribute('Live') and not occupiedBays[bay:GetAttribute('Bay')] then freeBays+=1 end
    end
    table.sort(candidates,function(a,b) return a:GetPivot().Position.Y>b:GetPivot().Position.Y end)
    for _,node in ipairs(candidates) do
        local isRack=node:GetAttribute('Kind')=='Rack'
        local needsStorage=isRack and freeBays==0 or not isRack and slots==0
        if not node:GetAttribute('Rail') and needsStorage then
            local container=K.containerOf(node)
            local entry=container and containers[container:GetAttribute('Uid')]
            if entry then table.insert(entry.nodes,node) end
        end
        if K.cooperate then K.cooperate() end
    end
    local target=K.dockReliefTarget and containers[K.dockReliefTarget]
    if target and #target.nodes==0 then target=nil end
    if not target then
        for uid,entry in pairs(containers) do
            if #entry.nodes>0 and (not target or #entry.nodes<#target.nodes) then target=entry K.dockReliefTarget=uid end
        end
    end
    if not target then K.dockReliefTarget=nil return 0 end
    K.stage='Clearing a blocked dock into temporary hall storage'
    local moved=0
    for _,node in ipairs(target.nodes) do
        if moved>=(limit or 4) then break end
        if K.unloadDockNode(node,target.model) then moved+=1 end
    end
    return moved
end
return 'Dock congestion recovery with resumable temporary storage installed'
