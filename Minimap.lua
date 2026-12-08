-- Buff Bazaar – Knopf am Rand der Minimap
-- Linksklick: Liste; Rechtsklick: AH scannen (wenn offen), sonst Einstellungen. Ziehen verschiebt ihn am Rand.

local ADDON, ns = ...
local L = ns.L

local ICON = "Interface\\AddOns\\BuffBazaar\\Media\\logo"
local atan2 = math.atan2 or _G.atan2
local btn

local function Cfg() return ns.S and ns.S.minimap end

local function Place()
    local angle = math.rad(Cfg().angle or 200)
    local r = (Minimap:GetWidth() or 140) / 2 + 5
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

local function OnDragUpdate()
    if not atan2 then return end
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    Cfg().angle = math.deg(atan2(py / scale - my, px / scale - mx)) % 360
    Place()
end

local function Create()
    btn = CreateFrame("Button", "BuffBazaarMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 7, -6)
    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    btn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if ns.IsAuctionHouseOpen and ns.IsAuctionHouseOpen() then ns.StartScan() else ns.OpenSettings() end
        else
            ns.Open()
        end
    end)
    btn:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", OnDragUpdate) end)
    btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Buff Bazaar")
        GameTooltip:AddLine(L["Click: open the list"], 1, 1, 1)
        if ns.IsAuctionHouseOpen and ns.IsAuctionHouseOpen() then
            GameTooltip:AddLine(L["Right-click: scan the auction house"], 1, 1, 1)
        else
            GameTooltip:AddLine(L["Right-click: settings"], 1, 1, 1)
        end
        GameTooltip:AddLine(L["Drag: move"], 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", GameTooltip_Hide)
end

function ns.UpdateMinimapButton()
    if not Minimap or not Cfg() then return end
    if Cfg().hide then
        if btn then btn:Hide() end
        return
    end
    if not btn then Create() end
    Place()
    btn:Show()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() ns.UpdateMinimapButton() end)
