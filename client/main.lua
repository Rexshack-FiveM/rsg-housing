-- The doors, garages, for-sale boards and the map. The other client files use the table H.
H = {
    mine = {},     -- [home id] = 'owned', 'rented' or 'key'
    open = {},     -- [home id] = true: can be bought or rented
    free = {},     -- [building] = number of homes that can be bought or rented
    inside = nil,  -- { home, access } while in a home, see client/inside.lua
    saleBlips = Config.SaleBlips,
}
local zones, homeBlips, saleBlips, boards = {}, {}, {}, {}

function H.notify(key, kind, ...) exports['rsg-core']:Notify({ description = L(key, ...), type = kind, icon = 'home' }) end

function H.help(key)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(L(key))
    EndTextCommandDisplayHelp(0, false, true, -1)
end

function H.request(name, ...)
    local res = Callback.await(name, ...)
    if not res or not res.ok then
        H.notify(res and res.err or 'err_generic', 'error', table.unpack(res and res.args or {}))
        return nil
    end
    return res
end

function H.marker(pos, size)
    DrawMarker(1, pos.x, pos.y, pos.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, size, size, 0.6, 96, 165, 250, 130, false, false, 2, false, nil, nil, false)
end

function H.label(id)
    local home = Config.Homes[id]
    local name = Config.Buildings[home.building].name
    return home.unit ~= '' and ('%s, %s'):format(name, home.unit) or name
end

function H.useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

local function pos3(v) return vector3(v.x, v.y, v.z) end

-- The player's homes in a building.
function H.mineAt(b)
    local list = {}
    for id in pairs(H.mine) do if Config.Homes[id].building == b then list[#list + 1] = id end end
    return list
end

---------------------------------------------------------------- map
local function blip(at, look, text, short)
    local b = AddBlipForCoord(at.x, at.y, at.z)
    SetBlipSprite(b, look.sprite)
    SetBlipColour(b, look.colour)
    SetBlipScale(b, 0.75)
    SetBlipAsShortRange(b, short)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandSetBlipName(b)
    return b
end
local function wipe(list) for k, b in pairs(list) do if DoesBlipExist(b) then RemoveBlip(b) end list[k] = nil end end

function H.drawBlips()
    wipe(homeBlips)
    wipe(saleBlips)
    for id, kind in pairs(H.mine) do
        homeBlips[#homeBlips + 1] = blip(H.doorOf(id), Config.Blips.home, L(kind == 'key' and 'blip_key' or 'blip_home', H.label(id)), true)
    end
    if not H.saleBlips then return end
    for b, n in pairs(H.free) do
        if n > 0 then saleBlips[#saleBlips + 1] = blip(Config.Buildings[b].door, Config.Blips.sale, L('blip_sale'), true) end
    end
end
function H.doorOf(id) return Config.Buildings[Config.Homes[id].building].door end

RegisterNetEvent('rsg-housing:client:mine', function(list)
    H.mine = {}
    for _, m in ipairs(list) do H.mine[m.id] = m.kind end
    H.drawBlips()
end)

RegisterNetEvent('rsg-housing:client:open', function(list)
    H.open, H.free = {}, {}
    for _, id in ipairs(list) do
        local b = Config.Homes[id].building
        H.open[id], H.free[b] = true, (H.free[b] or 0) + 1
    end
    H.drawBlips()
end)

---------------------------------------------------------------- doors and garages
local function busy() return H.inside ~= nil or H.moving end

local function goHome(b)
    local list = H.mineAt(b)
    if #list == 1 then H.request('enter', list[1]) else H.openPage('door', b) end
end

local function removeZones()
    if GetResourceState('rsg-target') == 'started' then for _, z in ipairs(zones) do exports['rsg-target']:removeZone(z) end end
    zones = {}
end

local function registerTarget()
    if not H.useTarget() then return end
    removeZones()
    local target = exports['rsg-target']
    for b, building in pairs(Config.Buildings) do
        zones[#zones + 1] = target:addSphereZone({ coords = pos3(building.door), radius = 1.5, name = 'rsg-housing:door' .. b, options = {
            { name = 'housing_home', label = L('target_home'), icon = 'fa-solid fa-key', distance = Config.DoorDistance, canInteract = function() return not busy() and #H.mineAt(b) > 0 end, onSelect = function() goHome(b) end },
            { name = 'housing_door', label = L('target_door'), icon = 'fa-solid fa-building', distance = Config.DoorDistance, canInteract = function() return not busy() end, onSelect = function() H.openPage('door', b) end },
        } })
        zones[#zones + 1] = target:addSphereZone({ coords = pos3(building.garage), radius = 1.5, name = 'rsg-housing:garage' .. b, options = {
            { name = 'housing_garage', label = L('target_garage'), icon = 'fa-solid fa-warehouse', distance = Config.DoorDistance, canInteract = function() return not busy() and #H.mineAt(b) > 0 end, onSelect = function() H.openPage('garage', b) end },
        } })
    end
end
AddEventHandler('onClientResourceStart', function(res) if res == 'rsg-target' then zones = {} registerTarget() end end)

---------------------------------------------------------------- for-sale boards, only near the player
local function board(b, show)
    local ent = boards[b]
    if show and not ent then
        local building = Config.Buildings[b]
        local model, s = joaat(building.board), building.sign
        RequestModel(model)
        local limit = GetGameTimer() + 3000
        while not HasModelLoaded(model) and GetGameTimer() < limit do Wait(0) end
        if not HasModelLoaded(model) then return end
        ent = CreateObjectNoOffset(model, s.x, s.y, s.z, false, false, false)
        SetEntityHeading(ent, s.w)
        if building.floor then PlaceObjectOnGroundProperly(ent) end
        FreezeEntityPosition(ent, true)
        SetModelAsNoLongerNeeded(model)
        boards[b] = ent
    elseif ent and not show then
        if DoesEntityExist(ent) then DeleteEntity(ent) end
        boards[b] = nil
    end
end

local near, nearGarage = nil, nil -- the building with its door, or its garage, close by
CreateThread(function()
    TriggerServerEvent('rsg-housing:server:hello')
    local tries = 0
    while Config.UseTarget and GetResourceState('rsg-target') ~= 'started' and tries < 100 do Wait(100) tries = tries + 1 end
    if #zones == 0 then registerTarget() end
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        local d, dGap, g, gGap = nil, 30.0, nil, 30.0
        for b, building in pairs(Config.Buildings) do
            local gap = #(pos - pos3(building.door))
            if gap < dGap then d, dGap = b, gap end
            local away = #(pos - pos3(building.garage))
            if away < gGap then g, gGap = b, away end
            if Config.Signs then board(b, not H.inside and (H.free[b] or 0) > 0 and gap < 90.0) end
        end
        near, nearGarage = d, g
        if H.inside or H.moving then near, nearGarage = nil, nil end
        Wait(700)
    end
end)

CreateThread(function()
    while true do
        local wait = 500
        if (near or nearGarage) and not busy() then
            local ped = PlayerPedId()
            local pos, veh, target = GetEntityCoords(ped), GetVehiclePedIsIn(ped, false), H.useTarget()
            wait = 0
            if near and veh == 0 then
                local door = pos3(Config.Buildings[near].door)
                H.marker(door, 1.0)
                if not target and #(pos - door) < Config.DoorDistance and not IsNuiFocused() then
                    H.help('prompt_door')
                    if IsControlJustPressed(0, 38) then CreateThread(function() H.openPage('door', near) end) end
                end
            end
            if nearGarage and #H.mineAt(nearGarage) > 0 then
                local g = pos3(Config.Buildings[nearGarage].garage)
                H.marker(g + vector3(0.0, 0.0, 0.5), 2.2)
                if #(pos - g) < Config.GarageDistance and not IsNuiFocused() then
                    if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
                        H.help('prompt_park')
                        if IsControlJustPressed(0, 38) and GetEntitySpeed(veh) < 2.0 and not H.parking then
                            H.parking = true
                            CreateThread(function() H.request('park') H.parking = nil end)
                        end
                    elseif veh == 0 and not target then
                        H.help('prompt_garage')
                        if IsControlJustPressed(0, 38) then CreateThread(function() H.openPage('garage', nearGarage) end) end
                    end
                end
            end
        end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    wipe(homeBlips)
    wipe(saleBlips)
    for b in pairs(boards) do board(b, false) end
    removeZones()
end)
