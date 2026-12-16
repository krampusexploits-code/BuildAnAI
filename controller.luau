local K=Kestrel
local P=game:GetService('Players').LocalPlayer
K.running=false
K.stage='Ready'
K.lastError=nil
K.cycles=0
K.baseMoves=0
function K.fixGlitch()
    local kind=P:GetAttribute('Glitch')
    if kind=='LooseCord' then
        local target=K.find(P:GetAttribute('GlitchTarget'))
        if not target then
            for _,v in ipairs(K.lot():GetDescendants()) do if v:GetAttribute('Glitch')==true and v:GetAttribute('Kind')=='Plug' then target=v break end end
        end
        if target then
            K.near(target)
            local ok,code=K.call('PowerIntent','Take',target:GetAttribute('Uid'))
            K.note('Fix loose cord',ok,code)
        end
    elseif kind=='PowerBlip' then
        local circuit=tonumber(P:GetAttribute('GlitchTarget'))
        local panel=K.lot().Building:FindFirstChild('Panel')
        if circuit and panel then
            local p=panel:GetPivot().Position
            P.Character:PivotTo(CFrame.new(p.X,3.3,p.Z+3))
            task.wait(.25)
            local ok,code=K.call('BreakerIntent',circuit,true)
            K.note('Reset breaker',ok,code)
        end
    end
end
function K.train()
    local t=K.data().Training
    if t and t.Run then
        if t.Run.Active and t.Run.Paused then
            local ok,code=K.call('TrainingIntent','PauseRun',false)
            K.note('Resume training',ok,code)
        elseif not t.Run.Active and os.clock()-(K.lastTrainAsk or -100)>30 then
            K.lastTrainAsk=os.clock()
            local ok,code=K.call('TrainingIntent','StartRun')
            K.note('Start training',ok,code)
        end
    end
end
function K.moveWhenReady()
    if K.recovery then return end
    local job=P:GetAttribute('ContractorJob')
    local tier=K.tier()
    if tier=='BigWarehouse' or tier=='DesertHall' then return end
    local moving=require(game.ReplicatedStorage.Shared.Core.Moving)
    local nextTier=moving.Next(tier)
    local price=nextTier and moving.Price(nextTier)
    local run=K.data().Training.Run
    if price and K.data().Economy.Cash>=price+math.max(100,price*.01) and (not job or job=='') and not (run and run.Active) then
        local ok,code=K.call('PremisesIntent','Buy',nextTier)
        K.note('Move to '..nextTier,ok,code)
        if ok then K.baseMoves+=1 task.wait(5) end
    end
end
function K.step()
    K.cycles+=1
    if not P.Character or not P.Character:FindFirstChild('HumanoidRootPart') then K.stage='Waiting for character' return end
    K.stage='Maintaining doors and training'
    K.doors()
    K.fixGlitch()
    if K.relieveDock then K.relieveDock(4) end
    K.moveWhenReady()
    K.train()
    if K.refreshProfiles and (not K.lastCatalog or os.clock()-K.lastCatalog>60 or K.catalogTier~=K.tier()) then K.refreshProfiles() end
    if K.tier()=='Garage' or K.tier()=='Apartment' then K.earlyStep() return end
    if K.tier()~='SmallWarehouse' then
        K.advancedStep()
        return
    end
    K.stage='Checking cooling and power'
    K.contractors()
    local capacity=0
    for _,rack in ipairs(K.racks()) do if rack:GetAttribute('Bolted') then capacity+=4 end end
    local bays=K.lot().Building:FindFirstChild('RackBays')
    local maximum=bays and #bays:GetChildren()*4 or capacity
    local target=math.min(maximum,math.max(#K.nodes(),capacity))
    local cooled=K.ensureCooling(target)
    local thermometer=K.lot().Building:FindFirstChild('Thermometer')
    if thermometer and thermometer:GetAttribute('TempC')>28 then K.stage='Cooling room before expansion' return end
    if cooled and K.preferred and K.plan then
        local full=K.plan()
        local complete=full.freeSlots==0 and full.freeBays==0
        for _,node in ipairs(K.nodes()) do
            local summary=K.summary(node)
            if not node:GetAttribute('Running') or node:GetAttribute('PartId')~=K.preferred.caseId or summary.Compute<K.preferred.summary.Compute or summary.RamGB<summary.RamNeedGB or not summary.Fanless and summary.Airflow<summary.Draw then complete=false break end
        end
        if complete then K.stage=K.upgradeStatus and K.upgradeStatus() or 'Current hardware complete; saving for the next base' return end
    end
    K.stage='Unpacking and upgrading installed servers'
    K.openBoxes()
    if cooled then K.upgradeAll() end
    K.stage='Placing racks and connecting feeds'
    K.placeRacks()
    K.rackFeeds()
    K.mountAll()
    K.nodeFeeds()
    capacity=0
    for _,rack in ipairs(K.racks()) do
        if rack:GetAttribute('Bolted') and rack:GetAttribute('PduLive') and rack:GetAttribute('Uplinked') then capacity+=4 end
    end
    local missing=capacity-#K.nodes()-K.pending('NodeBuilt')
    if cooled and missing>0 then
        if K.ensureCooling(math.min(capacity,#K.nodes()+missing)) then K.buy('NodeBuilt',missing,100000) end
    end
    if K.plan then K.plan() end
    K.stage='Earning and training; expanding when funds arrive'
end
function K.createHud()
    local old=P.PlayerGui:FindFirstChild('KestrelAutopilot')
    if old then old:Destroy() end
    local gui=Instance.new('ScreenGui')
    gui.Name='KestrelAutopilot'
    gui.ResetOnSpawn=false
    gui.DisplayOrder=100
    local panel=Instance.new('Frame')
    panel.Size=UDim2.fromOffset(370,164)
    panel.Position=UDim2.new(0,20,1,-184)
    panel.BackgroundColor3=Color3.fromRGB(18,23,31)
    panel.BackgroundTransparency=.08
    panel.Parent=gui
    local corner=Instance.new('UICorner',panel)
    corner.CornerRadius=UDim.new(0,10)
    local title=Instance.new('TextLabel')
    title.BackgroundTransparency=1
    title.Position=UDim2.fromOffset(12,8)
    title.Size=UDim2.fromOffset(270,24)
    title.Font=Enum.Font.GothamBold
    title.TextSize=17
    title.TextXAlignment=Enum.TextXAlignment.Left
    title.TextColor3=Color3.fromRGB(117,229,169)
    title.Text='KESTREL AUTOPILOT'
    title.Parent=panel
    local stop=Instance.new('TextButton')
    stop.Position=UDim2.fromOffset(294,8)
    stop.Size=UDim2.fromOffset(64,24)
    stop.BackgroundColor3=Color3.fromRGB(104,43,43)
    stop.TextColor3=Color3.new(1,1,1)
    stop.Font=Enum.Font.GothamBold
    stop.TextSize=12
    stop.Text='STOP'
    stop.Parent=panel
    stop.Activated:Connect(function() K.userStopped=true K.running=false K.stage='Stopping after current action' end)
    local label=Instance.new('TextLabel')
    label.Position=UDim2.fromOffset(12,38)
    label.Size=UDim2.fromOffset(346,116)
    label.BackgroundTransparency=1
    label.Font=Enum.Font.Code
    label.TextSize=13
    label.TextColor3=Color3.fromRGB(220,228,240)
    label.TextXAlignment=Enum.TextXAlignment.Left
    label.TextYAlignment=Enum.TextYAlignment.Top
    label.TextWrapped=true
    label.Parent=panel
    gui.Parent=P.PlayerGui
    K.hud=gui
    task.spawn(function()
        while gui.Parent do
            local ok,err=pcall(function()
                local t=K.lot().Building:FindFirstChild('Thermometer')
                local text=string.format('$%.0f | +$%.0f/min\n%.0f TF | Room %.1f C\n',K.data().Economy.Cash,P:GetAttribute('IncomePerMin') or 0,P:GetAttribute('SiteCompute') or 0,t and t:GetAttribute('TempC') or 0)
                local run=K.data().Training.Run
                local rate=P:GetAttribute('RunRate') or 0
                if run and run.Active and rate>0 then text..=string.format('Gen %s: %.1f%% | ETA %.0f min\n',tostring(run.Gen),100*run.Done/run.Size,(run.Size-run.Done)/rate/60) end
                label.Text=text..K.stage..(K.lastError and ('\nERROR: '..K.lastError) or '')
            end)
            if not ok then label.Text='Waiting for game state: '..tostring(err) end
            task.wait(1)
        end
    end)
end
function K.start()
    if K.running then return false,'Already running' end
    K.userStopped=false
    K.running=true
    K.runToken=(K.runToken or 0)+1
    local token=K.runToken
    K.lastError=nil
    K.createHud()
    if not K.idleConnection then
        K.idleConnection=P.Idled:Connect(function()
            if K.running then pcall(function() game:GetService('VirtualUser'):CaptureController() game:GetService('VirtualUser'):ClickButton2(Vector2.new(0,0)) end) end
        end)
    end
    task.spawn(function()
        local failures=0
        while K.running and token==K.runToken do
            local ok,err=pcall(K.step)
            if ok then
                failures=0
                K.lastError=nil
            else
                failures+=1
                K.lastError=tostring(err)
                K.stage='Blocked; preserving current state'
                K.note('Controller error',false,err)
                if K.recovery or failures>=2 then K.running=false break end
            end
            task.wait(ok and 10 or 30)
        end
        if not K.lastError then K.stage='Stopped' end
    end)
    return true,'Started'
end
return 'Controller installed; call Kestrel.start()'
