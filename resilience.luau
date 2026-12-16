local K=Kestrel
local P=game.Players.LocalPlayer
function K.releaseHeldWork()
    if K.recovery then return false end
    for _,item in ipairs(K.lot().Objects:GetChildren()) do
        if item:GetAttribute('Kind')~='Box' and item:GetAttribute('State')=='Held' and item:GetAttribute('Holder')==P.UserId and item:FindFirstChild('Root') then
            local pending=K.dockUnloadPending
            if pending and pending.uid==item:GetAttribute('Uid') and K.unloadDockNode then
                K.unloadDockNode(item,K.find(pending.container))
            else
                K.dropBox(item,1)
                K.note('Recovered held work item',true,item:GetAttribute('Uid'))
            end
        end
    end
    return true
end
function K.releaseHeldBox(keepCableId)
    for _,v in ipairs(K.lot().Objects:GetChildren()) do
        if v:GetAttribute('Kind')=='Box' and v:GetAttribute('State')=='Held' and v:GetAttribute('Holder')==P.UserId then
            if keepCableId and v:GetAttribute('Contains')==keepCableId and (v:GetAttribute('Count') or 0)>0 then continue end
            K.dropBox(v,1)
            if v:GetAttribute('State')=='Held' then error('Box release not acknowledged: '..v:GetAttribute('Uid')) end
            K.note('Recovered held delivery box',true,v:GetAttribute('Uid'))
        end
    end
    if not keepCableId and not K.batchCablePass then K.releaseHeldWork() end
    return true
end
local previousLink=K.link
function K.link(id,...)
    K.releaseHeldBox(K.batchCablePass and id or nil)
    return previousLink(id,...)
end
local previousStep=K.step
function K.step()
    if K.actionActive then return end
    K.actionActive=true
    local answer=table.pack(pcall(function()
        K.releaseHeldBox()
        return previousStep()
    end))
    K.actionActive=false
    if not answer[1] then error(answer[2],0) end
    return table.unpack(answer,2,answer.n)
end
return 'Held-box recovery and non-overlapping controller steps installed'
