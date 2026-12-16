local K=Kestrel
K.startedAt=K.startedAt or os.time()
K.rackUpgradeHistory=K.rackUpgradeHistory or {}
K.failureEvents=K.failureEvents or {}
local function record(action,ok,code,stamp)
    if action=='Controller error' and not ok then
        K.lastFailureAt=math.max(K.lastFailureAt or 0,stamp)
        K.failureEvents[tostring(stamp)..':'..tostring(code)]=true
    elseif ok and type(action)=='string' and action:match('^Rack upgrade ') then
        local bay=action:sub(14)
        K.rackUpgradeHistory[bay]={time=stamp,target=tostring(code)}
        K.lastRackUpgradeAt=math.max(K.lastRackUpgradeAt or 0,stamp)
    end
end
for _,entry in ipairs(K.log) do record(entry.action,entry.ok,entry.code,entry.time) end
local previousNote=K.note
function K.note(action,ok,code)
    previousNote(action,ok,code)
    record(action,ok,code,os.time())
end
local previousStep=K.step
function K.step()
    local busy=K.actionActive
    local answer=table.pack(previousStep())
    if not busy then K.lastSuccessAt=os.time() end
    return table.unpack(answer,1,answer.n)
end
local previousStart=K.start
function K.start()
    if not K.running then K.startedAt=os.time() end
    return previousStart()
end
function K.stabilitySeconds()
    if not K.running or K.powerOutageActive or K.branchOutageActive then return 0 end
    return math.max(0,os.time()-math.max(K.startedAt or os.time(),K.lastFailureAt or 0,K.lastRackUpgradeAt or 0))
end
return 'Persistent failure and rack upgrade evidence installed'
