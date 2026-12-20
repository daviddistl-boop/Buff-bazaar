-- Buff Bazaar – Buff-Leiste
-- Eine kleine, verschiebbare Leiste mit den Elixieren, Rollen, Speisen und Waffen-Verstaerkungen aus deinen
-- Taschen. Ein Klick benutzt den Gegenstand. Gezeigt wird ein Gegenstand nur, wenn er staerker ist als ein
-- Buff, den du schon hast (oder wenn dieser gleich auslaeuft). Im Kampf ist die Leiste ausgeblendet
-- (Blizzard erlaubt dort keine Aenderungen an Klick-Knoepfen) und wird danach aktualisiert.

local ADDON, ns = ...
local L = ns.L

local ROWS = { "elixir", "scroll", "food", "weapon" }
local ROW_LABEL = {
    elixir = L["Elixirs"], scroll = L["Scrolls"], food = L["Food"], weapon = L["Weapon"],
}
local MAIN_HAND = 16
local BTN, GAP, ROW_GAP, LABEL_W, PAD = 32, 5, 6, 70, 8

local function B() return ns.S and ns.S.bar end

---------------------------------------------------------------------------
-- Was ist gerade aktiv?
---------------------------------------------------------------------------
local WELL_FED = ns.WELL_FED -- aus Effects.lua

local function HasWord(low, words)
    for _, w in ipairs(words) do if low:find(w, 1, true) then return true end end
    return false
end

local function Now() return (GetTime and GetTime()) or 0 end

-- Text einer Aura ("Erhöht Stärke um 10."): erst ueber C_TooltipInfo, sonst ueber einen unsichtbaren Tooltip
-- (aeltere Clients kennen C_TooltipInfo.GetUnitBuff nicht)
local scanTip
local function ScanTipText(index)
    if not (CreateFrame and UIParent) then return nil end
    if not scanTip then
        local ok, tip = pcall(CreateFrame, "GameTooltip", "BuffBazaarScanTip", nil, "GameTooltipTemplate")
        if not ok or not tip then return nil end
        scanTip = tip
    end
    if not scanTip.SetUnitBuff then return nil end
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:ClearLines()
    local ok = pcall(scanTip.SetUnitBuff, scanTip, "player", index)
    if not ok then return nil end
    local parts = {}
    for i = 2, (scanTip.NumLines and scanTip:NumLines() or 0) do
        local fs = _G["BuffBazaarScanTipTextLeft" .. i]
        local t = fs and fs.GetText and fs:GetText()
        if type(t) == "string" and t ~= "" then parts[#parts + 1] = ns.PlainText and ns.PlainText(t) or t end
    end
    scanTip:Hide()
    if #parts == 0 then return nil end
    return table.concat(parts, " ")
end

local function AuraText(index)
    if C_TooltipInfo and C_TooltipInfo.GetUnitBuff then
        local ok, data = pcall(C_TooltipInfo.GetUnitBuff, "player", index, "HELPFUL")
        if ok and data and data.lines then
            local parts = {}
            for i = 2, #data.lines do
                local t = data.lines[i].leftText
                if t and t ~= "" then parts[#parts + 1] = ns.PlainText and ns.PlainText(t) or t end
            end
            if #parts > 0 then return table.concat(parts, " ") end
        end
    end
    return ScanTipText(index)
end
ns.AuraText = AuraText

-- alle hilfreichen Auren des Spielers: { name, spellId, left (Sekunden oder nil = unbegrenzt), text }
function ns.PlayerAuras()
    local out = {}
    for i = 1, 40 do
        local name, spellId, expires, source
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
            if not a then break end
            name, spellId, expires, source = a.name, a.spellId, a.expirationTime, a.sourceUnit
        elseif UnitBuff then
            local n, _, _, _, _, exp, src, _, _, sid = UnitBuff("player", i)
            if not n then break end
            name, spellId, expires, source = n, sid, exp, src
        else
            break
        end
        out[#out + 1] = {
            index = i, name = name, spellId = spellId, source = source,
            left = (expires and expires > 0) and (expires - Now()) or nil,
        }
    end
    return out
end

local function ItemSpell(id)
    local f = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not f then return nil end
    local ok, name, spellID = pcall(f, id)
    if ok then return name, spellID end
end

-- Auren auswerten: welche Wirkung (kind), wie stark, woher (scroll/elixir/flask/other), wie lange noch.
-- 1. Aura gehoert zu einem bekannten Gegenstand (gleicher Zauber) -> dessen Wirkung
-- 2. sonst: Beschreibung der Aura lesen ("Ausdauer um 54 erhöht.") -> Quelle
--    "item":  selbst gegeben, aber kein Zauber deiner Klasse -> von einem Gegenstand (z. B. Agammagans Kraft);
--             ersetzt Elixiere und Rollen derselben Wirkung
--    "other": Klassen-Buff (von anderen oder dein eigener Zauber) – stapelt mit Elixieren
local function IsOwnSpell(spellId)
    if not spellId then return false end
    local f = IsPlayerSpell or IsSpellKnown
    if not f then return false end
    local ok, known = pcall(f, spellId)
    return ok and known or false
end

-- Klassen- und Welt-Buffs, die sich mit Elixieren stapeln (je Zauber eine ID; der Name aus dem Spiel deckt alle
-- Raenge und die Sprache ab). Alles andere mit einem Wert gilt als Buff von einem Gegenstand.
local STACKING_IDS = {
    1243, 21562,            -- Machtwort: Seelenstaerke, Gebet der Seelenstaerke
    1459, 23028,            -- Arkane Intelligenz, Arkane Brillanz
    1126, 21849,            -- Mal der Wildnis, Gabe der Wildnis
    14752, 27681,           -- Goettlicher Willen, Gebet der Willenskraft
    20217, 25898,           -- Segen der Koenige, Grosser Segen der Koenige
    19740, 25782,           -- Segen der Macht, Grosser Segen der Macht
    19742, 25894,           -- Segen der Weisheit, Grosser Segen der Weisheit
    6673, 19506,            -- Schlachtruf, Aura des Volltreffers
    588, 687, 706,          -- Inneres Feuer, Daemonenhaut, Daemonenruestung
    168, 7302, 6117,        -- Frostruestung, Eisruestung, Magische Ruestung
    465, 5677, 8076, 8836,  -- Aura der Hingabe, Manaquelle, Staerke der Erde, Anmut der Luft
    16609, 22888, 15366, 24425,           -- Segen des Kriegshaeuptlings, Ruf des Drachentoeters, Liedblume, Zandalar
    22817, 22818, 22820,                  -- Duesterbruch: Fengus, Mol'dar, Slip'kik
    23735, 23736, 23737, 23738, 23766, 23767, 23768, 23769, -- Sayges Weissagungen (Dunkelmond)
}
local stackingIDs, stackingNames
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and n then return n end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id)
        if ok and n then return n end
    end
end
local function IsStackingBuff(a)
    if not stackingIDs then
        stackingIDs, stackingNames = {}, {}
        for _, id in ipairs(STACKING_IDS) do
            stackingIDs[id] = true
            local n = SpellName(id)
            if n then stackingNames[n] = true end
        end
    end
    return (a.spellId and stackingIDs[a.spellId]) or (a.name and stackingNames[a.name]) or false
end
ns.IsStackingBuff = IsStackingBuff

local function AuraSource(a)
    if IsStackingBuff(a) then return "other" end
    -- von einem anderen Spieler gewirkt: Klassen-Buff
    if a.source and a.source ~= "player" then return "other" end
    -- dein eigener Zauber (Segen, Ruestung ...)
    if a.spellId and IsOwnSpell(a.spellId) then return "other" end
    -- sonst (selbst gegeben oder ohne Wirker, z. B. Agammagans Kraft): von einem Gegenstand
    return "item"
end
function ns.ActiveBuffs(auras, items)
    local bySpell, byName = {}, {}
    for _, id in ipairs(items or {}) do
        local eff = ns.Effect(id)
        if eff then
            local sname, sid = ItemSpell(id)
            if sid then bySpell[sid] = eff end
            if sname then byName[sname] = eff end
        end
    end
    local active = { wellFed = nil }
    for _, a in ipairs(auras) do
        local low = (a.name or ""):lower()
        if HasWord(low, WELL_FED) then
            active.wellFed = math.max(active.wellFed or 0, a.left or math.huge)
        end
        local eff = (a.spellId and bySpell[a.spellId]) or byName[a.name or ""]
        local kind, amount, src
        if eff then
            kind, amount, src = eff.kind, eff.amount, eff.type
        else
            local text = a.text or AuraText(a.index)
            if text then kind, amount = ns.ParseEffect(text) end
            src = AuraSource(a)
        end
        -- "Satt" ist eine eigene Quelle: stapelt mit Elixieren, Rollen und Klassen-Buffs
        if HasWord(low, WELL_FED) then src = "food" end
        if kind and kind ~= "other" and amount and amount > 0 then
            active[#active + 1] = { kind = kind, amount = amount, src = src, left = a.left, name = a.name, spellId = a.spellId }
        end
    end
    return active
end

-- /bazaar auras: was die Buff-Leiste an deinen Buffs erkennt (zur Fehlersuche)
function ns.DebugAuras()
    local auras = ns.PlayerAuras()
    local items = {}
    if ns.BagItems then ns.BagItems(function(id) items[#items + 1] = id end) end
    for _, a in ipairs(auras) do a.text = AuraText(a.index) end
    local active = ns.ActiveBuffs(auras, items)
    ns.Print(L["Your buffs as the buff bar sees them:"])
    for _, a in ipairs(auras) do
        local hit
        for _, b in ipairs(active) do if b.name == a.name then hit = b end end
        ns.Print(string.format("  %s (%s, %s): %s", tostring(a.name), tostring(a.spellId), tostring(a.source),
            hit and (hit.kind .. " +" .. hit.amount .. " [" .. hit.src .. "]") or ("|cff999999" .. tostring(a.text or L["no text"]) .. "|r")))
    end
end

-- Wirkt eine aktive Aura dieser Quelle zusammen mit einem Gegenstand dieser Art – oder ersetzt sie ihn?
-- Rollen ersetzen Rollen und Klassen-Buffs (Seelenstärke, Arkane Intelligenz …), Elixiere ersetzen Elixiere,
-- Fläschchen Fläschchen. Buffs von anderen Gegenstaenden (Agammagans Kraft, Juju …) ersetzen Elixiere und Rollen.
-- Sonst addieren sich unterschiedliche Quellen.
local function Blocks(src, itype)
    if src == itype then return true end
    if src == "item" then return itype == "elixir" or itype == "flask" or itype == "scroll" end
    return src == "other" and itype == "scroll"
end

-- staerkste aktive (nicht gleich auslaufende) Wirkung, die einen Gegenstand dieser Art ersetzt
local function ActiveAmount(active, kind, itype, rebuffSec)
    local best = 0
    for _, a in ipairs(active) do
        if a.kind == kind and Blocks(a.src, itype) and (not a.left or a.left > rebuffSec) then
            if a.amount > best then best = a.amount end
        end
    end
    return best
end

-- Restzeit (Sek.) eines gleich auslaufenden Buffs, der mindestens so stark ist wie der Gegenstand – also der Grund,
-- warum der Gegenstand schon jetzt angeboten wird; nil, wenn der Gegenstand ohnehin staerker ist
local function ExpiringLeft(active, kind, itype, amount, rebuffSec)
    local left
    for _, a in ipairs(active) do
        if a.kind == kind and Blocks(a.src, itype) and a.left and a.left <= rebuffSec and a.amount >= amount then
            left = math.max(left or 0, a.left)
        end
    end
    return left
end

---------------------------------------------------------------------------
-- Plan: welche Knoepfe in welcher Zeile?
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Vom Spiel gelernt: "Ein mächtigerer Zauber ist aktiv" beim Benutzen aus der Leiste. Gemerkt werden die Namen der
-- Buffs mit derselben Wirkung, die in diesem Moment aktiv und mindestens so stark waren (der Name gilt fuer alle
-- Raenge) – nur sie blenden den Gegenstand spaeter aus. Wirken Gegenstand und gelernter Buff spaeter doch einmal
-- gleichzeitig, war es dieser Buff nicht: er wird wieder gestrichen (ns.CorrectBounced).
-- ns.db.bounced[itemID] = { [Name] = true (blockiert) oder false (stapelt nachweislich) }
---------------------------------------------------------------------------
local function Bounced()
    if not ns.db then return {} end
    ns.db.bounced = type(ns.db.bounced) == "table" and ns.db.bounced or {}
    return ns.db.bounced
end

-- 0.15.6 hat Zauber-IDs gespeichert: in Namen umwandeln (unbekannte IDs bleiben und gelten weiter)
local function Learned(itemID)
    local set = Bounced()[itemID]
    if type(set) ~= "table" then return nil end
    local ids = {}
    for key in pairs(set) do if type(key) == "number" then ids[#ids + 1] = key end end
    for _, id in ipairs(ids) do
        local name = SpellName(id)
        if name then
            if set[name] == nil then set[name] = set[id] end
            set[id] = nil
        end
    end
    return set
end

-- true: blockiert, false: stapelt nachweislich, nil: nichts bekannt
local function LearnedState(set, a)
    local state
    if a.name then state = set[a.name] end
    if state == nil and a.spellId then state = set[a.spellId] end
    return state
end

-- { [Name] = true } der Buffs, die diesen Gegenstand blockieren, oder nil
function ns.BounceBlockers(itemID)
    local out
    for key, blocks in pairs(Learned(itemID) or {}) do
        if blocks then out = out or {} out[key] = true end
    end
    return out
end

-- blockers: Liste aktiver Buffs { name, spellId }; gibt die neu gelernten zurueck (leere Liste: nichts Neues).
-- Buffs, die nachweislich stapeln, zaehlen nur, wenn sonst keiner in Frage kommt (z. B. neuer Rang).
function ns.MarkBounced(itemID, blockers)
    local new = {}
    if not itemID or not blockers or #blockers == 0 then return new end
    local set = Learned(itemID) or {}
    local suspects = {}
    for _, a in ipairs(blockers) do
        if LearnedState(set, a) ~= false then suspects[#suspects + 1] = a end
    end
    if #suspects == 0 then suspects = blockers end
    for _, a in ipairs(suspects) do
        local key = a.name or a.spellId
        if key and LearnedState(set, a) ~= true then
            set[key] = true
            new[#new + 1] = a
        end
    end
    Bounced()[itemID] = set
    return new
end

-- Selbstkorrektur: wirkt der Gegenstand gerade zusammen mit einem gelernten Buff, blockiert der ihn nicht
function ns.CorrectBounced(auras)
    local changed = false
    for itemID in pairs(Bounced()) do
        local set = Learned(itemID)
        local spell, spellID = ItemSpell(itemID)
        local own
        if set and (spell or spellID) then
            for _, a in ipairs(auras) do
                -- mit Zauber-ID genau vergleichen: andere Raenge heissen oft gleich
                if spellID and a.spellId then
                    if a.spellId == spellID then own = a end
                elseif spell and a.name == spell then
                    own = a
                end
            end
        end
        if own then
            for _, a in ipairs(auras) do
                if a ~= own and a.name ~= own.name and LearnedState(set, a) == true then
                    if a.name then set[a.name] = false end
                    if a.spellId and set[a.spellId] ~= nil then set[a.spellId] = nil end
                    changed = true
                end
            end
        end
    end
    return changed
end

-- /bazaar forget: alles Gelernte loeschen; gibt die Zahl der Gegenstaende zurueck
function ns.ForgetBounced()
    local n = 0
    for _ in pairs(Bounced()) do n = n + 1 end
    if ns.db then ns.db.bounced = {} end
    if ns.QueueBuffBar then ns.QueueBuffBar() end
    return n
end

-- staerkster aktiver Buff aus der gelernten Liste (nicht gleich auslaufend); zweiter Wert: Restzeit, wenn er
-- gleich auslaeuft und mindestens so stark ist wie der Gegenstand
local function LearnedBlock(active, itemID, kind, amount, rebuffSec)
    local set = Learned(itemID)
    if not set then return 0, nil end
    local best, left = 0, nil
    for _, a in ipairs(active) do
        if a.kind == kind and a.src ~= "food" and LearnedState(set, a) == true then
            if not a.left or a.left > rebuffSec then
                if a.amount > best then best = a.amount end
            elseif a.amount >= amount then
                left = math.max(left or 0, a.left)
            end
        end
    end
    return best, left
end

local function RowOf(itype)
    if itype == "elixir" or itype == "flask" then return "elixir" end
    if itype == "scroll" then return "scroll" end
    if itype == "weapon" then return "weapon" end
    if itype == "food" then return "food" end
end

-- bag: { [itemID] = Anzahl }; active: ns.ActiveBuffs(); weapon: { active = bool, left = Sek., amount = Zahl }
-- Ergebnis: { elixir = { {id, count, eff, icon, name}, … }, scroll = …, food = …, weapon = … }
function ns.BarPlan(bag, active, weapon, opts)
    opts = opts or {}
    local bar = B() or {}
    local rows = bar.rows or {}
    local rebuff = (bar.rebuff or 2) * 60
    local level = opts.level or (UnitLevel and UnitLevel("player")) or 1
    local class
    if UnitClass then class = select(2, UnitClass("player")) end
    local relevant = ns.RelevantKinds and ns.RelevantKinds(class)
    local best = {}
    for id, count in pairs(bag) do
        local eff = ns.Effect(id) -- Buff-Essen erkennt Effects.lua (Art "food", Wirkung "food/...")
        if eff and ns.ClassAllowed and not ns.ClassAllowed(eff) then eff = nil end
        local d = ns.ItemData(id)
        local row = eff and RowOf(eff.type)
        if row and d and rows[row] ~= false and count > 0 and (d.minLevel or 0) <= level
            and (eff.amount or 0) > 0 and eff.kind ~= "other" then
            local ok = true
            if row ~= "food" and relevant and not ns.S.showAll and not ns.IsRelevant(eff.kind, relevant, class) then ok = false end
            -- Waffenoel/-stein und Essen: nur der Schwerpunkt des Charakters (wenn einer gewaehlt ist)
            if ns.OffFocus and ns.OffFocus(eff.kind) then ok = false end
            if ok then
                local key = row .. ":" .. eff.kind
                local cur = best[key]
                -- je Wirkung nur der staerkste; bei Gleichstand der, von dem du mehr hast
                if not cur or eff.amount > cur.eff.amount or (eff.amount == cur.eff.amount and count > cur.count) then
                    best[key] = { id = id, count = count, eff = eff, row = row, icon = d.icon, name = d.name, quality = d.quality }
                end
            end
        end
    end

    local plan = {}
    for _, r in ipairs(ROWS) do plan[r] = {} end
    for _, b in pairs(best) do
        local show = true
        b.left = nil -- Restzeit des Buffs, der gleich auslaeuft (wird auf dem Knopf angezeigt)
        if b.row == "food" then
            if active.wellFed and active.wellFed > rebuff then show = false
            elseif active.wellFed then b.left = active.wellFed end
        elseif b.row == "weapon" then
            -- die Waffenhand traegt nur eine Verzauberung: solange eine wirkt (und nicht gleich auslaeuft),
            -- braucht es keinen Stein und kein Oel – egal welche Art und ob ihre Staerke lesbar ist
            if weapon and weapon.active then
                if (weapon.left or 0) > rebuff then show = false else b.left = weapon.left end
            end
        else
            -- gelernt: genau diese Buffs blockieren den Gegenstand
            local learned, learnedLeft = LearnedBlock(active, b.id, b.eff.kind, b.eff.amount, rebuff)
            local blocking = math.max(ActiveAmount(active, b.eff.kind, b.eff.type, rebuff), learned)
            if b.eff.amount <= blocking then
                show = false
            else
                b.left = ExpiringLeft(active, b.eff.kind, b.eff.type, b.eff.amount, rebuff) or learnedLeft
            end
        end
        if show then table.insert(plan[b.row], b) end
    end
    for _, r in ipairs(ROWS) do
        table.sort(plan[r], function(a, b)
            if a.eff.kind ~= b.eff.kind then return a.eff.kind < b.eff.kind end
            return a.id < b.id
        end)
    end
    return plan
end

local function BagCounts()
    local bag = {}
    if ns.BagItems then
        -- neuere Clients haben nur noch C_Item.GetItemCount
        local count = (C_Item and C_Item.GetItemCount) or GetItemCount
        ns.BagItems(function(id) if not bag[id] then bag[id] = (count and count(id)) or 1 end end)
    end
    return bag
end

local function WeaponState()
    if not GetWeaponEnchantInfo then return { active = false } end
    local hasMain, mainExp = GetWeaponEnchantInfo()
    if not hasMain then return { active = false } end
    local amount = 0
    local applied = ns.Applied and ns.Applied()
    for _, w in ipairs(applied and applied.weapon or {}) do
        if w.slot == MAIN_HAND and w.text then amount = tonumber(w.text:match("%+%s*(%d+)")) or 0 end
    end
    return { active = true, left = (mainExp or 0) / 1000, amount = amount }
end

function ns.CurrentBarPlan()
    local bag = BagCounts()
    local items = {}
    for id in pairs(bag) do items[#items + 1] = id end
    for _, id in ipairs(ns.KNOWN_ITEMS or {}) do items[#items + 1] = id end
    local auras = ns.PlayerAuras()
    ns.CorrectBounced(auras)
    return ns.BarPlan(bag, ns.ActiveBuffs(auras, items), WeaponState())
end

---------------------------------------------------------------------------
-- Leiste
---------------------------------------------------------------------------
local bar, buttons, labels = nil, {}, {}
local pending = false

local function InCombat() return InCombatLockdown and InCombatLockdown() end

local function SavePosition()
    local p, _, rp, x, y = bar:GetPoint()
    B().point = { p or "CENTER", rp or "CENTER", x or 0, y or 0 }
end

local function PlacePosition()
    bar:ClearAllPoints()
    local pt = B().point
    if type(pt) == "table" then
        bar:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
    else
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
    end
end

local function ButtonTooltip(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID) else GameTooltip:SetHyperlink("item:" .. self.itemID) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(self.row == "weapon" and L["Click: apply to your main hand"] or L["Click: use"], .5, .8, 1)
    GameTooltip:Show()
end

local function Button(i)
    local b = buttons[i]
    if b then return b end
    b = CreateFrame("Button", "BuffBazaarBarButton" .. i, bar, "SecureActionButtonTemplate")
    b:SetSize(BTN, BTN)
    b:RegisterForClicks("AnyUp", "AnyDown")
    -- aussehen wie ein Gegenstand in der Tasche: Symbol, Taschenplatz-Rahmen, Qualitaetsrand, Klick- und
    -- Hover-Effekt aus den Blizzard-Texturen
    b.icon = b:CreateTexture(nil, "BORDER")
    b.icon:SetAllPoints()
    local normal = b:CreateTexture(nil, "ARTWORK")
    normal:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    normal:SetSize(BTN * 64 / 37, BTN * 64 / 37)
    normal:SetPoint("CENTER", 0, -1)
    b:SetNormalTexture(normal)
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    b.border:SetAllPoints()
    b.border:Hide()
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetJustifyH("RIGHT")
    b.count:SetPoint("BOTTOMRIGHT", -3, 2)
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints()
    -- Restzeit des Buffs, der gleich auslaeuft (ueber dem Abklingzeit-Schatten)
    local over = CreateFrame("Frame", nil, b)
    over:SetAllPoints()
    over:SetFrameLevel((b.cd:GetFrameLevel() or b:GetFrameLevel() or 1) + 1)
    b.timer = over:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.timer:SetPoint("TOP", 0, -2)
    b.timer:SetTextColor(1, 0.82, 0)
    b:SetScript("OnEnter", ButtonTooltip)
    -- Klick merken: meldet das Spiel gleich "Ein mächtigerer Zauber ist aktiv", lernen wir daraus
    b:HookScript("PostClick", function(self) ns.lastBarClick = { id = self.itemID, t = Now() } end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    buttons[i] = b
    return b
end

local function Label(i)
    local fs = labels[i]
    if fs then return fs end
    fs = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetJustifyH("LEFT")
    fs:SetWidth(LABEL_W)
    labels[i] = fs
    return fs
end

-- "1:45", unter einer Minute "45"
local function LeftText(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    if sec < 60 then return tostring(sec) end
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end
ns.BarLeftText = LeftText

local function UpdateTimers()
    local now = Now()
    for _, b in ipairs(buttons) do
        if b.expires and b:IsShown() then
            local left = b.expires - now
            if left > 0 then b.timer:SetText(LeftText(left)) else b.timer:SetText("") end
        end
    end
end

local function UpdateCooldowns()
    if not bar then return end
    local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    for _, b in ipairs(buttons) do
        if b:IsShown() and b.itemID and f and b.cd.SetCooldown then
            local start, dur = f(b.itemID)
            if start and dur and dur > 1.5 then b.cd:SetCooldown(start, dur) else b.cd:SetCooldown(0, 0) end
        end
    end
end

local function SetVisibility(show)
    -- im Kampf ausblenden: per Zustandstreiber (das darf eine Leiste mit Klick-Knoepfen auch im Kampf)
    if show then
        if RegisterStateDriver then RegisterStateDriver(bar, "visibility", "[combat] hide; show") else bar:Show() end
    else
        if UnregisterStateDriver then UnregisterStateDriver(bar, "visibility") end
        bar:Hide()
    end
end

function ns.UpdateBuffBar()
    if not bar or not B() then return end
    if InCombat() then pending = true return end
    pending = false
    local cfg = B()
    bar:SetScale(math.max(0.5, math.min(2, cfg.scale or 1)))
    bar:EnableMouse(not cfg.locked)
    if not cfg.enabled then SetVisibility(false) return end

    local plan = ns.CurrentBarPlan()
    local n, li, y, width = 0, 0, -PAD, 0
    for _, r in ipairs(ROWS) do
        local list = plan[r]
        if #list > 0 then
            li = li + 1
            local fs = Label(li)
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", bar, "TOPLEFT", PAD + 2, y - BTN / 2)
            fs:SetText(ROW_LABEL[r])
            fs:Show()
            local x = PAD + LABEL_W
            for _, e in ipairs(list) do
                n = n + 1
                local b = Button(n)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", bar, "TOPLEFT", x, y)
                b.itemID, b.row = e.id, r
                b:SetAttribute("type", "item")
                b:SetAttribute("item", "item:" .. e.id)
                b:SetAttribute("target-slot", r == "weapon" and MAIN_HAND or nil)
                -- Rollen wirken sonst auf dein freundliches Ziel: immer dich selbst buffen
                b:SetAttribute("unit", r ~= "weapon" and "player" or nil)
                b.icon:SetTexture(e.icon or 134400)
                local q = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[e.quality or 1]
                -- wie in der Tasche: farbiger Rand erst ab "selten" (gruen)
                if q and (e.quality or 1) > 1 then
                    b.border:SetVertexColor(q.r, q.g, q.b)
                    b.border:Show()
                else
                    b.border:Hide()
                end
                b.count:SetText(e.count > 1 and e.count or "")
                b.expires = e.left and (Now() + e.left) or nil
                b.timer:SetText(e.left and LeftText(e.left) or "")
                b:Show()
                x = x + BTN + GAP
            end
            width = math.max(width, x - GAP + PAD)
            y = y - BTN - ROW_GAP
        end
    end
    for i = n + 1, #buttons do buttons[i]:Hide() buttons[i].itemID = nil buttons[i].expires = nil end
    for i = li + 1, #labels do labels[i]:Hide() end

    if n == 0 then
        if cfg.locked and cfg.hideEmpty ~= false then SetVisibility(false) return end
        -- leer, aber entsperrt: Platzhalter zum Verschieben
        bar.hint:SetText(L["Buff bar – drag to move"])
        bar.hint:Show()
        bar:SetSize(math.max(160, (bar.hint:GetStringWidth() or 140) + 20), 26)
    else
        bar.hint:Hide()
        bar:SetSize(width, -y - ROW_GAP + PAD + 2)
    end
    bar.unlockMark:SetShown(not cfg.locked)
    SetVisibility(true)
    UpdateCooldowns()
end

-- waagrechter Verlauf in Gold von Deckkraft a1 nach a2 (neue und alte Client-API, sonst einfarbig)
local function GoldFade(tex, a1, a2)
    local r, g, b = 0.95, 0.75, 0.2
    tex:SetColorTexture(1, 1, 1, 1)
    if CreateColor and pcall(tex.SetGradient, tex, "HORIZONTAL", CreateColor(r, g, b, a1), CreateColor(r, g, b, a2)) then
        return
    end
    if tex.SetGradientAlpha and pcall(tex.SetGradientAlpha, tex, "HORIZONTAL", r, g, b, a1, r, g, b, a2) then
        return
    end
    tex:SetColorTexture(r, g, b, math.max(a1, a2) * 0.7)
end

function ns.CreateBuffBar()
    if bar then return bar end
    bar = CreateFrame("Frame", "BuffBazaarBar", UIParent, "SecureHandlerStateTemplate")
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function(self) if not B().locked then self:StartMoving() end end)
    bar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() SavePosition() end)
    bar:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            B().locked = true
            ns.Print(L["Buff bar locked. Unlock it in the settings or with /bazaar bar unlock."])
            ns.UpdateBuffBar()
        end
    end)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.05, 0.04, 0.45)
    -- goldene Linie unten, die zu den Raendern hin ausblendet
    local left = bar:CreateTexture(nil, "BORDER")
    left:SetPoint("BOTTOMLEFT", 2, 2)
    left:SetPoint("BOTTOMRIGHT", bar, "BOTTOM", 0, 2)
    left:SetHeight(2)
    GoldFade(left, 0, 1)
    local right = bar:CreateTexture(nil, "BORDER")
    right:SetPoint("BOTTOMLEFT", bar, "BOTTOM", 0, 2)
    right:SetPoint("BOTTOMRIGHT", -2, 2)
    right:SetHeight(2)
    GoldFade(right, 1, 0)
    bar.hint = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.hint:SetPoint("CENTER")
    bar.unlockMark = bar:CreateTexture(nil, "OVERLAY")
    bar.unlockMark:SetPoint("TOPLEFT", -1, 1)
    bar.unlockMark:SetPoint("BOTTOMRIGHT", 1, -1)
    bar.unlockMark:SetColorTexture(0.3, 0.6, 1, 0.12)
    bar:SetScript("OnEnter", function(self)
        if B().locked then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Buff Bazaar – " .. L["Buff bar"])
        GameTooltip:AddLine(L["Drag: move – right-click: lock"], 1, 1, 1)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", GameTooltip_Hide)
    PlacePosition()
    bar:Hide()
    return bar
end

function ns.ResetBuffBarPosition()
    if InCombat() then return end
    B().point = false
    if bar then PlacePosition() end
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local queued = false
local function Queue()
    if queued or not bar then return end
    queued = true
    C_Timer.After(0.3, function() queued = false ns.UpdateBuffBar() end)
end
ns.QueueBuffBar = Queue

ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
pcall(ev.RegisterEvent, ev, "UNIT_AURA")
pcall(ev.RegisterEvent, ev, "UNIT_INVENTORY_CHANGED")
pcall(ev.RegisterEvent, ev, "BAG_UPDATE_COOLDOWN")
pcall(ev.RegisterEvent, ev, "UI_ERROR_MESSAGE")

-- "Ein mächtigerer Zauber ist aktiv" kurz nach einem Klick in der Leiste?
local BOUNCED_WORDS = { "more powerful", "mächtigerer" }
function ns.OnBarError(message)
    local click = ns.lastBarClick
    if not click or not click.id or Now() - click.t > 2 or type(message) ~= "string" then return false end
    local low = message:lower()
    local hit = (SPELL_FAILED_AURA_BOUNCED and message == SPELL_FAILED_AURA_BOUNCED) or false
    for _, w in ipairs(BOUNCED_WORDS) do if low:find(w, 1, true) then hit = true end end
    if not hit then return false end
    ns.lastBarClick = nil
    -- welche Buffs mit derselben Wirkung sind gerade aktiv? Genau die merken
    local eff = ns.Effect(click.id)
    if not eff then return true end
    local items = {}
    if ns.BagItems then ns.BagItems(function(id) items[#items + 1] = id end) end
    local blockers = {}
    for _, a in ipairs(ns.ActiveBuffs(ns.PlayerAuras(), items)) do
        -- "mächtiger" heisst: mindestens so stark wie der Gegenstand
        if a.kind == eff.kind and a.src ~= "food" and a.amount >= (eff.amount or 0) then blockers[#blockers + 1] = a end
    end
    local new = ns.MarkBounced(click.id, blockers)
    if #new > 0 then
        local d = ns.ItemData(click.id)
        local names = {}
        for _, a in ipairs(new) do names[#names + 1] = a.name or ("#" .. tostring(a.spellId)) end
        ns.Print(ns.Subst(L["Noted: {item} does not work together with {buffs} – the bar hides it while that is active."],
            { item = d and d.name or ("#" .. click.id), buffs = table.concat(names, ", ") }))
        Queue()
    end
    return true
end

ev:SetScript("OnEvent", function(_, event, unit, message)
    if event == "UI_ERROR_MESSAGE" then
        -- Argumente: (Fehlertyp, Text); aeltere Clients nur (Text)
        ns.OnBarError(type(message) == "string" and message or unit)
        return
    end
    if event == "PLAYER_LOGIN" then
        ns.CreateBuffBar()
        Queue()
    elseif event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED" then
        if unit == "player" then Queue() end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        UpdateCooldowns()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then ns.UpdateBuffBar() else Queue() end
    else
        Queue()
    end
end)

-- Restzeiten laufen ab, ohne dass ein Ereignis kommt: alle 10 s nachsehen
-- und die angezeigten Restzeiten jede Viertelsekunde weiterzaehlen
local tick, timerTick = 0, 0
ev:SetScript("OnUpdate", function(_, dt)
    tick = tick + (dt or 0)
    timerTick = timerTick + (dt or 0)
    if timerTick >= 0.25 then
        timerTick = 0
        if bar and bar:IsShown() then UpdateTimers() end
    end
    if tick >= 10 then tick = 0 Queue() end
end)

---------------------------------------------------------------------------
-- Warnung "Buff fehlt": beim Betreten eines Dungeons/Raids und beim Bereitschaftscheck
---------------------------------------------------------------------------
-- Was fehlt? { { row, label, inBag }, ... } – Elixier/Flaeschchen, Buff-Essen und Waffenoel, wenn keins wirkt;
-- Rollen nur, wenn eine staerkere in der Tasche ist (Klassen-Buffs ersetzen sie oft)
function ns.MissingBuffs(plan, active, weapon)
    local rowsCfg = (B() and B().rows) or {}
    local hasElixir = false
    for _, a in ipairs(active or {}) do
        if a.src == "elixir" or a.src == "flask" then hasElixir = true end
    end
    local out = {}
    local function add(row, missing)
        if missing and rowsCfg[row] ~= false then
            out[#out + 1] = { row = row, label = ROW_LABEL[row], inBag = #((plan and plan[row]) or {}) > 0 }
        end
    end
    add("elixir", not hasElixir)
    add("scroll", #((plan and plan.scroll) or {}) > 0)
    add("food", not (active and active.wellFed))
    add("weapon", not (weapon and weapon.active))
    return out
end

-- Text der Warnung: was du dabei hast (benutzen!) und was gar nicht dabei ist (nur Elixier und Essen)
function ns.MissingText(missing)
    local have, none = {}, {}
    for _, m in ipairs(missing) do
        if m.inBag then have[#have + 1] = m.label
        elseif m.row == "elixir" or m.row == "food" then none[#none + 1] = m.label end
    end
    local text
    if #have > 0 then text = L["Missing buffs"] .. ": " .. table.concat(have, ", ") end
    if #none > 0 then
        local part = L["Not in your bags"] .. ": " .. table.concat(none, ", ")
        text = text and (text .. " – " .. part) or part
    end
    return text, #have > 0
end

local function FlashBar()
    if not bar or not bar:IsShown() then return end
    if not bar.flash then
        bar.flash = bar:CreateTexture(nil, "OVERLAY")
        bar.flash:SetAllPoints()
        bar.flash:SetColorTexture(1, 0.45, 0.1, 0.35)
    end
    local n = 0
    local function step()
        n = n + 1
        bar.flash:SetShown(n % 2 == 1)
        if n < 8 then C_Timer.After(0.25, step) else bar.flash:Hide() end
    end
    step()
end

function ns.CheckMissingBuffs(manual)
    if not ns.S or (ns.S.warnMissing == false and not manual) then return end
    if InCombat() then return end
    local bag = BagCounts()
    local items = {}
    for id in pairs(bag) do items[#items + 1] = id end
    for _, id in ipairs(ns.KNOWN_ITEMS or {}) do items[#items + 1] = id end
    local active, weapon = ns.ActiveBuffs(ns.PlayerAuras(), items), WeaponState()
    local text, urgent = ns.MissingText(ns.MissingBuffs(ns.BarPlan(bag, active, weapon), active, weapon))
    if not text then
        if manual then ns.Print(L["All buffs are active."]) end
        return
    end
    ns.Print(text)
    if urgent then
        local shown = false
        if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] then
            shown = pcall(RaidNotice_AddMessage, RaidWarningFrame, "Buff Bazaar: " .. text, ChatTypeInfo["RAID_WARNING"])
        end
        if not shown and UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(text, 1, 0.5, 0.1) end
        if ns.S.warnSound ~= false and PlaySound then
            pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
        end
        FlashBar()
    end
end

local warn = CreateFrame("Frame")
pcall(warn.RegisterEvent, warn, "PLAYER_ENTERING_WORLD")
pcall(warn.RegisterEvent, warn, "READY_CHECK")
warn:SetScript("OnEvent", function(_, event)
    if event == "READY_CHECK" then
        ns.CheckMissingBuffs()
        return
    end
    -- in einen Dungeon/Raid gekommen: kurz warten, bis Auren und Taschen geladen sind
    local inInstance, kind = false, nil
    if IsInInstance then inInstance, kind = IsInInstance() end
    if inInstance and (kind == "party" or kind == "raid") then
        C_Timer.After(4, function() ns.CheckMissingBuffs() end)
    end
end)
