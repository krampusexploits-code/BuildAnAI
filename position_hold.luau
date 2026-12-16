local K=Kestrel
local P=game.Players.LocalPlayer
local RunService=game:GetService('RunService')
K.poseStats=K.poseStats or {moves=0,spatialCalls=0,retriedCalls=0,maxDrift=0,expired=0}
function K.applyInteractionNoclip(character)
    K.poseCollisionState=K.poseCollisionState or {}
    for _,part in ipairs(character:GetDescendants()) do
        if part:IsA('BasePart') then
            if K.poseCollisionState[part]==nil then K.poseCollisionState[part]=part.CanCollide end
            part.CanCollide=false
        end
    end
end
function K.releasePosition()
    K.poseHold=nil
    for part,collided in pairs(K.poseCollisionState or {}) do
        if part.Parent then part.CanCollide=collided end
    end
    K.poseCollisionState=nil
end
function K.positionAt(cf,settle)
    local character=P.Character
    local root=character and character:FindFirstChild('HumanoidRootPart')
    if not root then error('Character is not ready') end
    cf=CFrame.new(cf.Position)*character:GetPivot().Rotation
    K.poseHold={character=character,root=root,cf=cf,expires=os.clock()+4}
    K.applyInteractionNoclip(character)
    character:PivotTo(cf)
    root.AssemblyLinearVelocity=Vector3.zero
    root.AssemblyAngularVelocity=Vector3.zero
    K.poseStats.moves+=1
    task.wait(settle or .3)
end
if K.poseHoldConnection then K.poseHoldConnection:Disconnect() end
K.poseHoldConnection=RunService.PreSimulation:Connect(function()
    local hold=K.poseHold
    if not hold then return end
    if K.userStopped or P.Character~=hold.character or not hold.root.Parent then K.releasePosition() return end
    if os.clock()>hold.expires then K.poseStats.expired+=1 K.releasePosition() return end
    K.applyInteractionNoclip(hold.character)
    local drift=(hold.character:GetPivot().Position-hold.cf.Position).Magnitude
    K.poseStats.maxDrift=math.max(K.poseStats.maxDrift,drift)
    hold.character:PivotTo(hold.cf)
    hold.root.AssemblyLinearVelocity=Vector3.zero
    hold.root.AssemblyAngularVelocity=Vector3.zero
end)
if K.call~=K.positionWrappedCall then
local previousCall=K.call
local function wrappedCall(name,...)
    local hold=K.poseHold
    local beforeRetry=K.lastReachRetry
    if hold then hold.expires=os.clock()+5 K.poseStats.spatialCalls+=1 end
    local answer=table.pack(pcall(previousCall,name,...))
    if hold and K.lastReachRetry~=beforeRetry then K.poseStats.retriedCalls+=1 end
    K.releasePosition()
    if not answer[1] then error(answer[2],0) end
    return table.unpack(answer,2,answer.n)
end
K.positionWrappedCall=wrappedCall
K.call=wrappedCall
end
return 'Interaction positions held through server acknowledgement with automatic timeout and release'
