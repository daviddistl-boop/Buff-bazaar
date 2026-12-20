-- Buff Bazaar – Tests ausserhalb des Spiels
-- Aufruf im Addon-Ordner:  lua5.1 tests/run.lua
-- Bildet die benoetigten WoW- und OneForAll-Schnittstellen nach, laedt alle Dateien wie die .toc
-- und prueft das Lesen der Wirkungen (Deutsch und Englisch), die Liste und die Anmeldung bei OneForAll.

-- auch mit neuerem Lua (5.2+) lauffaehig, WoW selbst nutzt 5.1
unpack = unpack or table.unpack

local failures, passed = 0, 0
local function eq(name, got, want)
    if got == want then
        passed = passed + 1
    else
        failures = failures + 1
        print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want)))
    end
end

---------------------------------------------------------------------------
-- WoW-Nachbau
---------------------------------------------------------------------------
local function Mock()
    local o = { scripts = {}, shown = true, children = {}, events = {} }
    return setmetatable(o, { __index = function(t, k)
        local fns = {
            CreateFontString = function() return Mock() end,
            CreateTexture = function() return Mock() end,
            SetScript = function(self, n, f) self.scripts[n] = f end,
            HookScript = function(self, n, f) self.scripts[n] = f end,
            GetScript = function(self, n) return self.scripts[n] end,
            IsVisible = function(self) return self.shown end,
            IsShown = function(self) return self.shown end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            SetShown = function(self, v) self.shown = v end,
            GetWidth = function() return 600 end,
            GetChecked = function(self) return self.checked end,
            SetChecked = function(self, v) self.checked = v end,
            SetText = function(self, v) self.text = v end,
            GetText = function(self) return self.text end,
            RegisterEvent = function(self, e) self.events[e] = true end,
        }
        if fns[k] then return fns[k] end
        -- Methoden (Grossbuchstabe) tun nichts, Felder (klein) gibt es nicht
        if type(k) == "string" and k:match("^%u") then return function() end end
        return nil
    end })
end

local frames = {}
function CreateFrame(kind, name, parent, template)
    local f = Mock()
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end

UIParent = Mock()
function PanelTemplates_SetTab() end
function hooksecurefunc(a, b, c)
    local t, name, fn = _G, a, b
    if type(a) == "table" then t, name, fn = a, b, c end
    local orig = t[name]
    t[name] = function(...) local r = { orig(...) } fn(...) return unpack(r) end
end
GameTooltip = Mock()
GameTooltip_Hide = function() end
UISpecialFrames = {}
tinsert = table.insert
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
time = os.time
-- Zeitgeber sammeln und erst bei RunTimers() ausfuehren (wie im Spiel: nicht sofort)
local timers = {}
C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
function RunTimers(rounds)
    for _ = 1, rounds or 20 do
        if #timers == 0 then return end
        local now = timers
        timers = {}
        for _, f in ipairs(now) do f() end
    end
end
SlashCmdList = {}
NUM_BAG_SLOTS = 4
print_buffer = {}
local realPrint = print
print = function(...) print_buffer[#print_buffer + 1] = table.concat({ ... }, " ") end

function UnitLevel() return 60 end
function UnitClass() return "Krieger", "WARRIOR" end
function GetRealmName() return "Testrealm" end
function UnitFactionGroup() return "Alliance" end
function GetLocale() return LOCALE_UNDER_TEST end

-- Gegenstaende: id -> { name, classID, subClassID, minLevel, tooltip = { lines } }
StaticPopupDialogs = {}
ITEMS = {}
C_Item = {
    GetItemInfo = function(id)
        local d = ITEMS[id]
        if not d then return nil end
        return d.name, "|Hitem:" .. id .. "|h[" .. d.name .. "]|h", 1, 1, d.minLevel or 1, "", "", 20, "", 134400, 0, d.classID or 0, d.subClassID or 1
    end,
    GetItemInfoInstant = function(id)
        local d = ITEMS[id]
        if not d then return nil end
        return id, "", "", "", 134400, d.classID or 0, d.subClassID or 1
    end,
    GetItemCount = function(id, bank)
        if OWNED and OWNED[id] then return bank and OWNED[id][2] or OWNED[id][1] end
        return id == 13446 and 3 or 0
    end,
    RequestLoadItemDataByID = function() end,
}
C_TooltipInfo = {
    GetItemByID = function(id)
        local d = ITEMS[id]
        local lines = { { leftText = d.name } }
        for _, t in ipairs(d.tooltip or {}) do lines[#lines + 1] = { leftText = t } end
        return { lines = lines }
    end,
}
C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemID = function() end }

-- Auctionator-Nachbau: feste Preise
AUCTIONATOR_PRICES = {}
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id) return AUCTIONATOR_PRICES[id] end } } }

---------------------------------------------------------------------------
-- OneForAll-Nachbau nach docs/OneForAll_API.md (prueft die Felder wie beschrieben)
---------------------------------------------------------------------------
local registered, bar = {}, {}
OneForAll_API = {
    version = 1,
    RegisterPanel = function(p)
        if type(p.addon) ~= "string" then return false, "addon" end
        if type(p.key) ~= "string" or not p.key:match("^[%w_]+$") or #p.key > 40 then return false, "key" end
        if type(p.label) ~= "string" or #p.label < 1 or #p.label > 40 then return false, "label" end
        if p.desc and #p.desc > 120 then return false, "desc too long" end
        if not p.create and not p.settings then return false, "create or settings" end
        if p.settings then
            if #p.settings > 200 then return false, "too many rows" end
            for i, r in ipairs(p.settings) do
                local t = r.type
                if t == "text" and #r.text > 600 then return false, "settings[" .. i .. "]: text too long" end
                if t ~= "heading" and t ~= "text" and t ~= "custom" then
                    if type(r.label) ~= "string" or #r.label > 60 then return false, "settings[" .. i .. "]: label" end
                    if r.desc and #r.desc > 120 then return false, "settings[" .. i .. "]: desc" end
                    if r.tooltip and #r.tooltip > 400 then return false, "settings[" .. i .. "]: tooltip" end
                    if t ~= "button" and (type(r.get) ~= "function" or type(r.set) ~= "function") then
                        return false, "settings[" .. i .. "]: get/set"
                    end
                    if t == "button" and type(r.onClick) ~= "function" then return false, "settings[" .. i .. "]: onClick" end
                    if t == "dropdown" and (#r.values < 1 or #r.values > 40) then return false, "settings[" .. i .. "]: values" end
                end
            end
        end
        registered[p.key] = p
        return true
    end,
    RegisterInfoBarElement = function(e)
        if not e.key:match("^[%w_]+$") then return false, "key" end
        bar[e.key] = e
        return true
    end,
    RefreshPanel = function() end,
    RefreshInfoBarElement = function() end,
    OpenPanel = function(key) return registered[key] ~= nil end,
    GetRecipes = function(prof)
        if prof ~= "Alchemy" then return nil end
        return {
            { profession = "Alchemy", itemID = 247755, name = "Elixir of Minor Force", category = "Elixirs" },
            { profession = "Alchemy", itemID = 999001, name = "Transmute", category = "Transmutes" },
        }
    end,
}

---------------------------------------------------------------------------
-- Addon laden
---------------------------------------------------------------------------
local function LoadAddon()
    local ns = {}
    local toc = io.open("BuffBazaar.toc"):read("*a")
    for file in toc:gmatch("\n([%w_]+%.lua)") do
        local chunk = assert(loadfile(file))
        chunk("BuffBazaar", ns)
    end
    return ns
end

local function Fire(event, ...)
    for _, f in ipairs(frames) do
        if rawget(f, "events") and f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

---------------------------------------------------------------------------
-- 1. Wirkungen lesen (Englisch)
---------------------------------------------------------------------------
LOCALE_UNDER_TEST = "enUS"
SPELL_STAT1_NAME, SPELL_STAT2_NAME, SPELL_STAT3_NAME, SPELL_STAT4_NAME, SPELL_STAT5_NAME =
    "Strength", "Agility", "Stamina", "Intellect", "Spirit"
ITEM_SPELL_TRIGGER_ONUSE = "Use:"
ARMOR = "Armor"
local ns
-- Blizzard-Tabellen nie neu zuweisen (Taint: das Spiel blockiert sonst z. B. das Benutzen aus den Taschen)
local PROTECTED = { "StaticPopupDialogs", "UISpecialFrames", "SlashCmdList", "GameTooltip", "ITEM_QUALITY_COLORS" }
local realGlobals, reassigned = {}, {}
for _, k in ipairs(PROTECTED) do realGlobals[k] = rawget(_G, k) rawset(_G, k, nil) end
setmetatable(_G, {
    __index = function(_, k) return realGlobals[k] end,
    __newindex = function(t, k, v)
        if realGlobals[k] ~= nil then reassigned[#reassigned + 1] = k end
        rawset(t, k, v)
    end,
})
ns = LoadAddon()
setmetatable(_G, nil)
for _, k in ipairs(PROTECTED) do if rawget(_G, k) == nil then rawset(_G, k, realGlobals[k]) end end
eq("no Blizzard table reassigned: " .. table.concat(reassigned, ", "), #reassigned, 0)

local en = {
    { "Restores 1050 to 1750 health.", "heal", 1400, "1050-1750" },
    { "Restores 1350 to 2250 mana.", "mana", 1800 },
    { "Restores 1440 to 1760 mana and health.", "heal_mana", 1600 },
    { "Regenerate 12 mana per 5 sec. for 1 hour.", "mp5", 12 },
    { "Increases Rage by 45 to 75.", "rage", 60 },
    { "Increases the player's maximum health by 1200 for 2 hours.", "maxhp", 1200 },
    { "Increases the player's maximum mana by 2000 for 2 hours.", "maxmana", 2000 },
    { "Increases Agility by 25 and chance to get a critical hit by 2% for 1 hour.", "stat:agi", 25 },
    { "Increases your Strength by 25 for 1 hour.", "stat:str", 25 },
    { "Increases Agility by 17 for 30 min.", "stat:agi", 17 },
    { "Increases Stamina by 8 for 30 min.", "stat:sta", 8 },
    { "Increases attack power by 35 for 1 hour.", "ap", 35 },
    { "Increases spell damage by up to 35 for 1 hour.", "sp", 35 },
    { "Increases spell fire damage by up to 40 for 30 min.", "sp:fire", 40 },
    { "Increases damage done by magical spells and effects by up to 150 for 2 hours.", "sp", 150 },
    { "Increases healing done by spells and effects by up to 50 for 30 min.", "healing", 50 },
    { "Increases armor by 450 for 1 hour.", "armor", 450 },
    { "Increases Armor by 60 for 30 min.", "armor", 60 },
    { "Absorbs 1950 to 3250 fire damage. Lasts 1 hour.", "absorb:fire", 2600 },
    { "Increases resistance to all schools of magic by 25 for 2 hours.", "resist:all", 25 },
    { "Increases Fire Resistance by 25 for 1 hour.", "resist:fire", 25 },
    { "Allows the imbiber to breathe water for 1 hour.", "other", 0 },
}
for i, c in ipairs(en) do
    local kind, amount, show = ns.ParseEffect(c[1])
    eq("en" .. i .. " kind (" .. c[1] .. ")", kind, c[2])
    eq("en" .. i .. " amount", amount, c[3])
    if c[4] then eq("en" .. i .. " show", show, c[4]) end
end

---------------------------------------------------------------------------
-- 2. Wirkungen lesen (Deutsch)
---------------------------------------------------------------------------
LOCALE_UNDER_TEST = "deDE"
SPELL_STAT1_NAME, SPELL_STAT2_NAME, SPELL_STAT3_NAME, SPELL_STAT4_NAME, SPELL_STAT5_NAME =
    "Stärke", "Beweglichkeit", "Ausdauer", "Intelligenz", "Willenskraft"
ITEM_SPELL_TRIGGER_ONUSE = "Benutzen:"
ARMOR = "Rüstung"
STRING_SCHOOL_FIRE = "Feuer"
local nsDE = LoadAddon()
local de = {
    { "Stellt 1050 bis 1750 Punkt(e) Gesundheit wieder her.", "heal", 1400 },
    { "Stellt 1.350 bis 2.250 Punkt(e) Mana wieder her.", "mana", 1800 },
    { "Stellt 1440 bis 1760 Punkt(e) Mana und Gesundheit wieder her.", "heal_mana", 1600 },
    { "Stellt 1 Std. lang alle 5 Sek. 12 Mana wieder her.", "mp5", 12 },
    { "Erhöht Wut um 45 bis 75.", "rage", 60 },
    { "Erhöht die maximale Gesundheit des Spielers 2 Std. lang um 1200.", "maxhp", 1200 },
    { "Erhöht Beweglichkeit 1 Std. lang um 25 und die kritische Trefferchance um 2%.", "stat:agi", 25 },
    { "Erhöht Stärke um 25 für 1 Std.", "stat:str", 25 },
    { "Erhöht Intelligenz um 18 für 1 Std.", "stat:int", 18 },
    { "Erhöht Angriffskraft um 35 für 1 Std.", "ap", 35 },
    { "Erhöht den Feuerzauberschaden um bis zu 40 für 30 Min.", "sp:fire", 40 },
    { "Erhöht durch Zauber und magische Effekte verursachten Schaden um bis zu 150 für 2 Std.", "sp", 150 },
    { "Erhöht Rüstung um 60 für 30 Min.", "armor", 60 },
    { "Absorbiert 1950 bis 3250 Feuerschaden. Hält 1 Std. lang an.", "absorb:fire", 2600 },
    { "Erhöht Feuerwiderstand um 25 für 1 Std.", "resist:fire", 25 },
    { "Ermöglicht es dem Trinkenden, 1 Std. lang unter Wasser zu atmen.", "other", 0 },
}
for i, c in ipairs(de) do
    local kind, amount = nsDE.ParseEffect(c[1])
    eq("de" .. i .. " kind (" .. c[1] .. ")", kind, c[2])
    eq("de" .. i .. " amount", amount, c[3])
end
local deEnh = {
    { "Erhöht den Schaden einer scharfen Waffe 30 Min. lang um 8.", "weapon", "wdamage", 8 },
    { "Erhöht die kritische Trefferchance einer Nahkampf- oder Distanzwaffe 30 Min. lang um 2%.", "weapon", "crit", 2 },
    { "Erhöht den Zauberschaden der Waffe um bis zu 36 und die kritische Trefferchance von Zaubern um 1%.", "weapon", "sp", 36 },
    { "Stellt alle 5 Sek. 12 Mana wieder her und erhöht die Heilung um bis zu 25.", "weapon", "mp5", 12 },
    { "Erhöht dauerhaft den Rüstungswert eines an Brust, Beinen, Händen oder Füßen getragenen Gegenstands um 40.", "armorkit", "armor", 40 },
    { "Bringt einen dauerhaften Dorn an Eurem Schild an, der jedes Mal 20 bis 30 Schaden verursacht, wenn Ihr damit blockt.", "shield", "spike", 25 },
}
for i, c in ipairs(deEnh) do
    local kind, amount = nsDE.ParseEffect(c[1], c[2])
    eq("de enh" .. i .. " kind", kind, c[3])
    eq("de enh" .. i .. " amount", amount, c[4])
end
eq("de enhance type kit", nsDE.EnhanceType("Robustes Rüstungsset", ""), "armorkit")
eq("de enhance type stone", nsDE.EnhanceType("Verdichteter Wetzstein", ""), "weapon")
eq("de enhance type spike", nsDE.EnhanceType("Thoriumschildstachel", ""), "shield")
eq("de label stones", nsDE.GroupLabel("weapon/wdamage"), "Waffenschaden (Wetz- und Gewichtssteine)")
eq("de label oil", nsDE.GroupLabel("weapon/sp"), "Waffe: Zauberschaden")
local durations = {
    { "Increases Agility by 25 and chance to get a critical hit by 2% for 1 hour.", 3600 },
    { "Increases Agility by 17 for 30 min.", 1800 },
    { "Regenerate 12 mana per 5 sec. for 1 hour.", 3600 },
    { "Increases the player's maximum health by 1200 for 2 hours.", 7200 },
    { "Increases run speed by 50% for 15 sec.", 15 },
    { "Restores 1050 to 1750 health.", nil },
    { "Permanently increase the armor value of an item worn on the chest, legs, hands or feet by 40.", -1 },
    { "While applied to target weapon it increases spell damage by up to 36. Lasts for 30 minutes.", 1800 },
    { "Erhöht Beweglichkeit 1 Std. lang um 25.", 3600 },
    { "Erhöht Beweglichkeit 1 Stunde lang um 25.", 3600 },
    { "Erhöht die maximale Gesundheit 2 Stunden lang um 1200.", 7200 },
    { "Erhöht Intelligenz um 18. Hält 1 Stunde an.", 3600 },
    { "Erhöht Stärke um 8 für 30 Minuten.", 1800 },
    { "Erhöht das Lauftempo 15 Sekunden lang um 50%.", 15 },
    { "Increases Strength by 25 for 1h.", 3600 },
    { "Erhöht die Angriffskraft 30 Sek. lang um 28. (2 Min. Abklingzeit)", 30 },
    { "Increases attack power by 28 for 30 sec. (2 Min Cooldown)", 30 },
    { "Stellt 455 bis 585 Gesundheit wieder her. (2 Min. Abklingzeit)", nil },
    { "Stellt 1 Std. lang alle 5 Sek. 12 Mana wieder her.", 3600 },
    { "Erhöht Stärke um 8 für 30 Min.", 1800 },
    { "Erhöht dauerhaft den Rüstungswert um 40.", -1 },
    { "Absorbiert 1950 bis 3250 Feuerschaden. Hält 1 Std. lang an.", 3600 },
}
for i, c in ipairs(durations) do eq("duration " .. i .. " (" .. c[1] .. ")", nsDE.ParseDuration(c[1]), c[2]) end
eq("format hr", nsDE.FormatDuration(7200), "2 Std.")
eq("format min", nsDE.FormatDuration(1800), "30 Min.")
eq("format perm", nsDE.FormatDuration(-1), "dauerhaft")
eq("format none", nsDE.FormatDuration(nil), "")
eq("de label", nsDE.GroupLabel("absorb:fire"), "Feuerschutz")
eq("de type", nsDE.TYPE_LABEL.scroll, "Rolle")

---------------------------------------------------------------------------
-- 3. Ganzer Ablauf: Laden, OneForAll-Anmeldung, Liste (Krieger, Level 60, Englisch)
---------------------------------------------------------------------------
LOCALE_UNDER_TEST = "enUS"
SPELL_STAT1_NAME, SPELL_STAT2_NAME, SPELL_STAT3_NAME, SPELL_STAT4_NAME, SPELL_STAT5_NAME =
    "Strength", "Agility", "Stamina", "Intellect", "Spirit"
ITEM_SPELL_TRIGGER_ONUSE = "Use:"
ARMOR = "Armor"
STRING_SCHOOL_FIRE = nil
frames = {}
registered, bar = {}, {}
BuffBazaarDB = nil

ITEMS = {
    [13446] = { name = "Major Healing Potion", subClassID = 1, minLevel = 45, tooltip = { "Use: Restores 1050 to 1750 health." } },
    [3928]  = { name = "Superior Healing Potion", subClassID = 1, minLevel = 35, tooltip = { "Use: Restores 700 to 900 health." } },
    [1710]  = { name = "Greater Healing Potion", subClassID = 1, minLevel = 21, tooltip = { "Use: Restores 455 to 585 health." } },
    [118]   = { name = "Minor Healing Potion", subClassID = 1, minLevel = 1, tooltip = { "Use: Restores 70 to 90 health." } },
    [13444] = { name = "Major Mana Potion", subClassID = 1, minLevel = 49, tooltip = { "Use: Restores 1350 to 2250 mana." } },
    [10309] = { name = "Scroll of Agility IV", subClassID = 0, minLevel = 50, tooltip = { "Use: Increases Agility by 17 for 30 min." } },
    [3012]  = { name = "Scroll of Agility", subClassID = 0, minLevel = 10, tooltip = { "Use: Increases Agility by 5 for 30 min." } },
    [10308] = { name = "Scroll of Intellect IV", subClassID = 0, minLevel = 50, tooltip = { "Use: Increases Intellect by 16 for 30 min." } },
    [13452] = { name = "Elixir of the Mongoose", subClassID = 2, minLevel = 46, tooltip = { "Use: Increases Agility by 25 and chance to get a critical hit by 2% for 1 hour." } },
    [247755] = { name = "Elixir of Minor Force", subClassID = 2, minLevel = 1, tooltip = { "Use: Increases Strength by 4 for 1 hour." } },
    [999001] = { name = "Arcanite Bar", classID = 7, subClassID = 7, tooltip = {} },
    [13510] = { name = "Flask of the Titans", subClassID = 3, minLevel = 50, tooltip = { "Use: Increases the player's maximum health by 1200 for 2 hours." } },
    [12404] = { name = "Dense Sharpening Stone", classID = 7, subClassID = 11, minLevel = 35, tooltip = { "Use: Increase sharp weapon damage by 8 for 30 minutes." } },
    [2871]  = { name = "Heavy Sharpening Stone", classID = 7, subClassID = 11, minLevel = 15, tooltip = { "Use: Increase sharp weapon damage by 4 for 30 minutes." } },
    [18262] = { name = "Elemental Sharpening Stone", classID = 7, subClassID = 11, minLevel = 50, tooltip = { "Use: Increase critical chance on a melee or ranged weapon by 2% for 30 minutes." } },
    [20749] = { name = "Brilliant Wizard Oil", subClassID = 6, minLevel = 45, tooltip = { "Use: While applied to target weapon it increases spell damage by up to 36 and increases the critical strike chance of spells by 1%. Lasts for 30 minutes." } },
    [15564] = { name = "Rugged Armor Kit", subClassID = 6, minLevel = 45, tooltip = { "Use: Permanently increase the armor value of an item worn on the chest, legs, hands or feet by 40." } },
    [8173]  = { name = "Thick Armor Kit", subClassID = 6, minLevel = 35, tooltip = { "Use: Permanently increase the armor value of an item worn on the chest, legs, hands or feet by 32." } },
    [12645] = { name = "Thorium Shield Spike", classID = 8, subClassID = 0, minLevel = 50, tooltip = { "Use: Attaches a permanent thorium spike to your shield that deals 20 to 30 damage every time you block with it." } },
    [2459]  = { name = "Swiftness Potion", subClassID = 1, minLevel = 1, tooltip = { "Use: Increases run speed by 50% for 15 sec." } },
}
AUCTIONATOR_PRICES = {
    [13446] = 25000, [3928] = 6000, [1710] = 1500, [118] = 20,
    [13444] = 40000, [10309] = 8000, [3012] = 100, [10308] = 3000, [13452] = 90000,
    [247755] = 500, [13510] = 500000, [2459] = 900,
    [12404] = 3000, [2871] = 400, [18262] = 50000, [20749] = 60000, [15564] = 20000, [8173] = 6000, [12645] = 70000,
}

-- Angelegte Ausruestung: Brust frei, Beine mit Ruestungsset +32, Haende verzaubert, Fuesse leer,
-- Schild ohne Verzauberung, Waffe mit Wetzstein (noch 12 Min.)
Enum = { TooltipDataLineType = { ItemEnchantmentPermanent = 15, ItemEnchantmentTemporary = 16 } }
ENCHANTED_TOOLTIP_LINE = "Enchanted: %s"
EQUIPPED = {
    [5] = { link = "|Hitem:2000::::|h[Chest]|h" },
    [7] = { link = "|Hitem:2001:18:::|h[Legs]|h", enchant = "Reinforced (+32 Armor)" },
    [10] = { link = "|Hitem:2002:927:::|h[Hands]|h", enchant = "+7 Strength" },
    [17] = { link = "|Hitem:2003::::|h[Shield]|h", shield = true },
    [16] = { link = "|Hitem:2004::::|h[Sword]|h", temp = "Sharpened (+8 Damage) (12 min)" },
}
function GetInventoryItemLink(_, slot) return EQUIPPED[slot] and EQUIPPED[slot].link end
function GetWeaponEnchantInfo()
    if EQUIPPED[16] and EQUIPPED[16].temp then return true, 12 * 60000, 0, 1643, false end
    return false
end
C_TooltipInfo.GetInventoryItem = function(_, slot)
    local e = EQUIPPED[slot]
    local lines = { { leftText = "Item" } }
    if e and e.enchant then lines[#lines + 1] = { leftText = "|cff00ff00" .. e.enchant .. "|r", type = 15 } end
    if e and e.temp then lines[#lines + 1] = { leftText = e.temp, type = 16 } end
    return { lines = lines }
end
local realInstant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    if type(id) == "string" and id:find("item:2003") then return 2003, "", "", "", 1, 4, 6 end
    if type(id) == "string" then return 2000, "", "", "", 1, 4, 1 end
    return realInstant(id)
end

ns = LoadAddon()
Fire("ADDON_LOADED", "BuffBazaar")
eq("panel registered", ns.panelRegistered, true)
eq("settings registered", ns.settingsRegistered, true)
eq("infobar registered", ns.infoBarRegistered, true)
eq("main panel label", registered.buffbazaar_main and registered.buffbazaar_main.label, "Buffs & enhancements")

-- Einstellungsseite: jede Zeile lesen und schreiben
for i, r in ipairs(registered.buffbazaar_settings.settings) do
    if r.get then
        local v = r.get()
        r.set(v)
        eq("settings row " .. i .. " roundtrip", r.get(), v)
    end
    if r.enabled then r.enabled() end
end

-- "Nur stärkste": je Gruppe bleibt nur das Staerkste (hier: Major Healing Potion)
local strong = {}
for _, g in ipairs(ns.BuildList().groups) do strong[g.kind] = g end
eq("strongest only: heal entries", #strong.heal.entries, 1)
eq("strongest only: heal kept", strong.heal.entries[1].name, "Major Healing Potion")
eq("strongest only: best still marked", strong.heal.best and strong.heal.best.name, "Major Healing Potion")
-- je Dauer: schwaecher, aber laenger -> bleibt; schwaecher und nicht laenger -> weg
do
    local function E(name, amount, duration, owned)
        return { name = name, amount = amount, duration = duration, usable = true, price = 100, owned = owned or 0, incoming = 0 }
    end
    local kept = {}
    for _, e in ipairs(ns.StrongestOnly({
        E("strong 30m", 8, 1800), E("long 1h", 5, 3600), E("weak 30m", 3, 1800), E("weak 30m owned", 3, 1800, 2),
        E("short 2m", 10, 120), { name = "later", amount = 12, duration = 1800, usable = false, owned = 0, incoming = 0 },
    })) do kept[e.name] = true end
    eq("dur: strongest kept", kept["strong 30m"], true)
    eq("dur: longer weaker kept", kept["long 1h"], true)
    eq("dur: weaker same duration dropped", kept["weak 30m"], nil)
    eq("dur: owned kept", kept["weak 30m owned"], true)
    eq("dur: strongest short kept", kept["short 2m"], true)
    eq("dur: higher level kept", kept["later"], true)
end
ns.S.strongestOnly = false

local data = ns.BuildList()
local byKind = {}
for _, g in ipairs(data.groups) do byKind[g.kind] = g end
eq("no mana for warrior", byKind.mana, nil)
eq("no intellect for warrior", byKind["stat:int"], nil)
eq("heal group", byKind.heal ~= nil, true)
eq("best heal", byKind.heal.best.name, "Major Healing Potion")
-- 50 %-Grenze: Major 1400 -> mind. 700; Superior 800 (7.5c/pt) vs Major (17.9c/pt) -> Superior
eq("value heal", byKind.heal.value.name, "Superior Healing Potion")
eq("best agi", byKind["stat:agi"].best.name, "Elixir of the Mongoose")
eq("value agi", byKind["stat:agi"].value.name, "Scroll of Agility IV")
eq("scroll type", byKind["stat:agi"].entries[2].type, "scroll")
eq("OFA recipe item found", byKind["stat:str"] and byKind["stat:str"].best.name, "Elixir of Minor Force")
eq("flask as maxhp", byKind.maxhp and byKind.maxhp.best.name, "Flask of the Titans")
eq("other group", byKind.other and byKind.other.entries[1].name, "Swiftness Potion")
eq("owned count", byKind.heal.best.owned, 3)
eq("strongest first", byKind.heal.entries[1].name, "Major Healing Potion")
eq("duration in entry", byKind["stat:agi"].best.duration, 3600)

-- Verstaerkungen
eq("stones group", byKind["weapon/wdamage"] and byKind["weapon/wdamage"].best.name, "Dense Sharpening Stone")
eq("stone type", byKind["weapon/wdamage"].best.type, "weapon")
eq("elemental stone crit", byKind["weapon/crit"] and byKind["weapon/crit"].best.amount, 2)
eq("wizard oil hidden for warrior", byKind["weapon/sp"], nil)
eq("armor kit", byKind["armorkit/armor"] and byKind["armorkit/armor"].best.name, "Rugged Armor Kit")
eq("armor kit value", byKind["armorkit/armor"].value.name, "Thick Armor Kit")
eq("shield spike", byKind["shield/spike"] and byKind["shield/spike"].best.show, "20-30")
eq("stone label", ns.GroupLabel("weapon/wdamage"), "Weapon damage (stones)")
eq("oil label", ns.GroupLabel("weapon/sp"), "Weapon: Spell damage")

-- Angebrachtes beruecksichtigen
local applied = ns.Applied()
eq("kit slot chest free", applied.kits[1].state, "free")
eq("kit slot legs kit", applied.kits[2].state, "kit")
eq("kit slot legs amount", applied.kits[2].amount, 32)
eq("kit slot hands enchanted", applied.kits[3].state, "enchant")
eq("kit slot feet empty", applied.kits[4].state, "empty")
eq("shield free", applied.shield and applied.shield.state, "free")
eq("weapon active", applied.weapon[1] and applied.weapon[1].minutes, 12)
local kitGroup = byKind["armorkit/armor"]
local thick, rugged
for _, e in ipairs(kitGroup.entries) do
    if e.name == "Thick Armor Kit" then thick = e end
    if e.name == "Rugged Armor Kit" then rugged = e end
end
eq("rugged helps chest and legs", rugged.helpSlots, 2)
eq("kits: target = slots you can improve", kitGroup.target, rugged.usable and 2 or 1)
eq("thick helps chest only", thick.helpSlots, 1)
eq("kit note", kitGroup.note and #kitGroup.note, 4)
eq("weapon note", byKind["weapon/wdamage"].note[1]:find("Sharpened", 1, true) ~= nil, true)
eq("owned in group", byKind.heal.owned, 3)
eq("owned best", byKind.heal.ownedBest and byKind.heal.ownedBest.name, "Major Healing Potion")

-- alles schon mit +40 versehen: Ruestungssets bringen nichts mehr
EQUIPPED[5].link = "|Hitem:2000:1843:::|h[Chest]|h"; EQUIPPED[5].enchant = "Reinforced (+40 Armor)"
EQUIPPED[7].enchant = "Reinforced (+40 Armor)"
local d2 = ns.BuildList()
local kg
for _, g in ipairs(d2.groups) do if g.kind == "armorkit/armor" then kg = g end end
eq("kits useless now", kg.best, nil)
eq("kits marked", kg.entries[1].noUse, true)
-- kein Schild: Schildstacheln bringen nichts
local shieldLink = EQUIPPED[17]
EQUIPPED[17] = nil
d2 = ns.BuildList()
for _, g in ipairs(d2.groups) do if g.kind == "shield/spike" then kg = g end end
eq("no shield: spike not best", kg.best, nil)
EQUIPPED[17] = shieldLink
-- Schild mit Stachel, im Tooltip nur der Name: "Mithrilstachel (16-20)" -> Thoriumstachel (20-30) hilft, kein Standard-Ziel
EQUIPPED[17] = { link = "|Hitem:2003:1704:::|h[Shield]|h", shield = true, enchant = "Mithrilstachel (16-20)" }
applied = ns.Applied()
eq("spike by name", applied.shield and applied.shield.state, "spike")
eq("spike by name amount", applied.shield and applied.shield.amount, 18)
d2 = ns.BuildList()
for _, g in ipairs(d2.stock) do if g.kind == "shield/spike" then kg = g end end
eq("better spike: target 1", kg.target, 1)
EQUIPPED[17].enchant = "Thoriumstachel (20-30)"
d2 = ns.BuildList()
for _, g in ipairs(d2.stock) do if g.kind == "shield/spike" then kg = g end end
eq("same spike: no gain", kg.entries[1].noUse, true)
eq("permanent: no default target", kg.target, nil)
EQUIPPED[17] = shieldLink
EQUIPPED[5].link = "|Hitem:2000::::|h[Chest]|h"; EQUIPPED[5].enchant = nil
EQUIPPED[7].enchant = "Reinforced (+32 Armor)"

-- Ziel-Mengen: Heiltraenke 10 (3 vorhanden -> fehlt 7), Beweglichkeit 1 (keine -> fehlt 1)
-- (erst ohne Standard-Ziel "voller Stapel", das kommt unten)
function UnitName() return "Testchar" end
ns.S.defaultStack = false
ns.SetTarget("heal", 10)
ns.SetTarget("stat:agi", 1)
RunTimers()
local function Groups()
    local m = {}
    for _, g in ipairs(ns.BuildList().groups) do m[g.kind] = g end
    return m
end
local gm = Groups()
eq("target heal", gm.heal.target, 10)
eq("missing heal", gm.heal.missing, 7)
eq("entry knows missing", gm.heal.entries[1].missing, 7)
eq("no target mana group", gm["stat:str"] and gm["stat:str"].target, nil)
ns.S.restockOnly = true
gm = Groups()
eq("restock shows heal", gm.heal ~= nil, true)
eq("restock shows agi", gm["stat:agi"] ~= nil, true)
eq("restock hides untargeted", gm["stat:str"], nil)
ns.SetTarget("heal", 3) -- genau so viele wie vorhanden -> voll
gm = Groups()
eq("restock hides full", gm.heal, nil)
ns.S.restockOnly = false
gm = Groups()
eq("full group hidden by default", gm.heal, nil)
local full = ns.BuildList()
eq("hidden count", full.hidden, 1)
local inStock
for _, g in ipairs(full.stock) do if g.kind == "heal" then inStock = g end end
eq("full group still in stock list", inStock and inStock.missing, 0)
ns.S.hideStocked = false
gm = Groups()
eq("full group shown when not hiding", gm.heal.missing, 0)
ns.S.hideStocked = true
ns.SetTarget("heal", 4) -- wieder etwas zu wenig -> Gruppe kommt zurueck
gm = Groups()
eq("group back when missing", gm.heal and gm.heal.missing, 1)
ns.SetTarget("heal", 0)
gm = Groups()
eq("target removed", gm.heal.target, nil)
eq("has targets", ns.HasTargets(), true)
ns.ClearTargets()
eq("targets cleared", ns.HasTargets(), false)
-- Standard: ein voller Stapel (im Nachbau 20), eigene Angabe geht vor, 0 = kein Ziel, leer = Standard
ns.S.defaultStack = true
ns.S.hideStocked = false
gm = Groups()
eq("default target is a stack", gm.heal.target, 20)
eq("default target marked", gm.heal.targetDefault, true)
eq("default target missing", gm.heal.missing, 17)
ns.SetTarget("heal", 5)
gm = Groups()
eq("own target wins", gm.heal.target, 5)
eq("own target not default", gm.heal.targetDefault, nil)
ns.SetTarget("heal", 0)
gm = Groups()
eq("0 = no target despite default", gm.heal.target, nil)
ns.SetTarget("heal", "")
gm = Groups()
eq("empty = back to default", gm.heal.target, 20)
ns.ClearTargets()
ns.S.hideStocked = true
ns.S.defaultStack = false

-- Kosten je Stunde: Preis auf eine Stunde Wirkung umgerechnet, nicht bei Sofort-Traenken
do
    local checked, instantOk = 0, true
    for _, g in ipairs(ns.BuildList().stock) do
        for _, e in ipairs(g.entries) do
            if e.price and e.duration and e.duration > 0 then
                eq("per hour " .. e.name, e.perHour, e.price * 3600 / e.duration)
                checked = checked + 1
            elseif not e.duration and e.perHour then
                instantOk = false
            end
        end
    end
    eq("per hour: some entries checked", checked > 0, true)
    eq("per hour: none for instant potions", instantOk, true)
end

-- Alles auffuellen: Einkaufsliste aus den Gruppen, denen etwas fehlt
do
    local A = { id = 1, name = "Elixir A", price = 100, usable = true }
    local B = { id = 2, name = "Scroll B", price = 50, usable = true }
    local list, total, noPrice = ns.RestockPlan({ stock = {
        { label = "Agility", missing = 5, value = A, best = A },
        { label = "Strength", missing = 0, value = B, best = B },   -- voll: nichts kaufen
        { label = "Stamina", missing = 2, best = B },               -- kein Preis-Tipp: das Staerkste
        { label = "Spirit", missing = 3 },                          -- ohne Preis: auslassen
    } })
    eq("restock: items", #list, 2)
    eq("restock: qty", list[1] and list[1].qty, 5)
    eq("restock: falls back to best", list[2] and list[2].e.name, "Scroll B")
    eq("restock: total", total, 5 * 100 + 2 * 50)
    eq("restock: no price counted", noPrice, 1)
    eq("restock: text lists item", ns.RestockText(list, total, noPrice):find("5x Elixir A", 1, true) ~= nil, true)
    eq("restock: idle at start", ns.restock.active, false)
    -- bevorzugte Dauer: Rolle (30 Min., Preis-Tipp) gegen Elixier (1 Std.) -> mit 1 Std. das Elixier
    local scroll = { id = 3, name = "Scroll", price = 40, usable = true, amount = 8, duration = 1800 }
    local elixir = { id = 4, name = "Elixir", price = 90, usable = true, amount = 6, duration = 3600 }
    local grp = { label = "Agility", missing = 3, value = scroll, best = scroll, entries = { scroll, elixir } }
    ns.S.prefDuration = 0
    eq("pref duration any: value", ns.RestockPick(grp).name, "Scroll")
    ns.S.prefDuration = 60
    eq("pref duration 1h: elixir", ns.RestockPick(grp).name, "Elixir")
    ns.S.prefDuration = 120
    eq("pref duration 2h, none that long: value", ns.RestockPick(grp).name, "Scroll")
    ns.S.prefDuration = 0
end

-- Mindestdauer: kurze Wirkungen weg, Sofort-Traenke bleiben
do
    local function Durations()
        local short, instant = false, false
        for _, g in ipairs(ns.BuildList().groups) do
            for _, e in ipairs(g.entries) do
                if e.duration and e.duration >= 0 and e.duration < 1800 then short = true end
                if not e.duration then instant = true end
            end
        end
        return short, instant
    end
    local s0 = Durations()
    eq("short effects exist", s0, true)
    ns.S.minDuration = 30
    local s1, i1 = Durations()
    eq("min duration hides short", s1, false)
    eq("instant potions stay", i1, true)
    ns.S.minDuration = 0
end

-- Was man hat, steht auch ohne Preis in der Liste
ITEMS[5634] = { name = "Free Action Potion", subClassID = 1, minLevel = 20, tooltip = { "Use: Makes you immune to Stun and Movement Impairing effects for the next 30 sec." } }
OWNED = { [5634] = { 1, 4 } } -- 1 in den Taschen, 4 mit Bank
d2 = ns.BuildList()
local fap
for _, g in ipairs(d2.groups) do for _, e in ipairs(g.entries) do if e.id == 5634 then fap = e end end end
eq("owned without price shown", fap and fap.owned, 4)
eq("owned in bags", fap and fap.ownedBags, 1)

-- Gekauft, noch in der Post: zaehlt zum Vorrat, bis es in den Taschen ist
ns.AddIncoming(5634, 5)
eq("incoming after buy", ns.Incoming(5634), 5)
local function FapGroup()
    for _, g in ipairs(ns.BuildList().stock) do for _, e in ipairs(g.entries) do if e.id == 5634 then return g end end end
end
eq("group counts mail", FapGroup().owned, 9)
eq("group incoming", FapGroup().incoming, 5)
OWNED[5634] = { 3, 6 } -- 2 aus der Post geholt
eq("incoming shrinks", ns.Incoming(5634), 3)
GetInboxNumItems = function() return 1 end
GetInboxItem = function(i, j) if j == 1 then return "Free Action Potion", 5634, 0, 1 end end
ns.CheckInbox()
eq("inbox caps incoming", ns.Incoming(5634), 1)
GetInboxItem = function() end
ns.CheckInbox()
eq("empty inbox clears incoming", ns.Incoming(5634), 0)
GetInboxNumItems, GetInboxItem = nil, nil
OWNED = nil

ns.S.sortMode = "value"
data = ns.BuildList()
for _, g in ipairs(data.groups) do byKind[g.kind] = g end
eq("value sort first", byKind.heal.entries[1].name, "Minor Healing Potion")

ns.S.showAll = true
data = ns.BuildList()
byKind = {}
for _, g in ipairs(data.groups) do byKind[g.kind] = g end
eq("show all: mana", byKind.mana ~= nil, true)
eq("show all: wizard oil", byKind["weapon/sp"] and byKind["weapon/sp"].best.name, "Brilliant Wizard Oil")

-- Ohne Preis wird ausgeblendet
AUCTIONATOR_PRICES[13444] = nil
data = ns.BuildList()
byKind = {}
for _, g in ipairs(data.groups) do byKind[g.kind] = g end
eq("no price hidden", byKind.mana, nil)

-- Niedriges Level: Major Healing ist nicht benutzbar -> erscheint nicht (levelAhead 0)
UnitLevel = function() return 30 end
data = ns.BuildList()
byKind = {}
for _, g in ipairs(data.groups) do byKind[g.kind] = g end
eq("level 30 best heal", byKind.heal.best.name, "Greater Healing Potion")
ns.S.levelAhead = 10
data = ns.BuildList()
byKind = {}
for _, g in ipairs(data.groups) do byKind[g.kind] = g end
eq("level ahead shows superior", byKind.heal.entries[#byKind.heal.entries].name ~= nil, true)
local superiorShown
for _, e in ipairs(byKind.heal.entries) do if e.name == "Superior Healing Potion" then superiorShown = not e.usable end end
eq("superior shown but not usable", superiorShown, true)

-- Plugin-Seite bauen und zeichnen (darf nicht abstuerzen)
local panel = Mock()
registered.buffbazaar_main.create(panel)
RunTimers(30)
ns.Redraw()
eq("view drawn", ns.IsShown(), true)

-- Eigener Scan ueber die moderne AH-Schnittstelle
local browse = {
    { itemKey = { itemID = 13446 }, minPrice = 21000 },
    { itemKey = { itemID = 999001 }, minPrice = 50000 }, -- kein Verbrauchsgut, wird ignoriert
}
local queries = {}
local current
C_AuctionHouse = {
    SendBrowseQuery = function(q) queries[#queries + 1] = q current = q Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end,
    GetBrowseResults = function()
        -- Wetzsteine sind hier Handwerkswaren und kommen nur ueber die Suchwort-Abfrage
        if current.searchString == "Sharpening Stone" then return { { itemKey = { itemID = 12404 }, minPrice = 2500 } } end
        if current.searchString ~= "" then return {} end
        return browse
    end,
    HasFullBrowseResults = function() return true end,
}
Fire("AUCTION_HOUSE_SHOW")
eq("can scan", ns.CanScan(), true)
ns.StartScan()
RunTimers(50)
eq("scan done", ns.scanState.running, false)
eq("scan stored", ns.ScanDB().items[13446] and ns.ScanDB().items[13446].p, 21000)
eq("scan ignores non consumable", ns.ScanDB().items[999001], nil)
eq("scan queries", #queries, 8)
eq("scan stone via search", ns.ScanDB().items[12404] and ns.ScanDB().items[12404].p, 2500)
local p, src = ns.GetPrice(13446)
eq("fresh scan wins", src, "scan")
eq("scan price", p, 21000)
ns.S.priceSource = "auctionator"
p, src = ns.GetPrice(13446)
eq("forced auctionator", src, "auctionator")

---------------------------------------------------------------------------
-- 4. Reiter im Auktionshaus und Kaufen
---------------------------------------------------------------------------
ns.S.priceSource = "auto"
local tab1, tab2 = Mock(), Mock()
rawset(tab2, "GetPoint", function() return "LEFT", tab1, "RIGHT", 3, 0 end)
AuctionHouseFrame = Mock()
AuctionHouseFrame.Tabs = { tab1, tab2 }
local money = 1000000
function GetMoney() return money end

local bought = {}
C_AuctionHouse.MakeItemKey = function(id) return { itemID = id } end
C_AuctionHouse.SendSearchQuery = function(key)
    if key.itemID == 13446 then Fire("COMMODITY_SEARCH_RESULTS_UPDATED", key.itemID)
    else Fire("ITEM_SEARCH_RESULTS_UPDATED", key) end
end
C_AuctionHouse.GetNumCommoditySearchResults = function() return 4 end
C_AuctionHouse.StartCommoditiesPurchase = function(id, q) Fire("COMMODITY_PRICE_UPDATED", 21000, 21000 * q) end
C_AuctionHouse.ConfirmCommoditiesPurchase = function(id, q)
    bought[#bought + 1] = { id = id, q = q }
    Fire("COMMODITY_PURCHASE_SUCCEEDED")
end
C_AuctionHouse.CancelCommoditiesPurchase = function() bought.cancelled = true end
C_AuctionHouse.GetNumItemSearchResults = function() return 3 end
local itemResults = {
    { auctionID = 1, buyoutAmount = 90000, quantity = 1 },
    { auctionID = 2, buyoutAmount = 160000, quantity = 2 },        -- 80000 je Stueck: guenstigster
    { auctionID = 3, buyoutAmount = 10000, quantity = 1, containsOwnerItem = true }, -- eigenes, ignorieren
}
C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return itemResults[i] end
C_AuctionHouse.PlaceBid = function(id, amount) bought[#bought + 1] = { auction = id, amount = amount } end

Fire("AUCTION_HOUSE_SHOW")
RunTimers()
eq("tab created", BuffBazaarAHTab ~= nil, true)
eq("page hidden", BuffBazaarAHPage.shown, false)
BuffBazaarAHTab.scripts.OnClick()
RunTimers()
eq("page shown", BuffBazaarAHPage.shown, true)

-- Vorrat-Bereich: ist offen, solange nichts gewaehlt ist, und speichert Ziel-Mengen
local P = ns.AuctionPane()
eq("stock mode first", P.mode, "stock")
ns.RequestRefresh() RunTimers()
local row1 = P.stockArea.rows[1]
eq("stock rows drawn", row1 ~= nil and row1.box.kind ~= nil, true)
row1.box:SetText("4")
row1.box.scripts.OnEditFocusLost(row1.box)
eq("stock box saves target", ns.Target(row1.box.kind), 4)
ns.SetTarget(row1.box.kind, 0)
P.buyTab.scripts.OnClick()
eq("buy mode", P.mode, "buy")

-- Massenware: Preis pruefen, dann kaufen
local heal = { id = 13446, name = "Major Healing Potion", price = 25000 }
ns.BuyPrepare(heal, 5)
eq("commodity confirm", ns.buy.state, "confirm")
eq("commodity total", ns.buy.total, 105000)
eq("commodity kind", ns.buy.kind, "commodity")
eq("nothing bought before confirm", #bought, 0)
ns.BuyConfirm()
eq("commodity bought", bought[1] and bought[1].q, 5)
eq("commodity done", ns.buy.state, "done")

-- Einzelangebote: guenstigster Stapel je Stueck, eigene Angebote nicht
local mongoose = { id = 13452, name = "Elixir of the Mongoose", price = 90000 }
ns.BuyPrepare(mongoose, 1)
eq("item confirm", ns.buy.state, "confirm")
eq("item cheapest per unit", ns.buy.auctionID, 2)
eq("item stack", ns.buy.stack, 2)
ns.BuyConfirm()
eq("item bid placed", bought[2] and bought[2].amount, 160000)
RunTimers()
eq("item done", ns.buy.state, "done")

-- Zu wenig Gold
money = 1000
ns.BuyPrepare(heal, 1)
eq("not enough gold", ns.buy.state, "error")
ns.BuyConfirm()
eq("no purchase without gold", #bought, 2)
money = 1000000

-- Kauf per Klick: erster Klick prueft den Preis, zweiter Klick auf dieselbe Zeile kauft
do
    local _, V = ns.AuctionPane()
    local e = { id = 13446, name = "Major Healing Potion", price = 25000, kind = "heal", show = "", owned = 0, usable = true }
    local before = #bought
    ns.S.quickBuy = false
    V.opts.onSelect(e)
    eq("no quick buy: only select", ns.buy.state ~= "confirm" or ns.buy.itemID ~= e.id, true)
    ns.S.quickBuy = true
    V.opts.onSelect(e)
    eq("quick buy: first click checks price", ns.buy.state, "confirm")
    eq("quick buy: nothing bought yet", #bought, before)
    V.opts.onSelect(e)
    eq("quick buy: second click buys", #bought, before + 1)
    -- deutlich teurer als ueblich: zweiter Klick kauft nicht
    local cheap = { id = 13446, name = "Major Healing Potion", price = 5000, kind = "heal", show = "", owned = 0, usable = true }
    V.opts.onSelect(cheap)
    eq("quick buy overpriced confirm", ns.buy.state, "confirm")
    V.opts.onSelect(cheap)
    eq("quick buy: overpriced not bought", #bought, before + 1)
    ns.BuyCancel()
    -- mit Sicherheitsabfrage: der zweite Klick zeigt erst die Abfrage, "Kaufen" darin kauft
    local asked
    StaticPopup_Show = function(name, text, _, data) asked = { name = name, text = text, data = data } end
    local need = { id = 13446, name = "Major Healing Potion", price = 25000, kind = "heal", show = "", owned = 0, usable = true, missing = 5 }
    local beforeAsk = #bought
    V.opts.onSelect(need)
    V.opts.onSelect(need)
    eq("confirm: dialog shown", asked and asked.name, "BUFFBAZAAR_CONFIRM_BUY")
    eq("confirm: nothing bought before yes", #bought, beforeAsk)
    eq("confirm: text has total", asked and asked.text:find(ns.Money(ns.buy.total), 1, true) ~= nil, true)
    StaticPopupDialogs.BUFFBAZAAR_CONFIRM_BUY.OnAccept(nil, asked.data)
    eq("confirm: yes buys", #bought, beforeAsk + 1)
    -- Preis nur aus den Angeboten: "Kaufen" fragt den genauen Preis an, das Fenster kommt dann von selbst
    asked = nil
    V.opts.onSelect(need)
    local b = ns.buy
    b.state, b.kind, b.serverPrice, b.itemID, b.qty, b.stack = "confirm", "commodity", false, 13446, 5, 5
    b.total, b.unit = 5 * 25000, 25000
    local P2 = ns.AuctionPane()
    P2.main.scripts.OnClick(P2.main)
    eq("local price: dialog after exact price", asked and asked.name, "BUFFBAZAAR_CONFIRM_BUY")
    eq("local price: nothing bought yet", #bought, beforeAsk + 1)
    StaticPopupDialogs.BUFFBAZAAR_CONFIRM_BUY.OnAccept(nil, asked.data)
    eq("local price: yes buys", #bought, beforeAsk + 2)
    StaticPopup_Show = nil
    -- Text: Vorrat danach voll / es fehlt noch etwas
    local fake = { stack = 5, name = "X", total = 100, unit = 20 }
    eq("confirm text: full after", ns.BuyConfirmText(fake, { missing = 5 }):find("full", 1, true) ~= nil, true)
    eq("confirm text: still missing", ns.BuyConfirmText(fake, { missing = 8 }):find("3", 1, true) ~= nil, true)
    ns.S.quickBuy = false
end

-- Abbrechen gibt die Massenware frei
ns.BuyPrepare(heal, 2)
ns.BuyCancel()
eq("cancel", bought.cancelled, true)
eq("cancel state", ns.buy.state, "idle")

-- Blizzard-Reiter blendet unsere Seite aus
tab1.scripts.OnClick()
eq("blizzard tab hides page", BuffBazaarAHPage.shown, false)

-- auch ohne Klick-Skript: Reiterwechsel ueber PanelTemplates_SetTab
BuffBazaarAHTab.scripts.OnClick()
eq("page shown again", BuffBazaarAHPage.shown, true)
PanelTemplates_SetTab(AuctionHouseFrame, 2)
eq("tab change hides page", BuffBazaarAHPage.shown, false)

-- WoW Forever: C_AuctionHouse gibt es, offen ist aber das alte Auktionshaus -> alte Schnittstelle
do
    local modernAsked, legacyAsked = 0, 0
    C_AuctionHouse.SendSearchQuery = function() modernAsked = modernAsked + 1 end -- antwortet nie
    local listing = {}
    function QueryAuctionItems(name) legacyAsked = legacyAsked + 1 listing = { { name, 5, 15000, 13446 } } Fire("AUCTION_ITEM_LIST_UPDATE") end
    function CanSendAuctionQuery() return true end
    function GetNumAuctionItems() return #listing end
    function GetAuctionItemInfo(_, i)
        local l = listing[i]
        if not l then return end
        return l[1], nil, l[2], nil, nil, nil, nil, nil, nil, l[3], nil, nil, nil, "Someone", nil, nil, l[4]
    end
    local placed = 0
    function PlaceAuctionBid() placed = placed + 1 end
    local function RunOnUpdates()
        for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.1) end end
    end
    local savedModern = AuctionHouseFrame
    AuctionHouseFrame = nil
    AuctionFrame = Mock()
    eq("mode legacy by frame", ns.AHMode(), "legacy")
    ns.BuyPrepare({ id = 13446, name = "Major Healing Potion", price = 3000 }, 5)
    RunOnUpdates()
    eq("legacy asked, not modern", legacyAsked .. "/" .. modernAsked, "1/0")
    eq("legacy confirm", ns.buy.state, "confirm")
    eq("legacy kind", ns.buy.kind, "legacy")
    ns.BuyConfirm()
    eq("legacy bid placed", placed, 1)
    RunTimers()
    -- neues Auktionshaus offen: kein Wechsel auf den alten Weg, sondern erneut fragen und Ergebnisse selbst abholen
    AuctionFrame = nil
    AuctionHouseFrame = savedModern
    eq("mode modern", ns.AHMode(), "modern")
    RunTimers()
    local answered = false
    local savedNum, savedStart = C_AuctionHouse.GetNumCommoditySearchResults, C_AuctionHouse.StartCommoditiesPurchase
    local savedItems = C_AuctionHouse.GetNumItemSearchResults
    C_AuctionHouse.GetNumItemSearchResults = function() return 0 end
    C_AuctionHouse.GetNumCommoditySearchResults = function() return answered and 2 or 0 end
    C_AuctionHouse.GetCommoditySearchResultInfo = function(_, i)
        if i == 1 then return { unitPrice = 3000, quantity = 3, numOwnerItems = 1 } end
        if i == 2 then return { unitPrice = 3500, quantity = 10, numOwnerItems = 0 } end
    end
    local started = 0
    C_AuctionHouse.StartCommoditiesPurchase = function() started = started + 1 end -- Server nennt keinen Preis
    local n0 = #timers
    ns.BuyPrepare({ id = 13446, name = "Major Healing Potion", price = 3000 }, 5)
    eq("modern asked first", modernAsked, 1)
    timers[n0 + 1]() -- 4-Sekunden-Timer: kein Wechsel, solange das neue Fenster offen ist
    eq("no legacy while modern window shown", ns.buy.kind, nil)
    for _ = 1, 40 do RunOnUpdates() end -- 4 s ohne Ergebnis
    eq("asked again", modernAsked, 2)
    answered = true
    RunOnUpdates() RunOnUpdates() RunOnUpdates()
    eq("results picked up by polling", ns.buy.kind, "commodity")
    -- eigene Rechnung: 2 x 3000 (1 eigenes ausgenommen) + 3 x 3500 = 16500, Kauf noch nicht beim Server
    eq("local price shown", ns.buy.state .. "/" .. tostring(ns.buy.total), "confirm/16500")
    eq("no background start", started, 0)
    -- Klick auf Kaufen: bereitet den Kauf beim Server vor (im Klick), kauft aber noch nicht
    local confirmed = 0
    local savedConfirm = C_AuctionHouse.ConfirmCommoditiesPurchase
    C_AuctionHouse.ConfirmCommoditiesPurchase = function() confirmed = confirmed + 1 end
    ns.BuyConfirm()
    eq("click starts purchase", started, 1)
    eq("no blind purchase", confirmed .. "/" .. ns.buy.state, "0/pricing")
    for _ = 1, 60 do RunOnUpdates() end -- Server schweigt
    eq("gives up with hint", ns.buy.state, "error")
    -- Server antwortet auf den Klick: echter Preis, dann kauft der naechste Klick
    C_AuctionHouse.StartCommoditiesPurchase = function(_, q) started = started + 1 Fire("COMMODITY_PRICE_UPDATED", 3300, 3300 * q) end
    ns.BuyPrepare({ id = 13446, name = "Major Healing Potion", price = 3000 }, 5)
    for _ = 1, 3 do RunOnUpdates() end
    eq("local again", tostring(ns.buy.serverPrice), "false")
    ns.BuyConfirm()
    eq("server price now", ns.buy.state .. "/" .. tostring(ns.buy.serverPrice) .. "/" .. tostring(ns.buy.total), "confirm/true/16500")
    ns.BuyConfirm()
    eq("bought with server price", confirmed, 1)
    C_AuctionHouse.IsThrottledMessageSystemReady = nil
    C_AuctionHouse.ConfirmCommoditiesPurchase = savedConfirm
    C_AuctionHouse.GetNumCommoditySearchResults, C_AuctionHouse.StartCommoditiesPurchase = savedNum, savedStart
    C_AuctionHouse.GetNumItemSearchResults = savedItems
    ns.BuyCancel()
end

-- Buff-Leiste: nur, was staerker ist als ein aktiver Buff
do
    ITEMS[991001] = { name = "Scroll of Stamina IV", subClassID = 4, minLevel = 1, tooltip = { "Use: Increases Stamina by 8 for 30 min." } }
    ITEMS[991002] = { name = "Scroll of Stamina II", subClassID = 4, minLevel = 1, tooltip = { "Use: Increases Stamina by 4 for 30 min." } }
    ITEMS[991003] = { name = "Elixir of Fortitude", subClassID = 2, minLevel = 1, tooltip = { "Use: Increases Stamina by 5 for 1 hour." } }
    ITEMS[991004] = { name = "Spiced Wolf Ribs", classID = 0, subClassID = 5, minLevel = 1,
        tooltip = { "Use: Restores 552 health over 21 sec. If you spend at least 10 seconds eating you will become well fed and gain 8 Stamina and Spirit for 15 min." } }
    ITEMS[991005] = { name = "Scroll of Intellect IV", subClassID = 4, minLevel = 1, tooltip = { "Use: Increases Intellect by 16 for 30 min." } }
    -- Zaubernamen wie im Spiel (Klassen-Buffs werden am Namen erkannt, alle Raenge)
    GetSpellInfo = function(id)
        local names = { [1243] = "Power Word: Fortitude" }
        return names[id]
    end
    ns.S.bar.rows = { elixir = true, scroll = true, food = true, weapon = true }
    ns.S.bar.rebuff = 2
    ns.S.showAll = true
    local bag = { [991001] = 5, [991002] = 3, [991003] = 2, [991004] = 4, [991005] = 5 }
    local function Plan(auras)
        local items = { 991001, 991002, 991003, 991005 }
        return ns.BarPlan(bag, ns.ActiveBuffs(auras, items), { active = false }, { level = 60 })
    end
    local function Ids(list) local t = {} for _, e in ipairs(list) do t[#t + 1] = e.id end return table.concat(t, ",") end
    local p = Plan({})
    eq("bar: strongest scroll per effect", Ids(p.scroll), "991005,991001")
    eq("bar: elixir row", Ids(p.elixir), "991003")
    eq("bar: food row", Ids(p.food), "991004")
    eq("bar: food kind from well fed part", p.food[1] and p.food[1].eff.kind, "food/stat:sta")
    -- Buff-Essen auch in der Liste: eigene Art, Gruppe "Buff food: Stamina"; normales Essen nicht
    eq("food type", ns.Effect(991004) and ns.Effect(991004).type, "food")
    eq("food duration", ns.Effect(991004) and ns.Effect(991004).duration, 900)
    eq("food group label", ns.GroupLabel("food/stat:sta"), "Buff food: Stamina")
    ITEMS[991007] = { name = "Tough Jerky", classID = 0, subClassID = 5, minLevel = 1,
        tooltip = { "Use: Restores 61 health over 18 sec. Must remain seated while eating." } }
    eq("plain food is no buff food", ns.Effect(991007), nil)
    -- WoW Forever: Zauberschaden-Essen mit Erfahrungsbonus; die Zahl steht vor "Zauberschaden"
    ITEMS[991008] = { name = "Weisenfisch Supreme", classID = 0, subClassID = 5, minLevel = 1,
        tooltip = { "Benutzen: Stellt im Verlauf von 24 Sek. 664 Punkt(e) Gesundheit wieder her. Ihr müsst beim Essen sitzen bleiben. Wenn Ihr mindestens 10 Sek. mit Essen verbringt, werdet Ihr satt und erhaltet 15 Min. lang 7 Zauberschaden. Außerdem wird die durch Siege erhaltene Erfahrung um 5% erhöht. (1 Sek. Abklingzeit)" } }
    eq("sp food kind", ns.Effect(991008) and ns.Effect(991008).kind, "food/sp")
    eq("sp food amount", ns.Effect(991008) and ns.Effect(991008).amount, 7)
    -- nur Erfahrung: eigene Gruppe statt "Sonstiges"
    ITEMS[991009] = { name = "Forever Bread", classID = 0, subClassID = 5, minLevel = 1,
        tooltip = { "Use: Restores 200 health over 18 sec. If you spend at least 10 seconds eating you will become well fed and experience gained from kills is increased by 5% for 15 min." } }
    eq("xp food kind", ns.Effect(991009) and ns.Effect(991009).kind, "food/xp")
    eq("xp food label", ns.GroupLabel("food/xp"), "Buff food: Experience")
    ITEMS[991010] = { name = "Stoppelfischwels", classID = 0, subClassID = 5, minLevel = 1,
        tooltip = { "Benutzen: Stellt im Verlauf von 24 Sek. 664 Punkt(e) Gesundheit wieder her. Ihr müsst beim Essen sitzen bleiben. Wenn Ihr mindestens 10 Sek. mit Essen verbringt, werdet Ihr satt und erhaltet 15 Min. lang 8 Angelfertigkeit. Außerdem wird die durch Siege erhaltene Erfahrung um 5% erhöht. (1 Sek. Abklingzeit)" } }
    eq("fishing food kind", ns.Effect(991010) and ns.Effect(991010).kind, "food/fishing")
    eq("fishing food amount", ns.Effect(991010) and ns.Effect(991010).amount, 8)
    -- Klassen-Zeile: "Klassen: Magier" -> fuer den Krieger (Nachbau) nicht benutzbar
    ITEMS[991011] = { name = "Schriftrolle des Katzenfamiliars", subClassID = 4, minLevel = 1,
        tooltip = { "Benutzen: Beschwört für 1 Stunde einen treuen Katzenfamiliar. Dessen Anwesenheit erhöht Eure Intelligenz um 12. (1 Sek. Abklingzeit)", "Klassen: Magier" } }
    eq("class line read", ns.Effect(991011) and ns.Effect(991011).classes and ns.Effect(991011).classes["magier"], true)
    eq("mage only: not for warrior", ns.ClassAllowed(ns.Effect(991011)), false)
    eq("no class line: everyone", ns.ClassAllowed(ns.Effect(991010)), true)
    eq("1 Stunde = 1 hour", ns.Effect(991011) and ns.Effect(991011).duration, 3600)
    -- so liefert das Spiel den Text: "1 |4Stunde:Stunden;" – die 4 ist keine Zahl
    ITEMS[991012] = { name = "Elixier der geringen Seelenstärke", subClassID = 2, minLevel = 1,
        tooltip = { "Benutzen: Erhöht die maximale Gesundheit des Spielers 1 |4Stunde:Stunden; lang um 120." } }
    eq("grammar: 1 hour, not 4", ns.Effect(991012) and ns.Effect(991012).duration, 3600)
    eq("grammar: plural", ns.PlainText("2 |4Stunde:Stunden;"), "2 Stunden")
    -- Standard-Ziel fuer Essen nur, wenn du davon schon etwas hast
    do
        local savedOwned, savedNoPrice, savedDefault, savedAll = OWNED, ns.S.showNoPrice, ns.S.defaultStack, ns.S.showAll
        table.insert(ns.KNOWN_ITEMS, 991008)
        ns.S.showNoPrice, ns.S.defaultStack, ns.S.showAll = true, true, true
        local function FoodGroup()
            for _, g in ipairs(ns.BuildList().stock) do if g.kind == "food/sp" then return g end end
        end
        OWNED = nil
        local g = FoodGroup()
        eq("food without stock: no default target", g and g.target, nil)
        OWNED = { [991008] = { 2, 2 } }
        g = FoodGroup()
        eq("food you have: default target", g and g.target, 20)
        -- Schwerpunkt: Zauberschaden -> Zauberschaden-Essen bekommt sein Ziel auch ohne Vorrat; Beweglichkeit -> keins
        OWNED = nil
        ns.SetFocus("sp")
        g = FoodGroup()
        eq("focus sp: sp food target without stock", g and g.target, 20)
        -- Mindestdauer 30 Min.: Buff-Essen (15 Min.) bleibt trotzdem in der Liste
        ns.S.minDuration = 30
        g = FoodGroup()
        eq("min duration does not hide food", g ~= nil, true)
        ns.S.minDuration = 0
        ns.SetFocus("stat:agi")
        g = FoodGroup()
        eq("focus agi: sp food no target", g and g.target, nil)
        eq("focus agi: stones fit", ns.FocusMatches("weapon/wdamage"), true)
        eq("focus agi: wizard oil off", ns.OffFocus("weapon/sp"), true)
        eq("focus agi: elixirs never off", ns.OffFocus("sp"), false)
        ns.SetFocus("sp")
        eq("focus sp: school kits fit", ns.FocusMatches("armorkit/sp:fire"), true)
        eq("focus sp: ap kit off", ns.OffFocus("armorkit/ap"), true)
        ns.SetFocus(nil)
        eq("no focus: everything fits", ns.OffFocus("armorkit/ap"), false)
        table.remove(ns.KNOWN_ITEMS)
        OWNED, ns.S.showNoPrice, ns.S.defaultStack, ns.S.showAll = savedOwned, savedNoPrice, savedDefault, savedAll
    end
    eq("food kind in group order", (function()
        for _, k in ipairs(ns.OrderedKinds()) do if k == "food/stat:sta" then return true end end
        return false
    end)(), true)
    -- Klassen-Buff Ausdauer +54 (z. B. Seelenstaerke): Rolle bringt nichts, Elixier wirkt zusaetzlich
    p = Plan({ { name = "Power Word: Fortitude", text = "Increases Stamina by 54.", left = 1500, spellId = 1245 } })
    eq("bar: class buff hides weaker scroll", Ids(p.scroll), "991005")
    eq("bar: elixir stacks with class buff", Ids(p.elixir), "991003")
    -- das Spiel meldet beim Klick "Ein mächtigerer Zauber ist aktiv": genau die aktiven Buffs derselben Wirkung merken
    local savedAuras = ns.PlayerAuras
    ns.PlayerAuras = function()
        return { { name = "Power Word: Fortitude", text = "Increases Stamina by 54.", left = 1500, spellId = 1245 } }
    end
    ns.lastBarClick = { id = 991003, t = (GetTime and GetTime()) or 0 }
    eq("bar: bounce noticed", ns.OnBarError("Ein mächtigerer Zauber ist aktiv."), true)
    eq("bar: blocker remembered", ns.BounceBlockers(991003) and ns.BounceBlockers(991003)["Power Word: Fortitude"], true)
    ns.PlayerAuras = savedAuras
    p = Plan({ { name = "Power Word: Fortitude", text = "Increases Stamina by 54.", left = 1500, spellId = 1245 } })
    eq("bar: learned blocker hides item", Ids(p.elixir), "")
    -- ein anderer Ausdauer-Buff (nicht gelernt) blendet es nicht aus
    p = Plan({ { name = "Blessing of Stamina", text = "Increases Stamina by 60.", left = 1500, spellId = 77777, source = "party1" } })
    eq("bar: other buff of same effect does not hide", Ids(p.elixir), "991003")
    p = Plan({})
    eq("bar: learned item shown without buff", Ids(p.elixir), "991003")
    -- gelernter Buff laeuft gleich aus -> wieder zeigen, mit Restzeit
    p = Plan({ { name = "Power Word: Fortitude", text = "Increases Stamina by 54.", left = 60, spellId = 1245 } })
    eq("bar: learned blocker expiring shows item", p.elixir[1] and p.elixir[1].left, 60)
    eq("bar: other errors ignored", ns.OnBarError("Not enough mana"), false)
    -- anderer Rang (andere Zauber-ID, gleicher Name) zaehlt auch; schwaecherer Rang blendet nicht aus
    p = Plan({ { name = "Power Word: Fortitude", text = "Increases Stamina by 43.", left = 1500, spellId = 10937 } })
    eq("bar: other rank hides too", Ids(p.elixir), "")
    p = Plan({ { name = "Power Word: Fortitude", text = "Increases Stamina by 3.", left = 1500, spellId = 1243 } })
    eq("bar: weaker rank does not hide", Ids(p.elixir), "991003")
    -- 0.15.6 hat IDs gespeichert: in Namen umgewandelt
    ns.db.bounced = { [991003] = { [1243] = true } }
    eq("bar: old id converted to name", ns.BounceBlockers(991003)["Power Word: Fortitude"], true)
    eq("bar: old id gone", ns.db.bounced[991003][1243], nil)
    -- zwei Kandidaten: beide gemerkt; wirkt das Elixier zusammen mit einem davon, wird der gestrichen
    do
        local fort = { name = "Power Word: Fortitude", text = "Increases Stamina by 54.", left = 1500, spellId = 1245 }
        local song = { name = "Song of Stamina", text = "Increases Stamina by 20.", left = 1500, spellId = 77778, source = "party1" }
        local weak = { name = "Weak Stamina", text = "Increases Stamina by 2.", left = 1500, spellId = 77779, source = "party1" }
        local own = { name = "Fortitude Elixir", text = "Increases Stamina by 5.", left = 1500, spellId = 555003, source = "player" }
        local savedSpell = C_Item.GetItemSpell
        C_Item.GetItemSpell = function(id) if id == 991003 then return "Fortitude Elixir", 555003 end end
        ns.db.bounced = nil
        local function Fail(list)
            ns.PlayerAuras = function() return list end
            ns.lastBarClick = { id = 991003, t = (GetTime and GetTime()) or 0 }
            ns.OnBarError("Ein mächtigerer Zauber ist aktiv.")
            ns.PlayerAuras = savedAuras
            return ns.BounceBlockers(991003) or {}
        end
        local set = Fail({ fort, song, weak })
        eq("learn: both candidates", set[fort.name] and set[song.name], true)
        eq("learn: weaker buff is no candidate", set[weak.name], nil)
        eq("correct: nothing without the item's own buff", ns.CorrectBounced({ fort, song }), false)
        eq("correct: other rank of the item does not count",
            ns.CorrectBounced({ song, { name = own.name, spellId = 555999 } }), false)
        eq("correct: coexisting buff dropped", ns.CorrectBounced({ own, song }), true)
        set = ns.BounceBlockers(991003)
        eq("correct: real blocker stays", set[fort.name], true)
        eq("correct: wrong one gone", set[song.name], nil)
        set = Fail({ fort, song })
        eq("learn: dropped buff not learned again", set[song.name], nil)
        set = Fail({ song })
        eq("learn: unless it is the only candidate", set[song.name], true)
        eq("forget: counts items", ns.ForgetBounced(), 1)
        eq("forget: nothing left", ns.BounceBlockers(991003), nil)
        C_Item.GetItemSpell = savedSpell
    end
    ns.db.bounced = nil
    -- Buff von einem Gegenstand (selbst gegeben, kein eigener Zauber, z. B. Agammagans Kraft): ersetzt das Elixier
    IsPlayerSpell = function() return false end
    p = Plan({ { name = "Agamaggan's Might", text = "Increases Stamina by 8.", left = 900, source = "player", spellId = 16612 } })
    eq("bar: item buff hides weaker elixir", Ids(p.elixir), "")
    -- "Satt" stapelt mit Elixieren und Rollen, auch wenn es staerker ist
    local fed = { name = "Well Fed", text = "Stamina increased by 20.", left = 800, source = "player", spellId = 19709 }
    p = Plan({ fed })
    eq("bar: well fed does not hide elixir", Ids(p.elixir), "991003")
    eq("bar: well fed does not hide scroll", Ids(p.scroll), "991005,991001")
    eq("bar: well fed still hides food", Ids(p.food), "")
    -- auch nicht, wenn es frueher faelschlich gelernt wurde, und es wird nicht neu gelernt
    ns.db.bounced = { [991003] = { ["Well Fed"] = true } }
    eq("bar: wrongly learned well fed ignored", Ids(Plan({ fed }).elixir), "991003")
    ns.db.bounced = nil
    do
        local keep = ns.PlayerAuras
        ns.PlayerAuras = function() return { fed } end
        ns.lastBarClick = { id = 991003, t = (GetTime and GetTime()) or 0 }
        ns.OnBarError("Ein mächtigerer Zauber ist aktiv.")
        ns.PlayerAuras = keep
        eq("learn: well fed is never a candidate", ns.BounceBlockers(991003), nil)
        ns.db.bounced = nil
    end
    -- derselbe Buff von einem Mitspieler: Klassen-Buff, Elixier stapelt
    p = Plan({ { name = "Agamaggan's Might", text = "Increases Stamina by 8.", left = 900, source = "party1", spellId = 16612 } })
    eq("bar: buff from others stacks with elixir", Ids(p.elixir), "991003")
    -- eigener Klassen-Zauber (Segen o. Ae.): stapelt ebenfalls
    IsPlayerSpell = function() return true end
    p = Plan({ { name = "Blessing", text = "Increases Stamina by 8.", left = 900, source = "player", spellId = 19740 } })
    eq("bar: own class spell stacks with elixir", Ids(p.elixir), "991003")
    IsPlayerSpell = nil
    -- ohne Wirker (das Spiel nennt keinen): unbekannter Buff -> Gegenstand; bekannter Klassen-Buff -> stapelt
    p = Plan({ { name = "Agammagans Kraft", text = "Increases Stamina by 8.", left = 900, spellId = 16612 } })
    eq("bar: buff without caster hides elixir", Ids(p.elixir), "")
    p = Plan({ { name = "Power Word: Fortitude", text = "Increases Stamina by 8.", left = 900, spellId = 1245 } })
    eq("bar: known class buff without caster stacks", Ids(p.elixir), "991003")
    -- Text ueber den unsichtbaren Tooltip, wenn C_TooltipInfo.GetUnitBuff fehlt
    do
        local savedGet = C_TooltipInfo.GetUnitBuff
        C_TooltipInfo.GetUnitBuff = nil
        local lines = { "Agamaggan's Might", "Increases Strength by 10." }
        local savedCreate = CreateFrame
        CreateFrame = function(kind, name, ...)
            if kind == "GameTooltip" then
                local t = savedCreate("Frame", name, ...)
                t.SetUnitBuff = function() end
                t.NumLines = function() return #lines end
                for i, l in ipairs(lines) do _G[name .. "TextLeft" .. i] = { GetText = function() return l end } end
                return t
            end
            return savedCreate(kind, name, ...)
        end
        eq("aura text via hidden tooltip", ns.AuraText(1), "Increases Strength by 10.")
        CreateFrame = savedCreate
        C_TooltipInfo.GetUnitBuff = savedGet
    end
    local okDbg, errDbg = pcall(ns.DebugAuras)
    eq("debug auras runs " .. tostring(errDbg), okDbg, true)
    -- schwaecherer Buff aktiv: staerkere Rolle bleibt
    p = Plan({ { name = "Stamina", text = "Increases Stamina by 4.", left = 1500 } })
    eq("bar: stronger scroll stays", Ids(p.scroll), "991005,991001")
    -- gleich starker Buff, laeuft gleich aus (1 Min. < 2 Min.): wieder zeigen
    p = Plan({ { name = "Stamina", text = "Increases Stamina by 8.", left = 60 } })
    eq("bar: expiring buff shows again", Ids(p.scroll), "991005,991001")
    -- Restzeit des auslaufenden Buffs steht am Gegenstand, der ihn ersetzt; Intelligenz hat keinen Buff -> keine
    local left = {}
    for _, e in ipairs(p.scroll) do left[e.id] = e.left end
    eq("bar: expiring left on stamina scroll", left[991001], 60)
    eq("bar: no left without expiring buff", left[991005], nil)
    -- schwaecherer Buff laeuft aus, Rolle ist ohnehin staerker -> keine Restzeit
    p = Plan({ { name = "Stamina", text = "Increases Stamina by 4.", left = 60 } })
    for _, e in ipairs(p.scroll) do if e.id == 991001 then eq("bar: no left when item is stronger anyway", e.left, nil) end end
    eq("bar: left text", ns.BarLeftText(105), "1:45")
    eq("bar: left text seconds", ns.BarLeftText(45), "45")
    -- satt: kein Essen
    p = Plan({ { name = "Well Fed", text = "Stamina and Spirit increased by 8.", left = 800 } })
    eq("bar: well fed hides food", Ids(p.food), "")
    -- Zeile abgeschaltet
    ns.S.bar.rows.scroll = false
    eq("bar: row off", Ids(Plan({}).scroll), "")
    ns.S.bar.rows.scroll = true
    -- Waffe: aktives Oel/Stein, gleich stark -> nichts; ausgelaufen -> zeigen
    ITEMS[991006] = { name = "Dense Sharpening Stone", classID = 0, subClassID = 8, minLevel = 1,
        tooltip = { "Use: Increase sharp weapon damage by 8 for 30 minutes." } }
    local wbag = { [991006] = 2 }
    local wp = ns.BarPlan(wbag, {}, { active = true, left = 1200, amount = 8 }, { level = 60 })
    eq("bar: weapon already sharpened", Ids(wp.weapon), "")
    -- Staerke der aktiven Verzauberung nicht lesbar (z. B. Oel) -> trotzdem nichts zeigen
    wp = ns.BarPlan(wbag, {}, { active = true, left = 1200, amount = 0 }, { level = 60 })
    eq("bar: weapon enchanted, strength unknown", Ids(wp.weapon), "")
    -- laeuft gleich aus -> wieder zeigen
    wp = ns.BarPlan(wbag, {}, { active = true, left = 30, amount = 8 }, { level = 60 })
    eq("bar: weapon enchant expiring", Ids(wp.weapon), "991006")
    eq("bar: weapon enchant left", wp.weapon[1] and wp.weapon[1].left, 30)
    wp = ns.BarPlan(wbag, {}, { active = false }, { level = 60 })
    eq("bar: weapon free", Ids(wp.weapon), "991006")
    -- Leiste aufbauen (ohne Fehler) und Slash-Befehl
    ns.CreateBuffBar()
    ns.UpdateBuffBar()
    SlashCmdList.BUFFBAZAAR("bar lock")
    eq("bar: locked by slash", ns.S.bar.locked, true)
    SlashCmdList.BUFFBAZAAR("bar unlock")
    ns.S.showAll = false
end

-- Slash-Befehle
SlashCmdList.BUFFBAZAAR("check 13446")
SlashCmdList.BUFFBAZAAR("check")
SlashCmdList.BUFFBAZAAR("")

-- Selbst herstellen: Rezept aus dem Berufsfenster (klassische Schnittstelle), Zutaten aus Scan und Haendler
do
    ITEMS[992001] = { name = "Elixir of Craft", subClassID = 2, minLevel = 1, tooltip = { "Use: Increases Agility by 10 for 1 hour." } }
    ITEMS[992002] = { name = "Herb", classID = 7, subClassID = 9, minLevel = 1, tooltip = {} }
    ITEMS[992003] = { name = "Vial", classID = 7, subClassID = 11, minLevel = 1, tooltip = {} }
    local skills = { { "Elixirs", "header" }, { "Elixir of Craft", "optimal", item = 992001, reagents = { { 992002, 2 }, { 992003, 1 } } } }
    GetNumTradeSkills = function() return #skills end
    GetTradeSkillInfo = function(i) return skills[i][1], skills[i][2] end
    GetTradeSkillLine = function() return "Alchemy" end
    GetTradeSkillItemLink = function(i) return skills[i].item and ("|Hitem:" .. skills[i].item .. "::::|h[x]|h") end
    GetTradeSkillNumMade = function() return 1, 1 end
    GetTradeSkillNumReagents = function(i) return skills[i].reagents and #skills[i].reagents or 0 end
    GetTradeSkillReagentInfo = function(i, j) return "r", 0, skills[i].reagents[j][2], 0 end
    GetTradeSkillReagentItemLink = function(i, j) return "|Hitem:" .. skills[i].reagents[j][1] .. "::::|h[r]|h" end
    eq("craft: recipes read", ns.ReadTradeSkill(), 1)
    eq("craft: reagent known", ns.IsReagent(992002), true)
    -- Haendler: Phiole fuer 4 Kupfer
    GetMerchantNumItems = function() return 1 end
    GetMerchantItemInfo = function() return "Vial", 0, 4, 1, -1 end
    GetMerchantItemLink = function() return "|Hitem:992003::::|h[Vial]|h" end
    GetMerchantItemCostInfo = function() return 0 end
    ns.ReadMerchant()
    local db = ns.ScanDB()
    db.items[992002] = { p = 300, t = time() }   -- Kraut 3 Silber
    db.items[992001] = { p = 1000, t = time() }  -- Elixier 10 Silber
    local cost = ns.CraftCost(992001)
    eq("craft: cost = 2 herbs + vial", cost, 2 * 300 + 4)
    table.insert(ns.KNOWN_ITEMS, 992001)
    local savedAll, savedPrice = ns.S.showAll, ns.S.priceSource
    ns.S.showAll, ns.S.priceSource = true, "scan"
    local found
    for _, g in ipairs(ns.BuildList().stock) do
        for _, e in ipairs(g.entries) do if e.id == 992001 then found = e end end
    end
    eq("craft: entry cheaper to craft", found and found.craftCheaper, true)
    eq("craft: entry cost", found and found.craftCost, 604)
    -- Alles auffuellen: 5 Elixiere fehlen, guenstiger selbst -> 10 Kraeuter (AH) und 5 Phiolen (Haendler)
    local list, total, noPrice, extra = ns.RestockPlan({ stock = {
        { label = "Agility", missing = 5, value = found, best = found, entries = { found } },
    } })
    eq("restock craft: one reagent line", #list, 1)
    eq("restock craft: herbs from AH", list[1] and list[1].e.id, 992002)
    eq("restock craft: herb qty", list[1] and list[1].qty, 10)
    eq("restock craft: vial at vendor", extra.vendor[1] and extra.vendor[1].qty, 5)
    eq("restock craft: crafted listed", extra.crafts[1] and extra.crafts[1].qty, 5)
    eq("restock craft: total = herbs", total, 10 * 300)
    -- Kraeuter schon in der Tasche: weniger kaufen
    OWNED = { [992002] = { 4, 4 } }
    list = ns.RestockPlan({ stock = { { label = "Agility", missing = 5, value = found, best = found, entries = { found } } } })
    eq("restock craft: minus owned", list[1] and list[1].qty, 6)
    OWNED = nil
    -- ausgeschaltet: wie bisher das Elixier kaufen
    ns.S.restockCraft = false
    list = ns.RestockPlan({ stock = { { label = "Agility", missing = 5, value = found, best = found, entries = { found } } } })
    eq("restock craft off: buy elixir", list[1] and list[1].e.id, 992001)
    ns.S.restockCraft = true
    -- Zutat ohne Preis: keine Kosten, aber Rezept bekannt
    db.items[992002] = nil
    local c2, priced = ns.CraftCost(992001)
    eq("craft: missing reagent price", c2 == nil and priced == false, true)
    table.remove(ns.KNOWN_ITEMS)
    ns.S.showAll, ns.S.priceSource = savedAll, savedPrice
end

-- Charakterfenster: Eigenschaft aus der Tooltip-Zeile, Werte hochrechnen
eq("stat line", select(2, ns.StatFromLine("Agility 40 (37|cff20ff20+3|r)")), 40)
eq("stat line kind", ns.StatFromLine("Agility 40 (37+3)"), "stat:agi")
eq("no stat line", ns.StatFromLine("Armor 642"), nil)
eq("scale percent", ns.ScaleLine("Increases critical strike chance by 3.7%.", 1.2), "Increases critical strike chance by 4.4%.")
eq("scale integer", ns.ScaleLine("Increases armor by 80.", 1.2), "Increases armor by 96.")
eq("scale german comma", ns.ScaleLine("um 3,7%", 2), "um 7,4%")
eq("scale no number", ns.ScaleLine("Nothing here", 2), nil)
-- Verbesserung fuer Liste und Vorrat: Zeilen mit vorher/nachher, Krit aus dem, was Beweglichkeit gerade bringt
do
    local saved = { UnitStat = UnitStat, UnitPowerType = UnitPowerType }
    UnitStat = function(_, i) return 30, (i == 2 and 40 or i == 4 and 39 or 50) end
    UnitPowerType = function() return 0 end
    UnitPowerMax = function() return 1034 end
    UnitArmor = function() return 2027, 2027 end
    UnitHealthMax = function() return 1791 end
    GetCritChanceFromAgility = function() return 3.7 end   -- 40 Beweglichkeit -> 3.7 %
    GetCritChance = function() return 8.5 end
    GetDodgeChance = function() return 6.0 end
    local function Row(rows, label) for _, r in ipairs(rows or {}) do if r.label == label then return r end end end
    local rows = ns.StatGains("stat:agi", 15)
    eq("gain: agi row", rows and ns.StatGainText(Row(rows, "Agility")), "40 » 55   |cff55ff66+38 %|r")
    eq("gain: armor row", ns.StatGainText(Row(rows, "Armor")), "2027 » 2057   |cff55ff66+1 %|r")
    eq("gain: crit row", ns.StatGainText(Row(rows, "Critical strike")), "8.5 % » 9.9 %   |cff55ff66+1.4|r")
    eq("gain: dodge row", Row(rows, "Dodge") ~= nil, true)
    rows = ns.StatGains("stat:int", 8)
    eq("gain: int mana", ns.StatGainText(Row(rows, "Mana")), "1034 » 1154   |cff55ff66+12 %|r")
    rows = ns.StatGains("maxhp", 120)
    eq("gain: max health", ns.StatGainText(Row(rows, "Health")), "1791 » 1911   |cff55ff66+7 %|r")
    rows = ns.StatGains("food/stat:sta", 5)
    eq("gain: food stamina health", ns.StatGainText(Row(rows, "Health")), "1791 » 1841   |cff55ff66+3 %|r")
    eq("gain: warrior str 2 AP", Row(ns.StatGains("stat:str", 4), "Attack power").plus, 8)
    eq("gain: unknown kind", ns.StatGains("other", 10), nil)
    eq("gain: no arrow glyph", ns.StatGainText(Row(rows, "Health")):find("→", 1, true), nil)
    -- ohne GetCritChanceFromAgility: Krieger auf Stufe 60 -> 20 Beweglichkeit je 1 % Krit
    GetCritChanceFromAgility = nil
    local savedLevel = UnitLevel
    UnitLevel = function() return 60 end
    rows = ns.StatGains("stat:agi", 20)
    eq("gain: crit from class table", Row(rows, "Critical strike") and string.format("%.2f", Row(rows, "Critical strike").plus), "1.00")
    eq("gain: dodge from class table", Row(rows, "Dodge") ~= nil, true)
    -- aus dem Charakterfenster gelernt: 40 Beweglichkeit = 3.7 % Krit, 3.7 % Ausweichen
    ns.LearnStatRatios("stat:agi", 40, { "Increases your critical strike chance by 3.7%.", "Increases armor by 80.", "Increases dodge chance by 3.7%." })
    rows = ns.StatGains("stat:agi", 40)
    eq("gain: learned crit", string.format("%.1f", Row(rows, "Critical strike").plus), "3.7")
    eq("gain: learned dodge", string.format("%.1f", Row(rows, "Dodge").plus), "3.7")
    -- Willenskraft: Hinweis statt Zahl
    rows = ns.StatGains("stat:spi", 10)
    eq("gain: spirit note", Row(rows, "Regeneration") and Row(rows, "Regeneration").note ~= nil, true)
    ns.db.ratios = nil
    UnitLevel = savedLevel
    UnitStat, UnitPowerType = saved.UnitStat, saved.UnitPowerType
    UnitPowerMax, UnitArmor, UnitHealthMax, GetCritChanceFromAgility, GetCritChance, GetDodgeChance = nil, nil, nil, nil, nil, nil
end

-- Buff fehlt: kein Elixier, nicht satt, keine Waffe; Rolle nur, wenn eine bessere in der Tasche ist
do
    local plan = { elixir = { {} }, scroll = {}, food = {}, weapon = { {} } }
    local miss = ns.MissingBuffs(plan, { wellFed = nil }, { active = false })
    local rows = {}
    for _, m in ipairs(miss) do rows[m.row] = m.inBag end
    eq("missing: elixir in bag", rows.elixir, true)
    eq("missing: food not in bag", rows.food, false)
    eq("missing: no scroll warning", rows.scroll, nil)
    eq("missing: weapon in bag", rows.weapon, true)
    local text, urgent = ns.MissingText(miss)
    eq("missing text urgent", urgent, true)
    eq("missing text lists food as not in bags", text:find("Not in your bags", 1, true) ~= nil, true)
    -- alles aktiv
    miss = ns.MissingBuffs({ elixir = {}, scroll = {}, food = {}, weapon = {} }, { { src = "elixir" }, wellFed = 600 }, { active = true })
    eq("missing: nothing", #miss, 0)
end

-- einmal gesehen, bleibt in der Liste: auch wenn ein neuer Scan es nicht findet
do
    local db = ns.ScanDB()
    db.seen = db.seen or {}
    db.seen[993001] = true
    local found = false
    for _, id in ipairs(ns.ScannedItems()) do if id == 993001 then found = true end end
    eq("seen item stays a candidate", found, true)
    db.seen[993001] = nil
end

-- Tooltip nach dem Einloggen erst halb geladen: nicht fuer die ganze Sitzung als "Sonstiges"/"kein Trank" merken
do
    local savedTime = GetTime
    local now = 1000
    GetTime = function() return now end
    ITEMS[994001] = { name = "Elixir of Late Loading", subClassID = 2, minLevel = 1, tooltip = { "Use: Retrieving item information" } }
    local e = ns.Effect(994001)
    eq("half loaded: other at first", e and e.kind, "other")
    ITEMS[994001].tooltip = { "Use: Increases Agility by 10 for 1 hour." }
    eq("half loaded: still cached right away", ns.Effect(994001).kind, "other")
    now = now + 6
    eq("half loaded: read again later", ns.Effect(994001).kind, "stat:agi")
    -- ohne "Benutzen:" zuerst, spaeter mit
    ITEMS[994002] = { name = "Scroll of Late Loading", subClassID = 4, minLevel = 1, tooltip = { "Binds when picked up" } }
    eq("no use line at first", ns.Effect(994002), nil)
    ITEMS[994002].tooltip = { "Use: Increases Stamina by 8 for 30 min." }
    now = now + 6
    eq("use line later", ns.Effect(994002) and ns.Effect(994002).kind, "stat:sta")
    GetTime = savedTime
end

-- Einzelangebot: "quantity" 97, Preis 11s98, ueblich 11s85 je Stueck -> 1 Stueck; echter Stapel bleibt
eq("item stack: offers counted as quantity", ns.ItemAuctionStack(97, 1198, 1185), 1)
eq("item stack: real stack of 5", ns.ItemAuctionStack(5, 5900, 1185), 5)
eq("item stack: no expected price", ns.ItemAuctionStack(3, 100, nil), 3)

print = realPrint
if os.getenv("VERBOSE") then for _, l in ipairs(print_buffer) do print(l) end end
print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
