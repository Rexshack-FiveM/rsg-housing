-- Garages. The cars themselves belong to rsg-dealership: a parked car is saved there and only its place is kept here.
local fail = H.fail
local busy = {}

local function dealership() return GetResourceState('rsg-dealership') == 'started' end

local function forgetCar(plate)
    if H.cars[plate] then
        H.cars[plate] = nil
        MySQL.update('DELETE FROM rsg_housing_cars WHERE plate = ?', { plate })
    end
end

-- The car is at the dealership from now on. When the dealership does not run, H.checkCars does it later.
local function toDealer(plate, id)
    CreateThread(function()
        if dealership() then exports['rsg-dealership']:SendToDealer(plate, 'home:' .. id) end
    end)
end

-- Takes the cars out of the garage of a home: those of one character, or all of them without cid.
function H.dropCars(id, cid)
    for plate, car in pairs(H.cars) do
        if car.home == id and (not cid or car.cid == cid) then
            forgetCar(plate)
            toDealer(plate, id)
        end
    end
end

-- The dealership knows the place of every car. At the start both lists are made the same.
function H.checkCars()
    if not H.ready or not dealership() then return end
    local before = {}
    for plate in pairs(H.cars) do before[plate] = true end
    local ok, list = pcall(function() return exports['rsg-dealership']:GetPlaced('home') end)
    if not ok or not list then return end -- not ready yet: it sends an event when it is
    for _, c in ipairs(list) do
        local id = math.tointeger(tonumber(c.id))
        before[c.plate] = nil
        if not id or not H.access(c.citizenid, id) then
            forgetCar(c.plate)
            exports['rsg-dealership']:SendToDealer(c.plate, 'home:' .. c.id)
        elseif not H.cars[c.plate] or H.cars[c.plate].home ~= id then H.keepCar(c.plate, id, c.citizenid) end
    end
    for plate in pairs(before) do forgetCar(plate) end
end
AddEventHandler('rsg-dealership:server:ready', H.checkCars)

function H.keepCar(plate, id, cid)
    H.cars[plate] = { home = id, cid = cid }
    MySQL.update('INSERT INTO rsg_housing_cars (plate, home, citizenid) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE home = VALUES(home), citizenid = VALUES(citizenid)', { plate, id, cid })
end

-- For rsg-dealership, which tells the phone where a car is.
exports('GetPlace', function(_, id)
    id = math.tointeger(tonumber(id))
    if not id or not Config.Homes[id] then return nil end
    local g = H.building(id).garage
    return { label = H.label(id), x = g.x, y = g.y }
end)

-- Handed out here or at the dealership, repossessed or deleted: it is not in the garage any more.
AddEventHandler('rsg-dealership:server:carSpawned', function(_, plate) forgetCar(plate) end)
AddEventHandler('rsg-dealership:server:carGone', forgetCar)

local function garageAt(src)
    local pos = H.posOf(src)
    if not pos or GetPlayerRoutingBucket(src) ~= 0 then return nil end
    local best, gap = nil, Config.GarageDistance + 3.0
    for b, building in pairs(Config.Buildings) do
        local g = building.garage
        local d = #(pos - vector3(g.x, g.y, g.z))
        if d <= gap then best, gap = b, d end
    end
    return best
end

local function guarded(name, fn)
    Callback.register(name, function(src, ...)
        if busy[src] then return fail('err_wait') end
        local cid, err = H.who(src)
        if not cid then return fail(err) end
        if not dealership() then return fail('err_no_garage') end
        local b = garageAt(src)
        if not b then return fail('err_far') end
        busy[src] = true
        local ok, res = pcall(fn, src, cid, b, ...)
        busy[src] = nil
        if not ok then print(('^1[rsg-housing] %s failed: %s^0'):format(name, res)) return fail('err_generic') end
        return res
    end)
end

local function spaces(id)
    local n = H.class(id).garage
    for _, car in pairs(H.cars) do if car.home == id then n = n - 1 end end
    return n
end

guarded('park', function(src, cid, b)
    local ped = GetPlayerPed(src)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return fail('err_driver') end
    local home, any
    for id, h in pairs(Config.Homes) do
        if h.building == b and H.access(cid, id) then
            any = true
            if spaces(id) > 0 then home = id break end
        end
    end
    if not any then return fail('err_key') end
    if not home then return fail('err_full') end
    local plate, err = exports['rsg-dealership']:StoreCar(src, NetworkGetNetworkIdFromEntity(veh), 'home:' .. home)
    if not plate then return fail(err == 'err_key' and 'err_not_your_car' or err == 'err_vehicle' and 'err_not_your_car' or 'err_generic') end
    -- Saving the car took a moment. When the home was lost in that time the car goes to the dealership.
    if not H.access(cid, home) or spaces(home) <= 0 then
        toDealer(plate, home)
        H.notify(src, 'parked_dealer', 'warn')
        return { ok = true }
    end
    H.keepCar(plate, home, cid)
    H.notify(src, 'parked', 'success', H.label(home))
    return { ok = true }
end)

guarded('garage', function(_, cid, b)
    local list, homes = {}, {}
    for id, h in pairs(Config.Homes) do
        if h.building == b and H.access(cid, id) then homes[#homes + 1] = { name = H.label(id), free = spaces(id), garage = H.class(id).garage } end
    end
    if #homes == 0 then return fail('err_key') end
    for _, c in ipairs(exports['rsg-dealership']:GetCars(cid) or {}) do
        local car = H.cars[c.plate]
        if car and car.cid == cid and Config.Homes[car.home].building == b then
            list[#list + 1] = { plate = c.plate, label = c.label, fuel = c.fuel, health = c.health }
        end
    end
    return { ok = true, cars = list, homes = homes }
end)

local function blocked(g)
    for _, v in ipairs(GetAllVehicles()) do
        if GetEntityRoutingBucket(v) == 0 and #(GetEntityCoords(v) - vector3(g.x, g.y, g.z)) < 3.0 then return true end
    end
    return false
end

guarded('takeCar', function(src, cid, b, plate)
    local car = type(plate) == 'string' and H.cars[plate]
    if not car or car.cid ~= cid or Config.Homes[car.home].building ~= b or not H.access(cid, car.home) then return fail('err_generic') end
    local g = Config.Buildings[b].garage
    if blocked(g) then return fail('err_blocked') end
    local ok, err = exports['rsg-dealership']:SpawnCar(src, plate, g, 'home:' .. car.home)
    if not ok then return fail(err == 'err_out' and 'err_out' or 'err_generic') end
    return { ok = true, close = true }
end)

AddEventHandler('playerDropped', function() busy[source] = nil end)
