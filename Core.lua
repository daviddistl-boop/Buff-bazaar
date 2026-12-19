-- Buff Bazaar – Kern
-- Sammelt die Kandidaten (OneForAll-Alchemie, Startliste, Taschen, AH-Scan), liest ihre Wirkung,
-- holt die Preise und baut daraus die Liste: pro Wirkung die beste und die preiswerteste Wahl.

local ADDON, ns = ...
local L = ns.L

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.VERSION = (GetMeta and GetMeta(ADDON, "Version")) or "?"

local GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount

local DEFAULTS = {
    priceSource   = "auto",  -- "auto", "scan", "auctionator", "tsm"
    scanFreshHours = 24,     -- "automatisch": eigener Scan gilt so lange vor Auctionator/TSM
    autoScan      = false,   -- beim Oeffnen des AH scannen (hoechstens alle 30 Minuten)
    sortMode      = "best",  -- "best" (staerkste Wirkung zuerst), "value" (Preis je Punkt) oder "hour" (Kosten je Stunde)
    showAll       = false,   -- auch Wirkungen, die fuer die Klasse nichts bringen
    levelAhead    = 0,       -- auch Gegenstaende zeigen, die erst in X Leveln benutzbar sind
    showNoPrice   = false,   -- auch Gegenstaende ohne Preis
    showOther     = true,    -- Gruppe "Sonstiges" (Wasseratmung, Freiheit ...)
    valueShare    = 50,      -- Preis-Tipp nur unter Gegenstaenden mit mind. X % der besten Wirkung
    restockOnly   = false,   -- nur Gruppen zeigen, bei denen zur Ziel-Menge noch etwas fehlt
    minDuration   = 0,       -- Mindestdauer in Minuten (0 = aus); Sofort-Traenke und Dauerhaftes zaehlen nicht
    prefDuration  = 0,       -- bevorzugte Dauer in Minuten (0 = egal): beim Auffuellen lieber Gegenstaende, die so lange halten
    strongestOnly = true,    -- je Gruppe nur die staerksten benutzbaren Gegenstaende (keine Level-5-Rollen mit Level 30)
    hideStocked   = true,    -- Gruppen ausblenden, deren Ziel-Menge erreicht ist (bis wieder etwas fehlt)
    defaultStack  = true,    -- Gruppen ohne eigene Ziel-Menge: Ziel ist ein voller Stapel
    ahTab         = true,    -- eigener Reiter "Buff Bazaar" im Auktionshaus
    quickBuy      = false,   -- AH-Reiter: Klick auf Zeile prueft den Preis, zweiter Klick kauft
    confirmBuy    = true,    -- vor dem Kauf nachfragen (Menge, Gesamtpreis, was danach im Vorrat fehlt)
    warnMissing   = true,    -- Dungeon/Raid und Bereitschaftscheck: warnen, wenn Elixier, Essen, Waffenoel fehlen
    warnSound     = true,    -- ... mit Ton
    restockCraft  = true,    -- Alles auffuellen: was du guenstiger herstellst, als Zutaten kaufen
    statTips      = true,    -- Charakterfenster: Vorschlaege im Tooltip von Staerke, Beweglichkeit ...
    showCraft     = true,    -- zeigen, wenn Selbst-Herstellen guenstiger ist (Rezepte aus dem Berufsfenster)
    ahOpenTab     = false,   -- beim Oeffnen des AH gleich diesen Reiter zeigen
    -- Buff-Leiste: Gegenstaende aus den Taschen zum Anklicken – nur, wenn sie staerker sind als ein aktiver Buff
    bar = {
        enabled = true, locked = false, scale = 1, rebuff = 2, -- rebuff: Minuten Restzeit, ab der neu gebufft wird
        hideEmpty = true, point = false,
        rows = { elixir = true, scroll = true, food = true, weapon = true },
    },
    minimap = { hide = false, angle = 200 }, -- Knopf am Minimap-Rand (Winkel in Grad)
    types = { potion = true, elixir = true, flask = true, scroll = true, food = true, weapon = true, shield = true, armorkit = true },
}

function ns.Print(msg)
    print("|cff9f7fffBuff Bazaar|r: " .. tostring(msg))
end

local function ApplyDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            ApplyDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function InitDB()
    BuffBazaarDB = type(BuffBazaarDB) == "table" and BuffBazaarDB or {}
    local db = BuffBazaarDB
    db.settings = type(db.settings) == "table" and db.settings or {}
    ApplyDefaults(db.settings, DEFAULTS)
    db.collapsed = type(db.collapsed) == "table" and db.collapsed or { other = true }
    db.prices = type(db.prices) == "table" and db.prices or {}
    db.targets = type(db.targets) == "table" and db.targets or {}
    db.incoming = type(db.incoming) == "table" and db.incoming or {}
    db.focus = type(db.focus) == "table" and db.focus or {}
    ns.S = db.settings
    ns.db = db
end

---------------------------------------------------------------------------
-- Ziel-Mengen je Gruppe ("Heiltraenke: 10"), je Charakter
---------------------------------------------------------------------------
local function CharKey()
    return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
end

-- Ziel-Menge einer Gruppe. Eigene Angabe (0 = kein Ziel) geht vor; sonst ein voller Stapel (stack),
-- wenn "Standard: ein voller Stapel" an ist. Zweiter Rueckgabewert: true = Standard, nicht selbst gesetzt.
function ns.Target(kind, stack)
    local t = ns.db.targets[CharKey()]
    local own = t and t[kind]
    if own ~= nil then return own, false end
    if ns.S.defaultStack and stack and stack > 0 then return stack, true end
    return 0, false
end

-- n: Zahl (0 = kein Ziel); leer/nil = zurueck zum Standard (ein voller Stapel)
function ns.SetTarget(kind, n)
    local key = CharKey()
    ns.db.targets[key] = ns.db.targets[key] or {}
    if n == nil or n == "" then
        ns.db.targets[key][kind] = nil
    else
        ns.db.targets[key][kind] = math.max(0, math.floor(tonumber(n) or 0))
    end
    ns.RequestRefresh()
end

---------------------------------------------------------------------------
-- Gekauft, aber noch in der Post: zaehlt schon zum Vorrat, damit nichts doppelt gekauft wird
-- je Charakter und Gegenstand: n = gekauft, base = Anzahl (Taschen+Bank) beim Kauf, t = Zeitpunkt
---------------------------------------------------------------------------
local INCOMING_MAX_AGE = 7 * 24 * 3600

local function IncomingList()
    local key = CharKey()
    ns.db.incoming[key] = ns.db.incoming[key] or {}
    return ns.db.incoming[key]
end

function ns.Incoming(id)
    local list = IncomingList()
    local rec = list[id]
    if not rec then return 0 end
    local count = (GetItemCount and GetItemCount(id, true)) or 0
    local left = rec.n - math.max(0, count - rec.base)
    if left <= 0 or (time() - (rec.t or 0)) > INCOMING_MAX_AGE then
        list[id] = nil
        return 0
    end
    return left
end

function ns.AddIncoming(id, n)
    if not id or not n or n <= 0 then return end
    local left = ns.Incoming(id)
    IncomingList()[id] = { n = left + n, base = (GetItemCount and GetItemCount(id, true)) or 0, t = time() }
    ns.RequestRefresh()
end

-- Briefkasten offen: mehr als dort liegt, kann nicht mehr unterwegs sein
function ns.CheckInbox()
    if not GetInboxNumItems or not GetInboxItem then return end
    local list = IncomingList()
    if not next(list) then return end
    local inMail = {}
    local maxAttach = ATTACHMENTS_MAX_RECEIVE or 16
    for i = 1, (GetInboxNumItems() or 0) do
        for j = 1, maxAttach do
            local ok, _, itemID, _, count = pcall(GetInboxItem, i, j)
            if ok and itemID then inMail[itemID] = (inMail[itemID] or 0) + (count or 1) end
        end
    end
    for id, rec in pairs(list) do
        local left = ns.Incoming(id)
        local mail = inMail[id] or 0
        if left > mail then
            if mail == 0 then list[id] = nil
            else rec.n = mail rec.base = (GetItemCount and GetItemCount(id, true)) or 0 end
        end
    end
    ns.RequestRefresh()
end

---------------------------------------------------------------------------
-- Schwerpunkt je Charakter ("sp", "ap", "stat:agi" ...): wo nur eins zur Zeit geht – Ruestungssets (je Platz),
-- Waffenoel/-stein (eine Verzauberung), Buff-Essen (ein "Satt") – bekommt nur dieser ein Standard-Ziel
---------------------------------------------------------------------------
ns.EXCLUSIVE_TYPES = { armorkit = true, weapon = true, food = true }
ns.FOCUS_OPTIONS = { "sp", "healing", "ap", "stat:str", "stat:agi", "stat:sta", "stat:int", "stat:spi", "armor", "mp5" }
local PHYSICAL = { ap = true, ["stat:str"] = true, ["stat:agi"] = true }

-- Auswahl fuer "Bevorzugte Dauer" (Minuten, 0 = egal)
function ns.PREF_DURATION_VALUES()
    return {
        { 0, L["Any"] }, { 30, ns.FormatDuration(1800) }, { 60, ns.FormatDuration(3600) }, { 120, ns.FormatDuration(7200) },
    }
end

-- Auswahl fuer den Schwerpunkt
function ns.FocusValues()
    local v = { { "", L["Everything (no main effect)"] } }
    for _, k in ipairs(ns.FOCUS_OPTIONS) do v[#v + 1] = { k, ns.GroupLabel(k) } end
    return v
end

function ns.Focus()
    local f = ns.db and ns.db.focus[CharKey()]
    return (f and f ~= "") and f or nil
end

function ns.SetFocus(f)
    ns.db.focus[CharKey()] = (f and f ~= "") and f or nil
    ns.RequestRefresh()
end

-- passt eine Wirkung ("armorkit/sp", "weapon/wdamage", "food/stat:agi" ...) zum Schwerpunkt? Ohne Schwerpunkt: ja
function ns.FocusMatches(kind)
    local f = ns.Focus()
    if not f then return true end
    local base = kind:match("^%a+/(.+)$") or kind
    if base == f or base:sub(1, #f + 1) == f .. ":" then return true end
    -- Wetzsteine und Krit auf der Waffe: fuer wer koerperlich zuschlaegt
    if (base == "wdamage" or base == "crit") and PHYSICAL[f] then return true end
    return false
end

-- Gruppe einer Art, bei der nur eins zur Zeit geht, aber nicht der Schwerpunkt?
function ns.OffFocus(kind)
    local t = kind:match("^(%a+)/")
    return t ~= nil and ns.EXCLUSIVE_TYPES[t] and not ns.FocusMatches(kind) or false
end

function ns.HasTargets()
    if ns.S.defaultStack then return true end
    local t = ns.db.targets[CharKey()]
    if not t then return false end
    for _, n in pairs(t) do if n > 0 then return true end end
    return false
end

function ns.ClearTargets()
    ns.db.targets[CharKey()] = nil
    ns.RequestRefresh()
end

---------------------------------------------------------------------------
-- OneForAll-Schnittstelle (nur die oeffentliche OneForAll_API, siehe docs/OneForAll_API.md)
---------------------------------------------------------------------------
function ns.OFA()
    local api = _G.OneForAll_API
    if type(api) == "table" and (tonumber(api.version) or 0) >= 1 then return api end
end

-- Alchemie-Rezepte von OneForAll: hergestellte Gegenstaende (einmal holen, die API baut jedes Mal neue Tabellen)
local ofaItems
local function OfaAlchemyItems()
    if ofaItems then return ofaItems end
    ofaItems = {}
    local api = ns.OFA()
    if not (api and type(api.GetRecipes) == "function") then return ofaItems end
    local ok, recipes = pcall(api.GetRecipes, "Alchemy")
    if ok and type(recipes) == "table" then
        for _, r in ipairs(recipes) do
            if type(r) == "table" and tonumber(r.itemID) then ofaItems[#ofaItems + 1] = tonumber(r.itemID) end
        end
    end
    return ofaItems
end

---------------------------------------------------------------------------
-- Kandidaten
---------------------------------------------------------------------------
local function BagItems(add)
    local C = C_Container
    local numSlots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
    local itemID = (C and C.GetContainerItemID) or GetContainerItemID
    if not (numSlots and itemID) then return end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, numSlots(bag) or 0 do
            local id = itemID(bag, slot)
            if id then add(id) end
        end
    end
end

local function Candidates()
    local seen, list = {}, {}
    local function add(id)
        id = tonumber(id)
        if id and not seen[id] then seen[id] = true list[#list + 1] = id end
    end
    for _, id in ipairs(ns.KNOWN_ITEMS) do add(id) end
    for _, id in ipairs(OfaAlchemyItems()) do add(id) end
    for _, id in ipairs(ns.ScannedItems()) do add(id) end
    BagItems(add)
    return list
end
ns.CandidateItems = Candidates
ns.BagItems = BagItems

---------------------------------------------------------------------------
-- Gruppen-Namen
---------------------------------------------------------------------------
local STAT_NAME = {
    str = SPELL_STAT1_NAME or "Strength", agi = SPELL_STAT2_NAME or "Agility", sta = SPELL_STAT3_NAME or "Stamina",
    int = SPELL_STAT4_NAME or "Intellect", spi = SPELL_STAT5_NAME or "Spirit",
}
local SCHOOL_NAME = {
    fire = STRING_SCHOOL_FIRE or "Fire", frost = STRING_SCHOOL_FROST or "Frost", nature = STRING_SCHOOL_NATURE or "Nature",
    shadow = STRING_SCHOOL_SHADOW or "Shadow", arcane = STRING_SCHOOL_ARCANE or "Arcane", holy = STRING_SCHOOL_HOLY or "Holy",
}

local ENHANCE_LABEL = { weapon = L["Weapon"], shield = L["Shield"], armorkit = L["Armor kit"], food = L["Buff food"] }

function ns.GroupLabel(kind)
    local t, base = kind:match("^(%a+)/(.+)$")
    if t then
        if base == "wdamage" then return L["Weapon damage (stones)"] end
        if base == "spike" then return L["Shield spikes"] end
        if base == "crit" then return ENHANCE_LABEL[t] .. ": " .. L["Critical strike"] end
        if kind == "armorkit/armor" then return L["Armor kits"] end
        return (ENHANCE_LABEL[t] or t) .. ": " .. ns.GroupLabel(base)
    end
    local a, b = kind:match("^(%a+):(%a+)$")
    if a == "stat" then
        if b == "all" then return L["All stats"] end
        return STAT_NAME[b] or b
    elseif a == "sp" then
        return ns.Subst(L["{school} spell damage"], { school = SCHOOL_NAME[b] or b })
    elseif a == "absorb" then
        return ns.Subst(L["{school} protection"], { school = SCHOOL_NAME[b] or b })
    elseif a == "resist" then
        if b == "all" then return L["All resistances"] end
        return ns.Subst(L["{school} resistance"], { school = SCHOOL_NAME[b] or b })
    end
    local names = {
        heal = L["Healing potions"], mana = L["Mana potions"], heal_mana = L["Health and mana"],
        mp5 = L["Mana regeneration"], rage = L["Rage"], maxhp = L["Maximum health"], maxmana = L["Maximum mana"],
        ap = L["Attack power"], sp = L["Spell damage"], healing = L["Healing power"], armor = L["Armor"],
        absorb = L["Damage absorption"], xp = L["Experience"], fishing = L["Fishing"], reagent = L["Reagent"], other = L["Other"],
    }
    return names[kind] or kind
end

ns.TYPE_LABEL = {
    potion = L["Potion"], elixir = L["Elixir"], flask = L["Flask"], scroll = L["Scroll"],
    weapon = L["Weapon enhancement"], shield = L["Shield enhancement"], armorkit = L["Armor enhancement"],
    food = L["Buff food"],
}

---------------------------------------------------------------------------
-- Liste bauen
---------------------------------------------------------------------------
-- Ergebnis: { groups = { { kind, label, entries = {...}, best, value }, ... }, pending = n, total = n }
function ns.StrongestOnly(entries)
    -- nur die staerksten – je Dauer: weg faellt nur, was ein anderer benutzbarer Gegenstand
    -- in Wirkung UND Dauer mindestens erreicht (und in einem davon uebertrifft).
    -- So bleibt z. B. +8 fuer 30 Min. und +6 fuer 1 Std. stehen, +3 fuer 30 Min. nicht.
    -- Was du hast (oder in der Post) und was erst in ein paar Leveln geht, bleibt immer stehen.
    local function Dur(e)
        if e.duration == -1 then return math.huge end
        return e.duration or 0
    end
    local cands = {}
    for _, e in ipairs(entries) do
        if e.usable and not e.noUse and (e.price or e.owned > 0) then cands[#cands + 1] = e end
    end
    local kept = {}
    for _, e in ipairs(entries) do
        local dominated = false
        if e.usable and e.owned == 0 and e.incoming == 0 then
            for _, o in ipairs(cands) do
                if o ~= e and o.amount >= e.amount and Dur(o) >= Dur(e)
                    and (o.amount > e.amount or Dur(o) > Dur(e)) then
                    dominated = true
                    break
                end
            end
        end
        if not dominated then kept[#kept + 1] = e end
    end
    return kept
end

function ns.BuildList()
    local S = ns.S
    local level = UnitLevel("player") or 1
    local _, class = UnitClass("player")
    local relevant = ns.RelevantKinds(class)
    local byKind, pending, total = {}, 0, 0
    local applied = ns.Applied()

    for _, id in ipairs(Candidates()) do
        local d = ns.ItemData(id)
        if not d then
            if ns.ItemPending(id) then pending = pending + 1 end
        else
            local eff = ns.Effect(id)
            -- nur fuer andere Klassen ("Klassen: Magier"): nie zeigen, auch nicht mit "Alle zeigen"
            if eff and not ns.ClassAllowed(eff) then eff = nil end
            if eff and S.types[eff.type] ~= false then
                local ok = true
                if not S.showAll and not ns.IsRelevant(eff.kind, relevant, class) then ok = false end
                if eff.kind == "other" and not S.showOther then ok = false end
                -- Mindestdauer: nicht fuer Buff-Essen ("satt" haelt immer nur kurz, meist 15 Min.)
                if (S.minDuration or 0) > 0 and eff.type ~= "food" and eff.duration and eff.duration >= 0
                    and eff.duration < S.minDuration * 60 then ok = "short" end
                if d.minLevel > level + (S.levelAhead or 0) then ok = false end
                local price, src, age = ns.GetPrice(id)
                local owned = (GetItemCount and GetItemCount(id, true)) or 0
                local incoming = ns.Incoming(id)
                -- was du schon hast (oder in der Post), steht immer drin – auch ohne AH-Preis
                if not price and not S.showNoPrice and owned == 0 and incoming == 0 then ok = false end
                -- zu kurz: nur ausblenden, wenn du keine davon hast
                if ok == "short" then ok = owned > 0 or incoming > 0 end
                if ok then
                    total = total + 1
                    local e = {
                        id = id, name = d.name, link = d.link, icon = d.icon, quality = d.quality, stack = d.stack,
                        minLevel = d.minLevel, usable = d.minLevel <= level,
                        type = eff.type, kind = eff.kind, amount = eff.amount, show = eff.show, text = eff.text, duration = eff.duration,
                        price = price, src = src, age = age,
                        owned = owned, ownedBags = (GetItemCount and GetItemCount(id)) or 0, incoming = incoming,
                    }
                    ns.RateApplied(e, applied)
                    if price and eff.amount and eff.amount > 0 then e.perPoint = price / eff.amount end
                    -- Kosten je Stunde: was die Wirkung eine Stunde lang kostet (nicht bei Sofort-Traenken/dauerhaft)
                    if price and eff.duration and eff.duration > 0 then e.perHour = price * 3600 / eff.duration end
                    -- selbst herstellen: Zutatenkosten je Stueck, und ob das billiger ist als kaufen
                    if S.showCraft ~= false and ns.CraftCost then
                        local cost, priced, rec = ns.CraftCost(id)
                        e.recipe = rec
                        if cost then
                            e.craftCost = cost
                            e.craftCheaper = price ~= nil and cost < price
                        elseif rec and priced == false then
                            e.craftNoPrice = true
                        end
                    end
                    byKind[eff.kind] = byKind[eff.kind] or {}
                    table.insert(byKind[eff.kind], e)
                end
            end
        end
    end

    local groups, stock, hidden = {}, {}, 0
    local share = (S.valueShare or 50) / 100
    for _, kind in ipairs(ns.OrderedKinds()) do
        local entries = byKind[kind]
        if entries and #entries > 0 and S.strongestOnly then
            entries = ns.StrongestOnly(entries)
        end
        if entries and #entries > 0 then
            -- beste Wirkung (benutzbar, mit Preis)
            local best, maxAmount
            for _, e in ipairs(entries) do
                if e.usable and e.price and not e.noUse and (not maxAmount or e.amount > maxAmount
                    or (e.amount == maxAmount and e.price < best.price)) then
                    best, maxAmount = e, e.amount
                end
            end
            -- Preis-Tipp: geringster Preis je Punkt unter denen mit genug Wirkung
            local value
            if maxAmount and maxAmount > 0 then
                for _, e in ipairs(entries) do
                    if e.usable and e.perPoint and not e.noUse and e.amount >= maxAmount * share
                        and (not value or e.perPoint < value.perPoint) then
                        value = e
                    end
                end
            end
            if best then best.isBest = true end
            if value then value.isValue = true end

            table.sort(entries, function(a, b)
                if a.usable ~= b.usable then return a.usable end
                if (a.noUse or false) ~= (b.noUse or false) then return not a.noUse end
                if (a.price ~= nil) ~= (b.price ~= nil) then return a.price ~= nil end
                if S.sortMode == "value" and a.perPoint and b.perPoint and a.perPoint ~= b.perPoint then
                    return a.perPoint < b.perPoint
                end
                if S.sortMode == "hour" and (a.perHour ~= nil) ~= (b.perHour ~= nil) then return a.perHour ~= nil end
                if S.sortMode == "hour" and a.perHour and b.perHour and a.perHour ~= b.perHour then
                    return a.perHour < b.perHour
                end
                if a.amount ~= b.amount then return a.amount > b.amount end
                if a.price and b.price and a.price ~= b.price then return a.price < b.price end
                return a.name < b.name
            end)
            -- Vorrat: wie viele du von dieser Wirkung schon hast, und das Staerkste davon
            local ownedTotal, ownedBest, incomingTotal = 0, nil, 0
            for _, e in ipairs(entries) do
                -- gekauft und noch in der Post: zaehlt mit
                ownedTotal = ownedTotal + e.incoming
                incomingTotal = incomingTotal + e.incoming
                if e.owned > 0 then
                    ownedTotal = ownedTotal + e.owned
                    if e.usable and (not ownedBest or e.amount > ownedBest.amount) then ownedBest = e end
                end
            end
            -- Ziel-Menge: wie viele fehlen noch?
            -- Standard: ein voller Stapel des staerksten Gegenstands der Gruppe
            local ref = best or ownedBest or entries[1]
            -- Dauerhaftes: Ruestungssets so viele, wie Plaetze verbessert werden koennen; Schildstachel 1, wenn ein
            -- besserer etwas bringt; nichts, wenn nichts mehr etwas bringt
            local stack = ref and ref.stack
            local anyUse = false
            for _, e in ipairs(entries) do if not e.noUse then anyUse = true end end
            if not anyUse then
                stack = nil
            elseif ref and ref.type == "armorkit" then
                local slots = 0
                for _, e in ipairs(entries) do
                    if not e.noUse and e.usable and (e.helpSlots or 0) > slots then slots = e.helpSlots end
                end
                stack = slots > 0 and slots or nil
            elseif ref and ref.type == "shield" then
                stack = 1
            elseif ref and ref.duration == -1 then
                stack = nil
            end
            -- Schwerpunkt: bei Ruestungssets, Waffenoel/-stein und Essen nur die passende Wirkung
            if stack and ns.OffFocus(kind) then
                stack = nil
            elseif ref and ref.type == "food" and not ns.Focus() and ownedTotal <= 0 then
                -- ohne Schwerpunkt, nur ein "Satt" zur Zeit: Standard-Ziel nur fuer Essen, das du schon hast
                stack = nil
            end
            local target, isDefault = ns.Target(kind, stack)
            local missing = target > 0 and math.max(0, target - ownedTotal) or nil
            for _, e in ipairs(entries) do e.missing = missing end
            local g = {
                kind = kind, label = ns.GroupLabel(kind), entries = entries, best = best, value = value,
                owned = ownedTotal, incoming = incomingTotal > 0 and incomingTotal or nil, ownedBest = ownedBest, note = ns.AppliedNote(kind, applied),
                target = target > 0 and target or nil, targetDefault = isDefault or nil, missing = missing,
            }
            stock[#stock + 1] = g
            local full = missing ~= nil and missing == 0
            if S.restockOnly and not (missing and missing > 0) then
                hidden = hidden + (full and 1 or 0)
            elseif full and S.hideStocked then
                hidden = hidden + 1
            else
                groups[#groups + 1] = g
            end
        end
    end
    -- stock: alle Gruppen (auch ausgeblendete) fuer die Vorrat-Ansicht; hidden: wegen voller Ziel-Menge ausgeblendet
    return { groups = groups, stock = stock, hidden = hidden, pending = pending, total = total }
end

---------------------------------------------------------------------------
-- Neu zeichnen (gebuendelt)
---------------------------------------------------------------------------
local refreshQueued = false
function ns.RequestRefresh()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0.3, function()
        refreshQueued = false
        if ns.Redraw then ns.Redraw() end
        local api = ns.OFA()
        if api and ns.infoBarRegistered and type(api.RefreshInfoBarElement) == "function" then
            pcall(api.RefreshInfoBarElement, "buffbazaar_bar")
        end
    end)
end

function ns.SettingsChanged()
    ns.RequestRefresh()
    if ns.QueueBuffBar then ns.QueueBuffBar() end
    if ns.RefreshSettingsPanel then ns.RefreshSettingsPanel() end
    if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    local api = ns.OFA()
    if api and ns.settingsRegistered and type(api.RefreshPanel) == "function" then
        pcall(api.RefreshPanel, "buffbazaar_settings")
    end
end

---------------------------------------------------------------------------
-- Diagnose: /bazaar check <Gegenstand>
---------------------------------------------------------------------------
local function Check(arg)
    local id = tonumber(arg) or tonumber((arg or ""):match("item:(%d+)"))
    if not id then
        local src = ns.PriceSources()
        ns.Print("OneForAll API: " .. tostring(ns.OFA() and ns.OFA().version or L["not found"])
            .. ", " .. L["Alchemy recipes"] .. ": " .. #OfaAlchemyItems())
        ns.Print("Auctionator: " .. tostring(src.auctionator) .. ", TSM: " .. tostring(src.tsm)
            .. ", " .. L["Scan"] .. ": " .. #ns.ScannedItems())
        ns.Print(L["Usage: /bazaar check <item link or ID>"])
        return
    end
    ns.ClearEffectCache()
    local info, why = ns.Analyze(id)
    local price, src = ns.GetPrice(id)
    if info then
        ns.Print(string.format("%d: %s / %s = %s (%s) | %s", id, info.type, info.kind, tostring(info.amount),
            info.show, info.text))
        ns.Print(L["Duration"] .. ": " .. (info.duration and (ns.FormatDuration(info.duration) .. " (" .. info.duration .. " s)") or "-"))
    else
        ns.Print(id .. ": " .. tostring(why))
    end
    -- alle Tooltip-Zeilen, so wie das Spiel sie liefert (Bytes von Sonderzeichen sichtbar)
    for i, line in ipairs(ns.TooltipLines(id)) do
        ns.Print("  " .. i .. ": " .. line:gsub("[\128-\255]", function(c) return "<" .. c:byte() .. ">" end))
    end
    ns.Print(L["Price"] .. ": " .. (price and ns.Money(price) or "-") .. " (" .. tostring(src) .. ")")
end

---------------------------------------------------------------------------
-- Start und Ereignisse
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
pcall(ev.RegisterEvent, ev, "UNIT_INVENTORY_CHANGED")
pcall(ev.RegisterEvent, ev, "MAIL_INBOX_UPDATE")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        InitDB()
        if ns.RegisterWithOneForAll then ns.RegisterWithOneForAll() end
    elseif event == "PLAYER_LOGIN" then
        -- Gegenstandsdaten schon einmal anfordern, damit die Liste beim ersten Oeffnen fertig ist
        for _, id in ipairs(Candidates()) do ns.ItemData(id) end
    elseif event == "MAIL_INBOX_UPDATE" then
        if ns.db then ns.CheckInbox() end
    elseif event == "UNIT_INVENTORY_CHANGED" then
        -- Ruestungsset / Wetzstein angebracht
        if arg1 == "player" and ns.IsShown and ns.IsShown() then ns.RequestRefresh() end
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "BAG_UPDATE_DELAYED" or event == "PLAYER_LEVEL_UP"
        or event == "PLAYER_EQUIPMENT_CHANGED" then
        if ns.IsShown and ns.IsShown() then ns.RequestRefresh() end
    end
end)

SLASH_BUFFBAZAAR1 = "/bazaar"
SLASH_BUFFBAZAAR2 = "/buffbazaar"
SlashCmdList.BUFFBAZAAR = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "scan" then
        ns.StartScan()
    elseif cmd == "check" then
        Check(rest)
    elseif cmd == "all" then
        ns.S.showAll = not ns.S.showAll
        ns.Print(ns.S.showAll and L["Showing everything."] or L["Showing only what helps your class."])
        ns.SettingsChanged()
    elseif cmd == "bar" or cmd == "leiste" then
        local b = ns.S.bar
        if rest == "lock" then b.locked = true
        elseif rest == "unlock" then b.locked = false
        elseif rest == "reset" then ns.ResetBuffBarPosition() b.locked = false
        else b.enabled = not b.enabled end
        ns.Print(L["Buff bar"] .. ": " .. (b.enabled and (b.locked and L["on, locked"] or L["on, unlocked – drag to move"]) or L["off"]))
        if ns.UpdateBuffBar then ns.UpdateBuffBar() end
    elseif cmd == "config" or cmd == "settings" or cmd == "options" or cmd == "einstellungen" then
        ns.OpenSettings()
    elseif cmd == "forget" or cmd == "vergessen" then
        local n = ns.ForgetBounced and ns.ForgetBounced() or 0
        ns.Print(ns.Subst(L["Forgot what the buff bar learned about blocked items ({n})."], { n = n }))
    elseif cmd == "auras" then
        if ns.DebugAuras then ns.DebugAuras() end
    elseif cmd == "buffs" or cmd == "fehlt" then
        if ns.CheckMissingBuffs then ns.CheckMissingBuffs(true) end
    elseif cmd == "minimap" then
        ns.S.minimap.hide = not ns.S.minimap.hide
        ns.Print(L["Minimap button"] .. ": " .. (ns.S.minimap.hide and L["off"] or L["on"]))
        ns.SettingsChanged()
    elseif cmd == "debug" then
        ns.debugAH = not ns.debugAH
        ns.Print(ns.debugAH and "Debug: AH-Ereignisse werden im Chat gezeigt (/bazaar debug = aus)." or "Debug aus.")
        if ns.debugAH and ns.unknownEvents then ns.Print("Debug: unbekannte Ereignisse:" .. ns.unknownEvents) end
    elseif cmd == "help" then
        ns.Print("/bazaar – " .. L["open the list"])
        ns.Print("/bazaar scan – " .. L["scan the auction house (it must be open)"])
        ns.Print("/bazaar all – " .. L["show everything / only what helps your class"])
        ns.Print("/bazaar check <item> – " .. L["how Buff Bazaar reads an item"])
        ns.Print("/bazaar bar [lock|unlock|reset] – " .. L["buff bar on/off, lock, reset position"])
        ns.Print("/bazaar config – " .. L["settings"])
        ns.Print("/bazaar buffs – " .. L["which buffs are missing"])
        ns.Print("/bazaar forget – " .. L["forget which buffs block which items"])
        ns.Print("/bazaar minimap – " .. L["minimap button on/off"])
    else
        ns.Open()
    end
end
