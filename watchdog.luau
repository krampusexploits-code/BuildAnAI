local K=Kestrel
K.watchdog=K.watchdog or {restarts=0}
function K.recoverableFailure(message)
    if type(message)~='string' then return false end
    for _,code in ipairs({'TooFar','HandsFull','Covered','Shut','Restoring','Busy','NotLoaded','Character is not ready'}) do
        if message:find(code,1,true) then return true end
    end
    return false
end
function K.shouldRestart()
    if K.running or K.userStopped or K.actionActive or not K.recoverableFailure(K.lastError) then return false end
    if K.recovery and K.recovery.kind~='rack' and K.recovery.kind~='cord' then return false end
    return os.time()>=(K.watchdog.nextRetryAt or 0)
end
function K.stop()
    K.userStopped=true
    K.running=false
    K.stage='Stopping after current action'
end
local previousStart=K.start
function K.start(...)
    if not K.running then K.userStopped=false end
    return previousStart(...)
end
function K.startRecoveryWatchdog()
    K.watchdog.enabled=true
    K.watchdog.token=(K.watchdog.token or 0)+1
    local token=K.watchdog.token
    task.spawn(function()
        while K.watchdog.enabled and token==K.watchdog.token do
            if K.shouldRestart() then
                K.watchdog.restarts+=1
                local delay=math.min(120,15*2^math.min(K.watchdog.restarts-1,3))
                K.watchdog.nextRetryAt=os.time()+delay
                K.watchdog.lastError=K.lastError
                K.watchdog.lastRestartAt=os.time()
                K.note('Retry after explicit temporary rejection',true,K.lastError)
                local ok,err=pcall(K.start)
                if not ok then K.lastError=tostring(err) end
            end
            task.wait(10)
        end
    end)
    return true
end
K.startRecoveryWatchdog()
return 'Backoff recovery for explicit temporary rejections; manual STOP is respected'
