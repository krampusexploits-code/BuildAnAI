local K=Kestrel
local P=game.Players.LocalPlayer
K.afk=K.afk or {pulses=0,failures=0}
function K.afkPulse(reason)
    if K.afk.busy then return false end
    K.afk.busy=true
    local ok,err=pcall(function()
        local camera=workspace.CurrentCamera
        if not camera then error('Camera unavailable') end
        local vu=game:GetService('VirtualUser')
        vu:CaptureController()
        vu:Button2Down(Vector2.new(0,0),camera.CFrame)
        task.wait(.12)
        vu:Button2Up(Vector2.new(0,0),camera.CFrame)
    end)
    K.afk.busy=false
    K.afk.lastAttempt=os.time()
    K.afk.reason=reason
    if ok then K.afk.pulses+=1 K.afk.lastSuccess=os.time() K.afk.lastError=nil
    else K.afk.failures+=1 K.afk.lastError=tostring(err) end
    return ok,err
end
function K.stopAntiAfk()
    K.afk.enabled=false
    K.afk.token=(K.afk.token or 0)+1
    if K.idleConnection then K.idleConnection:Disconnect() K.idleConnection=nil end
end
function K.startAntiAfk()
    K.stopAntiAfk()
    K.afk.enabled=true
    local token=K.afk.token
    K.idleConnection=P.Idled:Connect(function()
        if K.afk.enabled then K.afkPulse('Idled') end
    end)
    task.spawn(function()
        while K.afk.enabled and token==K.afk.token do
            K.afkPulse('60-second keepalive')
            task.wait(60)
        end
    end)
    return true
end
local previousStart=K.start
function K.start()
    K.startAntiAfk()
    return previousStart()
end
return 'Independent proactive AntiAFK installed'
