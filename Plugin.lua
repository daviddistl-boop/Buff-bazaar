-- Buff Bazaar – Anbindung an OneForAll
-- Nutzt nur die oeffentliche OneForAll_API (Version 1, siehe docs/OneForAll_API.md):
--   * eine Seite "Buffs & Verstärkungen" im Tab "3rd party plugins" (Puzzle-Symbol)
--   * eine Einstellungsseite im Aussehen von OneForAll
--   * ein Element fuer die Infoleiste (Klick oeffnet die Liste)
-- Ohne OneForAll laeuft das Addon mit eigenem Fenster weiter (/bazaar).

local ADDON, ns = ...
local L = ns.L

local ICON = "Interface\\AddOns\\BuffBazaar\\Media\\logo"
local ICON_SETTINGS = "Interface\\Icons\\INV_Potion_93"

local function Report(what, ok, err)
    if ok == false then ns.Print("OneForAll: " .. what .. ": " .. tostring(err)) end
end

local function SettingsRows()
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
            desc = L["Hide items that last shorter. Instant potions (healing, mana) are always shown."],
            values = {
                { 0, L["Off"] }, { 1, ns.FormatDuration(60) }, { 5, ns.FormatDuration(300) }, { 10, ns.FormatDuration(600) },
                { 30, ns.FormatDuration(1800) }, { 60, ns.FormatDuration(3600) }, { 120, ns.FormatDuration(7200) },
            },
            get = function() return S().minDuration or 0 end,
            set = function(value) S().minDuration = tonumber(value) or 0 ns.SettingsChanged() end,
        },
        toggle(L["Hide groups that are stocked up"], L["A group with a target amount disappears once you have enough – and comes back when something is missing."], "hideStocked"),
        toggle(L["Show items without a price"], L["Items nobody sells right now (or not scanned yet)."], "showNoPrice"),
        toggle(L["Show \"Other\""], L["Water breathing, free action, swiftness …"], "showOther"),
        {
            type = "dropdown", label = L["Sorting"],
            values = { { "best", L["Strongest effect first"] }, { "value", L["Lowest price per point first"] } },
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
        typeToggle(L["Weapon enhancements"], "weapon"),
        typeToggle(L["Shield enhancements"], "shield"),
        typeToggle(L["Armor enhancements"], "armorkit"),
        { type = "heading", text = L["Auction house"] },
        toggle(L["Tab in the auction house"], L["Your list with a buy button, right in the auction house."], "ahTab", nil,
            { set = function(value) ns.S.ahTab = value and true or false ns.UpdateAuctionTab() ns.SettingsChanged() end }),
        toggle(L["Open this tab with the auction house"], L["Shows the list first instead of Blizzard's buy page."], "ahOpenTab", nil,
            { indent = true, enabled = function() return ns.S.ahTab end }),
        toggle(L["Buy by clicking"], L["Click a row: check the price. Click it again: buy."], "quickBuy",
            L["Not when the price is more than 50 % above the usual price – then only the Buy button buys."],
            { indent = true, enabled = function() return ns.S.ahTab end }),
        { type = "heading", text = L["Buff bar"] },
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
        {
            type = "button", label = L["Open the list"], text = L["Open"],
            onClick = function() ns.Open() end,
        },
    }
end

function ns.RegisterWithOneForAll()
    local api = ns.OFA()
    if not api then return end

    if type(api.RegisterPanel) == "function" then
        local ok, res, err = pcall(api.RegisterPanel, {
            addon = "Buff Bazaar",
            key = "buffbazaar_main",
            label = L["Buffs & enhancements"],
            desc = L["Best and cheapest potions, elixirs and scrolls on the auction house for you."],
            icon = ICON,
            create = function(panel) ns.BuildView(panel) end,
        })
        ns.panelRegistered = ok and res == true
        Report("RegisterPanel", ok and res, ok and err or res)

        ok, res, err = pcall(api.RegisterPanel, {
            addon = "Buff Bazaar",
            key = "buffbazaar_settings",
            label = L["Buff Bazaar settings"],
            desc = L["Settings of Buff Bazaar."],
            icon = ICON_SETTINGS,
            settings = SettingsRows(),
        })
        ns.settingsRegistered = ok and res == true
        Report("RegisterPanel (settings)", ok and res, ok and err or res)
    end

    if type(api.RegisterInfoBarElement) == "function" then
        local ok, res, err = pcall(api.RegisterInfoBarElement, {
            addon = "Buff Bazaar",
            key = "buffbazaar_bar",
            label = "Buff Bazaar",
            icon = ICON,
            tooltip = function(tooltip)
                tooltip:AddLine("Buff Bazaar")
                tooltip:AddLine(L["Click: open the list"], 1, 1, 1)
                if ns.IsAuctionHouseOpen() then tooltip:AddLine(L["Right-click: scan the auction house"], 1, 1, 1) end
            end,
            onClick = function(_, button)
                if button == "RightButton" then ns.StartScan() else ns.Open() end
            end,
        })
        ns.infoBarRegistered = ok and res == true
        Report("RegisterInfoBarElement", ok and res, ok and err or res)
    end
end
