local K=Kestrel
local P=game.Players.LocalPlayer
local Core=game.ReplicatedStorage.Shared.Core
local Balance=game.ReplicatedStorage.Balancing.Core
local Prebuilt=require(Core.Prebuilt)
local Moving=require(Core.Moving)
local Contractor=require(Core.Contractor)
local ContractorData=require(Balance.Contractor)
K.localUnlock=K.localUnlock or {}
function K.tier()
    local site=P:GetAttribute('SiteLive') or K.data().At or 'Street'
    local saved=(K.data().Sites or {})[site]
    return site~='Street' and saved and saved.Premises and saved.Premises.Tier or K.data().Premises.Tier
end
function K.allowed(unlock,ignoreHandBuilt)
    unlock=unlock or {}
    local tier=K.tier()
    local rank={Garage=1,Apartment=2,SmallWarehouse=3,BigWarehouse=4,DesertHall=5}
    if unlock.Premises and (rank[tier] or 0)<(rank[unlock.Premises] or 100) then return false end
    if unlock.Gen and (K.data().Training.Gen or 0)<unlock.Gen then return false end
    if not ignoreHandBuilt and unlock.HandBuilt and not K.localUnlock[unlock.HandBuilt] and not (K.data().HandBuilt or {})[unlock.HandBuilt] then return false end
    return true
end
function K.refreshProfiles()
    local profiles={}
    for _,group in ipairs(require(Core.Economy).Catalogue()) do
        for _,item in ipairs(group.Items or {}) do
            K.catalog[item.Id]=item
            local spec=Prebuilt.Item(item.Id)
            if spec then
                local machine=K.machine.Built(spec.Class)
                local summary=K.machine.Summary(machine)
                local bom={}
                local function walk(part,path)
                    table.insert(bom,{id=part.Id,path=path})
                    for slot,child in pairs(part.Sockets or {}) do walk(child,path=='' and slot or path..'/'..slot) end
                end
                walk(machine.Case,'')
                table.sort(bom,function(a,b)
                    local da,db=select(2,a.path:gsub('/','')),select(2,b.path:gsub('/',''))
                    if a.path=='' then return b.path~='' end
                    if b.path=='' then return false end
                    if da~=db then return da<db end
                    if a.path=='Board' then return true end
                    if b.path=='Board' then return false end
                    return a.path<b.path
                end)
                table.insert(profiles,{id=item.Id,class=spec.Class,caseId=machine.Case.Id,unlock=spec.Unlock,price=item.Price,summary=summary,bom=bom,machine=machine,rackId=summary.Liquid and 'RackR4L' or 'RackR4'})
            end
        end
    end
    table.sort(profiles,function(a,b) if a.summary.Compute==b.summary.Compute then return a.price<b.price end return a.summary.Compute>b.summary.Compute end)
    K.profiles=profiles
    K.preferred=nil
    for _,profile in ipairs(profiles) do if K.allowed(profile.unlock,true) then K.preferred=profile break end end
    K.lastCatalog=os.clock()
    K.catalogTier=K.tier()
end
function K.nodes()
    local out={}
    for _,v in ipairs(K.lot().Objects:GetChildren()) do
        local row=K.machine.Part(v:GetAttribute('PartId'))
        if row and row.Kind=='Case' and row.Form=='Server' then table.insert(out,v) end
    end
    table.sort(out,function(a,b)
        local ay,by=a:GetPivot().Position.Y,b:GetPivot().Position.Y
        if math.abs(ay-by)>.01 then return ay>by end
        return a:GetAttribute('Uid')<b:GetAttribute('Uid')
    end)
    return out
end
function K.racks()
    local out={}
    for _,v in ipairs(K.lot().Objects:GetChildren()) do if v:GetAttribute('Kind')=='Rack' then table.insert(out,v) end end
    return out
end
function K.profileFor(node)
    for _,profile in ipairs(K.profiles) do if profile.caseId==node:GetAttribute('PartId') then return profile end end
end
function K.hasPath(node,path)
    local part=K.tree(node)
    if path=='' then return part end
    for segment in path:gmatch('[^/]+') do part=(part.Sockets or {})[segment] if not part then return nil end end
    return part
end
function K.prototype(profile)
    if K.allowed(profile.unlock,false) then return true end
    local node
    for _,v in ipairs(K.nodes()) do if v:GetAttribute('PartId')==profile.caseId and not v:GetAttribute('Rail') then node=v break end end
    if not node then K.buy(profile.caseId,1,100000) return false end
    local missing={}
    for _,part in ipairs(profile.bom) do
        if part.path~='' and not K.hasPath(node,part.path) then missing[part.id]=(missing[part.id] or 0)+1 end
    end
    for id,count in pairs(missing) do
        local stock=0
        for _,v in ipairs(K.lot().Objects:GetChildren()) do
            if v:GetAttribute('PartId')==id and v:GetAttribute('State')=='Loose' then stock+=1 end
            if v:GetAttribute('Kind')=='Box' and v:GetAttribute('Contains')==id then
                stock+=(v:GetAttribute('Count') or 0)
                if v:GetAttribute('Open')==false and v:GetAttribute('Count')==nil and v:GetAttribute('PartId')~='Box_Pallet' then stock+=1 end
            end
        end
        if count>stock+K.pending(id) then K.buy(id,count-stock-K.pending(id),100000) end
    end
    for _,part in ipairs(profile.bom) do
        if part.path~='' and not K.hasPath(node,part.path) then
            local parent=part.path:match('^(.*)/[^/]+$') or ''
            if K.hasPath(node,parent) then K.install(part.id,node,part.path) end
        end
    end
    for _,part in ipairs(profile.bom) do if not K.hasPath(node,part.path) then return false end end
    return true
end
function K.mountAll()
    for _,node in ipairs(K.nodes()) do
        if not node:GetAttribute('Rail') then
            local profile=K.profileFor(node)
            local complete=true
            if profile then for _,part in ipairs(profile.bom) do if not K.hasPath(node,part.path) then complete=false break end end end
            if complete then
                local target,rail
                for _,rack in ipairs(K.racks()) do
                    local rackItem=K.catalog[rack:GetAttribute('PartId')]
                    local liquid=rackItem and rackItem.Row and rackItem.Row.Liquid==true or false
                    if rack:GetAttribute('Bolted') and liquid==(profile and profile.summary.Liquid==true or false) then
                        local used={}
                        for _,n in ipairs(K.nodes()) do if n:GetAttribute('On')==rack:GetAttribute('Uid') then used[n:GetAttribute('Rail')]=true end end
                        local row=K.catalog[rack:GetAttribute('PartId')]
                        local count=row and row.Row and row.Row.Rails or 4
                        for i=1,count do if not used[i] then target=rack rail=i break end end
                    end
                    if target then break end
                end
                if target then
                    K.near(node)
                    local ok,code=K.call('PartIntent','Take',node:GetAttribute('Uid'))
                    if not ok then error('Adaptive mount take: '..tostring(code)) end
                    K.near(target)
                    ok,code=K.call('PartIntent','Rack',node:GetAttribute('Uid'),target:GetAttribute('Uid'),rail)
                    if not ok then error('Adaptive rack: '..tostring(code)) end
                end
            end
        end
    end
end
function K.plan()
    local plan={machines={},running=0,draw=0,compute=0,ramMissingGB=0,airflowMissing=0,freeSlots=0,freeBays=0}
    for _,node in ipairs(K.nodes()) do
        local s=K.summary(node)
        local actual=node:GetAttribute('ComputeTF') or 0
        local row={uid=node:GetAttribute('Uid'),id=node:GetAttribute('PartId'),draw=s.Draw,baseCompute=s.Compute,actualCompute=actual,ramMissingGB=math.max(0,s.RamNeedGB-s.RamGB),airflowMissing=s.Fanless and 0 or math.max(0,s.Draw-s.Airflow),need=node:GetAttribute('Need')}
        table.insert(plan.machines,row)
        if node:GetAttribute('Running') then plan.running+=1 end
        plan.draw+=s.Draw
        plan.compute+=actual
        plan.ramMissingGB+=row.ramMissingGB
        plan.airflowMissing+=row.airflowMissing
    end
    local occupied={}
    for _,rack in ipairs(K.racks()) do
        occupied[rack:GetAttribute('Bay') or '']=true
        local used=0
        for _,n in ipairs(K.nodes()) do if n:GetAttribute('On')==rack:GetAttribute('Uid') and n:GetAttribute('Rail') then used+=1 end end
        local row=K.catalog[rack:GetAttribute('PartId')]
        plan.freeSlots+=math.max(0,(row and row.Row and row.Row.Rails or 4)-used)
    end
    local bays=K.lot().Building:FindFirstChild('RackBays')
    if bays then for _,bay in ipairs(bays:GetChildren()) do if bay:GetAttribute('Live') and not occupied[bay:GetAttribute('Bay')] then plan.freeBays+=1 end end end
    local t=K.lot().Building:FindFirstChild('Thermometer')
    plan.temp=t and t:GetAttribute('TempC') or 0
    plan.heat=t and t:GetAttribute('HeatWatts') or plan.draw
    plan.cooling=t and t:GetAttribute('CoolWatts') or 0
    plan.powerCapacity=P:GetAttribute('SiteCapacity') or 0
    plan.powerLoad=P:GetAttribute('SiteWatts') or plan.draw
    plan.best=K.preferred and K.preferred.id
    plan.newNodeDraw=K.preferred and K.preferred.summary.Draw or 0
    plan.coolingShortfall=math.max(0,plan.heat+plan.newNodeDraw-plan.cooling*.9)
    plan.powerShortfall=math.max(0,plan.powerLoad+plan.newNodeDraw-plan.powerCapacity*.9)
    K.lastPlan=plan
    return plan
end
function K.nextContractor(plan)
    local active=P:GetAttribute('ContractorJob')
    if active and active~='' then return end
    local owned=P:GetAttribute('ContractorOwned') or ''
    local candidates={}
    for index,id in ipairs(ContractorData.Order) do
        local row=ContractorData.Jobs[id]
        local can=Contractor.CanOrder(id,{Loaded=true,Premises=K.tier(),Owned=owned,Active=nil,Cash=K.data().Economy.Cash-100000})
        if can then
            local score=1000-index
            if plan.coolingShortfall>0 and (id:find('Chiller') or id:find('Loop')) then score+=4000 end
            if K.preferred and K.preferred.summary.Liquid and id:find('Loop') then score+=6000 end
            if plan.powerShortfall>0 and (id:find('Service') or id:find('Main')) then score+=8000 end
            if plan.freeBays>0 and not id:find('Loop') and plan.coolingShortfall<=0 and plan.powerShortfall<=0 then score-=2000 end
            if score>0 then table.insert(candidates,{id=id,score=score,price=row.Price}) end
        end
    end
    table.sort(candidates,function(a,b) if a.score==b.score then return a.price<b.price end return a.score>b.score end)
    if candidates[1] then
        local ok,code=K.call('ContractorIntent','Order',candidates[1].id)
        K.note('Adaptive contractor '..candidates[1].id,ok,code)
    end
end
K.refreshProfiles()
return 'Adaptive discovery, bill of materials, and resource planner installed'
