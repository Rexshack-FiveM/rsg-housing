# rsg-housing

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

Players buy or rent a home with its own storage, wardrobe and garage, and share it with friends. 61 homes in 43 buildings, from small apartments to three mansions, use interiors that are already in the game, so no MLO has to be downloaded.

## For players
1. Buildings with a free home have a for-sale board. All homes are also listed in the **Homes** app on the phone and with `/homes`.
2. Go to the door. **Look round** a free home for three minutes, **buy** it, or **rent** it by the week. With an estate agent on duty (rsg-realestate) you ask the agent first; if nobody helps, you buy at the door yourself.
3. Inside you find your **storage** and your **wardrobe** at the markers.
4. Park your own car at the **garage** marker of the building and take it out there again.
5. **My homes** on the page: give keys to up to five friends, sell the home to the agency for 70% of its price, offer it to other players for your own price, pay rent ahead or end the rent.
6. Somebody at the door can ring. The person inside lets them in at the door.

Every home is private. Two apartments with the same interior never meet each other.

**Mortgage:** pay 20% now and the rest in 10, 20 or 30 weekly payments. The bank looks at your credit score. After three missed payments in a row the bank takes the home; you are warned before that, and your belongings are kept for you.

Rent is taken from the bank every seven days, only while you are online. After three missed payments in a row the home is lost. The things in the storage are never lost: collect them at the estate agency in the Arcadius building.

**Mansions:** The Tongva Estate, Richman Villa and The Vinewood Residence are the top homes. You go in at the gate and have the whole estate to yourself: house, grounds and pool. Inside there are a lift, a vault for your storage, two bars, a gym on the terrace, yoga mats on the roof, room for 20 cars and a pet if you like. Choose the style, wallpaper, colour, season and pet under **My homes > Decorate**.

Stuck in a home? `/leavehome` puts you outside.

## Install
1. Requires rsg-core 2.17.0, rsg-inventory, oxmysql and **rsg-ipl** (loads the interiors). Add `ensure rsg-housing` to server.cfg after rsg-ipl, rsg-inventory and rsg-dealership.
   The mansions need the module `a_safehouse_in_the_hills` of rsg-ipl (on by default).
2. Used when they run: rsg-dealership 1.12.0 (garages; required for them), rsg-customs 1.1.0 (paint and parts on the cars shown in a mansion's garage), rsg-banking 2.1.0 (credit score for mortgages), rsg-character (wardrobe), rsg-realestate (estate agents), rsg-phone 1.12.0 (Homes app), rsg-target, rsg-economy and rsg-anticheat.
3. The tables are made on start. To do it by hand, import `sql/rsg-housing.sql` and set `Config.AutoDatabase = false`.
4. No items.

Settings and prices: `shared/config.lua`; homes, doors and interiors: `shared/homes.lua`; mansions: `shared/mansions.lua`. Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

See DOCS.md for details.

## Discord log
Uses the shared webhook system of rsg-core, channel `housing`. Set `set rsg_webhook_housing "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Logged: homes bought, mortgages, rented, sold and left (`Config.LogSales`), missed rent and mortgage payments, evictions and homes taken by the bank (`Config.LogRent`) and, off by default, keys (`Config.LogKeys`). Sales from `Config.LogAlert` on ping the role.

## 1.2.0: separate garages
A car parked at a home can no longer be collected at the dealership, only at that home. When the home or the key is gone, its cars go to the dealership. The phone shows the home a car is at (export `GetPlace`). Needs rsg-dealership 1.12.0: update both together.

## 1.3.0: mansions
Three mansions, the new class `mansion`, and decorating them. An existing table gets the column `look` on start. Update rsg-realestate (1.2.0) and rsg-customs (1.1.0) too.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
