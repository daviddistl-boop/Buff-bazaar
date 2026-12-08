-- Buff Bazaar – Vorschlaege im Charakterfenster
-- Faehrt man im Charakterfenster ueber eine Eigenschaft (Staerke, Beweglichkeit, Ausdauer, Intelligenz,
-- Willenskraft), haengt Buff Bazaar an den Tooltip an, was der vorgeschlagene Gegenstand bringen wuerde:
-- neuer Wert und – im gleichen Verhaeltnis hochgerechnet – die Werte, die das Spiel darunter nennt
-- (kritische Trefferchance, Ruestung, Ausweichen, Mana ...). Das ist eine Naeherung, deshalb mit "≈".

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
    local list = ns.StatSuggestions(kind)
    if #list == 0 then return end

    -- die Zeilen des Spiels (vor unseren) zum Hochrechnen merken
    local gameLines = {}
    for i = 2, tt:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if t and t ~= "" then gameLines[#gameLines + 1] = t end
    end

    busy = true
    tt:AddLine(" ")
    tt:AddLine("Buff Bazaar", 0.62, 0.5, 1)
    for i, s in ipairs(list) do
        local e = s.e
        local after = value + (e.amount or 0)
        tt:AddDoubleLine(s.mark .. " " .. e.name .. " |cff55ff66+" .. (e.amount or 0) .. "|r",
            ns.Subst(L["→ {n}"], { n = after }) .. (e.price and ("  " .. ns.Money(e.price)) or ""), 1, 1, 1, 1, 1, 1)
        if i == 1 then
            -- abgeleitete Werte nur fuer den ersten Vorschlag, damit der Tooltip kurz bleibt
            local factor = after / value
            for _, t in ipairs(gameLines) do
                local scaled = ns.ScaleLine(t, factor)
                if scaled then tt:AddLine("   ≈ " .. scaled, 0.7, 0.7, 0.7, true) end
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
-- Verbesserung durch einen Gegenstand (fuer Liste und Vorrat): "Intelligenz 39 → 47", "≈ +120 Mana"
-- Feste Classic-Werte: Ausdauer 10 Leben, Intelligenz 15 Mana, Beweglichkeit 2 Ruestung,
-- Staerke 2 Angriffskraft (Krieger, Paladin, Schamane, Druide), sonst 1
---------------------------------------------------------------------------
local STAT_INDEX = { ["stat:str"] = 1, ["stat:agi"] = 2, ["stat:sta"] = 3, ["stat:int"] = 4, ["stat:spi"] = 5 }
local STR_AP2 = { WARRIOR = true, PALADIN = true, SHAMAN = true, DRUID = true }
local AGI_AP = { ROGUE = true, HUNTER = true }

-- "40 → 55 (+38 %)"
local function Change(from, to)
    local pct = from > 0 and math.floor((to - from) / from * 100 + 0.5) or nil
    return from .. " → " .. to .. (pct and (" (+" .. pct .. " %)") or "")
end
ns.StatChange = Change

-- aktuelle Gesamtwerte des Charakters (nil, wenn das Spiel sie nicht nennt)
local function Health() return UnitHealthMax and tonumber(UnitHealthMax("player")) end
local function Mana()
    if UnitPowerType and UnitPowerType("player") ~= 0 then return nil end
    return UnitPowerMax and tonumber(UnitPowerMax("player", 0)) or nil
end
local function Armor()
    if not UnitArmor then return nil end
    local base, effective = UnitArmor("player")
    return tonumber(effective or base)
end
local function AttackPower()
    if not UnitAttackPower then return nil end
    local base, pos, neg = UnitAttackPower("player")
    if not base then return nil end
    return (base or 0) + (pos or 0) + (neg or 0)
end

function ns.StatGainLines(kind, amount)
    if not kind or not amount or amount <= 0 then return nil end
    local base = kind:match("^%a+/(.+)$") or kind
    local idx = STAT_INDEX[base]
    if not idx then return nil end
    local cur = 0
    if UnitStat then
        local _, total = UnitStat("player", idx)
        cur = tonumber(total) or 0
    end
    local class
    if UnitClass then class = select(2, UnitClass("player")) end
    local lines = { ns.GroupLabel(base) .. " " .. Change(cur, cur + amount) }
    -- Gesamtwert vorher -> nachher, sonst nur der Zuwachs
    local function total(label, now, plus, plusText)
        if now and now > 0 then
            lines[#lines + 1] = "≈ " .. label .. " " .. Change(now, now + plus)
        else
            lines[#lines + 1] = "≈ " .. plusText
        end
    end
    if base == "stat:sta" then
        total(L["Health"], Health(), amount * 10, ns.Subst(L["+{n} health"], { n = amount * 10 }))
    elseif base == "stat:int" then
        local mana = Mana()
        if mana or (UnitPowerType == nil or UnitPowerType("player") == 0) then
            total(L["Mana"], mana, amount * 15, ns.Subst(L["+{n} mana"], { n = amount * 15 }))
        end
        lines[#lines + 1] = "≈ " .. L["more spell critical strike"]
    elseif base == "stat:str" then
        local ap = amount * (STR_AP2[class] and 2 or 1)
        total(L["Attack power"], AttackPower(), ap, ns.Subst(L["+{n} attack power"], { n = ap }))
    elseif base == "stat:agi" then
        total(L["Armor"], Armor(), amount * 2, ns.Subst(L["+{n} armor"], { n = amount * 2 }))
        if AGI_AP[class] then
            total(L["Attack power"], AttackPower(), amount, ns.Subst(L["+{n} attack power"], { n = amount }))
        end
        lines[#lines + 1] = "≈ " .. L["more critical strike and dodge"]
    elseif base == "stat:spi" then
        lines[#lines + 1] = "≈ " .. L["faster health and mana regeneration"]
    end
    return lines
end

-- in einen Tooltip: "Mit <Gegenstand>:" und die Zeilen von oben
function ns.AddStatGain(tt, kind, e)
    if not e then return end
    local lines = ns.StatGainLines(kind, e.amount)
    if not lines then return end
    tt:AddLine(ns.Subst(L["With {item}:"], { item = e.name }), .4, .8, 1)
    for i, l in ipairs(lines) do
        if i == 1 then tt:AddLine("  " .. l, 1, 1, 1) else tt:AddLine("  " .. l, .7, .7, .7) end
    end
end
