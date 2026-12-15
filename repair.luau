local K = Kestrel
K.log = K.log or {}
function K.note(action, ok, code)
    table.insert(K.log, {time=os.time(), action=action, ok=ok, code=tostring(code)})
    if #K.log > 100 then table.remove(K.log, 1) end
end
function K.tree(node)
    return game:GetService('HttpService'):JSONDecode(node:GetAttribute('MachineJson')).Case
end
function K.openBoxes()
    for pass=1,4 do
    local opened=0
    local bin=K.lot().Building:FindFirstChild('RecycleBin')
    for _,box in ipairs(K.lot().Objects:GetChildren()) do
        if bin and box:GetAttribute('Kind')=='Box' and box:GetAttribute('Flat')==true then
            local covered=false
            for _,rider in ipairs(K.lot().Objects:GetChildren()) do if rider:GetAttribute('On')==box:GetAttribute('Uid') then covered=true break end end
            if not covered then
                K.near(box)
                local ok=K.call('PartIntent','Take',box:GetAttribute('Uid'))
                if ok then
                    K.near(bin)
                    local recycled,code=K.call('PartIntent','Recycle')
                    if not recycled then error('Recycle: '..tostring(code)) end
                    opened+=1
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
        if box:GetAttribute('Kind') == 'Box' and box:GetAttribute('Open') == false then
            K.near(box)
            local ok, code = K.call('PartIntent', 'OpenBox', box:GetAttribute('Uid'))
            K.note('OpenBox', ok, code)
            if ok then opened+=1 end
        end
    end
    if opened==0 then break end
    end
end
function K.install(id, node, path)
    local part
    for _, v in ipairs(K.lot().Objects:GetChildren()) do
        if v:GetAttribute('PartId') == id and v:GetAttribute('State') == 'Loose' then part=v break end
    end
    if not part then return false, 'NoStock' end
    local uid=part:GetAttribute('Uid')
    K.near(part)
    local ok, code=K.call('PartIntent','Take',uid)
    K.note('Take '..id,ok,code)
    if not ok then return false,code end
    K.near(node)
    ok,code=K.call('PartIntent','Seat',uid,node:GetAttribute('Uid'),path)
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
    local origin=K.lot().Origin.Position
    local pos=origin+Vector3.new(18+index*2,.2+box.Root.Size.Y/2+.01,50)
    K.near(pos)
    local ok,code=K.call('PartIntent','PutDown',box:GetAttribute('Uid'),CFrame.new(pos))
    K.note('DropBox',ok,code)
    if not ok then error('DropBox: '..tostring(code)) end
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
