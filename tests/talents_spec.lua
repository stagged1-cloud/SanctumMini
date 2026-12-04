-- Sanctum test spec: talent data integrity (Step 6) and the Talents.lua
-- fallbacks and live tree dump. Loaded by tests/run.lua as chunk(ctx).
local ctx = ...
local T, eq, L, ns = ctx.T, ctx.eq, ctx.L, ctx.ns
local TD = ns.TalentData

local HEALERS = { "PRIEST", "DRUID", "PALADIN", "SHAMAN" }

-- Talents removed or renamed on the live tree (R2, 4 Dec 2026). None of these
-- names may appear as a talent, an active talent or a sequence step.
local REMOVED_TALENTS = {
    "Binding Heal", "Improved Fade", "Shadow Affinity",
    "Gift of the Earthmother", "Moonfury", "Berserk", "Improved Shifting Power",
    "Predatory Instincts", "Improved Wrath", "Improved Moonfire",
    "Voice of Truth", "Improved Seal of Fury", "One-Handed Weapon Specialization",
    "Instrument of Law", "Twist of Light",
    "Lava Burst", "Improved Fire Nova",
}
-- Abbreviations that pointed at removed talents. Indexing one would crash
-- T.SpellStatus and the planner.
local REMOVED_ABBRS = {
    PRIEST = { "BH", "IFade", "SA" },
    DRUID = { "GotE", "Moonfury", "Berserk", "ImpShift", "PredInst", "IW", "IMF" },
    PALADIN = { "VoT", "ISoF", "OneH", "ILaw", "ToL" },
    SHAMAN = { "LvB", "IFN" },
}
-- Spells that can no longer be bought from a trainer (R3, 4 Dec 2026).
local REMOVED_TRAINER = {
    "Lacerate", "Totemic Projection", "Binding Heal", "Lava Burst", "Earth Shield",
    "Blessing of Salvation", "Blessing of Light", "Blessing of Sanctuary",
    "Greater Blessing of Salvation", "Greater Blessing of Light", "Greater Blessing of Sanctuary",
    "Sanctity Aura", "Sense Undead",
}
-- Builds dropped until they can be re-sourced on the live tree.
local DROPPED_BUILDS = {
    PRIEST = { "holy_raid", "disc_raid" },
    DRUID = { "feral_solo", "balance_solo" },
    PALADIN = { "ret_solo", "holy_shock", "prot_dungeon", "prot_aoe" },
    SHAMAN = { "ele_solo" },
}

local function set(list)
    local s = {}
    for _, v in ipairs(list) do s[v] = true end
    return s
end

local function buildKeys(cd)
    local s = {}
    for _, b in ipairs(cd.builds) do s[b.key] = true end
    return s
end

for _, cls in ipairs(HEALERS) do
    local cd = TD[cls]

    T(cls .. " talents: every build validates and matches its split label", function()
        assert(cd and #cd.builds > 0, "no builds")
        for _, b in ipairs(cd.builds) do
            local pts = L.ExpandBuild(b.order)
            local errs = L.ValidateBuild(pts, cd.talents, 10)
            eq(#errs, 0, b.key .. ": " .. table.concat(errs, "; "))
            assert(#pts <= 51, b.key .. " has " .. #pts .. " points")
            local c = { 0, 0, 0 }
            for _, a in ipairs(pts) do c[cd.talents[a].tree] = c[cd.talents[a].tree] + 1 end
            eq(table.concat(c, "/"), b.split, b.key .. " split")
        end
    end)

    T(cls .. " talents: activeTalents, buildSequence and defaultBuild all resolve", function()
        for _, a in ipairs(cd.activeTalents or {}) do assert(cd.talents[a], "activeTalents: unknown abbr " .. a) end
        local keys = buildKeys(cd)
        assert(keys[cd.defaultBuild], "defaultBuild missing: " .. tostring(cd.defaultBuild))
        for key, tpl in pairs(cd.buildSequence or {}) do
            assert(keys[key], "buildSequence names a build that does not exist: " .. key)
            assert(cd.sequences[tpl], "buildSequence " .. key .. " names a missing template " .. tostring(tpl))
        end
        for key in pairs(keys) do assert(cd.buildSequence[key], key .. " has no buildSequence entry") end
        -- every prerequisite abbr exists (a missing one would crash ValidateBuild)
        for abbr, t in pairs(cd.talents) do
            if t.pre then assert(cd.talents[t.pre], abbr .. " prerequisite " .. t.pre .. " missing") end
        end
    end)

    T(cls .. " talents: no removed talent or abbr anywhere", function()
        local gone = set(REMOVED_TALENTS)
        for abbr, t in pairs(cd.talents) do
            assert(not gone[t.name], "removed talent still listed: " .. abbr .. " " .. t.name)
        end
        for name, tpl in pairs(cd.sequences or {}) do
            for _, s in ipairs(tpl.steps) do assert(not gone[s[1]], "template " .. name .. " casts " .. s[1]) end
        end
        for _, a in ipairs(REMOVED_ABBRS[cls]) do
            assert(not cd.talents[a], "removed abbr still in the table: " .. a)
            for _, x in ipairs(cd.activeTalents or {}) do assert(x ~= a, "activeTalents lists " .. a) end
            for _, b in ipairs(cd.builds) do
                for _, p in ipairs(L.ExpandBuild(b.order)) do assert(p ~= a, b.key .. " uses " .. a) end
            end
        end
    end)

    T(cls .. " talents: dropped builds are gone", function()
        local keys = buildKeys(cd)
        for _, k in ipairs(DROPPED_BUILDS[cls]) do
            assert(not keys[k], "dropped build still shipped: " .. k)
            assert(not (cd.buildSequence or {})[k], "buildSequence still names " .. k)
        end
    end)

    T(cls .. " trainer: no removed spells", function()
        for _, spell in ipairs(REMOVED_TRAINER) do
            assert(cd.trainer[spell] == nil, "trainer still lists " .. spell)
            assert(not (cd.trainerQuest or {})[spell], "trainerQuest still lists " .. spell)
        end
    end)
end

T("Talent data: Priest keeps the disc_dungeon key (saved by existing characters)", function()
    assert(buildKeys(TD.PRIEST).disc_dungeon, "disc_dungeon missing")
    eq(TD.PRIEST.buildSequence.disc_dungeon, "disc")
end)

T("Trainer: Forever level changes (R3)", function()
    eq(TD.PRIEST.trainer["Prayer of Spirit"], 60)
    eq(TD.DRUID.trainer["Revive"], 12)
    eq(TD.PALADIN.trainer["Righteous Fury"], 10)
    eq(TD.SHAMAN.trainer["Totemic Call"], 22)
    eq(TD.PALADIN.trainer["Oath of Light"], nil, "Oath of Light is a talent")
end)

---------------------------------------------------------------------------
-- Smoke: Talents.lua against the mocked client. The shared mock may be in any
-- state, so every change is undone at the end of each test.
---------------------------------------------------------------------------
local env, sns = ctx.env, ctx.sns
if not (env and sns and sns.Talents) then return end
local Tal = sns.Talents

local function withState(fn)
    local saved = {
        class = sns.class, cdb = sns.cdb, print = sns.Print,
        tabs = env.GetNumTalentTabs, num = env.GetNumTalents, info = env.GetTalentInfo,
        tabInfo = env.GetTalentTabInfo, ct = env.C_ClassTalents, tr = env.C_Traits,
        charDB = env.SanctumCharDB,
    }
    local build = sns.cdb and sns.cdb.talentBuild
    local dump = type(env.SanctumCharDB) == "table" and env.SanctumCharDB.talentDump or nil
    sns.Print = function() end
    local ok, err = pcall(fn)
    sns.class, sns.cdb, sns.Print = saved.class, saved.cdb, saved.print
    env.GetNumTalentTabs, env.GetNumTalents, env.GetTalentInfo = saved.tabs, saved.num, saved.info
    env.GetTalentTabInfo, env.C_ClassTalents, env.C_Traits = saved.tabInfo, saved.ct, saved.tr
    env.SanctumCharDB = saved.charDB
    if sns.cdb then sns.cdb.talentBuild = build end
    if type(env.SanctumCharDB) == "table" then env.SanctumCharDB.talentDump = dump end
    if not ok then error(err, 0) end
end

T("Talents: a saved build key that no longer exists falls back to the class default", function()
    withState(function()
        for _, cls in ipairs(HEALERS) do
            sns.class = cls
            sns.cdb.talentBuild = "holy_raid_removed"
            local b = Tal.CurrentBuild()
            eq(b.key, TD[cls].defaultBuild, cls)
        end
        sns.class = "PRIEST"
        sns.cdb.talentBuild = "disc_raid"
        eq(Tal.CurrentBuild().key, "holy_dungeon")
        sns.cdb.talentBuild = "disc_dungeon"
        eq(Tal.CurrentBuild().key, "disc_dungeon")
    end)
end)

T("Talents: SpellStatus and DefaultSequence work for every build", function()
    withState(function()
        for _, cls in ipairs(HEALERS) do
            sns.class = cls
            for _, b in ipairs(TD[cls].builds) do
                sns.cdb.talentBuild = b.key
                local st = Tal.SpellStatus("Mind Flay")
                assert(st and st.state, cls .. " " .. b.key)
                local seq = Tal.DefaultSequence()
                assert(seq and #seq.steps > 0, cls .. " " .. b.key .. " empty sequence")
            end
        end
    end)
end)

T("Talents.Dump: legacy API writes the tree with tabs, rows and columns", function()
    withState(function()
        local tree = {
            { "Discipline", { { "Wand Specialization", 1, 2, 0, 2 }, { "Twin Disciplines", 1, 3, 5, 5 } } },
            { "Holy", { { "Improved Renew", 1, 2, 3, 3 } } },
            { "Shadow Magic", { { "Spirit Tap", 1, 3, 0, 5 } } },
        }
        sns.class = "PRIEST"
        env.GetNumTalentTabs = function() return #tree end
        env.GetNumTalents = function(tab) return #tree[tab][2] end
        env.GetTalentInfo = function(tab, i)
            local t = tree[tab][2][i]
            return t[1], "icon", t[2], t[3], t[4], t[5]
        end
        env.GetTalentTabInfo = function(tab) return tree[tab][1], "icon", 0, "file" end
        local n = Tal.Dump()
        eq(n, 4)
        local d = env.SanctumCharDB.talentDump
        assert(d, "no talentDump")
        eq(d.class, "PRIEST"); assert(type(d.date) == "string", "date")
        eq(#d.tabs, 3); eq(d.tabs[1].name, "Discipline"); eq(d.tabs[3].name, "Shadow Magic")
        local t = d.tabs[1].talents[2]
        eq(t.name, "Twin Disciplines"); eq(t.row, 1); eq(t.col, 3); eq(t.rank, 5); eq(t.max, 5)
        -- id-first GetTalentTabInfo (later clients) still gives the tab name
        env.GetTalentTabInfo = function(tab) return 100 + tab, tree[tab][1] end
        Tal.Dump()
        eq(env.SanctumCharDB.talentDump.tabs[2].name, "Holy")
    end)
end)

T("Talents.Dump: never errors; 0 when nothing is readable", function()
    withState(function()
        sns.class = "PRIEST"
        env.GetNumTalentTabs = function() error("boom") end
        env.C_ClassTalents, env.C_Traits = nil, nil
        eq(Tal.Dump(), 0)
        env.GetNumTalentTabs, env.GetNumTalents, env.GetTalentInfo = nil, nil, nil
        eq(Tal.Dump(), 0)
        eq(#env.SanctumCharDB.talentDump.tabs, 0)
        -- C_Traits path throwing part-way is also contained
        env.C_ClassTalents = { GetActiveConfigID = function() return 1 end }
        env.C_Traits = { GetConfigInfo = function() return { treeIDs = { 7 } } end,
                         GetTreeNodes = function() error("traits boom") end }
        eq(Tal.Dump(), 0)
        -- no saved variables at all
        env.SanctumCharDB = nil
        sns.cdb = nil
        eq(Tal.Dump(), 0)
    end)
end)

T("Talents.Dump: C_Traits fallback reads nodes", function()
    withState(function()
        sns.class = "PRIEST"
        env.GetNumTalentTabs, env.GetNumTalents, env.GetTalentInfo = nil, nil, nil
        env.C_ClassTalents = { GetActiveConfigID = function() return 1 end }
        env.C_Traits = {
            GetConfigInfo = function() return { treeIDs = { 7 } } end,
            GetTreeNodes = function() return { 11, 12 } end,
            GetNodeInfo = function(_, id)
                if id == 11 then
                    return { posX = 2, posY = 1, activeRank = 2, maxRanks = 3, activeEntry = { entryID = 101 } }
                end
                return { posX = 1, posY = 3, activeRank = 0, maxRanks = 1, entryIDs = { 102 } }
            end,
            GetEntryInfo = function(_, e) return { definitionID = e } end,
            GetDefinitionInfo = function(d) return { overrideName = d == 101 and "Improved Renew" or "Holy Nova" } end,
        }
        eq(Tal.Dump(), 2)
        local t = env.SanctumCharDB.talentDump.tabs[1].talents
        eq(t[1].name, "Improved Renew"); eq(t[1].rank, 2); eq(t[1].max, 3); eq(t[1].col, 2)
        eq(t[2].name, "Holy Nova"); eq(t[2].rank, 0); eq(t[2].row, 3)
    end)
end)

T("Talents.Command: 'dump' dumps, anything else toggles the planner", function()
    withState(function()
        sns.class = "PRIEST"
        local toggled = 0
        local oldToggle = Tal.Toggle
        Tal.Toggle = function() toggled = toggled + 1 end
        local ok, err = pcall(function()
            local n = Tal.Command("dump")
            assert(type(n) == "number", "returns a count")
            eq(toggled, 0)
            Tal.Command("")
            Tal.Command(nil)
            eq(toggled, 2)
        end)
        Tal.Toggle = oldToggle
        if not ok then error(err, 0) end
    end)
end)
