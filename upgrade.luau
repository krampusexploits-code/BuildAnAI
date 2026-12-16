local K=Kestrel
K.machine=require(game.ReplicatedStorage.Shared.Core.Machine)
function K.stock(id)
    for _,v in ipairs(K.lot().Objects:GetChildren()) do
        if v:GetAttribute('PartId')==id and v:GetAttribute('State')=='Loose' then return v end
    end
end
function K.summary(node)
    return K.machine.Summary(K.machine.Deserialise(game.HttpService:JSONDecode(node:GetAttribute('MachineJson'))))
end
function K.upgrade(node)
    local summary=K.summary(node)
    local canGpu=summary.Count.Gpu<4 and K.stock('GpuDatacenter')
    local needRam=summary.RamGB<summary.RamNeedGB and K.stock('Ram128')
    local needFan=summary.Airflow<summary.Draw and K.stock('FanModule')
    if not (canGpu or needRam or needFan) then return false end
    local uid=node:GetAttribute('Uid')
    local rack=K.find(node:GetAttribute('On'))
    local rail=node:GetAttribute('Rail')
    if not (rack and rail) then return false end
    local ends={}
    for _,name in ipairs({'Power','Net'}) do
        local port=node:FindFirstChild('Port_'..name,true)
        ends[name]=port and port:GetAttribute('Plugged')
    end
    K.recovery={node=uid,rack=rack:GetAttribute('Uid'),rail=rail,ends=ends}
    K.near(node)
    local ok,code=K.call('PartIntent','Take',uid)
    if not ok then error('Upgrade take: '..tostring(code)) end
    local origin=K.lot().Origin.Position
    local pos=origin+Vector3.new(8,.77,50)
    K.approachPlacement(node,CFrame.new(pos))
    ok,code=K.call('PartIntent','PutDown',uid,CFrame.new(pos))
    if not ok then error('Upgrade bench: '..tostring(code)) end
    for i=1,4 do
        if not (K.tree(node).Sockets or {})['Gpu'..i] then
            if not K.install('GpuDatacenter',node,'Gpu'..i) then break end
        end
    end
    summary=K.summary(node)
    for i=1,8 do
        if summary.RamGB>=summary.RamNeedGB then break end
        if not (K.tree(node).Sockets.Board.Sockets or {})['Ram'..i] then
            if not K.install('Ram128',node,'Board/Ram'..i) then break end
            summary=K.summary(node)
        end
    end
    for i=1,4 do
        if summary.Airflow>=summary.Draw then break end
        if not (K.tree(node).Sockets or {})['Fan'..i] then
            if not K.install('FanModule',node,'Fan'..i) then break end
            summary=K.summary(node)
        end
    end
    K.near(node)
    ok,code=K.call('PartIntent','Take',uid)
    if not ok then error('Restore take: '..tostring(code)) end
    K.approachRack(node,rack,rail)
    ok,code=K.call('PartIntent','Rack',uid,rack:GetAttribute('Uid'),rail)
    if not ok then error('Restore rack: '..tostring(code)) end
    for name,eid in pairs(ends) do
        local plug=K.find(eid)
        if plug then
            K.near(plug)
            ok,code=K.call('PowerIntent','Take',eid)
            if not ok then error('Restore cable take: '..tostring(code)) end
            K.near(node)
            ok,code=K.call('PowerIntent','Plug',eid,node,name)
            if not ok then error('Restore cable plug: '..tostring(code)) end
        end
    end
    K.near(node)
    ok,code=K.call('PartIntent','Power',uid)
    K.note('Upgraded '..uid,ok,code)
    if not ok then error('Restore power: '..tostring(code)) end
    K.recovery=nil
    return true
end
function K.upgradeAll()
    K.openBoxes()
    for _,n in ipairs(K.nodes()) do K.upgrade(n) end
end
return 'Upgrade helpers installed'
