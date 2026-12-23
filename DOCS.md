# rsg-housing documentation

## Homes
`shared/homes.lua` has three lists:
- `Config.Interiors`: the door, wardrobe and storage of each interior.
- `Config.Buildings`: the entrance, garage spot and for-sale board. They are the places GTA Online uses for the same properties.
- `Config.Homes`: one line per home with its building, unit, class, interior and price factor.

To add a home, add a line with a new number to `Config.Homes`. Do not reuse the number of a home that players have had.

Some apartments (for example Weazel Plaza and 3 Alta St) use the interior of a similar apartment, because no public source confirms the position of their own.

Classes (`Config.Classes`), before the multipliers and tax of rsg-economy:

| Class | Homes | Price | Rent a week | Garage | Storage |
|---|---|---|---|---|---|
| small | 10 | $30,000 | $750 | 2 | 80 kg |
| medium | 13 | $80,000 | $2,000 | 6 | 150 kg |
| luxury | 22 | $220,000 | $5,500 | 10 | 250 kg |
| house | 10 | $350,000 | $8,750 | 10 | 350 kg |
| penthouse | 3 | $500,000 | $12,500 | 10 | 500 kg |

`factor` changes the price and rent of one home: Eclipse Towers apartments cost more, homes in Paleto Bay, Sandy Shores and Grapeseed less.

## Privacy
Everybody in a home is in routing bucket `30000 + home number`. The server moves players there and back; voice, storage and other players follow the bucket. Before going in, the character is saved, so a player who disconnects inside comes back at the door. A watchdog puts the bucket right when a player leaves in another way (hospital, staff teleport).

## Buying, renting and selling
- The price on the page is sent back with the request. When it went up in the meantime, nothing is bought.
- Buying uses the shop price and tax, rent the service price and tax. The rent stays what it was when the tenant moved in.
- Selling back pays `Config.SellBack` percent of the price paid or today's price, whichever is lower.
- A home offered by its owner costs what the owner asks (`Config.ListRange`). The seller gets the money in the bank, also when offline (paid at the next login). No tax is taken.
- When a tenancy ends, keys are gone, parked cars are at the dealership again, and the storage is kept for the owner at `Config.Office`. The next owner gets an empty storage.
- A rented home whose tenant has not come for `Config.Rent.InactiveDays` days after the rent was due becomes free.
- A deleted character loses homes, keys and stored belongings.

## Estate agents
When rsg-realestate has an agent on duty, the door page offers **Ask an agent**. If nobody takes the request in time, or the agent does not finish, the player can buy at the door for `Config.SignMinutes` minutes.

## Garages
A parked car is saved and removed by rsg-dealership; this resource only remembers where it is. Only cars bought at the dealership can be parked, by their owner, who needs a home or a key in that building.

## Commands
| Command | What it does |
|---|---|
| `/homes` | All homes and your own homes |
| `/leavehome` | Puts you outside |

## Exports
Server:
- `GetHome(id)`, `GetHomes()`: name, class, status (`free`, `listed`, `taken`), price, rent, garage, storage.
- `GetPlayerHomes(citizenid)`: `{ id, name, kind }`.
- `HasAccess(src, id)`, `GetHomeOf(src)` (the home a player is in, or nil).
- `Show(src, id, minutes)`, `Leave(src)`: in and out of a home that is free or offered.
- `Deal(src, id, 'buy' | 'rent', price, cut)`: completes a deal at an agreed price. `OpenSign(src, id)`: lets a player buy at the door although an agent is on duty. Both are for rsg-realestate; the caller checks the price and that the buyer agreed.

Client: `Open('homes' | 'mine')`, `GetHome()`.

Server event: `rsg-housing:server:left (src, home)`.

## Tables
`rsg_housing_homes`, `rsg_housing_keys`, `rsg_housing_cars`, `rsg_housing_storage` (belongings of homes that were left), `rsg_housing_payouts` (money for sellers who were offline). The items are in `rsg_stashes` of rsg-inventory, as `home:<number>:<tenancy>`.

## Money reasons
`shop:housing`, `service:rent`, `sale:housing`, `transfer:housing`.

## Security
The server checks the distance to the door or garage, the owner, keys, prices and money, and that the player is alive, on foot and not in cuffs. The storage cannot be opened by asking rsg-inventory directly. Storages have to be opened next to their marker.

## Check in game
Door, garage and board positions, the wardrobe and storage points, and that every interior is loaded.

## Discord log
Channel `housing`: `set rsg_webhook_housing "..."`. Switches: `Config.LogSales`, `Config.LogRent`, `Config.LogKeys`, `Config.LogAlert`.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
