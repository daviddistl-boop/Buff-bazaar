-- Buff Bazaar – Einstellungen
-- ns.SettingsRows() beschreibt alle Einstellungen als Liste von Zeilen (heading, text, toggle, button, dropdown,
-- slider). Daraus baut diese Datei die eigene Seite unter Optionen → AddOns → Buff Bazaar; Plugin.lua gibt
-- dieselbe Liste an OneForAll weiter, wenn es installiert ist.

local ADDON, ns = ...
local L = ns.L

function ns.SettingsRows()
    local S = function() return ns.S end
    local function toggle(label, desc, key, tooltip, extra)
        local row = {
            type = "toggle", label = label, desc = desc, tooltip = tooltip,
            get = function() return S()[key] and true or false end,
            set = function(value) S()[key] = value and true or false ns.SettingsChanged() end,
        }
        if extra then for k, v in pairs(extra) do row[k] = v end end
        return row
    end
    local function barRow(label, key)
        return {
            type = "toggle", label = label, indent = true,
            enabled = function() return S().bar.enabled end,
            get = function() return S().bar.rows[key] ~= false end,
            set = function(value) S().bar.rows[key] = value and true or false ns.SettingsChanged() end,
        }
    end
    local function typeToggle(label, key)
        return {
            type = "toggle", label = label, indent = true,
            get = function() return S().types[key] ~= false end,
            set = function(value) S().types[key] = value and true or false ns.SettingsChanged() end,
        }
    end
    return {
        { type = "heading", text = L["General"] },
        {
            type = "toggle", label = L["Minimap button"],
            desc = L["Click: open the list. Right-click: scan the auction house (when open), otherwise these settings."],
            get = function() return not S().minimap.hide end,
            set = function(value) S().minimap.hide = not value ns.SettingsChanged() end,
        },
        {
            type = "button", label = L["Open the list"], text = L["Open"],
            onClick = function() ns.Open() end,
        },
        { type = "heading", text = L["Your character"] },
        {
            type = "dropdown", label = L["Main effect"],
            desc = L["Armor kits, weapon oils/stones and food: only one at a time – only this effect gets a target."],
            tooltip = L["Per character. With a main effect, only matching armor kits, weapon oils/stones and buff food are restocked and shown in the buff bar. Elixirs and scrolls stay as they are."],
            values = ns.FocusValues(),
            get = function() return ns.Focus() or "" end,
            set = function(value) ns.SetFocus(value) ns.SettingsChanged() end,
        },
        { type = "heading", text = L["List"] },
        { type = "text", text = L["Buff Bazaar groups potions, elixirs, flasks and scrolls by their effect. ★ marks the strongest one you can use, € the best value: the lowest price per point among those with at least the share of the best effect set below."] },
        toggle(L["Show all effects"], L["Also effects that do nothing for your class."], "showAll"),
        toggle(L["Only restock"], L["Only groups where you have less than you want (right-click a group in the list)."], "restockOnly"),
        {
            type = "button", label = L["Forget all targets of this character"], text = L["Forget"],
            onClick = function() ns.ClearTargets() end,
        },
        toggle(L["Strongest only"], L["No level 5 scrolls at level 30: per group only the strongest – for each duration."], "strongestOnly",
            L["Per group only the strongest items you can use – no level 5 scrolls at level 30. Weaker ones that last longer stay, so do items you own."]),
        {
            type = "dropdown", label = L["Minimum duration"],
            desc = L["Hide items that last shorter. Instant potions (healing, mana) and buff food are always shown."],
            values = {
                { 0, L["Off"] }, { 1, ns.FormatDuration(60) }, { 5, ns.FormatDuration(300) }, { 10, ns.FormatDuration(600) },
                { 30, ns.FormatDuration(1800) }, { 60, ns.FormatDuration(3600) }, { 120, ns.FormatDuration(7200) },
            },
            get = function() return S().minDuration or 0 end,
            set = function(value) S().minDuration = tonumber(value) or 0 ns.SettingsChanged() end,
        },
        {
            type = "dropdown", label = L["Preferred duration"],
            desc = L["When restocking and there is a choice, buy items that last at least this long."],
            values = ns.PREF_DURATION_VALUES(),
            get = function() return S().prefDuration or 0 end,
            set = function(value) S().prefDuration = tonumber(value) or 0 ns.SettingsChanged() end,
        },
        toggle(L["Target: one full stack"], L["Groups without their own target amount aim for one full stack (e.g. 20). Set 0 for no target."], "defaultStack"),
        toggle(L["Hide groups that are stocked up"], L["A group with a target amount disappears once you have enough – and comes back when something is missing."], "hideStocked"),
        toggle(L["Suggestions in the character window"], L["Hover Strength, Agility, Stamina, Intellect or Spirit: what the suggested item would add."], "statTips"),
        toggle(L["Show crafting costs"], L["Open your profession once (e.g. Alchemy, Cooking): items you can craft cheaper are marked."], "showCraft",
            L["Buff Bazaar remembers the recipes your character knows when you open the profession window, and adds up the reagents (auction house or vendor, whichever is cheaper). A hammer marks items that are cheaper to craft yourself."]),
        toggle(L["Show items without a price"], L["Items nobody sells right now (or not scanned yet)."], "showNoPrice"),
        toggle(L["Show \"Other\""], L["Water breathing, free action, swiftness …"], "showOther"),
        {
            type = "dropdown", label = L["Sorting"],
            values = { { "best", L["Strongest effect first"] }, { "value", L["Lowest price per point first"] }, { "hour", L["Lowest cost per hour first"] } },
            get = function() return S().sortMode end,
            set = function(value) S().sortMode = value ns.SettingsChanged() end,
        },
        {
            type = "slider", label = L["Show items for higher levels"], desc = L["Items you can use within this many levels."],
            min = 0, max = 20, step = 1, format = "%d",
            get = function() return S().levelAhead end,
            set = function(value) S().levelAhead = value ns.SettingsChanged() end,
        },
        {
            type = "slider", label = L["Best value from"], desc = L["Share of the best effect an item needs to be the best value."],
            tooltip = L["Without this, the best value would often be the weakest potion – cheap per point, but too weak to help."],
            min = 0, max = 100, step = 5, format = "%d %%",
            get = function() return S().valueShare end,
            set = function(value) S().valueShare = value ns.SettingsChanged() end,
        },
        { type = "heading", text = L["Item types"] },
        typeToggle(L["Potions"], "potion"),
        typeToggle(L["Elixirs"], "elixir"),
        typeToggle(L["Flasks"], "flask"),
        typeToggle(L["Scrolls"], "scroll"),
        typeToggle(L["Buff food"], "food"),
        typeToggle(L["Weapon enhancements"], "weapon"),
        typeToggle(L["Shield enhancements"], "shield"),
        typeToggle(L["Armor enhancements"], "armorkit"),
        { type = "heading", text = L["Auction house"] },
        toggle(L["Tab in the auction house"], L["Your list with a buy button, right in the auction house."], "ahTab", nil,
            { set = function(value) ns.S.ahTab = value and true or false ns.UpdateAuctionTab() ns.SettingsChanged() end }),
        toggle(L["Open this tab with the auction house"], L["Shows the list first instead of Blizzard's buy page."], "ahOpenTab", nil,
            { indent = true, enabled = function() return ns.S.ahTab end }),
        toggle(L["Ask before buying"], L["Shows quantity, total price and what's still missing in your stock – then Buy or Cancel."], "confirmBuy", nil,
            { indent = true, enabled = function() return ns.S.ahTab end }),
        toggle(L["Restock: buy reagents instead"], L["What you can craft cheaper is restocked as reagents (minus what you have)."], "restockCraft", nil,
            { indent = true, enabled = function() return ns.S.ahTab and ns.S.showCraft ~= false end }),
        toggle(L["Buy by clicking"], L["Click a row: check the price. Click it again: buy."], "quickBuy",
            L["Not when the price is more than 50 % above the usual price – then only the Buy button buys."],
            { indent = true, enabled = function() return ns.S.ahTab end }),
        { type = "heading", text = L["Buff bar"] },
        toggle(L["Warn about missing buffs"], L["Entering a dungeon or raid and at a ready check: elixir, food, weapon oil or a better scroll missing?"], "warnMissing",
            L["Shows a warning on screen and in the chat, and the buff bar flashes. Also: /bazaar buffs"]),
        toggle(L["Warning sound"], nil, "warnSound", nil, { indent = true, enabled = function() return ns.S.warnMissing ~= false end }),
        { type = "text", text = L["Elixirs, scrolls, food and weapon oils from your bags – one click uses them. An item only shows up when it is stronger than a buff you already have, or when that buff runs out soon. Hidden in combat."] },
        {
            type = "toggle", label = L["Show the buff bar"],
            get = function() return S().bar.enabled end,
            set = function(value) S().bar.enabled = value and true or false ns.SettingsChanged() end,
        },
        {
            type = "toggle", label = L["Lock position"], indent = true, desc = L["Unlocked: drag the bar to move it, right-click locks it."],
            enabled = function() return S().bar.enabled end,
            get = function() return S().bar.locked end,
            set = function(value) S().bar.locked = value and true or false ns.SettingsChanged() end,
        },
        {
            type = "toggle", label = L["Hide when there is nothing to use"], indent = true,
            enabled = function() return S().bar.enabled end,
            get = function() return S().bar.hideEmpty ~= false end,
            set = function(value) S().bar.hideEmpty = value and true or false ns.SettingsChanged() end,
        },
        {
            type = "slider", label = L["Rebuff when less than"], indent = true,
            desc = L["Shows an item again when your buff has less time left than this."],
            min = 0, max = 10, step = 1, format = L["%d min"],
            enabled = function() return S().bar.enabled end,
            get = function() return S().bar.rebuff end,
            set = function(value) S().bar.rebuff = value ns.SettingsChanged() end,
        },
        {
            type = "slider", label = L["Size"], indent = true, min = 50, max = 200, step = 10, format = "%d %%",
            enabled = function() return S().bar.enabled end,
            get = function() return math.floor((S().bar.scale or 1) * 100 + 0.5) end,
            set = function(value) S().bar.scale = value / 100 ns.SettingsChanged() end,
        },
        barRow(L["Elixirs"], "elixir"),
        barRow(L["Scrolls"], "scroll"),
        barRow(L["Food"], "food"),
        barRow(L["Weapon oils and stones"], "weapon"),
        {
            type = "button", label = L["Bar position"], text = L["Reset"],
            onClick = function() ns.ResetBuffBarPosition() ns.SettingsChanged() end,
        },
        { type = "heading", text = L["Prices"] },
        {
            type = "dropdown", label = L["Price source"],
            desc = L["Automatic: own scan while it is fresh, then Auctionator, then TSM."],
            values = {
                { "auto", L["Automatic"] }, { "scan", L["Own scan only"] },
                { "auctionator", "Auctionator" }, { "tsm", "TradeSkillMaster" },
            },
            get = function() return S().priceSource end,
            set = function(value) S().priceSource = value ns.SettingsChanged() end,
        },
        {
            type = "slider", label = L["Own scan counts as fresh for"], indent = true,
            min = 1, max = 72, step = 1, format = L["%d h"],
            enabled = function() return S().priceSource == "auto" end,
            get = function() return S().scanFreshHours end,
            set = function(value) S().scanFreshHours = value ns.SettingsChanged() end,
        },
        toggle(L["Scan when the auction house opens"], L["At most every 30 minutes."], "autoScan",
            L["Starts the scan a moment after you open the auction house. Turn it off if another addon scans at the same time."]),
        {
            type = "button", label = L["Forget scanned prices"], text = L["Forget"],
            onClick = function()
                local db = ns.ScanDB()
                db.items, db.time = {}, 0
                ns.SettingsChanged()
            end,
        },
    }
end

---------------------------------------------------------------------------
-- Eigene Seite: Optionen → AddOns → Buff Bazaar
---------------------------------------------------------------------------
local W = 560          -- Breite des Inhalts
local INDENT = 22
local panel, content
local widgets = {}     -- je Zeile: { frame, Sync = function() }
local menu             -- Auswahlliste fuer Dropdowns (eine fuer alle)

local function Value(row, fn, ...)
    if type(fn) == "function" then
        local ok, res = pcall(fn, ...)
        if ok then return res end
        return nil
    end
    return fn
end

local function IsEnabled(row)
    if row.enabled == nil then return true end
    return Value(row, row.enabled) and true or false
end

local function Tooltip(owner, title, text)
    if not text or text == "" then return end
    owner:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", GameTooltip_Hide)
end

local function Font(parent, template, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", template)
    fs:SetJustifyH("LEFT")
    if width then
        fs:SetWidth(width)
        fs:SetWordWrap(true)
    end
    return fs
end

-- Beschreibung unter einer Einstellung; gibt die Hoehe zurueck
local function Desc(row, anchor, x, y)
    if not row.desc or row.desc == "" then return 0 end
    local fs = Font(content, "GameFontDisableSmall", W - x - 30)
    fs:SetPoint("TOPLEFT", content, "TOPLEFT", x + 26, y)
    fs:SetText(row.desc)
    return (fs:GetStringHeight() or 12) + 2
end

local function Grey(frame, on)
    frame:SetAlpha(on and 1 or 0.45)
end

local function HideMenu()
    if menu then menu:Hide() end
end

local ShowMenu
-- Auswahlliste unter einem Knopf (auch fuer den Vorrat-Bereich im Auktionshaus): row = { values, get, set }
function ns.ShowChoiceMenu(owner, row) ShowMenu(owner, row) end

ShowMenu = function(owner, row)
    if not menu then
        menu = CreateFrame("Frame", "BuffBazaarSettingsMenu", UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:EnableMouse(true)
        local bg = menu:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.05, 0.95)
        local edge = menu:CreateTexture(nil, "BORDER")
        edge:SetPoint("TOPLEFT", -1, 1)
        edge:SetPoint("BOTTOMRIGHT", 1, -1)
        edge:SetColorTexture(0.6, 0.5, 0.2, 0.9)
        menu.items = {}
    end
    if menu:IsShown() and menu.owner == owner then menu:Hide() return end
    menu.owner = owner
    local values = Value(row, row.values) or {}
    local cur = Value(row, row.get)
    local width = owner:GetWidth()
    for i, v in ipairs(values) do
        local b = menu.items[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            b:SetHeight(20)
            b.text = Font(b, "GameFontHighlightSmall")
            b.text:SetPoint("LEFT", 8, 0)
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 0.82, 0, 0.18)
            menu.items[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 20)
        b:SetWidth(width - 2)
        b.text:SetText((v[1] == cur and "|cffffd100" or "") .. tostring(v[2]))
        b:SetScript("OnClick", function()
            menu:Hide()
            row.set(v[1])
            ns.RefreshSettingsPanel()
        end)
        b:Show()
    end
    for i = #values + 1, #menu.items do menu.items[i]:Hide() end
    menu:SetSize(width, #values * 20 + 2)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    menu:Show()
end

local Build = {}

function Build.heading(row, y)
    local fs = Font(content, "GameFontNormalLarge")
    fs:SetPoint("TOPLEFT", 16, y - 12)
    fs:SetText(row.text)
    local line = content:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 16, y - 34)
    line:SetSize(W - 32, 1)
    line:SetColorTexture(0.85, 0.65, 0.15, 0.5)
    return 42
end

function Build.text(row, y)
    local fs = Font(content, "GameFontHighlightSmall", W - 40)
    fs:SetPoint("TOPLEFT", 18, y)
    fs:SetText(row.text)
    return (fs:GetStringHeight() or 12) + 10
end

function Build.toggle(row, y, x)
    local c = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    c:SetPoint("TOPLEFT", x, y + 2)
    local t = c.text or c.Text
    if type(t) ~= "table" then t = Font(c, "GameFontHighlight") end
    t:SetFontObject("GameFontHighlight")
    t:ClearAllPoints()
    t:SetPoint("LEFT", c, "RIGHT", 2, 0)
    t:SetText(row.label)
    c:SetScript("OnClick", function(self)
        row.set(self:GetChecked() and true or false)
        ns.RefreshSettingsPanel()
    end)
    Tooltip(c, row.label, row.tooltip or row.desc)
    local h = 22 + Desc(row, c, x, y - 20)
    return h + 6, c, function()
        c:SetChecked(Value(row, row.get) and true or false)
        local on = IsEnabled(row)
        c:SetEnabled(on)
        Grey(c, on)
    end
end

function Build.button(row, y, x)
    local fs = Font(content, "GameFontHighlight")
    fs:SetPoint("TOPLEFT", x + 4, y - 4)
    fs:SetText(row.label)
    local b = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    b:SetSize(120, 22)
    b:SetPoint("TOPLEFT", x + 260, y)
    b:SetText(row.text or row.label)
    b:SetScript("OnClick", function()
        if row.onClick then row.onClick() end
        ns.RefreshSettingsPanel()
    end)
    Tooltip(b, row.label, row.tooltip or row.desc)
    return 30, b, function()
        local on = IsEnabled(row)
        b:SetEnabled(on)
        Grey(fs, on)
    end
end

function Build.dropdown(row, y, x)
    local fs = Font(content, "GameFontHighlight")
    fs:SetPoint("TOPLEFT", x + 4, y - 4)
    fs:SetText(row.label)
    local b = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    b:SetSize(220, 22)
    b:SetPoint("TOPLEFT", x + 260, y)
    b:SetScript("OnClick", function(self) ShowMenu(self, row) end)
    Tooltip(b, row.label, row.tooltip or row.desc)
    local h = 26 + Desc(row, fs, x - 22, y - 24)
    return h + 6, b, function()
        local cur, label = Value(row, row.get), nil
        for _, v in ipairs(Value(row, row.values) or {}) do
            if v[1] == cur then label = v[2] end
        end
        b:SetText((label or tostring(cur or "")) .. " |TInterface\\ChatFrame\\ChatFrameExpandArrow:12|t")
        local on = IsEnabled(row)
        b:SetEnabled(on)
        Grey(fs, on)
    end
end

function Build.slider(row, y, x)
    local fs = Font(content, "GameFontHighlight")
    fs:SetPoint("TOPLEFT", x + 4, y - 4)
    fs:SetText(row.label)
    local s = CreateFrame("Slider", nil, content)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(170, 16)
    s:SetPoint("TOPLEFT", x + 260, y - 3)
    s:SetMinMaxValues(row.min or 0, row.max or 100)
    s:SetValueStep(row.step or 1)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT", 0, 0)
    track:SetPoint("RIGHT", 0, 0)
    track:SetHeight(4)
    track:SetColorTexture(0.35, 0.35, 0.35, 0.9)
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local val = Font(content, "GameFontHighlightSmall")
    val:SetPoint("LEFT", s, "RIGHT", 10, 0)
    local function Show(v) val:SetText(string.format(row.format or "%d", v)) end
    s:SetScript("OnValueChanged", function(self, v)
        local step = row.step or 1
        v = math.floor(v / step + 0.5) * step
        Show(v)
        if self.syncing then return end
        if v ~= Value(row, row.get) then row.set(v) end
    end)
    s:SetScript("OnMouseUp", function() ns.RefreshSettingsPanel() end)
    s:SetScript("OnMouseWheel", function(self, delta)
        if not IsEnabled(row) then return end
        local lo, hi = self:GetMinMaxValues()
        self:SetValue(math.max(lo, math.min(hi, self:GetValue() + delta * (row.step or 1))))
        ns.RefreshSettingsPanel()
    end)
    Tooltip(s, row.label, row.tooltip or row.desc)
    local h = 26 + Desc(row, fs, x - 22, y - 24)
    return h + 6, s, function()
        s.syncing = true
        local v = tonumber(Value(row, row.get)) or row.min or 0
        s:SetValue(v)
        Show(v)
        s.syncing = false
        local on = IsEnabled(row)
        s:EnableMouse(on)
        Grey(s, on)
        Grey(fs, on)
        Grey(val, on)
    end
end

local function BuildContent()
    local y = -8
    for _, row in ipairs(ns.SettingsRows()) do
        local f = Build[row.type]
        if f then
            local x = 16 + (row.indent and INDENT or 0)
            local h, frame, sync = f(row, y, x)
            if sync then widgets[#widgets + 1] = sync end
            y = y - h
        end
    end
    content:SetHeight(-y + 20)
end

function ns.RefreshSettingsPanel()
    if not panel or not panel:IsVisible() then return end
    for _, sync in ipairs(widgets) do pcall(sync) end
end

local function CreatePanel()
    if panel or not CreateFrame then return end
    panel = CreateFrame("Frame", "BuffBazaarSettingsPanel", UIParent)
    panel.name = "Buff Bazaar"
    panel:Hide()
    local title = Font(panel, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Buff Bazaar " .. (ns.VERSION or ""))
    local scroll = CreateFrame("ScrollFrame", "BuffBazaarSettingsScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -40)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(W, 100)
    scroll:SetScrollChild(content)
    panel:SetScript("OnShow", function()
        if #widgets == 0 then BuildContent() end
        ns.RefreshSettingsPanel()
    end)
    panel:SetScript("OnHide", HideMenu)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local cat = Settings.RegisterCanvasLayoutCategory(panel, "Buff Bazaar")
        Settings.RegisterAddOnCategory(cat)
        ns.settingsCategory = cat
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

function ns.OpenSettings()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print(L["Not in combat."])
        return
    end
    CreatePanel()
    if ns.settingsCategory and Settings and Settings.OpenToCategory then
        local id = ns.settingsCategory.GetID and ns.settingsCategory:GetID() or ns.settingsCategory.ID
        Settings.OpenToCategory(id)
    elseif InterfaceOptionsFrame_OpenToCategory then
        -- alter Client: beim ersten Mal zweimal noetig, sonst landet man auf der Startseite
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel)
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", CreatePanel)
