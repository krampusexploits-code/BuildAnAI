local K=Kestrel
local P=game.Players.LocalPlayer
function K.restoreBranchBreakers(panel)
    local circuits={}
    local activeJob=P:GetAttribute('ContractorJob')
    local working=P:GetAttribute('ContractorPhase')=='Working'
    local job=activeJob and require(game.ReplicatedStorage.Balancing.Core.Contractor).Jobs[activeJob]
    local intentional={}
    if working and job then for _,id in ipairs(job.Circuits or {}) do intentional[id]=true end end
    for key,value in pairs(panel:GetAttributes()) do
        local circuit=tonumber(key:match('^Breaker(%d+)On$'))
        if circuit and circuit~=1 and value==false and not intentional[circuit] and (panel:GetAttribute('Breaker'..circuit..'Capacity') or 0)>0 then
            table.insert(circuits,circuit)
        end
    end
    table.sort(circuits)
    if #circuits==0 then K.branchOutageActive=false return true end
    if not K.branchOutageActive then K.note('Controller error',false,'Installed branch breaker is off: '..table.concat(circuits,',')) end
    K.branchOutageActive=true
    K.branchRetryAfter=K.branchRetryAfter or {}
    local waiting=false
    for _,circuit in ipairs(circuits) do
        local prefix='Breaker'..circuit
        local lever=panel:FindFirstChild(prefix,true)
        local feed=panel:GetAttribute(prefix..'Feed')
        local blocked=not lever or feed and panel:GetAttribute('Breaker'..feed..'On')==false
        if working and job then
            for _,id in ipairs(job.Circuits or {}) do if id==circuit then blocked=true end end
        end
        if blocked or os.time()<(K.branchRetryAfter[circuit] or 0) then
            waiting=true
        else
            K.near(lever)
            if panel:GetAttribute(prefix..'On')==false then
                local ok,code=K.call('BreakerIntent',circuit,true)
                if not ok and code=='TooFar' and K.alternateReach then
                    K.alternateReach(lever,1)
                    if panel:GetAttribute(prefix..'On')==false then ok,code=K.call('BreakerIntent',circuit,true) end
                end
                task.wait(.3)
                local restored=panel:GetAttribute(prefix..'On')==true
                K.note('Restore branch breaker '..circuit,restored,code)
                K.lastBreakerRecovery={circuit=circuit,time=os.time(),restored=restored}
                if restored then
                    K.lastFailureAt=os.time()
                    K.branchRetryAfter[circuit]=nil
                else
                    waiting=true
                    K.branchRetryAfter[circuit]=os.time()+15
                end
            end
        end
    end
    K.branchOutageActive=waiting
    if waiting then K.stage='Waiting for branch breaker restoration' end
    return not waiting
end
function K.maintainPower()
    local panel=K.lot().Building:FindFirstChild('Panel')
    if not panel or panel:GetAttribute('Breaker1On')==nil then return true end
    local on=panel:GetAttribute('Breaker1On')
    local capacity=panel:GetAttribute('Breaker1Capacity') or P:GetAttribute('SiteCapacity') or 0
    if not on then
        K.powerTripObserved=true
        if not K.powerOutageActive then
            K.powerOutageActive=true
            K.note('Controller error',false,'Main electrical feed is off; restoring and checking capacity')
        end
        if K.tier()=='BigWarehouse' and capacity<4000000 then
            local can=require(game.ReplicatedStorage.Shared.Core.Contractor).CanOrder('Service4',{Loaded=true,Premises=K.tier(),Owned=P:GetAttribute('ContractorOwned') or '',Active=P:GetAttribute('ContractorJob'),Cash=K.data().Economy.Cash-100000})
            if can then
                local ok,code=K.call('ContractorIntent','Order','Service4')
                K.note('Upgrade electrical service after feed outage',ok,code)
            end
        end
        if P:GetAttribute('ContractorJob')=='Service4' and P:GetAttribute('ContractorPhase')=='Working' then
            K.stage='Electrical service upgrade in progress'
            return false
        end
        local lever=panel:FindFirstChild('Breaker1',true)
        K.near(lever or panel)
        local ok,code=K.call('BreakerIntent',1,true)
        K.note('Restore main feed',ok,code)
        task.wait(.3)
        on=panel:GetAttribute('Breaker1On')
        if not on then K.stage='Waiting for main feed restoration: '..tostring(code) return false end
    end
    if K.powerOutageActive then
        K.powerOutageActive=false
        K.lastFailureAt=os.time()
        K.note('Main electrical feed restored',true,capacity)
    end
    if not K.restoreBranchBreakers(panel) then return false end
    K.peakMainWatts=math.max(K.peakMainWatts or 0,panel:GetAttribute('Breaker1Watts') or 0)
    return true
end
return 'Main feed recovery and service escalation installed'
