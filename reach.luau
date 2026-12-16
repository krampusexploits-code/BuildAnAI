local K=Kestrel
local P=game.Players.LocalPlayer
function K.alternateReach(target,attempt)
    if target:IsA('Attachment') then
        K.closeReach(target)
        local offsets={Vector3.new(1.5,0,0),Vector3.new(-1.5,0,0),Vector3.new(0,0,1.5),Vector3.new(0,0,-1.5)}
        local cf=P.Character:GetPivot()+offsets[attempt]
        if K.positionAt then K.positionAt(cf,.25) else P.Character:PivotTo(cf) task.wait(.35) end
    else
        local root=target:IsA('BasePart') and target or target:FindFirstChild('Root') or target.PrimaryPart
        if not root then return false end
        local x,z=root.Size.X/2+1.8,root.Size.Z/2+1.8
        local offsets={Vector3.new(x,-root.Size.Y/2+3.3,0),Vector3.new(-x,-root.Size.Y/2+3.3,0),Vector3.new(0,-root.Size.Y/2+3.3,-z),Vector3.new(0,-root.Size.Y/2+3.3,z)}
        local cf=root.CFrame*CFrame.new(offsets[attempt])
        if K.positionAt then K.positionAt(cf,.25) else P.Character:PivotTo(cf) task.wait(.35) end
    end
    return true
end
local previousCall=K.call
function K.call(name,...)
    local args=table.pack(...)
    local answer=table.pack(previousCall(name,table.unpack(args,1,args.n)))
    if answer[1]~=false or answer[2]~='TooFar' then return table.unpack(answer,1,answer.n) end
    local verb=args[1]
    local target,placement
    if name=='PartIntent' and (verb=='Take' or verb=='OpenBox' or verb=='PutDown') then
        target=K.find(args[2])
        if target and verb=='Take' and target:GetAttribute('State')=='Held' and target:GetAttribute('Holder')==P.UserId then return true end
        if target and verb=='OpenBox' and target:GetAttribute('Open')==true then return true end
        if verb=='PutDown' then placement=args[3] end
    elseif name=='PowerIntent' and (verb=='Plug' or verb=='PlugFrom') then
        target=args[3] and args[3]:FindFirstChild('Port_'..tostring(args[4]),true)
        if target and verb=='Plug' and target:GetAttribute('Plugged')==args[2] then return true end
    end
    if not target then return table.unpack(answer,1,answer.n) end
    for attempt=1,4 do
        if placement then
            if target:GetAttribute('State')~='Held' and (target:GetPivot().Position-placement.Position).Magnitude<1.5 then return true end
            K.approachPlacement(target,placement)
        elseif not K.alternateReach(target,attempt) then break end
        K.lastReachRetry={remote=name,verb=verb,uid=args[2],attempt=attempt,time=os.time()}
        answer=table.pack(previousCall(name,table.unpack(args,1,args.n)))
        if answer[1]~=false or answer[2]~='TooFar' then
            if answer[1] and K.note then K.note('Alternate approach succeeded',true,verb..' '..tostring(args[2])) end
            return table.unpack(answer,1,answer.n)
        end
    end
    return table.unpack(answer,1,answer.n)
end
return 'Explicit TooFar rejections retry from alternate sides without replaying unknown outcomes'
