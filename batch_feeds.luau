local K=Kestrel
function K.feedBatches()
    local groups={}
    local function add(host,sink,rack,rank)
        if K.portConnected(sink) then return end
        local source=K.sourceFor(sink,rack)
        if not source then return end
        local key=tostring(rank)..':'..source.cable
        groups[key]=groups[key] or {id=source.cable,entries={}}
        table.insert(groups[key].entries,{host=host,sink=sink,rack=rack})
    end
    for _,rack in ipairs(K.racks()) do
        if rack:GetAttribute('Bolted') then
            local planned={}
            local sinks=K.ports(rack,'Sink')
            for _,p in ipairs(sinks) do if K.portConnected(p) then planned[p:GetAttribute('PortType')]=true end end
            for _,p in ipairs(sinks) do
                local kind=p:GetAttribute('PortType')
                if not planned[kind] then
                    add(rack,p,nil,(kind=='Power' or kind=='Power208') and 1 or kind=='Coolant' and 5 or 3)
                    planned[kind]=true
                end
            end
        end
        if K.cooperate then K.cooperate() end
    end
    for _,node in ipairs(K.nodes()) do
        local rack=K.find(node:GetAttribute('On'))
        if rack and node:GetAttribute('Rail') then
            for _,sink in ipairs(K.ports(node,'Sink')) do
                local kind=sink:GetAttribute('PortType')
                add(node,sink,rack,(kind=='Power' or kind=='Power208') and 2 or 4)
            end
        end
        if K.cooperate then K.cooperate() end
    end
    local keys={}
    for key in pairs(groups) do table.insert(keys,key) end
    table.sort(keys)
    K.feedBatchHistory=K.feedBatchHistory or {}
    for _,key in ipairs(keys) do
        local group=groups[key]
        K.stage='Connecting '..#group.entries..' '..group.id..' leads as one batch'
        K.batchCablePass=true
        local connected=0
        local ok,err=pcall(function()
            for _,entry in ipairs(group.entries) do
                if K.connectPort(entry.host,entry.sink,entry.rack) then connected+=1 end
            end
        end)
        K.batchCablePass=false
        local released,releaseError=pcall(K.releaseHeldBox)
        table.insert(K.feedBatchHistory,{time=os.time(),id=group.id,planned=#group.entries,connected=connected,ok=ok and released})
        if #K.feedBatchHistory>50 then table.remove(K.feedBatchHistory,1) end
        if not ok then error(err,0) end
        if not released then error(releaseError,0) end
        K.note('Cable batch '..group.id,true,tostring(connected)..'/'..#group.entries)
    end
end
return 'Connections grouped by cable type with one held supply box per batch'
