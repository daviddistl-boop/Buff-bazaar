-- Buff Bazaar – Reiter im Auktionshaus
-- Ein eigener Reiter "Buff Bazaar" unten am Auktionshaus-Fenster. Er legt eine Seite ueber den
-- Inhalt des Auktionshauses: links die Liste, rechts der Kauf-Bereich (Menge, Preis vom Server, Kaufen).
-- Die Reiter von Blizzard werden nicht veraendert; ein Klick auf einen von ihnen blendet unsere Seite aus.

local ADDON, ns = ...
local L = ns.L

local PANE_W = 236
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
    if e.owned > 0 then lines[#lines + 1] = "|cff88bbff" .. ns.OwnedText(e) .. "|r" end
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
        if b.kind ~= "commodity" and b.stack ~= b.qty then
            txt = txt .. "\n|cff999999" .. L["Sold as a stack – one stack per click."] .. "|r"
        end
        -- deutlich teurer als erwartet? (Preis aus Scan/Auctionator)
        if b.expected and b.unit > b.expected * 1.5 then
            txt = txt .. "\n|cffff5555" .. ns.Subst(L["Careful: {pct} % above the usual price!"],
                { pct = math.floor((b.unit / b.expected - 1) * 100 + 0.5) }) .. "|r"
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
end
ns.OnBuyChanged = DrawPane

local function BuildPane(parent)
    pane = CreateFrame("Frame", nil, parent)
    pane:SetPoint("TOPRIGHT", -6, -28)
    pane:SetPoint("BOTTOMRIGHT", -6, 6)
    pane:SetWidth(PANE_W)
    local bg = pane:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.04)

    pane.icon = pane:CreateTexture(nil, "ARTWORK")
    pane.icon:SetSize(36, 36)
    pane.icon:SetPoint("TOPLEFT", 10, -12)
    pane.name = Text(pane, "GameFontNormal")
    pane.name:SetPoint("TOPLEFT", pane.icon, "TOPRIGHT", 8, 0)
    pane.name:SetPoint("RIGHT", -8, 0)
    pane.name:SetWordWrap(true)

    pane.info = Text(pane)
    pane.info:SetPoint("TOPLEFT", pane.icon, "BOTTOMLEFT", 0, -10)
    pane.info:SetPoint("RIGHT", -8, 0)
    pane.info:SetSpacing(3)

    local ql = Text(pane, "GameFontNormalSmall")
    ql:SetPoint("TOPLEFT", pane.info, "BOTTOMLEFT", 0, -16)
    ql:SetText(L["Quantity"])
    pane.qty = CreateFrame("EditBox", nil, pane, "InputBoxTemplate")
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
    local minus = Btn(pane, "-", 22)
    minus:SetPoint("LEFT", pane.qty, "RIGHT", 4, 0)
    minus:SetScript("OnClick", function() Step(-1) end)
    local plus = Btn(pane, "+", 22)
    plus:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    plus:SetScript("OnClick", function() Step(1) end)
    local five = Btn(pane, "5", 26)
    five:SetPoint("LEFT", plus, "RIGHT", 2, 0)
    five:SetScript("OnClick", function() pane.qty:SetText("5") if ns.buy.state == "confirm" then ns.BuyCancel() end end)

    pane.main = Btn(pane, L["Check price"], PANE_W - 20)
    pane.main:SetPoint("TOPLEFT", ql, "BOTTOMLEFT", 0, -16)
    pane.main:SetScript("OnClick", function()
        if ns.buy.state == "confirm" and ns.buy.itemID == (selected and selected.id) then
            ns.BuyConfirm()
        elseif selected then
            ns.BuyPrepare(selected, Qty())
        end
    end)

    pane.status = Text(pane)
    pane.status:SetPoint("TOPLEFT", pane.main, "BOTTOMLEFT", 0, -10)
    pane.status:SetPoint("RIGHT", -8, 0)
    pane.status:SetSpacing(3)

    pane.cancel = Btn(pane, L["Cancel"], 100)
    pane.cancel:SetPoint("TOPLEFT", pane.status, "BOTTOMLEFT", 0, -10)
    pane.cancel:SetScript("OnClick", function() ns.BuyCancel() end)

    pane.show = Btn(pane, L["Show in auction house"], PANE_W - 20)
    pane.show:SetPoint("BOTTOMLEFT", 10, 34)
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

    pane.gold = Text(pane)
    pane.gold:SetPoint("BOTTOMLEFT", 10, 12)
    DrawPane()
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
        onSelect = function(e)
            if ns.buy.state == "confirm" and ns.buy.itemID ~= e.id then ns.BuyCancel() end
            selected = e
            -- fehlt in der Gruppe noch etwas zur Ziel-Menge, gleich diese Menge vorschlagen
            if e.missing and e.missing > 0 and pane and pane.qty then pane.qty:SetText(tostring(e.missing)) end
            DrawPane()
        end,
        onDraw = function(e)
            if e then selected = e end
            DrawPane()
        end,
    })
    host:HookScript("OnHide", function() ns.ShowAuctionTab(false) end)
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
