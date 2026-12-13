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
    if ns.OnRestockBuyChanged then ns.OnRestockBuyChanged() end
end

-- gekauft (fuer "Alles auffuellen": weiter zum naechsten Gegenstand)
local function Bought(itemID, n, cost)
    if ns.OnBought then ns.OnBought(itemID, n, cost) end
end

-- /bazaar debug: zeigt, was beim Kaufen passiert
local function Dbg(...)
    if not ns.debugAH then return end
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    ns.Print("|cff999999[debug] " .. table.concat(parts, " ") .. "|r")
end
ns.BuyDebug = Dbg

local function Reset(state, message)
    buy.state = state or "idle"
    buy.message = message
    buy.total, buy.unit, buy.stack, buy.auctionID, buy.index, buy.buyout, buy.kind = nil, nil, nil, nil, nil, nil, nil
    buy.serverPrice, buy.needStart, buy.starts, buy.localTotal, buy.localQty = nil, nil, nil, nil, nil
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
        local mf = _G.AuctionHouseFrame
        local modernShown = mf and mf.IsShown and mf:IsShown()
        if buy.state == "pricing" and buy.token == token and buy.kind == nil and HasLegacy() and not modernShown then
            Dbg("keine Antwort – versuche alte Schnittstelle")
            if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
            LegacyPrice({ id = buy.itemID, name = buy.name })
        end
    end)
    C_Timer.After(TIMEOUT, function()
        if buy.state == "pricing" and buy.token == token then
            if buy.kind == "commodity" and C_AuctionHouse.CancelCommoditiesPurchase then
                pcall(C_AuctionHouse.CancelCommoditiesPurchase)
            end
            Dbg("Zeitueberschreitung, kind =", buy.kind, "gesendet =", buy.sent)
            Reset("error", L["The auction house did not answer. Try again."])
        end
    end)
end

local function ThrottleReady()
    local f = C_AuctionHouse and C_AuctionHouse.IsThrottledMessageSystemReady
    if not f then return true end
    local ok, ready = pcall(f)
    return not ok or ready ~= false
end

local function SendModernSearch()
    if not ThrottleReady() then Dbg("AH noch gedrosselt, warte …") return false end
    local ok, err = pcall(C_AuctionHouse.SendSearchQuery, C_AuctionHouse.MakeItemKey(buy.itemID), PriceSorts(), true)
    Dbg("SendSearchQuery", buy.itemID, ok and "ok" or ("Fehler: " .. tostring(err)))
    buy.sent, buy.waited = ok, 0
    return ok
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
local modernFrame = CreateFrame("Frame")
local ModernPoll, OnCommodityResultsFwd, OnItemResultsFwd, TryStartFwd -- unten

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
        Dbg("Preis pruefen:", entry.name, "x" .. buy.qty, "(neue Schnittstelle)")
        buy.sent, buy.resent, buy.waited = false, false, 0
        SendModernSearch()
        ModernPoll()
    else
        Dbg("Preis pruefen:", entry.name, "x" .. buy.qty, "(alte Schnittstelle)")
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
-- Preis aus den Suchergebnissen selbst ausrechnen (guenstigste zuerst, ohne eigene Angebote)
local function LocalCommodityPrice(itemID, qty)
    local get = C_AuctionHouse.GetCommoditySearchResultInfo
    local n = C_AuctionHouse.GetNumCommoditySearchResults and C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0
    if not get or n == 0 then return nil end
    local left, total = qty, 0
    for i = 1, n do
        local ok, r = pcall(get, itemID, i)
        if ok and type(r) == "table" and r.unitPrice then
            local avail = math.max(0, (r.quantity or 0) - (r.numOwnerItems or 0))
            local take = math.min(left, avail)
            total, left = total + take * r.unitPrice, left - take
            if left == 0 then break end
        end
    end
    if left == qty then return nil end
    return total, qty - left
end

local function OnCommodityResults(itemID)
    if buy.state ~= "pricing" or itemID ~= buy.itemID or buy.kind then return end
    local n = C_AuctionHouse.GetNumCommoditySearchResults and C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 1
    Dbg("Massenware-Ergebnisse:", n)
    if n == 0 then Reset("error", L["Nobody sells this right now."]) return end
    buy.kind = "commodity"
    buy.localTotal, buy.localQty = LocalCommodityPrice(itemID, buy.qty)
    Dbg("eigene Rechnung:", buy.localTotal, "fuer", buy.localQty)
    if buy.localTotal then
        -- Preis aus den Angeboten zeigen; den Kauf bereitet erst der Klick auf "Kaufen" beim Server vor
        -- (manche Clients nehmen StartCommoditiesPurchase nur aus einem Mausklick an)
        buy.serverPrice = false
        Confirmable(buy.localTotal, buy.localTotal / buy.localQty, buy.localQty)
        buy.qty = buy.localQty
        return
    end
    buy.needStart, buy.starts, buy.priceWait = true, 0, 0
    TryStartFwd()
end

-- Kaufauftrag erst, wenn das Auktionshaus Anfragen annimmt – direkt nach der Suche ist es oft noch
-- gedrosselt und verschluckt ihn stillschweigend (dann kommt weder Preis noch Bestaetigung)
local function TryStart()
    if buy.state ~= "pricing" or buy.kind ~= "commodity" or not buy.needStart then return end
    if not ThrottleReady() then Dbg("Kaufauftrag wartet, AH gedrosselt …") return end
    buy.needStart, buy.priceWait = false, 0
    buy.starts = (buy.starts or 0) + 1
    local ok, err = pcall(C_AuctionHouse.StartCommoditiesPurchase, buy.itemID, buy.qty)
    Dbg("StartCommoditiesPurchase", buy.qty, ok and "ok" or tostring(err))
    if not ok and not buy.localTotal then Reset("error", L["The auction house did not accept the search."]) end
end
TryStartFwd = TryStart
OnCommodityResultsFwd = OnCommodityResults

local function OnCommodityPrice(unitPrice, totalPrice)
    Dbg("COMMODITY_PRICE_UPDATED", unitPrice, totalPrice)
    if buy.state ~= "pricing" or buy.kind ~= "commodity" then return end
    buy.serverPrice = true
    Confirmable(totalPrice, unitPrice, buy.qty)
end

-- Abfrage beobachten statt nur auf Ereignisse zu warten: manche Clients melden die Ergebnisse
-- nicht (oder nicht so, wie erwartet). Alle 0,2 s: noch nicht gesendet -> senden, Ergebnisse da -> auswerten,
-- Server nennt keinen Preis -> nach 2,5 s den selbst gerechneten nehmen.
ModernPoll = function()
    local acc = 0
    modernFrame:SetScript("OnUpdate", function(self, dt)
        if buy.state ~= "pricing" or buy.kind == "legacy" or buy.kind == "item" then self:SetScript("OnUpdate", nil) return end
        acc = acc + (dt or 0)
        if acc < 0.2 then return end
        local step = acc
        acc = 0
        if buy.kind == "commodity" then
            if buy.needStart then TryStartFwd() return end
            buy.priceWait = (buy.priceWait or 0) + step
            if buy.clickStarted and buy.priceWait >= 5 then
                self:SetScript("OnUpdate", nil)
                Dbg("auch nach dem Klick kein Preis vom Server")
                Reset("error", L["The auction house did not prepare the purchase. Use \"Show in auction house\" and buy there."])
                return
            end
            if not buy.clickStarted and buy.priceWait >= 2.5 then
                if (buy.starts or 0) < 3 then
                    Dbg("kein Preis vom Server – Kaufauftrag noch einmal")
                    buy.needStart = true
                    return
                end
                self:SetScript("OnUpdate", nil)
                if buy.localTotal then
                    -- nur zur Anzeige: gekauft wird erst nach einem Preis vom Server (siehe BuyConfirm)
                    Dbg("kein Preis vom Server – zeige eigene Rechnung")
                    buy.serverPrice = false
                    Confirmable(buy.localTotal, buy.localTotal / buy.localQty, buy.localQty)
                    buy.qty = buy.localQty
                end
            end
            return
        end
        buy.waited = (buy.waited or 0) + step
        if not buy.sent then SendModernSearch() return end
        local id = buy.itemID
        local n = C_AuctionHouse.GetNumCommoditySearchResults and C_AuctionHouse.GetNumCommoditySearchResults(id) or 0
        if n > 0 then OnCommodityResultsFwd(id) return end
        local key = C_AuctionHouse.MakeItemKey(id)
        local m = C_AuctionHouse.GetNumItemSearchResults and C_AuctionHouse.GetNumItemSearchResults(key) or 0
        if m > 0 then OnItemResultsFwd(key) return end
        if buy.waited > 3 and not buy.resent then
            buy.resent = true
            Dbg("keine Ergebnisse – frage noch einmal")
            SendModernSearch()
        end
    end)
end

-- Stueckzahl eines Einzelangebots. Manche Clients melden in "quantity" die Zahl gleicher Angebote statt der
-- Stueckzahl des einen. Passt der Preis nicht im Entferntesten zu so vielen Stueck (weniger als 40 % des ueblichen
-- Stueckpreises), ist es 1 Stueck.
function ns.ItemAuctionStack(quantity, buyout, expected)
    local q = math.max(1, tonumber(quantity) or 1)
    if q > 1 and expected and expected > 0 and buyout and buyout < expected * q * 0.4 then return 1 end
    return q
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
            local stack = ns.ItemAuctionStack(r.quantity, r.buyoutAmount, buy.expected)
            local per = r.buyoutAmount / stack
            if not best or per < best.per then best = { per = per, r = r, stack = stack } end
        end
    end
    if not best then Reset("error", L["Nobody sells this right now."]) return end
    buy.kind = "item"
    buy.auctionID, buy.buyout = best.r.auctionID, best.r.buyoutAmount
    Confirmable(best.r.buyoutAmount, best.per, best.stack)
end
OnItemResultsFwd = OnItemResults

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
    if buy.kind == "commodity" and buy.serverPrice == false then
        -- der Server hat den Kauf noch nicht vorbereitet: erst noch einmal anfragen, dann mit echtem Preis bestaetigen
        -- direkt hier im Klick, nicht spaeter aus einem Zeitgeber
        buy.state, buy.message = "pricing", nil
        buy.serverPrice, buy.needStart, buy.starts, buy.priceWait, buy.clickStarted = nil, false, 1, 0, true
        buy.token = (buy.token or 0) + 1
        Expire(buy.token)
        local okStart, errStart = pcall(C_AuctionHouse.StartCommoditiesPurchase, buy.itemID, buy.qty)
        Dbg("Klick: StartCommoditiesPurchase", buy.qty, okStart and "ok" or tostring(errStart))
        Changed()
        ModernPoll()
        return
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
    Dbg("Kauf abgeschickt:", buy.kind, ok and "ok" or tostring(err))
    if buy.kind == "commodity" then
        local token = buy.token
        C_Timer.After(TIMEOUT, function()
            if buy.state == "buying" and buy.token == token then
                Reset("error", L["No confirmation from the auction house. Check your mailbox before buying again."])
            end
        end)
    end
    if buy.kind ~= "commodity" then
        -- Einzelkauf meldet sich nicht in jedem Client: ohne Fehlermeldung nach kurzer Zeit als abgeschickt werten
        local token = buy.token
        C_Timer.After(3, function()
            if buy.state == "buying" and buy.token == token then
                ns.Print(ns.Subst(L["Purchase sent: {n}x {item} for {price}."], { n = buy.stack, item = buy.name, price = ns.Money(buy.total) }))
                ns.AddIncoming(buy.itemID, buy.stack)
                local id, n, cost = buy.itemID, buy.stack, buy.total
                Reset("done", L["Purchase sent – it arrives in your mailbox."])
                Bought(id, n, cost)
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
    "UI_ERROR_MESSAGE", "AUCTION_HOUSE_SHOW_ERROR", "COMMODITY_SEARCH_RESULTS_ADDED", "ITEM_SEARCH_RESULTS_ADDED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" }) do
    local okReg = pcall(ev.RegisterEvent, ev, e)
    if not okReg then ns.unknownEvents = (ns.unknownEvents or "") .. " " .. e end
end
ev:SetScript("OnEvent", function(_, event, a, b)
    if ns.debugAH and buy.state ~= "idle" then Dbg(event, type(a) == "table" and ("itemID " .. tostring(a.itemID)) or a, b) end
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "COMMODITY_SEARCH_RESULTS_ADDED" then
        OnCommodityResults(a)
    elseif event == "COMMODITY_PRICE_UPDATED" then
        OnCommodityPrice(a, b)
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
        if buy.kind == "commodity" and buy.state == "pricing" then Reset("error", L["Nobody sells this right now."]) end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        if buy.state == "buying" and buy.kind == "commodity" then
            ns.Print(ns.Subst(L["Bought {n}x {item} for {price}."], { n = buy.qty, item = buy.name, price = ns.Money(buy.total) }))
            ns.AddIncoming(buy.itemID, buy.qty)
            local id, n, cost = buy.itemID, buy.qty, buy.total
            Reset("done", L["Bought – it arrives in your mailbox."])
            Bought(id, n, cost)
            ns.RequestRefresh()
        end
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if buy.state == "buying" and buy.kind == "item" and (a == nil or a == buy.auctionID) then
            ns.Print(ns.Subst(L["Bought {n}x {item} for {price}."], { n = buy.stack, item = buy.name, price = ns.Money(buy.total) }))
            ns.AddIncoming(buy.itemID, buy.stack)
            local id, n, cost = buy.itemID, buy.stack, buy.total
            Reset("done", L["Bought – it arrives in your mailbox."])
            Bought(id, n, cost)
            ns.RequestRefresh()
        end
    elseif event == "UI_ERROR_MESSAGE" or event == "AUCTION_HOUSE_SHOW_ERROR" then
        -- Fehler des Auktionshauses waehrend unseres Kaufs (z. B. "Angebot nicht mehr vorhanden")
        if buy.state == "buying" then
            Reset("error", L["Purchase failed."] .. (type(b) == "string" and (" " .. b) or ""))
        end
    elseif event == "COMMODITY_PURCHASE_FAILED" then
        if buy.state == "buying" then Reset("error", L["Purchase failed."]) end
    elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        if buy.state == "pricing" and buy.kind == nil and not buy.sent then SendModernSearch() end
        if buy.state == "pricing" and buy.kind == "commodity" and buy.needStart then TryStartFwd() end
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
        OnItemResults(a)
    elseif event == "AUCTION_ITEM_LIST_UPDATE" then
        OnLegacyList()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if buy.state ~= "idle" then Reset("idle") end
    end
end)
