local K=Kestrel
local P=game.Players.LocalPlayer
function K.releaseHeldBox()
    for _,v in ipairs(K.lot().Objects:GetChildren()) do
        if v:GetAttribute('Kind')=='Box' and v:GetAttribute('State')=='Held' and v:GetAttribute('Holder')==P.UserId then
            K.dropBox(v,1)
            if v:GetAttribute('State')=='Held' then error('Box release not acknowledged: '..v:GetAttribute('Uid')) end
            K.note('Recovered held delivery box',true,v:GetAttribute('Uid'))
        end
    end
    return true
end
local previousLink=K.link
function K.link(...)
    K.releaseHeldBox()
    return previousLink(...)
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
