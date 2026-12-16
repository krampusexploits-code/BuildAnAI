local K=Kestrel
local P=game.Players.LocalPlayer
K.bulkFleetLedger=K.bulkFleetLedger or {}
function K.fleetSupplyKey(id) return (P:GetAttribute('SiteLive') or 'Street')..':'..id end
function K.localIncoming(id)
    local count=0
    local site=P:GetAttribute('SiteLive') or 'Street'
    for _,order in ipairs(K.data().Economy.Orders or {}) do
        if order.Id==id and (not order.Site or order.Site==site) then count+=order.Count end
    end
    return count
end
function K.supplyCount(id)
    local count=K.localIncoming(id)
    for _,item in ipairs(K.lot().Objects:GetChildren()) do
        if item:GetAttribute('Contains')==id then
            local quantity=item:GetAttribute('Count')
            if quantity then count+=quantity
            elseif item:GetAttribute('Open')==false and not item:GetAttribute('Content') then count+=1 end
        elseif item:GetAttribute('PartId')==id or K.preferred and id==K.preferred.id and item:GetAttribute('PartId')==K.preferred.caseId then count+=1 end
        if K.cooperate then K.cooperate() end
    end
    for _,cable in ipairs(K.lot().Cables:GetChildren()) do
        if cable:GetAttribute('CableId')==id and not cable:GetAttribute('Fixed') then
            local a,b=cable:FindFirstChild('EndA'),cable:FindFirstChild('EndB')
            if a and b and not a:GetAttribute('Port') and not b:GetAttribute('Port') then count+=1 end
        end
    end
    return count
end
function K.buyBatch(id,count,reserve)
    local item=K.catalog[id]
    if not item or not K.allowed(item.Unlock,false) then return false end
    count=math.min(25,math.floor(count),math.floor((K.data().Economy.Cash-reserve)/item.Price))
    if count<1 then return false end
    local prior=K.supplyCount(id)
    local key=K.fleetSupplyKey(id)
    if K.bulkFleetLedger[key] then prior=math.max(prior,K.bulkFleetLedger[key].expected) end
    local ok,code=K.call('ShopIntent','Buy',id,count)
    K.note('Bulk buy '..count..' '..id,ok,code)
    if ok and K.preferred and id==K.preferred.id then K.bulkFleetLedger[key]={expected=prior+count,time=os.time()} end
    return ok
end
function K.prefetchFleet(profile,plan)
    if K.tier()~='DesertHall' or not K.allowed(profile.unlock,false) then return end
    local reserve=math.max(1000000000,K.data().Economy.Cash*.1)
    local capacity=0
    for _,bay in ipairs(K.lot().Building.RackBays:GetChildren()) do
        if bay:GetAttribute('Live') then capacity+=4 end
    end
    local owned,running=0,0
    for _,node in ipairs(K.nodes()) do
        if node:GetAttribute('PartId')==profile.caseId then
            owned+=1
            if node:GetAttribute('Running') then running+=1 end
        end
    end
    local target=math.min(capacity,running+24)
    local supply=K.supplyCount(profile.id)
    local key=K.fleetSupplyKey(profile.id)
    local receipt=K.bulkFleetLedger[key]
    if receipt then
        if supply-K.localIncoming(profile.id)>=receipt.expected then K.bulkFleetLedger[key]=nil
        else supply=receipt.expected end
    end
    K.bulkPlan={site=P:GetAttribute('SiteLive'),target=target,owned=owned,supply=supply,capacity=capacity,reserve=reserve,time=os.time()}
    if supply-running<=8 and supply<target and plan.temp<=28 and plan.powerShortfall<=0 and plan.coolingShortfall<=0 then
        K.buyBatch(profile.id,target-supply,reserve)
    end
    for _,id in ipairs({'PatchPower','FiberLead','CoolantHose','RackCord','NetLead','PatchNet'}) do
        local item=K.catalog[id]
        if item and item.Kind=='Cable' and K.allowed(item.Unlock,false) then
            local stock=K.supplyCount(id)
            local nodeLead=id=='PatchPower' or id=='FiberLead'
            if stock<(nodeLead and 24 or 8) then K.buyBatch(id,(nodeLead and 48 or 25)-stock,reserve) end
        end
    end
end
return 'Bulk fleet and cable purchasing with stock and incoming-order accounting installed'
