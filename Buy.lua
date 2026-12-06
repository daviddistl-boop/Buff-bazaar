-- Buff Bazaar – Kaufen im Auktionshaus
-- Ablauf in zwei Schritten, damit nie ohne Blick auf den echten Preis gekauft wird:
--   1. ns.BuyPrepare(entry, menge): fragt beim Auktionshaus den aktuellen Preis an
--      -> Zustand "confirm" mit Gesamtpreis vom Server
--   2. ns.BuyConfirm(): kauft genau das (muss aus einem Klick des Spielers kommen)
-- Moderne Schnittstelle: Massenwaren (Traenke sind meist welche) in beliebiger Menge,
-- Einzelangebote stapelweise. Alte Schnittstelle (QueryAuctionItems): je Klick der guenstigste Stapel.

local ADDON, ns = ...
local L = ns.L

local buy = { state = "idle" }
ns.buy = buy

local TIMEOUT = 10

local function HasModern()
    return C_AuctionHouse and type(C_AuctionHouse.SendSearchQuery) == "function"
        and type(C_AuctionHouse.MakeItemKey) == "function"
end
local function HasLegacy()
    return type(QueryAuctionItems) == "function" and type(PlaceAuctionBid) == "function"
end
-- das offene Fenster entscheidet (siehe ns.AHMode in Prices.lua)
local function Modern() return HasModern() and ns.AHMode() == "modern" end
local function Legacy() return HasLegacy() and (ns.AHMode() == "legacy" or not Modern()) end

local function Changed()
    if ns.OnBuyChanged then ns.OnBuyChanged() end
end

local function Reset(state, message)
    buy.state = state or "idle"
    buy.message = message
    buy.total, buy.unit, buy.stack, buy.auctionID, buy.index, buy.buyout, buy.kind = nil, nil, nil, nil, nil, nil, nil
    Changed()
end

-- "idle", "pricing", "confirm", "buying", "done", "error"
function ns.BuyState() return buy.state end

-- Preis deutlich (mehr als 50 %) ueber dem erwarteten? Dann kein Kauf per Klick auf die Zeile.
function ns.BuyOverpriced()
    return buy.expected and buy.unit and buy.unit > buy.expected * 1.5 or false
end

function ns.CanBuy()
    return ns.IsAuctionHouseOpen() and not ns.scanState.running and (Modern() or Legacy()) and true or false
end

local function PriceSorts()
    if Enum and Enum.AuctionHouseSortOrder then
        return { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
    end
    return {}
end

local LegacyPrice -- unten

local function Expire(token)
    -- neue Schnittstelle stumm? Dann einmal auf dem alten Weg versuchen
    C_Timer.After(4, function()
        if buy.state == "pricing" and buy.token == token and buy.kind == nil and HasLegacy() then
            if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
            LegacyPrice({ id = buy.itemID, name = buy.name })
        end
    end)
    C_Timer.After(TIMEOUT, function()
        if buy.state == "pricing" and buy.token == token then
            if buy.kind == "commodity" and C_AuctionHouse.CancelCommoditiesPurchase then
                pcall(C_AuctionHouse.CancelCommoditiesPurchase)
            end
            Reset("error", L["The auction house did not answer. Try again."])
        end
    end)
end

local function Confirmable(total, unit, stack)
    buy.total, buy.unit, buy.stack = total, unit, stack
    buy.state = "confirm"
    buy.message = nil
    if GetMoney and total > GetMoney() then
        buy.state = "error"
        buy.message = L["Not enough gold."]
    end
    Changed()
end

---------------------------------------------------------------------------
-- Schritt 1: Preis anfragen
---------------------------------------------------------------------------
local legacyFrame = CreateFrame("Frame")

function ns.BuyPrepare(entry, qty)
    if not entry then return end
    if not ns.CanBuy() then
        Reset("error", ns.scanState.running and L["Wait until the scan is finished."] or L["Open the auction house first."])
        return
    end
    if buy.state == "confirm" and buy.kind == "commodity" and C_AuctionHouse.CancelCommoditiesPurchase then
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
    end
    Reset("pricing")
    buy.itemID, buy.name, buy.qty = entry.id, entry.name, math.max(1, math.floor(tonumber(qty) or 1))
    buy.expected = entry.price
    buy.token = (buy.token or 0) + 1
    Expire(buy.token)

    if Modern() then
        local ok = pcall(C_AuctionHouse.SendSearchQuery, C_AuctionHouse.MakeItemKey(entry.id), PriceSorts(), true)
        if not ok then
            if HasLegacy() then LegacyPrice(entry) else Reset("error", L["The auction house did not accept the search."]) end
        end
    else
        LegacyPrice(entry)
    end
end

-- alte Schnittstelle: exakte Namenssuche, sobald das AH eine Anfrage annimmt
LegacyPrice = function(entry)
    buy.kind = "legacy"
    legacyFrame:SetScript("OnUpdate", function(self)
        if buy.state ~= "pricing" then self:SetScript("OnUpdate", nil) return end
        if CanSendAuctionQuery and not CanSendAuctionQuery() then return end
        self:SetScript("OnUpdate", nil)
        buy.waitingList = true
        local ok = pcall(QueryAuctionItems, entry.name, nil, nil, 0, false, nil, false, true, nil)
        if not ok then
            -- aeltere Clients kennen die letzten Parameter nicht
            ok = pcall(QueryAuctionItems, entry.name, nil, nil, nil, nil, nil, 0)
        end
        if not ok then Reset("error", L["The auction house did not accept the search."]) end
    end)
end

-- Moderne Schnittstelle: Massenware
local function OnCommodityResults(itemID)
    if buy.state ~= "pricing" or itemID ~= buy.itemID or buy.kind then return end
    local n = C_AuctionHouse.GetNumCommoditySearchResults and C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 1
    if n == 0 then Reset("error", L["Nobody sells this right now."]) return end
    buy.kind = "commodity"
    local ok = pcall(C_AuctionHouse.StartCommoditiesPurchase, itemID, buy.qty)
    if not ok then Reset("error", L["The auction house did not accept the search."]) end
end

local function OnCommodityPrice(unitPrice, totalPrice)
    if buy.state ~= "pricing" or buy.kind ~= "commodity" then return end
    Confirmable(totalPrice, unitPrice, buy.qty)
end

-- Moderne Schnittstelle: Einzelangebote (guenstigster Preis je Stueck, keine eigenen)
local function OnItemResults(itemKey)
    if buy.state ~= "pricing" or buy.kind then return end
    if type(itemKey) == "table" and itemKey.itemID and itemKey.itemID ~= buy.itemID then return end
    local key = C_AuctionHouse.MakeItemKey(buy.itemID)
    local n = C_AuctionHouse.GetNumItemSearchResults and C_AuctionHouse.GetNumItemSearchResults(key) or 0
    local best
    for i = 1, n do
        local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
        if r and r.buyoutAmount and r.buyoutAmount > 0 and not r.containsOwnerItem then
            local per = r.buyoutAmount / math.max(1, r.quantity or 1)
            if not best or per < best.per then best = { per = per, r = r } end
        end
    end
    if not best then Reset("error", L["Nobody sells this right now."]) return end
    buy.kind = "item"
    buy.auctionID, buy.buyout = best.r.auctionID, best.r.buyoutAmount
    Confirmable(best.r.buyoutAmount, best.per, best.r.quantity or 1)
end

-- Alte Schnittstelle: guenstigster Stapel je Stueck, nicht der eigene
local function OnLegacyList()
    if buy.state ~= "pricing" or buy.kind ~= "legacy" or not buy.waitingList then return end
    buy.waitingList = false
    local me = UnitName and UnitName("player")
    local batch = GetNumAuctionItems("list") or 0
    local best
    for i = 1, batch do
        local name, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, itemID = GetAuctionItemInfo("list", i)
        if itemID == buy.itemID and buyout and buyout > 0 and (count or 0) > 0 and owner ~= me then
            local per = buyout / count
            if not best or per < best.per then best = { per = per, index = i, buyout = buyout, count = count, name = name } end
        end
    end
    if not best then Reset("error", L["Nobody sells this right now."]) return end
    buy.index, buy.buyout = best.index, best.buyout
    Confirmable(best.buyout, best.per, best.count)
end

---------------------------------------------------------------------------
-- Schritt 2: kaufen (nur aus einem Klick heraus aufrufen)
---------------------------------------------------------------------------
function ns.BuyConfirm()
    if buy.state ~= "confirm" or not ns.IsAuctionHouseOpen() then return end
    local ok, err
    if buy.kind == "legacy" then
        -- Liste koennte sich geaendert haben: nur kaufen, wenn an der Stelle noch dasselbe Angebot steht
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", buy.index)
        if itemID ~= buy.itemID or buyout ~= buy.buyout or count ~= buy.stack then
            Reset("error", L["The offer changed. Check the price again."])
            return
        end
    end
    buy.state = "buying" -- vor dem Aufruf: die Bestaetigung des Servers kann sofort kommen
    if buy.kind == "commodity" then
        ok, err = pcall(C_AuctionHouse.ConfirmCommoditiesPurchase, buy.itemID, buy.qty)
    elseif buy.kind == "item" then
        ok, err = pcall(C_AuctionHouse.PlaceBid, buy.auctionID, buy.buyout)
    elseif buy.kind == "legacy" then
        ok, err = pcall(PlaceAuctionBid, "list", buy.index, buy.buyout)
    end
    if not ok then
        Reset("error", L["Purchase failed."] .. (err and (" " .. tostring(err)) or ""))
        return
    end
    if buy.state ~= "buying" then return end -- schon erledigt
    Changed()
    if buy.kind ~= "commodity" then
        -- Einzelkauf meldet sich nicht in jedem Client: ohne Fehlermeldung nach kurzer Zeit als abgeschickt werten
        local token = buy.token
        C_Timer.After(3, function()
            if buy.state == "buying" and buy.token == token then
                ns.Print(ns.Subst(L["Purchase sent: {n}x {item} for {price}."], { n = buy.stack, item = buy.name, price = ns.Money(buy.total) }))
                ns.AddIncoming(buy.itemID, buy.stack)
                Reset("done", L["Purchase sent – it arrives in your mailbox."])
                ns.RequestRefresh()
            end
        end)
    end
end

function ns.BuyCancel()
    if buy.kind == "commodity" and (buy.state == "confirm" or buy.state == "pricing") and C_AuctionHouse.CancelCommoditiesPurchase then
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
    end
    Reset("idle")
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE",
    "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "ITEM_SEARCH_RESULTS_UPDATED",
    "AUCTION_ITEM_LIST_UPDATE", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
    "UI_ERROR_MESSAGE", "AUCTION_HOUSE_SHOW_ERROR" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a, b)
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        OnCommodityResults(a)
    elseif event == "COMMODITY_PRICE_UPDATED" then
        OnCommodityPrice(a, b)
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
        if buy.kind == "commodity" and buy.state == "pricing" then Reset("error", L["Nobody sells this right now."]) end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        if buy.state == "buying" and buy.kind == "commodity" then
            ns.Print(ns.Subst(L["Bought {n}x {item} for {price}."], { n = buy.qty, item = buy.name, price = ns.Money(buy.total) }))
            ns.AddIncoming(buy.itemID, buy.qty)
            Reset("done", L["Bought – it arrives in your mailbox."])
            ns.RequestRefresh()
        end
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if buy.state == "buying" and buy.kind == "item" and (a == nil or a == buy.auctionID) then
            ns.Print(ns.Subst(L["Bought {n}x {item} for {price}."], { n = buy.stack, item = buy.name, price = ns.Money(buy.total) }))
            ns.AddIncoming(buy.itemID, buy.stack)
            Reset("done", L["Bought – it arrives in your mailbox."])
            ns.RequestRefresh()
        end
    elseif event == "UI_ERROR_MESSAGE" or event == "AUCTION_HOUSE_SHOW_ERROR" then
        -- Fehler des Auktionshauses waehrend unseres Kaufs (z. B. "Angebot nicht mehr vorhanden")
        if buy.state == "buying" then
            Reset("error", L["Purchase failed."] .. (type(b) == "string" and (" " .. b) or ""))
        end
    elseif event == "COMMODITY_PURCHASE_FAILED" then
        if buy.state == "buying" then Reset("error", L["Purchase failed."]) end
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        OnItemResults(a)
    elseif event == "AUCTION_ITEM_LIST_UPDATE" then
        OnLegacyList()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if buy.state ~= "idle" then Reset("idle") end
    end
end)
