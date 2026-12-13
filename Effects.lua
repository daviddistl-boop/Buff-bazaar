-- Buff Bazaar – Wirkung eines Gegenstands
-- Liest den "Benutzen:"-Text aus dem Tooltip und macht daraus eine Wirkung mit Staerke:
--   { kind = "stat:agi", amount = 25, show = "+25", text = "Erhöht Beweglichkeit um 25 für 1 Std." }
-- So funktionieren auch Gegenstaende, die es nur in WoW Forever gibt, ohne dass wir IDs pflegen muessen.
-- Erkannt wird Deutsch und Englisch; Werte- und Schulnamen kommen zusaetzlich aus dem Client.

local ADDON, ns = ...

---------------------------------------------------------------------------
-- Gegenstandsdaten
---------------------------------------------------------------------------
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local RequestLoad = C_Item and C_Item.RequestLoadItemDataByID

-- Wie oft der Client nach einem Gegenstand gefragt wurde, ohne ihn zu liefern. IDs, die es im Spiel
-- (z. B. in WoW Forever) nicht gibt, kommen nie: nach einigen Versuchen gelten sie als nicht vorhanden.
local asked = {}
local MAX_ASK = 5

-- { name, link, quality, minLevel, icon, classID, subClassID, stack } oder nil, solange der Client sie noch laedt
function ns.ItemData(itemID)
    local name, link, quality, _, minLevel, _, _, stack, _, icon, _, classID, subClassID = GetItemInfo(itemID)
    if not name then
        asked[itemID] = (asked[itemID] or 0) + 1
        if RequestLoad and asked[itemID] <= MAX_ASK then pcall(RequestLoad, itemID) end
        return nil
    end
    return {
        name = name, link = link, quality = quality or 1, minLevel = minLevel or 0, icon = icon,
        classID = classID, subClassID = subClassID, stack = tonumber(stack) or 1,
    }
end

-- true, solange es sich lohnt, auf die Daten zu warten
function ns.ItemPending(itemID)
    return (asked[itemID] or 0) <= MAX_ASK
end

---------------------------------------------------------------------------
-- Art: Trank, Elixier, Flaeschchen oder Rolle
---------------------------------------------------------------------------
local CONSUMABLE = 0
local TYPE_BY_SUB = { [1] = "potion", [2] = "elixir", [3] = "flask", [4] = "scroll" }
local FOOD_SUB = 5                          -- Essen & Trinken: nur Buff-Essen ("satt") zaehlt
local NO_TYPE_SUB = { [7] = true }          -- Verbaende
-- Woran Buff-Essen zu erkennen ist (Tooltip und Name des Buffs)
ns.WELL_FED = { "well fed", "satt", "gesättigt", "wohlgenährt" }
local NAME_WORDS = {
    { "scroll", "scroll" }, { "rolle", "scroll" },
    { "flask", "flask" }, { "fläschchen", "flask" },
    { "elixir", "elixir" }, { "elixier", "elixir" },
    { "potion", "potion" }, { "trank", "potion" },
}

-- Verstaerkungen (Wetzsteine, Gewichtssteine, Zauber- und Manaoele, Ruestungssets, Schildstacheln).
-- Sie stehen je nach Client unter Verbrauchbar > Gegenstandsverbesserung, Gegenstandsverbesserung
-- oder Handwerkswaren; erkannt werden sie am Namen oder an dieser Unterklasse.
local ENHANCE_CLASS = { [8] = true }        -- Gegenstandsverbesserung (eigene Klasse im modernen Client)
local ENHANCE_SUB = 6                       -- Verbrauchbar > Gegenstandsverbesserung
local TRADE_GOODS = 7
ns.ENHANCE_WORDS = {
    "sharpening stone", "weightstone", "wizard oil", "mana oil", "armor kit", "shield spike",
    "wetzstein", "gewichtsstein", "zauberöl", "manaöl", "rüstungsset", "schildstachel", "schilddorn",
}

local function IsEnhanceName(low)
    for _, w in ipairs(ns.ENHANCE_WORDS) do
        if low:find(w, 1, true) then return true end
    end
end

-- "potion", "elixir", "flask", "scroll", "food", "enhance" (Verstaerkung, Art folgt aus dem Text) oder nil
function ns.ItemType(d)
    if not d then return nil end
    local low = (d.name or ""):lower()
    if IsEnhanceName(low) and (d.classID == CONSUMABLE or d.classID == TRADE_GOODS or ENHANCE_CLASS[d.classID]) then
        return "enhance"
    end
    if ENHANCE_CLASS[d.classID] or (d.classID == CONSUMABLE and d.subClassID == ENHANCE_SUB) then return "enhance" end
    if d.classID == CONSUMABLE and d.subClassID == FOOD_SUB then return "food" end
    if d.classID ~= CONSUMABLE or NO_TYPE_SUB[d.subClassID] then return nil end
    -- Name zuerst: "Rolle der Beweglichkeit" steht je nach Client unter "Verbrauchbar" oder "Rolle"
    for _, w in ipairs(NAME_WORDS) do
        if low:find(w[1], 1, true) then return w[2] end
    end
    return TYPE_BY_SUB[d.subClassID]
end

-- Verstaerkung genauer: "weapon", "shield" oder "armorkit" (aus Name und Benutzen-Text)
local SHIELD_WORDS = { "shield", "schild" }
local WEAPON_WORDS = { "weapon", "waffe", "sharpening stone", "weightstone", "wetzstein", "gewichtsstein", "oil", "öl" }
local KIT_WORDS = { "armor kit", "rüstungsset", "chest", "brust", "legs", "beine", "armor value", "rüstungswert" }

local function AnyWord(low, words)
    for _, w in ipairs(words) do
        if low:find(w, 1, true) then return true end
    end
end

function ns.EnhanceType(name, text)
    local low = ((name or "") .. " " .. (text or "")):lower()
    if AnyWord(low, SHIELD_WORDS) then return "shield" end
    if AnyWord(low, KIT_WORDS) then return "armorkit" end
    if AnyWord(low, WEAPON_WORDS) then return "weapon" end
end

---------------------------------------------------------------------------
-- Tooltip lesen (in Tests ersetzbar)
---------------------------------------------------------------------------
function ns.TooltipLines(itemID)
    local out = {}
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return out end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
    if ok and data and data.lines then
        for _, line in ipairs(data.lines) do
            if line.leftText then out[#out + 1] = line.leftText end
        end
    end
    return out
end

-- WoW-Grammatik "|4Einzahl:Mehrzahl;" ("1 |4Stunde:Stunden;"): passende Form nach der Zahl davor,
-- sonst die Einzahl. Ohne das liest man aus "|4Stunde" eine 4 ("4 Stunden" statt "1 Stunde").
local function Grammar(t)
    t = t:gsub("(%d+)(%s*)|4([^:;]*):([^;]*);", function(n, sp, one, many)
        return n .. sp .. (tonumber(n) == 1 and one or many)
    end)
    return (t:gsub("|4([^:;]*):([^;]*);", "%1"))
end

local function Plain(t)
    -- Farbcodes entfernen: klassisch |cffRRGGBB und modern |cnIQ1: / |cnNAME:
    -- geschuetzte Leerzeichen (U+00A0, z. B. "1 Stunde") wie normale behandeln
    t = (t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""):gsub("\194\160", " ")
    return Grammar(t)
end
ns.PlainText = Plain

---------------------------------------------------------------------------
-- Woerter
---------------------------------------------------------------------------
local function W(clientName, ...)
    local list = { ... }
    if type(clientName) == "string" and clientName ~= "" then table.insert(list, 1, clientName:lower()) end
    return list
end

local STATS = {
    { key = "str", words = W(SPELL_STAT1_NAME, "strength", "stärke") },
    { key = "agi", words = W(SPELL_STAT2_NAME, "agility", "beweglichkeit") },
    { key = "sta", words = W(SPELL_STAT3_NAME, "stamina", "ausdauer") },
    { key = "int", words = W(SPELL_STAT4_NAME, "intellect", "intelligenz") },
    { key = "spi", words = W(SPELL_STAT5_NAME, "spirit", "willenskraft") },
}

local SCHOOLS = {
    { key = "fire",   words = W(STRING_SCHOOL_FIRE, "fire", "feuer") },
    { key = "frost",  words = W(STRING_SCHOOL_FROST, "frost") },
    { key = "nature", words = W(STRING_SCHOOL_NATURE, "nature", "natur") },
    { key = "shadow", words = W(STRING_SCHOOL_SHADOW, "shadow", "schatten") },
    { key = "arcane", words = W(STRING_SCHOOL_ARCANE, "arcane", "arkan") },
    { key = "holy",   words = W(STRING_SCHOOL_HOLY, "holy", "heilig") },
}

local WORDS = {
    maxhp    = { "maximum health", "max health", "maximale gesundheit", "maximalen gesundheit", "gesundheitsmaximum" },
    maxmana  = { "maximum mana", "max mana", "maximales mana", "maximale mana", "maximalen mana", "manamaximum" },
    absorb   = { "absorb" },
    health   = { "health", "gesundheit", "lebenspunkte" },
    mana     = { "mana" },
    every5   = { "every 5", "per 5", "alle 5", "pro 5", "je 5" },
    resist   = { "resistance", "widerstand" },
    healing  = { "healing", "heilung", "heilzauber" },
    spellpow = { "spell power", "zaubermacht" },
    spell    = { "spell", "zauber", "magic", "magisch" },
    damage   = { "damage", "schaden" },
    ap       = W(ITEM_MOD_ATTACK_POWER_SHORT, "attack power", "angriffskraft"),
    armor    = W(ARMOR, "armor", "armour", "rüstung"),
    allstats = { "all stats", "all attributes", "alle werte", "allen werten", "alle attribute", "allen attributen" },
    all      = { "%f[%a]all%f[%A]", "%f[%a]alle[nr]?%f[%A]" },
    rage     = { "%f[%a]rage%f[%A]", "%f[%a]wut%f[%A]" },
    block    = { "block" },
    crit     = { "critical", "kritisch" },
    xp       = { "experience", "erfahrung" },
    fishing  = { "fishing", "angelfertigkeit", "angeln" },
}
local PATTERN = { all = true, rage = true } -- Eintraege mit Lua-Mustern statt einfachem Text

-- erste Fundstelle eines der Woerter (Position oder nil)
local function Find(low, key)
    local best
    local list = WORDS[key]
    for _, w in ipairs(list) do
        local pos = low:find(w, 1, not PATTERN[key])
        if pos and (not best or pos < best) then best = pos end
    end
    return best
end

local function FindIn(low, words)
    local best
    for _, w in ipairs(words) do
        local pos = low:find(w, 1, true)
        if pos and (not best or pos < best) then best = pos end
    end
    return best
end

local function School(low)
    local best, bestPos
    for _, s in ipairs(SCHOOLS) do
        local pos = FindIn(low, s.words)
        if pos and (not bestPos or pos < bestPos) then best, bestPos = s.key, pos end
    end
    return best
end

---------------------------------------------------------------------------
-- Zahlen
---------------------------------------------------------------------------
-- "455 to 585" / "455 bis 585" / "455-585" -> 455, 585
local function Range(text)
    for _, pat in ipairs({ "(%d+)%s+to%s+(%d+)", "(%d+)%s+bis%s+(%d+)", "(%d+)%s*%-%s*(%d+)" }) do
        local a, b = text:match(pat)
        if a then return tonumber(a), tonumber(b) end
    end
end

-- Zahl direkt vor dem Wort ("gain 12 Stamina"), sonst "bis zu 40" / "up to 40", sonst die naechste danach
local function AmountNear(text, pos)
    pos = pos or 1
    local before = text:sub(1, pos - 1):match("(%d+)%s*$")
    if before then return tonumber(before) end
    local upTo = text:match("up to (%d+)", pos) or text:match("bis zu (%d+)", pos)
    if upTo then return tonumber(upTo) end
    -- "Erhöht Beweglichkeit 1 Std. lang um 25": die Zahl nach "um" / "by" ist der Wert, nicht die Dauer
    local by = text:match("%f[%a]by%s+(%d+)", pos) or text:match("%f[%a]um%s+(%d+)", pos)
    if by then return tonumber(by) end
    local after = text:match("(%d+)", pos)
    if after then return tonumber(after) end
    local any = text:match("(%d+)")
    return any and tonumber(any) or 0
end

local function RangeOrNear(text, pos)
    local a, b = Range(text)
    if a then return (a + b) / 2, a .. "-" .. b end
    local n = AmountNear(text, pos)
    return n, tostring(n)
end

---------------------------------------------------------------------------
-- Wirkung aus dem Text
---------------------------------------------------------------------------
-- kind, amount, show
-- itype: bei Verstaerkungen "weapon" / "shield" / "armorkit" (dann gelten zusaetzlich
-- Waffenschaden, kritische Treffer und Schaden beim Blocken)
function ns.ParseEffect(text, itype)
    -- Tausenderpunkte ("1.950") entfernen, Prozentwerte ("2.5%") bleiben
    text = text:gsub("(%d)[%.,](%d%d%d)%f[%D]", "%1%2")
    local low = text:lower()

    if itype == "shield" and Find(low, "block") and Find(low, "damage") then
        local n, show = RangeOrNear(low, Find(low, "damage"))
        return "spike", n, show
    end
    if itype == "weapon" then
        local pos = Find(low, "crit")
        if pos and not Find(low, "spell") then
            local n = AmountNear(low, pos)
            return "crit", n, "+" .. n .. "%"
        end
        if Find(low, "damage") and not Find(low, "spell") then
            local n = AmountNear(low, Find(low, "damage"))
            return "wdamage", n, "+" .. n
        end
    end

    local pos = Find(low, "maxhp")
    if pos then local n = AmountNear(low, pos) return "maxhp", n, "+" .. n end
    pos = Find(low, "maxmana")
    if pos then local n = AmountNear(low, pos) return "maxmana", n, "+" .. n end

    if Find(low, "absorb") then
        local school = School(low)
        local n, show = RangeOrNear(low, Find(low, "absorb"))
        return school and ("absorb:" .. school) or "absorb", n, show
    end

    local hp, mana = Find(low, "health"), Find(low, "mana")
    if mana and Find(low, "every5") then
        local n = AmountNear(low, mana)
        return "mp5", n, n .. "/5s"
    end
    if hp and mana then
        local n, show = RangeOrNear(low, math.min(hp, mana))
        return "heal_mana", n, show
    end
    if hp and not Find(low, "healing") then
        local n, show = RangeOrNear(low, hp)
        return "heal", n, show
    end
    if mana then
        local n, show = RangeOrNear(low, mana)
        return "mana", n, show
    end
    pos = Find(low, "rage")
    if pos then
        local n, show = RangeOrNear(low, pos)
        return "rage", n, show
    end

    pos = Find(low, "resist")
    if pos then
        local school = School(low) or (Find(low, "all") and "all")
        local n = AmountNear(low, pos)
        return school and ("resist:" .. school) or "resist:all", n, "+" .. n
    end

    pos = Find(low, "healing")
    if pos and not Find(low, "damage") then
        local n = AmountNear(low, pos)
        return "healing", n, "+" .. n
    end

    pos = Find(low, "spellpow")
    if not pos and Find(low, "spell") and Find(low, "damage") then
        -- die Zahl steht vor dem Wort: "7 Zauberschaden" -> ab "Zauber" suchen, nicht ab "schaden"
        pos = math.min(Find(low, "spell"), Find(low, "damage"))
    end
    if pos then
        local school = School(low)
        local n = AmountNear(low, pos)
        return school and ("sp:" .. school) or "sp", n, "+" .. n
    end

    pos = Find(low, "ap")
    if pos then local n = AmountNear(low, pos) return "ap", n, "+" .. n end

    pos = Find(low, "allstats")
    if pos then local n = AmountNear(low, pos) return "stat:all", n, "+" .. n end

    local best, bestPos
    for _, s in ipairs(STATS) do
        local p = FindIn(low, s.words)
        if p and (not bestPos or p < bestPos) then best, bestPos = s.key, p end
    end
    -- Ruestung nach den Werten pruefen: "Rüstung" steckt sonst in Saetzen wie "Ausdauer und Rüstung"
    local armorPos = Find(low, "armor")
    if armorPos and (not bestPos or armorPos < bestPos) then
        local n = AmountNear(low, armorPos)
        return "armor", n, "+" .. n
    end
    if best then
        local n = AmountNear(low, bestPos)
        return "stat:" .. best, n, "+" .. n
    end

    -- Angelfertigkeit (Fisch-Essen)
    pos = Find(low, "fishing")
    if pos then local n = AmountNear(low, pos) return "fishing", n, "+" .. n end

    -- nur mehr Erfahrung (bei Buff-Essen in WoW Forever oft dabei; zaehlt nur, wenn sonst nichts erkannt wurde)
    pos = Find(low, "xp")
    if pos then local n = AmountNear(low, pos) return "xp", n, "+" .. n .. "%" end

    return "other", 0, ""
end

---------------------------------------------------------------------------
-- Dauer aus dem Text: Sekunden, -1 = dauerhaft, nil = sofort / unbekannt
---------------------------------------------------------------------------
local PERMANENT = { "permanent", "dauerhaft" }
local UNITS = {
    { 3600, { "(%d+)%s*hours?", "(%d+)%s*hrs?%f[%A]", "(%d+)%s*std", "(%d+)%s*stunde", "(%d+)%s*h%f[%A]" } },
    { 60,   { "(%d+)%s*min" } },
    { 1,    { "(%d+)%s*sec", "(%d+)%s*sek" } },
}
-- "alle 5 Sek." / "per 5 sec." ist ein Takt, keine Dauer
local TICK = { "per%s+$", "every%s+$", "alle%s+$", "je%s+$", "pro%s+$" }

-- "(2 Min. Abklingzeit)" / "(2 Min Cooldown)" ist die Abklingzeit, keine Dauer
local COOLDOWN = { "abklingzeit", "cooldown" }

function ns.ParseDuration(text)
    local low = (text or ""):lower()
    for _, w in ipairs(PERMANENT) do
        if low:find(w, 1, true) then return -1 end
    end
    -- die erste Zeitangabe im Text gilt ("30 Sek. lang ... (2 Min. Abklingzeit)" -> 30 Sek.)
    local bestPos, bestSec
    for _, u in ipairs(UNITS) do
        for _, pat in ipairs(u[2]) do
            local init = 1
            while true do
                local s, e, n = low:find(pat, init)
                if not s then break end
                local before = low:sub(1, s - 1)
                local after = low:sub(e + 1, e + 18)
                local skip = false
                for _, t in ipairs(TICK) do if before:find(t) then skip = true end end
                -- nur, wenn das Wort direkt auf die Zeit folgt ("2 Min. Abklingzeit")
                for _, w in ipairs(COOLDOWN) do if after:find("^%a*%.?%s*" .. w) then skip = true end end
                if not skip then
                    if not bestPos or s < bestPos then bestPos, bestSec = s, tonumber(n) * u[1] end
                    break
                end
                init = e + 1
            end
        end
    end
    return bestSec
end

-- "30 Min.", "2 Std.", "15 Sek.", "dauerhaft", "" (sofort)
function ns.FormatDuration(sec)
    local L = ns.L
    if not sec then return "" end
    if sec < 0 then return L["permanent"] end
    if sec >= 3600 and sec % 3600 == 0 then return ns.Subst(L["{n} hr"], { n = math.floor(sec / 3600) }) end
    if sec >= 60 then return ns.Subst(L["{n} min"], { n = math.floor(sec / 60) }) end
    return ns.Subst(L["{n} sec"], { n = sec })
end

---------------------------------------------------------------------------
-- Gesamtauswertung mit Zwischenspeicher
---------------------------------------------------------------------------
local USE_PREFIX = ITEM_SPELL_TRIGGER_ONUSE -- "Benutzen:" / "Use:"
local USE_WORDS = { "use:", "benutzen:" }

local function UseText(lines)
    local text
    for i, line in ipairs(lines) do
        line = Plain(line)
        local low = line:lower()
        local isUse = (USE_PREFIX and line:find(USE_PREFIX, 1, true)) ~= nil
        if not isUse then
            for _, w in ipairs(USE_WORDS) do if low:find(w, 1, true) then isUse = true end end
        end
        if i > 1 and isUse then text = (text and (text .. " ") or "") .. line end
    end
    if not text then return nil end
    if USE_PREFIX then text = text:gsub(USE_PREFIX:gsub("%p", "%%%0") .. "%s*", "") end
    text = text:gsub("^%s*[Uu]se:%s*", ""):gsub("^%s*[Bb]enutzen:%s*", "")
    return text
end

-- "Klassen: Magier" / "Classes: Mage, Warlock" -> { ["magier"] = true } oder nil (alle Klassen)
local CLASS_PREFIXES = { "classes:", "klassen:" }
local function ClassesFrom(lines)
    local prefix = ITEM_CLASSES_ALLOWED and ITEM_CLASSES_ALLOWED:gsub("%%s", ""):lower()
    for i, line in ipairs(lines) do
        if i > 1 then
            local low = Plain(line):lower()
            local rest
            if prefix and prefix ~= "" and low:sub(1, #prefix) == prefix then rest = low:sub(#prefix + 1) end
            if not rest then
                for _, p in ipairs(CLASS_PREFIXES) do
                    if low:sub(1, #p) == p then rest = low:sub(#p + 1) end
                end
            end
            if rest then
                local set = {}
                for name in rest:gmatch("[^,]+") do
                    name = name:match("^%s*(.-)%s*$")
                    if name ~= "" then set[name] = true end
                end
                return set
            end
        end
    end
end

-- Darf der eigene Charakter den Gegenstand benutzen (Klassen-Zeile im Tooltip)?
function ns.ClassAllowed(info)
    if not info or not info.classes then return true end
    local name, token
    if UnitClass then name, token = UnitClass("player") end
    if not name then return true end
    if info.classes[name:lower()] then return true end
    -- weibliche Klassennamen im Deutschen ("Magierin") und englische Kuerzel
    local female = LOCALIZED_CLASS_NAMES_FEMALE and token and LOCALIZED_CLASS_NAMES_FEMALE[token]
    local male = LOCALIZED_CLASS_NAMES_MALE and token and LOCALIZED_CLASS_NAMES_MALE[token]
    if (female and info.classes[female:lower()]) or (male and info.classes[male:lower()]) then return true end
    return false
end

local cache = {}

-- Auswertung mit Grund: info oder nil, Grund
function ns.Analyze(itemID)
    local d = ns.ItemData(itemID)
    if not d then return nil, "loading" end
    local itype = ns.ItemType(d)
    if not itype then return nil, "notype" end
    local lines = ns.TooltipLines(itemID)
    if #lines <= 1 then return nil, "notooltip" end
    local text = UseText(lines)
    if not text then return nil, "nouse" end
    local kind, amount, show
    if itype == "food" then
        -- nur der Teil ab "satt"/"well fed" zaehlt (davor steht die Heilung beim Essen); ohne: kein Buff-Essen
        local low, pos = text:lower(), nil
        for _, w in ipairs(ns.WELL_FED) do
            local p = low:find(w, 1, true)
            if p and (not pos or p < pos) then pos = p end
        end
        -- ohne "satt": normales Essen – oder der Text ist noch nicht ganz geladen (spaeter noch einmal lesen)
        if not pos then return nil, "nowellfed" end
        local part = text:sub(pos)
        kind, amount, show = ns.ParseEffect(part)
        return { type = "food", kind = "food/" .. (kind or "other"), amount = amount or 0, show = show or "", text = text,
            duration = ns.ParseDuration(part), classes = ClassesFrom(lines) }, "ok"
    end
    if itype == "enhance" then
        itype = ns.EnhanceType(d.name, text)
        if not itype then return nil, "notype" end
        kind, amount, show = ns.ParseEffect(text, itype)
        -- eigene Gruppen je Art: "weapon/sp" (Zauberoel) steht nicht bei den Elixieren, beides wirkt zusammen
        kind = itype .. "/" .. kind
    else
        kind, amount, show = ns.ParseEffect(text)
    end
    return { type = itype, kind = kind, amount = amount or 0, show = show or "", text = text,
        duration = ns.ParseDuration(text), classes = ClassesFrom(lines) }, "ok"
end

-- Unsichere Ergebnisse (kein "Benutzen:", kein "satt", Wirkung "Sonstiges") koennen daher kommen, dass das Spiel
-- den Tooltip nach dem Einloggen erst halb geladen hat. Die werden nach ein paar Sekunden noch einmal gelesen.
local retry = {}
local RETRY_AFTER, RETRY_MAX = 5, 6
local refreshQueued = false
local function Clock() return (GetTime and GetTime()) or (time and time()) or 0 end

local function Unsure(info, why)
    if info then return info.kind == "other" or info.kind:match("/other$") ~= nil end
    return why == "nouse" or why == "nowellfed"
end

function ns.Effect(itemID)
    local c, r = cache[itemID], retry[itemID]
    if c ~= nil and not (r and r.n < RETRY_MAX and Clock() - r.t >= RETRY_AFTER) then return c or nil end
    local info, why = ns.Analyze(itemID)
    if info or why == "notype" or why == "nouse" or why == "nowellfed" then
        cache[itemID] = info or false
        if Unsure(info, why) then
            r = r or { n = 0 }
            r.n, r.t = r.n + 1, Clock()
            retry[itemID] = r
            -- Liste neu zeichnen, wenn es Zeit fuer den naechsten Versuch ist
            if r.n < RETRY_MAX and not refreshQueued and C_Timer and ns.RequestRefresh then
                refreshQueued = true
                C_Timer.After(RETRY_AFTER + 0.5, function() refreshQueued = false ns.RequestRefresh() end)
            end
        else
            retry[itemID] = nil
        end
    end
    -- "loading" / "notooltip": beim naechsten Mal noch einmal versuchen
    return info
end

function ns.ClearEffectCache() wipe(cache) wipe(retry) end
