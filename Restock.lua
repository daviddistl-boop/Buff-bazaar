-- Buff Bazaar – "Alles auffuellen"
-- Fuer jede Gruppe, in der zur Ziel-Menge etwas fehlt, den Preis-Tipp (sonst das Staerkste) in der fehlenden Menge
-- kaufen. Erst eine Abfrage mit Einkaufsliste und geschaetzter Summe; dann Gegenstand fuer Gegenstand:
-- das Addon fragt den echten Preis an, ein Klick auf "Kaufen" kauft (das Auktionshaus verlangt fuer jeden Kauf
-- einen Mausklick), danach geht es von selbst zum naechsten.

local ADDON, ns = ...
local L = ns.L

local R = { active = false, list = {}, i = 0, bought = 0, spent = 0 }
ns.restock = R

local MAX_LINES = 10

local function Buyable(e) return e and e.price and e.usable and not e.noUse end

-- welcher Gegenstand einer Gruppe gekauft wird: Preis-Tipp, sonst das Staerkste.
-- Mit bevorzugter Dauer: wenn es in der Gruppe welche gibt, die mindestens so lange halten, nur unter denen
-- (Preis-Tipp oder Staerkstes, wenn sie dazugehoeren, sonst das Staerkste davon, bei Gleichstand das Guenstigste).
function ns.RestockPick(g)
    local pref = (ns.S.prefDuration or 0) * 60
    if pref > 0 then
        local long = {}
        for _, e in ipairs(g.entries or {}) do
            if Buyable(e) and e.duration and e.duration >= pref then long[#long + 1] = e end
        end
        if #long > 0 then
            for _, e in ipairs(long) do if e == g.value then return e end end
            for _, e in ipairs(long) do if e == g.best then return e end end
            table.sort(long, function(a, b)
                if a.amount ~= b.amount then return a.amount > b.amount end
                return a.price < b.price
            end)
            return long[1]
        end
    end
    if Buyable(g.value) then return g.value end
    if g.best and g.best.price then return g.best end
end
local Pick = ns.RestockPick

local function Count(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return f and (f(id, true) or 0) or 0
end

-- Einkaufsliste aus ns.BuildList(): { { e, qty, label, est }, ... }, geschaetzte Summe, Gruppen ohne Preis und
-- extra = { crafts = { { e, qty } } (selbst herstellen), vendor = { { id, name, qty, price } } (beim Haendler) }.
-- Was du guenstiger selbst herstellst, kommt als Zutaten in die Liste (was du schon hast, wird abgezogen).
function ns.RestockPlan(data)
    data = data or ns.BuildList()
    local list, total, noPrice = {}, 0, 0
    local extra = { crafts = {}, vendor = {} }
    local need, order = {}, {}
    for _, g in ipairs(data.stock or {}) do
        if g.missing and g.missing > 0 then
            local e = Pick(g)
            if e and ns.S.restockCraft ~= false and e.craftCheaper and e.recipe then
                local crafts = math.ceil(g.missing / math.max(1, e.recipe.n or 1))
                extra.crafts[#extra.crafts + 1] = { e = e, qty = g.missing }
                for _, r in ipairs(e.recipe.r) do
                    if not need[r[1]] then need[r[1]] = 0 order[#order + 1] = r[1] end
                    need[r[1]] = need[r[1]] + r[2] * crafts
                end
            elseif e then
                list[#list + 1] = { e = e, qty = g.missing, label = g.label, est = e.price * g.missing }
                total = total + e.price * g.missing
            else
                noPrice = noPrice + 1
            end
        end
    end
    -- Zutaten: Haendler, wenn er guenstiger ist (oder es im AH keinen Preis gibt), sonst Auktionshaus
    local vendorPrices = (ns.db and ns.db.vendor) or {}
    for _, id in ipairs(order) do
        local owned = Count(id)
        local qty = need[id] - owned
        if qty > 0 then
            local d = ns.ItemData(id)
            local name = d and d.name or ("#" .. id)
            local v, p = vendorPrices[id], ns.GetPrice(id)
            if v and (not p or v <= p) then
                extra.vendor[#extra.vendor + 1] = { id = id, name = name, qty = qty, price = v }
            elseif p then
                local e = { id = id, name = name, price = p, usable = true, owned = owned, incoming = 0, kind = "reagent",
                    show = "", minLevel = 0, quality = d and d.quality, icon = d and d.icon, link = d and d.link }
                list[#list + 1] = { e = e, qty = qty, label = L["Reagent"] .. ": " .. name, est = p * qty }
                total = total + p * qty
            else
                noPrice = noPrice + 1
            end
        end
    end
    return list, total, noPrice, extra
end

local function Redraw()
    if ns.OnBuyChanged then ns.OnBuyChanged() end
end

function ns.RestockText(list, total, noPrice, extra)
    local lines = { ns.Subst(L["Restock all: {n} items, about {total}."], { n = #list, total = ns.Money(total) }), " " }
    for i, it in ipairs(list) do
        if i > MAX_LINES then
            lines[#lines + 1] = "|cff999999" .. ns.Subst(L["… and {n} more"], { n = #list - MAX_LINES }) .. "|r"
            break
        end
        local line = ns.Subst("{n}x {item} |cff999999– {est}|r", { n = it.qty, item = it.e.name, est = ns.Money(it.est) })
        if it.e.craftCheaper then line = line .. "  |cff66ccff" .. L["(cheaper to craft)"] .. "|r" end
        lines[#lines + 1] = line
    end
    extra = extra or {}
    if extra.crafts and #extra.crafts > 0 then
        local names = {}
        for _, c in ipairs(extra.crafts) do names[#names + 1] = c.qty .. "x " .. c.e.name end
        lines[#lines + 1] = "|cff66ccff" .. L["Craft yourself (reagents above)"] .. ": " .. table.concat(names, ", ") .. "|r"
    end
    if extra.vendor and #extra.vendor > 0 then
        local names = {}
        for _, v in ipairs(extra.vendor) do names[#names + 1] = v.qty .. "x " .. v.name .. " (" .. ns.Money(v.price * v.qty) .. ")" end
        lines[#lines + 1] = "|cffffd100" .. L["Buy at a vendor"] .. ": " .. table.concat(names, ", ") .. "|r"
    end
    if noPrice and noPrice > 0 then
        lines[#lines + 1] = "|cff999999" .. ns.Subst(L["{n} groups without a price are left out."], { n = noPrice }) .. "|r"
    end
    if GetMoney and total > GetMoney() then
        lines[#lines + 1] = "|cffff5555" .. L["That's more gold than you have – buying stops when it runs out."] .. "|r"
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = "|cffbbbbbb" .. L["Estimated from your prices. The auction house names the real price for each item, and each purchase needs one click on \"Buy\"."] .. "|r"
    return table.concat(lines, "\n")
end

local function Current() return R.active and R.list[R.i] or nil end
ns.RestockCurrent = Current

local function Finish()
    R.active = false
    if R.bought > 0 then
        ns.Print(ns.Subst(L["Restock finished: {n} items for {total}."], { n = R.bought, total = ns.Money(R.spent) }))
    else
        ns.Print(L["Restock finished."])
    end
    Redraw()
end

local function Step()
    if not R.active then return end
    local it = Current()
    if not it then Finish() return end
    if not ns.IsAuctionHouseOpen() then R.active = false Redraw() return end
    if ns.AuctionSelect then ns.AuctionSelect(it.e, it.qty) end
    ns.BuyPrepare(it.e, it.qty)
end

function ns.RestockStart(list)
    if not list or #list == 0 then return end
    R.active, R.list, R.i, R.bought, R.spent = true, list, 1, 0, 0
    Step()
end

-- diesen Gegenstand auslassen
function ns.RestockSkip()
    if not R.active then return end
    local st = ns.buy.state
    if st == "confirm" or st == "pricing" then ns.BuyCancel() end
    R.i = R.i + 1
    Step()
end

function ns.RestockStop()
    if not R.active then return end
    R.active = false
    local st = ns.buy.state
    if st == "confirm" or st == "pricing" then ns.BuyCancel() end
    Redraw()
end

-- Abfrage zeigen; "Start" beginnt mit dem ersten Gegenstand
function ns.RestockAsk()
    if R.active then return end
    local list, total, noPrice, extra = ns.RestockPlan()
    if #list == 0 then
        if extra and #extra.vendor > 0 then ns.Print(ns.RestockText(list, total, noPrice, extra)) return end
        ns.Print(L["Nothing to restock – every group has what you want."])
        return
    end
    if not StaticPopup_Show then ns.RestockStart(list) return end
    StaticPopup_Show("BUFFBAZAAR_RESTOCK", ns.RestockText(list, total, noPrice, extra), nil, { list = list })
end

if StaticPopupDialogs then
    StaticPopupDialogs["BUFFBAZAAR_RESTOCK"] = {
        text = "%s",
        button1 = L["Start"],
        button2 = CANCEL or "Cancel",
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
        OnAccept = function(_, data) if data then ns.RestockStart(data.list) end end,
    }
end

-- gekauft: Menge abziehen, ggf. zum naechsten Gegenstand
ns.OnBought = function(itemID, n, cost)
    local it = Current()
    if not it or it.e.id ~= itemID then return end
    R.bought = R.bought + (n or 0)
    R.spent = R.spent + (cost or 0)
    it.qty = it.qty - (n or it.qty)
    if it.qty <= 0 then R.i = R.i + 1 end
    -- kurz warten: das Auktionshaus nimmt direkt nach einem Kauf oft noch keine Anfrage an
    C_Timer.After(0.5, Step)
end

-- Auktionshaus zu: aufhoeren
ns.OnRestockBuyChanged = function()
    if R.active and not ns.IsAuctionHouseOpen() then R.active = false end
end
