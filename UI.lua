-- Buff Bazaar – Liste
-- Wird in das eigene Fenster gebaut (/bazaar, Minimap-Knopf) und, wenn OneForAll installiert ist, zusaetzlich in
-- dessen Plugin-Seite (Plugin.lua).
-- Aufbau: Kopfzeile (Status, Knoepfe) | Spaltenkoepfe | einklappbare Gruppen je Wirkung wie bei den Cheap Upgrades.

local ADDON, ns = ...
local L = ns.L

local ROW_H = 22
local HEAD_H = 58
local EMPTY_ICON = 134400

local COL = { per = 70, price = 84, eff = 64, dur = 54, lvl = 30, own = 30 } -- rechte Spalten (Breite)

---------------------------------------------------------------------------
-- Geld
---------------------------------------------------------------------------
function ns.Money(copper)
    copper = math.floor((copper or 0) + 0.5)
    local fn = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
    if fn then return fn(copper) end
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then return string.format("%dg %ds", g, s) end
    if s > 0 then return string.format("%ds %dc", s, c) end
    return c .. "c"
end

-- Preis je Punkt: bei grossen Wirkungen (Heiltraenke ...) je 100 Punkte, sonst je Punkt
local function PerText(e)
    if not e.perPoint then return "" end
    if e.amount >= 200 then return ns.Money(e.perPoint * 100) .. "|cff888888/100|r" end
    return ns.Money(e.perPoint)
end

-- Kosten je Stunde (nur bei Wirkungen mit Dauer)
local function HourText(e)
    if not e.perHour then return "" end
    return ns.Money(e.perHour)
end

-- rechte Spalte: je Punkt, oder bei Sortierung "je Stunde" die Kosten je Stunde
local function LastColText(e)
    if ns.S.sortMode == "hour" then return HourText(e) end
    return PerText(e)
end

-- Hammer-Symbol: selbst herstellen ist guenstiger
local CRAFT_ICON = "|TInterface\\Icons\\Trade_BlackSmithing:12|t"

-- Tooltip-Zeilen zum Selbst-Herstellen (Kosten, Ersparnis, Zutaten)
function ns.AddCraftLines(tt, e)
    if not e.recipe then return end
    tt:AddLine(" ")
    if e.craftCost then
        local line = L["Craft yourself"] .. ": " .. ns.Money(e.craftCost)
        if e.price then
            local diff = e.price - e.craftCost
            if diff > 0 then
                line = line .. "  |cff55ff66" .. ns.Subst(L["{n} cheaper"], { n = ns.Money(diff) }) .. "|r"
            elseif diff < 0 then
                line = line .. "  |cffff8040" .. ns.Subst(L["{n} more expensive"], { n = ns.Money(-diff) }) .. "|r"
            end
        end
        tt:AddLine(line, .4, .8, 1)
    else
        tt:AddLine(L["Craft yourself: some reagents have no price yet – scan the auction house."], .6, .6, .6, true)
    end
    for _, r in ipairs(e.recipe.r) do
        local d = ns.ItemData(r[1])
        local p = ns.ReagentPrice(r[1])
        tt:AddDoubleLine("  " .. r[2] .. "x " .. (d and d.name or ("#" .. r[1])), p and ns.Money(p * r[2]) or "–", .8, .8, .8, .8, .8, .8)
    end
    if (e.recipe.n or 1) > 1 then
        tt:AddLine("  " .. ns.Subst(L["makes {n} per craft"], { n = e.recipe.n }), .6, .6, .6)
    end
end

local function Age(sec)
    if not sec then return "" end
    if sec < 3600 then return ns.Subst(L["{n} min"], { n = math.max(1, math.floor(sec / 60)) }) end
    if sec < 172800 then return ns.Subst(L["{n} h"], { n = math.floor(sec / 3600) }) end
    return ns.Subst(L["{n} days"], { n = math.floor(sec / 86400) })
end

-- "Du hast 4 (1 in den Taschen, 3 auf der Bank)."
function ns.OwnedText(e)
    local bank = (e.owned or 0) - (e.ownedBags or 0)
    if bank > 0 then
        return ns.Subst(L["You have {n} ({bags} in bags, {bank} in the bank)."], { n = e.owned, bags = e.ownedBags or 0, bank = bank })
    end
    return ns.Subst(L["You have {n} in your bags."], { n = e.owned })
end

local SOURCE_LABEL = { scan = L["own scan"], auctionator = "Auctionator", tsm = "TSM" }

---------------------------------------------------------------------------
-- Bausteine
---------------------------------------------------------------------------
local function Text(parent, template, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function Button(parent, label, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 110, 22)
    b:SetText(label)
    return b
end

local function Check(parent, label, get, set, tip)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(22, 22)
    local t = c.text or c.Text
    if type(t) ~= "table" then t = Text(c, "GameFontHighlightSmall") end
    t:ClearAllPoints()
    t:SetPoint("LEFT", c, "RIGHT", 1, 0)
    t:SetText(label)
    c.label = t
    c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) ns.SettingsChanged() end)
    c.Sync = function(self) self:SetChecked(get() and true or false) end
    if tip then
        c:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(label)
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", GameTooltip_Hide)
    end
    return c
end

---------------------------------------------------------------------------
-- Auktionshaus-Suche nach einem Gegenstand (wenn offen)
---------------------------------------------------------------------------
local function SearchAH(e)
    if not ns.IsAuctionHouseOpen() then return false end
    local ah = _G.AuctionHouseFrame
    if ah and ah.SearchBar and ah.SearchBar.SearchBox then
        return pcall(function()
            if ah.SetDisplayMode and AuctionHouseFrameDisplayMode then
                ah:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
            end
            ah.SearchBar.SearchBox:SetText(e.name)
            ah.SearchBar:StartSearch()
        end)
    end
    if _G.BrowseName and _G.AuctionFrameBrowse_Search then
        return pcall(function()
            if _G.AuctionFrameTab1 and _G.AuctionFrameTab1.Click then _G.AuctionFrameTab1:Click() end
            _G.BrowseName:SetText(e.name)
            _G.AuctionFrameBrowse_Search()
        end)
    end
    return false
end

ns.SearchAH = SearchAH

---------------------------------------------------------------------------
-- Zeilen
---------------------------------------------------------------------------
local function RowTooltip(row)
    local e = row.entry
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if e.link then GameTooltip:SetHyperlink(e.link) else GameTooltip:SetItemByID(e.id) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L["Effect"], ns.GroupLabel(e.kind) .. (e.show ~= "" and (" " .. e.show) or ""), 1, .82, 0, 1, 1, 1)
    if e.duration then GameTooltip:AddDoubleLine(L["Duration"], ns.FormatDuration(e.duration), 1, .82, 0, 1, 1, 1) end
    if e.price then
        local src = SOURCE_LABEL[e.src] or e.src
        if e.src == "scan" and e.age then src = src .. " (" .. Age(e.age) .. ")" end
        GameTooltip:AddDoubleLine(L["Price"], ns.Money(e.price), 1, .82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine(L["Source"], src, 1, .82, 0, 1, 1, 1)
        if e.perPoint then GameTooltip:AddDoubleLine(L["Price per point"], PerText(e), 1, .82, 0, 1, 1, 1) end
        if e.perHour then GameTooltip:AddDoubleLine(L["Cost per hour"], HourText(e), 1, .82, 0, 1, 1, 1) end
    else
        GameTooltip:AddLine(L["No price yet – scan the auction house."], .6, .6, .6)
    end
    ns.AddCraftLines(GameTooltip, e)
    if ns.AddStatGain and e.usable and not e.noUse then
        GameTooltip:AddLine(" ")
        ns.AddStatGain(GameTooltip, e.kind, e)
    end
    if e.isBest then GameTooltip:AddLine(L["Best effect you can use right now."], 1, .82, 0) end
    if e.isValue then GameTooltip:AddLine(L["Best value: lowest price per point among the strong ones."], .3, 1, .4, true) end
    if not e.usable then GameTooltip:AddLine(ns.Subst(L["Usable from level {n}."], { n = e.minLevel }), 1, .3, .3) end
    if e.owned > 0 then GameTooltip:AddLine(ns.OwnedText(e), .6, .8, 1) end
    if e.applyNote then
        if e.noUse then GameTooltip:AddLine(e.applyNote, 1, .5, .3, true) else GameTooltip:AddLine(e.applyNote, .3, 1, .4, true) end
    end
    local hint = L["Shift-click: link in chat"]
    if row.view and row.view.opts.onSelect then
        hint = ns.S.quickBuy and L["Click: check price – click again: buy"] or L["Click: select to buy"]
    elseif ns.IsAuctionHouseOpen() then hint = L["Click: search in the auction house"] end
    GameTooltip:AddLine(hint, .5, .5, .5)
    GameTooltip:Show()
end

local function CreateRow(content, v)
    local r = CreateFrame("Button", nil, content)
    r.view = v
    r:SetHeight(ROW_H)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.07)

    r.toggle = Text(r, "GameFontNormal")
    r.toggle:SetPoint("LEFT", 4, 0)
    r.toggle:SetWidth(14)

    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 20, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    r.per = Text(r, nil, "RIGHT")
    r.per:SetPoint("RIGHT", -6, 0)
    r.per:SetWidth(COL.per)
    r.price = Text(r, nil, "RIGHT")
    r.price:SetPoint("RIGHT", r.per, "LEFT", -4, 0)
    r.price:SetWidth(COL.price)
    r.eff = Text(r, nil, "RIGHT")
    r.eff:SetPoint("RIGHT", r.price, "LEFT", -4, 0)
    r.eff:SetWidth(COL.eff)
    r.dur = Text(r, nil, "RIGHT")
    r.dur:SetPoint("RIGHT", r.eff, "LEFT", -4, 0)
    r.dur:SetWidth(COL.dur)
    r.lvl = Text(r, nil, "RIGHT")
    r.lvl:SetPoint("RIGHT", r.dur, "LEFT", -4, 0)
    r.lvl:SetWidth(COL.lvl)
    r.own = Text(r, nil, "RIGHT")
    r.own:SetPoint("RIGHT", r.lvl, "LEFT", -4, 0)
    r.own:SetWidth(COL.own)

    r.name = Text(r, "GameFontHighlight")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", r.own, "LEFT", -6, 0)

    r:SetScript("OnEnter", function(self)
        if self.entry then RowTooltip(self) elseif self.group then ns.GroupTooltip(self) end
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    r:SetScript("OnClick", function(self, button)
        if self.group then
            if button == "RightButton" then ns.AskTarget(self.group) return end
            ns.db.collapsed[self.group.kind] = not ns.db.collapsed[self.group.kind] or nil
            ns.Redraw()
            return
        end
        local e = self.entry
        if not e then return end
        if IsModifiedClick and IsModifiedClick("CHATLINK") and e.link then
            if ChatEdit_InsertLink then ChatEdit_InsertLink(e.link) end
            return
        end
        if IsModifiedClick and IsModifiedClick("DRESSUP") then return end
        if button ~= "LeftButton" then return end
        if v and v.opts.onSelect then
            -- im AH-Reiter: Zeile auswaehlen, gekauft wird rechts im Kauf-Bereich
            v.selected = e.id
            v.opts.onSelect(e)
            ns.DrawView(v)
        else
            SearchAH(e)
        end
    end)
    return r
end

local function QualityColor(q)
    local c = (ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1])
    if c and c.hex then return c.hex end
    return "|cffffffff"
end

local function FillGroupRow(r, g, collapsed)
    r.group, r.entry = g, nil
    r.bg:SetColorTexture(0.25, 0.18, 0.40, 0.45)
    r.toggle:SetText(collapsed and "+" or "–")
    r.toggle:Show()
    local icon = g.best and g.best.icon or (g.entries[1] and g.entries[1].icon) or EMPTY_ICON
    r.icon:SetTexture(icon)
    local label = "|cffffd100" .. g.label .. "|r |cff999999(" .. #g.entries .. ")|r"
    if g.target then
        if (g.missing or 0) > 0 then
            label = label .. "  |cff88bbff" .. g.owned .. "/" .. g.target .. "|r |cffff8040"
                .. ns.Subst(L["{n} missing"], { n = g.missing }) .. "|r"
        else
            label = label .. "  |cff55ff66" .. ns.Subst(L["full ({n}/{t})"], { n = g.owned, t = g.target }) .. "|r"
        end
    elseif g.owned and g.owned > 0 then
        label = label .. "  |cff88bbff" .. ns.Subst(L["you have {n}"], { n = g.owned }) .. "|r"
    end
    if g.incoming then label = label .. " |cffbbbbbb" .. ns.Subst(L["({n} in the mail)"], { n = g.incoming }) .. "|r" end
    if collapsed and g.best then
        label = label .. "  |cffaaaaaa" .. L["best:"] .. "|r " .. QualityColor(g.best.quality) .. g.best.name .. "|r"
    end
    r.name:SetText(label)
    r.own:SetText("")
    r.lvl:SetText("")
    r.dur:SetText("")
    r.eff:SetText("")
    if g.value and g.value.perPoint then
        r.price:SetText("|cff55ff66" .. L["value:"] .. "|r")
        r.per:SetText(PerText(g.value))
    else
        r.price:SetText("")
        r.per:SetText("")
    end
end

-- Hinweiszeile unter der Gruppe (was ist schon angebracht?)
local function FillInfoRow(r, text, prefix)
    r.group, r.entry = nil, nil
    r.bg:SetColorTexture(0.25, 0.18, 0.40, 0.18)
    r.toggle:SetText("")
    r.icon:SetTexture(nil)
    r.name:SetText((prefix or ("|cffbbbbbb" .. L["Applied:"] .. "|r ")) .. text)
    r.own:SetText("")
    r.lvl:SetText("")
    r.dur:SetText("")
    r.eff:SetText("")
    r.price:SetText("")
    r.per:SetText("")
end

function ns.GroupTooltip(row)
    local g = row.group
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(g.label)
    if g.owned and g.owned > 0 and g.ownedBest then
        GameTooltip:AddLine(ns.Subst(L["You have {n} of these; the strongest is {item}."],
            { n = g.owned, item = g.ownedBest.name }), .6, .8, 1, true)
    end
    if g.best then GameTooltip:AddDoubleLine(L["best"], g.best.name, 1, .82, 0, 1, 1, 1) end
    if g.value then GameTooltip:AddDoubleLine(L["best value"], g.value.name, .3, 1, .4, 1, 1, 1) end
    for _, line in ipairs(g.note or {}) do GameTooltip:AddLine(line, 1, 1, 1, true) end
    -- was der Vorschlag deinem Charakter bringt (Staerke, Beweglichkeit ...)
    if ns.AddStatGain then ns.AddStatGain(GameTooltip, g.kind, g.value or g.best) end
    if g.target then
        GameTooltip:AddLine(ns.Subst(L["Target: {t} – you have {n}."], { t = g.target, n = g.owned }), .6, .8, 1)
    end
    if g.incoming then
        GameTooltip:AddLine(ns.Subst(L["{n} bought, still in the mail – already counted."], { n = g.incoming }), .7, .7, .7, true)
    end
    GameTooltip:AddLine(L["Click: fold / unfold"], .5, .5, .5)
    GameTooltip:AddLine(L["Right-click: how many you want to have"], .5, .5, .5)
    GameTooltip:Show()
end

local function FillItemRow(r, e, odd, selected)
    r.group, r.entry = nil, e
    if selected then
        r.bg:SetColorTexture(1, 0.82, 0, 0.18)
    else
        r.bg:SetColorTexture(1, 1, 1, odd and 0.025 or 0)
    end
    r.toggle:SetText("")
    r.icon:SetTexture(e.icon or EMPTY_ICON)
    local badge = ""
    if e.isBest then badge = badge .. " |cffffd100★|r" end
    if e.isValue then badge = badge .. " |cff55ff66€|r" end
    if e.craftCheaper then badge = badge .. " " .. CRAFT_ICON end
    local typ = ns.TYPE_LABEL[e.type] or e.type
    local name = QualityColor(e.quality) .. e.name .. "|r" .. badge .. "  |cff808080" .. typ .. "|r"
    if not e.usable then name = "|cff999999" .. e.name .. "|r  |cff808080" .. typ .. "|r" end
    if e.noUse then name = "|cff999999" .. e.name .. "|r  |cffff8040" .. L["no gain"] .. "|r" end
    r.name:SetText(name)
    r.own:SetText(e.owned > 0 and ("|cff88bbff" .. e.owned .. "|r") or "")
    r.lvl:SetText(e.usable and ("|cff999999" .. e.minLevel .. "|r") or ("|cffff5555" .. e.minLevel .. "|r"))
    r.eff:SetText(e.show ~= "" and e.show or "–")
    r.dur:SetText("|cffbbbbbb" .. ns.FormatDuration(e.duration) .. "|r")
    r.price:SetText(e.price and ns.Money(e.price) or "|cff666666–|r")
    r.per:SetText(LastColText(e))
end

---------------------------------------------------------------------------
-- Ansicht in einen beliebigen Rahmen bauen
---------------------------------------------------------------------------
local views = {}

local function StatusText()
    local src = ns.PriceSources()
    local parts = {}
    local mode = ns.S.priceSource
    if mode == "auto" then
        local have = {}
        local scanDB = ns.ScanDB()
        if next(scanDB.items) then
            have[#have + 1] = L["own scan"] .. " (" .. Age(time() - (scanDB.time or 0)) .. ")"
        end
        if src.auctionator then have[#have + 1] = "Auctionator" end
        if src.tsm then have[#have + 1] = "TSM" end
        parts[1] = L["Prices:"] .. " " .. (#have > 0 and table.concat(have, ", ") or ("|cffff5555" .. L["none yet – scan the auction house"] .. "|r"))
    else
        parts[1] = L["Prices:"] .. " " .. (SOURCE_LABEL[mode] or mode)
        if mode ~= "scan" and not src[mode] then parts[1] = parts[1] .. " |cffff5555(" .. L["not installed"] .. ")|r" end
    end
    local _, class = UnitClass("player")
    local cname = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class or ""
    parts[2] = ns.S.showAll and L["all effects"] or ns.Subst(L["useful for {class}"], { class = cname })
    if (ns.S.minDuration or 0) > 0 then
        parts[3] = ns.Subst(L["at least {d}"], { d = ns.FormatDuration(ns.S.minDuration * 60) })
    end
    return table.concat(parts, "  ·  ")
end

-- opts (optional): onSelect(entry) – Klick waehlt eine Zeile aus statt im AH zu suchen (AH-Reiter);
--                  onDraw(entry or nil) – nach jedem Zeichnen mit der ausgewaehlten Zeile (frische Preise)
function ns.BuildView(parent, opts)
    local v = { parent = parent, rows = {}, opts = opts or {} }

    v.title = Text(parent, "GameFontNormalLarge")
    v.title:SetPoint("TOPLEFT", (v.opts.titleX or 12), -10)
    v.title:SetText(L["Buffs & enhancements"])

    v.status = Text(parent, "GameFontHighlightSmall")
    v.status:SetPoint("TOPLEFT", v.title, "BOTTOMLEFT", 0, -4)
    v.status:SetPoint("RIGHT", parent, "RIGHT", -250, 0)

    -- Einstellungen (Zahnrad) ganz rechts, daneben "AH scannen"
    v.settings = Button(parent, "", 26)
    v.settings:SetPoint("TOPRIGHT", -10, -8)
    local gear = v.settings:CreateTexture(nil, "OVERLAY")
    gear:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    gear:SetSize(14, 14)
    gear:SetPoint("CENTER")
    v.settings:SetScript("OnClick", function() ns.OpenSettings() end)
    v.settings:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine(L["Settings"])
        GameTooltip:Show()
    end)
    v.settings:SetScript("OnLeave", GameTooltip_Hide)

    v.scan = Button(parent, L["Scan AH"], 104)
    v.scan:SetPoint("RIGHT", v.settings, "LEFT", -4, 0)
    v.scan:SetScript("OnClick", function()
        if ns.scanState.running then ns.StopScan() else ns.StartScan() end
    end)
    v.scan:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine(L["Scan AH"])
        GameTooltip:AddLine(L["Reads the lowest price of every potion, elixir, flask and scroll on the auction house. The auction house must be open."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    v.scan:SetScript("OnLeave", GameTooltip_Hide)

    v.sort = Button(parent, "", 120)
    v.sort:SetPoint("RIGHT", v.scan, "LEFT", -6, 0)
    v.sort:SetScript("OnClick", function()
        -- staerkste -> Preis je Punkt -> Kosten je Stunde -> staerkste
        local nextMode = { best = "value", value = "hour", hour = "best" }
        ns.S.sortMode = nextMode[ns.S.sortMode] or "best"
        ns.SettingsChanged()
    end)

    v.all = Check(parent, L["Show all"], function() return ns.S.showAll end, function(x) ns.S.showAll = x end,
        L["Also show effects that do nothing for your class (e.g. Intellect for a warrior)."])
    v.all:SetPoint("TOPRIGHT", v.scan, "BOTTOMRIGHT", -60, -4)
    v.restock = Check(parent, L["Only restock"], function() return ns.S.restockOnly end, function(x) ns.S.restockOnly = x end,
        L["Only groups where you have less than you want. Right-click a group to set how many you want."])
    v.restock:SetPoint("RIGHT", v.all, "LEFT", -96, 0)
    v.strong = Check(parent, L["Strongest only"], function() return ns.S.strongestOnly end, function(x) ns.S.strongestOnly = x end,
        L["Per group only the strongest items you can use – no level 5 scrolls at level 30. Weaker ones that last longer stay, so do items you own."])
    v.strong:SetPoint("RIGHT", v.restock, "LEFT", -96, 0)

    -- Spaltenkoepfe
    local head = CreateFrame("Frame", nil, parent)
    head:SetPoint("TOPLEFT", 8, -HEAD_H)
    head:SetPoint("TOPRIGHT", -30, -HEAD_H)
    head:SetHeight(16)
    local function H(text, width, anchor, rel)
        local fs = Text(head, "GameFontDisableSmall", "RIGHT")
        fs:SetWidth(width)
        fs:SetPoint("RIGHT", anchor, rel, rel == "RIGHT" and -6 or -4, 0)
        fs:SetText(text)
        return fs
    end
    local hPer = H(L["per point"], COL.per, head, "RIGHT")
    v.hPer = hPer
    local hPrice = H(L["Price"], COL.price, hPer, "LEFT")
    local hEff = H(L["Effect"], COL.eff, hPrice, "LEFT")
    local hDur = H(L["Duration"], COL.dur, hEff, "LEFT")
    local hLvl = H(L["Lvl"], COL.lvl, hDur, "LEFT")
    H(L["Own"], COL.own, hLvl, "LEFT")
    local hName = Text(head, "GameFontDisableSmall")
    hName:SetPoint("LEFT", 44, 0)
    hName:SetText(L["Item"])
    -- Legende als Tooltip, damit sie die Spalten nicht ueberdeckt
    head:EnableMouse(true)
    head:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("|cffffd100★|r " .. L["best"], 1, 1, 1)
        GameTooltip:AddLine("|cff55ff66€|r " .. L["best value"], 1, 1, 1)
        GameTooltip:Show()
    end)
    head:SetScript("OnLeave", GameTooltip_Hide)

    -- Liste
    local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 8, -(HEAD_H + 18))
    sf:SetPoint("BOTTOMRIGHT", -30, 8)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(10, 10)
    sf:SetScrollChild(content)
    sf:SetScript("OnSizeChanged", function(self, w) content:SetWidth(w) end)
    v.sf, v.content = sf, content

    v.empty = Text(content, "GameFontDisable", "CENTER")
    v.empty:SetPoint("TOP", sf, "TOP", 0, -40)
    v.empty:SetWidth(380)
    v.empty:SetWordWrap(true)

    parent:HookScript("OnShow", function() ns.RequestRefresh() end)
    views[#views + 1] = v
    ns.DrawView(v)
    return v
end

function ns.DrawView(v)
    if not v.parent:IsVisible() then return end
    v.status:SetText(StatusText())
    local sortLabel = { value = L["Sort: value"], hour = L["Sort: per hour"] }
    v.sort:SetText(sortLabel[ns.S.sortMode] or L["Sort: strongest"])
    v.hPer:SetText(ns.S.sortMode == "hour" and L["per hour"] or L["per point"])
    v.all:Sync()
    v.restock:Sync()
    v.strong:Sync()
    if ns.scanState.running then
        v.scan:SetText(ns.Subst(L["Stop ({n})"], { n = ns.scanState.found }))
        v.scan:Enable()
    else
        v.scan:SetText(L["Scan AH"])
        if ns.CanScan() then v.scan:Enable() else v.scan:Disable() end
    end

    local data = ns.BuildList()
    if data.hidden > 0 then
        v.status:SetText(v.status:GetText() .. "  ·  |cff55ff66" .. ns.Subst(L["{n} stocked up (hidden)"], { n = data.hidden }) .. "|r")
    end
    local width = v.sf:GetWidth()
    if width and width > 0 then v.content:SetWidth(width) end
    local y, n, odd = 0, 0, false
    local function NextRow()
        n = n + 1
        local r = v.rows[n] or CreateRow(v.content, v)
        v.rows[n] = r
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        r:SetPoint("RIGHT", v.content, "RIGHT", 0, 0)
        r:Show()
        y = y + ROW_H
        return r
    end
    for _, g in ipairs(data.groups) do
        local collapsed = ns.db.collapsed[g.kind] and true or false
        FillGroupRow(NextRow(), g, collapsed)
        if not collapsed and g.note and #g.note > 0 then
            FillInfoRow(NextRow(), table.concat(g.note, "   ·   "))
        end
        if not collapsed then
            odd = false
            for _, e in ipairs(g.entries) do
                odd = not odd
                FillItemRow(NextRow(), e, odd, v.selected == e.id)
            end
        end
        y = y + 4
    end
    -- ausgeblendete volle Gruppen am Ende kurz nennen
    if data.hidden > 0 and #data.groups > 0 then
        local names = {}
        for _, g in ipairs(data.stock) do
            if g.missing == 0 then names[#names + 1] = g.label .. " " .. g.owned .. "/" .. g.target end
        end
        FillInfoRow(NextRow(), table.concat(names, ", "), "|cff55ff66" .. L["Stocked up:"] .. "|r ")
    end
    for i = n + 1, #v.rows do v.rows[i]:Hide() end
    if v.opts.onDraw then
        local sel
        for _, g in ipairs(data.groups) do
            for _, e in ipairs(g.entries) do if e.id == v.selected then sel = e end end
        end
        v.opts.onDraw(sel, data)
    end
    v.content:SetHeight(math.max(y, 10))

    if #data.groups == 0 then
        local msg
        if data.pending > 0 then
            msg = L["Loading item data …"]
        elseif not next(ns.ScanDB().items) and not ns.PriceSources().auctionator and not ns.PriceSources().tsm then
            msg = L["No prices yet. Open the auction house and press \"Scan AH\" – or install Auctionator or TSM."]
        else
            msg = L["Nothing to show with the current filters."]
            if data.hidden > 0 then
                msg = L["All stocked up! A group comes back as soon as something is missing. Change the amounts under \"Stock\" in the auction house tab."]
            elseif ns.S.restockOnly and ns.HasTargets() then
                msg = L["All stocked up! Right-click a group (with \"Only restock\" off) to set how many you want."]
            elseif ns.S.restockOnly then
                msg = L["No targets yet. Turn \"Only restock\" off and right-click a group to set how many you want."]
            end
        end
        v.empty:SetText(msg)
        v.empty:Show()
    else
        v.empty:Hide()
    end
    if data.pending > 0 then
        -- Gegenstandsdaten kommen noch: gleich noch einmal
        C_Timer.After(1, function() if v.parent:IsVisible() then ns.RequestRefresh() end end)
    end
end

function ns.Redraw()
    for _, v in ipairs(views) do ns.DrawView(v) end
end

function ns.IsShown()
    for _, v in ipairs(views) do
        if v.parent:IsVisible() then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Ziel-Menge abfragen (Rechtsklick auf eine Gruppe)
---------------------------------------------------------------------------
local function PopupEditBox(self) return self.editBox or self.EditBox end

-- nur einen Eintrag in Blizzards Tabelle schreiben, die Tabelle selbst nie neu zuweisen:
-- "StaticPopupDialogs = ..." verunreinigt (Taint) sie, dann blockiert das Spiel u. a. das Benutzen aus den Taschen
if StaticPopupDialogs then
    StaticPopupDialogs["BUFFBAZAAR_TARGET"] = {
        text = "%s",
        button1 = OKAY or "OK",
        button2 = CANCEL or "Cancel",
        hasEditBox = true,
        maxLetters = 4,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
        OnShow = function(self, data)
            local eb = PopupEditBox(self)
            if eb then
                eb:SetNumeric(true)
                eb:SetText(data and data.target and tostring(data.target) or "")
                eb:HighlightText()
                eb:SetFocus()
            end
        end,
        OnAccept = function(self, data)
            local eb = PopupEditBox(self)
            if eb and data then ns.SetTarget(data.kind, eb:GetText()) end
        end,
        EditBoxOnEnterPressed = function(self, data)
            local parent = self:GetParent()
            if data then ns.SetTarget(data.kind, self:GetText()) end
            parent:Hide()
        end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    }
end

function ns.AskTarget(g)
    if not StaticPopup_Show then return end
    local text = ns.Subst(L["How many \"{group}\" do you want to have? (0 = no target, empty = one full stack)"], { group = g.label })
    StaticPopup_Show("BUFFBAZAAR_TARGET", text, nil, { kind = g.kind, target = g.target })
end

---------------------------------------------------------------------------
-- Eigenes Fenster
---------------------------------------------------------------------------
local standalone
function ns.OpenStandalone()
    if not standalone then
        local f = CreateFrame("Frame", "BuffBazaarFrame", UIParent, "BasicFrameTemplateWithInset")
        f:SetSize(760, 500)
        f:SetPoint("CENTER")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetFrameStrata("HIGH")
        if type(f.TitleText) == "table" then f.TitleText:SetText("Buff Bazaar " .. ns.VERSION) end
        tinsert(UISpecialFrames, "BuffBazaarFrame")
        -- Zahnrad: Einstellungen
        local gear = CreateFrame("Button", nil, f)
        gear:SetSize(16, 16)
        gear:SetPoint("TOPRIGHT", -28, -4)
        gear:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
        gear:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        gear:SetScript("OnClick", function() f:Hide() ns.OpenSettings() end)
        gear:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L["Settings"])
            GameTooltip:Show()
        end)
        gear:SetScript("OnLeave", GameTooltip_Hide)
        local inner = CreateFrame("Frame", nil, f)
        inner:SetPoint("TOPLEFT", 4, -24)
        inner:SetPoint("BOTTOMRIGHT", -4, 4)
        standalone = f
        f:Show()
        ns.BuildView(inner)
        return
    end
    standalone:SetShown(not standalone:IsShown())
end

function ns.Open()
    ns.OpenStandalone()
end
