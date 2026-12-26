-- Who has which home. Everything is loaded at the start, kept in memory and written to the database after every change,
-- so a decision never waits for the database and nobody can slip in between.
H = {
    core = exports['rsg-core'],
    ready = false,
    homes = {},     -- [home id] = row
    cars = {},      -- [plate] = { home, cid }
    storage = {},   -- [stash id] = { home, cid }: belongings of homes that were left
    srcOf = {},     -- [citizenid] = src; cleared on logout because server IDs are reused
    since = {},     -- [citizenid] = GetGameTimer() at login
    allowed = {},   -- [src][home id] = GetGameTimer() until which an agent lets this player buy from the sign
}
local core = H.core

function H.fail(err, ...) return { ok = false, err = err, args = select('#', ...) > 0 and { ... } or nil } end

function H.notify(src, key, kind, ...)
    if src then core:Notify(src, { description = L(key, ...), type = kind or 'info', icon = 'home' }) end
end
function H.log(on, event, data) if on then core:Log('housing', event, data) end end

function H.label(id)
    local home = Config.Homes[id]
    local name = Config.Buildings[home.building].name
    return home.unit ~= '' and ('%s, %s'):format(name, home.unit) or name
end
function H.class(id) return Config.Classes[Config.Homes[id].class] end
function H.building(id) return Config.Buildings[Config.Homes[id].building] end
local function round(n, to) return math.floor(n / to + 0.5) * to end
function H.base(id) return round(H.class(id).price * (Config.Homes[id].factor or 1), 100) end
function H.price(id) return math.floor(Economy.Price('shop', H.base(id))) end
function H.rent(id) return math.floor(Economy.Price('service', round(H.class(id).rent * (Config.Homes[id].factor or 1), 5))) end

function H.nameOf(src)
    local d = core:GetPlayerData(src)
    local ci = d and d.charinfo or {}
    return (('%s %s'):format(ci.firstname or '', ci.lastname or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

function H.posOf(src)
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then return GetEntityCoords(ped) end
end

-- Asks rsg-police, when it runs.
local function police(src, name)
    if GetResourceState('rsg-police') ~= 'started' then return false end
    local ok, yes = pcall(function() return exports['rsg-police'][name](nil, src) end)
    return ok and yes and true or false
end
function H.held(src) return police(src, 'IsCuffed') or police(src, 'IsJailed') end
function H.officer(src) return police(src, 'IsOnDuty') end

-- The player's citizen id when they can do something now, or nil and an error key.
function H.who(src)
    if not H.ready then return nil, 'err_generic' end
    local cid = core:GetCitizenId(src)
    if not cid then return nil, 'err_generic' end
    if core:IsDead(src) ~= false then return nil, 'err_dead' end
    if H.held(src) then return nil, 'err_generic' end
    return cid
end

function H.taken(id) return H.homes[id].cid ~= '' end

-- 'owned', 'rented', 'key' or nil.
function H.access(cid, id)
    local row = H.homes[id]
    if not row or not cid then return nil end
    if row.cid == cid then return row.kind end
    return row.keys[cid] and 'key' or nil
end

function H.count(cid)
    local n = 0
    for _, row in pairs(H.homes) do if row.cid == cid then n = n + 1 end end
    return n
end

function H.atDoor(src, id)
    local pos, d = H.posOf(src), H.building(id).door
    return pos ~= nil and GetPlayerRoutingBucket(src) == 0 and #(pos - vector3(d.x, d.y, d.z)) <= Config.DoorDistance + 3.0
end

function H.stash(id) return ('home:%d:%d'):format(id, H.homes[id].tenancy) end

-- The job "none" does not exist, so no client can open the storage by asking rsg-inventory: only this resource opens it.
function H.registerStash(stash, id)
    local c = H.class(id)
    exports['rsg-inventory']:RegisterStash(stash, H.label(id), c.slots, c.weight, nil, { none = 0 })
end

---------------------------------------------------------------- database
function H.save(row)
    MySQL.update([[INSERT INTO rsg_housing_homes (id, tenancy, citizenid, name, kind, price, rent, due, missed, listed, loan, total, debt, look) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE tenancy = VALUES(tenancy), citizenid = VALUES(citizenid), name = VALUES(name), kind = VALUES(kind), price = VALUES(price),
        rent = VALUES(rent), due = VALUES(due), missed = VALUES(missed), listed = VALUES(listed),
        loan = VALUES(loan), total = VALUES(total), debt = VALUES(debt), look = VALUES(look)]],
        { row.id, row.tenancy, row.cid, row.name, row.kind, row.price, row.rent, row.due, row.missed, row.listed, row.loan, row.total, row.debt, row.look and json.encode(row.look) or '' })
end

local function load()
    if Config.AutoDatabase then
        local sql = LoadResourceFile(GetCurrentResourceName(), 'sql/rsg-housing.sql') or ''
        for statement in sql:gmatch('[^;]+') do if statement:find('%S') then MySQL.query.await(statement) end end
        -- tables from before 1.1.0
        for _, column in ipairs({ 'loan', 'total', 'debt' }) do
            if tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'rsg_housing_homes' AND COLUMN_NAME = ?", { column })) == 0 then
                MySQL.query.await(('ALTER TABLE rsg_housing_homes ADD COLUMN %s INT UNSIGNED NOT NULL DEFAULT 0'):format(column))
            end
        end
        -- tables from before 1.3.0
        if tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'rsg_housing_homes' AND COLUMN_NAME = 'look'")) == 0 then
            MySQL.query.await("ALTER TABLE rsg_housing_homes ADD COLUMN look VARCHAR(200) NOT NULL DEFAULT ''")
        end
    end
    for id in pairs(Config.Homes) do H.homes[id] = { id = id, tenancy = 1, cid = '', name = '', kind = '', price = 0, rent = 0, due = 0, missed = 0, listed = 0, loan = 0, total = 0, debt = 0, keys = {} } end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rsg_housing_homes') or {}) do
        local row = H.homes[r.id]
        if row then
            row.tenancy, row.cid, row.name, row.kind, row.price, row.rent = r.tenancy, r.citizenid, r.name, r.kind, r.price, r.rent
            row.due, row.missed, row.listed, row.loan, row.total, row.debt = r.due, r.missed, r.listed, r.loan, r.total, r.debt
            local ok, look = pcall(json.decode, r.look or '')
            row.look = ok and type(look) == 'table' and look or nil -- how a mansion is decorated
        end
    end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rsg_housing_keys') or {}) do
        if H.homes[r.home] then H.homes[r.home].keys[r.citizenid] = r.name end
    end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rsg_housing_cars') or {}) do
        if H.homes[r.home] then H.cars[r.plate] = { home = r.home, cid = r.citizenid } end
    end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rsg_housing_storage') or {}) do
        if H.homes[r.home] then
            H.storage[r.stash] = { home = r.home, cid = r.citizenid }
            H.registerStash(r.stash, r.home)
        end
    end
    for id in pairs(H.homes) do if H.taken(id) then H.registerStash(H.stash(id), id) end end
end

---------------------------------------------------------------- telling the clients
-- open: homes anybody can buy or rent. Sent to everybody when it changes.
local function openHomes()
    local list = {}
    for id, row in pairs(H.homes) do if row.cid == '' or row.listed > 0 then list[#list + 1] = id end end
    return list
end
function H.sendOpen(to) TriggerClientEvent('rsg-housing:client:open', to or -1, openHomes()) end

function H.sendMine(src)
    local cid, mine = core:GetCitizenId(src), {}
    if not cid then return end
    for id in pairs(H.homes) do
        local kind = H.access(cid, id)
        if kind then mine[#mine + 1] = { id = id, kind = kind } end
    end
    TriggerClientEvent('rsg-housing:client:mine', src, mine)
end
function H.sendMineTo(cid) if H.srcOf[cid] then H.sendMine(H.srcOf[cid]) end end

-- Money for homes that were sold while the seller was away.
local function payouts(src, cid)
    for _, r in ipairs(MySQL.query.await('SELECT id, home, amount FROM rsg_housing_payouts WHERE citizenid = ?', { cid }) or {}) do
        if core:GetCitizenId(src) ~= cid then return end
        if MySQL.update.await('DELETE FROM rsg_housing_payouts WHERE id = ?', { r.id }) == 1 then
            if core:GetCitizenId(src) == cid and core:AddMoney(src, 'bank', r.amount, 'transfer:housing') then
                H.notify(src, 'home_sold', 'success', Config.Homes[r.home] and H.label(r.home) or '-', r.amount)
            else
                MySQL.insert('INSERT INTO rsg_housing_payouts (citizenid, home, amount) VALUES (?, ?, ?)', { cid, r.home, r.amount })
                return
            end
        end
    end
end

local function arrived(src)
    local cid = core:GetCitizenId(src)
    if not cid then return end
    H.srcOf[cid] = src
    H.since[cid] = GetGameTimer()
    H.sendOpen(src)
    H.sendMine(src)
    payouts(src, cid)
end

function H.forget(src)
    for cid, s in pairs(H.srcOf) do if s == src then H.srcOf[cid], H.since[cid] = nil, nil end end
    H.allowed[src] = nil
end

AddEventHandler('rsg-core:server:playerLoaded', function(src) if H.ready then arrived(src) end end)
AddEventHandler('rsg-core:server:playerUnloaded', function(src)
    H.forget(src)
    TriggerClientEvent('rsg-housing:client:mine', src, {})
end)
AddEventHandler('playerDropped', function() H.forget(source) end)

RegisterNetEvent('rsg-housing:server:hello', function() -- the client script started
    local src = source
    if not H.ready then return end
    if core:GetCitizenId(src) then
        H.sendOpen(src)
        H.sendMine(src)
    end
end)

MySQL.ready(function()
    local ok, err = pcall(load)
    if not ok then return print(('^1[rsg-housing] could not load the homes: %s^0'):format(err)) end
    H.ready = true
    for _, id in ipairs(GetPlayers()) do arrived(tonumber(id)) end
    H.checkCars()
end)
