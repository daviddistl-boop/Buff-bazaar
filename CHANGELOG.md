# Changelog

## 0.15.8
- Fix: "Well Fed" hid weaker elixirs and scrolls with the same effect in the buff bar (e.g. spell damage food and
  Lesser Arcane Elixir), although they stack. Food buffs now only count for food and are never remembered as the
  reason why an item is blocked.

## 0.15.7
- Buff bar: which buff blocks an item is now remembered by name, so all ranks count (e.g. every rank of Arcane
  Intellect). A buff still only hides an item when it is at least as strong. What 0.15.6 learned is converted.
- The buff bar corrects itself: when an item and a remembered buff are active at the same time, that buff was not the
  reason and is dropped. With two candidates only the right one is left over time.
- New: `/bazaar forget` clears everything the buff bar learned about blocked items.

## 0.15.6
- Buff bar learns from the game: when using an item from the bar fails with "A more powerful spell is already
  active", Buff Bazaar remembers exactly which active buffs of the same effect blocked it (WoW Forever has its own
  items, e.g. Elixir of Lesser Intellect vs. Arcane Intellect) and hides the item only while one of those buffs is
  active – other buffs are not affected.
- Fix: buying single auctions (e.g. Lesser Wizard Oil) could show "97x for 11s 98c" although one auction with one
  item was bought – some clients report the number of offers as quantity. The quantity is now checked against the
  usual price per item; the mail count is right again too.
- Improvement tooltips show everything a stat improves: Agility – critical strike, dodge, armor (and attack power
  for hunters and rogues), Strength – attack power and block value with a shield, Intellect – mana and spell critical
  strike, Stamina – health, Spirit – regeneration.
- Critical strike and dodge per point now also work in clients that don't report them: Buff Bazaar learns them when
  you hover Agility/Intellect in the character window once, otherwise it uses the Classic values for your class
  and level.

## 0.15.5
- Fix: after logging in (especially after a few days away) the list could be short – elixirs, scrolls and
  enhancements missing, some items under "Other". The game loads item tooltips bit by bit after login, and Buff Bazaar
  remembered a half-loaded tooltip ("no use effect") for the whole session. Unsure results are now read again a few
  seconds later (up to 6 times) and the list updates by itself.

## 0.15.4
- Fix: the buff bar offered a weaker elixir while a stronger buff from another item was active (e.g. Agamaggan's
  Might +10 Strength vs. Elixir of Ogre's Strength +8). Known class and world buffs (Fortitude, Arcane Intellect,
  Mark of the Wild, blessings, Battle Shout, totems, armor spells, Warchief's Blessing, Songflower, Dire Maul and
  Darkmoon buffs …) and buffs cast by other players still stack with elixirs; any other buff with a stat counts as
  an item buff and replaces weaker elixirs and scrolls of the same effect.
- Fix: in clients without C_TooltipInfo the buff bar could not read what your buffs do (e.g. "Increases Strength
  by 10") and ignored them. It now reads them through a hidden tooltip.
- New: `/bazaar auras` lists your buffs as the buff bar sees them (for bug reports).

## 0.15.3
- Improvement tooltips are cleaner: one line per value, name on the left, "before » after" and the gain in green on
  the right. No more empty boxes (the arrow sign was missing in WoW's font).
- They now also show critical strike and dodge chance for Agility and spell critical strike for Intellect – worked
  out from what your Agility/Intellect gives you right now – and work for maximum health, mana, armor, attack power,
  spell damage, healing and resistances too.
- Buying: no second click on "Buy" any more. "Buy" asks the auction house for the exact total and then shows a small
  window with the price – "Buy" there buys. Also during "Restock all" (one window per item).

## 0.15.2
- Fix (important): items in your bags could not be used any more while Buff Bazaar was loaded (moving them still
  worked). Buff Bazaar replaced Blizzard's dialog table instead of only adding its own dialog to it, which "tainted"
  it – the game then blocked using items. A test now makes sure no Blizzard table is replaced.

## 0.15.1
- New: what a suggestion does for your character, right in Buff Bazaar – in the tooltip of a group, of an item and
  of a row on the "Stock" page, with your totals before and after and the increase in percent: e.g.
  "Agility 40 → 55 (+38 %)", "≈ Armor 642 → 672 (+5 %)" (Stamina: health, Intellect: mana, Strength: attack power).
- Fix: armor kits, buff food and other items could disappear from the list after a new scan (e.g. the spell damage
  armor kit) although they are on sale. Buff Bazaar now remembers every item a scan has found – when a later scan
  misses it, it stays in the list with its Auctionator/TSM price. The long trade goods search (for crafting) now
  runs last, after the important searches.
- Fix: the buff bar now only offers elixirs and scrolls that help your class (like the list; "Show all" turns it off).
  The class was not read correctly before. The same fix applies to the class check of items ("Classes: Mage").

## 0.15.0
- New: **missing buff warning**. Entering a dungeon or raid and at a ready check, Buff Bazaar checks elixir/flask,
  buff food, weapon oil/stone and scrolls (only when a better one is in your bags). Missing ones you carry show as a
  warning on screen and in the chat, the buff bar flashes and a sound plays; missing elixir or food you don't carry
  is mentioned in the chat. `/bazaar buffs` checks any time. Settings: "Warn about missing buffs", "Warning sound".
- New: **restock with reagents**. "Restock all" buys the reagents for what you craft cheaper yourself instead of the
  item – minus what you already have. Vendor reagents (vials …) are listed as "Buy at a vendor".
  Setting: "Restock: buy reagents instead".

## 0.14.0
- New: **suggestions in the character window**. Hover Strength, Agility, Stamina, Intellect or Spirit: the tooltip
  shows the strongest (★) and best-value (€) item for it and matching buff food, with the new value – and, for the
  first suggestion, the game's own lines scaled up (≈ critical strike, armor, dodge, mana …; an estimate).
  Setting: "Suggestions in the character window".

## 0.13.0
- New: **craft it yourself**. Open your profession window once (e.g. Alchemy, Cooking) – Buff Bazaar remembers the
  recipes your character knows and adds up the reagents (auction house or vendor, whichever is cheaper; vendor prices
  are picked up when you open a merchant). Items that are cheaper to craft get a hammer in the list; tooltip and buy
  area show the crafting cost, the difference and the reagents. "Restock all" marks them in its list.
  The auction house scan also reads trade goods prices when you know recipes. Setting: "Show crafting costs".

## 0.12.0
- New: **Restock all** (auction house tab → "Stock"). Buys what's missing in every group – the best value (€) in the
  missing amount. First a dialog lists everything with the estimated total; then item by item: Buff Bazaar asks
  the auction house for the real price, one click on "Buy" buys it and it moves on to the next. "Skip" and "Stop"
  any time. Only items priced far above the usual price ask once more.
- New: **cost per hour** – what an item costs for one hour of its effect (e.g. 2g for 1 hour beats 1.50g for
  30 minutes). In the tooltip, in the buy area, and as a sort mode: the sort button now cycles strongest → price →
  per hour, and in "per hour" the last column shows the cost per hour.
- Fix: a shield spike shown only by name on your shield ("Mithril Spike (16-20)") is recognized – spikes that
  aren't better are marked "no gain".
- Armor kits and shield spikes no longer get "one full stack" as target. Armor kits aim for as many as you can
  actually improve (free or weaker slots), a shield spike for 1 when a better one helps.
- Fix: spell damage food like "… 15 Min. lang 7 Zauberschaden" was read with the wrong number (the 5 % experience
  bonus behind it). It now shows as "Buff food: Spell damage" with the right value.
- Food with a fishing bonus ("8 Angelfertigkeit") gets its own group "Buff food: Fishing", food that only gives
  more experience "Buff food: Experience" – instead of "Other".
- Buff food only gets the standard target (one full stack) for food you already have (bags, bank, mail) – you can
  only be "Well Fed" once, so no more 0/20 for every food. Your own targets still work as before.
- New: **main effect** per character (settings → "Your character"), e.g. spell damage. Armor kits, weapon
  oils/stones and food work one at a time – with a main effect only the matching ones get a target, are restocked
  and show up in the buff bar (no more buying all three armor kits). Sharpening stones count for attack power,
  Strength and Agility. Elixirs and scrolls are not affected.
  Set it in the settings or under "Minimum duration" on the "Stock" page.
- New: **preferred duration** (settings and "Stock" page): when restocking and a group has a choice, buy items that
  last at least this long – e.g. the 1-hour elixir instead of the 30-minute scroll.
- "Stock" page: preferred duration, minimum duration and main effect are now dropdown lists.
- New: settings button (gear) next to "Scan AH" in the list.
- Fix: the gear in Buff Bazaar's own window showed no icon.
- Minimum duration no longer hides buff food ("Well Fed" always lasts only about 15 minutes).
- Fix: durations like "1 Stunde" showed as 4 hours (the game sends "1 |4Stunde:Stunden;", and the 4 was read as
  the number). Affects duration, cost per hour, minimum and preferred duration.
- Fix: items only for other classes ("Classes: Mage" in the tooltip, e.g. Scroll of the Cat Familiar) are no longer
  listed or offered in the buff bar.

## 0.11.0
- New: **buff food** in the list – food that makes you "Well Fed", grouped by its effect ("Buff food: Stamina",
  "Buff food: Agility", …) with ★ best and € best value, prices from the scan, Auctionator or TSM, stock and targets.
  Plain food and drinks stay out. Turn it off under item types ("Buff food").
- The auction house scan now also reads food prices.

## 0.10.0
- Target amounts: every group now aims for **one full stack** by default (e.g. 20) – no need to set targets first.
  Your own targets still win; 0 = no target, an empty box goes back to the stack. Shown grey under "Stock" while it's
  the standard. Setting "Target: one full stack" turns it off.
- New: **Ask before buying** (on by default). Before anything is bought, a dialog shows quantity, total price,
  price per item and whether your stock is full after that (or how many are still missing) – Buy or Cancel.
  Also for "buy by clicking".

## 0.9.2
- Buff bar: when an item shows up because your buff runs out soon, the button shows how much time that buff has
  left (e.g. 1:45), counting down. Works for scrolls, elixirs, food ("Well Fed") and weapon oils/stones.

## 0.9.1
- Buff bar: scrolls, elixirs and food always go on yourself – even when you have a friendly player targeted
  (before, a scroll could buff your target instead of you).

## 0.9.0
- Buff Bazaar is now a standalone addon. OneForAll is no longer needed – if you use it, the plugin page, settings page
  and info bar element are still there.
- New: own settings page under *Options → AddOns → Buff Bazaar* (also `/bazaar config` and the gear in the window) –
  the same settings as in OneForAll.
- New: minimap button. Click opens the list, right-click scans the auction house (when open) or opens the settings,
  drag moves it. Hide it in the settings or with `/bazaar minimap`.
- `/bazaar` always opens Buff Bazaar's own window.
- License: MIT (before: The Unlicense).

## 0.8.0
- New: buff bar. A small bar with the elixirs and flasks, scrolls, food and weapon oils/stones from your bags –
  one click uses them (oils and stones go on your main hand). An item only shows up when it is stronger than a buff
  you already have, or when that buff runs out in less than 2 minutes (adjustable). Scrolls are compared with
  class buffs like Power Word: Fortitude (they don't stack), elixirs only with elixirs. Hidden in combat.
  Drag to move, right-click to lock; `/bazaar bar` (on/off), `/bazaar bar lock|unlock|reset`.
- Buff bar look: the buttons look like items in your bags (slot frame, quality border, click and hover effect),
  with stack counts, a lighter, more transparent background and a gold line that fades out at the edges.
- Buff bar: weapon oils and stones disappear while your main hand already has a temporary enchant (any kind),
  and come back when it is about to run out.

## 0.7.0
- Auction house tab: the right side has two small tabs, "Buy" and "Stock". "Stock" lists every group with what you
  have and a box for how many you want – open until you pick an item, so everyone sees it right away.
- Groups that are stocked up are hidden until something is missing again (setting "Hide groups that are stocked up").
  The status line and the end of the list show which groups are full.
- "Buy by clicking" (auction house tab and settings, off by default): click a row to check the price, click it
  again to buy. Not when the price is more than 50 % above the usual one – then only the Buy button buys.
- Clicking an item always fills in the amount still missing for the group's target (otherwise 1).
- Bought items that are still in the mail count towards your stock, so nothing is bought twice. Opening the mailbox
  corrects the count.
- Fix: "The auction house did not answer". The price check no longer relies only on auction house events: it waits
  until the auction house accepts queries, asks again if nothing comes back, picks up the results itself and, if the
  server names no total, adds up the cheapest offers itself (without your own). It follows the window that is open
  (new or classic auction house).
- Fix: buying commodities did nothing. The purchase was started right after the search, while the auction house was
  still throttled, and was silently dropped. It now waits until the auction house is ready, retries, and never buys
  without a total from the server.
- Buying commodities: the purchase is now prepared on the server directly in your click on "Buy" (some clients ignore
  it otherwise). The price check shows the total added up from the offers; "Buy" asks for the exact total, a second
  "Buy" buys.
- `/bazaar check <item>` also shows the duration and every tooltip line as the game delivers it. Non-breaking spaces
  in tooltip texts ("1 Stunde") are read like normal spaces.
- `/bazaar debug` shows in the chat what the auction house answers while checking a price or buying.
- New: "Strongest only" (on by default; checkbox above the list and in the settings): per group only the strongest
  items you can use – no level 5 scrolls at level 30. It works per duration: a weaker item that lasts longer
  (e.g. +5 for 1 hour next to +8 for 30 minutes) stays. Items you own and items for the next levels stay visible.
- New: minimum duration (settings, and under "Stock" in the auction house tab): hides items that last shorter, e.g.
  everything under 30 minutes. Instant potions (healing, mana) and items you own stay.
- The title in the auction house tab is no longer covered by the portrait; the ★/€ legend moved into the tooltip of
  the column header so it no longer overlaps the columns.

## 0.6.0
- New: target amounts per group. Right-click a group (e.g. "Healing potions") and enter how many you want to have.
  The header shows "3/10 – 7 missing" or "full".
- "Only restock" (next to "Show all" and in the settings) shows only groups where something is missing.
- Auction house tab: picking an item from such a group fills in the missing amount as quantity.
- Targets are saved per character.

## 0.5.1
- Auction house tab: the Buff Bazaar page now closes reliably when you switch to another auction house tab
  (also in clients that don't report tab clicks), and it has its own close button.
- Duration: German tooltips with "1 Stunde" / "2 Stunden" now show their duration too.
- Duration: a potion's cooldown ("2 Min. Abklingzeit") is no longer shown as its duration.
- License: public domain (The Unlicense) – free to use for everyone, no credit needed.

## 0.5.0
- New name: **Buff Bazaar** (formerly Potion Picker) – it covers much more than potions now.
  - Folder `BuffBazaar`, commands `/bazaar` and `/buffbazaar`, auction house tab "Buff Bazaar".
  - Settings and scanned prices start fresh (new saved variables) – scan the auction house once.
- Own logo (addon list, OneForAll plugin card and info bar).

## 0.4.1
- New column "Duration": how long an effect lasts (30 min, 1 hr, 2 hr …, "permanent" for armor kits and shield spikes,
  empty for instant potions). Also in the tooltip and in the buy area of the auction house tab.

## 0.4.0
- Considers what is already applied:
  - Armor kits: chest, legs, hands and feet – free, armor kit (with its value) or another enchant.
    Kits that improve nothing are marked "no gain" and never become ★ or €.
  - Weapons: active sharpening stone / oil and how many minutes are left.
  - Shield: no shield equipped or a spike already on it – shield spikes are marked "no gain".
  - Each enhancement group shows an "Applied:" line.
- Your stock: items you own are always listed (even without an auction house price), the group header shows how many
  you have, the tooltip splits bags and bank.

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
