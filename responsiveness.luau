local K=Kestrel
K.manualUntil=0
K.manualHeld={}
K.frameBudgetAt=os.clock()
function K.waitForAutomation() end
function K.cooperate()
    if os.clock()-(K.frameBudgetAt or 0)>=.002 then
        task.wait()
        K.frameBudgetAt=os.clock()
        K.waitForAutomation()
    end
end
for _,connection in ipairs(K.manualConnections or {}) do connection:Disconnect() end
K.manualConnections={}
local indexedLot
local uidIndex=setmetatable({},{__mode='v'})
function K.find(uid)
    if type(uid)~='string' or uid=='' then return nil end
    local lot=K.lot()
    if not lot then return nil end
    if indexedLot~=lot then indexedLot=lot uidIndex=setmetatable({},{__mode='v'}) end
    local cached=uidIndex[uid]
    if cached and cached:IsDescendantOf(lot) and cached:GetAttribute('Uid')==uid then return cached end
    uidIndex[uid]=nil
    for _,item in ipairs(lot:GetDescendants()) do
        local id=item:GetAttribute('Uid')
        if id then uidIndex[id]=item end
        K.cooperate()
    end
    return uidIndex[uid]
end
local trees=setmetatable({},{__mode='k'})
local previousTree=K.tree
function K.tree(node)
    local json=node:GetAttribute('MachineJson')
    local cached=trees[node]
    if cached and cached.json==json then return cached.tree end
    K.cooperate()
    local tree=previousTree(node)
    trees[node]={json=json,tree=tree}
    return tree
end
local summaries=setmetatable({},{__mode='k'})
local previousSummary=K.summary
function K.summary(node)
    local json=node:GetAttribute('MachineJson')
    local cached=summaries[node]
    if cached and cached.json==json then return cached.summary end
    K.cooperate()
    local summary=previousSummary(node)
    summaries[node]={json=json,summary=summary}
    return summary
end
K.responsivenessVersion='2026-12-16-frame-budget-v2'
return 'Continuous automation, frame budgeting, UID lookup and machine summary caches installed'
