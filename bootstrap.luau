if getgenv().Kestrel and getgenv().Kestrel.running then
    return 'KESTREL is already running. Use the STOP button before reinstalling.'
end
getgenv().Kestrel=getgenv().Kestrel or {}
local K=getgenv().Kestrel
K.s=require(game.Players.LocalPlayer.PlayerScripts.Client.StateManager)
K.net=game.ReplicatedStorage.Shared.RBXUtil.Net
function K.lot() return K.s.LotController.GetLot() end
function K.find(uid)
    if type(uid)~='string' or uid=='' then return nil end
    local lot=K.lot()
    if not lot then return nil end
    for _,v in ipairs(lot:GetDescendants()) do if v:GetAttribute('Uid')==uid then return v end end
end
function K.near(target)
    local position=target
    if typeof(target)=='Instance' then
        local root=target:IsA('Model') and target:FindFirstChild('Root')
        if root and require(game.ReplicatedStorage.Shared.Core.Bulk).Role(target:GetAttribute('PartId'))=='Container' then
            local cf=root.CFrame*CFrame.new(0,-root.Size.Y/2+3.3,root.Size.Z/2+2)
            game.Players.LocalPlayer.Character:PivotTo(cf)
            task.wait(.3)
            return
        end
        if target:IsA('Attachment') then position=target.WorldPosition
        elseif target:IsA('BasePart') then position=target.Position
        else position=target:GetPivot().Position end
    end
    local character=game.Players.LocalPlayer.Character
    if not character or not character:FindFirstChild('HumanoidRootPart') then error('Character is not ready') end
    character:PivotTo(CFrame.new(position+Vector3.new(0,3,-1)))
    task.wait(.3)
end
function K.call(name,...)
    local remote=K.net:FindFirstChild('RF/'..name)
    if not remote then error('Missing remote: '..name) end
    local answer=table.pack(remote:InvokeServer(...))
    task.wait(.18)
    return table.unpack(answer,1,answer.n)
end
return 'Bootstrap installed'
