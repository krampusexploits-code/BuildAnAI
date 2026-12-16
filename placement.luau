local K=Kestrel
function K.approachPlacement(model,cf)
    local P=game.Players.LocalPlayer
    local hrp=P.Character.HumanoidRootPart
    local pos=cf.Position
    local floorY=K.lot().Origin.Position.Y
    for _,floor in ipairs(K.lot().Building:GetDescendants()) do
        if floor:IsA('BasePart') and floor.CanCollide and floor.Name:lower():find('floor') then
            local point=floor.CFrame:PointToObjectSpace(pos)
            local top=floor.Position.Y+floor.Size.Y/2
            if math.abs(point.X)<=floor.Size.X/2 and math.abs(point.Z)<=floor.Size.Z/2 and top<=pos.Y+1 then floorY=math.max(floorY,top) end
        end
    end
    local offset=model:GetPivot().Position-hrp.Position
    local target=Vector3.new(pos.X-offset.X,floorY+3.3,pos.Z-offset.Z)
    P.Character:PivotTo(CFrame.new(target))
    task.wait(.35)
    local delta=pos-model:GetPivot().Position
    if Vector2.new(delta.X,delta.Z).Magnitude>1 then
        P.Character:PivotTo(CFrame.new(hrp.Position+Vector3.new(delta.X,0,delta.Z)))
        task.wait(.35)
    end
    K.lastPlacement={uid=model:GetAttribute('Uid'),characterDistance=(hrp.Position-pos).Magnitude,payloadDistance=(model:GetPivot().Position-pos).Magnitude,time=os.time()}
end
function K.approachRack(node,rack,rail)
    local x,y,z=require(game.ReplicatedStorage.Shared.Core.Rack).RailFrame(rail)
    if not x then error('Invalid rack rail') end
    local root=rack:FindFirstChild('Root')
    if not root then error('Rack root unavailable') end
    K.approachPlacement(node,root.CFrame*CFrame.new(x,y,z))
end
return 'Placement approach aligns the held payload with its destination'
