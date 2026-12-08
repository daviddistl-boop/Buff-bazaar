# Buff Bazaar – Your consumables & enhancements shop

*Text für die CurseForge-Projektseite (Beschreibung, Editor auf Markdown stellen). Englisch zuerst, darunter Deutsch. Stand: 0.15.0.*

---

**Which potions, elixirs, scrolls and enhancements on the auction house are best for me – and which are the best value?**

Buff Bazaar looks at everything the auction house offers to make your character stronger for a while – and tells you what's worth buying. Made for WoW Forever – a **standalone addon** with its own window, settings and minimap button. Uses **OneForAll** as a plugin page if you have it (optional).

### What it shows
- **Potions, elixirs, flasks and scrolls**, grouped by effect: healing, mana, Strength, Agility, Stamina, Intellect, Spirit, attack power, spell damage, healing power, armor, fire/frost/… protection, resistances and more.
- **Buff food** ("Well Fed") in its own groups by effect – e.g. *Buff food: Stamina*.
- **Weapon, shield and armor enhancements**: sharpening stones and weightstones, wizard and mana oils, armor kits and shield spikes – in their own groups, because they work together with your elixirs.
- **Only what helps you** – your class, your level. A warrior sees no mana potions, a mage no sharpening stones. *Show all* turns that off.
- **Strongest only** – per group only the strongest items you can use, no level 5 scrolls at level 30. A weaker item that lasts longer stays.
- **Minimum duration** (optional) – hide everything that lasts shorter, e.g. under 30 minutes. Instant potions stay.
- **Main effect** per character – e.g. spell damage: only matching armor kits, weapon oils and food are restocked.
- **Missing buff warning** – in dungeons, raids and at ready checks: elixir, food or weapon oil missing? The bar flashes.
- **Restock with reagents** – what you craft cheaper is bought as reagents instead.
- **In your character window** – hover Agility & co.: what the suggested item would add (new value, ≈ crit, armor …).
- **Craft it yourself** – open your profession once: a hammer marks what's cheaper to craft from reagents than to buy.
- **Cost per hour** – what an item costs for one hour of its effect, also as a sort mode.
- **★ Best** – the strongest one you can use. **€ Best value** – the lowest price per point among the strong ones (not just the weakest potion).
- **Duration, price, price per point** and **how many you already have** (bags, bank and what's still in the mail).
- **What's already applied** – armor kits and enchants on chest, legs, hands and feet, an active stone or oil on your weapon, a spike on your shield. Enhancements that improve nothing are marked *no gain*.

### Buff bar
A small bar with the elixirs, flasks, scrolls, food and weapon oils/stones from your bags – **one click uses them**. It looks like your bags (slot frame, quality border, stack count).
An item only shows up when it is **stronger than a buff you already have**, or when that buff runs out soon: scrolls are compared with scrolls and class buffs like Power Word: Fortitude (they don't stack), elixirs with elixirs, food with "Well Fed". Oils and stones disappear while your weapon is already enchanted. Hidden in combat. Drag to move, right-click to lock.

### Restock targets
Every group aims for one full stack by default – right-click a group (e.g. "Healing potions") to set your own amount. The header shows what's missing, full groups are hidden until something is missing again. In the auction house tab, the **Stock** page lists every group with a box for the amount – and **Restock all** buys everything that's missing: first the shopping list with the total, then one click per item.

### Buy right in the auction house
A **Buff Bazaar** tab at the bottom of the auction house: pick an item – the missing amount is already filled in – **Check price** asks the auction house for the real total, **Buy** shows the total once more and asks if you're sure, then buys exactly that. Optional **buy by clicking**: click a row to check the price, click again to buy. A warning shows when the price is far above the usual one, and you never buy your own auctions.

### Prices
- **Own scan** – one click on *Scan AH* reads every consumable and enhancement.
- **Auctionator** or **TradeSkillMaster** – used automatically if installed.

### Window, settings, minimap button
`/bazaar` or the **minimap button** opens the list. Settings: *Options → AddOns → Buff Bazaar*, `/bazaar config` or the gear in the window. Right-click the minimap button to scan the auction house.

### OneForAll (optional)
Not needed. If you use OneForAll, Buff Bazaar also adds a page to its *3rd party plugins* tab, a settings page in OneForAll's look and an info bar element, and OneForAll's alchemy recipes add new WoW Forever potions automatically.

### Commands
- `/bazaar` – open the list
- `/bazaar scan` – scan the auction house
- `/bazaar all` – show everything / only what helps your class
- `/bazaar config` – settings; `/bazaar minimap` – minimap button on/off
- `/bazaar bar` – buff bar on/off; `/bazaar bar lock|unlock|reset`
- `/bazaar check <item>` – how Buff Bazaar reads an item

Languages: English and German.

**License:** MIT.

---

## Deutsch

**Welche Tränke, Elixiere, Rollen und Verstärkungen im Auktionshaus sind die besten für mich – und welche die preiswertesten?**

Buff Bazaar schaut sich alles im Auktionshaus an, was deinen Charakter eine Zeit lang stärker macht, und sagt dir, was sich lohnt. Gemacht für WoW Forever – ein **eigenständiges Addon** mit eigenem Fenster, eigenen Einstellungen und Minimap-Knopf. Mit **OneForAll** gibt es zusätzlich eine Plugin-Seite (optional).

### Was es zeigt
- **Tränke, Elixiere, Fläschchen und Rollen**, nach Wirkung sortiert: Heilung, Mana, Stärke, Beweglichkeit, Ausdauer, Intelligenz, Willenskraft, Angriffskraft, Zauberschaden, Heilung, Rüstung, Feuer-/Frost-/…schutz, Widerstände und mehr.
- **Buff-Essen** („Satt“) in eigenen Gruppen nach Wirkung – z. B. *Buff-Essen: Ausdauer*.
- **Waffen-, Schild- und Rüstungsverstärkungen**: Wetz- und Gewichtssteine, Zauber- und Manaöle, Rüstungssets und Schildstacheln – in eigenen Gruppen, weil sie zusätzlich zu Elixieren wirken.
- **Nur, was dir hilft** – deine Klasse, dein Level. Ein Krieger sieht keine Manatränke, ein Magier keine Wetzsteine. *Alle zeigen* schaltet das ab.
- **Nur die stärksten** – je Gruppe nur die stärksten Gegenstände, die du benutzen kannst, keine Level-5-Rollen auf Level 30. Ein schwächerer, der länger hält, bleibt.
- **Mindestdauer** (optional) – blendet alles aus, was kürzer wirkt, z. B. unter 30 Minuten. Sofort wirkende Tränke bleiben.
- **Schwerpunkt** je Charakter – z. B. Zauberschaden: nur passende Rüstungssets, Waffenöle und Essen werden aufgefüllt.
- **Warnung „Buff fehlt“** – in Dungeon, Raid und beim Bereitschaftscheck: Fehlt Elixier, Essen oder Waffenöl? Die Leiste blinkt.
- **Auffüllen mit Zutaten** – was du günstiger herstellst, wird als Zutaten gekauft.
- **Im Charakterfenster** – über Beweglichkeit & Co. fahren: was der Vorschlag bringen würde (neuer Wert, ≈ Krit, Rüstung …).
- **Selbst herstellen** – öffne einmal deinen Beruf: Ein Hammer markiert, was aus Zutaten günstiger ist als gekauft.
- **Kosten je Stunde** – was ein Gegenstand für eine Stunde Wirkung kostet, auch als Sortierung.
- **★ Beste Wahl** – das Stärkste, das du benutzen kannst. **€ Preis-Tipp** – der geringste Preis je Punkt unter den starken (nicht einfach der schwächste Trank).
- **Dauer, Preis, Preis je Punkt** und **wie viele du schon hast** (Taschen, Bank und was noch in der Post liegt).
- **Was schon angebracht ist** – Rüstungssets und Verzauberungen an Brust, Beinen, Händen und Füßen, ein aktiver Stein oder ein Öl auf der Waffe, ein Stachel am Schild. Was nichts verbessert, ist mit *bringt nichts* markiert.

### Buff-Leiste
Eine kleine Leiste mit den Elixieren, Fläschchen, Rollen, Speisen und Waffenölen/-steinen aus deinen Taschen – **ein Klick benutzt sie**. Sie sieht aus wie deine Taschen (Taschenplatz-Rahmen, Qualitätsrand, Stückzahl).
Ein Gegenstand erscheint nur, wenn er **stärker ist als ein Buff, den du schon hast**, oder wenn dieser bald ausläuft: Rollen werden mit Rollen und Klassen-Buffs wie Machtwort: Seelenstärke verglichen (sie stapeln nicht), Elixiere mit Elixieren, Speisen mit „Satt“. Öle und Steine verschwinden, solange deine Waffe schon verzaubert ist. Im Kampf ausgeblendet. Ziehen zum Verschieben, Rechtsklick zum Sperren.

### Ziel-Mengen
Jede Gruppe peilt ab Werk einen vollen Stapel an – per Rechtsklick auf eine Gruppe (z. B. „Heiltränke“) legst du eine eigene Menge fest. Die Kopfzeile zeigt, was fehlt; volle Gruppen sind ausgeblendet, bis wieder etwas fehlt. Im Auktionshaus-Reiter listet die Seite **Vorrat** alle Gruppen mit einem Feld für die Menge – und **Alles auffüllen** kauft alles, was fehlt: erst die Einkaufsliste mit Summe, dann ein Klick je Gegenstand.

### Direkt im Auktionshaus kaufen
Ein Reiter **Buff Bazaar** unten im Auktionshaus: Gegenstand wählen – die fehlende Menge ist schon eingetragen –, **Preis prüfen** fragt das Auktionshaus nach dem echten Gesamtpreis, **Kaufen** zeigt den Gesamtpreis noch einmal und fragt, ob du sicher bist – dann wird genau das gekauft. Optional **Kaufen per Klick**: ein Klick auf die Zeile prüft den Preis, ein zweiter kauft. Eine Warnung erscheint, wenn der Preis weit über dem üblichen liegt, und eigene Angebote werden nie gekauft.

### Preise
- **Eigener Scan** – ein Klick auf *AH scannen* liest alle Verbrauchsgüter und Verstärkungen.
- **Auctionator** oder **TradeSkillMaster** – werden automatisch genutzt, wenn installiert.

### Fenster, Einstellungen, Minimap-Knopf
`/bazaar` oder der **Minimap-Knopf** öffnet die Liste. Einstellungen: *Optionen → AddOns → Buff Bazaar*, `/bazaar config` oder das Zahnrad im Fenster. Rechtsklick auf den Minimap-Knopf scannt das Auktionshaus.

### OneForAll (optional)
Nicht nötig. Wenn du OneForAll nutzt, kommt dort zusätzlich eine Seite im Tab *3rd party plugins*, eine Einstellungsseite im OneForAll-Look und ein Element für die Infoleiste dazu, und über die Alchemie-Rezepte von OneForAll kommen neue WoW-Forever-Tränke automatisch dazu.

### Befehle
- `/bazaar` – Liste öffnen
- `/bazaar scan` – Auktionshaus scannen
- `/bazaar all` – alles zeigen / nur, was deiner Klasse hilft
- `/bazaar config` – Einstellungen; `/bazaar minimap` – Minimap-Knopf an/aus
- `/bazaar bar` – Buff-Leiste an/aus; `/bazaar bar lock|unlock|reset`
- `/bazaar check <Gegenstand>` – wie Buff Bazaar einen Gegenstand liest

Sprachen: Englisch und Deutsch.

**Lizenz:** MIT.
