-- The three mansions of A Safehouse in the Hills (mp2025_02). They have the same plan, so everything inside is written once, as a distance
-- from the middle of the house: x, y, z along the walls of the house, z being the floor. The numbers come from the scripts of the game.
-- The way in is the gate. Behind it a player is in the private world of the home, with the house, the grounds and the pool.
local MANSIONS = {
    -- house: the middle of the house and how it is turned. garage: the same for the garage below it. arrive: just inside the gate.
    tongva = { house = vector4(-2586.065, 1909.995, 166.37543, -84.083), garage = vector3(-2568.9338, 1920.2028, 155.51825), arrive = vector4(-2559.9, 1913.1, 167.9, 96.3),
        gate = { vector3(-2559.1245, 1910.828, 169.0264), vector3(-2556.6318, 1915.7063, 169.0264) } },
    richman = { house = vector4(-1666.3678, 478.9271, 128.22156, 17.77), garage = vector3(-1679.8766, 493.596, 117.36438), arrive = vector4(-1689.3, 485.7, 128.06, 230.9),
        gate = { vector3(-1688.2344, 487.7502, 129.2232), vector3(-1693.461, 486.247, 129.2232) } },
    vinewood = { house = vector4(539.7012, 749.08936, 201.36165, -51.69), garage = vector3(548.6964, 766.88684, 190.50447), arrive = vector4(538.0, 773.05, 201.2, 159.6),
        gate = { vector3(540.3844, 772.7793, 202.3633), vector3(536.9908, 777.0703, 202.3633) } },
}

Config.Mansion = {
    Radius = 115.0,           -- metres from the middle of the house in which a player counts as on the estate
    DrinkSeconds = 60,        -- between two drinks from the bar
    DrinkThirst = 15,
    GateModels = { 'prop_lrggate_01c_l', 'prop_lrggate_01c_r' },

    -- Floors the lift stops at, from the top down. The basement has the club and the upper garage, the vault floor the lower garage.
    Lift = {
        { name = 'main', at = vector4(20.713, -0.432, 0.0, 54.083) },
        { name = 'rooms', at = vector4(20.713, -0.432, -3.654, 54.083) },
        { name = 'club', at = vector4(22.022, -5.349, -10.857, 90.0) },
        { name = 'vault', at = vector4(21.989, -5.205, -15.285, 90.0) },
    },
    Vault = vector3(18.99, 10.86, -15.285),     -- the storage of the home
    Wardrobe = vector3(36.6, -2.9, -3.654),     -- in the main bedroom
    Bars = { vector3(32.123, -4.093, -10.857), vector3(3.664, -10.458, 0.0) },

    -- Gym on the terrace by the pool, and yoga mats on the roof terrace. at: where the animation of the game is played.
    Gym = {
        { name = 'bench', at = vector4(25.6192, -21.8532, 0.6851, 108.03), dict = 'anim@scripted@freemode@ig13_bench_press@male', enter = 'left_enter', loop = 'normal_rep', exit = 'left_exit', prop = 'prop_barbell_60kg' },
        { name = 'curl', at = vector4(18.0514, -22.1767, 0.0837, 182.23), dict = 'anim@scripted@freemode@ig8_barbell@male@', enter = 'enter', loop = 'low_intensity_rep', exit = 'exit', prop = 'prop_curl_bar_01' },
        { name = 'pushups', at = vector4(22.8056, -21.9318, -0.0766, 180.0), dict = 'anim@scripted@freemode@ig5_push_ups@male@', enter = 'front_enter', loop = 'push_up_loop', exit = 'exit' },
        { name = 'situps', at = vector4(20.5008, -21.9448, -0.0766, 180.0), dict = 'anim@scripted@freemode@ig6_sit_ups@male@', enter = 'front_ent', loop = 'sit_up_loop', exit = 'exit' },
        { name = 'chinups', at = vector4(15.6956, -22.0289, 0.9284, 180.0), dict = 'anim@scripted@freemode@ig7_chin_ups@male@', enter = 'enter', loop = 'normal_rep', exit = 'exit' },
        { name = 'yoga', at = vector4(-1.53, -10.12, 4.13, 180.0), dict = 'anim@scripted@freemode@ig9_yoga@male@', poses = 10 },
        { name = 'yoga', at = vector4(1.40, -11.54, 4.13, 180.0), dict = 'anim@scripted@freemode@ig9_yoga@male@', poses = 10 },
        { name = 'yoga', at = vector4(4.28, -10.10, 4.13, 180.0), dict = 'anim@scripted@freemode@ig9_yoga@male@', poses = 10 },
        { name = 'yoga', at = vector4(7.21, -11.50, 4.13, 180.0), dict = 'anim@scripted@freemode@ig9_yoga@male@', poses = 10 },
    },
    PoseSeconds = 8,

    -- One pet, only drawn for the people in the home. Each visit it lies in one of its places.
    Pets = {
        cat = { model = 'a_c_cat_01', dict = 'cat' }, husky = { model = 'a_c_husky', dict = 'husky' }, retriever = { model = 'a_c_retriever', dict = 'retriever' },
        shepherd = { model = 'a_c_shepherd', dict = 'shepherd' }, poodle = { model = 'a_c_poodle', dict = 'poodle' }, pug = { model = 'a_c_pug', dict = 'pug' }, westy = { model = 'a_c_westy', dict = 'westy' },
    },
    CatSpots = { vector4(1.2103, -4.1915, 0.9954, 0.0), vector4(-4.137, 9.801, -3.553, 0.0) },
    DogSpots = { vector4(-21.66, -18.04, -0.055, 271.5), vector4(39.606, -4.218, -3.654, 90.0) },

    -- Garage places, from the middle of the garage. The first ten are on the upper floor.
    Bays = {},

    -- What the owner can choose. The first of each list is what a home starts with. The names are parts of the game's own interior.
    Looks = {
        { name = 'style', options = { 'cali', 'loft', 'holly' } },
        { name = 'wallpaper', options = { 'deco', 'rustic', 'coastal', 'subtle', 'safari', 'popart' } },
        { name = 'tint', options = { 'cream', 'mint', 'lavender', 'salmon' } },
        { name = 'season', options = { 'none', 'xmas', 'halloween', 'lunar', 'birthday' } },
        { name = 'pet', options = { 'none', 'cat', 'husky', 'retriever', 'shepherd', 'poodle', 'pug', 'westy' } },
    },
    Styles = {
        cali = { 'set_style_cali', 'set_elev_cali', 'set_art_coastal', 'set_trophy_planter', 'set_shelving_planter' },
        loft = { 'set_style_loft', 'set_elev_loft', 'set_art_loft', 'set_loft_trophy_planter', 'set_loft_shelving_planter' },
        holly = { 'set_style_holly', 'set_elev_holly', 'set_art_regency', 'set_reg_trophy_planter', 'set_reg_shelving_planter' },
    },
    StyleTints = { cali = 'set_style_cali_tint', loft = 'set_style_loft_tint', holly = 'set_style_reg_tint' },
    BaseSeasons = { xmas = 'set_base_xmas', halloween = 'set_base_halloween', lunar = 'set_base_new_year' },
    -- The assistant's tablets and the piles of money are left out.
    Off = { 'set_ai_tablets_01', 'set_ai_tablets_02', 'set_ai_tablets_03', 'set_michael_poster' },
    BaseOff = { 'set_base_ai_tablets_01', 'set_base_ai_tablets_02', 'set_base_ai_tablets_03', 'set_vault_door_closed',
        'set_base_vault_00', 'set_base_vault_01', 'set_base_vault_02', 'set_base_vault_03', 'set_base_vault_04' },
}
for _, z in ipairs({ 0.6376, -4.0288 }) do
    for _, y in ipairs({ -24.8865, -20.7417, -14.3925, -10.1505, 6.8381, 11.1438, 17.3683, 21.7255 }) do Config.Mansion.Bays[#Config.Mansion.Bays + 1] = vector4(-4.58, y, z, 270.0) end
    Config.Mansion.Bays[#Config.Mansion.Bays + 1] = vector4(2.9498, 29.4998, z, 176.63)
    Config.Mansion.Bays[#Config.Mansion.Bays + 1] = vector4(8.9362, 18.0617, z, 123.98)
end

-- A place of the plan above in the world. up: metres above the floor (a standing player's position is 1 metre up).
function MansionPoint(house, p, up, from)
    local o, turn = from or house, math.rad(house.w)
    local c, s = math.cos(turn), math.sin(turn)
    return vector3(o.x + p.x * c - p.y * s, o.y + p.x * s + p.y * c, o.z + p.z + (up or 0.0))
end
function MansionSpot(house, p, up, from)
    local at = MansionPoint(house, p, up, from)
    return vector4(at.x, at.y, at.z, (p.w + house.w) % 360.0)
end

-- The same as the other interiors, and the mansion itself for client/mansion.lua and server/mansion.lua.
for name, m in pairs(MANSIONS) do
    Config.Interiors[name] = {
        door = vector4(m.arrive.x, m.arrive.y, m.arrive.z + 1.0, m.arrive.w),
        wardrobe = MansionPoint(m.house, Config.Mansion.Wardrobe, 1.0),
        storage = MansionPoint(m.house, Config.Mansion.Vault, 1.0),
        mansion = m,
    }
end
