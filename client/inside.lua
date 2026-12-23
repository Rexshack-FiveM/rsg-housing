-- Inside a home: getting in and out, the wardrobe, the storage and the door.
local zones, last, bellAt = {}, nil, nil

local function spots(id) return Config.Interiors[Config.Homes[id].interior] end

local function fade(out)
    if out then DoScreenFadeOut(400) else DoScreenFadeIn(600) end
    local limit = GetGameTimer() + 1500
    while not (out and IsScreenFadedOut() or not out and IsScreenFadedIn()) and GetGameTimer() < limit do Wait(0) end
end

-- Moves the player and waits until the floor is there, so nobody falls through the map.
local function place(to)
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    RequestCollisionAtCoord(to.x, to.y, to.z)
    SetEntityCoordsNoOffset(ped, to.x, to.y, to.z, false, false, false)
    SetEntityHeading(ped, to.w)
    SetGameplayCamRelativeHeading(0.0)
    SetGameplayCamRelativePitch(0.0, 1.0)
    local interior, limit = GetInteriorAtCoords(to.x, to.y, to.z), GetGameTimer() + 8000
    if interior ~= 0 then PinInteriorInMemory(interior) end
    while GetGameTimer() < limit and not ((interior == 0 or IsInteriorReady(interior)) and HasCollisionLoadedAroundEntity(ped)) do
        RequestCollisionAtCoord(to.x, to.y, to.z)
        Wait(50)
    end
    if interior ~= 0 then UnpinInterior(interior) end
    Wait(200)
    FreezeEntityPosition(ped, false)
end

local function removeZones()
    if GetResourceState('rsg-target') == 'started' then for _, z in ipairs(zones) do exports['rsg-target']:removeZone(z) end end
    zones = {}
end

local function out() H.request('leave') end
local function letIn() if H.request('admit') then bellAt = nil end end
local function bell() return bellAt ~= nil and GetGameTimer() - bellAt < 60000 end
local function openStorage() H.request('storage') end
local function openWardrobe() H.request('wardrobe') end

local function registerTarget()
    removeZones()
    if not H.inside or not H.useTarget() then return end
    local target, s = exports['rsg-target'], spots(H.inside.home)
    local function zone(name, at, options) zones[#zones + 1] = target:addSphereZone({ coords = vector3(at.x, at.y, at.z), radius = 1.5, name = 'rsg-housing:' .. name, options = options }) end
    zone('exit', s.door, {
        { name = 'housing_leave', label = L('target_leave'), icon = 'fa-solid fa-door-open', distance = 3.0, onSelect = out },
        { name = 'housing_admit', label = L('target_admit'), icon = 'fa-solid fa-bell', distance = 3.0, canInteract = bell, onSelect = letIn },
    })
    if not H.inside.access then return end
    zone('storage', s.storage, { { name = 'housing_storage', label = L('target_storage'), icon = 'fa-solid fa-box-open', distance = 3.0, onSelect = openStorage } })
    zone('wardrobe', s.wardrobe, { { name = 'housing_wardrobe', label = L('target_wardrobe'), icon = 'fa-solid fa-shirt', distance = 3.0, onSelect = openWardrobe } })
end
AddEventHandler('onClientResourceStart', function(res) if res == 'rsg-target' then zones = {} registerTarget() end end)

local function prompt(at, key, action, size)
    local gap = #(GetEntityCoords(PlayerPedId()) - vector3(at.x, at.y, at.z))
    if gap < 12.0 then H.marker(at, size or 0.8) end
    if gap < 1.8 and not H.useTarget() and not IsNuiFocused() then
        H.help(key)
        if IsControlJustPressed(0, 38) then CreateThread(action) end
        return true
    end
end

RegisterNetEvent('rsg-housing:client:enter', function(id, access, minutes)
    H.closePage()
    H.moving = true
    H.inside, bellAt = { home = id, access = access }, nil
    last = id
    fade(true)
    place(spots(id).door)
    H.moving = false
    if not H.inside then return end -- sent out again meanwhile
    registerTarget()
    fade(false)
    H.notify(access and 'welcome' or 'visiting', 'info', access and H.label(id) or minutes or 0)
    while H.inside and H.inside.home == id do
        local s, access_ = spots(id), H.inside.access
        local done = prompt(s.door, bell() and 'prompt_leave_bell' or 'prompt_leave', out)
        if done and bell() and IsControlJustPressed(0, 47) then CreateThread(letIn) end -- 47: G
        if access_ then
            if s.storage == s.wardrobe then -- one place for both: E and G
                if prompt(s.storage, 'prompt_both', openStorage) and IsControlJustPressed(0, 47) then CreateThread(openWardrobe) end
            else
                prompt(s.storage, 'prompt_storage', openStorage)
                prompt(s.wardrobe, 'prompt_wardrobe', openWardrobe)
            end
        end
        Wait(0)
    end
end)

RegisterNetEvent('rsg-housing:client:access', function(access)
    if not H.inside then return end
    H.inside.access = access
    registerTarget()
end)

RegisterNetEvent('rsg-housing:client:bell', function()
    bellAt = GetGameTimer()
    PlaySoundFrontend(-1, 'DOOR_BUZZ', 'MP_PLAYER_APARTMENT', true)
end)

local function reset()
    H.inside, bellAt = nil, nil
    removeZones()
end

RegisterNetEvent('rsg-housing:client:leave', function(id)
    reset()
    H.closePage()
    H.moving = true
    fade(true)
    place(H.doorOf(id))
    H.moving = false
    fade(false)
end)
RegisterNetEvent('rsg-housing:client:gone', reset) -- somewhere else already

if Config.LeaveCommand then RegisterCommand(Config.LeaveCommand, function() if H.inside then out() end end, false) end

exports('GetHome', function() return H.inside and H.inside.home or nil end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removeZones()
    if H.inside or H.moving then
        local d, ped = H.doorOf(last), PlayerPedId()
        SetEntityCoordsNoOffset(ped, d.x, d.y, d.z, false, false, false)
        FreezeEntityPosition(ped, false)
        DoScreenFadeIn(0)
    end
end)
