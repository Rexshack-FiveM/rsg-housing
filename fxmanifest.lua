fx_version 'cerulean'
game 'gta5'
name 'rsg-housing'
author 'RexShack'
version '1.3.0'
repository 'https://github.com/Rexshack-FiveM/rsg-housing'
description 'RSG housing for FiveM for GTA V Enhanced: buy or rent apartments, houses and mansions that use the interiors of the game, with storage, wardrobe, garage and keys'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua', 'shared/homes.lua', 'shared/mansions.lua' }
client_scripts { 'client/main.lua', 'client/inside.lua', 'client/mansion.lua', 'client/page.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', '@rsg-core/shared/economy.lua', 'server/main.lua', 'server/inside.lua', 'server/mansion.lua', 'server/deals.lua', 'server/garage.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core', 'rsg-inventory', 'oxmysql' }
