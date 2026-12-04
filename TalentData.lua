-- Sanctum / TalentData.lua
-- WoW: Forever talent trees and recommended builds for the healing classes
-- Trees re-researched 4 Dec 2026 against the live 1.60.1 client: timesaver.gg
-- calculators (read from client data, checked 3 Dec 2026, include the 2 Nov
-- notes and hotfixes to 25 Nov), allthings.how tree listings (7-11 Nov, the
-- source for prerequisites) and Blizzard's development notes (15 Oct, 2 Nov)
-- and hotfix thread. Column positions are not stored. Builds come from the
-- leprestore.com class guides (4-6 Nov 2026) unless a build says otherwise.
-- /sanc talents dump saves the live tree to SanctumCharDB.talentDump so these
-- tables can be checked in game.
-- Every build below is validated by tests (row gates, prerequisites, max ranks).

local _, ns = ...
ns.Talents = ns.Talents or {}
local TD = {}
ns.TalentData = TD

-- abbr = { name, tree (1 Disc, 2 Holy, 3 Shadow), row, max, pre = abbr }
TD.PRIEST = {
    talents = {
        -- Discipline
        PiL      = { name = "Power in Light",             tree = 1, row = 1, max = 5 },
        Wand     = { name = "Wand Specialization",        tree = 1, row = 1, max = 2 },
        TD       = { name = "Twin Disciplines",           tree = 1, row = 1, max = 5 },
        SilRes   = { name = "Silent Resolve",             tree = 1, row = 2, max = 3 },
        HolyPrec = { name = "Holy Precision",             tree = 1, row = 2, max = 3 },
        MS       = { name = "Mental Strength",            tree = 1, row = 2, max = 5 },
        Mart     = { name = "Martyrdom",                  tree = 1, row = 2, max = 2 },
        MA       = { name = "Mental Agility",             tree = 1, row = 3, max = 3 },
        IF       = { name = "Inner Focus",                tree = 1, row = 3, max = 1 },
        IPWS     = { name = "Improved Power Word: Shield", tree = 1, row = 3, max = 3 },
        Med      = { name = "Meditation",                 tree = 1, row = 3, max = 3 },
        IIF      = { name = "Improved Inner Fire",        tree = 1, row = 4, max = 3 },
        IMB      = { name = "Improved Mana Burn",         tree = 1, row = 4, max = 2 },
        SW       = { name = "Soul Warding",               tree = 1, row = 4, max = 1, pre = "IPWS" },
        Pen      = { name = "Penance",                    tree = 1, row = 5, max = 1 },
        RH       = { name = "Renewed Hope",               tree = 1, row = 5, max = 5, pre = "SW" },
        DA       = { name = "Divine Aegis",               tree = 1, row = 6, max = 3 },
        PI       = { name = "Power Infusion",             tree = 1, row = 7, max = 1, pre = "Pen" },
        -- Holy
        TF       = { name = "Twilight Focus",             tree = 2, row = 1, max = 3 },
        IR       = { name = "Improved Renew",             tree = 2, row = 1, max = 3 },
        HS       = { name = "Holy Specialization",        tree = 2, row = 1, max = 5 },
        SpW      = { name = "Spell Warding",              tree = 2, row = 2, max = 5 },
        DF       = { name = "Divine Fury",                tree = 2, row = 2, max = 5 },
        HN       = { name = "Holy Nova",                  tree = 2, row = 3, max = 1 },
        BR       = { name = "Blessed Recovery",           tree = 2, row = 3, max = 3 },
        Insp     = { name = "Inspiration",                tree = 2, row = 3, max = 3 },
        HR       = { name = "Holy Reach",                 tree = 2, row = 4, max = 2 },
        IH       = { name = "Improved Healing",           tree = 2, row = 4, max = 3 },
        SL       = { name = "Searing Light",              tree = 2, row = 4, max = 2, pre = "DF" },
        HB       = { name = "Holy Binding",               tree = 2, row = 4, max = 1 },
        LoL      = { name = "Litany of Light",            tree = 2, row = 5, max = 2 },
        SoR      = { name = "Spirit of Redemption",       tree = 2, row = 5, max = 1 },
        SG       = { name = "Spiritual Guidance",         tree = 2, row = 5, max = 5 },
        SH       = { name = "Spiritual Healing",          tree = 2, row = 6, max = 3 },
        PoM      = { name = "Prayer of Mending",          tree = 2, row = 7, max = 1, pre = "SoR" },
        -- Shadow Magic
        SF       = { name = "Shadow Focus",               tree = 3, row = 1, max = 5 },
        BO       = { name = "Blackout",                   tree = 3, row = 1, max = 5 },
        ST       = { name = "Spirit Tap",                 tree = 3, row = 1, max = 5 },
        IMBl     = { name = "Improved Mind Blast",        tree = 3, row = 2, max = 5 },
        ISWP     = { name = "Improved Shadow Word: Pain", tree = 3, row = 2, max = 2 },
        SR       = { name = "Shadow Reach",               tree = 3, row = 2, max = 2 },
        IPS      = { name = "Improved Psychic Scream",    tree = 3, row = 3, max = 2, pre = "BO" },
        MF       = { name = "Mind Flay",                  tree = 3, row = 3, max = 1 },
        IMF      = { name = "Improved Mind Flay",         tree = 3, row = 3, max = 2, pre = "MF" },
        DI       = { name = "Dark Inspiration",           tree = 3, row = 4, max = 5 },
        VE       = { name = "Vampiric Embrace",           tree = 3, row = 4, max = 1 },
        SWv      = { name = "Shadow Weaving",             tree = 3, row = 4, max = 3 },
        Sil      = { name = "Silence",                    tree = 3, row = 5, max = 1 },
        DC       = { name = "Devouring Contagion",        tree = 3, row = 5, max = 2 },
        ED       = { name = "Early Demise",               tree = 3, row = 6, max = 2 },
        Dark     = { name = "Darkness",                   tree = 3, row = 6, max = 5 },
        SFm      = { name = "Shadowform",                 tree = 3, row = 7, max = 1, pre = "VE" },
    },
    trees = { "Discipline", "Holy", "Shadow" },

    -- One token per point from level 10. "X*3" = three points in X.
    -- constructed = true: the source gives a finished build, not an order;
    -- the order was built from that source's priorities.
    builds = {
        {
            key = "holy_dungeon", label = "Holy - dungeon healing (levelling)", split = "19/32/0",
            source = "leprestore.com Holy Priest guide, levelling path (updated 5 Nov 2026), ends at its 19/32/0 60 PvE build",
            order = "IR*3 HS*5 DF*5 Insp*2 HB HN IH*3 LoL SoR SG*5 SH*3 PoM LoL TD*5 MS*3 SilRes*2 IPWS*3 MA*3 IF Med*2",
        },
        {
            key = "disc_dungeon", label = "Disc - dungeon healing (levelling)", split = "33/18/0",
            source = "leprestore.com Discipline Priest guide, levelling path (updated 5-6 Nov 2026), ends at its 33/18/0 60 PvE build",
            order = "TD*5 MS*5 IPWS*3 MA*3 Med*2 IF SW Pen Med SilRes*2 RH*5 DA*3 PI IR*3 HS*5 DF*5 Insp*2 IH*3",
        },
        {
            key = "holy_hybrid", label = "Holy - solo levelling that still heals", split = "14/32/5", constructed = true,
            source = "kami-labs.fr Holy Priest levelling 10-60 (12 Nov 2026) - talents per 10-level range from the source, order inside each range constructed",
            order = "Wand*2 ST*5 TF*3 IR*3 TD*3 MS*4 DF*4 HN Insp MS Med*3 DF HS*2 SL*2 IH*3 SoR LoL LoL SG*5 SH*3 PoM IF",
        },
        {
            key = "shadow_solo", label = "Shadow - fastest solo levelling", split = "17/0/34",
            source = "leprestore.com Shadow Priest guide, wand-first levelling route (updated 5 Nov 2026)",
            order = "Wand*2 ST*5 SF*5 ISWP*2 MF IMF*2 SWv*3 VE DI*5 DC*2 ED*2 Dark*2 SFm Dark*3 TD*5 MS*4 MA*3 Med*3",
        },
        {
            key = "wand_disc", label = "Disc - wand levelling", split = "36/0/15",
            source = "wowforeverbuilds.com Discipline Wand levelling 1-60 (updated 22 Nov 2026); levels 31-60 marked projected by the source",
            order = "Wand*2 ST*5 TD*5 MS*3 IPWS*3 MA*3 Med*3 MS*2 SW Pen IF PiL*5 IIF PI IIF*2 HolyPrec*3 ISWP*2 IMBl*5 MF SR*2",
        },
        -- No raid builds until raids open (9 Dec 2026): the only 60 PvE builds
        -- with ranks (leprestore 19/32/0 and 33/18/0) are where the two dungeon
        -- builds above finish.
    },
    defaultBuild = "holy_dungeon",
}

-- Talents that give you a castable spell (name == talent name).
-- Holy Binding (replaced Binding Heal) is passive, so it is not listed.
TD.PRIEST.activeTalents = { "MF", "Sil", "VE", "SFm", "IF", "Pen", "PI", "HN", "PoM" }

-- Trainer level for each baseline spell (rank 1). Vanilla 1.12 levels, with
-- Forever changes from Blizzard's deep dive (30 Sep 2026): Fear Ward and
-- Devouring Plague baseline at 20, Divine Spirit at 30, Shadow Word: Death at 32,
-- Prayer of Spirit at 60, Human Divine Grace at 10. Racials marked are race-only.
-- Levels checked against the Wowhead Forever tooltips (4 Dec 2026).
TD.PRIEST.trainer = {
    ["Smite"] = 1, ["Lesser Heal"] = 1, ["Power Word: Fortitude"] = 1, ["Shoot"] = 1,
    ["Shadow Word: Pain"] = 4, ["Power Word: Shield"] = 6, ["Renew"] = 8, ["Fade"] = 8,
    ["Mind Blast"] = 10, ["Resurrection"] = 10, ["Inner Fire"] = 12, ["Psychic Scream"] = 14,
    ["Cure Disease"] = 14, ["Heal"] = 16, ["Dispel Magic"] = 18, ["Holy Fire"] = 20,
    ["Flash Heal"] = 20, ["Mind Soothe"] = 20, ["Shackle Undead"] = 20, ["Fear Ward"] = 20,
    ["Devouring Plague"] = 20, ["Mind Vision"] = 22, ["Mana Burn"] = 24, ["Prayer of Healing"] = 30,
    ["Shadow Protection"] = 30, ["Mind Control"] = 30, ["Divine Spirit"] = 30,
    ["Abolish Disease"] = 32, ["Shadow Word: Death"] = 32, ["Levitate"] = 34, ["Greater Heal"] = 40,
    ["Prayer of Fortitude"] = 48, ["Prayer of Shadow Protection"] = 56, ["Prayer of Spirit"] = 60,
    -- racials
    ["Divine Grace"] = 10, ["Desperate Prayer"] = 10, ["Starshards"] = 10, ["Hex of Weakness"] = 10,
    ["Touch of Weakness"] = 10, ["Feedback"] = 20, ["Elune's Grace"] = 20, ["Shadowguard"] = 20,
}
-- Race-only, so the goals panel never asks every Priest to train them.
TD.PRIEST.trainerSkip = {
    ["Divine Grace"] = true, ["Desperate Prayer"] = true, ["Starshards"] = true, ["Hex of Weakness"] = true,
    ["Touch of Weakness"] = true, ["Feedback"] = true, ["Elune's Grace"] = true, ["Shadowguard"] = true,
}

-- Sequence templates per play style. Steps using a talent your build never
-- takes are left out when the template is loaded.
TD.PRIEST.sequences = {
    shadow = {
        name = "Shadow levelling",
        keyPress = { "/targetenemy [noharm][dead]", "/cast [mod:shift,@player] Power Word: Shield" },
        steps = { { "Shadow Word: Pain", "dot" }, { "Mind Blast", "enemy" }, { "Mind Flay", "enemy" },
                  { "Shadow Word: Pain", "dot" }, { "Mind Flay", "enemy" }, { "Shoot", "enemy" } },
    },
    holy = {
        name = "Holy levelling",
        keyPress = { "/targetenemy [noharm][dead]", "/cast [mod:shift,@player] Power Word: Shield" },
        steps = { { "Shadow Word: Pain", "dot" }, { "Holy Fire", "enemy" }, { "Mind Blast", "enemy" },
                  { "Shadow Word: Pain", "dot" }, { "Shoot", "enemy" } },
    },
    disc = {
        name = "Disc levelling",
        keyPress = { "/targetenemy [noharm][dead]", "/cast [mod:shift,@player] Power Word: Shield" },
        steps = { { "Shadow Word: Pain", "dot" }, { "Penance", "enemy" }, { "Mind Blast", "enemy" },
                  { "Shadow Word: Pain", "dot" }, { "Shoot", "enemy" } },
    },
}
-- Which template each build uses.
TD.PRIEST.buildSequence = {
    holy_dungeon = "holy", disc_dungeon = "disc", holy_hybrid = "holy", shadow_solo = "shadow",
    wand_disc = "disc",
}

---------------------------------------------------------------------------
-- Druid. Re-researched 4 Dec 2026 (timesaver.gg client data 3 Dec, with the
-- 25 Nov Balance rework; Feral and Restoration also allthings.how 8 Nov).
-- Since launch: Furor and Heart of the Wild swapped trees, Bloom replaced
-- Gift of the Earthmother, Dreamstate replaced Moonfury, Lacerate is a Feral
-- talent, Berserk and Improved Shifting Power are gone. Balance prerequisites
-- after the 25 Nov renames are assumed to carry over.
-- Feral and Balance levelling builds are not shipped until re-sourced.
---------------------------------------------------------------------------
TD.DRUID = {
    talents = {
        -- Balance
        SWrath   = { name = "Starlight Wrath",           tree = 1, row = 1, max = 5 },
        Gen      = { name = "Genesis",                   tree = 1, row = 1, max = 5 },
        MGlow    = { name = "Moonglow",                  tree = 1, row = 2, max = 3 },
        MaS      = { name = "Moon and Stars",            tree = 1, row = 2, max = 2 },
        NMaj     = { name = "Nature's Majesty",          tree = 1, row = 2, max = 2 },
        NReach   = { name = "Nature's Reach",            tree = 1, row = 2, max = 2 },
        IER      = { name = "Improved Entangling Roots", tree = 1, row = 3, max = 3 },
        NSplen   = { name = "Nature's Splendor",         tree = 1, row = 3, max = 1, pre = "NMaj" },
        ISwarm   = { name = "Insect Swarm",              tree = 1, row = 4, max = 1 },
        Veng     = { name = "Vengeance",                 tree = 1, row = 4, max = 5, pre = "MaS" },
        IStar    = { name = "Improved Starfire",         tree = 1, row = 4, max = 2 },
        Overg    = { name = "Overgrowth",                tree = 1, row = 5, max = 2 },
        NGrace   = { name = "Nature's Grace",            tree = 1, row = 5, max = 1 },
        Eclipse  = { name = "Eclipse",                   tree = 1, row = 5, max = 3 },
        Dream    = { name = "Dreamstate",                tree = 1, row = 6, max = 5 },
        Moonkin  = { name = "Moonkin Form",              tree = 1, row = 7, max = 1 },
        -- Feral Combat
        Feroc    = { name = "Ferocity",                  tree = 2, row = 1, max = 5 },
        Furor    = { name = "Furor",                     tree = 2, row = 1, max = 5 },
        FSwift   = { name = "Feral Swiftness",           tree = 2, row = 2, max = 2 },
        FInst    = { name = "Feral Instinct",            tree = 2, row = 2, max = 3 },
        BrutImp  = { name = "Brutal Impact",             tree = 2, row = 2, max = 2 },
        ThickH   = { name = "Thick Hide",                tree = 2, row = 2, max = 3 },
        ShredAtk = { name = "Shredding Attacks",         tree = 2, row = 3, max = 3 },
        SavFury  = { name = "Savage Fury",               tree = 2, row = 3, max = 2 },
        FCharge  = { name = "Feral Charge",              tree = 2, row = 3, max = 1 },
        SharpCl  = { name = "Sharpened Claws",           tree = 2, row = 3, max = 2 },
        PredStr  = { name = "Predatory Strikes",         tree = 2, row = 4, max = 3 },
        Lacer    = { name = "Lacerate",                  tree = 2, row = 4, max = 1, pre = "SavFury" },
        PDisc    = { name = "Predatory Discipline",      tree = 2, row = 4, max = 1 },
        BFrenzy  = { name = "Blood Frenzy",              tree = 2, row = 4, max = 2, pre = "SharpCl" },
        LotP     = { name = "Leader of the Pack",        tree = 2, row = 5, max = 1 },
        NatInst  = { name = "Natural Instinct",          tree = 2, row = 5, max = 2 },
        RendTear = { name = "Rend and Tear",             tree = 2, row = 6, max = 5, pre = "PredStr" },
        NatReact = { name = "Natural Reaction",          tree = 2, row = 6, max = 5 },
        PBite    = { name = "Primal Bite",               tree = 2, row = 7, max = 1, pre = "LotP" },
        ShiftPow = { name = "Shifting Power",            tree = 2, row = 7, max = 1, pre = "PDisc" },
        -- Restoration
        NFocus   = { name = "Nature's Focus",            tree = 3, row = 1, max = 5 },
        HotW     = { name = "Heart of the Wild",         tree = 3, row = 1, max = 5 },
        Natur    = { name = "Naturalist",                tree = 3, row = 2, max = 5 },
        Refl     = { name = "Reflection",                tree = 3, row = 2, max = 3 },
        NShape   = { name = "Natural Shapeshifter",      tree = 3, row = 2, max = 3 },
        Subt     = { name = "Subtlety",                  tree = 3, row = 3, max = 3 },
        GoN      = { name = "Gift of Nature",            tree = 3, row = 3, max = 5 },
        Bloom    = { name = "Bloom",                     tree = 3, row = 3, max = 1 },
        TSpirit  = { name = "Tranquil Spirit",           tree = 3, row = 4, max = 5 },
        IRejuv   = { name = "Improved Rejuvenation",     tree = 3, row = 4, max = 3 },
        Swiftm   = { name = "Swiftmend",                 tree = 3, row = 4, max = 1 },
        NSwift   = { name = "Nature's Swiftness",        tree = 3, row = 5, max = 1, pre = "Natur" },
        LSpirit  = { name = "Living Spirit",             tree = 3, row = 5, max = 3 },
        ITranq   = { name = "Improved Tranquility",      tree = 3, row = 5, max = 2 },
        IRegr    = { name = "Improved Regrowth",         tree = 3, row = 6, max = 5, pre = "IRejuv" },
        WGrowth  = { name = "Wild Growth",               tree = 3, row = 7, max = 1, pre = "LSpirit" },
    },
    trees = { "Balance", "Feral", "Restoration" },
    treeTags = { "|cff80c0ffB|r", "|cffffa040F|r", "|cff60ff60R|r" },
    builds = {
        {
            key = "resto_dungeon", label = "Resto - dungeon healing (levelling)", split = "11/0/40",
            source = "leprestore.com Restoration Druid guide, levelling path (updated 6 Nov 2026), ends at its 11/0/40 60 PvE build",
            order = "HotW*5 Natur*5 Refl*3 GoN*5 Bloom Swiftm NSwift IRejuv*3 LSpirit*3 TSpirit*3 WGrowth TSpirit*2 IRegr*5 ITranq*2 Gen*5 MGlow*3 NMaj*2 NSplen",
        },
        {
            key = "resto_solo", label = "Resto - solo levelling that still heals (10-40)", split = "5/0/26",
            source = "wowforeverbuilds.com Restoration Druid leveling guide 1-40 (15 Sep 2026) - unchanged order, Improved Wrath renamed Starlight Wrath (25 Nov); source not re-verified",
            order = "SWrath*5 NFocus*5 Natur*5 Refl*3 GoN*2 Swiftm IRejuv*3 GoN NSwift LSpirit*3 GoN*2",
        },
        {
            key = "feral_resto", label = "Feral/Resto hybrid (60)", split = "0/20/31", constructed = true,
            source = "leprestore.com Restoration Druid guide, 60 PvP build 0/20/31 (updated 6 Nov 2026) - order constructed",
            order = "Furor*5 Feroc*5 FSwift*2 BrutImp*2 FInst*3 FCharge ThickH*2 HotW*5 Natur*5 Refl*3 GoN*5 Bloom IRejuv*3 Swiftm NSwift LSpirit*3 IRegr*3 WGrowth",
        },
        -- No raid build until raids open: leprestore's 60 PvE build is where
        -- resto_dungeon finishes.
    },
    defaultBuild = "resto_dungeon",
}

TD.DRUID.activeTalents = { "ISwarm", "Moonkin", "FCharge", "Lacer", "ShiftPow", "PBite", "Swiftm", "NSwift", "WGrowth" }

-- Vanilla 1.12 levels with Forever changes: Nature's Grasp trained at 10,
-- Revive at 12, Omen of Clarity baseline at 20, Tiger's Fury removed.
-- Lacerate is a Feral talent since launch, not a trained spell.
TD.DRUID.trainer = {
    ["Wrath"] = 1, ["Healing Touch"] = 1, ["Mark of the Wild"] = 1,
    ["Moonfire"] = 4, ["Rejuvenation"] = 4, ["Thorns"] = 6, ["Entangling Roots"] = 8,
    ["Bear Form"] = 10, ["Demoralizing Roar"] = 10, ["Growl"] = 10, ["Maul"] = 10,
    ["Teleport: Moonglade"] = 10, ["Nature's Grasp"] = 10,
    ["Regrowth"] = 12, ["Enrage"] = 12, ["Revive"] = 12,
    ["Bash"] = 14, ["Cure Poison"] = 14, ["Swipe"] = 16, ["Aquatic Form"] = 16,
    ["Faerie Fire"] = 18, ["Hibernate"] = 18,
    ["Cat Form"] = 20, ["Claw"] = 20, ["Rip"] = 20, ["Prowl"] = 20, ["Rebirth"] = 20,
    ["Starfire"] = 20, ["Omen of Clarity"] = 20,
    ["Shred"] = 22, ["Soothe Animal"] = 22, ["Rake"] = 24, ["Remove Curse"] = 24,
    ["Dash"] = 26, ["Abolish Poison"] = 26, ["Cower"] = 28, ["Challenging Roar"] = 28,
    ["Travel Form"] = 30, ["Tranquility"] = 30,
    ["Ferocious Bite"] = 32, ["Ravage"] = 32, ["Track Humanoids"] = 32,
    ["Pounce"] = 36, ["Frenzied Regeneration"] = 36,
    ["Dire Bear Form"] = 40, ["Hurricane"] = 40, ["Innervate"] = 40, ["Feline Grace"] = 40,
    ["Barkskin"] = 44, ["Gift of the Wild"] = 50,
}
-- Learned from class quests, not bought from the trainer.
TD.DRUID.trainerQuest = { ["Bear Form"] = true, ["Aquatic Form"] = true }

TD.DRUID.sequences = {
    feral = {
        name = "Feral levelling (Cat Form)",
        keyPress = { "/targetenemy [noharm][dead]", "/startattack" },
        steps = { { "Faerie Fire", "dot" }, { "Rake", "dot" }, { "Claw", "enemy" } },
    },
    balance = {
        name = "Balance levelling",
        keyPress = { "/targetenemy [noharm][dead]" },
        steps = { { "Moonfire", "dot" }, { "Insect Swarm", "dot" }, { "Wrath", "enemy" } },
    },
}
TD.DRUID.buildSequence = {
    resto_dungeon = "balance", resto_solo = "balance", feral_resto = "feral",
}

---------------------------------------------------------------------------
-- Paladin. Re-researched 4 Dec 2026 (timesaver.gg client data 3 Dec,
-- allthings.how 7 Nov; prerequisites from allthings.how only). The 2 Nov
-- rework moved Divine Intellect to Protection and Unyielding Faith and
-- Holy Conduit between trees, added Oath of Light, Boundless Light,
-- Stoicism, Shieldsworn, Turn Evil and Unsealed Wrath, and removed Voice of
-- Truth, Improved Seal of Fury, One-Handed Weapon Specialization,
-- Instrument of Law and Twist of Light. Ret, Holy Shock hybrid and Prot
-- builds are not shipped until re-sourced.
-- Horde can play Paladin as Undead only.
---------------------------------------------------------------------------
TD.PALADIN = {
    talents = {
        -- Holy
        SFoc    = { name = "Spiritual Focus",        tree = 1, row = 1, max = 5 },
        DStr    = { name = "Divine Strength",        tree = 1, row = 1, max = 5 },
        HLgt    = { name = "Healing Light",          tree = 1, row = 2, max = 3 },
        Rev     = { name = "Reverence",              tree = 1, row = 2, max = 2 },
        ISeal   = { name = "Improved Seals",         tree = 1, row = 2, max = 5 },
        PPow    = { name = "Purifying Power",        tree = 1, row = 2, max = 2 },
        DFav    = { name = "Divine Favor",           tree = 1, row = 3, max = 1 },
        Illum   = { name = "Illumination",           tree = 1, row = 3, max = 5, pre = "Rev" },
        HCond   = { name = "Holy Conduit",           tree = 1, row = 3, max = 2 },
        DPrec   = { name = "Divine Precision",       tree = 1, row = 4, max = 2 },
        IoL     = { name = "Infusion of Light",      tree = 1, row = 4, max = 2 },
        Oath    = { name = "Oath of Light",          tree = 1, row = 4, max = 1 },
        CGround = { name = "Consecrated Ground",     tree = 1, row = 5, max = 2 },
        HShock  = { name = "Holy Shock",             tree = 1, row = 5, max = 1 },
        BLight  = { name = "Boundless Light",        tree = 1, row = 5, max = 2, pre = "HShock" },
        HPow    = { name = "Holy Power",             tree = 1, row = 6, max = 5 },
        LVig    = { name = "Light's Vigil",          tree = 1, row = 7, max = 1, pre = "HShock" },
        -- Protection
        DInt    = { name = "Divine Intellect",       tree = 2, row = 1, max = 5 },
        Redo    = { name = "Redoubt",                tree = 2, row = 1, max = 5 },
        Prec    = { name = "Precision",              tree = 2, row = 2, max = 3 },
        GFav    = { name = "Guardian's Favor",       tree = 2, row = 2, max = 2 },
        SDuty   = { name = "Sacred Duty",            tree = 2, row = 2, max = 2 },
        TBul    = { name = "Templar's Bulwark",      tree = 2, row = 3, max = 1 },
        IHoJ    = { name = "Improved Hammer of Justice", tree = 2, row = 3, max = 3 },
        SSpec   = { name = "Shield Specialization",  tree = 2, row = 3, max = 2, pre = "Redo" },
        Tough   = { name = "Toughness",              tree = 2, row = 3, max = 5 },
        SwJ     = { name = "Swift Judgement",        tree = 2, row = 4, max = 1, pre = "TBul" },
        IRF     = { name = "Improved Righteous Fury", tree = 2, row = 4, max = 3 },
        Antic   = { name = "Anticipation",           tree = 2, row = 4, max = 5 },
        Stoic   = { name = "Stoicism",               tree = 2, row = 5, max = 2 },
        HShield = { name = "Holy Shield",            tree = 2, row = 5, max = 1 },
        Reck    = { name = "Reckoning",              tree = 2, row = 5, max = 5 },
        ICreed  = { name = "Iron Creed",             tree = 2, row = 6, max = 3 },
        SSworn  = { name = "Shieldsworn",            tree = 2, row = 7, max = 1, pre = "HShield" },
        -- Retribution
        Defl    = { name = "Deflection",             tree = 3, row = 1, max = 5 },
        Bene    = { name = "Benediction",            tree = 3, row = 1, max = 5 },
        IJudge  = { name = "Improved Judgement",     tree = 3, row = 2, max = 2 },
        Conv    = { name = "Conviction",             tree = 3, row = 2, max = 3 },
        SJudge  = { name = "Sanctified Judgement",   tree = 3, row = 2, max = 3 },
        Vind    = { name = "Vindication",            tree = 3, row = 3, max = 3 },
        UFaith  = { name = "Unyielding Faith",       tree = 3, row = 3, max = 2 },
        SoC     = { name = "Seal of Command",        tree = 3, row = 3, max = 1 },
        PoJ     = { name = "Pursuit of Justice",     tree = 3, row = 3, max = 2 },
        EfE     = { name = "Eye for an Eye",         tree = 3, row = 4, max = 2 },
        SArb    = { name = "Sacred Arbiter",         tree = 3, row = 4, max = 1 },
        TwoH    = { name = "Two-Handed Weapon Specialization", tree = 3, row = 4, max = 3 },
        TEvil   = { name = "Turn Evil",              tree = 3, row = 5, max = 2 },
        Rep     = { name = "Repentance",             tree = 3, row = 5, max = 1 },
        Veng    = { name = "Vengeance",              tree = 3, row = 5, max = 3, pre = "SoC" },
        CotL    = { name = "Champion of the Light",  tree = 3, row = 6, max = 5 },
        UWrath  = { name = "Unsealed Wrath",         tree = 3, row = 7, max = 1, pre = "Rep" },
    },
    trees = { "Holy", "Protection", "Retribution" },
    treeTags = { "|cffffffa0H|r", "|cff80c0ffP|r", "|cffff8080R|r" },
    builds = {
        {
            key = "holy_dungeon", label = "Holy - dungeon healing (levelling)", split = "31/15/5",
            source = "leprestore.com Holy Paladin guide, levelling path 1-60 (updated 4 Nov 2026)",
            order = "SFoc*5 HLgt*3 Rev*2 PPow*2 Illum*5 DFav Oath IoL HShock BLight*2 IoL DPrec HPow*5 LVig DInt*5 Redo*5 GFav*2 SDuty*2 Prec Bene*5",
        },
        {
            key = "holy_raid", label = "Holy - raid healing (60)", split = "32/14/5", constructed = true,
            source = "leprestore.com Holy Paladin guide, 60 PvE build 32/14/5 (updated 4 Nov 2026) - order constructed from its levelling path",
            order = "SFoc*5 HLgt*3 Rev*2 PPow*2 Illum*5 DFav Oath IoL HShock BLight*2 IoL DPrec HPow*5 LVig DInt*5 Redo*5 GFav*2 SDuty*2 DPrec Bene*5",
        },
    },
    defaultBuild = "holy_dungeon",
}

TD.PALADIN.activeTalents = { "DFav", "Oath", "HShock", "LVig", "SwJ", "TBul", "HShield", "SoC", "Rep" }

-- Vanilla 1.12 levels with Forever changes: Holy Strike at 6, Seal of Fury and
-- Righteous Fury at 10, Consecration and Blessing of Kings baseline at 20,
-- Greater Blessing of Kings at 60. Removed in Forever, so not listed: Blessing
-- of Salvation, Light and Sanctuary and their Greater versions, Sanctity Aura
-- and Sense Undead. Oath of Light is a talent, not a trainer spell.
TD.PALADIN.trainer = {
    ["Holy Light"] = 1, ["Seal of Righteousness"] = 1, ["Devotion Aura"] = 1,
    ["Blessing of Might"] = 4, ["Judgement"] = 4,
    ["Divine Protection"] = 6, ["Seal of the Crusader"] = 6, ["Holy Strike"] = 6,
    ["Purify"] = 8, ["Hammer of Justice"] = 8,
    ["Lay on Hands"] = 10, ["Blessing of Protection"] = 10, ["Seal of Fury"] = 10,
    ["Redemption"] = 12, ["Blessing of Wisdom"] = 14,
    ["Righteous Fury"] = 10, ["Retribution Aura"] = 16, ["Blessing of Freedom"] = 18,
    ["Exorcism"] = 20, ["Flash of Light"] = 20,
    ["Consecration"] = 20, ["Blessing of Kings"] = 20,
    ["Concentration Aura"] = 22, ["Seal of Justice"] = 22, ["Turn Undead"] = 24,
    ["Shadow Resistance Aura"] = 28,
    ["Divine Intervention"] = 30, ["Seal of Light"] = 30,
    ["Frost Resistance Aura"] = 32, ["Divine Shield"] = 34, ["Fire Resistance Aura"] = 36,
    ["Seal of Wisdom"] = 38, ["Cleanse"] = 42,
    ["Hammer of Wrath"] = 44, ["Blessing of Sacrifice"] = 46, ["Holy Wrath"] = 50,
    ["Greater Blessing of Might"] = 52, ["Greater Blessing of Wisdom"] = 54,
    ["Greater Blessing of Kings"] = 60,
}
-- Learned from a class quest, not bought from the trainer.
TD.PALADIN.trainerQuest = { ["Redemption"] = true }

-- Seals are cast once per target ("dot" step): in Forever they last 30 sec
-- and Judgement no longer consumes them.
TD.PALADIN.sequences = {
    ret = {
        name = "Ret levelling",
        keyPress = { "/targetenemy [noharm][dead]", "/startattack" },
        steps = { { "Seal of Command", "dot" }, { "Seal of Righteousness", "dot" },
                  { "Judgement", "enemy" }, { "Holy Strike", "enemy" } },
    },
    holy = {
        name = "Holy questing",
        keyPress = { "/targetenemy [noharm][dead]", "/startattack" },
        steps = { { "Seal of Righteousness", "dot" }, { "Judgement", "enemy" },
                  { "Holy Shock", "enemy" }, { "Holy Strike", "enemy" } },
    },
    prot = {
        name = "Prot levelling",
        keyPress = { "/targetenemy [noharm][dead]", "/startattack" },
        steps = { { "Seal of Fury", "dot" }, { "Judgement", "enemy" },
                  { "Holy Strike", "enemy" }, { "Consecration", "enemy" } },
    },
}
TD.PALADIN.buildSequence = {
    holy_dungeon = "holy", holy_raid = "holy",
}

---------------------------------------------------------------------------
-- Shaman. Re-researched 4 Dec 2026 (timesaver.gg client data 3 Dec,
-- allthings.how 11 Nov, Blizzard notes 15 Oct and 2 Nov). Since launch:
-- Lava Burst is gone, Lightning Mastery is the Elemental 31-point talent,
-- Improved Fire Nova is now Trial by Fire, Call of Thunder moved to row 5,
-- and Tidal Focus and Totemic Focus swapped rows. The Elemental levelling
-- build is not shipped until re-sourced. Alliance can play Shaman as Dwarf
-- only. Earth Shield does not exist; Water Shield is a Restoration talent.
---------------------------------------------------------------------------
TD.SHAMAN = {
    talents = {
        -- Elemental
        Conv    = { name = "Convection",             tree = 1, row = 1, max = 5 },
        Conc    = { name = "Concussion",             tree = 1, row = 1, max = 5 },
        EDev    = { name = "Elemental Devastation",  tree = 1, row = 2, max = 3 },
        Reverb  = { name = "Reverberation",          tree = 1, row = 2, max = 5 },
        EAlac   = { name = "Elemental Alacrity",     tree = 1, row = 2, max = 3 },
        CoF     = { name = "Call of Flame",          tree = 1, row = 2, max = 3 },
        EFocus  = { name = "Elemental Focus",        tree = 1, row = 3, max = 1 },
        EWard   = { name = "Elemental Warding",      tree = 1, row = 3, max = 3 },
        TbF     = { name = "Trial by Fire",          tree = 1, row = 4, max = 2 },
        EotS    = { name = "Eye of the Storm",       tree = 1, row = 4, max = 3 },
        EBound  = { name = "Earthbound",             tree = 1, row = 4, max = 1 },
        EReach  = { name = "Elemental Reach",        tree = 1, row = 5, max = 2 },
        CoT     = { name = "Call of Thunder",        tree = 1, row = 5, max = 1 },
        LO      = { name = "Lightning Overload",     tree = 1, row = 5, max = 3, pre = "EAlac" },
        EFury   = { name = "Elemental Fury",         tree = 1, row = 6, max = 5, pre = "LO" },
        LMast   = { name = "Lightning Mastery",      tree = 1, row = 7, max = 1, pre = "CoT" },
        -- Enhancement
        EGrasp  = { name = "Earth's Grasp",          tree = 2, row = 1, max = 2 },
        TStrike = { name = "Thundering Strikes",     tree = 2, row = 1, max = 5 },
        AK      = { name = "Ancestral Knowledge",    tree = 2, row = 1, max = 5 },
        GTotem  = { name = "Guardian Totems",        tree = 2, row = 2, max = 2 },
        MDex    = { name = "Mental Dexterity",       tree = 2, row = 2, max = 3 },
        ILS     = { name = "Improved Lightning Shield", tree = 2, row = 2, max = 3 },
        EWeap   = { name = "Elemental Weapons",      tree = 2, row = 3, max = 3 },
        SFocus  = { name = "Shamanistic Focus",      tree = 2, row = 3, max = 1 },
        Antic   = { name = "Anticipation",           tree = 2, row = 3, max = 3 },
        Tough   = { name = "Toughness",              tree = 2, row = 4, max = 5 },
        Flurry  = { name = "Flurry",                 tree = 2, row = 4, max = 5, pre = "MDex" },
        SS      = { name = "Stormstrike",            tree = 2, row = 4, max = 1 },
        IGW     = { name = "Improved Ghost Wolf",    tree = 2, row = 4, max = 2 },
        SpWeap  = { name = "Spirit Weapons",         tree = 2, row = 5, max = 1 },
        MQuick  = { name = "Mental Quickness",       tree = 2, row = 5, max = 2 },
        ISS     = { name = "Improved Stormstrike",   tree = 2, row = 5, max = 2, pre = "SS" },
        MW      = { name = "Maelstrom Weapon",       tree = 2, row = 6, max = 5 },
        RotF    = { name = "Rage of the Farseer",    tree = 2, row = 7, max = 1, pre = "MQuick" },
        -- Restoration
        IHW     = { name = "Improved Healing Wave",  tree = 3, row = 1, max = 5 },
        TidF    = { name = "Tidal Focus",            tree = 3, row = 1, max = 5 },
        Mind    = { name = "Mindfulness",            tree = 3, row = 2, max = 3 },
        NGrace  = { name = "Natural Grace",          tree = 3, row = 2, max = 3 },
        TotF    = { name = "Totemic Focus",          tree = 3, row = 2, max = 5 },
        IReinc  = { name = "Improved Reincarnation", tree = 3, row = 2, max = 2 },
        AH      = { name = "Ancestral Healing",      tree = 3, row = 3, max = 3 },
        HFocus  = { name = "Healing Focus",          tree = 3, row = 3, max = 3 },
        WS      = { name = "Water Shield",           tree = 3, row = 3, max = 1 },
        TM      = { name = "Tidal Mastery",          tree = 3, row = 4, max = 5 },
        RT      = { name = "Restorative Totems",     tree = 3, row = 4, max = 5 },
        MTT     = { name = "Mana Tide Totem",        tree = 3, row = 4, max = 1 },
        HWay    = { name = "Healing Way",            tree = 3, row = 5, max = 3 },
        NS      = { name = "Nature's Swiftness",     tree = 3, row = 5, max = 1 },
        Purif   = { name = "Purification",           tree = 3, row = 6, max = 5 },
        Rip     = { name = "Riptide",                tree = 3, row = 7, max = 1, pre = "HWay" },
    },
    trees = { "Elemental", "Enhancement", "Restoration" },
    treeTags = { "|cffff8040E|r", "|cff80c0ffN|r", "|cff60ff60R|r" },
    builds = {
        {
            key = "resto_dungeon", label = "Resto - dungeon healing (levelling)", split = "0/10/41",
            source = "leprestore.com Restoration Shaman guide, levelling build 1-60 (updated 4-5 Nov 2026)",
            order = "IHW*5 TidF*5 Mind*3 WS HFocus MTT TM*4 NS HWay*3 TM Purif*5 Rip AK*5 TStrike*5 TotF*5 RT*5",
        },
        {
            key = "enh_solo", label = "Enhancement - solo levelling", split = "0/41/10",
            source = "wowforeverbuilds.com Enhancement Shaman leveling guide 10-60 (15-16 Sep 2026); still legal on the live tree, predates the 10 Nov Stormstrike and Maelstrom Weapon changes",
            order = "TStrike*5 MDex*3 AK*2 EWeap*3 SFocus AK Flurry*5 SS ISS*2 MQuick*2 MW*5 RotF AK*2 Antic*3 IHW*5 TidF*5 Tough*5",
        },
        {
            key = "resto_battle", label = "Resto - battle-healer solo levelling (10-40)", split = "0/8/23",
            source = "wowforeverbuilds.com Restoration Shaman leveling guide 10-40 (15-16 Sep 2026); still legal on the live tree, source not re-verified",
            order = "IHW*5 TidF*5 WS HFocus*3 IReinc*2 TotF*5 NS TStrike*5 MDex*3 Mind",
        },
        {
            key = "enh_dungeon", label = "Enhancement - dungeon DPS (levelling)", split = "6/45/0",
            source = "wowforeverbuilds.com Melee Burst 5-man Enhancement Shaman guide (15-16 Sep 2026); still legal on the live tree, predates the 10 Nov Stormstrike and Maelstrom Weapon changes",
            order = "TStrike*5 MDex*3 ILS*3 EWeap*3 SFocus Flurry*5 SS SpWeap MQuick*2 ISS*2 MW*5 RotF Conc*5 EDev Tough*5 Antic*3 AK*5",
        },
        {
            key = "resto_raid", label = "Resto - raid healing (60)", split = "0/8/43", constructed = true,
            source = "leprestore.com Restoration Shaman guide, 60 PvE build 0/8/43 (updated 4-5 Nov 2026) - order constructed",
            order = "IHW*5 TidF*5 Mind*3 WS AH*3 MTT TM*5 NS HWay*3 Purif*5 Rip TotF*5 RT*5 AK*5 TStrike*3",
        },
    },
    defaultBuild = "resto_dungeon",
}

TD.SHAMAN.activeTalents = { "LMast", "SS", "RotF", "WS", "MTT", "NS", "Rip" }

-- Vanilla 1.12 levels with Forever changes: Fire Nova is a spell at 12 (Fire Nova
-- Totem gone), Totemic Recall and Call of the Elements at 20, Totemic Call
-- (renamed from Totemic Projection before launch) at 22, Call of the Ancestors
-- at 30, Call of the Spirits at 40.
TD.SHAMAN.trainer = {
    ["Lightning Bolt"] = 1, ["Rockbiter Weapon"] = 1, ["Healing Wave"] = 1,
    ["Earth Shock"] = 4, ["Stoneskin Totem"] = 4, ["Earthbind Totem"] = 6,
    ["Lightning Shield"] = 8, ["Stoneclaw Totem"] = 8,
    ["Flame Shock"] = 10, ["Flametongue Weapon"] = 10, ["Searing Totem"] = 10,
    ["Strength of Earth Totem"] = 10,
    ["Fire Nova"] = 12, ["Purge"] = 12, ["Ancestral Spirit"] = 12,
    ["Cure Poison"] = 16, ["Tremor Totem"] = 18,
    ["Frost Shock"] = 20, ["Frostbrand Weapon"] = 20, ["Ghost Wolf"] = 20,
    ["Healing Stream Totem"] = 20, ["Lesser Healing Wave"] = 20,
    ["Call of the Elements"] = 20, ["Totemic Recall"] = 20,
    ["Totemic Call"] = 22, ["Water Breathing"] = 22, ["Cure Disease"] = 22,
    ["Poison Cleansing Totem"] = 22, ["Frost Resistance Totem"] = 24,
    ["Far Sight"] = 26, ["Magma Totem"] = 26, ["Mana Spring Totem"] = 26,
    ["Fire Resistance Totem"] = 28, ["Flametongue Totem"] = 28, ["Water Walking"] = 28,
    ["Astral Recall"] = 30, ["Grounding Totem"] = 30, ["Nature Resistance Totem"] = 30,
    ["Reincarnation"] = 30, ["Windfury Weapon"] = 30, ["Call of the Ancestors"] = 30,
    ["Chain Lightning"] = 32, ["Windfury Totem"] = 32, ["Sentry Totem"] = 34,
    ["Windwall Totem"] = 36, ["Disease Cleansing Totem"] = 38,
    ["Chain Heal"] = 40, ["Call of the Spirits"] = 40, ["Grace of Air Totem"] = 42,
}

TD.SHAMAN.sequences = {
    enh = {
        name = "Enhancement levelling",
        keyPress = { "/targetenemy [noharm][dead]", "/startattack" },
        steps = { { "Stormstrike", "enemy" }, { "Flame Shock", "dot" }, { "Earth Shock", "enemy" } },
    },
    ele = {
        name = "Elemental levelling",
        keyPress = { "/targetenemy [noharm][dead]" },
        steps = { { "Flame Shock", "dot" }, { "Lightning Bolt", "enemy" } },
    },
    resto = {
        name = "Resto levelling",
        keyPress = { "/targetenemy [noharm][dead]" },
        steps = { { "Flame Shock", "dot" }, { "Lightning Bolt", "enemy" } },
    },
}
TD.SHAMAN.buildSequence = {
    resto_dungeon = "resto", enh_solo = "enh", resto_battle = "resto",
    enh_dungeon = "enh", resto_raid = "resto",
}
