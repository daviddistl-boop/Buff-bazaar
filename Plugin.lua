-- Buff Bazaar – Anbindung an OneForAll
-- Nutzt nur die oeffentliche OneForAll_API (Version 1, siehe docs/OneForAll_API.md):
--   * eine Seite "Buffs & Verstärkungen" im Tab "3rd party plugins" (Puzzle-Symbol)
--   * eine Einstellungsseite im Aussehen von OneForAll
--   * ein Element fuer die Infoleiste (Klick oeffnet die Liste)
-- Buff Bazaar ist eigenstaendig (eigenes Fenster, Einstellungen, Minimap-Knopf); das hier ist nur ein Zusatz.
-- Die Einstellungen kommen aus Settings.lua (ns.SettingsRows) – dieselben wie auf der eigenen Seite.

local ADDON, ns = ...
local L = ns.L

local ICON = "Interface\\AddOns\\BuffBazaar\\Media\\logo"
local ICON_SETTINGS = "Interface\\Icons\\INV_Potion_93"

local function Report(what, ok, err)
    if ok == false then ns.Print("OneForAll: " .. what .. ": " .. tostring(err)) end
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
            settings = ns.SettingsRows(),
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
