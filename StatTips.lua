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
