local K = Kestrel
K.log = K.log or {}
function K.note(action, ok, code)
    table.insert(K.log, {time=os.time(), action=action, ok=ok, code=tostring(code)})
    if #K.log > 100 then table.remove(K.log, 1) end
end
function K.tree(node)
    return game:GetService('HttpService'):JSONDecode(node:GetAttribute('MachineJson')).Case
end
function K.ensureAccessible(model)
    local chain={}
    local seen={}
    local current=model
    for _=1,16 do
        local parent=K.find(current:GetAttribute('On'))
        if not parent or seen[parent] then break end
        seen[parent]=true
        table.insert(chain,parent)
        current=parent
    end
    local Bulk=require(game.ReplicatedStorage.Shared.Core.Bulk)
    for i=#chain,1,-1 do
        local enclosure=chain[i]
        local role=Bulk.Role(enclosure:GetAttribute('PartId'))
        if (role=='Container' or role=='Pallet') and enclosure:GetAttribute('Open')==false then
            K.near(enclosure)
            local ok,code=K.call('PartIntent','OpenBox',enclosure:GetAttribute('Uid'))
            K.note('Open enclosing delivery',ok,code)
            if not ok and enclosure:GetAttribute('Open')~=true then error('Delivery enclosure access: '..tostring(code)) end
        end
    end
    return true
end
function K.unstackDelivery(box,depth)
    depth=depth or 0
    if depth>16 then return false end
    K.ensureAccessible(box)
    local role=require(game.ReplicatedStorage.Shared.Core.Bulk).Role(box:GetAttribute('PartId'))
    if (role=='Container' or role=='Pallet') and box:GetAttribute('Open')==false then
        K.near(box)
        local ok,code=K.call('PartIntent','OpenBox',box:GetAttribute('Uid'))
        K.note('Open bulk enclosure',ok,code)
        if not ok then error('Bulk enclosure: '..tostring(code)) end
    end
    if role=='Container' or role=='Pallet' then return true end
    for _,rider in ipairs(K.lot().Objects:GetChildren()) do
        if rider:GetAttribute('On')==box:GetAttribute('Uid') then
            if rider:GetAttribute('Rail') or rider:GetAttribute('Bolted') or rider:GetAttribute('State')~='Loose' then return false end
            if not K.unstackDelivery(rider,depth+1) then return false end
            local riderRole=require(game.ReplicatedStorage.Shared.Core.Bulk).Role(rider:GetAttribute('PartId'))
            if riderRole=='Pallet' or riderRole=='Container' then continue end
            local cf=K.storageSpot(rider)
            K.near(rider)
            K.lastPickup={uid=rider:GetAttribute('Uid'),id=rider:GetAttribute('PartId'),container=box:GetAttribute('Uid'),size=tostring(rider.Root.Size),distance=(game.Players.LocalPlayer.Character.HumanoidRootPart.Position-rider:GetPivot().Position).Magnitude,position=tostring(game.Players.LocalPlayer.Character.HumanoidRootPart.Position),target=tostring(rider:GetPivot().Position)}
            local ok,code=K.call('PartIntent','Take',rider:GetAttribute('Uid'))
            if not ok then error('Unstack delivery pickup: '..tostring(code)) end
            K.approachPlacement(rider,cf)
            ok,code=K.call('PartIntent','PutDown',rider:GetAttribute('Uid'),cf)
            K.note('Unstack delivery '..rider:GetAttribute('Uid'),ok,code)
            if not ok then error('Unstack delivery placement: '..tostring(code)) end
        end
    end
    return true
end
function K.openBoxes()
    for pass=1,4 do
    local opened=0
    local bin=K.lot().Building:FindFirstChild('RecycleBin')
    for _,box in ipairs(K.lot().Objects:GetChildren()) do
        if bin and box:GetAttribute('Kind')=='Box' and box:GetAttribute('Flat')==true and (not K.recycleRetry or (K.recycleRetry[box:GetAttribute('Uid')] or 0)<=os.time()) then
            local covered=false
            for _,rider in ipairs(K.lot().Objects:GetChildren()) do if rider:GetAttribute('On')==box:GetAttribute('Uid') then covered=true break end end
            if not covered then
                K.near(box)
                local ok=K.call('PartIntent','Take',box:GetAttribute('Uid'))
                if ok then
                    K.approachPlacement(box,bin:GetPivot())
                    local recycled,code=K.call('PartIntent','Recycle')
                    if recycled or not K.find(box:GetAttribute('Uid')) then
                        opened+=1
                    else
                        K.recycleRetry=K.recycleRetry or {}
                        K.recycleRetry[box:GetAttribute('Uid')]=os.time()+60
                        if box:GetAttribute('State')=='Held' then K.dropBox(box,1) end
                        K.note('Recycle postponed',false,code)
                    end
                end
            end
        end
    end
    for _,box in ipairs(K.lot().Objects:GetChildren()) do
        if box:GetAttribute('Kind')=='Box' and box:GetAttribute('Flat')~=true and box:GetAttribute('Open')==true and box:GetAttribute('PartId')~='Box_Pallet' and not box:GetAttribute('Content') and (box:GetAttribute('Count') or 0)==0 then
            local covered=false
            for _,rider in ipairs(K.lot().Objects:GetChildren()) do if rider:GetAttribute('On')==box:GetAttribute('Uid') then covered=true break end end
            if not covered then
                K.near(box)
                local ok=K.call('PartIntent','Flatten',box:GetAttribute('Uid'))
                if ok then opened+=1 end
            end
        end
    end
    for _, box in ipairs(K.lot().Objects:GetChildren()) do
        if box:GetAttribute('Kind') == 'Box' and box:GetAttribute('Open') == false and box:GetAttribute('Contains')~='FiberDrum' and K.unstackDelivery(box) then
            K.near(box)
            local ok, code = K.call('PartIntent', 'OpenBox', box:GetAttribute('Uid'))
            K.note('OpenBox', ok, code)
            if ok then opened+=1 end
        end
    end
    if opened==0 then break end
    end
end
function K.install(id,node,path)
    K.ensureAccessible(node)
    local part
    local P=game.Players.LocalPlayer
    for _,v in ipairs(K.lot().Objects:GetChildren()) do
        if v:GetAttribute('State')=='Held' and v:GetAttribute('Holder')==P.UserId then
            if v:GetAttribute('PartId')~=id then return false,'HandsFull' end
            part=v
            break
        end
    end
    if not part then
        for _,v in ipairs(K.lot().Objects:GetChildren()) do
            if v:GetAttribute('PartId')==id and v:GetAttribute('State')=='Loose' then part=v break end
        end
    end
    if not part then return false,'NoStock' end
    local machine=game:GetService('HttpService'):JSONDecode(node:GetAttribute('MachineJson'))
    local fits,why=K.machine.Seat(machine,path,id)
    if not fits then
        if part:GetAttribute('State')=='Held' then K.dropBox(part,1) end
        return false,why
    end
    local uid=part:GetAttribute('Uid')
    if part:GetAttribute('State')~='Held' then
        if not K.unstackDelivery(part) then return false,'Covered' end
        K.closeReach(part)
        local ok,code=K.call('PartIntent','Take',uid)
        K.note('Take '..id,ok,code)
        if not ok then return false,code end
    end
    K.closeReach(node)
    local ok,code=K.call('PartIntent','Seat',uid,node:GetAttribute('Uid'),path)
    K.note('Seat '..path,ok,code)
    if not ok then error('Seat failed: '..tostring(code)) end
    return true
end
function K.nodes()
    local out={}
    for _,v in ipairs(K.lot().Objects:GetChildren()) do
        if v:GetAttribute('PartId')=='NodeN4' then table.insert(out,v) end
    end
    table.sort(out,function(a,b)
        local ay,by=a:GetPivot().Position.Y,b:GetPivot().Position.Y
        if math.abs(ay-by)>.01 then return ay>by end
        return a:GetAttribute('Uid')<b:GetAttribute('Uid')
    end)
    return out
end
function K.mountAll()
    for _,node in ipairs(K.nodes()) do
        if not node:GetAttribute('Rail') then
            local target,rail
            for _,rack in ipairs(K.lot().Objects:GetChildren()) do
                if rack:GetAttribute('PartId')=='RackR4' and rack:GetAttribute('Bolted') then
                    local used={}
                    for _,n in ipairs(K.nodes()) do
                        if n:GetAttribute('On')==rack:GetAttribute('Uid') then used[n:GetAttribute('Rail')]=true end
                    end
                    for i=1,4 do if not used[i] then target=rack rail=i break end end
                end
                if target then break end
            end
            if target then
                K.near(node)
                local ok,code=K.call('PartIntent','Take',node:GetAttribute('Uid'))
                if not ok then error('Mount take: '..tostring(code)) end
                K.near(target)
                ok,code=K.call('PartIntent','Rack',node:GetAttribute('Uid'),target:GetAttribute('Uid'),rail)
                K.note('Rack '..node:GetAttribute('Uid'),ok,code)
                if not ok then error('Rack: '..tostring(code)) end
            end
        end
    end
end
function K.dropBox(box,index)
    if box:GetAttribute('State')~='Held' then return true end
    local cf=K.storageSpot(box)
    K.approachPlacement(box,cf)
    local ok,code=K.call('PartIntent','PutDown',box:GetAttribute('Uid'),cf)
    K.note('DropBox '..box:GetAttribute('Uid'),ok,code)
    if not ok and box:GetAttribute('State')=='Held' then error('DropBox: '..tostring(code)) end
    return box:GetAttribute('State')~='Held'
end
function K.wire(kind, port, prefix, index)
    local box
    for _,v in ipairs(K.lot().Objects:GetChildren()) do
        if v:GetAttribute('Contains')==kind and (v:GetAttribute('Count') or 0)>0 then box=v break end
    end
    if not box then return end
    K.near(box)
    local ok,code=K.call('PartIntent','Take',box:GetAttribute('Uid'))
    if not ok then error('Wire box: '..tostring(code)) end
    for _,node in ipairs(K.nodes()) do
        local sink=node:FindFirstChild('Port_'..port,true)
        local rack=K.find(node:GetAttribute('On'))
        if sink and not sink:GetAttribute('Plugged') and rack and node:GetAttribute('Rail') then
            local source
            for _,p in ipairs(rack:GetDescendants()) do
                if p.Name:match('^Port_'..prefix..'%d+$') and not p:GetAttribute('Plugged') then
                    if not source or (p.WorldPosition-sink.WorldPosition).Magnitude < (source.WorldPosition-sink.WorldPosition).Magnitude then source=p end
                end
            end
            if source and (box:GetAttribute('Count') or 0)>0 then
                K.near(rack)
                local a,b,tail=K.call('PowerIntent','PlugFrom',box:GetAttribute('Uid'),rack,source.Name:sub(6))
                K.note('PlugFrom '..kind,a,b)
                if not a then error('PlugFrom: '..tostring(b)) end
                K.near(node)
                local c,d=K.call('PowerIntent','Plug',tail,node,port)
                K.note('Plug '..port,c,d)
                if not c then K.call('PowerIntent','PutBack') K.dropBox(box,index) error('Plug: '..tostring(d)) end
            end
        end
    end
    K.dropBox(box,index)
end
function K.minimum()
    K.openBoxes()
    for _,node in ipairs(K.nodes()) do
        local sockets=K.tree(node).Sockets or {}
        if sockets.Board and not (sockets.Board.Sockets or {}).Ram1 then K.install('Ram128',node,'Board/Ram1') end
        if not sockets.Fan1 then K.install('FanModule',node,'Fan1') end
        if not sockets.Gpu1 then K.install('GpuDatacenter',node,'Gpu1') end
        if not sockets.Drive1 then K.install('DriveSled',node,'Drive1') end
    end
    K.mountAll()
    K.wire('PatchPower','Power','Pdu',1)
    K.wire('PatchNet','Net','Net',2)
    for _,node in ipairs(K.nodes()) do
        if not node:GetAttribute('Running') then
            K.near(node)
            local ok,code=K.call('PartIntent','Power',node:GetAttribute('Uid'))
            K.note('Power '..node:GetAttribute('Uid'),ok,code)
        end
    end
end
return 'Repair helpers installed'
