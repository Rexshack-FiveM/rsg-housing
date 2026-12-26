-- Mansions: the closed gates, the look of the rooms, the lift, the bar, the gym, the pet and the cars in the garage.
local M = Config.Mansion
local now = nil      -- { id, house, garage, look, pet, cars, busy } while in a mansion
local drawn = {}     -- vehicles in the garage; they only exist in this game
local STOP = 73      -- X

---------------------------------------------------------------- the gates stay closed: people come in at the bell
local gates = {}
CreateThread(function()
    for name, i in pairs(Config.Interiors) do
        if i.mansion then
            for n, at in ipairs(i.mansion.gate) do
                local hash = joaat(('rsg_housing_%s_%d'):format(name, n))
                if not IsDoorRegisteredWithSystem(hash) then AddDoorToSystem(hash, joaat(M.GateModels[n]), at.x, at.y, at.z, false, false, false) end
                DoorSystemSetOpenRatio(hash, 0.0, false, false)
                DoorSystemSetDoorState(hash, 1, false, false)
                gates[#gates + 1] = hash
            end
        end
    end
end)

---------------------------------------------------------------- how it looks
local function set(interior, names, on)
    for _, name in ipairs(type(names) == 'table' and names or { names }) do
        if on and not IsInteriorEntitySetActive(interior, name) then ActivateInteriorEntitySet(interior, name)
        elseif not on and IsInteriorEntitySetActive(interior, name) then DeactivateInteriorEntitySet(interior, name) end
    end
end

-- The rooms are changed in this game only, so every home can have its own look.
function H.dress(mansion, look)
    if type(look) ~= 'table' then return end
    local a, b = MansionPoint(mansion.house, M.Lift[1].at, 1.0), MansionPoint(mansion.house, M.Lift[3].at, 1.0)
    local house, base = GetInteriorAtCoords(a.x, a.y, a.z), GetInteriorAtCoords(b.x, b.y, b.z)
    if house ~= 0 then
        for name, sets in pairs(M.Styles) do if name ~= look.style then set(house, sets, false) set(house, M.StyleTints[name], false) end end
        set(house, M.Styles[look.style], true)
        local tint = M.StyleTints[look.style]
        set(house, tint, true)
        for _, g in ipairs(M.Looks) do
            for i, option in ipairs(g.options) do
                if g.name == 'wallpaper' then set(house, 'set_wallpaper_' .. option, option == look.wallpaper)
                elseif g.name == 'season' and option ~= 'none' then set(house, 'set_' .. option, option == look.season)
                elseif g.name == 'tint' and option == look.tint then SetInteriorEntitySetColor(house, tint, i - 1) end
            end
        end
        set(house, 'set_pet_cat', look.pet == 'cat')
        set(house, 'set_pet_dog', look.pet ~= 'cat' and look.pet ~= 'none')
        set(house, M.Off, false)
        RefreshInterior(house)
    end
    if base ~= 0 and base ~= house then
        set(base, M.BaseOff, false)
        set(base, { 'set_vault_door_open', 'set_elev_std' }, true)
        for season, name in pairs(M.BaseSeasons) do set(base, name, season == look.season) end
        RefreshInterior(base)
    end
end

---------------------------------------------------------------- small helpers
local function loaded(request, has, what, ms)
    request(what)
    local limit = GetGameTimer() + (ms or 5000)
    while not has(what) and GetGameTimer() < limit do Wait(0) end
    return has(what)
end
local function anim(dict) return DoesAnimDictExist(dict) and loaded(RequestAnimDict, HasAnimDictLoaded, dict) end
local function model(name)
    local hash = joaat(name)
    return IsModelInCdimage(hash) and loaded(RequestModel, HasModelLoaded, hash, 8000) and hash or nil
end
local function drop(ent) if ent and DoesEntityExist(ent) then DeleteEntity(ent) end end
local function pos4(v) return vector3(v.x, v.y, v.z) end

-- One thing at a time: runs fn(ped) unless the player is busy, dead or in a page.
local function doing(fn, ...)
    if not now or now.busy or H.moving or IsEntityDead(PlayerPedId()) then return end
    local visit = now
    visit.busy = true
    local ok, err = pcall(fn, ...)
    visit.busy = false
    if not ok then print(('^1[rsg-housing] %s^0'):format(err)) end
end

---------------------------------------------------------------- lift
local function lift(to)
    doing(function()
        if not H.request('lift', to) then return end
        local visit, stop = now, M.Lift[to]
        if not visit then return end
        H.moving = true
        H.fade(true)
        if now == visit then
            PlaySoundFrontend(-1, 'Faster_Click', 'RESPAWN_ONLINE_SOUNDSET', true)
            H.place(MansionSpot(visit.house, stop.at, 1.0))
        end
        H.moving = false
        H.fade(false)
    end)
end

---------------------------------------------------------------- bar
local function drink()
    doing(function()
        if not H.request('drink') then return end
        local ped, dict = PlayerPedId(), 'amb@world_human_drinking@beer@male@idle_a'
        local hash, glass = model('prop_drink_whisky'), nil
        if not anim(dict) then return end
        if hash then
            local p = GetEntityCoords(ped)
            glass = CreateObject(hash, p.x, p.y, p.z, true, true, false)
            SetEntityCollision(glass, false, false)
            AttachEntityToEntity(glass, ped, GetPedBoneIndex(ped, 28422), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
            SetModelAsNoLongerNeeded(hash)
        end
        TaskPlayAnim(ped, dict, 'idle_a', 4.0, -4.0, 7000, 49, 0.0, false, false, false)
        Wait(7000)
        StopAnimTask(ped, dict, 'idle_a', 2.0)
        drop(glass)
        RemoveAnimDict(dict)
    end)
end

---------------------------------------------------------------- gym and yoga
local function occupied(at)
    for _, p in ipairs(GetActivePlayers()) do
        if p ~= PlayerId() and #(GetEntityCoords(GetPlayerPed(p)) - at) < 1.3 then return true end
    end
    return false
end

local function exercise(e)
    doing(function()
        local visit, ped = now, PlayerPedId()
        local s = MansionSpot(visit.house, e.at)
        if occupied(vector3(s.x, s.y, s.z + 0.5)) then return H.notify('err_occupied', 'error') end
        if not anim(e.dict) then return H.notify('err_generic', 'error') end
        local prop, hash, scene
        if e.prop then
            hash = model(e.prop)
            if hash then
                CreateModelHide(s.x, s.y, s.z, 2.5, hash, true) -- the one that belongs to the terrace
                prop = CreateObject(hash, s.x, s.y, s.z, true, true, false)
                SetEntityCollision(prop, false, false)
                SetModelAsNoLongerNeeded(hash)
            end
        end
        -- A networked scene, so the others see it too.
        local function play(clip, looped)
            local old = scene
            scene = NetworkCreateSynchronisedScene(s.x, s.y, s.z, 0.0, 0.0, s.w, 2, not looped, looped, 1.0, 0.0, 1.0)
            NetworkAddPedToSynchronisedScene(ped, scene, e.dict, clip .. '_player', 2.0, -2.0, 13, 16, 1000.0, 0)
            if prop then NetworkAddEntityToSynchronisedScene(prop, scene, e.dict, clip .. '_barbell', 1.0, -1.0, 1) end
            NetworkStartSynchronisedScene(scene)
            if old then NetworkStopSynchronisedScene(old) end
            return math.max(500, math.floor(GetAnimDuration(e.dict, clip .. '_player') * 1000))
        end
        -- Waits, and returns true when the player wants to stop or cannot go on.
        local function hold(ms)
            local limit = ms and GetGameTimer() + ms or math.huge
            while GetGameTimer() < limit do
                if now ~= visit or IsEntityDead(ped) or IsPedRagdoll(ped) then return 'cut' end
                H.help('prompt_stop')
                DisableControlAction(0, 24, true)
                DisableControlAction(0, 25, true)
                DisableControlAction(0, STOP, true)
                if IsDisabledControlJustPressed(0, STOP) then return 'stop' end
                Wait(0)
            end
        end
        local done
        if e.poses then
            local n = 1
            done = hold(play('enter_01'))
            while not done do
                play(('idle_%02d'):format(n), true)
                done = hold(M.PoseSeconds * 1000)
                if done or n == e.poses then break end
                n = n + 1
                done = hold(play(('trans_%02d'):format(n)))
            end
            if done ~= 'cut' then hold(play(('exit_%02d'):format(n))) end
        else
            done = hold(play(e.enter))
            if not done then
                play(e.loop, true)
                done = hold()
            end
            if done ~= 'cut' then hold(play(e.exit)) end
        end
        NetworkStopSynchronisedScene(scene)
        if not IsEntityDead(ped) and not IsPedRagdoll(ped) then ClearPedTasks(ped) end
        drop(prop)
        if hash then RemoveModelHide(s.x, s.y, s.z, 2.5, hash, false) end
        RemoveAnimDict(e.dict)
    end)
end

---------------------------------------------------------------- the pet
local function dictOf(pet) return ('anim@scripted@creatures@%s@amb@mansion@male@'):format(M.Pets[pet].dict) end

local function removePet(visit)
    drop(visit.pet)
    visit.pet, visit.petAt = nil, nil
end

local function makePet(visit)
    removePet(visit)
    local kind = visit.look.pet
    local p = M.Pets[kind]
    if not p then return end
    local hash, dict = model(p.model), dictOf(kind)
    if not hash or not anim(dict) then return end
    if now ~= visit or visit.look.pet ~= kind then return SetModelAsNoLongerNeeded(hash) end
    local spots = kind == 'cat' and M.CatSpots or M.DogSpots
    local s = MansionSpot(visit.house, spots[visit.id % #spots + 1])
    local ped = CreatePed(28, hash, s.x, s.y, s.z, s.w, false, false)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityCoordsNoOffset(ped, s.x, s.y, s.z + 0.3, false, false, false)
    FreezeEntityPosition(ped, true)
    TaskPlayAnimAdvanced(ped, dict, 'base', s.x, s.y, s.z, 0.0, 0.0, s.w, 4.0, -4.0, -1, 1, 0.0, 2, 0)
    SetModelAsNoLongerNeeded(hash)
    visit.pet, visit.petAt, visit.petKind = ped, s, kind
end

local function stroke()
    doing(function()
        local visit, ped = now, PlayerPedId()
        if not visit.pet or not DoesEntityExist(visit.pet) then return end
        local s, dict = visit.petAt, dictOf(visit.petKind)
        if not anim(dict) then return end
        local length = math.max(1500, math.floor(GetAnimDuration(dict, 'petting_player') * 1000))
        local scene = NetworkCreateSynchronisedScene(s.x, s.y, s.z, 0.0, 0.0, s.w, 2, false, false, 1.0, 0.0, 1.0)
        NetworkAddPedToSynchronisedScene(ped, scene, dict, 'petting_player', 2.0, -2.0, 13, 16, 1000.0, 0)
        NetworkStartSynchronisedScene(scene)
        TaskPlayAnimAdvanced(visit.pet, dict, 'petting', s.x, s.y, s.z, 0.0, 0.0, s.w, 4.0, -4.0, -1, 2, 0.0, 2, 0)
        local limit = GetGameTimer() + length
        while GetGameTimer() < limit and now == visit and not IsEntityDead(ped) do Wait(50) end
        NetworkStopSynchronisedScene(scene)
        if not IsEntityDead(ped) then ClearPedTasks(ped) end
        if visit.pet and DoesEntityExist(visit.pet) then TaskPlayAnimAdvanced(visit.pet, dict, 'base', s.x, s.y, s.z, 0.0, 0.0, s.w, 4.0, -4.0, -1, 1, 0.0, 2, 0) end
    end)
end

---------------------------------------------------------------- cars in the garage
local function clearCars()
    for _, veh in ipairs(drawn) do drop(veh) end
    drawn = {}
end

local function drawCars(visit)
    local res = Callback.await('bays')
    if not res or not res.ok then return false end
    for i, car in ipairs(res.cars) do
        local bay, hash = M.Bays[i], nil
        if not bay then break end
        hash = model(car.model)
        if now ~= visit or not visit.down then clearCars() return true end
        if hash then
            local s = MansionSpot(visit.house, bay, 0.0, visit.garage)
            local veh = CreateVehicle(hash, s.x, s.y, s.z, s.w, false, false)
            SetVehicleOnGroundProperly(veh)
            SetVehicleDoorsLocked(veh, 2)
            SetEntityInvincible(veh, true)
            SetVehicleDirtLevel(veh, 0.0)
            SetVehicleNumberPlateText(veh, car.plate)
            if car.build and GetResourceState('rsg-customs') == 'started' then pcall(function() exports['rsg-customs']:ApplyBuild(veh, car.build) end) end
            FreezeEntityPosition(veh, true)
            SetModelAsNoLongerNeeded(hash)
            drawn[#drawn + 1] = veh
        end
    end
    return true
end

---------------------------------------------------------------- coming in and going out
function H.openMansion(id, look)
    local mansion = Config.Interiors[Config.Homes[id].interior].mansion
    local visit = { id = id, house = mansion.house, garage = mansion.garage, look = look or {} }
    now = visit
    CreateThread(function()
        makePet(visit)
        while now == visit do
            local down = GetEntityCoords(PlayerPedId()).z < visit.house.z - 7.0 -- the garage is below the house
            if down ~= visit.down then
                visit.down = down
                if not down then clearCars() elseif not drawCars(visit) then visit.down = nil end
            end
            Wait(1500)
        end
    end)
end

function H.closeMansion()
    if now then
        local visit = now
        now = nil
        removePet(visit)
    end
    clearCars()
end

RegisterNetEvent('rsg-housing:client:look', function(id, look)
    if not now or now.id ~= id then return end
    local before = now.look.pet
    now.look = look
    H.dress(Config.Interiors[Config.Homes[id].interior].mansion, look)
    if look.pet ~= before then makePet(now) end
end)

---------------------------------------------------------------- targets, or markers and keys without rsg-target
local function liftSpot(i) return MansionPoint(now.house, M.Lift[i].at, 1.0) end

function H.mansionZones(zone)
    if not now then return end
    for i in ipairs(M.Lift) do
        local options = {}
        for to, stop in ipairs(M.Lift) do
            if to ~= i then options[#options + 1] = { name = 'housing_lift' .. to, label = L('target_lift', L('lift_' .. stop.name)), icon = 'fa-solid fa-elevator', distance = 3.0, onSelect = function() lift(to) end } end
        end
        zone('lift' .. i, liftSpot(i), options)
    end
    for i, bar in ipairs(M.Bars) do
        zone('bar' .. i, MansionPoint(now.house, bar, 1.0), { { name = 'housing_drink', label = L('target_drink'), icon = 'fa-solid fa-whiskey-glass', distance = 3.0, onSelect = drink } })
    end
    for i, e in ipairs(M.Gym) do
        zone('gym' .. i, MansionPoint(now.house, e.at, 0.5), { { name = 'housing_gym', label = L('gym_' .. e.name), icon = 'fa-solid fa-dumbbell', distance = 3.0, canInteract = function() return now ~= nil and not now.busy end, onSelect = function() exercise(e) end } })
    end
    for list, cat in pairs({ CatSpots = true, DogSpots = false }) do
        for i, s in ipairs(M[list]) do
            zone(list .. i, MansionPoint(now.house, s, 0.4), { { name = 'housing_pet', label = L('target_pet'), icon = 'fa-solid fa-paw', distance = 3.0, onSelect = stroke,
                canInteract = function() return now ~= nil and now.pet ~= nil and (now.petKind == 'cat') == cat and #(MansionPoint(now.house, s) - pos4(now.petAt)) < 0.5 end } })
        end
    end
end

-- Every frame. prompt(place, text, action) draws the marker and returns true when the player stands there without rsg-target.
function H.mansionPrompts(prompt)
    if not now or now.busy or H.moving then return end
    for i in ipairs(M.Lift) do
        local down, up = i % #M.Lift + 1, (i - 2) % #M.Lift + 1
        if prompt(liftSpot(i), 'prompt_lift', function() lift(down) end) and IsControlJustPressed(0, 47) then CreateThread(function() lift(up) end) end -- 47: G
    end
    for _, bar in ipairs(M.Bars) do prompt(MansionPoint(now.house, bar, 1.0), 'prompt_drink', drink) end
    for _, e in ipairs(M.Gym) do prompt(MansionPoint(now.house, vector3(e.at.x, e.at.y, e.at.z > 3.0 and e.at.z or 0.0), 1.0), 'prompt_exercise', function() exercise(e) end, 0.5) end
    if now.pet then prompt(vector3(now.petAt.x, now.petAt.y, now.petAt.z + 1.0), 'prompt_pet', stroke, 0.5) end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, hash in ipairs(gates) do RemoveDoorFromSystem(hash) end
end)
