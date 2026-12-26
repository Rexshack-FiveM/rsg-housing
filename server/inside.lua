-- Going in and out. Every home is its own world (routing bucket), so homes that share an interior never meet.
local core, fail = H.core, H.fail
local BUCKET = 30000
local inside = {} -- [src] = { home, at, till }: till is set for visitors who only look round
local rings = {}  -- [home id] = { src, at }: somebody at the door
H.inside = inside
function H.world(id) return BUCKET + id end

local function grace(src)
    if GetResourceState('rsg-anticheat') == 'started' then exports['rsg-anticheat']:Grace(src, 15) end
end

-- access: what the client may use in there. minutes: only for a while (visitors).
function H.enter(src, id, access, minutes)
    if inside[src] or GetPlayerRoutingBucket(src) ~= 0 then return false end
    core:Save(src) -- the place to come back to after a disconnect is the door
    inside[src] = { home = id, at = GetGameTimer(), till = minutes and GetGameTimer() + minutes * 60000 or nil }
    grace(src)
    SetPlayerRoutingBucket(src, BUCKET + id)
    TriggerClientEvent('rsg-housing:client:enter', src, id, access or false, minutes, H.lookOf(id))
    return true
end

function H.leave(src)
    local at = inside[src]
    if not at then return false end
    inside[src] = nil
    grace(src)
    pcall(function() exports['rsg-inventory']:CloseInventory(src) end)
    if GetPlayerRoutingBucket(src) == BUCKET + at.home then SetPlayerRoutingBucket(src, 0) end
    TriggerClientEvent('rsg-housing:client:leave', src, at.home)
    TriggerEvent('rsg-housing:server:left', src, at.home)
    return true
end

-- Somebody who was looking round has just become the owner or tenant.
function H.settle(src, id)
    local at = inside[src]
    if at and at.home == id then
        at.till = nil
        TriggerClientEvent('rsg-housing:client:access', src, H.access(core:GetCitizenId(src), id))
    end
end

-- The player is somewhere else already (hospital, logout, moved by staff): only tidy up.
local function clear(src)
    local at = inside[src]
    if not at then return end
    inside[src] = nil
    if GetPlayerRoutingBucket(src) == BUCKET + at.home then SetPlayerRoutingBucket(src, 0) end
    TriggerClientEvent('rsg-housing:client:gone', src)
    TriggerEvent('rsg-housing:server:left', src, at.home)
end

-- Everybody in a home who may not be there any more goes out.
function H.clearOut(id)
    for src, at in pairs(inside) do
        if at.home == id and not at.till and not H.access(core:GetCitizenId(src), id) then
            H.notify(src, 'moved_out', 'warn')
            H.leave(src)
        end
    end
end

AddEventHandler('rsg-core:server:respawned', clear)
AddEventHandler('rsg-core:server:playerUnloaded', clear)
AddEventHandler('playerDropped', function()
    local src = source
    local at = inside[src]
    inside[src] = nil
    if at then TriggerEvent('rsg-housing:server:left', src, at.home) end
end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src, at in pairs(inside) do
        if GetPlayerRoutingBucket(src) == BUCKET + at.home then SetPlayerRoutingBucket(src, 0) end -- the client puts itself outside when its half stops
    end
end)

CreateThread(function()
    while true do
        Wait(3000)
        local now = GetGameTimer()
        for src, at in pairs(inside) do
            local i = Config.Interiors[Config.Homes[at.home].interior]
            local pos, d = H.posOf(src), i.mansion and i.mansion.house or i.door
            if GetPlayerRoutingBucket(src) ~= BUCKET + at.home then clear(src)
            elseif pos and now - at.at > 20000 and #(pos - vector3(d.x, d.y, d.z)) > (i.mansion and Config.Mansion.Radius or 60.0) then clear(src)
            elseif at.till and now > at.till and core:IsDead(src) == false then
                H.notify(src, 'look_over', 'info')
                H.leave(src)
            end
        end
        for id, r in pairs(rings) do if now - r.at > 60000 then rings[id] = nil end end
    end
end)

---------------------------------------------------------------- requests
Callback.register('enter', function(src, id)
    local cid, err = H.who(src)
    if not cid then return fail(err) end
    local access = Config.Homes[id] and H.access(cid, id)
    if not access then return fail('err_key') end
    if not H.atDoor(src, id) then return fail('err_far') end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return fail('err_foot') end
    return H.enter(src, id, access) and { ok = true } or fail('err_generic')
end)

-- Anybody can look round a home that is free.
Callback.register('look', function(src, id)
    local cid, err = H.who(src)
    if not cid then return fail(err) end
    if not Config.Homes[id] or H.taken(id) then return fail('err_taken') end
    if not H.atDoor(src, id) then return fail('err_far') end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return fail('err_foot') end
    return H.enter(src, id, false, Config.LookMinutes) and { ok = true } or fail('err_generic')
end)

Callback.register('leave', function(src)
    local at, cid, err = inside[src], H.who(src) -- not in handcuffs
    if not cid then return fail(err) end
    if at and H.officer(src) then -- whoever is cuffed and next to the officer comes along
        local pos = H.posOf(src)
        for other, o in pairs(inside) do
            local p = other ~= src and o.home == at.home and H.held(other) and H.posOf(other)
            if p and pos and #(p - pos) < 5.0 then H.leave(other) end
        end
    end
    return H.leave(src) and { ok = true } or fail('err_generic')
end)

-- People at home who can open the door.
local function atHome(id)
    local list = {}
    for src, at in pairs(inside) do
        if at.home == id and not at.till and H.access(core:GetCitizenId(src), id) then list[#list + 1] = src end
    end
    return list
end

Callback.register('ring', function(src, id)
    local cid, err = H.who(src)
    if not cid then return fail(err) end
    if not Config.Homes[id] or not H.taken(id) then return fail('err_generic') end
    if not H.atDoor(src, id) then return fail('err_far') end
    local r = rings[id]
    if r and GetGameTimer() - r.at < 10000 then return fail('err_wait') end
    local people = atHome(id)
    if #people == 0 then return fail('err_nobody') end
    rings[id] = { src = src, at = GetGameTimer() }
    for _, to in ipairs(people) do
        H.notify(to, 'doorbell', 'info', H.nameOf(src))
        TriggerClientEvent('rsg-housing:client:bell', to)
    end
    return { ok = true, msg = 'rang' }
end)

Callback.register('admit', function(src)
    local at = inside[src]
    if not H.who(src) or not at or not H.access(core:GetCitizenId(src), at.home) then return fail('err_generic') end
    local r = rings[at.home]
    if not r or not H.who(r.src) or not H.atDoor(r.src, at.home) or GetVehiclePedIsIn(GetPlayerPed(r.src), false) ~= 0 then return fail('err_visitor') end
    rings[at.home] = nil
    -- A visitor stays as long as somebody who lives there likes; the hour is only a safety net.
    return H.enter(r.src, at.home, false, 60) and { ok = true } or fail('err_visitor')
end)

local function near(src, id, spot)
    local i, pos = Config.Interiors[Config.Homes[id].interior], H.posOf(src)
    return pos ~= nil and #(pos - i[spot]) <= 5.0
end

-- The home a player is in and lives in (or has the key of), at one of its spots.
local function resident(src, spot)
    local cid, err = H.who(src)
    local at = inside[src]
    if not cid then return nil, err end
    if not at or at.till or not H.access(cid, at.home) then return nil, 'err_key' end
    if not near(src, at.home, spot) then return nil, 'err_far' end
    return at.home
end

Callback.register('storage', function(src)
    local id, err = resident(src, 'storage')
    if not id then return fail(err) end
    return exports['rsg-inventory']:ForceOpenInventory(src, 'stash', H.stash(id)) and { ok = true } or fail('err_generic')
end)

Callback.register('wardrobe', function(src)
    local id, err = resident(src, 'wardrobe')
    if not id then return fail(err) end
    local ok, open = pcall(function() return exports['rsg-character']:OpenOutfits(src, 5) end)
    return ok and open and { ok = true } or fail('err_generic')
end)

---------------------------------------------------------------- for other resources
exports('GetHomeOf', function(src) return inside[tonumber(src)] and inside[tonumber(src)].home or nil end)

-- Shows a player round a home that is free or offered by its owner. The caller checked the distance and that the player agrees.
exports('Show', function(src, id, minutes)
    src = tonumber(src)
    local row = H.homes[id]
    if not row or (H.taken(id) and row.listed == 0) or not H.who(src) then return false end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return false end
    return H.enter(src, id, false, minutes or Config.LookMinutes)
end)
exports('Leave', function(src) return H.leave(tonumber(src)) end)
