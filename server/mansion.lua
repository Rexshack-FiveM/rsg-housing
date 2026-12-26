-- Mansions: how they are decorated, the lift, the bar and the cars that stand in the garage.
local core, fail = H.core, H.fail
local M = Config.Mansion
local drank, asked = {}, {} -- [src] = GetGameTimer() of the last drink and of the last list of cars

local function mansionOf(id) return Config.Homes[id] and Config.Interiors[Config.Homes[id].interior].mansion end

local function allowed(group, value)
    for _, g in ipairs(M.Looks) do
        if g.name == group then
            for _, option in ipairs(g.options) do if option == value then return true end end
        end
    end
    return false
end

-- { style, wallpaper, tint, season, pet } of a mansion, nil for other homes. What was never chosen, or no longer exists, is the first option.
function H.lookOf(id)
    if not mansionOf(id) then return nil end
    local saved, look = H.homes[id].look or {}, {}
    for _, g in ipairs(M.Looks) do look[g.name] = allowed(g.name, saved[g.name]) and saved[g.name] or g.options[1] end
    return look
end

Callback.register('decorate', function(src, id, group, value)
    local cid, err = H.who(src)
    if not cid then return fail(err) end
    local row = H.homes[id]
    if not row or row.cid ~= cid or not mansionOf(id) or type(group) ~= 'string' or not allowed(group, value) then return fail('err_generic') end
    local look = H.lookOf(id)
    look[group] = value
    row.look = look
    H.save(row)
    for who, at in pairs(H.inside) do if at.home == id then TriggerClientEvent('rsg-housing:client:look', who, id, look) end end
    return { ok = true }
end)

-- The mansion a player is in, when they can do something there and stand within 5 metres of one of the places.
local function at(src, places, get)
    local cid, err = H.who(src)
    local where = H.inside[src]
    local m = where and mansionOf(where.home)
    if not cid or not m then return nil, err or 'err_generic' end
    local pos = H.posOf(src)
    for _, p in ipairs(places) do
        if pos and #(pos - MansionPoint(m.house, get and get(p) or p, 1.0)) <= 5.0 then return where.home end
    end
    return nil, 'err_far'
end

-- The client moves the player; this only checks it and tells the anti-cheat.
Callback.register('lift', function(src, to)
    if not M.Lift[math.tointeger(to)] then return fail('err_generic') end
    local id, err = at(src, M.Lift, function(stop) return stop.at end)
    if not id then return fail(err) end
    if GetResourceState('rsg-anticheat') == 'started' then exports['rsg-anticheat']:Grace(src, 10) end
    return { ok = true }
end)

Callback.register('drink', function(src)
    local id, err = at(src, M.Bars)
    if not id then return fail(err) end
    if not H.taken(id) then return fail('err_generic') end -- the bar of an empty house is empty
    if drank[src] and GetGameTimer() - drank[src] < M.DrinkSeconds * 1000 then return fail('err_wait') end
    drank[src] = GetGameTimer()
    core:AddNeed(src, 'thirst', M.DrinkThirst)
    return { ok = true }
end)

-- The parked cars, to show them in the garage: { plate, model, build }. build is what rsg-customs put on the car.
Callback.register('bays', function(src)
    local where = H.inside[src]
    if not where or not mansionOf(where.home) then return fail('err_generic') end
    if asked[src] and GetGameTimer() - asked[src] < 3000 then return fail('err_wait') end
    asked[src] = GetGameTimer()
    local id, owners, cars = where.home, {}, {}
    for _, car in pairs(H.cars) do if car.home == id then owners[car.cid] = true end end
    if GetResourceState('rsg-dealership') == 'started' then
        local customs = GetResourceState('rsg-customs') == 'started'
        for cid in pairs(owners) do
            for _, c in ipairs(exports['rsg-dealership']:GetCars(cid) or {}) do
                if H.cars[c.plate] and H.cars[c.plate].home == id then
                    local ok, build = false, nil
                    if customs then ok, build = pcall(function() return exports['rsg-customs']:GetBuild(c.plate) end) end
                    cars[#cars + 1] = { plate = c.plate, model = c.model, build = ok and build or nil }
                end
            end
        end
    end
    table.sort(cars, function(a, b) return a.plate < b.plate end)
    return { ok = true, cars = cars }
end)

local function forget(src) drank[src], asked[src] = nil, nil end
AddEventHandler('playerDropped', function() forget(source) end)
AddEventHandler('rsg-core:server:playerUnloaded', forget)

-- No passers-by and no traffic in the grounds of a private world.
for id in pairs(Config.Homes) do if mansionOf(id) then SetRoutingBucketPopulationEnabled(H.world(id), false) end end
