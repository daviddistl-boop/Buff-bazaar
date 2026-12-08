-- Buff Bazaar – Preise
-- Quellen (wie bei den Cheap Upgrades von OneForAll):
--   1. eigener AH-Scan (Knopf "AH scannen" bei offenem Auktionshaus: Verbrauchsgueter und Verstaerkungen)
--   2. Auctionator (oeffentliche API v1)
--   3. TradeSkillMaster (TSM_API, DBMinBuyout bzw. DBMarket)
-- "Automatisch": frischer Scan vor Auctionator vor TSM vor altem Scan.

local ADDON, ns = ...
local L = ns.L

local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local CONSUMABLE = 0
local WANTED_SUB = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [8] = true } -- 5: Essen (Buff-Essen)

local function RealmKey()
    return (GetRealmName and GetRealmName() or "?") .. "-" .. (UnitFactionGroup and UnitFactionGroup("player") or "?")
end

local function ScanDB()
    local db = BuffBazaarDB
    db.prices = db.prices or {}
    local key = RealmKey()
    db.prices[key] = db.prices[key] or { items = {}, time = 0 }
    return db.prices[key]
end
ns.ScanDB = ScanDB

---------------------------------------------------------------------------
-- Fremde Preisquellen
---------------------------------------------------------------------------
local function AuctionatorAPI()
    local a = _G.Auctionator
    local v1 = type(a) == "table" and type(a.API) == "table" and a.API.v1
    if type(v1) == "table" and type(v1.GetAuctionPriceByItemID) == "function" then return v1 end
end

local function AuctionatorPrice(itemID)
    local v1 = AuctionatorAPI()
    if not v1 then return nil end
    local ok, p = pcall(v1.GetAuctionPriceByItemID, ADDON, itemID)
    if ok and type(p) == "number" and p > 0 then return p end
end

local function TSMPrice(itemID)
    local t = _G.TSM_API
    if type(t) ~= "table" or type(t.GetCustomPriceValue) ~= "function" then return nil end
    for _, src in ipairs({ "DBMinBuyout", "DBMarket" }) do
        local ok, p = pcall(t.GetCustomPriceValue, src, "i:" .. itemID)
        if ok and type(p) == "number" and p > 0 then return p end
    end
end

function ns.PriceSources()
    return {
        scan = true,
        auctionator = AuctionatorAPI() ~= nil,
        tsm = type(_G.TSM_API) == "table" and type(_G.TSM_API.GetCustomPriceValue) == "function",
    }
end

---------------------------------------------------------------------------
-- Preis eines Gegenstands: Kupfer, Quelle ("scan"/"auctionator"/"tsm"), Alter des Scans in Sekunden
---------------------------------------------------------------------------
function ns.GetPrice(itemID)
    local mode = ns.S.priceSource or "auto"
    local scan = ScanDB()
    local e = scan.items[itemID]
    local age = e and (time() - (e.t or 0)) or nil

    if mode == "scan" then
        if e then return e.p, "scan", age end
        return nil
    elseif mode == "auctionator" then
        local p = AuctionatorPrice(itemID)
        if p then return p, "auctionator" end
        return nil
    elseif mode == "tsm" then
        local p = TSMPrice(itemID)
        if p then return p, "tsm" end
        return nil
    end

    local fresh = (ns.S.scanFreshHours or 24) * 3600
    if e and age <= fresh then return e.p, "scan", age end
    local p = AuctionatorPrice(itemID)
    if p then return p, "auctionator" end
    p = TSMPrice(itemID)
    if p then return p, "tsm" end
    if e then return e.p, "scan", age end
end

-- Alle Gegenstaende aus dem letzten Scan, die Traenke, Elixiere, Flaeschchen oder Rollen sein koennen
-- alles, was ein Scan je gefunden hat (Preise vergehen, die Gegenstaende bleiben in der Liste – den Preis
-- liefert dann Auctionator/TSM oder der naechste Scan)
function ns.ScannedItems()
    local db, out, seen = ScanDB(), {}, {}
    db.seen = type(db.seen) == "table" and db.seen or {}
    for id in pairs(db.items) do if not seen[id] then seen[id] = true out[#out + 1] = id end end
    for id in pairs(db.seen) do if not seen[id] then seen[id] = true out[#out + 1] = id end end
    return out
end

---------------------------------------------------------------------------
-- Eigener Scan
---------------------------------------------------------------------------
local scan = { running = false, found = 0 }
ns.scanState = scan

local ahOpen = false
function ns.IsAuctionHouseOpen() return ahOpen end

-- Welche Schnittstelle gilt? Manche Clients (z. B. WoW Forever) haben Teile von C_AuctionHouse,
-- zeigen aber das alte Auktionshaus – dann antwortet nur die alte Schnittstelle.
-- Massgeblich ist darum das Fenster, das wirklich offen ist.
function ns.AHMode()
    local hasModern = C_AuctionHouse and type(C_AuctionHouse.SendBrowseQuery) == "function"
    local hasLegacy = type(QueryAuctionItems) == "function" and type(GetAuctionItemInfo) == "function"
    local mf, lf = _G.AuctionHouseFrame, _G.AuctionFrame
    local function Shown(f) return f and f.IsShown and f:IsShown() end
    if hasLegacy and Shown(lf) and not Shown(mf) then return "legacy" end
    if hasModern and Shown(mf) then return "modern" end
    if hasLegacy and lf and not mf then return "legacy" end
    if hasModern then return "modern" end
    if hasLegacy then return "legacy" end
end
local function Modern() return ns.AHMode() == "modern" end
local function Legacy() return ns.AHMode() == "legacy" end
function ns.CanScan()
    if ns.buy and (ns.buy.state == "pricing" or ns.buy.state == "buying") then return false end
    return ahOpen and not scan.running and (Modern() or Legacy()) and true or false
end

local ENHANCE_CLASS = 8 -- Gegenstandsverbesserung (eigene Klasse im modernen Client)

local function Wanted(itemID)
    -- Zutaten deiner Rezepte (Kraeuter, Phiolen ...) fuer "Selbst herstellen"
    if ns.IsReagent and ns.IsReagent(itemID) then return true end
    local _, _, _, _, _, classID, subClassID = GetItemInfoInstant(itemID)
    if classID == ENHANCE_CLASS then return true end
    return classID == CONSUMABLE and (WANTED_SUB[subClassID or -1] or subClassID == 6)
end

-- Abfragen eines Scans nacheinander: Verbrauchsgueter, Gegenstandsverbesserungen und Suchwoerter fuer
-- Verstaerkungen (Wetzsteine & Co. stehen in manchen Clients unter Handwerkswaren)
local SEARCH_WORDS = {
    enUS = { "Sharpening Stone", "Weightstone", "Wizard Oil", "Mana Oil", "Armor Kit", "Shield Spike" },
    deDE = { "Wetzstein", "Gewichtsstein", "Zauberöl", "Manaöl", "Rüstungsset", "Schildstachel" },
}
local function BuildQueries()
    local q = { { classID = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or CONSUMABLE } }
    q[2] = { classID = (Enum and Enum.ItemClass and Enum.ItemClass.ItemEnhancement) or ENHANCE_CLASS }
    local words = SEARCH_WORDS[GetLocale and GetLocale() or "enUS"] or SEARCH_WORDS.enUS
    for _, w in ipairs(words) do q[#q + 1] = { text = w, loose = true } end
    -- zuletzt (lang!): Handwerkswaren (Kraeuter usw.), wenn du Rezepte kennst – Zutatenpreise fuer "Selbst herstellen"
    if ns.S.showCraft ~= false and ns.HasRecipes and ns.HasRecipes() then
        q[#q + 1] = { classID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7 }
    end
    return q
end

local function Store(results)
    local now = time()
    local db = ScanDB()
    db.seen = type(db.seen) == "table" and db.seen or {}
    for itemID, p in pairs(results) do
        scan.items[itemID] = { p = p, t = now }
        -- gesehene Traenke, Sets usw. merken (Zutaten nicht – die braucht die Liste nicht)
        if not (ns.IsReagent and ns.IsReagent(itemID)) then db.seen[itemID] = true end
    end
end

-- how: "full" (alles gelesen), "partial" (abgebrochen, aber etwas gefunden) oder "stopped"
local function Finish(how)
    if not scan.running then return end
    scan.running = false
    local db = ScanDB()
    if how == "full" and next(scan.result) then
        -- vollstaendiger Scan: was nicht mehr angeboten wird, verliert seinen Scan-Preis
        db.items = {}
        scan.items = db.items
    end
    if how ~= "stopped" and next(scan.result) then
        Store(scan.result)
        db.time = time()
        ns.Print(ns.Subst(L["Scan finished: {n} potions, elixirs and scrolls."], { n = scan.found }))
    else
        ns.Print(L["Scan stopped."])
    end
    ns.RequestRefresh()
end

local function Note(itemID, unitPrice)
    if not itemID or not unitPrice or unitPrice <= 0 then return end
    -- Suchwort-Abfragen sind gezielt: dort zaehlt jeder Treffer (auch Handwerkswaren)
    if not (scan.query and scan.query.loose) and not Wanted(itemID) then return end
    local old = scan.result[itemID]
    if not old then scan.found = scan.found + 1 end
    if not old or unitPrice < old then scan.result[itemID] = unitPrice end
end

-- Moderne Auktionshaus-Schnittstelle (C_AuctionHouse)
local modern = {}
local function ModernRead()
    local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
    if not ok or type(results) ~= "table" then return end
    for _, r in ipairs(results) do
        Note(r.itemKey and r.itemKey.itemID, r.minPrice)
    end
    ns.RequestRefresh()
end

local NextQuery

local function ModernMore()
    if not scan.running then return end
    if C_AuctionHouse.HasFullBrowseResults and C_AuctionHouse.HasFullBrowseResults() then
        -- jede Abfrage nur einmal weiterschalten, auch wenn das Ereignis mehrfach kommt
        if modern.doneStep ~= scan.step then
            modern.doneStep = scan.step
            NextQuery()
        end
        return
    end
    modern.waiting = time()
    C_Timer.After(0.5, function()
        if scan.running and C_AuctionHouse.RequestMoreBrowseResults then
            pcall(C_AuctionHouse.RequestMoreBrowseResults)
        end
    end)
end

local function ModernQuery(q)
    local sorts = {}
    if Enum and Enum.AuctionHouseSortOrder then
        sorts[1] = { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false }
    end
    local query = { searchString = q.text or "", sorts = sorts, filters = {} }
    if q.classID then query.itemClassFilters = { { classID = q.classID } } end
    modern.waiting = time()
    local ok, err = pcall(C_AuctionHouse.SendBrowseQuery, query)
    if not ok then
        ns.Print(L["The auction house did not accept the search."] .. " " .. tostring(err))
        NextQuery()
    end
end

local function ModernWatch()
    -- Sicherheitsnetz: kommt 20 Sekunden lang nichts mehr, ist der Scan fertig
    local function Watch()
        if not scan.running then return end
        if time() - (modern.waiting or 0) > 20 then Finish(scan.found > 0 and "partial" or "stopped") return end
        C_Timer.After(2, Watch)
    end
    C_Timer.After(2, Watch)
end

-- Alte Schnittstelle (QueryAuctionItems): seitenweise je Abfrage
local legacy = { page = 0 }
local legacyFrame = CreateFrame("Frame")
local function LegacyQuery()
    if not scan.running then legacyFrame:SetScript("OnUpdate", nil) return end
    if CanSendAuctionQuery and not CanSendAuctionQuery() then return end
    legacyFrame:SetScript("OnUpdate", nil)
    legacy.waiting = true
    local q = scan.query or {}
    local filter = q.classID and { { classID = q.classID } } or nil
    local ok = pcall(QueryAuctionItems, q.text or "", nil, nil, legacy.page, false, nil, false, false, filter)
    if not ok then Finish(scan.found > 0 and "partial" or "stopped") end
end

local function LegacyRead()
    if not (scan.running and legacy.waiting) then return end
    legacy.waiting = false
    local batch, total = GetNumAuctionItems("list")
    for i = 1, batch or 0 do
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", i)
        if buyout and buyout > 0 and (count or 0) > 0 then Note(itemID, math.floor(buyout / count)) end
    end
    ns.RequestRefresh()
    local pages = math.ceil((total or 0) / 50)
    legacy.page = legacy.page + 1
    if legacy.page >= pages or (batch or 0) == 0 then
        NextQuery()
    else
        legacyFrame:SetScript("OnUpdate", LegacyQuery)
    end
end

-- naechste Abfrage des Scans starten; nach der letzten ist der Scan fertig
NextQuery = function()
    if not scan.running then return end
    scan.step = (scan.step or 0) + 1
    scan.query = scan.queries[scan.step]
    if not scan.query then Finish("full") return end
    if Modern() then
        -- kurze Pause zwischen den Abfragen, das Auktionshaus drosselt sonst
        C_Timer.After(scan.step == 1 and 0 or 1, function() if scan.running then ModernQuery(scan.query) end end)
    else
        legacy.page = 0
        legacyFrame:SetScript("OnUpdate", LegacyQuery)
    end
end

function ns.StartScan()
    if scan.running then return end
    if not ahOpen then ns.Print(L["Open the auction house first."]) return end
    if not (Modern() or Legacy()) then
        ns.Print(L["This client has no auction house interface Buff Bazaar knows."])
        return
    end
    scan.running, scan.found, scan.result = true, 0, {}
    scan.queries, scan.step, scan.query = BuildQueries(), 0, nil
    modern.doneStep, modern.waiting = nil, time()
    scan.items = ScanDB().items
    ns.lastAutoScan = time()
    ns.RequestRefresh()
    if Modern() then ModernWatch() end
    NextQuery()
end

function ns.StopScan() Finish(scan.found > 0 and "partial" or "stopped") end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_ITEM_LIST_UPDATE" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_SHOW" then
        ahOpen = true
        ns.RequestRefresh()
        -- automatisch scannen, hoechstens alle 30 Minuten
        if ns.S.autoScan and time() - (ns.lastAutoScan or 0) > 1800 then
            C_Timer.After(2, function() if ahOpen then ns.StartScan() end end)
        end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ahOpen = false
        if scan.running then Finish(scan.found > 0 and "partial" or "stopped") end
        ns.RequestRefresh()
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        if scan.running and Modern() then
            ModernRead()
            ModernMore()
        end
    elseif event == "AUCTION_ITEM_LIST_UPDATE" then
        if scan.running and not Modern() then LegacyRead() end
    end
end)
