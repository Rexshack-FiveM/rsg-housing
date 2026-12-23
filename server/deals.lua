-- Buying, renting, selling, keys and rent.
local core, fail = H.core, H.fail
local DAY = 86400

local function take(src, amount, reason)
    for _, account in ipairs(Config.PayFrom) do
        if (core:GetMoney(src, account) or 0) >= amount and core:RemoveMoney(src, account, amount, reason) then return account end
    end
end

-- Ends a tenancy: keys, cars and visitors go, and what is in the storage is kept for the owner at the agency.
local function vacate(id)
    local row = H.homes[id]
    local cid, stash, keys = row.cid, H.stash(id), row.keys
    row.tenancy, row.cid, row.name, row.kind, row.price, row.rent = row.tenancy + 1, '', '', '', 0, 0
    row.due, row.missed, row.listed, row.keys = 0, 0, 0, {}
    H.save(row)
    MySQL.update('DELETE FROM rsg_housing_keys WHERE home = ?', { id })
    for plate, car in pairs(H.cars) do if car.home == id then H.cars[plate] = nil end end -- the dealership hands these out again
    MySQL.update('DELETE FROM rsg_housing_cars WHERE home = ?', { id })
    H.clearOut(id)
    H.storage[stash] = { home = id, cid = cid }
    MySQL.update('INSERT IGNORE INTO rsg_housing_storage (stash, home, citizenid, created) VALUES (?, ?, ?, ?)', { stash, id, cid, os.time() })
    H.sendMineTo(cid)
    for friend in pairs(keys) do H.sendMineTo(friend) end
end

local function moveIn(src, cid, id, kind, price, rent)
    local row = H.homes[id]
    row.cid, row.name, row.kind, row.price, row.rent = cid, H.nameOf(src), kind, price, rent
    row.due, row.missed, row.listed = kind == 'rented' and os.time() + Config.Rent.Days * DAY or 0, 0, 0
    H.registerStash(H.stash(id), id)
    H.save(row)
    H.sendOpen()
    H.sendMine(src)
    H.settle(src, id)
end

-- kind: 'buy' or 'rent'. price: what is paid now (nil for the normal price). cut: the agent's part of a sale by its owner.
-- Nothing in here waits, so two buyers can never both get the same home.
local function deal(src, id, kind, price, cut)
    local cid, err = H.who(src)
    if not cid then return fail(err) end
    local row = H.homes[id]
    if not row then return fail('err_generic') end
    local seller = row.cid ~= '' and row.cid or nil
    if seller == cid then return fail('err_yours') end
    if seller and (row.listed == 0 or kind ~= 'buy') then return fail('err_taken') end
    if H.count(cid) >= Config.MaxHomes then return fail('err_limit', Config.MaxHomes) end
    if kind == 'rent' then
        local rent = price or H.rent(id)
        if not take(src, rent, 'service:rent') then return fail('err_funds', rent) end
        Economy.Collect(rent, 'service:rent')
        moveIn(src, cid, id, 'rented', 0, rent)
        H.notify(src, 'rented', 'success', H.label(id), rent, Config.Rent.Days)
        H.log(Config.LogSales, 'rented', { src = src, title = 'Home rented', level = 'info', fields = { { name = 'Home', value = H.label(id) }, { name = 'Rent a week', value = '$' .. rent } } })
        return { ok = true, price = rent, msg = 'ui_done' }
    end
    price = price or (seller and row.listed or H.price(id))
    if not take(src, price, seller and 'transfer:housing' or 'shop:housing') then return fail('err_funds', price) end
    if seller then
        local sum, to = price - math.floor(cut or 0), H.srcOf[seller]
        if to and core:GetCitizenId(to) == seller and core:AddMoney(to, 'bank', sum, 'transfer:housing') then
            H.notify(to, 'home_sold', 'success', H.label(id), sum)
        else
            MySQL.insert('INSERT INTO rsg_housing_payouts (citizenid, home, amount) VALUES (?, ?, ?)', { seller, id, sum })
        end
        vacate(id)
    else
        Economy.Collect(price, 'shop:housing')
    end
    moveIn(src, cid, id, 'owned', price, 0)
    H.notify(src, 'bought', 'success', H.label(id), price)
    H.log(Config.LogSales, 'bought', { src = src, title = 'Home sold', level = price >= Config.LogAlert and 'alert' or 'success', fields = {
        { name = 'Home', value = H.label(id) }, { name = 'Price', value = '$' .. price }, { name = 'Seller', value = seller or 'Agency' } } })
    return { ok = true, price = price, seller = seller, msg = 'ui_done' }
end

---------------------------------------------------------------- estate agents
local function agents(src)
    if GetResourceState('rsg-realestate') ~= 'started' then return 0 end
    local ok, n = pcall(function() return exports['rsg-realestate']:AgentCount(src) end)
    return ok and tonumber(n) or 0
end

-- With an agent on duty the sign only sells after nobody answered.
local function signOpen(src, id)
    local till = H.allowed[src] and H.allowed[src][id]
    return agents(src) == 0 or (till ~= nil and GetGameTimer() < till)
end

local function fromSign(kind)
    return function(src, id, seen)
        if not Config.Homes[id] then return fail('err_generic') end
        if not H.atDoor(src, id) then return fail('err_far') end
        if not signOpen(src, id) then return fail('err_agent') end
        local row = H.homes[id]
        local price = kind == 'rent' and H.rent(id) or row.listed > 0 and row.listed or H.price(id)
        if type(seen) ~= 'number' or price > seen then return fail('err_changed') end -- not the price on the page
        return deal(src, id, kind)
    end
end
Callback.register('buy', fromSign('buy'))
Callback.register('rent', fromSign('rent'))

Callback.register('agent', function(src, id)
    local cid, err = H.who(src)
    if not cid then return fail(err) end
    local row = H.homes[id]
    if not row or (row.cid ~= '' and row.listed == 0) or row.cid == cid then return fail('err_taken') end
    if agents(src) == 0 then return fail('err_no_agent') end
    local ok, res, why = pcall(function() return exports['rsg-realestate']:Request(src, id) end)
    if not ok or not res then return fail(ok and why or 'err_generic') end
    return { ok = true, msg = 'agent_asked' }
end)

---------------------------------------------------------------- the page
local function info(id, cid)
    local home, row, class, door = Config.Homes[id], H.homes[id], H.class(id), H.building(id).door
    local free = row.cid == ''
    return { id = id, name = H.label(id), building = home.building, class = home.class, status = free and 'free' or row.listed > 0 and 'listed' or 'taken',
        price = free and H.price(id) or row.listed > 0 and row.listed or nil, rent = free and H.rent(id) or nil, garage = class.garage, weight = class.weight // 1000,
        access = cid and H.access(cid, id) or nil, x = door.x, y = door.y }
end

local function page(src, cid)
    local out = { ok = true, homes = {}, mine = {}, storage = {}, agents = agents(src), open = {}, maxHomes = Config.MaxHomes, maxKeys = Config.MaxKeys,
        sellBack = Config.SellBack, range = Config.ListRange, now = os.time(), maxMissed = Config.Rent.MaxMissed }
    for id, till in pairs(H.allowed[src] or {}) do if GetGameTimer() < till then out.open[#out.open + 1] = id end end
    for id, row in pairs(H.homes) do
        local h = info(id, cid)
        out.homes[#out.homes + 1] = h
        if row.cid == cid then
            local keys, cars = {}, 0
            for friend, name in pairs(row.keys) do keys[#keys + 1] = { cid = friend, name = name } end
            for _, car in pairs(H.cars) do if car.home == id then cars = cars + 1 end end
            table.sort(keys, function(a, b) return a.name < b.name end)
            local today = H.price(id)
            out.mine[#out.mine + 1] = { id = id, name = h.name, class = h.class, kind = row.kind, rent = row.rent, due = row.due, missed = row.missed, listed = row.listed,
                keys = keys, cars = cars, garage = h.garage, x = h.x, y = h.y, value = today,
                sell = row.kind == 'owned' and math.floor(math.min(row.price, today) * Config.SellBack / 100) or nil }
        end
    end
    local office = H.posOf(src)
    out.office = office ~= nil and #(office - Config.Office.coords) <= Config.Office.distance
    for stash, s in pairs(H.storage) do
        if s.cid == cid then out.storage[#out.storage + 1] = { stash = stash, name = H.label(s.home) } end
    end
    table.sort(out.homes, function(a, b) return a.id < b.id end)
    table.sort(out.mine, function(a, b) return a.id < b.id end)
    return out
end

-- Kept belongings that were collected completely (or never were any) disappear from the list.
local function tidyStorage(cid)
    for stash, s in pairs(H.storage) do
        if s.cid == cid then
            local items = exports['rsg-inventory']:GetInventoryItems(stash)
            if items and next(items) == nil then
                H.storage[stash] = nil
                MySQL.update('DELETE FROM rsg_housing_storage WHERE stash = ?', { stash })
            end
        end
    end
end

Callback.register('page', function(src)
    local cid, err = H.who(src)
    if not cid then return fail(err) end
    tidyStorage(cid)
    return page(src, cid)
end)

---------------------------------------------------------------- the owner's own home
-- Runs fn with the home when it belongs to the player.
local function own(name, fn)
    Callback.register(name, function(src, id, ...)
        local cid, err = H.who(src)
        if not cid then return fail(err) end
        local row = H.homes[id]
        if not row or row.cid ~= cid then return fail('err_generic') end
        return fn(src, cid, row, ...)
    end)
end

own('sell', function(src, _, row, seen)
    if row.kind ~= 'owned' then return fail('err_generic') end
    local id = row.id
    local sum = math.floor(math.min(row.price, H.price(id)) * Config.SellBack / 100)
    if type(seen) ~= 'number' or sum < seen then return fail('err_changed') end
    vacate(id)
    core:AddMoney(src, 'bank', sum, 'sale:housing')
    H.sendOpen()
    H.notify(src, 'sold_back', 'success', H.label(id), sum)
    H.log(Config.LogSales, 'sold_back', { src = src, title = 'Home sold to the agency', level = 'info', fields = { { name = 'Home', value = H.label(id) }, { name = 'Price', value = '$' .. sum } } })
    return { ok = true, msg = 'ui_done' }
end)

-- price 0 takes the home off the market.
own('list', function(_, _, row, price)
    price = math.tointeger(price)
    if row.kind ~= 'owned' or not price then return fail('err_generic') end
    local today, R = H.price(row.id), Config.ListRange
    local min, max = math.ceil(today * R.min / 100), math.floor(today * R.max / 100)
    if price ~= 0 and (price < min or price > max) then return fail('err_range', min, max) end
    row.listed = price
    H.save(row)
    H.sendOpen()
    return { ok = true, msg = 'ui_done' }
end)

own('endRent', function(src, _, row)
    if row.kind ~= 'rented' then return fail('err_generic') end
    local id = row.id
    vacate(id)
    H.sendOpen()
    H.notify(src, 'rent_ended', 'success', H.label(id))
    H.log(Config.LogSales, 'left', { src = src, title = 'Tenant left', level = 'info', fields = { { name = 'Home', value = H.label(id) } } })
    return { ok = true, msg = 'ui_done' }
end)

-- Takes one week. The next date moves on one week, but never into the past.
local function payRent(src, row)
    if (core:GetMoney(src, 'bank') or 0) < row.rent or not core:RemoveMoney(src, 'bank', row.rent, 'service:rent') then return false end
    Economy.Collect(row.rent, 'service:rent')
    local week = Config.Rent.Days * DAY
    row.due, row.missed = math.max(row.due + week, os.time() + week // 2), 0
    H.save(row)
    return true
end

own('payRent', function(src, _, row)
    if row.kind ~= 'rented' then return fail('err_generic') end
    if row.due - os.time() > Config.Rent.Days * DAY then return fail('err_ahead') end
    if not payRent(src, row) then return fail('err_funds', row.rent) end
    return { ok = true, msg = 'ui_done' }
end)

---------------------------------------------------------------- keys
Callback.register('nearby', function(src)
    local pos, list = H.posOf(src), {}
    if not H.who(src) or not pos then return fail('err_generic') end
    for _, p in ipairs(GetPlayers()) do
        p = tonumber(p)
        local q = p ~= src and H.posOf(p)
        if q and GetPlayerRoutingBucket(p) == GetPlayerRoutingBucket(src) and #(q - pos) <= Config.KeyDistance and core:GetCitizenId(p) then
            list[#list + 1] = { id = p, name = H.nameOf(p) }
        end
    end
    return { ok = true, people = list }
end)

own('giveKey', function(src, _, row, target)
    target = math.tointeger(target)
    local friend = target and target ~= src and core:GetCitizenId(target)
    local a, b = H.posOf(src), friend and H.posOf(target)
    if not friend or not a or not b or GetPlayerRoutingBucket(src) ~= GetPlayerRoutingBucket(target) or #(a - b) > Config.KeyDistance + 2.0 then return fail('err_person') end
    if row.keys[friend] then return fail('err_has_key') end
    local n = 0
    for _ in pairs(row.keys) do n = n + 1 end
    if n >= Config.MaxKeys then return fail('err_keys', Config.MaxKeys) end
    row.keys[friend] = H.nameOf(target)
    MySQL.update('INSERT IGNORE INTO rsg_housing_keys (home, citizenid, name) VALUES (?, ?, ?)', { row.id, friend, row.keys[friend] })
    H.sendMine(target)
    H.notify(target, 'key_got', 'success', H.label(row.id))
    H.log(Config.LogKeys, 'key', { src = src, target = target, title = 'Key given', level = 'info', fields = { { name = 'Home', value = H.label(row.id) } } })
    return { ok = true, msg = 'ui_done' }
end)

own('takeKey', function(src, _, row, friend)
    if type(friend) ~= 'string' or not row.keys[friend] then return fail('err_generic') end
    row.keys[friend] = nil
    MySQL.update('DELETE FROM rsg_housing_keys WHERE home = ? AND citizenid = ?', { row.id, friend })
    H.dropCars(row.id, friend)
    H.clearOut(row.id)
    H.sendMineTo(friend)
    H.notify(H.srcOf[friend], 'key_lost', 'warn', H.label(row.id))
    H.log(Config.LogKeys, 'key', { src = src, title = 'Key taken back', level = 'info', fields = { { name = 'Home', value = H.label(row.id) }, { name = 'From', value = friend } } })
    return { ok = true, msg = 'ui_done' }
end)

---------------------------------------------------------------- belongings kept at the agency
Callback.register('belongings', function(src, stash)
    local cid, err = H.who(src)
    if not cid then return fail(err) end
    local s, pos = type(stash) == 'string' and H.storage[stash], H.posOf(src)
    if not s or s.cid ~= cid then return fail('err_generic') end
    if not pos or #(pos - Config.Office.coords) > Config.Office.distance + 2.0 then return fail('err_office') end
    return exports['rsg-inventory']:ForceOpenInventory(src, 'stash', stash) and { ok = true, close = true } or fail('err_generic')
end)

---------------------------------------------------------------- rent
local function evict(row, src, why)
    local id, cid, name = row.id, row.cid, row.name
    vacate(id)
    H.sendOpen()
    H.notify(src, 'evicted', 'error', H.label(id))
    H.log(Config.LogRent, 'evicted', { src = src, title = 'Tenant lost the home', level = 'warn', fields = {
        { name = 'Home', value = H.label(id) }, { name = 'Tenant', value = ('%s (%s)'):format(name, cid) }, { name = 'Reason', value = why } } })
end

function H.collectRent()
    local now, R = os.time(), Config.Rent
    for _, row in pairs(H.homes) do
        if row.kind == 'rented' and row.due <= now then
            local src = H.srcOf[row.cid]
            if src and core:IsDead(src) == false then
                if payRent(src, row) then
                    H.notify(src, 'rent_paid', 'info', H.label(row.id), row.rent)
                else
                    row.missed = row.missed + 1
                    if row.missed >= R.MaxMissed then evict(row, src, 'Rent not paid')
                    else
                        row.due = now + R.RetryHours * 3600
                        H.save(row)
                        H.notify(src, 'rent_missed', 'warn', H.label(row.id), row.rent, row.missed, R.MaxMissed)
                        H.log(Config.LogRent, 'missed', { src = src, title = 'Rent missed', level = 'warn', fields = {
                            { name = 'Home', value = H.label(row.id) }, { name = 'Missed', value = ('%d of %d'):format(row.missed, R.MaxMissed) } } })
                    end
                end
            elseif not src and R.InactiveDays > 0 and now - row.due > R.InactiveDays * DAY then
                evict(row, nil, 'Tenant away')
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(60000)
        if H.ready then
            local ok, err = pcall(H.collectRent)
            if not ok then print(('^1[rsg-housing] rent failed: %s^0'):format(err)) end
        end
    end
end)

-- A deleted character leaves nothing behind.
AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    if not H.ready then return end
    for id, row in pairs(H.homes) do
        if row.cid == cid then vacate(id) end
        row.keys[cid] = nil
        H.dropCars(id, cid)
    end
    for stash, s in pairs(H.storage) do
        if s.cid == cid then
            H.storage[stash] = nil
            exports['rsg-inventory']:ClearInventory(stash)
        end
    end
    for _, tbl in ipairs({ 'keys', 'storage', 'payouts' }) do MySQL.update(('DELETE FROM rsg_housing_%s WHERE citizenid = ?'):format(tbl), { cid }) end
    H.sendOpen()
end)

---------------------------------------------------------------- for rsg-realestate and other resources
exports('GetHome', function(id)
    if not H.ready or not H.homes[id] then return nil end
    local h = info(id)
    h.door, h.spot = H.building(id).door, Config.Interiors[Config.Homes[id].interior].door
    h.seller = H.homes[id].listed > 0 and H.homes[id].cid or nil
    return h
end)
exports('GetHomes', function()
    local list = {}
    if H.ready then for id in pairs(H.homes) do list[#list + 1] = info(id) end end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end)
-- Completes a deal an agent made. The caller has checked the price and that the buyer agreed. Returns ok, error key, price, by an owner.
exports('Deal', function(src, id, kind, price, cut)
    price = math.tointeger(price)
    if not price or price < 1 or (kind ~= 'buy' and kind ~= 'rent') then return false, 'err_generic' end
    local res = deal(tonumber(src), id, kind, price, cut)
    return res.ok, res.err, res.price, res.seller ~= nil
end)
-- No agent answered: the player can buy from the sign for a while.
exports('OpenSign', function(src, id)
    src = tonumber(src)
    H.allowed[src] = H.allowed[src] or {}
    H.allowed[src][id] = GetGameTimer() + Config.SignMinutes * 60000
end)
-- The homes of a character: { id, name, kind }.
exports('GetPlayerHomes', function(cid)
    local list = {}
    for id, row in pairs(H.homes) do if row.cid == cid then list[#list + 1] = { id = id, name = H.label(id), kind = row.kind } end end
    return list
end)
exports('HasAccess', function(src, id) return H.access(core:GetCitizenId(tonumber(src)), id) ~= nil end)
