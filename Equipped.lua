-- Buff Bazaar – was schon angebracht ist
-- Liest die angelegte Ausruestung:
--   * Brust, Beine, Haende, Fuesse: frei, Ruestungsset (mit Wert) oder andere Verzauberung
--     (ein Ruestungsset wuerde eine Verzauberung ersetzen)
--   * Waffen: aktiver Wetzstein / aktives Oel und wie lange noch
--   * Schild: angelegt? schon ein Schildstachel oder eine Verzauberung drauf?
-- Die Wirkung einer Verzauberung kommt aus dem Tooltip des Gegenstands, wie bei den Traenken.

local ADDON, ns = ...
local L = ns.L

local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

ns.KIT_SLOTS = {
    { slot = 5,  name = INVTYPE_CHEST or "Chest" },
    { slot = 7,  name = INVTYPE_LEGS or "Legs" },
    { slot = 10, name = INVTYPE_HAND or "Hands" },
    { slot = 8,  name = INVTYPE_FEET or "Feet" },
}
local MAIN_HAND, OFF_HAND = 16, 17
local ARMOR_CLASS, SHIELD_SUB = 4, 6

-- Farbcodes und WoW-Grammatik ("|4Stunde:Stunden;") entfernen, wie in Effects.lua
local function Plain(t)
    if ns.PlainText then return ns.PlainText(t) end
    return ((t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""))
end

-- "Verzaubert: %s" ohne Platzhalter (moderne Tooltips stellen das vor die Verzauberung)
local ENCHANTED_PREFIX = type(ENCHANTED_TOOLTIP_LINE) == "string" and ENCHANTED_TOOLTIP_LINE:gsub("%%s", "") or nil

local function LineType(name)
    local e = Enum and Enum.TooltipDataLineType
    return e and e[name]
end

-- Text der dauerhaften Verzauberung eines angelegten Gegenstands (oder nil)
local function EnchantText(slot)
    if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
    if not ok or not data or not data.lines then return nil end
    local perm = LineType("ItemEnchantmentPermanent")
    for _, line in ipairs(data.lines) do
        local text = Plain(line.leftText)
        if perm and line.type == perm then
            return ENCHANTED_PREFIX and text:gsub("^" .. ENCHANTED_PREFIX:gsub("%p", "%%%0"), "") or text
        end
        if ENCHANTED_PREFIX and ENCHANTED_PREFIX ~= "" and text:find(ENCHANTED_PREFIX, 1, true) == 1 then
            return text:sub(#ENCHANTED_PREFIX + 1)
        end
    end
end

-- Text eines Wetzsteins / Oels auf der Waffe (gruene Zeile mit Restzeit), sonst nil
local function TempText(slot)
    if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
    if not ok or not data or not data.lines then return nil end
    local temp = LineType("ItemEnchantmentTemporary") or LineType("ItemEnchantmentTemp")
    for _, line in ipairs(data.lines) do
        if temp and line.type == temp then return Plain(line.leftText) end
    end
end

-- Verzauberungs-ID aus dem Link: item:ID:VERZAUBERUNG:...
local function EnchantID(link)
    return tonumber((link or ""):match("item:%-?%d+:(%-?%d*)")) or 0
end

---------------------------------------------------------------------------
-- Ergebnis:
-- { kits = { { slot, name, state = "empty"|"free"|"kit"|"enchant", amount, text }, ... },
--   weapon = { { slot, name, minutes, text }, ... },        -- nur aktive
--   shield = nil | { state = "free"|"spike"|"enchant", amount, text } }
---------------------------------------------------------------------------
function ns.Applied()
    local out = { kits = {}, weapon = {} }
    for _, s in ipairs(ns.KIT_SLOTS) do
        local link = GetInventoryItemLink and GetInventoryItemLink("player", s.slot)
        local info = { slot = s.slot, name = s.name }
        if not link then
            info.state = "empty"
        elseif EnchantID(link) == 0 then
            info.state = "free"
        else
            info.text = EnchantText(s.slot)
            local kind, amount = nil, 0
            if info.text then kind, amount = ns.ParseEffect(info.text, "armorkit") end
            -- reiner Ruestungswert = Ruestungsset; alles andere ist eine Verzauberung
            if kind == "armor" then info.state, info.amount = "kit", amount else info.state = "enchant" end
        end
        out.kits[#out.kits + 1] = info
    end

    if GetWeaponEnchantInfo then
        local hasMain, mainExp, _, _, hasOff, offExp = GetWeaponEnchantInfo()
        if hasMain then
            out.weapon[#out.weapon + 1] = { slot = MAIN_HAND, name = INVTYPE_WEAPONMAINHAND or "Main Hand",
                minutes = math.ceil((mainExp or 0) / 60000), text = TempText(MAIN_HAND) }
        end
        if hasOff then
            out.weapon[#out.weapon + 1] = { slot = OFF_HAND, name = INVTYPE_WEAPONOFFHAND or "Off Hand",
                minutes = math.ceil((offExp or 0) / 60000), text = TempText(OFF_HAND) }
        end
    end

    local link = GetInventoryItemLink and GetInventoryItemLink("player", OFF_HAND)
    if link then
        local _, _, _, _, _, classID, subClassID = GetItemInfoInstant(link)
        if classID == ARMOR_CLASS and subClassID == SHIELD_SUB then
            local sh = { state = "free" }
            if EnchantID(link) ~= 0 then
                sh.text = EnchantText(OFF_HAND)
                local kind, amount = nil, 0
                if sh.text then kind, amount = ns.ParseEffect(sh.text, "shield") end
                -- am Schild steht oft nur der Name: "Mithrilstachel (16-20)" -> Stachel mit 16-20 Schaden
                if kind ~= "spike" and sh.text then
                    local low = sh.text:lower()
                    local a, b = low:match("(%d+)%s*%-%s*(%d+)")
                    if a and (low:find("stachel", 1, true) or low:find("spike", 1, true) or low:find("dorn", 1, true)) then
                        kind, amount = "spike", (tonumber(a) + tonumber(b)) / 2
                    end
                end
                if kind == "spike" then sh.state, sh.amount = "spike", amount else sh.state = "enchant" end
            end
            out.shield = sh
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Bewertung eines Eintrags anhand des Angebrachten (setzt e.noUse und e.applyNote)
---------------------------------------------------------------------------
function ns.RateApplied(e, applied)
    if e.type == "armorkit" then
        local helped, names = 0, {}
        for _, s in ipairs(applied.kits) do
            if s.state == "free" or (s.state == "kit" and (s.amount or 0) < e.amount) then
                helped = helped + 1
                names[#names + 1] = s.name
            end
        end
        e.helpSlots = helped
        if helped == 0 then
            e.noUse = true
            e.applyNote = L["Nothing to improve: every slot already has this or better (or an enchant)."]
        else
            e.applyNote = ns.Subst(L["Improves: {slots}"], { slots = table.concat(names, ", ") })
        end
    elseif e.type == "shield" then
        local sh = applied.shield
        if not sh then
            e.noUse = true
            e.applyNote = L["No shield equipped."]
        elseif sh.state == "spike" and (sh.amount or 0) >= e.amount then
            e.noUse = true
            e.applyNote = L["Your shield already has this or a better spike."]
        end
    end
end

-- Zeile(n) fuer die Kopfzeile einer Gruppe: was ist schon angebracht?
function ns.AppliedNote(kind, applied)
    local t = kind:match("^(%a+)/")
    if t == "armorkit" then
        local parts = {}
        for _, s in ipairs(applied.kits) do
            local st
            if s.state == "empty" then st = "|cff808080" .. L["empty"] .. "|r"
            elseif s.state == "free" then st = "|cff55ff66" .. L["free"] .. "|r"
            elseif s.state == "kit" then st = "|cffffd100+" .. (s.amount or 0) .. "|r"
            else st = "|cffff9933" .. L["enchanted"] .. "|r" end
            parts[#parts + 1] = s.name .. " " .. st
        end
        return parts
    elseif t == "weapon" then
        local parts = {}
        for _, w in ipairs(applied.weapon) do
            parts[#parts + 1] = w.name .. ": " .. (w.text or L["active"]) .. " |cff999999("
                .. ns.Subst(L["{n} min left"], { n = w.minutes or 0 }) .. ")|r"
        end
        if #parts == 0 then parts[1] = "|cff55ff66" .. L["Nothing on your weapons right now."] .. "|r" end
        return parts
    elseif t == "shield" then
        local sh = applied.shield
        if not sh then return { "|cff808080" .. L["No shield equipped."] .. "|r" } end
        if sh.state == "free" then return { "|cff55ff66" .. L["Shield: free"] .. "|r" } end
        return { L["Shield:"] .. " " .. (sh.text or L["enchanted"]) }
    end
end
