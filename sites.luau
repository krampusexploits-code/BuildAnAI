local K=Kestrel
local P=game.Players.LocalPlayer
local Core=game.ReplicatedStorage.Shared.Core
local Balance=game.ReplicatedStorage.Balancing.Core
local Build=require(Core.Build)
local BuildData=require(Balance.Build)
local Architect=require(Balance.Architect)
local Choices=require(Core.ArchitectChoice)
local Fiber=require(Balance.Fiber)
function K.approachDrawingTable()
    local tableModel=K.lot().Building:FindFirstChild(Architect.Instances.Table,true)
    local top=tableModel and tableModel:FindFirstChild(Architect.Instances.Top,true)
    if not top then K.stage='Waiting for the control room drawing table' return false end
    local root=P.Character and P.Character:FindFirstChild('HumanoidRootPart')
    if not root or (root.Position-top.Position).Magnitude>4 then
        K.near(top.Position+Vector3.new(0,-3,3.8))
        task.wait(1)
    end
    return true
end
function K.architectCoffee()
    local now=workspace:GetServerTimeNow()
    if now<(K.coffeeRetryAt or 0) or (P:GetAttribute(Architect.Attributes.CoffeeUntil) or 0)>now+10 then return false end
    local coffee=K.lot():FindFirstChild('Coffee')
    local machine=coffee and coffee:FindFirstChild('Machine')
    if not machine then return false end
    local held,full
    for _,mug in ipairs(coffee:GetChildren()) do
        if mug:GetAttribute('Kind')=='Mug' then
            if mug:GetAttribute('State')=='Held' and mug:GetAttribute('Holder')==P.UserId then held=mug end
            if (mug:GetAttribute('Fill') or 0)>0 and mug:GetAttribute('State')=='Loose' then full=mug end
        end
    end
    for _,item in ipairs(K.lot().Objects:GetChildren()) do
        if item:GetAttribute('State')=='Held' and item:GetAttribute('Holder')==P.UserId then return false end
    end
    if not held and full then
        K.near(full)
        task.wait(.8)
        local ok,code=K.call('CoffeeIntent','Take',full:GetAttribute('Uid'))
        K.note('Take architect coffee',ok,code)
        if not ok then K.coffeeRetryAt=now+15 return false end
        held=full
    end
    if held and (held:GetAttribute('Fill') or 0)>0 then
        if not K.approachDrawingTable() then return false end
        local ok,code=K.call('ArchitectIntent','Coffee')
        local verified=ok and (P:GetAttribute(Architect.Attributes.CoffeeUntil) or 0)>now
        K.note('Deliver architect coffee',verified,code)
        if not verified then K.coffeeRetryAt=now+15 end
        return verified
    end
    if machine:GetAttribute('State')=='Idle' then
        K.near(machine)
        task.wait(.8)
        local ok,code=K.call('CoffeeIntent','Brew')
        K.note('Brew architect coffee',ok,code)
        if not ok then K.coffeeRetryAt=now+15 end
        return ok
    end
    return false
end
function K.siteProgress()
    if K.recovery then return end
    local save=K.data()
    local desert=(save.Sites or {}).Desert
    if not desert then return end
    if not Build.Owned(desert.Owned) then
        local can=Build.CanBuyLand(desert.Owned,save.Premises.Tier,save.Economy.Cash,BuildData,require(Balance.Moving).Order,save.Training.Gen)
        if can and save.Economy.Cash>=BuildData.Land.Price+Architect.Fee+1000000000 then
            local ok,code=K.call('BuildIntent','BuyLand')
            K.note('Buy desert land',ok,code)
        end
        return
    end
    local plans=desert.Plans or {}
    if not Build.Owned(plans.Hired) then
        if save.Economy.Cash>Architect.Fee+1000000000 then
            if not K.approachDrawingTable() then return end
            local ok,code=K.call('ArchitectIntent','Hire')
            K.note('Hire architect',ok,code)
        end
        return
    end
    local decision=P:GetAttribute(Architect.Attributes.Decision)
    if type(decision)=='string' and decision~='' then
        local row=Choices.Decision(decision)
        if row and row.Options and row.Options[1] then
            local pick=row.Arlo or row.Options[1].Id
            if not K.approachDrawingTable() then return end
            local ok,code=K.call('ArchitectIntent','Decide',decision,pick)
            K.note('Architect decision '..decision,ok,code)
        end
        return
    end
    local plansDone=Build.Owned(plans.Done) or P:GetAttribute(Architect.Attributes.Done)==true
    if not plansDone then K.architectCoffee() return end
    if not Build.Open(desert.Build,BuildData) then
        local can,_,phase=Build.CanStart(desert.Build,BuildData,save.Economy.Cash,desert.Owned,plansDone)
        if can then
            local selected=nil
            for _,crew in ipairs(BuildData.Crew.Steps) do
                local duration=Build.PhaseSeconds(phase,crew,BuildData)
                local wage=BuildData.Crew.WagePerWorkerPerMin*crew*duration/60
                local materials=BuildData.Phases[phase].Materials
                if save.Economy.Cash>=materials+wage+1000000000 then selected=crew end
            end
            if not selected then return end
            if not K.approachDrawingTable() then return end
            local ok,code=K.call('BuildIntent','Start',selected)
            K.note('Build phase '..tostring(phase),ok,code)
        end
        return
    end
    if (P:GetAttribute('SiteLive') or save.At)~='Desert' then
        local center=require(Balance.Sites).Sites.Desert.Center
        pcall(function() P:RequestStreamAroundAsync(center,5) end)
        local region=workspace:FindFirstChild('Desert')
        local lots=region and region:FindFirstChild('Lots')
        if lots then
            for _,lot in ipairs(lots:GetChildren()) do
                if lot:GetAttribute('OwnerUserId')==P.UserId and lot:FindFirstChild('Origin') then
                    P.Character:PivotTo(lot.Origin.CFrame*CFrame.new(0,3.3,12))
                    task.wait(2)
                    K.refreshProfiles()
                    K.note('Visit desert site',P:GetAttribute('SiteLive')=='Desert',P:GetAttribute('SiteLive'))
                    break
                end
            end
        end
    end
end
function K.fiberRows()
    if K.tier()~='DesertHall' or not K.preferred or not K.machine.Part(K.preferred.caseId).NetPort then return end
    local names=Fiber.Names
    local runs=K.lot().Building:FindFirstChild(names.Runs,true)
    if not runs then return end
    for _,row in ipairs(runs:GetChildren()) do
        if row.Name:sub(1,#names.RowPrefix)==names.RowPrefix and row:GetAttribute(Fiber.Attributes.Laid)~=true then
            local drum=K.stock(Fiber.Drum)
            if not drum then K.buy(Fiber.Drum,1,1000000) return end
            local letter=row.Name:sub(#names.RowPrefix+1)
            local head=row:FindFirstChild(names.HeadBox,true) or row:FindFirstChild(names.Head,true)
            local finish=row:FindFirstChild(names.EndBox,true) or row:FindFirstChild(names.End,true)
            if not head or not finish then return end
            local points={}
            for _,point in ipairs(row:GetDescendants()) do
                local number=tonumber(point.Name:match('^'..names.PathPrefix..'(%d+)$'))
                if number and (point:IsA('Attachment') or point:IsA('BasePart')) then table.insert(points,{index=number,position=point:IsA('Attachment') and point.WorldPosition or point.Position}) end
            end
            table.sort(points,function(a,b) return a.index<b.index end)
            if #points<2 then return end
            K.near(drum)
            local ok,code=K.call('PartIntent','Take',drum:GetAttribute('Uid'))
            if not ok then error('Fiber drum: '..tostring(code)) end
            K.near(head)
            ok,code=K.call('FiberIntent','Start',drum:GetAttribute('Uid'),letter)
            if not ok then error('Fiber start: '..tostring(code)) end
            K.stage='Laying fiber row '..letter
            local floor=K.lot().Origin.Position.Y+3.3
            for i=2,#points do
                local from,to=points[i-1].position,points[i].position
                local steps=math.max(1,math.ceil((to-from).Magnitude/4))
                for step=1,steps do
                    if not K.running then K.call('FiberIntent','Cancel') return end
                    if K.waitForAutomation then K.waitForAutomation() end
                    local p=from:Lerp(to,step/steps)
                    P.Character:PivotTo(CFrame.new(p.X,floor,p.Z))
                    task.wait(.3)
                end
            end
            K.near(finish)
            ok,code=K.call('FiberIntent','Finish',drum:GetAttribute('Uid'),letter)
            K.note('Fiber row '..letter,ok,code)
            if not ok then error('Fiber finish: '..tostring(code)) end
            return
        end
    end
end
local previousStep=K.step
function K.step()
    K.siteProgress()
    if K.tier()=='DesertHall' then K.fiberRows() end
    return previousStep()
end
return 'Land, architecture, phased construction, site discovery and fiber handlers installed'
