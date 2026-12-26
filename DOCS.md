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
| mansion | 3 | $1,500,000 | $37,500 | 20 | 1,000 kg |

`factor` changes the price and rent of one home: Eclipse Towers apartments cost more, homes in Paleto Bay, Sandy Shores and Grapeseed less. The mansions: Tongva 1, Richman 1.15, Vinewood 1.3.

## Privacy
Everybody in a home is in routing bucket `30000 + home number`. The server moves players there and back; voice, storage and other players follow the bucket. Before going in, the character is saved, so a player who disconnects inside comes back at the door. A watchdog puts the bucket right when a player leaves in another way (hospital, staff teleport).

## Mansions
The three estates of A Safehouse in the Hills (`shared/mansions.lua`). They are bought, rented, mortgaged, offered and shown by estate agents like every other home. Nothing in them costs extra.

- **The gate** is the door of the home. It is always locked; whoever goes in stands behind it in the private world of the home, with the house, the grounds and the pool. Getting out: the gate, `/leavehome`, or further than `Config.Mansion.Radius` metres from the house.
- **Garage**: parking and taking out is on the road by the gate. The parked cars (up to 20) are shown in the garage below the house, with their paint and parts from rsg-customs 1.1.0. They are only for looking at.
- **Lift**: living floor, bedrooms, club and garage, vault and lower garage. Without rsg-target: E goes down, G goes up.
- **Vault**: the storage. **Main bedroom**: the wardrobe.
- **Bars**: a free drink (`DrinkThirst`) every `DrinkSeconds`, not in an empty home.
- **Gym** (bench press, barbell, push-ups, sit-ups, chin-ups) on the terrace and four **yoga** mats on the roof terrace. Other people see it. It has no effect on the character.
- **Decorating**: `/homes` > My homes > Decorate, for the owner or tenant. Style, wallpaper, colour, season and pet are saved in the column `look`. Everybody inside sees a change at once. The next owner starts with the first options.
- **Pet**: a cat or one of six dogs lies in one of two places and can be stroked. It only exists in the games of the people inside.

The positions in the house are written once, as a distance from the middle of the house, because the three houses have the same plan.

**Not a bug:** outside the private world the estate is empty and its doors can be open. Somebody who climbs the wall finds an empty house in which nothing works.

**Left out:** the assistant and the mansion missions, the self-driving limo, the workshop and podium in the garage, the armoury, the arcade machines and the cinema.

## Buying, renting and selling
- The price on the page is sent back with the request. When it went up in the meantime, nothing is bought.
- Buying uses the shop price and tax, rent the service price and tax. The rent stays what it was when the tenant moved in.
- Selling back pays `Config.SellBack` percent of the price paid or today's price, whichever is lower.
- A home offered by its owner costs what the owner asks (`Config.ListRange`). The seller gets the money in the bank, also when offline (paid at the next login). No tax is taken.
- When a tenancy ends, keys are gone, parked cars are at the dealership again, and the storage is kept for the owner at `Config.Office`. The next owner gets an empty storage.
- A rented home whose tenant has not come for `Config.Rent.InactiveDays` days after the rent was due becomes free.
- A deleted character loses homes, keys and stored belongings.

## Mortgages
For homes of the agency, at the door or through an estate agent (`Config.Mortgage`). A home offered by a player has to be paid at once.
- **Start**: the deposit (20% of the price) is paid at once. The rest plus interest is paid in 10, 20 or 30 weekly payments (6, 12 or 18%). The buyer owns the home from the first day.
- **Credit score**: with rsg-banking running the bank refuses below `MinScore`. A payment on its date raises the score, a missed one lowers it, and losing the home lowers it a lot (`Config.Credit` in rsg-banking). Without rsg-banking everybody gets one.
- **Payments** are taken from the bank, only while the owner is online. One day ahead, and after a login, the owner is warned when the money is not there. **My homes** has buttons to pay a week ahead and to pay everything off, which drops half of the remaining interest.
- **Missed**: tried again after `RetryHours`. After the second miss the owner gets a last warning, and the third one in a row costs the home. The home is never taken in the first `GraceMinutes` after a login. A home whose owner has not come for `InactiveDays` days after a payment was due is taken as well.
- **The bank takes the home**: it is for sale again. The things in the storage are kept at `Config.Office`, parked cars are at the dealership, keys are gone. The home counts for what the agency would have paid for it (`Config.SellBack`); what is left after the debt goes to the owner's bank account, and a debt that is left is dropped.
- **Selling with a mortgage**: the mortgage is paid off from the price first. To the agency this only works when its price covers the debt; an own price has to be at least 10% above the debt, because an agent's commission comes off too.

## Estate agents
When rsg-realestate has an agent on duty, the door page offers **Ask an agent**. If nobody takes the request in time, or the agent does not finish, the player can buy at the door for `Config.SignMinutes` minutes.

## Garages
A parked car is saved and removed by rsg-dealership; this resource only remembers where it is. It can only be taken out at the same building. Only cars bought at the dealership can be parked, by their owner, who needs a home or a key in that building.

## Commands
| Command | What it does |
|---|---|
| `/homes` | All homes and your own homes |
| `/leavehome` | Puts you outside. Not in handcuffs: an officer on duty who leaves takes players in cuffs within 5 metres along |

## Exports
Server:
- `GetHome(id)`, `GetHomes()`: name, class, status (`free`, `listed`, `taken`), price, rent, garage, storage.
- `GetPlayerHomes(citizenid)`: `{ id, name, kind }`.
- `HasAccess(src, id)`, `GetHomeOf(src)` (the home a player is in, or nil).
- `Show(src, id, minutes)`, `Leave(src)`: in and out of a home that is free or offered.
- `Quote(citizenid, price)`: the deposit and terms of a mortgage, or nil when the bank refuses. `GetMortgages(citizenid)`: the running mortgages.
- `Deal(src, id, 'buy' | 'rent' | 'mortgage', price, cut, term)`: completes a deal at an agreed price; `term` is the number of a term in `Quote`. `OpenSign(src, id)`: lets a player buy at the door although an agent is on duty. Both are for rsg-realestate; the caller checks the price and that the buyer agreed.

Client: `Open('homes' | 'mine')`, `GetHome()`.

Server event: `rsg-housing:server:left (src, home)`.

## Tables
1.1.0 adds the columns `loan`, `total` and `debt` to `rsg_housing_homes`, 1.3.0 the column `look`; an existing table gets them on start.

`rsg_housing_homes`, `rsg_housing_keys`, `rsg_housing_cars`, `rsg_housing_storage` (belongings of homes that were left), `rsg_housing_payouts` (money for sellers who were offline). The items are in `rsg_stashes` of rsg-inventory, as `home:<number>:<tenancy>`.

## Money reasons
`shop:housing`, `shop:housing_mortgage` (deposit and payments), `service:rent`, `sale:housing`, `transfer:housing`.

## Security
The server checks the distance to the door or garage, the owner, keys, prices and money, and that the player is alive, on foot and not in cuffs. The storage cannot be opened by asking rsg-inventory directly. Storages have to be opened next to their marker.

## Check in game
Door, garage and board positions, the wardrobe and storage points, and that every interior is loaded.

Mansions, all of it from the game's scripts and not seen in the game:
- Estimates: the vault and wardrobe points, the for-sale boards, which way you look at the lift.
- That the gates stay closed, and that you stand behind the gate and not in it.
- The lift: all four floors, and that the doors of the rooms open by themselves.
- That style, wallpaper, colour and season change, and which of them have no effect in which style.
- The barbells in your hands, the pet on the floor and not in it, and the cars on their places.

## Discord log
Channel `housing`: `set rsg_webhook_housing "..."`. Switches: `Config.LogSales`, `Config.LogRent`, `Config.LogKeys`, `Config.LogAlert`.

## 1.1.3
Server exports for rsg-admin: `GetTaken()` lists what has an owner, `TakeBack(key, owner)` takes it back without paying anything (only when `owner` still has it).

## 1.1.4: economy
The mortgage of a seller that is paid off by a sale to another player, and what is left for an owner who was away when the home was repossessed, are now reported to rsg-economy (`shop:housing_mortgage`, `sale:housing`).

## 1.2.0: separate garages
A car parked at a home can no longer be collected at the dealership, only at that home. When the home or the key is gone, its cars go to the dealership. The phone shows the home a car is at (export `GetPlace`). Needs rsg-dealership 1.12.0: update both together.

## 1.3.0: mansions
See **Mansions** above. Sales are logged like every other sale; from `Config.LogAlert` they ping the role, so every mansion does. Decorating is not logged.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
