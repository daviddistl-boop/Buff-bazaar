-- Buff Bazaar – Reiter im Auktionshaus
-- Ein eigener Reiter "Buff Bazaar" unten am Auktionshaus-Fenster. Er legt eine Seite ueber den
-- Inhalt des Auktionshauses: links die Liste, rechts der Kauf-Bereich (Menge, Preis vom Server, Kaufen).
-- Die Reiter von Blizzard werden nicht veraendert; ein Klick auf einen von ihnen blendet unsere Seite aus.

local ADDON, ns = ...
local L = ns.L

local PANE_W = 236
local ARROW = " |TInterface\\ChatFrame\\ChatFrameExpandArrow:12|t" -- Pfeil: Knopf oeffnet eine Auswahlliste
local tab, page, view, pane
local selected

---------------------------------------------------------------------------
-- Auktionshaus-Fenster und seine Reiter (modern oder alt)
---------------------------------------------------------------------------
local function Host()
    if _G.AuctionHouseFrame then return _G.AuctionHouseFrame, "modern" end
    if _G.AuctionFrame then return _G.AuctionFrame, "legacy" end
end

local function HostTabs(host, kind)
    local tabs = {}
    if kind == "modern" and type(host.Tabs) == "table" then
        for _, t in ipairs(host.Tabs) do if t ~= tab then tabs[#tabs + 1] = t end end
    else
        local i = 1
        while _G["AuctionFrameTab" .. i] do
            if _G["AuctionFrameTab" .. i] ~= tab then tabs[#tabs + 1] = _G["AuctionFrameTab" .. i] end
            i = i + 1
        end
    end
    return tabs
end

local function SetTabSelected(t, on)
    if not t then return end
    local fn = on and _G.PanelTemplates_SelectTab or _G.PanelTemplates_DeselectTab
    if fn then pcall(fn, t) end
end

---------------------------------------------------------------------------
-- Kauf-Bereich
---------------------------------------------------------------------------
local function Text(parent, template, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

local function Btn(parent, label, w)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 100, 22)
    b:SetText(label)
    return b
end

local function Qty()
    local n = tonumber(pane.qty:GetText()) or 1
    return math.max(1, math.min(1000, math.floor(n)))
end

local function DrawPane()
    if not pane then return end
    local e = selected
    local b = ns.buy
    pane.gold:SetText(L["Your gold:"] .. " " .. ns.Money(GetMoney and GetMoney() or 0))
    if pane.quick then pane.quick:SetChecked(ns.S.quickBuy and true or false) end
    if not e then
        pane.icon:SetTexture(134400)
        pane.name:SetText("|cff999999" .. L["Pick something from the list."] .. "|r")
        pane.info:SetText("")
        pane.status:SetText("")
        pane.main:Disable()
        pane.cancel:Hide()
        pane.show:Disable()
        return
    end
    local q = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[e.quality or 1]
    pane.icon:SetTexture(e.icon or 134400)
    pane.name:SetText(((q and q.hex) or "|cffffffff") .. e.name .. "|r")
    local lines = {
        ns.GroupLabel(e.kind) .. (e.show ~= "" and (" " .. e.show) or "")
            .. (e.duration and ("  |cffbbbbbb" .. ns.FormatDuration(e.duration) .. "|r") or ""),
        L["Price"] .. ": " .. (e.price and ns.Money(e.price) or "–") .. (e.isValue and "  |cff55ff66€|r" or "")
            .. (e.isBest and "  |cffffd100★|r" or ""),
    }
    if e.perHour then lines[#lines + 1] = "|cffbbbbbb" .. L["Cost per hour"] .. ": " .. ns.Money(e.perHour) .. "|r" end
    if e.craftCheaper then
        lines[#lines + 1] = "|cff66ccff" .. ns.Subst(L["Cheaper to craft yourself: {cost} ({n} less)."],
            { cost = ns.Money(e.craftCost), n = ns.Money(e.price - e.craftCost) }) .. "|r"
    end
    if e.owned > 0 then lines[#lines + 1] = "|cff88bbff" .. ns.OwnedText(e) .. "|r" end
    if e.incoming and e.incoming > 0 then
        lines[#lines + 1] = "|cffbbbbbb" .. ns.Subst(L["({n} in the mail)"], { n = e.incoming }) .. "|r"
    end
    if e.missing and e.missing > 0 then
        lines[#lines + 1] = "|cffff8040" .. ns.Subst(L["Group target: {n} still missing."], { n = e.missing }) .. "|r"
    end
    if e.applyNote then lines[#lines + 1] = (e.noUse and "|cffff8040" or "|cff55ff66") .. e.applyNote .. "|r" end
    if not e.usable then lines[#lines + 1] = "|cffff5555" .. ns.Subst(L["Usable from level {n}."], { n = e.minLevel }) .. "|r" end
    pane.info:SetText(table.concat(lines, "\n"))
    pane.show:SetEnabled(ns.IsAuctionHouseOpen())

    local active = b.itemID == e.id
    local state = active and b.state or "idle"
    pane.cancel:Hide()
    if state == "pricing" then
        pane.status:SetText(L["Asking the auction house …"])
        pane.main:SetText(L["Please wait"])
        pane.main:Disable()
    elseif state == "confirm" then
        local txt = ns.Subst(L["{n}x for {total}"], { n = b.stack, total = ns.Money(b.total) })
            .. "\n|cff999999" .. ns.Subst(L["{unit} each"], { unit = ns.Money(b.unit) }) .. "|r"
        if b.kind == "commodity" and b.serverPrice == false then
            if ns.S.confirmBuy then
                txt = txt .. "\n|cffffd100" .. L["Price added up from the offers. \"Buy\" asks the auction house for the exact total and shows it to confirm."] .. "|r"
            else
                txt = txt .. "\n|cffffd100" .. L["Price added up from the offers. \"Buy\" asks the auction house for the exact total first – then click \"Buy\" once more."] .. "|r"
            end
        end
        if b.kind ~= "commodity" and b.stack ~= b.qty then
            txt = txt .. "\n|cff999999" .. L["Sold as a stack – one stack per click."] .. "|r"
        end
        -- deutlich teurer als erwartet? (Preis aus Scan/Auctionator)
        if ns.BuyOverpriced() then
            txt = txt .. "\n|cffff5555" .. ns.Subst(L["Careful: {pct} % above the usual price!"],
                { pct = math.floor((b.unit / b.expected - 1) * 100 + 0.5) }) .. "|r"
            if ns.S.quickBuy then txt = txt .. "\n|cffff5555" .. L["Only the Buy button buys now."] .. "|r" end
        elseif ns.S.quickBuy then
            txt = txt .. "\n|cff55ff66" .. L["Click the row again to buy."] .. "|r"
        end
        pane.status:SetText(txt)
        pane.main:SetText(L["Buy"])
        pane.main:Enable()
        pane.cancel:Show()
    elseif state == "buying" then
        pane.status:SetText(L["Buying …"])
        pane.main:SetText(L["Please wait"])
        pane.main:Disable()
    else
        local msg = active and b.message or nil
        if state == "error" and msg then msg = "|cffff5555" .. msg .. "|r"
        elseif state == "done" and msg then msg = "|cff55ff66" .. msg .. "|r" end
        pane.status:SetText(msg or "")
        pane.main:SetText(L["Check price"])
        pane.main:SetEnabled(ns.CanBuy())
    end
    -- "Alles auffuellen" laeuft: Fortschritt, Ueberspringen und Stopp
    local it = ns.RestockCurrent and ns.RestockCurrent()
    if it then
        local R = ns.restock
        local head = "|cffffd100" .. ns.Subst(L["Restock all: {i} of {n} – {group}"], { i = R.i, n = #R.list, group = it.label }) .. "|r"
        pane.status:SetText(head .. "\n" .. (pane.status:GetText() or ""))
        pane.cancel:SetText(L["Skip"])
        pane.cancel:Show()
        pane.stop:Show()
    else
        pane.cancel:SetText(L["Cancel"])
        pane.stop:Hide()
    end
end
ns.OnBuyChanged = DrawPane

local SetMode, BuildStock

---------------------------------------------------------------------------
-- Sicherheitsabfrage vor dem Kauf: Menge, Gesamtpreis, und was danach im Vorrat fehlt
---------------------------------------------------------------------------
if StaticPopupDialogs then
    StaticPopupDialogs["BUFFBAZAAR_CONFIRM_BUY"] = {
        text = "%s",
        button1 = L["Buy"],
        button2 = CANCEL or "Cancel",
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
        -- der Klick auf "Kaufen" ist die Maus-Aktion, die das Auktionshaus fuer einen Kauf verlangt
        OnAccept = function(_, data)
            local b = ns.buy
            if data and b.state == "confirm" and b.token == data.token and b.itemID == data.itemID then
                ns.BuyConfirm()
            end
        end,
    }
end

function ns.BuyConfirmText(b, e)
    local lines = {
        ns.Subst(L["Buy {n}x {item} for {total}?"], { n = b.stack, item = b.name or (e and e.name) or "?", total = ns.Money(b.total) }),
        "|cff999999" .. ns.Subst(L["{unit} each"], { unit = ns.Money(b.unit) }) .. "|r",
    }
    if e and e.missing and e.missing > 0 then
        local after = e.missing - (b.stack or 0)
        if after <= 0 then
            lines[#lines + 1] = "|cff55ff66" .. L["Your stock is full after that."] .. "|r"
        else
            lines[#lines + 1] = "|cffff8040" .. ns.Subst(L["After that, {n} are still missing."], { n = after }) .. "|r"
        end
    end
    if ns.BuyOverpriced() then
        lines[#lines + 1] = "|cffff5555" .. ns.Subst(L["Careful: {pct} % above the usual price!"],
            { pct = math.floor((b.unit / b.expected - 1) * 100 + 0.5) }) .. "|r"
    end
    return table.concat(lines, "\n")
end

-- Kaufen: Fenster mit dem genauen Preis, "Kaufen" darin kauft (wenn "Vor dem Kauf nachfragen" an ist)
local pendingAsk -- Gegenstand, fuer den nach dem genauen Preis gleich das Fenster kommen soll

local function ShowAsk(b)
    StaticPopup_Show("BUFFBAZAAR_CONFIRM_BUY", ns.BuyConfirmText(b, selected), nil, { token = b.token, itemID = b.itemID })
end

local function BuyAsk()
    local b = ns.buy
    if b.state ~= "confirm" then return end
    if not ns.S.confirmBuy or not StaticPopup_Show then ns.BuyConfirm() return end
    -- Massenware ohne genauen Preis: dieser Klick fragt ihn beim Auktionshaus an (muss aus einem Klick kommen);
    -- sobald er da ist, erscheint das Fenster von selbst – kein zweiter Klick auf "Kaufen" noetig
    if b.kind == "commodity" and b.serverPrice == false then
        pendingAsk = b.itemID
        ns.BuyConfirm()
        return
    end
    ShowAsk(b)
end

-- nach jeder Aenderung des Kaufs: genauer Preis da -> Fenster zeigen
local function CheckPendingAsk()
    local b = ns.buy
    if not pendingAsk or b.itemID ~= pendingAsk then return end
    if b.state == "confirm" and b.serverPrice then
        pendingAsk = nil
        ShowAsk(b)
    elseif b.state ~= "pricing" then
        pendingAsk = nil
    end
end
ns.OnBuyChanged = function()
    DrawPane()
    CheckPendingAsk()
end

---------------------------------------------------------------------------
-- Vorrat: Mindestmenge je Gruppe
---------------------------------------------------------------------------
local STOCK_ROW = 22

local function TargetBox(parent)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(36, 18)
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(3)
    eb:SetJustifyH("CENTER")
    local function Save(self)
        -- unveraendert (z. B. nur hineingeklickt): nichts speichern, damit ein Standard-Ziel Standard bleibt
        if self.kind and self:GetText() ~= self.shownText then ns.SetTarget(self.kind, self:GetText()) end
    end
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEscapePressed", function(self) self.kind = nil self:ClearFocus() ns.RequestRefresh() end)
    eb:SetScript("OnEditFocusLost", Save)
    eb:SetScript("OnTabPressed", function(self) self:ClearFocus() end)
    return eb
end

local function StockRow(parent, i)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(STOCK_ROW)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * STOCK_ROW)
    r:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    -- Tooltip: Vorschlag der Gruppe und was er deinem Charakter bringt
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        local g = self.group
        if not g then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(g.label)
        local e = g.value or g.best
        if e then GameTooltip:AddDoubleLine(L["Suggestion"], e.name, 1, .82, 0, 1, 1, 1) end
        if ns.AddStatGain then ns.AddStatGain(GameTooltip, g.kind, e) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    r.box = TargetBox(r)
    r.box:SetPoint("RIGHT", -4, 0)
    r.own = Text(r, "GameFontHighlightSmall", "RIGHT")
    r.own:SetWidth(46)
    r.own:SetPoint("RIGHT", r.box, "LEFT", -8, 0)
    r.name = Text(r, "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 4, 0)
    r.name:SetPoint("RIGHT", r.own, "LEFT", -4, 0)
    r.name:SetWordWrap(false)
    return r
end

BuildStock = function(pane)
    local st = CreateFrame("Frame", nil, pane)
    st:SetPoint("TOPLEFT", 0, -30)
    st:SetPoint("BOTTOMRIGHT", 0, 30)
    pane.stockArea = st

    st.help = Text(st, "GameFontHighlightSmall")
    st.help:SetPoint("TOPLEFT", 10, -4)
    st.help:SetPoint("RIGHT", -8, 0)
    st.help:SetSpacing(2)
    st.help:SetText(L["How many do you want of each group? Full groups are hidden in the list until something is missing again. Grey = one full stack (standard), empty = back to standard, 0 = no target."])

    -- Drei Auswahllisten untereinander: bevorzugte Dauer, Mindestdauer, Schwerpunkt (Klick oeffnet die Liste)
    local X = 112
    local function Choice(anchor, label, width, values, get, set, tip)
        local fs = Text(st, "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, anchor == st.help and -12 or -14)
        fs:SetText(label)
        local b = Btn(st, "", width)
        b:SetHeight(20)
        b:SetPoint("LEFT", st, "LEFT", X, 0)
        b:SetPoint("TOP", fs, "TOP", 0, 5)
        local row = { values = values, get = get, set = function(v) set(v) ns.SettingsChanged() end }
        b:SetScript("OnClick", function(self) if ns.ShowChoiceMenu then ns.ShowChoiceMenu(self, row) end end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(label)
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        b.row = row
        return b, fs
    end
    local MIN_VALUES = {}
    for _, m in ipairs({ 0, 1, 5, 10, 30, 60, 120 }) do
        MIN_VALUES[#MIN_VALUES + 1] = { m, m > 0 and ns.FormatDuration(m * 60) or L["Off"] }
    end
    local pl
    st.pref, pl = Choice(st.help, L["Preferred duration"], 90, ns.PREF_DURATION_VALUES(),
        function() return ns.S.prefDuration or 0 end, function(v) ns.S.prefDuration = tonumber(v) or 0 end,
        L["When restocking and there is a choice, buy items that last at least this long."])
    local dl
    st.dur, dl = Choice(pl, L["Minimum duration"], 90, MIN_VALUES,
        function() return ns.S.minDuration or 0 end, function(v) ns.S.minDuration = tonumber(v) or 0 end,
        L["Hide items that last shorter. Instant potions (healing, mana) and buff food are always shown."])
    local fl
    st.focus, fl = Choice(dl, L["Main effect"], 112, ns.FocusValues(),
        function() return ns.Focus() or "" end, function(v) ns.SetFocus(v) end,
        L["Per character. With a main effect, only matching armor kits, weapon oils/stones and buff food are restocked and shown in the buff bar. Elixirs and scrolls stay as they are."])

    local cw = PANE_W - 34 -- Breite der Zeilen (Platz fuer die Scrollleiste)
    local sf = CreateFrame("ScrollFrame", nil, st, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", fl, "BOTTOMLEFT", -4, -22)
    sf:SetPoint("BOTTOMRIGHT", -26, 30)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(cw, 10)

    -- Alles auffuellen: kauft fuer jede Gruppe, was zur Ziel-Menge fehlt (mit Abfrage vorher)
    st.fill = Btn(st, L["Restock all"], PANE_W - 16)
    st.fill:SetPoint("BOTTOMLEFT", 8, 4)
    st.fill:SetScript("OnClick", function() ns.RestockAsk() end)
    st.fill:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L["Restock all"])
        GameTooltip:AddLine(L["Buys what's missing in every group – the best value (€) in the missing amount. Shows the list and the total first."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    st.fill:SetScript("OnLeave", GameTooltip_Hide)

    -- Spaltenkoepfe ueber "hast" und dem Eingabefeld
    local hOwn = Text(st, "GameFontDisableSmall", "RIGHT")
    hOwn:SetPoint("BOTTOMRIGHT", sf, "TOPLEFT", cw - 48, 3)
    hOwn:SetText(L["have"])
    local hT = Text(st, "GameFontDisableSmall", "CENTER")
    hT:SetPoint("BOTTOM", sf, "TOPLEFT", cw - 22, 3)
    hT:SetText(L["want"])
    local hName = Text(st, "GameFontDisableSmall")
    hName:SetPoint("BOTTOMLEFT", sf, "TOPLEFT", 4, 3)
    hName:SetText(L["Group"])
    sf:SetScrollChild(content)
    st.content, st.rows = content, {}
end

local function DrawStock(data)
    local st = pane and pane.stockArea
    if not st or not data or not data.stock then return end
    local md = ns.S.minDuration or 0
    st.dur:SetText((md > 0 and ns.FormatDuration(md * 60) or L["Off"]) .. ARROW)
    local focus = ns.Focus()
    st.focus:SetText((focus and ns.GroupLabel(focus) or L["Everything"]) .. ARROW)
    local pd = ns.S.prefDuration or 0
    st.pref:SetText((pd > 0 and ns.FormatDuration(pd * 60) or L["Any"]) .. ARROW)
    local plan, total = ns.RestockPlan(data)
    if #plan > 0 then
        st.fill:SetText(L["Restock all"] .. " (" .. ns.Money(total) .. ")")
    else
        st.fill:SetText(L["Restock all"])
    end
    st.fill:SetEnabled(#plan > 0 and ns.CanBuy() and not (ns.restock and ns.restock.active))
    local n = 0
    for _, g in ipairs(data.stock) do
        n = n + 1
        local r = st.rows[n] or StockRow(st.content, n)
        st.rows[n] = r
        r:Show()
        if n % 2 == 0 then r.bg:SetColorTexture(1, 1, 1, 0.03) else r.bg:SetColorTexture(0, 0, 0, 0) end
        local color = "|cffffffff"
        if g.missing and g.missing > 0 then color = "|cffff8040"
        elseif g.missing == 0 then color = "|cff55ff66" end
        r.name:SetText(color .. g.label .. "|r")
        r.own:SetText(g.target and (color .. g.owned .. "/" .. g.target .. "|r") or tostring(g.owned))
        r.box.kind = g.kind
        r.group = g
        -- nicht ueberschreiben, waehrend jemand tippt
        if not (r.box.HasFocus and r.box:HasFocus()) then
            r.box.shownText = g.target and tostring(g.target) or ""
            r.box:SetText(r.box.shownText)
            -- Standard-Ziel (voller Stapel) grau, selbst gesetztes weiss
            if g.targetDefault then r.box:SetTextColor(0.6, 0.6, 0.6) else r.box:SetTextColor(1, 1, 1) end
        end
    end
    for i = n + 1, #st.rows do st.rows[i]:Hide() st.rows[i].box.kind = nil end
    st.content:SetHeight(math.max(10, n * STOCK_ROW))
end

local function SetModeImpl(mode)
    pane.mode = mode
    local stock = mode == "stock"
    if stock then pane.buyArea:Hide() pane.stockArea:Show() else pane.stockArea:Hide() pane.buyArea:Show() end
    pane.buyTab:SetEnabled(stock)
    pane.stockTab:SetEnabled(not stock)
    DrawPane()
    if stock and view then ns.RequestRefresh() end
end
SetMode = SetModeImpl

local function BuildPane(parent)
    pane = CreateFrame("Frame", nil, parent)
    pane:SetPoint("TOPRIGHT", -6, -28)
    pane:SetPoint("BOTTOMRIGHT", -6, 6)
    pane:SetWidth(PANE_W)
    local bg = pane:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.04)

    -- zwei kleine Reiter: Kaufen / Vorrat
    pane.buyTab = Btn(pane, L["Buy"], (PANE_W - 22) / 2)
    pane.buyTab:SetPoint("TOPLEFT", 8, -6)
    pane.buyTab:SetScript("OnClick", function() SetMode("buy") end)
    pane.stockTab = Btn(pane, L["Stock"], (PANE_W - 22) / 2)
    pane.stockTab:SetPoint("LEFT", pane.buyTab, "RIGHT", 6, 0)
    pane.stockTab:SetScript("OnClick", function() SetMode("stock") end)

    local buy = CreateFrame("Frame", nil, pane)
    buy:SetPoint("TOPLEFT", 0, -30)
    buy:SetPoint("BOTTOMRIGHT", 0, 30)
    pane.buyArea = buy
    BuildStock(pane)

    pane.icon = buy:CreateTexture(nil, "ARTWORK")
    pane.icon:SetSize(36, 36)
    pane.icon:SetPoint("TOPLEFT", 10, -12)
    pane.name = Text(buy, "GameFontNormal")
    pane.name:SetPoint("TOPLEFT", pane.icon, "TOPRIGHT", 8, 0)
    pane.name:SetPoint("RIGHT", -8, 0)
    pane.name:SetWordWrap(true)

    pane.info = Text(buy)
    pane.info:SetPoint("TOPLEFT", pane.icon, "BOTTOMLEFT", 0, -10)
    pane.info:SetPoint("RIGHT", -8, 0)
    pane.info:SetSpacing(3)

    local ql = Text(buy, "GameFontNormalSmall")
    ql:SetPoint("TOPLEFT", pane.info, "BOTTOMLEFT", 0, -16)
    ql:SetText(L["Quantity"])
    pane.qty = CreateFrame("EditBox", nil, buy, "InputBoxTemplate")
    pane.qty:SetSize(50, 20)
    pane.qty:SetPoint("LEFT", ql, "RIGHT", 12, 0)
    pane.qty:SetAutoFocus(false)
    pane.qty:SetNumeric(true)
    pane.qty:SetMaxLetters(4)
    pane.qty:SetText("1")
    pane.qty:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    pane.qty:SetScript("OnTextChanged", function(_, user)
        -- andere Menge: ein schon angefragter Preis gilt nicht mehr
        if user and ns.buy.state == "confirm" then ns.BuyCancel() end
    end)
    local function Step(d)
        pane.qty:SetText(tostring(math.max(1, Qty() + d)))
        if ns.buy.state == "confirm" then ns.BuyCancel() end
    end
    local minus = Btn(buy, "-", 22)
    minus:SetPoint("LEFT", pane.qty, "RIGHT", 4, 0)
    minus:SetScript("OnClick", function() Step(-1) end)
    local plus = Btn(buy, "+", 22)
    plus:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    plus:SetScript("OnClick", function() Step(1) end)
    local five = Btn(buy, "5", 26)
    five:SetPoint("LEFT", plus, "RIGHT", 2, 0)
    five:SetScript("OnClick", function() pane.qty:SetText("5") if ns.buy.state == "confirm" then ns.BuyCancel() end end)

    pane.main = Btn(buy, L["Check price"], PANE_W - 20)
    pane.main:SetPoint("TOPLEFT", ql, "BOTTOMLEFT", 0, -16)
    pane.main:SetScript("OnClick", function()
        if ns.buy.state == "confirm" and ns.buy.itemID == (selected and selected.id) then
            BuyAsk()
        elseif selected then
            ns.BuyPrepare(selected, Qty())
        end
    end)

    pane.status = Text(buy)
    pane.status:SetPoint("TOPLEFT", pane.main, "BOTTOMLEFT", 0, -10)
    pane.status:SetPoint("RIGHT", -8, 0)
    pane.status:SetSpacing(3)

    pane.cancel = Btn(buy, L["Cancel"], 100)
    pane.cancel:SetPoint("TOPLEFT", pane.status, "BOTTOMLEFT", 0, -10)
    pane.cancel:SetScript("OnClick", function()
        if ns.restock and ns.restock.active then ns.RestockSkip() else ns.BuyCancel() end
    end)
    pane.stop = Btn(buy, L["Stop"], 80)
    pane.stop:SetPoint("LEFT", pane.cancel, "RIGHT", 6, 0)
    pane.stop:SetScript("OnClick", function() ns.RestockStop() end)
    pane.stop:Hide()

    pane.show = Btn(buy, L["Show in auction house"], PANE_W - 20)
    pane.show:SetPoint("BOTTOMLEFT", 10, 4)
    pane.show:SetScript("OnClick", function()
        if not selected then return end
        local e = selected
        ns.ShowAuctionTab(false)
        -- erster Reiter = Kaufen / Durchsuchen
        local host, kind = Host()
        local first = host and HostTabs(host, kind)[1]
        if first and first.Click then first:Click() end
        C_Timer.After(0.1, function() if ns.SearchAH then ns.SearchAH(e) end end)
    end)

    -- Kauf per Klick direkt hier umschaltbar
    local qb = CreateFrame("CheckButton", nil, buy, "UICheckButtonTemplate")
    qb:SetSize(22, 22)
    qb:SetPoint("BOTTOMLEFT", 6, 30)
    qb.label = Text(buy)
    qb.label:SetPoint("LEFT", qb, "RIGHT", 2, 0)
    qb.label:SetText(L["Buy by clicking"])
    qb:SetScript("OnClick", function(self)
        ns.S.quickBuy = self:GetChecked() and true or false
        DrawPane()
    end)
    qb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:AddLine(L["Buy by clicking"])
        GameTooltip:AddLine(L["Click a row: check the price. Click it again: buy."], 1, 1, 1, true)
        GameTooltip:AddLine(L["Not when the price is more than 50 % above the usual price – then only the Buy button buys."], 1, .5, .3, true)
        GameTooltip:Show()
    end)
    qb:SetScript("OnLeave", GameTooltip_Hide)
    pane.quick = qb

    pane.gold = Text(pane)
    pane.gold:SetPoint("BOTTOMLEFT", 10, 12)
    SetMode(pane.mode or "stock")
end

---------------------------------------------------------------------------
-- Seite und Reiter
---------------------------------------------------------------------------
function ns.ShowAuctionTab(on)
    if not page then return end
    local host, kind = Host()
    if on then
        page:Show()
        for _, t in ipairs(HostTabs(host, kind)) do SetTabSelected(t, false) end
        SetTabSelected(tab, true)
        ns.RequestRefresh()
    else
        page:Hide()
        SetTabSelected(tab, false)
    end
end

local function CreateTab(host, kind)
    local tabs = HostTabs(host, kind)
    local last = tabs[#tabs]
    if not last then return end
    -- Vorlage der vorhandenen Reiter, sonst allgemeine Reiter-Vorlagen
    for _, template in ipairs({ "AuctionHouseFrameDisplayModeTabTemplate", "AuctionHouseFrameTabTemplate",
        "PanelTabButtonTemplate", "AuctionTabTemplate", "CharacterFrameTabButtonTemplate" }) do
        local ok, t = pcall(CreateFrame, "Button", "BuffBazaarAHTab", host, template)
        if ok and t then tab = t break end
    end
    if not tab then return end
    -- gleicher Abstand wie zwischen den ersten beiden Reitern
    local x, y = -15, 0
    if tabs[2] and tabs[2].GetPoint then
        local _, rel, _, px, py = tabs[2]:GetPoint(1)
        if rel == tabs[1] and px then x, y = px, py or 0 end
    end
    tab:ClearAllPoints()
    tab:SetPoint("LEFT", last, "RIGHT", x, y)
    tab:SetText("Buff Bazaar")
    if _G.PanelTemplates_TabResize then pcall(_G.PanelTemplates_TabResize, tab, 0) end
    -- Vorlagen von Blizzard bringen eigene Klick-Skripte mit (Anzeigemodus wechseln) – die ersetzen wir
    tab:SetScript("OnClick", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
        ns.ShowAuctionTab(true)
    end)
    SetTabSelected(tab, false)
    tab:Show()
    for _, t in ipairs(tabs) do
        if t.HookScript then
            t:HookScript("OnClick", function() ns.ShowAuctionTab(false) end)
            t:HookScript("OnMouseDown", function() ns.ShowAuctionTab(false) end)
        end
    end
    -- Zusaetzlich auf jeden Reiterwechsel des Auktionshauses hoeren (nicht jeder Client meldet Klicks
    -- auf seine Reiter ueber OnClick): Blizzard ruft dabei immer eine dieser Funktionen auf
    local function Away() if page and page:IsShown() then ns.ShowAuctionTab(false) end end
    if hooksecurefunc then
        pcall(hooksecurefunc, "PanelTemplates_SetTab", function(frame) if frame == host then Away() end end)
        if _G.AuctionFrameTab_OnClick then pcall(hooksecurefunc, "AuctionFrameTab_OnClick", Away) end
        if type(host.SetDisplayMode) == "function" then pcall(hooksecurefunc, host, "SetDisplayMode", Away) end
        if type(host.TabSystem) == "table" and type(host.TabSystem.SetTab) == "function" then
            pcall(hooksecurefunc, host.TabSystem, "SetTab", Away)
        end
    end
end

local function CreatePage(host, kind)
    page = CreateFrame("Frame", "BuffBazaarAHPage", host)
    if kind == "modern" then
        page:SetPoint("TOPLEFT", 4, -26)
        page:SetPoint("BOTTOMRIGHT", -4, 4)
    else
        page:SetPoint("TOPLEFT", 18, -44)
        page:SetPoint("BOTTOMRIGHT", -8, 14)
    end
    page:SetFrameLevel((host:GetFrameLevel() or 1) + 40)
    page:EnableMouse(true)
    local bg = page:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.045, 0.045, 0.06, 0.98)
    page:Hide()

    -- Schliessen-Knopf: zurueck zur Seite des Auktionshauses, die vorher offen war
    local close = CreateFrame("Button", nil, page, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", page, "TOPRIGHT", 2, 2)
    close:SetFrameLevel((page:GetFrameLevel() or 1) + 10)
    close:SetScript("OnClick", function() ns.ShowAuctionTab(false) end)

    local listFrame = CreateFrame("Frame", nil, page)
    listFrame:SetPoint("TOPLEFT", 0, 0)
    listFrame:SetPoint("BOTTOMRIGHT", -(PANE_W + 10), 0)
    BuildPane(page)
    view = ns.BuildView(listFrame, {
        titleX = kind == "modern" and 62 or 12, -- Platz fuer das Portrait oben links
        onSelect = function(e)
            -- Kauf per Klick: zweiter Klick auf dieselbe Zeile kauft (der Klick ist die noetige Maus-Aktion)
            local again = ns.S.quickBuy and ns.buy.state == "confirm" and ns.buy.itemID == e.id
            if again and not ns.BuyOverpriced() then
                selected = e
                BuyAsk()
                if pane.mode ~= "buy" then SetMode("buy") else DrawPane() end
                return
            end
            -- anderer Gegenstand gewaehlt, waehrend "Alles auffuellen" laeuft: das beenden
            local cur = ns.RestockCurrent and ns.RestockCurrent()
            if cur and cur.e.id ~= e.id then ns.RestockStop() end
            if ns.buy.state == "confirm" and ns.buy.itemID ~= e.id then ns.BuyCancel() end
            selected = e
            -- Menge: was in der Gruppe zur Mindestmenge fehlt (gekaufte Ware in der Post zaehlt schon mit), sonst 1
            if pane and pane.qty then
                pane.qty:SetText(tostring((e.missing and e.missing > 0) and e.missing or 1))
            end
            if pane.mode ~= "buy" then SetMode("buy") else DrawPane() end
            -- Kauf per Klick: erster Klick fragt gleich den Preis an
            if ns.S.quickBuy and not again and ns.buy.state ~= "pricing" and ns.buy.state ~= "buying" and ns.CanBuy() then
                ns.BuyPrepare(e, Qty())
            end
        end,
        onDraw = function(e, data)
            if e then selected = e end
            DrawStock(data)
            DrawPane()
        end,
    })
    host:HookScript("OnHide", function() ns.ShowAuctionTab(false) end)
end

-- von "Alles auffuellen": Gegenstand und Menge rechts im Kauf-Bereich zeigen
function ns.AuctionSelect(e, qty)
    selected = e
    if pane and pane.qty then pane.qty:SetText(tostring(qty or 1)) end
    if view then view.selected = e.id ns.DrawView(view) end
    if pane then
        if pane.mode ~= "buy" then SetMode("buy") else DrawPane() end
    end
end

function ns.SetupAuctionTab()
    if tab or not ns.S or not ns.S.ahTab then return end
    local host, kind = Host()
    if not host then return end
    CreateTab(host, kind)
    if tab then CreatePage(host, kind) end
end

-- Reiter an/aus aus den Einstellungen (an: beim naechsten Oeffnen des AH, falls er noch nicht existiert)
function ns.UpdateAuctionTab()
    if not tab then
        if ns.IsAuctionHouseOpen() then ns.SetupAuctionTab() end
        return
    end
    tab:SetShown(ns.S.ahTab and true or false)
    if not ns.S.ahTab then ns.ShowAuctionTab(false) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:RegisterEvent("PLAYER_MONEY")
ev:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_SHOW" then
        ns.SetupAuctionTab()
        if tab and ns.S.ahOpenTab then ns.ShowAuctionTab(true) end
    elseif event == "PLAYER_MONEY" then
        if page and page:IsShown() then DrawPane() end
    end
end)

-- fuer die Tests
function ns.AuctionPane() return pane, view end
