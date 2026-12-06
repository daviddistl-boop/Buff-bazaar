-- Potion Picker – feste Daten
-- Bekannte Gegenstaende (als Startliste, auch ohne OneForAll und ohne AH-Scan),
-- welche Wirkungen fuer welche Klasse sinnvoll sind und in welcher Reihenfolge die Gruppen stehen.
-- Die Wirkung selbst wird NICHT hier gepflegt, sondern zur Laufzeit aus dem Tooltip gelesen (Effects.lua).
-- Gibt es eine ID im Spiel nicht, faellt sie einfach heraus.

local ADDON, ns = ...

---------------------------------------------------------------------------
-- Startliste: Rollen (kommen nicht aus Berufen, daher fest) und gaengige Traenke/Elixiere
---------------------------------------------------------------------------
ns.KNOWN_ITEMS = {
    -- Rollen: Beweglichkeit, Staerke, Intelligenz, Ausdauer, Willenskraft, Schutz (I - IV)
    3012, 1477, 4425, 10309,
    954, 2289, 4426, 10310,
    955, 2290, 4419, 10308,
    1180, 1711, 4422, 10307,
    1181, 1712, 4424, 10306,
    3013, 1478, 4421, 10305,
    -- Heiltraenke
    118, 858, 929, 1710, 3928, 13446,
    -- Manatraenke
    2455, 3385, 3827, 6149, 13443, 13444,
    -- Verjuengung, Wut
    2456, 18253, 5631, 5633, 13442,
    -- Elixiere
    2454, 2457, 2458, 3390, 3391, 3825, 8949, 9187, 13452, 9206, 3383, 9179, 13447,
    5997, 3389, 8951, 13445, 6373, 21546, 9264, 17708, 9155, 13454, 13453, 20007,
    -- Flaeschchen
    13510, 13511, 13512, 13513,
    -- Nuetzliches: Schnelligkeit, Freie Aktion, Eingeschraenkte Unverwundbarkeit
    2459, 5634, 3387,
    -- Schutztraenke
    6048, 6049, 6050, 6051, 6052, 13456, 13457, 13458, 13459, 13461,
}

---------------------------------------------------------------------------
-- Gruppen in fester Reihenfolge. Schluessel wie in Effects.lua.
---------------------------------------------------------------------------
ns.GROUP_ORDER = {
    "heal", "mana", "heal_mana", "mp5", "rage", "maxhp", "maxmana",
    "stat:str", "stat:agi", "stat:sta", "stat:int", "stat:spi", "stat:all",
    "ap", "sp", "sp:fire", "sp:frost", "sp:shadow", "sp:arcane", "sp:nature", "sp:holy", "healing",
    "armor",
    "absorb:fire", "absorb:frost", "absorb:nature", "absorb:shadow", "absorb:arcane", "absorb:holy", "absorb",
    "resist:all", "resist:fire", "resist:frost", "resist:nature", "resist:shadow", "resist:arcane",
    "other",
}

---------------------------------------------------------------------------
-- Welche Wirkungen fuer welche Klasse sinnvoll sind.
-- Gemeinsam: Heilung, Ausdauer, Ruestung, Schutz und Widerstand, "Sonstiges".
---------------------------------------------------------------------------
local COMMON = {
    "heal", "maxhp", "stat:sta", "stat:all", "armor", "heal_mana", "other",
    "absorb", "absorb:fire", "absorb:frost", "absorb:nature", "absorb:shadow", "absorb:arcane", "absorb:holy",
    "resist:all", "resist:fire", "resist:frost", "resist:nature", "resist:shadow", "resist:arcane",
}
local CASTER = { "mana", "mp5", "maxmana", "stat:int", "stat:spi" }

local CLASS = {
    WARRIOR = { "rage", "stat:str", "stat:agi", "ap" },
    ROGUE   = { "stat:agi", "stat:str", "ap" },
    HUNTER  = { "mana", "mp5", "maxmana", "stat:agi", "stat:int", "ap" },
    PALADIN = { CASTER, "stat:str", "stat:agi", "ap", "sp", "sp:holy", "healing" },
    SHAMAN  = { CASTER, "stat:str", "stat:agi", "ap", "sp", "sp:fire", "sp:frost", "sp:nature", "healing" },
    DRUID   = { CASTER, "rage", "stat:str", "stat:agi", "ap", "sp", "sp:arcane", "sp:nature", "healing" },
    PRIEST  = { CASTER, "sp", "sp:shadow", "sp:holy", "healing" },
    MAGE    = { CASTER, "sp", "sp:fire", "sp:frost", "sp:arcane" },
    WARLOCK = { CASTER, "sp", "sp:shadow", "sp:fire" },
}

local function Add(set, list)
    for _, v in ipairs(list) do
        if type(v) == "table" then Add(set, v) else set[v] = true end
    end
end

-- Menge der sinnvollen Wirkungen; nil = unbekannte Klasse (dann gilt alles)
function ns.RelevantKinds(classToken)
    local extra = CLASS[classToken or ""]
    if not extra then return nil end
    local set = {}
    Add(set, COMMON)
    Add(set, extra)
    return set
end
