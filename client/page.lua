-- The page: the homes in a building, all homes, the player's own homes and the garage. The server decides everything; the page only asks.
local isOpen, opening = false, false
local GENERIC = { ok = false, err = 'err_generic' }

function H.closePage()
    if not isOpen then return end
    isOpen = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

-- view: 'door' (the homes of building b), 'garage' (the garage of building b), 'homes' or 'mine'.
function H.openPage(view, b)
    if isOpen or opening or H.moving or IsPauseMenuActive() or IsNuiFocused() or IsEntityDead(PlayerPedId()) then return end
    opening = true
    local data = H.request(view == 'garage' and 'garage' or 'page')
    opening = false
    if not data or isOpen or IsNuiFocused() then return end
    isOpen = true
    local pos = GetEntityCoords(PlayerPedId())
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    SendNUIMessage({ action = 'open', labels = LocaleTable(), data = data, view = view, building = b, title = b and Config.Buildings[b].name or nil,
        blips = H.saleBlips, pos = { x = pos.x, y = pos.y }, lang = GetConvar('rsg_locale', 'en'), inside = H.inside ~= nil })
    CreateThread(function()
        while isOpen do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true) -- push to talk
            if IsEntityDead(PlayerPedId()) then H.closePage() end
            Wait(0)
        end
    end)
end

RegisterNUICallback('close', function(_, cb) H.closePage() cb({ ok = true }) end)
-- While a text box has the cursor the game gets no keys.
RegisterNUICallback('typing', function(data, cb)
    cb({})
    if isOpen then SetNuiFocusKeepInput(not (type(data) == 'table' and data.on == true)) end
end)

local ASKS = { page = {}, garage = {}, enter = { 'id' }, look = { 'id' }, ring = { 'id' }, buy = { 'id', 'price' }, rent = { 'id', 'price' }, mortgage = { 'id', 'price', 'term' }, settle = { 'id', 'price' }, agent = { 'id' }, sell = { 'id', 'price' },
    list = { 'id', 'price' }, endRent = { 'id' }, payRent = { 'id' }, nearby = {}, giveKey = { 'id', 'target' }, takeKey = { 'id', 'cid' }, belongings = { 'stash' }, takeCar = { 'plate' }, decorate = { 'id', 'group', 'value' } }
for name, fields in pairs(ASKS) do
    RegisterNUICallback(name, function(data, cb)
        if not isOpen or type(data) ~= 'table' then return cb(GENERIC) end
        local res = Callback.await(name, data[fields[1]], data[fields[2]], data[fields[3]]) or GENERIC
        cb(res)
        if res.ok and res.close then H.closePage() end
    end)
end

RegisterNUICallback('waypoint', function(data, cb)
    cb({ ok = true })
    local home = type(data) == 'table' and Config.Homes[data.id]
    if not home then return end
    local d = Config.Buildings[home.building].door
    SetNewWaypoint(d.x, d.y)
    H.notify('waypoint', 'success')
end)
RegisterNUICallback('blips', function(data, cb)
    cb({ ok = true })
    H.saleBlips = type(data) == 'table' and data.on == true
    H.drawBlips()
end)

-- For other resources, like the Homes app on the phone. view: 'homes' (default) or 'mine'.
local function open(view) CreateThread(function() H.openPage(view == 'mine' and 'mine' or 'homes') end) end
exports('Open', open)
if Config.Command then
    RegisterCommand(Config.Command, function() if isOpen then H.closePage() elseif not IsNuiFocused() then open() end end, false)
end

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and isOpen then
        SetNuiFocusKeepInput(false)
        SetNuiFocus(false, false)
    end
end)
