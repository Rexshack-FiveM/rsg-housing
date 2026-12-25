-- Buying, renting, mortgages, selling, keys and the weekly payments.
local core, fail = H.core, H.fail
local DAY = 86400
local M = Config.Mortgage
local reminded = {} -- [home id] = login (H.since) in which the player was told that a payment is due

local function take(src, amount, reason)
    for _, account in ipairs(Config.PayFrom) do
        if (core:GetMoney(src, account) or 0) >= amount and core:RemoveMoney(src, account, amount, reason) then return account end
    end
end

---------------------------------------------------------------- mortgages
-- What a mortgage on a home of this price costs: { deposit, terms = { { weeks, weekly } } }.
local function quote(price)
    local out = { deposit = math.ceil(price * M.Deposit / 100), terms = {} }
    for i, term in ipairs(M.Terms) do
        out.terms[i] = { weeks = term.weeks, weekly = math.ceil((price - out.deposit) * (100 + term.rate) / 100 / term.weeks) }
    end
    return out
end

-- The credit score at the bank, or nil without rsg-banking. Waits for the database.
local function creditScore(cid)
    if GetResourceState('rsg-banking') ~= 'started' then return nil end
    local ok, score = pcall(function() return exports['rsg-banking']:GetCreditScore(cid) end)
    return ok and tonumber(score) or nil
end
local function trusted(score) return score == nil or score >= M.MinScore end
-- what: OnTime, PaidOff, Missed or Default, see Config.Credit in rsg-banking.
local function tellBank(cid, what)
    if GetResourceState('rsg-banking') ~= 'started' then return end
    CreateThread(function() pcall(function() exports['rsg-banking']:ChangeCredit(cid, what) end) end)
end

-- What it costs to clear the mortgage now: part of the interest that is still to come is dropped.
local function toSettle(row)
    if row.debt == 0 then return 0 end
    return row.debt - math.floor((row.total - row.loan) * row.debt / row.total * M.SettleDiscount / 100)
end
-- What the agency pays for a home, before the mortgage is taken off.
local function sellValue(row) return math.floor(math.min(row.price, H.price(row.id)) * Config.SellBack / 100) end

-- Ends a tenancy: keys, cars and visitors go, and what is in the storage is kept for the owner at the agency.
local function vacate(id)
    local row = H.homes[id]
    local cid, stash, keys = row.cid, H.stash(id), row.keys
    row.tenancy, row.cid, row.name, row.kind, row.price, row.rent = row.tenancy + 1, '', '', '', 0, 0
    row.due, row.missed, row.listed, row.keys = 0, 0, 0, {}
    row.loan, row.total, row.debt = 0, 0, 0
    reminded[id] = nil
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

-- mortgage: { loan, total } or nil. rent is then the weekly payment.
local function moveIn(src, cid, id, kind, price, rent, mortgage)
    local row = H.homes[id]
    row.cid, row.name, row.kind, row.price, row.rent = cid, H.nameOf(src), kind, price, rent
    row.due, row.missed, row.listed = (kind == 'rented' or mortgage) and os.time() + Config.Rent.Days * DAY or 0, 0, 0
    if mortgage then row.loan, row.total, row.debt = mortgage.loan, mortgage.total, mortgage.total end
    H.registerStash(H.stash(id), id)
    H.save(row)
    H.sendOpen()
    H.sendMine(src)
    H.settle(src, id)
end

-- Money that reaches or leaves a player in a way rsg-core does not see, for the ledger of rsg-economy. amount: negative when it is gone.
local function ledger(cid, amount, reason)
    TriggerEvent('rsg-core:server:offlineMoneyChanged', cid, 'bank', amount, reason, GetCurrentResourceName())
end

-- kind: 'buy', 'rent' or 'mortgage'. price: the agreed price (nil for the normal price). cut: the agent's part of a sale by its owner.
-- term: which of Config.Mortgage.Terms; the caller has checked the credit score.
-- Nothing in here waits, so two buyers can never both get the same home.
local function deal(src, id, kind, price, cut, term)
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
    if kind == 'mortgage' then
        price = price or H.price(id)
        local q = quote(price)
        local t = M.Enabled and q.terms[term]
        if not t then return fail('err_generic') end
        if not take(src, q.deposit, 'shop:housing_mortgage') then return fail('err_funds', q.deposit) end
        Economy.Collect(q.deposit, 'shop:housing_mortgage')
        moveIn(src, cid, id, 'owned', price, t.weekly, { loan = price - q.deposit, total = t.weekly * t.weeks })
        H.notify(src, 'mortgaged', 'success', H.label(id), q.deposit, t.weekly, Config.Rent.Days, t.weeks)
        H.log(Config.LogSales, 'mortgaged', { src = src, title = 'Home bought with a mortgage', level = price >= Config.LogAlert and 'alert' or 'success', fields = {
            { name = 'Home', value = H.label(id) }, { name = 'Price', value = '$' .. price }, { name = 'Deposit', value = '$' .. q.deposit }, { name = 'Payments', value = ('%d x $%d'):format(t.weeks, t.weekly) } } })
        return { ok = true, price = price, msg = 'ui_done' }
    end
    price = price or (seller and row.listed or H.price(id))
    local debt = toSettle(row) -- the seller's mortgage is paid off from the price
    if seller and price - math.floor(cut or 0) - debt < 1 then return fail('err_taken') end
    if not take(src, price, seller and 'transfer:housing' or 'shop:housing') then return fail('err_funds', price) end
    if seller then
        local sum, to = price - math.floor(cut or 0) - debt, H.srcOf[seller]
        if debt > 0 then
            ledger(seller, -debt, 'shop:housing_mortgage') -- the buyer paid with a transfer; this part goes to the bank
            Economy.Collect(debt, 'shop:housing_mortgage')
        end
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
    return function(src, id, seen, term)
        if not Config.Homes[id] then return fail('err_generic') end
        if not H.atDoor(src, id) then return fail('err_far') end
        if not signOpen(src, id) then return fail('err_agent') end
        local row = H.homes[id]
        local price = kind == 'rent' and H.rent(id) or row.listed > 0 and row.listed or H.price(id)
        if type(seen) ~= 'number' or price > seen then return fail('err_changed') end -- not the price on the page
        return deal(src, id, kind, nil, nil, term)
    end
end
Callback.register('buy', fromSign('buy'))
Callback.register('rent', fromSign('rent'))
local signMortgage = fromSign('mortgage')
Callback.register('mortgage', function(src, id, seen, term)
    local cid, err = H.who(src)
    if not cid then return fail(err) end
    local score = creditScore(cid)
    if core:GetCitizenId(src) ~= cid then return fail('err_generic') end
    if not trusted(score) then return fail('err_credit', score, M.MinScore) end
    return signMortgage(src, id, seen, term)
end)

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

local function page(src, cid, score)
    local out = { ok = true, homes = {}, mine = {}, storage = {}, agents = agents(src), open = {}, maxHomes = Config.MaxHomes, maxKeys = Config.MaxKeys,
        sellBack = Config.SellBack, range = Config.ListRange, now = os.time(), maxMissed = Config.Rent.MaxMissed,
        mortgage = M.Enabled and { missed = M.MaxMissed, min = M.MinScore, score = score, ok = trusted(score) } or nil }
    for id, till in pairs(H.allowed[src] or {}) do if GetGameTimer() < till then out.open[#out.open + 1] = id end end
    for id, row in pairs(H.homes) do
        local h = info(id, cid)
        if M.Enabled and h.status == 'free' and H.atDoor(src, id) then h.mortgage = quote(h.price) end
        out.homes[#out.homes + 1] = h
        if row.cid == cid then
            local keys, cars = {}, 0
            for friend, name in pairs(row.keys) do keys[#keys + 1] = { cid = friend, name = name } end
            for _, car in pairs(H.cars) do if car.home == id then cars = cars + 1 end end
            table.sort(keys, function(a, b) return a.name < b.name end)
            local today, settle = H.price(id), toSettle(row)
            local sell = row.kind == 'owned' and sellValue(row) - settle or 0
            out.mine[#out.mine + 1] = { id = id, name = h.name, class = h.class, kind = row.kind, rent = row.rent, due = row.due, missed = row.missed, listed = row.listed,
                keys = keys, cars = cars, garage = h.garage, x = h.x, y = h.y, value = today,
                debt = row.debt, settle = settle, sell = sell > 0 and sell or nil }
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
    local score = M.Enabled and creditScore(cid) or nil
    if core:GetCitizenId(src) ~= cid then return fail('err_generic') end
    return page(src, cid, score)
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
    local debt = toSettle(row)
    local sum = sellValue(row) - debt
    if sum < 1 then return fail('err_debt', debt) end
    if type(seen) ~= 'number' or sum < seen then return fail('err_changed') end
    vacate(id)
    core:AddMoney(src, 'bank', sum, 'sale:housing')
    if debt > 0 then Economy.Collect(debt, 'shop:housing_mortgage') end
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
    -- an agent's part comes off as well, so ask for a bit more than is owed
    if price ~= 0 and row.debt > 0 and price < math.ceil(toSettle(row) * 1.1) then return fail('err_debt', toSettle(row)) end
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

-- Takes money for the mortgage; debt is how much of it that clears. timed: taken on its date, which is what earns credit score.
local function payMortgage(src, row, amount, debt, timed)
    if (core:GetMoney(src, 'bank') or 0) < amount or not core:RemoveMoney(src, 'bank', amount, 'shop:housing_mortgage') then return false end
    Economy.Collect(amount, 'shop:housing_mortgage')
    if timed and row.missed == 0 then tellBank(row.cid, 'OnTime') end
    local week = Config.Rent.Days * DAY
    row.debt, row.missed = row.debt - debt, 0
    row.due = math.max(row.due + week, os.time() + week // 2)
    if row.debt <= 0 then
        row.debt, row.loan, row.total, row.rent, row.due = 0, 0, 0, 0, 0
        if timed then tellBank(row.cid, 'PaidOff') end
        H.notify(src, 'mortgage_done', 'success', H.label(row.id))
        H.log(Config.LogSales, 'mortgage_done', { src = src, title = 'Mortgage paid off', level = 'success', fields = { { name = 'Home', value = H.label(row.id) } } })
    end
    H.save(row)
    return true
end

own('settle', function(src, _, row, seen)
    if row.debt == 0 then return fail('err_generic') end
    local amount = toSettle(row)
    if type(seen) ~= 'number' or amount > seen then return fail('err_changed') end
    if not payMortgage(src, row, amount, row.debt, false) then return fail('err_funds', amount) end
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
    if row.kind ~= 'rented' and row.debt == 0 then return fail('err_generic') end
    if row.due - os.time() > Config.Rent.Days * DAY then return fail('err_ahead') end
    if row.debt > 0 then
        local part = math.min(row.rent, row.debt)
        if not payMortgage(src, row, part, part, false) then return fail('err_funds', part) end
    elseif not payRent(src, row) then return fail('err_funds', row.rent) end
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

-- The bank sells the home like the owner could have. What is left after the debt is for the owner, and a debt that remains is dropped.
local function repossess(row, src, why)
    local id, cid, name, debt = row.id, row.cid, row.name, row.debt
    local rest = sellValue(row) - toSettle(row)
    vacate(id)
    H.sendOpen()
    tellBank(cid, 'Default')
    H.notify(src, 'repossessed', 'error', H.label(id))
    if rest > 0 then
        if src and core:GetCitizenId(src) == cid and core:AddMoney(src, 'bank', rest, 'sale:housing') then H.notify(src, 'repossessed_rest', 'info', rest)
        else
            ledger(cid, rest, 'sale:housing') -- paid out later as a transfer
            MySQL.insert('INSERT INTO rsg_housing_payouts (citizenid, home, amount) VALUES (?, ?, ?)', { cid, id, rest })
        end
    end
    H.log(Config.LogRent, 'repossessed', { src = src, title = 'Home taken by the bank', level = 'warn', fields = {
        { name = 'Home', value = H.label(id) }, { name = 'Owner', value = ('%s (%s)'):format(name, cid) }, { name = 'Reason', value = why },
        { name = 'Still owed', value = '$' .. debt }, { name = 'Paid to the owner', value = '$' .. math.max(0, rest) } } })
end

local function collectMortgage(row, now)
    local src, part = H.srcOf[row.cid], math.min(row.rent, row.debt)
    if not src then
        if M.InactiveDays > 0 and now - row.due > M.InactiveDays * DAY then repossess(row, nil, 'Owner away') end
        return
    end
    if core:IsDead(src) ~= false then return end
    if row.due > now then
        -- told once per login, a day ahead, when the money is not there
        if row.due - now < DAY and reminded[row.id] ~= H.since[row.cid] and (core:GetMoney(src, 'bank') or 0) < part then
            reminded[row.id] = H.since[row.cid]
            if row.missed >= M.MaxMissed - 1 then H.notify(src, 'mortgage_last', 'error', H.label(row.id), part)
            else H.notify(src, 'mortgage_soon', 'warn', H.label(row.id), part) end
        end
        return
    end
    if payMortgage(src, row, part, part, true) then
        if row.debt > 0 then H.notify(src, 'mortgage_paid', 'info', H.label(row.id), part, row.debt) end
        return
    end
    local last = row.missed >= M.MaxMissed - 1
    if last and GetGameTimer() - (H.since[row.cid] or 0) < M.GraceMinutes * 60000 then
        if reminded[row.id] ~= H.since[row.cid] then
            reminded[row.id] = H.since[row.cid]
            H.notify(src, 'mortgage_last', 'error', H.label(row.id), part)
        end
        return
    end
    if last then return repossess(row, src, 'Mortgage not paid') end
    row.missed, row.due = row.missed + 1, now + M.RetryHours * 3600
    reminded[row.id] = H.since[row.cid]
    H.save(row)
    tellBank(row.cid, 'Missed')
    H.notify(src, 'mortgage_missed', 'warn', H.label(row.id), part, row.missed, M.MaxMissed)
    if row.missed == M.MaxMissed - 1 then H.notify(src, 'mortgage_last', 'error', H.label(row.id), part) end
    H.log(Config.LogRent, 'mortgage_missed', { src = src, title = 'Mortgage payment missed', level = 'warn', fields = {
        { name = 'Home', value = H.label(row.id) }, { name = 'Missed', value = ('%d of %d'):format(row.missed, M.MaxMissed) } } })
end

function H.collectRent()
    local now, R = os.time(), Config.Rent
    for _, row in pairs(H.homes) do
        if row.debt > 0 then collectMortgage(row, now)
        elseif row.kind == 'rented' and row.due <= now then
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
-- For staff (rsg-admin): every home that has an owner or a tenant.
exports('GetTaken', function()
    local list = {}
    for id, row in pairs(H.homes) do
        if row.cid ~= '' then list[#list + 1] = { key = id, label = H.label(id), owner = row.cid, name = row.name, kind = row.kind, price = row.price, debt = row.debt } end
    end
    return list
end)
-- For staff: takes a home back without paying anything. owner: who has it according to the caller, so a new owner never loses it by mistake.
-- What is in the storage is kept for the old owner at the agency. The caller tells the player.
exports('TakeBack', function(id, owner)
    local row = H.homes[id]
    if not H.ready or not row or row.cid == '' or row.cid ~= owner then return false end
    local name = row.name
    vacate(id)
    H.sendOpen()
    H.log(Config.LogRent, 'released', { title = 'Home taken back by staff', level = 'admin', fields = {
        { name = 'Home', value = H.label(id) }, { name = 'Owner', value = ('%s (%s)'):format(name, owner) } } })
    return true
end)
-- Completes a deal an agent made. The caller has checked the price and that the buyer agreed. Returns ok, error key, price, by an owner.
-- With kind 'mortgage', term is the number of the term in Quote.
exports('Deal', function(src, id, kind, price, cut, term)
    price = math.tointeger(price)
    if not price or price < 1 or (kind ~= 'buy' and kind ~= 'rent' and kind ~= 'mortgage') then return false, 'err_generic' end
    src = tonumber(src)
    if kind == 'mortgage' then
        local cid = core:GetCitizenId(src)
        if not cid or not trusted(creditScore(cid)) or core:GetCitizenId(src) ~= cid then return false, 'err_generic' end
    end
    local res = deal(src, id, kind, price, cut, term)
    return res.ok, res.err, res.price, res.seller ~= nil
end)
-- The mortgage a character can get for a home of the agency at this price: { deposit, missed, terms = { { weeks, weekly } } }, or nil.
exports('Quote', function(cid, price)
    if not M.Enabled or not trusted(creditScore(cid)) then return nil end
    local q = quote(price)
    q.missed = M.MaxMissed
    return q
end)
-- The running mortgages of a character, for the bank.
exports('GetMortgages', function(cid)
    local list = {}
    for id, row in pairs(H.homes) do
        if row.cid == cid and row.debt > 0 then
            list[#list + 1] = { home = id, name = H.label(id), debt = row.debt, total = row.total, weekly = math.min(row.rent, row.debt), nextIn = math.max(0, row.due - os.time()), missed = row.missed }
        end
    end
    return list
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
