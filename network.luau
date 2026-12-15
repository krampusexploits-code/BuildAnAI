local K=Kestrel
function K.reserveRouterPorts()
    local router=K.lot().Building:FindFirstChild('Router',true)
    if not router then return end
    local needed,free=0,0
    for _,rack in ipairs(K.racks()) do
        local port=rack:FindFirstChild('Port_Up1',true)
        if rack:GetAttribute('Bolted') and port and not port:GetAttribute('Plugged') then needed+=1 end
    end
    for _,p in ipairs(K.ports(router,'Source')) do if p:GetAttribute('PortType')=='Net' and not p:GetAttribute('Plugged') then free+=1 end end
    if needed<=free then return end
    for _,port in ipairs(K.ports(router,'Source')) do
        local endUid=port:GetAttribute('Plugged')
        if endUid and needed>free and port:GetAttribute('PortType')=='Net' then
            local plug=K.find(endUid)
            local cable=plug and K.find(plug:GetAttribute('Cable'))
            local other=cable and (plug:GetAttribute('End')=='A' and cable:FindFirstChild('EndB') or cable:FindFirstChild('EndA'))
            local path=other and other:GetAttribute('Port')
            local target=path and K.find(path:match('^[^/]+'))
            if target and target:GetAttribute('HostKind')=='Machine' and not target:GetAttribute('Rail') then
                local best,bestRack,distance
                for _,rack in ipairs(K.racks()) do
                    if rack:GetAttribute('Uplinked') then
                        for _,candidate in ipairs(K.ports(rack,'Source')) do
                            if candidate:GetAttribute('PortType')=='Net' and not candidate:GetAttribute('Plugged') then
                                local d=(candidate.WorldPosition-other:GetPivot().Position).Magnitude
                                if d+1<(cable:GetAttribute('Length') or 0) and (not distance or d<distance) then best=candidate bestRack=rack distance=d end
                            end
                        end
                    end
                end
                if best then
                    K.near(plug)
                    local ok,code=K.call('PowerIntent','Take',endUid)
                    if not ok then error('Router rebalance take: '..tostring(code)) end
                    K.near(best.WorldPosition)
                    ok,code=K.call('PowerIntent','Plug',endUid,bestRack,best.Name:sub(6))
                    K.note('Move legacy PC to rack switch',ok,code)
                    if not ok then error('Router rebalance plug: '..tostring(code)) end
                    free+=1
                end
            end
        end
    end
end
local previousRackFeeds=K.rackFeeds
function K.rackFeeds()
    K.reserveRouterPorts()
    return previousRackFeeds()
end
local previousGeneralFeeds=K.generalFeeds
function K.generalFeeds()
    K.reserveRouterPorts()
    return previousGeneralFeeds()
end
return 'Router port allocator installed'
