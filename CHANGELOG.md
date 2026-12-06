# Changelog

## 0.3.0
- New: tab "Potions & scrolls" at the bottom of the auction house. Left the list, right a buy area:
  pick an item, set the quantity, "Check price" asks the auction house for the real total, "Buy" buys exactly that.
  - Commodities in any quantity, single auctions and old-style auctions one stack per click (cheapest per item, never your own).
  - Warning when the price is more than 50 % above the usual price, no purchase without enough gold.
  - "Show in auction house" opens Blizzard's buy page with the item.
- Settings: tab on/off, open the tab right away with the auction house.

## 0.2.0
- New: weapon, shield and armor enhancements – sharpening stones and weightstones, wizard and mana oils,
  armor kits and shield spikes, each in their own groups (they work together with potions and elixirs).
- Only shown where they help: stones for melee classes, oils for casters, shield spikes for classes with a shield.
- The auction house scan also finds them (item enhancement category and a search for each kind,
  as stones count as trade goods in some clients).
- Settings: each kind can be turned off.

## 0.1.0
- First version: plugin page "Potions & scrolls" for OneForAll, settings page in OneForAll's look, info bar element.
- Potions, elixirs, flasks and scrolls grouped by effect, filtered by class and level, with ★ best and € best value.
- Prices from an own auction house scan, Auctionator or TSM.
- Works without OneForAll in its own window (`/potionpicker`).
