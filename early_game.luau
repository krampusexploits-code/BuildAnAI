local K=Kestrel
local P=game.Players.LocalPlayer
function K.earlyMachines()
    local out={}
    for _,item in ipairs(K.lot().Objects:GetChildren()) do
        local part=K.machine.Part(item:GetAttribute('PartId'))
        if part and part.Kind=='Case' and part.Form~='Server' then table.insert(out,item) end
    end
    return out
end
function K.makeEarlyPlan(class,tier,gen)
    local model=K.machine.Built(class)
    local bom,cost={},0
    local function walk(part,path)
        if part.Id=='GpuScrap' or part.Id=='GpuGaming' and gen<1 then part.Id='GpuBudget' end
        table.insert(bom,{id=part.Id,path=path})
        local item=K.catalog[part.Id]
        cost+=item and item.Price or 0
        for socket,child in pairs(part.Sockets or {}) do
            walk(child,path=='' and socket or path..'/'..socket)
        end
    end
    if class=='OpenFrameRig' then model.Case.Sockets.Gpu5=nil model.Case.Sockets.Gpu6=nil end
    walk(model.Case,'')
    table.sort(bom,function(a,b)
        if a.path=='' then return b.path~='' end
        if b.path=='' then return false end
        local ad,bd=select(2,a.path:gsub('/','')),select(2,b.path:gsub('/',''))
        if ad~=bd then return ad<bd end
        if a.path=='Board' then return b.path~='Board' end
        if b.path=='Board' then return false end
        local ac,bc=a.path:match('Cooler$')~=nil,b.path:match('Cooler$')~=nil
        if ac~=bc then return not ac end
        return a.path<b.path
    end)
    return {class=class,caseId=model.Case.Id,machine=model,bom=bom,cost=cost,summary=K.machine.Summary(model)}
end
function K.earlyStock(id)
    local count=K.pending(id)
    for _,item in ipairs(K.lot().Objects:GetChildren()) do
        if item:GetAttribute('PartId')==id and item:GetAttribute('State')=='Loose' then count+=1
        elseif item:GetAttribute('Contains')==id then
            count+=item:GetAttribute('Count') or (item:GetAttribute('Open')==false and not item:GetAttribute('Content') and 1 or 0)
        end
    end
    return count
end
function K.earlyParts(node,plan)
    local missing={}
    for _,part in ipairs(plan.bom) do
        if part.path~='' and not K.hasPath(node,part.path) then missing[part.id]=(missing[part.id] or 0)+1 end
    end
    for id,need in pairs(missing) do
        local stock=K.earlyStock(id)
        if need>stock then K.buy(id,need-stock,20) end
    end
    for _,part in ipairs(plan.bom) do
        if part.path~='' and not K.hasPath(node,part.path) then
            local parent=part.path:match('^(.*)/[^/]+$') or ''
            if K.hasPath(node,parent) then
                if node:GetAttribute('Running') then K.near(node) K.call('PartIntent','Power',node:GetAttribute('Uid')) end
                K.install(part.id,node,part.path)
            end
        end
    end
end
function K.earlyPowerRoom(node,sink)
    local panel=K.lot().Building:FindFirstChild('Panel')
    if not panel then return true end
    local _,plug,cable,other=K.portConnected(sink)
    local source=other and K.portOwner(other:GetAttribute('Port'))
    local circuit=source and (source:GetAttribute('Circuit') or source:GetAttribute('PduCircuit'))
    local draw=K.summary(node).Draw
    if circuit then
        local capacity=panel:GetAttribute('Breaker'..circuit..'Capacity')
        if capacity and (panel:GetAttribute('Breaker'..circuit..'Watts') or 0)+draw>capacity*.9 then return false end
    end
    local capacity=panel:GetAttribute('Breaker1Capacity') or P:GetAttribute('SiteCapacity')
    return not capacity or (panel:GetAttribute('Breaker1Watts') or P:GetAttribute('SiteWatts') or 0)+draw<=capacity*.9
end
function K.earlySourceRoom(host,port,sink)
    local panel=K.lot().Building:FindFirstChild('Panel')
    local circuit=host:GetAttribute('Circuit') or port:GetAttribute('Circuit') or host:GetAttribute('PduCircuit')
    if not panel or not circuit then return true end
    local node=K.hostOf(sink)
    local draw=node and node:GetAttribute('MachineJson') and K.summary(node).Draw or 0
    local capacity=panel:GetAttribute('Breaker'..circuit..'Capacity')
    return not capacity or (panel:GetAttribute('Breaker'..circuit..'Watts') or 0)+draw<=capacity*.9
end
function K.earlyStep()
    K.stage='Maintaining early-game PCs and planning the next premises'
    K.maintainPower()
    K.openBoxes()
    local tier=K.tier()
    local gen=K.data().Training.Gen or 0
    local machines=K.earlyMachines()
    local byCase={CaseStarter='StarterTower',CaseMid='CustomTower',FrameHex='OpenFrameRig'}
    for _,node in ipairs(machines) do
        local class=byCase[node:GetAttribute('PartId')]
        if class then K.earlyParts(node,K.makeEarlyPlan(class,tier,gen)) end
        if K.cooperate then K.cooperate() end
    end
    local live=0
    for _,node in ipairs(machines) do
        local summary=K.summary(node)
        local fed=true
        for _,sink in ipairs(K.ports(node,'Sink')) do if not K.connectPort(node,sink,nil) then fed=false end end
        local power=node:FindFirstChild('Port_Power',true)
        if fed and summary.Compute>0 and summary.RamGB>=summary.RamNeedGB and summary.PsuCapacity>=summary.Draw and (summary.Fanless or summary.Airflow>=summary.Draw) and (P:GetAttribute('HeatSpeed') or 1)>0 and not node:GetAttribute('Running') and (not power or K.earlyPowerRoom(node,power)) then
            K.near(node)
            local ok,code=K.call('PartIntent','Power',node:GetAttribute('Uid'))
            K.note('Start early-game PC',ok,code)
        end
        if node:GetAttribute('Running') then live+=1 end
    end
    local nextClass=tier=='Apartment' and 'OpenFrameRig' or 'CustomTower'
    local desired=K.makeEarlyPlan(nextClass,tier,gen)
    local limit=tier=='Garage' and 4 or 6
    local panel=K.lot().Building:FindFirstChild('Panel')
    local capacity=panel and panel:GetAttribute('Breaker1Capacity') or P:GetAttribute('SiteCapacity')
    if capacity and capacity>0 then limit=math.max(1,math.min(limit,math.floor(capacity*.8/desired.summary.Draw))) end
    local incomplete=false
    for _,node in ipairs(machines) do if not node:GetAttribute('Running') then incomplete=true break end end
    local incoming=K.pending(desired.caseId)
    for _,item in ipairs(K.lot().Objects:GetChildren()) do
        if item:GetAttribute('Contains')==desired.caseId and item:GetAttribute('Open')==false and not item:GetAttribute('Content') then incoming+=item:GetAttribute('Count') or 1 end
    end
    if not incomplete and #machines<limit and incoming==0 and K.data().Economy.Cash>=desired.cost*1.1+100 then
        K.buy(desired.caseId,1,100)
    end
    local moving=require(game.ReplicatedStorage.Shared.Core.Moving)
    local nextTier=moving.Next(tier)
    K.stage=string.format('%s: %d PCs earning; saving for %s',tier,live,nextTier or 'the next premises')
end
return 'Garage and Apartment PC assembly, feeds, power budgets and growth installed'
