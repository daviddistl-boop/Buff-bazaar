# Buff Bazaar

*Formerly Potion Picker.*

**Which potions, elixirs, flasks, scrolls and enhancements on the auction house are best for me – and which are the best value?**

A standalone addon for WoW Forever: one list, grouped and collapsible, with the best and the cheapest choice marked –
in its own window (`/bazaar` or the minimap button), with its own settings (*Options → AddOns → Buff Bazaar*).
If you use [OneForAll](https://www.curseforge.com/wow/addons/oneforall-forever), it also shows up there as a plugin page (optional).

Languages: English and German (follows your game client).

## What it shows
- Every potion, elixir, flask and scroll the auction house offers, **grouped by effect**:
  healing potions, mana potions, Strength, Agility, Stamina, Intellect, Spirit, attack power, spell damage (per school),
  healing, armor, maximum health/mana, fire/frost/… protection, resistances and "Other" (swiftness, free action …).
- **Buff food** ("Well Fed") in its own groups by effect, e.g. *Buff food: Stamina*. Plain food and drinks are left out.
- **Weapon, shield and armor enhancements** in their own groups: sharpening stones and weightstones (weapon damage,
  critical strike), wizard and mana oils, armor kits and shield spikes.
- **What is already applied:** armor kits and enchants on chest, legs, hands and feet, an active stone or oil on your
  weapons, a spike on your shield. Enhancements that would improve nothing are marked *no gain*.
- **What you already have:** owned items are always listed, the group header shows your stock (bags and bank).
- **Restock targets:** every group aims for one full stack by default; right-click a group to set your own amount
  (per character, 0 = no target). The header shows what's
  missing. Groups that are full are hidden until something is missing again; *Only restock* also hides groups without a
  target. In the auction house tab, the **Stock** page on the right lists every group with a box for the amount, and
  picking an item suggests the missing amount.
- **Only what helps your class** (a warrior sees no mana potions or Intellect scrolls). *Show all* turns that off.
- **Minimum duration** (optional): hide everything that lasts shorter, e.g. under 30 minutes. Instant potions stay.
- **Only what you can use at your level** (optionally items for the next few levels, in red).
- Per group:
  - **★ Best** – the strongest one you can use right now (with a price).
  - **€ Best value** – the lowest price per point among those with at least 50 % of the best effect
    (adjustable). Without this limit the "best value" would usually be the weakest potion.
- **Preferred duration** (settings / *Stock*): when restocking, prefer items that last at least this long.
- **Main effect** per character (settings): for armor kits, weapon oils/stones and food – where only one works at a
  time – only the matching effect gets a target and is restocked.
- **Missing buff warning:** in dungeons, raids and at ready checks – elixir, food, weapon oil missing? (`/bazaar buffs`)
- **Restock with reagents:** what you craft cheaper is restocked as reagents; vendor reagents are listed separately.
- **Character window:** hover a primary stat to see what the suggested item would add (new value, ≈ crit, armor …).
- **Craft it yourself:** open your profession window once – items that are cheaper to craft from reagents
  (auction house or vendor) get a hammer; the tooltip shows cost, difference and reagents.
- **Cost per hour:** what an item costs for one hour of its effect – in the tooltip, and as sort mode *per hour*
  (then the last column shows it).
- Columns: how many you own (bags and bank), level, duration, effect, price, price per point (per 100 points for potions that restore hundreds).
- Click a row while the auction house is open: it searches for that item. Shift-click links it in chat.

## Tab in the auction house
A tab **Buff Bazaar** at the bottom of the auction house window: the same list on the left, a buy area on the right.
1. Click an item, set the quantity.
2. **Check price** asks the auction house for the current total (nothing is bought yet).
3. **Buy** asks once more (quantity, total, what's still missing) and then buys exactly that. A red warning shows when the price is more than 50 % above the usual price.

**Restock all** (under *Stock*): buys what's missing in every group – the best value in the missing amount. A dialog
shows the shopping list and the estimated total first; then one click on **Buy** per item, *Skip* and *Stop* any time.

Commodities can be bought in any quantity; single auctions (and the old auction house) one stack per click –
always the cheapest per item, never your own. Purchases arrive by mail.
Turn the tab off or let it open first in the settings.

## Buff bar
A small bar with the elixirs, flasks, scrolls, food and weapon oils/stones from your bags. Click to use.
An item only shows up when it is **stronger than a buff you already have** (or that buff runs out soon):
scrolls are compared with scrolls and class buffs (they don't stack), elixirs with elixirs, flasks with flasks,
food with "Well Fed"; oils and stones disappear while your main hand already has a temporary enchant. Hidden in combat (Blizzard doesn't allow
changes to click buttons there). Drag to move, right-click to lock. `/bazaar bar [lock|unlock|reset]`.

## Prices
Price sources:
1. **Own scan** – open the auction house and press **Scan AH** (or `/bazaar scan`).
   It reads the lowest price of every consumable and item enhancement, plus a search for each kind of enhancement.
2. **Auctionator** (its public API)
3. **TradeSkillMaster** (`DBMinBuyout`, otherwise `DBMarket`)

*Automatic* uses the own scan while it is fresh (24 h, adjustable), then Auctionator, then TSM.

## How it knows what an item does
It reads the item's "Use:" text from the tooltip (English and German), so new WoW Forever items work without anyone
maintaining a list. The candidates come from a starter list (all scrolls and common potions), your bags, the auction house scan and – if installed – OneForAll's alchemy recipes.

## Window, settings and minimap button
- `/bazaar` or the **minimap button** opens the list in its own window; the gear in the title bar opens the settings.
- **Settings:** *Options → AddOns → Buff Bazaar* or `/bazaar config`.
- **Minimap button:** click opens the list, right-click scans the auction house (when open) or opens the settings,
  drag moves it around the minimap. `/bazaar minimap` or the settings hide it.

## OneForAll (optional)
Not needed. If it is installed, Buff Bazaar also uses its public `OneForAll_API` (version 1, see
[docs/OneForAll_API.md](docs/OneForAll_API.md)):
- page **Buffs & enhancements** in the *3rd party plugins* tab (jigsaw symbol)
- page **Buff Bazaar settings** in OneForAll's look
- an element for the info bar (info bar → right-click → *Other addons*): click opens the list, right-click scans

## Commands
- `/bazaar` or `/buffbazaar` – open the list
- `/bazaar scan` – scan the auction house (it must be open)
- `/bazaar all` – show everything / only what helps your class
- `/bazaar config` – settings
- `/bazaar forget` – forget which buffs block which items (learned by the buff bar)
- `/bazaar minimap` – minimap button on/off
- `/bazaar bar [lock|unlock|reset]` – buff bar on/off, lock, reset position
- `/bazaar check <item link or ID>` – how Buff Bazaar reads an item (to report wrong effects)
- `/bazaar debug` – show what the auction house answers while checking a price or buying

## Development
- `lua tests/run.lua` (Lua 5.1 or newer) – tests outside the game (effect parsing in English and German, list, OneForAll registration, scan)
- `python tools/build_zip.py` – builds `dist/BuffBazaar-<version>.zip`
- Release: see [RELEASE.md](RELEASE.md)

## License
[MIT](LICENSE): use, change and share the code freely, as long as the copyright and license notice stay with it.
(Exception: `docs/OneForAll_API.md` is OneForAll's own documentation, included for reference.)
