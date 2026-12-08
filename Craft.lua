-- Buff Bazaar – Selbst herstellen
-- Merkt sich die Rezepte, die dein Charakter kennt (beim Oeffnen des Berufsfensters, z. B. Alchemie oder Kochen),
-- und rechnet aus, was ein Gegenstand an Zutaten kostet. Ist das billiger als der Preis im Auktionshaus, zeigt die
-- Liste das an. Zutatenpreise: Scan / Auctionator / TSM; Zutaten vom Haendler (Phiolen ...) merkt sich das Addon,
-- wenn du einen Haendler oeffnest – es gilt der guenstigere Preis.

local ADDON, ns = ...
local L = ns.L

local function CharKey()
    return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
end

local function Store()
    local db = ns.db
    db.recipes = type(db.recipes) == "table" and db.recipes or {}
    db.vendor = type(db.vendor) == "table" and db.vendor or {}
    local k = CharKey()
    db.recipes[k] = type(db.recipes[k]) == "table" and db.recipes[k] or {}
    return db.recipes[k], db.vendor
end

local function IDFromLink(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

-- { [Erzeugnis] = { n = Stueck je Herstellung, r = { { Zutat, Anzahl }, ... }, prof = Beruf } }
function ns.Recipes()
    if not ns.db then return {} end
    return (Store())
end

local reagentSet
function ns.IsReagent(itemID)
    if not ns.db then return false end
    if not reagentSet then
        reagentSet = {}
        for _, rec in pairs(ns.Recipes()) do
            for _, r in ipairs(rec.r or {}) do reagentSet[r[1]] = true end
        end
    end
    return reagentSet[itemID] or false
end

function ns.HasRecipes()
    return next(ns.Recipes()) ~= nil
end

---------------------------------------------------------------------------
-- Berufsfenster lesen (klassische Schnittstelle, sonst C_TradeSkillUI)
---------------------------------------------------------------------------
local function ReadClassic()
    if not (GetNumTradeSkills and GetTradeSkillInfo and GetTradeSkillItemLink and GetTradeSkillNumReagents
        and GetTradeSkillReagentInfo and GetTradeSkillReagentItemLink) then return nil end
    local rec = Store()
    local prof = GetTradeSkillLine and GetTradeSkillLine() or "?"
    local found = 0
    for i = 1, (GetNumTradeSkills() or 0) do
        local _, kind = GetTradeSkillInfo(i)
        if kind ~= "header" and kind ~= "subheader" then
            local id = IDFromLink(GetTradeSkillItemLink(i))
            if id then
                local lo, hi = 1, 1
                if GetTradeSkillNumMade then lo, hi = GetTradeSkillNumMade(i) end
                local r, ok = {}, true
                for j = 1, (GetTradeSkillNumReagents(i) or 0) do
                    local _, _, count = GetTradeSkillReagentInfo(i, j)
                    local rid = IDFromLink(GetTradeSkillReagentItemLink(i, j))
                    if rid and count then r[#r + 1] = { rid, count } else ok = false end
                end
                if ok and #r > 0 then
                    rec[id] = { n = ((lo or 1) + (hi or lo or 1)) / 2, r = r, prof = prof }
                    found = found + 1
                end
            end
        end
    end
    return found
end

local function ReadModern()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeSchematic) then return nil end
    local ok, ids = pcall(T.GetAllRecipeIDs)
    if not ok or type(ids) ~= "table" then return nil end
    local rec, found = Store(), 0
    for _, recipeID in ipairs(ids) do
        local info = T.GetRecipeInfo and T.GetRecipeInfo(recipeID)
        if not info or info.learned ~= false then
            local ok2, s = pcall(T.GetRecipeSchematic, recipeID, false)
            if ok2 and type(s) == "table" and s.outputItemID then
                local r, okR = {}, true
                for _, slot in ipairs(s.reagentSlotSchematics or {}) do
                    if slot.required ~= false then
                        local first = slot.reagents and slot.reagents[1]
                        if first and first.itemID and slot.quantityRequired then
                            r[#r + 1] = { first.itemID, slot.quantityRequired }
                        else
                            okR = false
                        end
                    end
                end
                if okR and #r > 0 then
                    rec[s.outputItemID] = { n = s.quantityMin or 1, r = r, prof = s.name or "?" }
                    found = found + 1
                end
            end
        end
    end
    return found
end

function ns.ReadTradeSkill()
    if not ns.db then return 0 end
    local found = ReadClassic()
    if not found or found == 0 then found = ReadModern() or found end
    if found and found > 0 then
        reagentSet = nil
        if ns.RequestRefresh then ns.RequestRefresh() end
    end
    return found or 0
end

---------------------------------------------------------------------------
-- Haendlerpreise (Phiolen und andere Zutaten, die es beim Haendler gibt)
---------------------------------------------------------------------------
function ns.ReadMerchant()
    if not (ns.db and GetMerchantNumItems and GetMerchantItemInfo and GetMerchantItemLink) then return end
    local _, vendor = Store()
    for i = 1, (GetMerchantNumItems() or 0) do
        local _, _, price, quantity, numAvailable = GetMerchantItemInfo(i)
        local id = IDFromLink(GetMerchantItemLink(i))
        -- nur gegen Gold (keine Marken o. Ae.) und in beliebiger Menge
        local otherCost = GetMerchantItemCostInfo and (GetMerchantItemCostInfo(i) or 0) > 0
        if id and price and price > 0 and not otherCost and (numAvailable == nil or numAvailable < 0) then
            vendor[id] = price / math.max(1, quantity or 1)
        end
    end
end

---------------------------------------------------------------------------
-- Kosten
---------------------------------------------------------------------------
-- Preis einer Zutat: Haendler oder Auktionshaus, der guenstigere
function ns.ReagentPrice(itemID)
    local _, vendor = Store()
    local v = vendor[itemID]
    local p = ns.GetPrice and ns.GetPrice(itemID)
    if v and p then return math.min(v, p) end
    return v or p
end

-- Herstellkosten je Stueck, das Rezept; nil, wenn du es nicht herstellen kannst.
-- Zweiter Wert false: mindestens eine Zutat ohne Preis (dann keine Kosten)
function ns.CraftCost(itemID)
    if not ns.db then return nil end
    local rec = ns.Recipes()[itemID]
    if not rec then return nil end
    local total = 0
    for _, r in ipairs(rec.r) do
        local p = ns.ReagentPrice(r[1])
        if not p then return nil, false, rec end
        total = total + p * r[2]
    end
    return total / math.max(1, rec.n or 1), true, rec
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "MERCHANT_SHOW", "MERCHANT_UPDATE" }) do
    pcall(ev.RegisterEvent, ev, e)
end
local queued = false
ev:SetScript("OnEvent", function(_, event)
    if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        ns.ReadMerchant()
        return
    end
    -- das Fenster fuellt sich erst nach und nach: kurz warten, mehrere Ereignisse zusammenfassen
    if queued then return end
    queued = true
    C_Timer.After(0.5, function()
        queued = false
        ns.ReadTradeSkill()
    end)
end)
