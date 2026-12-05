-- 0.8.0 fixes: trainer order on Forever, per-character migrations, hot paths, cast log.
local ctx = ...
local T, eq, L = ctx.T, ctx.eq, ctx.L

---------------------------------------------------------------------------
-- Step 2: trainer return order
---------------------------------------------------------------------------
-- Rows as the Forever client returns them (name, state, icon), from a real level 34 Priest save.
local FOREVER_ROWS = {
    { "Devouring Plague", "unavailable", 252997, 36, 9000 },
    { "Dispel Magic", "unavailable", 135894, 36, 9000 },
    { "Heal", "available", 135913, 34, 8000 },
    { "Renew", "used", 135953, 32, 7000 },
    { "Greater Heal", "unavailable", 135915, 40, 11000 },
}
local RANKS = { Heal = { { id = 2054, lvl = 16 }, { id = 2055, lvl = 22 }, { id = 6063, lvl = 28 }, { id = 6064, lvl = 34 } } }

T("NormaliseTrainerService: Forever order (name, state, icon)", function()
    local st, rank = L.NormaliseTrainerService("unavailable", 252997)
    eq(st, "unavailable"); eq(rank, nil)
    st, rank = L.NormaliseTrainerService("used", 1)
    eq(st, "used"); eq(rank, nil)
end)

T("NormaliseTrainerService: classic order (name, rank, state)", function()
    local st, rank = L.NormaliseTrainerService("Rank 3", "available")
    eq(st, "available"); eq(rank, "Rank 3")
    st, rank = L.NormaliseTrainerService("", "header")
    eq(st, "header"); eq(rank, nil)
end)

T("RankFromLevel: rank by required level, nil for unknown or single rank", function()
    eq(L.RankFromLevel(RANKS.Heal, 34), "Rank 4")
    eq(L.RankFromLevel(RANKS.Heal, 16), "Rank 1")
    eq(L.RankFromLevel(RANKS.Heal, 35), nil)
    eq(L.RankFromLevel({ { id = 1, lvl = 20 } }, 20), nil)
    eq(L.RankFromLevel(nil, 20), nil)
end)

T("TrainerCacheFrom on Forever rows: states kept, ranks filled from the rank table", function()
    local services = {}
    for _, r in ipairs(FOREVER_ROWS) do
        local st, rank = L.NormaliseTrainerService(r[2], r[3])
        services[#services + 1] = { name = r[1], rank = rank, state = st, req = r[4], cost = r[5] }
    end
    local levels = { ["Devouring Plague"] = 20, ["Dispel Magic"] = 18, Heal = 16, Renew = 8, ["Greater Heal"] = 40 }
    local c = L.TrainerCacheFrom(services, levels, {}, RANKS)
    eq(#c.services, 5)
    eq(c.services[1].state, "unavailable"); eq(c.services[1].rank, nil)
    eq(c.services[3].rank, "Rank 4", "Heal at 34 is rank 4")
    eq(c.services[4].state, "used")
end)

T("EvaluateTraining on Forever rows: no '(unavailable)' text, trained ranks not offered", function()
    local services = {}
    for _, r in ipairs(FOREVER_ROWS) do
        local st, rank = L.NormaliseTrainerService(r[2], r[3])
        services[#services + 1] = { name = r[1], rank = rank, state = st, req = r[4], cost = r[5] }
    end
    local levels = { Heal = 16, Renew = 8 }
    local cache = L.TrainerCacheFrom(services, levels, {}, RANKS)
    local sec = L.EvaluateTraining({ level = 34, known = { Heal = true, Renew = true },
        training = { levels = levels, cache = cache } }, nil, "PRIEST")
    eq(sec.ready, 1, "only Heal rank 4 is ready at 34")
    eq(sec.items[1].text, "Trainer: Heal (Rank 4) - level 34")
    for _, it in ipairs(sec.items) do assert(not it.text:find("unavailable"), it.text) end
end)

---------------------------------------------------------------------------
-- Step 3: per-character migrations (smoke namespace)
---------------------------------------------------------------------------
local env, sns, fire = ctx.env, ctx.sns, ctx.fire

T("MigrateChar: legacy save drops the Forever-garbled trainer cache, trims log, prunes durations", function()
    local log = {}
    for i = 1, 300 do log[i] = { kind = "cast", spell = "S" .. i } end
    local cdb = {
        trainer = { at = 34, services = { { name = "Heal", state = 135913, rank = "unavailable", req = 34 } } },
        seqLog = log,
        buffWatch = { list = { { key = "Inner Fire", accept = { "Inner Fire" } } },
                      durations = { ["Inner Fire"] = 600, ["Blessing of Wisdom"] = 300 } },
    }
    sns.MigrateChar(cdb)
    eq(cdb.dbVersion, #sns.charMigrations)
    eq(cdb.trainer, nil, "garbled cache dropped")
    eq(#cdb.seqLog, 50); eq(cdb.seqLog[50].spell, "S300", "newest kept")
    eq(cdb.buffWatch.durations["Inner Fire"], 600)
    eq(cdb.buffWatch.durations["Blessing of Wisdom"], nil, "untracked duration pruned")
end)

T("MigrateChar: a good cache is kept; runs once; fresh and corrupt tables are fine", function()
    local cdb = { trainer = { at = 20, services = { { name = "Renew", state = "available", req = 20 } } } }
    sns.MigrateChar(cdb)
    assert(cdb.trainer and cdb.trainer.services[1].name == "Renew", "string states kept")
    eq(cdb.trainer.at, nil, "unused field dropped")
    cdb.trainer = { services = { { name = "X", state = 1 } } }
    sns.MigrateChar(cdb)
    assert(cdb.trainer, "already migrated: nothing runs again")
    local fresh = {}
    sns.MigrateChar(fresh); eq(fresh.dbVersion, #sns.charMigrations)
    local corrupt = { dbVersion = "x", trainer = "junk", seqLog = "junk", buffWatch = { durations = { a = 1 }, list = "junk" } }
    sns.MigrateChar(corrupt)
    eq(corrupt.trainer, nil); eq(corrupt.dbVersion, #sns.charMigrations)
end)

T("MigrateChar: two characters migrate independently", function()
    local a, b = {}, { dbVersion = 0 }
    sns.MigrateChar(a)
    eq(b.dbVersion, 0, "b untouched until its own login")
    sns.MigrateChar(b); eq(b.dbVersion, a.dbVersion)
end)

---------------------------------------------------------------------------
-- Step 4: hot paths
---------------------------------------------------------------------------
T("ForEachAura: a fully blocked list costs at most 3 calls", function()
    local calls = 0
    local old = env.C_UnitAuras
    env.C_UnitAuras = { GetAuraDataByIndex = function() calls = calls + 1; error("Auras cannot be accessed when secret") end }
    local seen = 0
    sns.C.ForEachAura("party1", "HELPFUL", function() seen = seen + 1 end)
    env.C_UnitAuras = old
    eq(calls, 3); eq(seen, 0)
end)

T("ForEachAura: readable auras between blocked slots are still seen", function()
    local old = env.C_UnitAuras
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i)
        if i == 1 or i == 3 or i == 4 then error("secret") end
        if i == 2 or i == 5 then return { name = "A" .. i } end
    end }
    local names = {}
    sns.C.ForEachAura("player", "HELPFUL", function(a) names[#names + 1] = a.name end)
    env.C_UnitAuras = old
    eq(table.concat(names, ","), "A2,A5", "two blocked in a row do not end the read")
end)

T("SPELLS_CHANGED: a burst with nothing new rebuilds once", function()
    sns.RebuildFromSpells(true)
    local before = sns.spellRebuilds
    for _ = 1, 10 do fire("SPELLS_CHANGED") end
    eq(sns.spellRebuilds, before, "spellbook unchanged: no rebuild")
    env.GetSpellBookItemName = (function(orig)
        return function(i) if i == 3 then return "Holy Fire" end return orig(i) end
    end)(env.GetSpellBookItemName)
    for _ = 1, 10 do fire("SPELLS_CHANGED") end
    eq(sns.spellRebuilds, before + 1, "one new spell: exactly one rebuild")
end)

T("Unit events: party aura handlers are registered per unit, not for every unit", function()
    eq(env._events["UNIT_AURA"], nil, "no global UNIT_AURA")
    assert(env._events["UNIT_AURA:party1"], "party1 registered")
    assert(env._events["UNIT_AURA:player"], "player registered")
    eq(env._events["UNIT_AURA:nameplate1"], nil)
    eq(env._events["UNIT_HEALTH_FREQUENT:player"], nil, "dropped event")
end)

---------------------------------------------------------------------------
-- Step 5: cast log scoped to presses
---------------------------------------------------------------------------
T("Cast log: casts with no recent press are not logged; casts after a press are", function()
    local S = sns.Sequence
    if S.logFrame then S.logFrame:Hide() end
    env.SanctumCharDB.seqLog = {}
    local t = 5000
    local oldTime = env.GetTime
    env.GetTime = function() return t end
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g1", 139)
    eq(#env.SanctumCharDB.seqLog, 0, "action bar cast, no press: not logged")
    S.OnStep(1)
    t = t + 1
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g2", 139)
    eq(#env.SanctumCharDB.seqLog, 2, "press + cast")
    t = t + 5
    fire("UNIT_SPELLCAST_FAILED", "player", "g3", 139)
    eq(#env.SanctumCharDB.seqLog, 2, "fail long after the press: not logged")
    env.GetTime = oldTime
end)

---------------------------------------------------------------------------
-- Step 8: rank truth
---------------------------------------------------------------------------
local D = ctx.D
T("PickRanks penalty-aware: Heal at 20, 34 and 60", function()
    local levels = L.RankLevels(D.spellRanks["Heal"])
    local lo, mid, hi = L.PickRanks({ 1, 2 }, 22, levels, 10)
    eq(lo, 1); eq(hi, 2)                         -- rank 1 (16) is inside 22-10
    lo, mid, hi = L.PickRanks({ 1, 2, 3, 4 }, 34, levels, 10)
    eq(lo, 3, "ranks 1 (16) and 2 (22) are too far below 34"); eq(mid, 4); eq(hi, 4)
    lo, mid, hi = L.PickRanks({ 1, 2, 3, 4 }, 34, levels, D.spellRankLevelPenalty.window)
    eq(lo, 2, "shipped window: three different ranks at 34"); eq(mid, 3); eq(hi, 4)
    lo, mid, hi = L.PickRanks({ 1, 2, 3, 4 }, 60, levels, 10)
    eq(lo, 4); eq(mid, 4); eq(hi, 4)              -- nothing within 10 levels but the top rank
end)

T("PickRanks without levels keeps the old rule", function()
    local lo, mid, hi = L.PickRanks({ 3, 1, 2 })
    eq(lo, 1); eq(mid, 2); eq(hi, 3)
end)

T("RanksFromIds and RankOfId", function()
    local list = D.spellRanks["Heal"]
    local known = { [2054] = true, [2055] = true }
    eq(table.concat(L.RanksFromIds(list, function(id) return known[id] end), ","), "1,2")
    local name, rank = L.RankOfId(D.spellRanks, 2055)
    eq(name, "Heal"); eq(rank, 2)
    eq(L.RankOfId(D.spellRanks, 1), nil)
end)

T("Zone tooltip names a rank cast by id", function()
    local slots = { { key = "1", mod = "", button = 1, label = "Left" } }
    local lines = L.ZoneTooltipLines("low", function() return 2055 end, function() return "Heal" end, slots,
        function(id) return L.RankOfId(D.spellRanks, id) end)
    eq(lines[1], "Left: Heal (Rank 2)")
end)

T("Spellbook without rank text: ranks come from spell ids", function()
    local oldTab, oldName, oldIPS, oldLevel = env.GetSpellTabInfo, env.GetSpellBookItemName, env.IsPlayerSpell, env.UnitLevel
    env.GetSpellTabInfo = function() return "General", nil, 0, 2 end
    env.GetSpellBookItemName = function(i) return ({ "Heal", "Renew" })[i] end   -- one entry each, no rank text
    env.IsPlayerSpell = function(id) return id == 2054 or id == 2055 or id == 6063 or id == 139 end
    env.UnitLevel = function() return 30 end
    sns.C.ScanSpellbook()
    eq(table.concat(sns.ranks["Heal"], ","), "1,2,3")
    eq(sns.rankSource["Heal"], "id")
    local rep
    for _, r in ipairs(sns.C.RankReport()) do if r.name == "Heal" then rep = r end end
    eq(rep.low, 1, "rank 1 (16) is within 16 levels of 30"); eq(rep.max, 3)
    env.GetSpellTabInfo, env.GetSpellBookItemName, env.IsPlayerSpell, env.UnitLevel = oldTab, oldName, oldIPS, oldLevel
    sns.C.ScanSpellbook()
end)

T("Training on Forever rows: new ranks of spells you know are still offered", function()
    local cache = { services = { { name = "Holy Fire", state = "available", req = 40, cost = 1 },
                                 { name = "Smite", state = "used", req = 38, cost = 1 } } }
    local sec = L.EvaluateTraining({ level = 40, known = { ["Holy Fire"] = true, Smite = true },
        training = { levels = { ["Holy Fire"] = 20, Smite = 1 }, cache = cache } }, nil, "PRIEST")
    eq(sec.ready, 1, "Holy Fire's new rank is ready; Smite's trained rank is not")
end)

T("Secret spell ids and cast ids never reach a comparison", function()
    local s = env.secret(139)
    eq(sns.C.GetSpellName(s), nil)
    sns.Insights.OnResult("UNIT_SPELLCAST_SUCCEEDED", "player", env.secret("guid"))
    sns.Insights.OnSent(nil, "player", nil, env.secret("guid"), s)
end)

T("Self-check: a click the game explained (error, failed) is not a rank miss", function()
    local I, K = sns.Insights, sns.Checks
    K.zoneMisses = 0
    local z = sns.Frames.buttons[1].zones[1]
    z.zone = "low"; z:SetAttribute("type2", "spell"); z:SetAttribute("spell2", 139)
    for _ = 1, 4 do I.OnClick(z, "RightButton"); I.Explain() end
    eq(K.zoneMisses, 0)
end)

T("Click-cast rows name mouse clicks, not bar parts", function()
    for _, s in ipairs(D.clickSlots) do
        assert(s.label:find("click$") or s.label:find("^Mouse button %d$"), s.label)
    end
end)
