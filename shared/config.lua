Config = {}

Config.AutoDatabase = true    -- make the tables on start (otherwise import sql/rsg-housing.sql)
Config.UseTarget = true       -- rsg-target at doors and garages; without it a marker and the E key are used
Config.Command = 'homes'      -- opens the page with all homes (false for none)
Config.LeaveCommand = 'leavehome' -- puts you outside when you are stuck in a home (false for none)
Config.Signs = true           -- for-sale boards at buildings with a free home
Config.SaleBlips = false      -- homes for sale on the map from the start; players can switch this on the page
Config.Blips = { home = { sprite = 40, colour = 3 }, sale = { sprite = 350, colour = 5 } }

Config.DoorDistance = 3.0     -- metres from a door
Config.GarageDistance = 6.0   -- metres from a garage spot
Config.MaxHomes = 2           -- homes a character can own or rent at the same time
Config.MaxKeys = 5            -- keys for friends, per home
Config.KeyDistance = 6.0      -- metres between you and the friend who gets a key
Config.LookMinutes = 3        -- how long anybody can look round a free home

-- price: to buy. rent: per week. garage: cars. slots and weight (grams): the storage.
-- rsg-economy's shop price (buying), service price (rent) and tax are added on top.
Config.Classes = {
    small     = { price = 30000,  rent = 750,   garage = 2,  slots = 30, weight = 80000 },
    medium    = { price = 80000,  rent = 2000,  garage = 6,  slots = 45, weight = 150000 },
    luxury    = { price = 220000, rent = 5500,  garage = 10, slots = 60, weight = 250000 },
    house     = { price = 350000, rent = 8750,  garage = 10, slots = 70, weight = 350000 },
    penthouse = { price = 500000, rent = 12500, garage = 10, slots = 80, weight = 500000 },
    mansion   = { price = 1500000, rent = 37500, garage = 20, slots = 120, weight = 1000000 }, -- see shared/mansions.lua
}
Config.PayFrom = { 'bank', 'cash' } -- the first one that covers the whole price
Config.SellBack = 70          -- percent the agency pays for a home (of the price paid or today's price, the lower one)
Config.ListRange = { min = 50, max = 200 } -- percent of today's price a player can ask for their own home

-- Rent is taken from the bank, only while the tenant is online.
Config.Rent = {
    Days = 7,                 -- between two payments
    RetryHours = 24,          -- after a missed payment
    MaxMissed = 3,            -- missed payments in a row before the tenant loses the home
    InactiveDays = 30,        -- a rented home becomes free when the rent is this many days late because the tenant never comes (0 for never)
}

-- Mortgages, for homes of the agency (not for homes offered by players). The bank pays the home, the player pays a deposit and then
-- every Config.Rent.Days days, taken from the bank only while they are online.
Config.Mortgage = {
    Enabled = true,
    Deposit = 20,             -- percent of the price, paid at once
    Terms = { { weeks = 10, rate = 6 }, { weeks = 20, rate = 12 }, { weeks = 30, rate = 18 } }, -- payments and interest in percent
    MinScore = 450,           -- credit score needed, when rsg-banking runs (0 for everybody)
    SettleDiscount = 50,      -- percent of the remaining interest that is dropped when it is paid off early
    RetryHours = 24,          -- after a missed payment
    MaxMissed = 3,            -- missed payments in a row before the bank takes the home
    GraceMinutes = 30,        -- the home is never taken in the first minutes after a login, so there is time to pay
    InactiveDays = 60,        -- the home is also taken when a payment is this many days late because the player never comes (0 for never)
}

-- With an estate agent on duty (rsg-realestate) buyers go through the agent first. If no agent helps, the sign sells for this many minutes.
Config.SignMinutes = 15

-- Belongings of a home that was sold, lost or left are kept here until the owner collects them (the agency at Arcadius).
Config.Office = { coords = vector3(-119.81, -609.80, 36.28), distance = 4.0 }

-- Discord log (rsg-core webhook channel "housing").
Config.LogSales = true        -- bought, rented, sold and left
Config.LogRent = true         -- missed rent and evictions
Config.LogKeys = false        -- keys given and taken
Config.LogAlert = 500000      -- a sale from this price on pings the role
