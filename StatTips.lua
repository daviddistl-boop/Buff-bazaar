-- Buff Bazaar – Vorschlaege im Charakterfenster
-- Faehrt man im Charakterfenster ueber eine Eigenschaft (Staerke, Beweglichkeit, Ausdauer, Intelligenz,
-- Willenskraft), haengt Buff Bazaar an den Tooltip an, was der vorgeschlagene Gegenstand bringen wuerde:
-- neuer Wert und – im gleichen Verhaeltnis hochgerechnet – die Werte, die das Spiel darunter nennt
-- (kritische Trefferchance, Ruestung, Ausweichen, Mana ...). Das ist eine Naeherung.

local ADDON, ns = ...
local L = ns.L

local STATS = {
    { kind = "stat:str", name = SPELL_STAT1_NAME or "Strength" },
    { kind = "stat:agi", name = SPELL_STAT2_NAME or "Agility" },
    { kind = "stat:sta", name = SPELL_STAT3_NAME or "Stamina" },
    { kind = "stat:int", name = SPELL_STAT4_NAME or "Intellect" },
    { kind = "stat:spi", name = SPELL_STAT5_NAME or "Spirit" },
}

-- "Beweglichkeit 40 (37+3)" -> "stat:agi", 40
function ns.StatFromLine(text)
    if type(text) ~= "string" then return nil end
    local plain = (ns.PlainText and ns.PlainText(text) or text):lower()
    for _, s in ipairs(STATS) do
        local name = s.name:lower()
        if plain:sub(1, #name) == name then
            local value = tonumber(plain:sub(#name + 1):match("^%s*:?%s*(%d+)"))
            if value then return s.kind, value end
        end
    end
end

-- alle Zahlen einer Zeile im Verhaeltnis "factor" hochrechnen, Nachkommastellen wie vorher
-- ("Erhöht die kritische Trefferchance um 3.7%." x 1.2 -> "... um 4.44%" mit einer Stelle: "4.4%")
function ns.ScaleLine(text, factor)
    local plain = ns.PlainText and ns.PlainText(text) or text
    local changed = false
    local out = plain:gsub("(%d+)([%.,]?)(%d*)", function(int, sep, frac)
        local n = tonumber(int .. (sep ~= "" and ("." .. frac) or ""))
        if not n then return nil end
        changed = true
        local v = n * factor
        if sep ~= "" and #frac > 0 then
            local s = string.format("%." .. #frac .. "f", v)
            if sep == "," then s = s:gsub("%.", ",") end
            return s
        end
        -- "120." am Satzende: den Punkt behalten
        return tostring(math.floor(v + 0.5)) .. sep
    end)
    return changed and out or nil
end

-- Vorschlaege fuer eine Wirkung: Staerkstes (★) und Preis-Tipp (€) aus der Liste, dazu passendes Buff-Essen
function ns.StatSuggestions(kind)
    if not ns.BuildList then return {} end
    local out, seen = {}, {}
    local function add(e, mark)
        if e and e.usable and not e.noUse and not seen[e.id] then
            seen[e.id] = true
            out[#out + 1] = { e = e, mark = mark }
        end
    end
    local ok, data = pcall(ns.BuildList)
    if not ok or not data then return out end
    for _, g in ipairs(data.stock or {}) do
        if g.kind == kind then
            add(g.best, "|cffffd100★|r")
            add(g.value, "|cff55ff66€|r")
        end
    end
    for _, g in ipairs(data.stock or {}) do
        if g.kind == "food/" .. kind and not ns.OffFocus(g.kind) then add(g.best, "|cffbbbbbb" .. L["Buff food"] .. "|r") end
    end
    return out
end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------
local function InCharacterFrame(frame)
    local cf, pd = _G.CharacterFrame, _G.PaperDollFrame
    for _ = 1, 12 do
        if not frame then return false end
        if frame == cf or frame == pd then return true end
        frame = frame.GetParent and frame:GetParent()
    end
    return false
end

local busy = false
local function OnShow(tt)
    if busy or not ns.S or ns.S.statTips == false then return end
    local owner = tt.GetOwner and tt:GetOwner()
    if not owner or not InCharacterFrame(owner) then return end
    local name = tt:GetName()
    local first = _G[name .. "TextLeft1"]
    local kind, value = ns.StatFromLine(first and first:GetText())
    if not kind or value <= 0 then return end

    -- die Zeilen des Spiels (vor unseren) zum Hochrechnen merken – und daraus Krit/Ausweichen je Punkt lernen
    local gameLines = {}
    for i = 2, tt:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if t and t ~= "" then gameLines[#gameLines + 1] = t end
    end
    if ns.LearnStatRatios then ns.LearnStatRatios(kind, value, gameLines) end

    local list = ns.StatSuggestions(kind)
    if #list == 0 then return end

    busy = true
    tt:AddLine(" ")
    tt:AddLine("Buff Bazaar", 0.62, 0.5, 1)
    for i, s in ipairs(list) do
        local e = s.e
        local after = value + (e.amount or 0)
        tt:AddDoubleLine(s.mark .. " " .. e.name .. " |cff55ff66+" .. (e.amount or 0) .. "|r",
            "» " .. after .. (e.price and ("  " .. ns.Money(e.price)) or ""), 1, 1, 1, 1, 1, 1)
        if i == 1 then
            -- abgeleitete Werte nur fuer den ersten Vorschlag, damit der Tooltip kurz bleibt
            local factor = after / value
            for _, t in ipairs(gameLines) do
                local scaled = ns.ScaleLine(t, factor)
                if scaled then tt:AddLine("   " .. scaled, 0.7, 0.7, 0.7, true) end
            end
        end
    end
    tt:AddLine(L["If the buff is not active yet. Values are estimated."], 0.5, 0.5, 0.5, true)
    tt:Show()
    busy = false
end

if GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnShow", OnShow)
end

---------------------------------------------------------------------------
-- Verbesserung durch einen Gegenstand (fuer Liste und Vorrat), je Zeile Wert vorher und nachher:
--   Staerke          97 » 106   +9 %
--   Krit. Treffer  8.5 % » 9.9 %   +1.4
-- Feste Classic-Werte: Ausdauer 10 Leben, Intelligenz 15 Mana, Beweglichkeit 2 Ruestung, Staerke 2 Angriffskraft
-- (Krieger, Paladin, Schamane, Druide, sonst 1). Krit und Ausweichen aus dem, was das Spiel fuer deine
-- Beweglichkeit/Intelligenz gerade nennt. Nur Zeichen, die die WoW-Schrift kennt (kein Pfeil, kein "≈").
---------------------------------------------------------------------------
local STAT_INDEX = { ["stat:str"] = 1, ["stat:agi"] = 2, ["stat:sta"] = 3, ["stat:int"] = 4, ["stat:spi"] = 5 }
local STR_AP2 = { WARRIOR = true, PALADIN = true, SHAMAN = true, DRUID = true }
local AGI_AP = { ROGUE = true, HUNTER = true }
local SCHOOL_INDEX = { holy = 2, fire = 3, nature = 4, frost = 5, shadow = 6, arcane = 7 }
local RESIST_INDEX = { fire = 2, nature = 3, frost = 4, shadow = 5, arcane = 6 }
local ARROW = " » "

local function Num(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, ...)
    return ok and tonumber(v) or nil
end

-- aktuelle Werte des Charakters (nil, wenn das Spiel sie nicht nennt)
local function StatValue(i)
    if not UnitStat then return nil end
    local ok, _, total = pcall(UnitStat, "player", i)
    return ok and tonumber(total) or nil
end
local function Health() return Num(UnitHealthMax, "player") end
local function UsesMana() return not UnitPowerType or UnitPowerType("player") == 0 end
local function Mana() if UsesMana() then return Num(UnitPowerMax, "player", 0) end end
local function Armor()
    if not UnitArmor then return nil end
    local ok, base, effective = pcall(UnitArmor, "player")
    if not ok then return nil end
    return tonumber(effective or base)
end
local function AttackPower()
    if not UnitAttackPower then return nil end
    local ok, base, pos, neg = pcall(UnitAttackPower, "player")
    if not ok or not base then return nil end
    return base + (pos or 0) + (neg or 0)
end
local function SpellDamage(school)
    if school then return Num(GetSpellBonusDamage, SCHOOL_INDEX[school]) end
    local best
    for i = 2, 7 do
        local v = Num(GetSpellBonusDamage, i)
        if v and (not best or v > best) then best = v end
    end
    return best
end
local function SpellCrit()
    local best
    for i = 2, 7 do
        local v = Num(GetSpellCritChance, i)
        if v and (not best or v > best) then best = v end
    end
    return best
end
-- Prozent je Punkt, aus dem, was die Eigenschaft gerade bringt
local function PerPoint(fromStat, statIndex)
    local v, stat = Num(fromStat, "player"), StatValue(statIndex)
    if v and stat and stat > 0 then return v / stat end
end

---------------------------------------------------------------------------
-- Krit/Ausweichen je Punkt Beweglichkeit, Zauberkrit je Punkt Intelligenz
-- 1. gelernt aus dem Charakterfenster ("Erhöht die kritische Trefferchance um 3.7%" bei 40 Beweglichkeit)
-- 2. sonst Classic-Werte je Klasse (Punkte fuer 1 % auf Stufe 60), auf die Stufe umgerechnet
---------------------------------------------------------------------------
local CRIT60 = { WARRIOR = 20, PALADIN = 20, HUNTER = 53, ROGUE = 29, DRUID = 20, SHAMAN = 20, MAGE = 20, PRIEST = 20, WARLOCK = 20 }
local DODGE60 = { WARRIOR = 20, PALADIN = 20, HUNTER = 26.5, ROGUE = 14.5, DRUID = 20, SHAMAN = 20, MAGE = 20, PRIEST = 20, WARLOCK = 20 }
local SPELLCRIT60 = { MAGE = 59.5, PRIEST = 59.2, WARLOCK = 60.6, DRUID = 60, SHAMAN = 59.5, PALADIN = 54 }
local CRIT_WORDS = { "crit", "krit" }
local DODGE_WORDS = { "dodge", "ausweich" }
local SPELL_WORDS = { "spell", "zauber" }

local function CharKey()
    return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
end
local function Level() return (UnitLevel and tonumber(UnitLevel("player"))) or 60 end
local function Has(low, words) for _, w in ipairs(words) do if low:find(w, 1, true) then return true end end end
local function Percent(text) return tonumber((text:match("(%d+[%.,]?%d*)%s*%%") or ""):gsub(",", ".") .. "") end

-- aus den Zeilen des Charakterfensters lernen (je Charakter, mit Stufe)
function ns.LearnStatRatios(kind, value, lines)
    if not ns.db or not value or value <= 0 then return end
    ns.db.ratios = type(ns.db.ratios) == "table" and ns.db.ratios or {}
    local r = ns.db.ratios[CharKey()] or {}
    local learned = false
    for _, t in ipairs(lines or {}) do
        local low = (ns.PlainText and ns.PlainText(t) or t):lower()
        local p = Percent(low)
        if p then
            if kind == "stat:agi" and Has(low, CRIT_WORDS) and not Has(low, SPELL_WORDS) then r.crit = p / value learned = true
            elseif kind == "stat:agi" and Has(low, DODGE_WORDS) then r.dodge = p / value learned = true
            elseif kind == "stat:int" and Has(low, CRIT_WORDS) then r.spellcrit = p / value learned = true end
        end
    end
    if learned then
        r.level = Level()
        ns.db.ratios[CharKey()] = r
    end
end

-- Prozent je Punkt: gelernt (auf die jetzige Stufe umgerechnet), sonst aus der Tabelle
local function Ratio(which, table60, class)
    local r = ns.db and ns.db.ratios and ns.db.ratios[CharKey()]
    if r and r[which] and r.level then return r[which] * r.level / math.max(1, Level()) end
    local per60 = class and table60[class]
    if per60 then return (1 / per60) * 60 / math.max(1, Level()) end
end
ns.StatRatio = Ratio

-- Zeilen { label, from, plus, pct } – from = jetziger Wert (nil: nur "+plus"), pct = Werte in Prozent
function ns.StatGains(kind, amount)
    if not kind or not amount or amount <= 0 then return nil end
    local base = kind:match("^%a+/(.+)$") or kind
    local class
    if UnitClass then class = select(2, UnitClass("player")) end
    local rows = {}
    local function row(label, from, plus, pct) rows[#rows + 1] = { label = label, from = from, plus = plus, pct = pct } end
    local function note(label, text) rows[#rows + 1] = { label = label, note = text } end

    local idx = STAT_INDEX[base]
    if idx then
        row(ns.GroupLabel(base), StatValue(idx), amount)
        if base == "stat:sta" then
            row(L["Health"], Health(), amount * 10)
        elseif base == "stat:int" then
            if UsesMana() then row(L["Mana"], Mana(), amount * 15) end
            local per = PerPoint(GetSpellCritChanceFromIntellect, 4) or Ratio("spellcrit", SPELLCRIT60, class)
            if per then row(L["Spell critical strike"], SpellCrit(), amount * per, true) end
        elseif base == "stat:str" then
            row(L["Attack power"], AttackPower(), amount * (STR_AP2[class] and 2 or 1))
            -- Blockwert: 1 je 20 Staerke, wenn ein Schild getragen wird
            local block = Num(GetShieldBlock)
            if block and block > 0 then row(L["Block value"], block, amount / 20) end
        elseif base == "stat:agi" then
            local crit = PerPoint(GetCritChanceFromAgility, 2) or Ratio("crit", CRIT60, class)
            local dodge = Ratio("dodge", DODGE60, class) or crit
            if crit then row(L["Critical strike"], Num(GetCritChance), amount * crit, true) end
            if dodge then row(L["Dodge"], Num(GetDodgeChance), amount * dodge, true) end
            row(L["Armor"], Armor(), amount * 2)
            if AGI_AP[class] then row(L["Attack power"], AttackPower(), amount) end
            if class == "HUNTER" then row(L["Ranged attack power"], nil, amount * 2) end
        elseif base == "stat:spi" then
            note(L["Regeneration"], L["faster health and mana regeneration"])
        end
    elseif base == "stat:all" then
        for k, i in pairs(STAT_INDEX) do row(ns.GroupLabel(k), StatValue(i), amount) end
        table.sort(rows, function(a, b) return a.label < b.label end)
    elseif base == "maxhp" then
        row(L["Health"], Health(), amount)
    elseif base == "maxmana" then
        row(L["Mana"], Mana(), amount)
    elseif base == "armor" then
        row(L["Armor"], Armor(), amount)
    elseif base == "ap" then
        row(L["Attack power"], AttackPower(), amount)
    elseif base == "sp" or base:match("^sp:") then
        local school = base:match("^sp:(%a+)$")
        row(ns.GroupLabel(base), SpellDamage(school), amount)
    elseif base == "healing" then
        row(L["Healing power"], Num(GetSpellBonusHealing), amount)
    elseif base == "mp5" then
        row(L["Mana regeneration"], nil, amount)
    elseif base:match("^resist:") then
        local school = base:match("^resist:(%a+)$")
        local i = RESIST_INDEX[school]
        local cur
        if i and UnitResistance then
            local ok, b, total = pcall(UnitResistance, "player", i)
            if ok then cur = tonumber(total or b) end
        end
        row(ns.GroupLabel(base), cur, amount)
    else
        return nil
    end
    return rows
end

local function Fmt(v, pct)
    if pct then return string.format("%.1f %%", v) end
    return tostring(math.floor(v + 0.5))
end

-- rechte Spalte: "97 » 106   +9 %" (Prozentwerte: "8.5 % » 9.9 %   +1.4")
function ns.StatGainText(r)
    if r.note then return "|cffbbbbbb" .. r.note .. "|r" end
    if not r.from then return "|cff55ff66+" .. Fmt(r.plus, r.pct) .. "|r" end
    local to = r.from + r.plus
    local gain
    if r.pct then
        gain = string.format("+%.1f", r.plus)
    else
        gain = r.from > 0 and ("+" .. math.floor(r.plus / r.from * 100 + 0.5) .. " %") or ("+" .. Fmt(r.plus))
    end
    return Fmt(r.from, r.pct) .. ARROW .. Fmt(to, r.pct) .. "   |cff55ff66" .. gain .. "|r"
end

-- in einen Tooltip: "Mit <Gegenstand>:" und je Wert eine Zeile (links Name, rechts vorher » nachher)
function ns.AddStatGain(tt, kind, e)
    if not e then return end
    local rows = ns.StatGains(kind, e.amount)
    if not rows or #rows == 0 then return end
    tt:AddLine(ns.Subst(L["With {item}:"], { item = e.name }), .4, .8, 1)
    for _, r in ipairs(rows) do
        tt:AddDoubleLine("  " .. r.label, ns.StatGainText(r), .85, .85, .85, 1, 1, 1)
    end
    tt:AddLine(L["Estimated, if the buff is not active yet."], .5, .5, .5)
end
