-- Sanctum / Data.lua
-- Static reference data: class click-cast kits, downrank spells and their rank
-- tables, dispel map, tracked auras, goals checklist tables and the default sequence.
--
-- Item IDs are vanilla 1.12 references, unverified on WoW: Forever.
-- Required levels are read live from the client (GetItemInfo) when cached,
-- so a wrong level here self-corrects; a wrong ID simply never matches.

local _, ns = ...
ns.Data = ns.Data or {}
local D = ns.Data

---------------------------------------------------------------------------
-- Click-cast slots, in display order.
-- key = attribute modifier prefix + mouse button number.
---------------------------------------------------------------------------
D.clickSlots = {
    { key = "1",        mod = "",       button = 1, label = "Left click" },
    { key = "2",        mod = "",       button = 2, label = "Right click" },
    { key = "3",        mod = "",       button = 3, label = "Middle click" },
    { key = "shift-1",  mod = "shift-", button = 1, label = "Shift + Left click" },
    { key = "shift-2",  mod = "shift-", button = 2, label = "Shift + Right click" },
    { key = "shift-3",  mod = "shift-", button = 3, label = "Shift + Middle click" },
    { key = "ctrl-1",   mod = "ctrl-",  button = 1, label = "Ctrl + Left click" },
    { key = "ctrl-2",   mod = "ctrl-",  button = 2, label = "Ctrl + Right click" },
    { key = "alt-1",    mod = "alt-",   button = 1, label = "Alt + Left click" },
    { key = "alt-2",    mod = "alt-",   button = 2, label = "Alt + Right click" },
    { key = "4",        mod = "",       button = 4, label = "Mouse button 4" },
    { key = "5",        mod = "",       button = 5, label = "Mouse button 5" },
}

-- Binding values:
--   "Spell A|Spell B|Spell C"  priority list - first KNOWN spell is used,
--                              so bindings upgrade themselves as you level.
--   "@target"                  target the unit
--   "@menu"                    open the unit menu
--   ""                         unbound
-- Kits only seed NEW characters (and /sanc defaults); saved bindings are never
-- rewritten. Talent spells (Penance, Prayer of Mending, Holy Shock, Light's Vigil,
-- Riptide, Wild Growth, Swiftmend) and Oath of Light simply stay unbound until
-- learnt, so the same kit works from level 1.
D.classKits = {
    PRIEST = {
        ["1"]       = "Heal|Lesser Heal",
        ["2"]       = "Renew",
        ["3"]       = "Resurrection",
        ["shift-1"] = "Flash Heal|Lesser Heal",
        ["shift-2"] = "Power Word: Shield",
        ["shift-3"] = "Power Word: Fortitude",
        ["ctrl-1"]  = "Greater Heal|Heal|Lesser Heal",
        ["ctrl-2"]  = "Dispel Magic",
        ["alt-1"]   = "@target",
        ["alt-2"]   = "Abolish Disease|Cure Disease",
        ["4"]       = "Prayer of Healing",
        -- Talent heals first (Penance Disc 30, Prayer of Mending Holy 40), else Fear Ward (every race, 20).
        ["5"]       = "Penance|Prayer of Mending|Fear Ward",
    },
    PALADIN = {
        ["1"] = "Holy Light", ["2"] = "Blessing of Wisdom|Blessing of Might", ["3"] = "Redemption",
        ["shift-1"] = "Flash of Light|Holy Light", ["shift-2"] = "Lay on Hands", ["shift-3"] = "Holy Shock",
        ["ctrl-1"] = "Light's Vigil", ["ctrl-2"] = "Cleanse|Purify", ["alt-1"] = "@target",
        -- Oath of Light (Holy talent, 60 min on one ally, usually the tank), else Kings (baseline 20).
        ["alt-2"] = "Blessing of Protection", ["4"] = "Oath of Light|Blessing of Kings", ["5"] = "",
    },
    DRUID = {
        -- Revive (out-of-combat res, 12) on Middle; Rebirth (combat res, 20, reagent, 30 min
        -- cooldown) on its own slot so the first-known rule never hides one behind the other.
        ["1"] = "Healing Touch", ["2"] = "Rejuvenation", ["3"] = "Revive",
        ["shift-1"] = "Regrowth|Healing Touch", ["shift-2"] = "Mark of the Wild", ["shift-3"] = "Rebirth",
        ["ctrl-1"] = "Wild Growth", ["ctrl-2"] = "Remove Curse", ["alt-1"] = "@target",
        ["alt-2"] = "Abolish Poison|Cure Poison", ["4"] = "Swiftmend", ["5"] = "Innervate",
    },
    SHAMAN = {
        ["1"] = "Healing Wave", ["2"] = "Chain Heal|Healing Wave", ["3"] = "Ancestral Spirit",
        ["shift-1"] = "Lesser Healing Wave|Healing Wave", ["shift-2"] = "Riptide", ["shift-3"] = "",
        ["ctrl-1"] = "", ["ctrl-2"] = "Cure Poison", ["alt-1"] = "@target",
        ["alt-2"] = "Cure Disease", ["4"] = "", ["5"] = "",
    },
    DEFAULT = {
        ["1"] = "@target", ["2"] = "@menu",
    },
}

-- Ranked heals, heal-over-time spells and shields that can be downranked (the optional
-- three-zone bars): single-target spells plus the two targeted group heals people
-- traditionally downrank, Prayer of Healing and Chain Heal. Anything not listed (buffs,
-- dispels, resurrections, Tranquility, Wild Growth, Light's Vigil, Lay on Hands) casts
-- normally in every zone. Names checked against the Forever spell data (R3, Dec 2026).
D.downrankable = {
    ["Lesser Heal"] = true, ["Heal"] = true, ["Greater Heal"] = true, ["Flash Heal"] = true, ["Renew"] = true,
    ["Power Word: Shield"] = true, ["Prayer of Healing"] = true, ["Penance"] = true,
    ["Healing Touch"] = true, ["Regrowth"] = true, ["Rejuvenation"] = true,
    ["Holy Light"] = true, ["Flash of Light"] = true, ["Holy Shock"] = true,
    ["Healing Wave"] = true, ["Lesser Healing Wave"] = true, ["Chain Heal"] = true, ["Riptide"] = true,
}

-- Rank truth for the downrank thirds (Step 8): D.spellRanks[name] = ordered ranks,
-- rank 1 first, { id = spell ID, lvl = level the rank is learnt }. Used with
-- IsPlayerSpell(id) when the spellbook collapses ranks, and to read "Rank N" from a
-- trainer's required level (L.RankFromLevel).
-- Every ID and level below was read from the Wowhead Forever tooltip API
-- (nether.wowhead.com/forever/tooltip/spell/<id>, 4 Dec 2026): the name matched and
-- "Requires level" matched R3. They are the classic 1.12 IDs; Forever kept them.
-- Prayer of Healing has two ranks at 60 (ranks 4 and 5, both "Requires level 60").
--
-- Talent heals are left out on purpose (never guess an ID):
--   Penance (Disc, 30/40/50/60): rank 1 = 402174 (L30, verified); ranks 2-4 not found.
--   Holy Shock (Holy, 30/40/48/56): ranks 2-4 = 20473/20929/20930 (L40/48/56, verified);
--     the new Forever rank 1 at 30 was not found.
--   Riptide (Resto, 40/50/60): rank 1 = 408521 (L40, verified); ranks 2-3 not found.
--   Not downrankable, for reference: Prayer of Mending rank 1 = 401859 (L40),
--     Wild Growth rank 1 = 408120 (L40). Ranks per R3 come from method.gg (medium).
-- With no entry here these spells fall back to the spellbook rank scan.
--
-- Downrank penalty, for picking the low third:
--   Classic 1.12 rule: a rank learnt below level 20 keeps only
--     1 - (20 - learn level) * 0.0375 of its +healing coefficient (rankedboost.com
--     Forever downranking pages, which label it the Classic Era rule, "Forever has not
--     confirmed this", updated 26 Nov 2026).
--   Forever beta dev notes (8 Oct 2026, reported by mein-mmo.de): ranks "well below
--     what's appropriate for your level" get less benefit from +healing and a lower proc
--     chance. No exact threshold published; a later pcgames.de headline says the penalty
--     was lifted "with one exception" (article not readable). Treat as unconfirmed.
--   Sanctum therefore uses a 16-level window: low = lowest rank learnt at or after
--     player level - 16 (10 left only two usable ranks, so the middle third matched the right). D.spellRankLevelPenalty holds those numbers for Logic.
D.spellRankLevelPenalty = {
    below = 20,         -- classic: ranks learnt below this level lose coefficient
    perLevel = 0.0375,  -- ...this much per level under `below` (classic, unconfirmed on Forever)
    window = 16,        -- prefer ranks learnt within this many levels of yours (Insights will tell if right)
}

D.spellRanks = {
    -- Priest
    ["Lesser Heal"] = {
        { id = 2050, lvl = 1 }, { id = 2052, lvl = 4 }, { id = 2053, lvl = 10 },
    },
    ["Heal"] = {
        { id = 2054, lvl = 16 }, { id = 2055, lvl = 22 }, { id = 6063, lvl = 28 }, { id = 6064, lvl = 34 },
    },
    ["Greater Heal"] = {
        { id = 2060, lvl = 40 }, { id = 10963, lvl = 46 }, { id = 10964, lvl = 52 }, { id = 10965, lvl = 58 },
        { id = 25314, lvl = 60 },
    },
    ["Flash Heal"] = {
        { id = 2061, lvl = 20 }, { id = 9472, lvl = 26 }, { id = 9473, lvl = 32 }, { id = 9474, lvl = 38 },
        { id = 10915, lvl = 44 }, { id = 10916, lvl = 50 }, { id = 10917, lvl = 56 },
    },
    ["Renew"] = {
        { id = 139, lvl = 8 }, { id = 6074, lvl = 14 }, { id = 6075, lvl = 20 }, { id = 6076, lvl = 26 },
        { id = 6077, lvl = 32 }, { id = 6078, lvl = 38 }, { id = 10927, lvl = 44 }, { id = 10928, lvl = 50 },
        { id = 10929, lvl = 56 }, { id = 25315, lvl = 60 },
    },
    ["Power Word: Shield"] = {
        { id = 17, lvl = 6 }, { id = 592, lvl = 12 }, { id = 600, lvl = 18 }, { id = 3747, lvl = 24 },
        { id = 6065, lvl = 30 }, { id = 6066, lvl = 36 }, { id = 10898, lvl = 42 }, { id = 10899, lvl = 48 },
        { id = 10900, lvl = 54 }, { id = 10901, lvl = 60 },
    },
    ["Prayer of Healing"] = {
        { id = 596, lvl = 30 }, { id = 996, lvl = 40 }, { id = 10960, lvl = 50 }, { id = 10961, lvl = 60 },
        { id = 25316, lvl = 60 },
    },
    -- Druid
    ["Healing Touch"] = {
        { id = 5185, lvl = 1 }, { id = 5186, lvl = 8 }, { id = 5187, lvl = 14 }, { id = 5188, lvl = 20 },
        { id = 5189, lvl = 26 }, { id = 6778, lvl = 32 }, { id = 8903, lvl = 38 }, { id = 9758, lvl = 44 },
        { id = 9888, lvl = 50 }, { id = 9889, lvl = 56 }, { id = 25297, lvl = 60 },
    },
    ["Rejuvenation"] = {
        { id = 774, lvl = 4 }, { id = 1058, lvl = 10 }, { id = 1430, lvl = 16 }, { id = 2090, lvl = 22 },
        { id = 2091, lvl = 28 }, { id = 3627, lvl = 34 }, { id = 8910, lvl = 40 }, { id = 9839, lvl = 46 },
        { id = 9840, lvl = 52 }, { id = 9841, lvl = 58 }, { id = 25299, lvl = 60 },
    },
    ["Regrowth"] = {
        { id = 8936, lvl = 12 }, { id = 8938, lvl = 18 }, { id = 8939, lvl = 24 }, { id = 8940, lvl = 30 },
        { id = 8941, lvl = 36 }, { id = 9750, lvl = 42 }, { id = 9856, lvl = 48 }, { id = 9857, lvl = 54 },
        { id = 9858, lvl = 60 },
    },
    -- Paladin
    ["Holy Light"] = {
        { id = 635, lvl = 1 }, { id = 639, lvl = 6 }, { id = 647, lvl = 14 }, { id = 1026, lvl = 22 },
        { id = 1042, lvl = 30 }, { id = 3472, lvl = 38 }, { id = 10328, lvl = 46 }, { id = 10329, lvl = 54 },
        { id = 25292, lvl = 60 },
    },
    ["Flash of Light"] = {
        { id = 19750, lvl = 20 }, { id = 19939, lvl = 26 }, { id = 19940, lvl = 34 }, { id = 19941, lvl = 42 },
        { id = 19942, lvl = 50 }, { id = 19943, lvl = 58 },
    },
    -- Shaman
    ["Healing Wave"] = {
        { id = 331, lvl = 1 }, { id = 332, lvl = 6 }, { id = 547, lvl = 12 }, { id = 913, lvl = 18 },
        { id = 939, lvl = 24 }, { id = 959, lvl = 32 }, { id = 8005, lvl = 40 }, { id = 10395, lvl = 48 },
        { id = 10396, lvl = 56 }, { id = 25357, lvl = 60 },
    },
    ["Lesser Healing Wave"] = {
        { id = 8004, lvl = 20 }, { id = 8008, lvl = 28 }, { id = 8010, lvl = 36 }, { id = 10466, lvl = 44 },
        { id = 10467, lvl = 52 }, { id = 10468, lvl = 60 },
    },
    ["Chain Heal"] = {
        { id = 1064, lvl = 40 }, { id = 10622, lvl = 46 }, { id = 10623, lvl = 54 },
    },
}

-- Which dispel types each known spell lets you remove.
D.dispelSpells = {
    ["Dispel Magic"]    = { Magic = true },
    ["Cure Disease"]    = { Disease = true },
    ["Abolish Disease"] = { Disease = true },
    ["Purify"]          = { Poison = true, Disease = true },
    ["Cleanse"]         = { Magic = true, Poison = true, Disease = true },
    ["Remove Curse"]    = { Curse = true },
    ["Remove Lesser Curse"] = { Curse = true },
    ["Cure Poison"]     = { Poison = true },
    ["Abolish Poison"]  = { Poison = true },
}

D.dispelColours = {
    Magic   = { 0.20, 0.60, 1.00 },
    Curse   = { 0.60, 0.00, 1.00 },
    Disease = { 0.60, 0.40, 0.00 },
    Poison  = { 0.00, 0.60, 0.00 },
}

-- Corner indicators on unit frames. filter HELPFUL/HARMFUL, mine = only your casts.
D.trackedAuras = {
    PRIEST = {
        { name = "Renew",              filter = "HELPFUL", mine = true,  colour = { 0.2, 1.0, 0.2 } },
        { name = "Power Word: Shield", filter = "HELPFUL", mine = false, colour = { 1.0, 1.0, 1.0 } },
        { name = "Prayer of Mending",  filter = "HELPFUL", mine = true,  colour = { 1.0, 0.8, 0.4 } },
        { name = "Weakened Soul",      filter = "HARMFUL", mine = false, colour = { 0.8, 0.2, 0.2 } },
    },
    -- Bloom (Resto talent) is an on-expiry heal, not an aura, so there is nothing to track.
    DRUID = {
        { name = "Rejuvenation", filter = "HELPFUL", mine = true, colour = { 0.8, 0.3, 1.0 } },
        { name = "Regrowth",     filter = "HELPFUL", mine = true, colour = { 0.2, 1.0, 0.2 } },
        { name = "Wild Growth",  filter = "HELPFUL", mine = true, colour = { 0.6, 1.0, 0.6 } },
    },
    PALADIN = {
        { name = "Light's Vigil", filter = "HELPFUL", mine = true,  colour = { 1.0, 0.9, 0.3 } },
        { name = "Oath of Light", filter = "HELPFUL", mine = true,  colour = { 1.0, 1.0, 0.6 } },
        { name = "Forbearance",   filter = "HARMFUL", mine = false, colour = { 0.8, 0.2, 0.2 } },
    },
    SHAMAN = {
        { name = "Riptide",             filter = "HELPFUL", mine = true,  colour = { 0.2, 0.6, 1.0 } },
        { name = "Ancestral Fortitude", filter = "HELPFUL", mine = false, colour = { 0.6, 0.9, 0.3 } },
    },
}

-- Group buff you are responsible for: a small dot shows on frames missing it (out of combat).
D.groupBuff = {
    PRIEST  = { "Power Word: Fortitude", "Prayer of Fortitude" },
    DRUID   = { "Mark of the Wild", "Gift of the Wild" },
}

---------------------------------------------------------------------------
-- Goals checklist
---------------------------------------------------------------------------
D.goals = {
    -- Gear: inventory slot id, label, level from which an EMPTY slot is flagged,
    -- and whether the slot is expected to carry an enchant (checked from enchantFromLevel).
    gearSlots = {
        { id = 1,  name = "Head",      emptyFrom = 10 },
        { id = 2,  name = "Neck",      emptyFrom = 25 },
        { id = 3,  name = "Shoulder",  emptyFrom = 20 },
        { id = 15, name = "Back",      emptyFrom = 10, enchant = true },
        { id = 5,  name = "Chest",     emptyFrom = 5,  enchant = true },
        { id = 9,  name = "Wrist",     emptyFrom = 10, enchant = true },
        { id = 10, name = "Hands",     emptyFrom = 10, enchant = true },
        { id = 6,  name = "Waist",     emptyFrom = 10 },
        { id = 7,  name = "Legs",      emptyFrom = 5 },
        { id = 8,  name = "Feet",      emptyFrom = 5,  enchant = true },
        { id = 11, name = "Ring 1",    emptyFrom = 25 },
        { id = 12, name = "Ring 2",    emptyFrom = 30 },
        { id = 13, name = "Trinket 1", emptyFrom = 40 },
        { id = 14, name = "Trinket 2", emptyFrom = 50 },
        { id = 16, name = "Main Hand", emptyFrom = 1,  enchant = true },
        { id = 18, name = "Wand",      emptyFrom = 5 },
    },
    enchantFromLevel = 15,  -- enchants flagged from this level (configurable in SanctumDB)

    -- Healer enchant suggestions per slot, cheapest to best. lvl = the character level
    -- at which the enchant's materials are realistically available. Names are the
    -- recipe names (Enchant <Slot> - <name>). Researched 5 Oct 2026 from the Forever
    -- client enchant table (foreverchanges.pro), which renamed the Mana chest line to
    -- Intellect and added the Healing Power bracers and caster weapon procs.
    -- Gloves have no healer enchant before the Ahn'Qiraj Healing Power one, and
    -- one-handers nothing before Revelation, so those slots aren't flagged earlier.
    enchants = {
        ["Back"] = {
            { lvl = 10, name = "Minor Protection" }, { lvl = 15, name = "Lesser Protection" },
            { lvl = 25, name = "Defense" }, { lvl = 38, name = "Greater Defense" },
            { lvl = 55, name = "Superior Defense" },
        },
        ["Chest"] = {
            { lvl = 8, name = "Minor Intellect" }, { lvl = 12, name = "Lesser Intellect" },
            { lvl = 22, name = "Intellect" }, { lvl = 32, name = "Greater Intellect" },
            { lvl = 45, name = "Superior Intellect" }, { lvl = 55, name = "Major Intellect" },
        },
        ["Wrist"] = {
            { lvl = 10, name = "Minor Spirit" }, { lvl = 22, name = "Lesser Intellect" },
            { lvl = 35, name = "Lesser Healing Power (Gorhak, Desolace)" },
            { lvl = 58, name = "Healing Power (Argent Dawn revered)" },
        },
        ["Hands"] = {
            { lvl = 60, name = "Healing Power (Ahn'Qiraj)" },
        },
        ["Feet"] = {
            { lvl = 15, name = "Minor Stamina" }, { lvl = 28, name = "Lesser Stamina" },
            { lvl = 40, name = "Minor Speed" },
        },
        ["Main Hand"] = {
            { lvl = 22, name = "Revelation (Merchant's Favor)" },
            { lvl = 58, name = "Mighty Intellect (Thorium Brotherhood)" },
            { lvl = 60, name = "Healing Power (Molten Core)" },
        },
        ["Two-Hand"] = {
            { lvl = 15, name = "Lesser Intellect" }, { lvl = 58, name = "Major Intellect" },
            { lvl = 60, name = "Mighty Healing Power (Merchant's Favor)" },
        },
    },
    staleWarn = 10,         -- item required level this far below yours -> amber
    staleBad  = 16,         -- ...this far below -> red
    durWarn = 0.40,
    durBad  = 0.20,
    minFreeBagSlots = 4,

    -- Consumables. Best tier is the highest whose required level <= yours.
    consumablesFrom = 5,
    consumables = {
        {
            label = "Healing Potion", min = 5,
            tiers = {
                { id = 118,   lvl = 1,  name = "Minor Healing Potion" },
                { id = 858,   lvl = 3,  name = "Lesser Healing Potion" },
                { id = 929,   lvl = 12, name = "Healing Potion" },
                { id = 1710,  lvl = 21, name = "Greater Healing Potion" },
                { id = 3928,  lvl = 35, name = "Superior Healing Potion" },
                { id = 13446, lvl = 45, name = "Major Healing Potion" },
            },
        },
        {
            label = "Mana Potion", min = 5, from = 10,
            tiers = {
                { id = 2455,  lvl = 5,  name = "Minor Mana Potion" },
                { id = 3385,  lvl = 14, name = "Lesser Mana Potion" },
                { id = 3827,  lvl = 22, name = "Mana Potion" },
                { id = 6149,  lvl = 31, name = "Greater Mana Potion" },
                { id = 13443, lvl = 41, name = "Superior Mana Potion" },
                { id = 13444, lvl = 49, name = "Major Mana Potion" },
            },
        },
        {
            label = "Drink", min = 20,
            tiers = {
                { id = 159,  lvl = 1,  name = "Refreshing Spring Water" },
                { id = 5350, lvl = 1,  name = "Conjured Water" },
                { id = 1179, lvl = 5,  name = "Ice Cold Milk" },
                { id = 2288, lvl = 5,  name = "Conjured Fresh Water" },
                { id = 1205, lvl = 15, name = "Melon Juice" },
                { id = 2136, lvl = 15, name = "Conjured Purified Water" },
                { id = 1708, lvl = 25, name = "Sweet Nectar" },
                { id = 3772, lvl = 25, name = "Conjured Spring Water" },
                { id = 1645, lvl = 35, name = "Moonberry Juice" },
                { id = 8077, lvl = 35, name = "Conjured Mineral Water" },
                { id = 8766, lvl = 45, name = "Morning Glory Dew" },
                { id = 8078, lvl = 45, name = "Conjured Sparkling Water" },
                { id = 8079, lvl = 55, name = "Conjured Crystal Water" },
            },
        },
        {
            label = "Buff Food", min = 5, from = 10,
            tiers = {
                { id = 6888,  lvl = 1,  name = "Herb Baked Egg" },
                { id = 5527,  lvl = 15, name = "Goblin Deviled Clams" },
                { id = 3729,  lvl = 25, name = "Soothing Turtle Bisque" },
                { id = 12218, lvl = 35, name = "Monster Omelet" },
                { id = 13931, lvl = 35, name = "Nightfin Soup" },
                { id = 18045, lvl = 40, name = "Tender Wolf Steak" },
                { id = 18254, lvl = 45, name = "Runn Tum Tuber Surprise" },
            },
        },
    },

    -- Self-buffs that should be up when out of combat (only checked if the spell is known).
    selfBuffs = {
        PRIEST = {
            { spell = "Power Word: Fortitude", accept = { "Power Word: Fortitude", "Prayer of Fortitude" } },
            { spell = "Inner Fire",            accept = { "Inner Fire" } },
        },
        DRUID   = { { spell = "Mark of the Wild", accept = { "Mark of the Wild", "Gift of the Wild" } } },
        PALADIN = { { spell = "Devotion Aura", accept = { "Devotion Aura", "Concentration Aura", "Retribution Aura",
                      "Shadow Resistance Aura", "Frost Resistance Aura", "Fire Resistance Aura" } } },
        SHAMAN  = { { spell = "Lightning Shield", accept = { "Lightning Shield", "Water Shield" } } },
    },

    -- Reagents, only checked once the spell that needs them is known. One row per
    -- reagent: spell = the first spell (by learn level) that needs it, ids = item IDs
    -- that count towards min. Logic.EvaluateReagents keys on the spell NAME only, so it
    -- cannot tell ranks apart. Item IDs checked on the Wowhead Forever item tooltips (R3).
    --   Holy Candle 17028: Prayer of Fortitude rank 1 (48).
    --   Sacred Candle 17029: Prayer of Fortitude rank 2 (60), Prayer of Spirit (60),
    --     Prayer of Shadow Protection (56). Keyed on Prayer of Shadow Protection, the
    --     first of the three to be learnt, so it shows as one row, not three.
    --   Symbol of Kings 21177: every Greater Blessing (Might 52, Wisdom 54, Kings 60).
    --   Wild Berries 17021 / Wild Thornroot 17026: Gift of the Wild rank 1 (50) / 2 (60).
    reagents = {
        PRIEST = {
            { spell = "Prayer of Fortitude", label = "Candles", min = 10, ids = { 17028, 17029 } },
            { spell = "Prayer of Shadow Protection", label = "Sacred Candle", min = 10, ids = { 17029 } },
        },
        PALADIN = {
            { spell = "Divine Intervention", label = "Symbol of Divinity", min = 1, ids = { 17033 } },
            { spell = "Greater Blessing of Might", label = "Symbol of Kings", min = 20, ids = { 21177 } },
        },
        DRUID = {
            { spell = "Rebirth", label = "Rebirth reagent", min = 1, ids = { 17034, 17035, 17036, 17037, 17038 } },
            { spell = "Gift of the Wild", label = "Wild Berries / Thornroot", min = 10, ids = { 17021, 17026 } },
        },
        SHAMAN = {
            { spell = "Reincarnation", label = "Ankh", min = 1, ids = { 17030 } },
        },
    },
}

---------------------------------------------------------------------------
-- Buff watch: self buffs offered in the dropdown. An entry appears once you
-- know any spell in `needs` (default: `accept`). `accept` = any of these auras
-- counts as up. `weapon` = temporary main-hand weapon enchant (Shaman imbues).
-- Anything currently on you (Arcane Intellect from a mage, etc.) is offered too.
---------------------------------------------------------------------------
D.buffWatch = {
    PRIEST = {
        { key = "Power Word: Fortitude", accept = { "Power Word: Fortitude", "Prayer of Fortitude" } },
        { key = "Inner Fire", accept = { "Inner Fire" } },
        { key = "Divine Spirit", accept = { "Divine Spirit", "Prayer of Spirit" } },
        { key = "Shadow Protection", accept = { "Shadow Protection", "Prayer of Shadow Protection" } },
        { key = "Fear Ward", accept = { "Fear Ward" } },
        { key = "Shadowguard", accept = { "Shadowguard" } },
        { key = "Touch of Weakness", accept = { "Touch of Weakness" } },
    },
    DRUID = {
        { key = "Mark of the Wild", accept = { "Mark of the Wild", "Gift of the Wild" } },
        { key = "Thorns", accept = { "Thorns" } },
        { key = "Omen of Clarity", accept = { "Omen of Clarity" } },
    },
    PALADIN = {
        { key = "Aura", label = "Aura (any)", icon = "Interface\\Icons\\Spell_Holy_DevotionAura",
          accept = { "Devotion Aura", "Retribution Aura", "Concentration Aura", "Shadow Resistance Aura",
                     "Frost Resistance Aura", "Fire Resistance Aura" } },
        { key = "Blessing", label = "Blessing (any)", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice",
          accept = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings",
                     "Greater Blessing of Might", "Greater Blessing of Wisdom", "Greater Blessing of Kings" } },
        { key = "Seal", label = "Seal (any)", icon = "Interface\\Icons\\Ability_ThunderBolt",
          accept = { "Seal of Righteousness", "Seal of the Crusader", "Seal of Justice", "Seal of Light",
                     "Seal of Wisdom", "Seal of Command", "Seal of Fury" } },
        { key = "Righteous Fury", accept = { "Righteous Fury" } },
    },
    SHAMAN = {
        { key = "Lightning Shield", accept = { "Lightning Shield" } },
        { key = "Water Shield", accept = { "Water Shield" } },
        { key = "Weapon imbue", label = "Weapon imbue (main hand)", weapon = true,
          icon = "Interface\\Icons\\Spell_Nature_RockBiter",
          needs = { "Rockbiter Weapon", "Flametongue Weapon", "Frostbrand Weapon", "Windfury Weapon" } },
    },
}

---------------------------------------------------------------------------
-- Debuff watch (0.7.0): debuffs on you offered in the dropdown. ALL is offered to
-- every class; anything harmful currently on you is offered too.
---------------------------------------------------------------------------
D.debuffWatch = {
    ALL = {
        { key = "Resurrection Sickness" },
        { key = "Recently Bandaged" },
    },
    PRIEST = {
        { key = "Weakened Soul" },
    },
    PALADIN = {
        { key = "Forbearance" },
    },
}

---------------------------------------------------------------------------
-- Alert panel sounds (0.7.0). Picked from the Sound dropdown in the Buff watch menu.
---------------------------------------------------------------------------
D.alertSounds = {
    { key = "trombone", label = "Sad Trombone", file = "Interface\\AddOns\\SanctumMini\\Sounds\\SadTrombone.ogg" },
    { key = "duck", label = "Panic Duck", file = "Interface\\AddOns\\SanctumMini\\Sounds\\PanicDuck.ogg" },
    { key = "boing", label = "Boing Bonk", file = "Interface\\AddOns\\SanctumMini\\Sounds\\BoingBonk.ogg" },
    { key = "kazoo", label = "Kazoo Fanfare", file = "Interface\\AddOns\\SanctumMini\\Sounds\\KazooFanfare.ogg" },
    { key = "cuckoo", label = "Cuckoo Clock", file = "Interface\\AddOns\\SanctumMini\\Sounds\\CuckooClock.ogg" },
    { key = "slide", label = "Slide Whistle", file = "Interface\\AddOns\\SanctumMini\\Sounds\\SlideWhistle.ogg" },
    { key = "honk", label = "Honk Honk", file = "Interface\\AddOns\\SanctumMini\\Sounds\\HonkHonk.ogg" },
    { key = "awooga", label = "Awooga", file = "Interface\\AddOns\\SanctumMini\\Sounds\\Awooga.ogg" },
    { key = "raid", label = "Raid warning", kit = 8959 },
    { key = "off", label = "Off" },
}

---------------------------------------------------------------------------
-- Default GSE-style sequence. One step fires per key press; KeyPress lines
-- run on every press, PostMacro lines after the step.
---------------------------------------------------------------------------
D.defaultSequences = {
    PRIEST = {
        name = "Priest levelling DPS",
        -- Lines with spells you don't know yet are skipped automatically and
        -- switch on when you learn them (Mind Flay is a Shadow talent).
        keyPress = {
            "/targetenemy [noharm][dead]",
            "/cast [mod:shift,@player] Power Word: Shield",
        },
        steps = {
            "/castsequence [harm,nodead] reset=target Shadow Word: Pain, null",
            "/cast [harm,nodead] Mind Blast",
            "/cast [harm,nodead] Mind Flay",
            "/castsequence [harm,nodead] reset=target Shadow Word: Pain, null",
            "/cast [harm,nodead] !Shoot",
        },
        postMacro = {},
    },
    DRUID = {
        name = "Druid levelling DPS",
        -- Caster form. Feral builds get a Cat Form sequence from the talent planner.
        keyPress = { "/targetenemy [noharm][dead]" },
        steps = {
            "/castsequence [harm,nodead] reset=target Moonfire, null",
            "/castsequence [harm,nodead] reset=target Insect Swarm, null",
            "/cast [harm,nodead] Wrath",
        },
        postMacro = {},
    },
    PALADIN = {
        name = "Paladin levelling DPS",
        -- Seals last 30 sec in Forever and Judgement no longer consumes them,
        -- so the seal goes up once per target.
        keyPress = { "/targetenemy [noharm][dead]", "/startattack" },
        steps = {
            "/castsequence [harm,nodead] reset=target Seal of Righteousness, null",
            "/cast [harm,nodead] Judgement",
            "/cast [harm,nodead] Holy Strike",
        },
        postMacro = {},
    },
    SHAMAN = {
        name = "Shaman levelling DPS",
        keyPress = { "/targetenemy [noharm][dead]" },
        steps = {
            "/castsequence [harm,nodead] reset=target Flame Shock, null",
            "/cast [harm,nodead] Stormstrike",
            "/cast [harm,nodead] Lightning Bolt",
        },
        postMacro = {},
    },
    DEFAULT = {
        name = "Empty",
        keyPress = { "/targetenemy [noharm][dead]" },
        steps = { "/startattack" },
        postMacro = {},
    },
}
