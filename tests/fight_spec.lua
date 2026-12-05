-- 0.8.2: Test fight (rehearsal with the fake party).
local ctx = ...
local T, eq = ctx.T, ctx.eq
local env, sns, fire = ctx.env, ctx.sns, ctx.fire

T("FightStep: damage, recovery, death and battle res, aggro on the tank", function()
    local F = sns.Frames
    local fakes = { party1 = { name = "Tank", hp = 1, mana = 1 }, party2 = { name = "R", hp = 0.05, mana = 1 } }
    local seq = { 0.1, 0.9, 0.9 }   -- hit, no debuff toggle...
    local i = 0
    local rand = function() i = i + 1; return seq[((i - 1) % #seq) + 1] end
    F.FightStep(fakes, 1, rand)
    assert(fakes.party1.hp < 1, "tank took damage")
    eq(fakes.party1.aggro, true)
    fakes.party2.hp = 0.01
    F.FightStep(fakes, 2, function() return 0.1 end)
    eq(fakes.party2.dead, true, "died")
    F.FightStep(fakes, 22, function() return 0.99 end)
    eq(fakes.party2.dead, false, "battle res after 20 ticks"); eq(fakes.party2.hp, 0.4)
end)

T("Test fight: start shows the fake party, acts as in combat, stops cleanly", function()
    local F = sns.Frames
    if F.test then F.ToggleTest() end
    F.StartFight()
    eq(F.fight, true); eq(F.test, true); eq(F.InCombat(), true)
    eq(F.TooltipAllowed(), false, "tooltips hidden as in combat")
    assert(F.buttons[2].fake and F.buttons[2].fake ~= nil, "fake party shown")
    for _ = 1, 5 do F.FightTick() end
    F.StopFight()
    eq(F.fight, false); eq(F.InCombat(), false)
    eq(F.test, true, "test mode stays on after the fight")
    F.ToggleTest()
    eq(F.test, false)
end)

T("Test fight: a click on a fake bar says what the third would cast", function()
    local F = sns.Frames
    F.StartFight()
    local bar = F.buttons[2]
    local z = bar.zones[1]
    z.zone = "low"
    -- 0.9.6: fake bars cast nothing; the text comes from the same third of your own bar
    local pz = F.byUnit.player.zones[1]
    pz:SetAttribute("type1", "spell"); pz:SetAttribute("spell1", 2055)
    eq(z:GetAttribute("type1"), nil, "fake bar has no click settings")
    env._shift = false
    env.SanctumDB.frames.fightCastText = true
    local oldUE = env.UnitExists
    env.UnitExists = function(u) return u == "player" end
    F.ShowWouldCast(z, "LeftButton")
    env.UnitExists = oldUE
    eq(F.lastWouldCast, "Heal (Rank 2) on " .. bar.fake.name)
    eq(bar.castText:GetText(), F.lastWouldCast)
    F.StopFight(true)
    if F.test then F.ToggleTest() end
end)

T("Test fight: a real fight ends it; the button and slash toggle it", function()
    local F = sns.Frames
    F.StartFight()
    fire("PLAYER_REGEN_DISABLED")
    eq(F.fight, false, "real combat stops the rehearsal")
    if F.test then F.ToggleTest() end
    env.SlashCmdList.SANCTUM("test fight")
    eq(F.fight, true)
    env.SlashCmdList.SANCTUM("test fight")
    eq(F.fight, false)
    if F.test then F.ToggleTest() end
    env.SlashCmdList.SANCTUM("")
    local b = sns.Options.frame.fightButton
    assert(b, "Options has a Test fight button")
    b._scripts.OnClick(b)
    eq(F.fight, true); eq(b:GetText(), "Stop test")
    b._scripts.OnClick(b)
    eq(F.fight, false); eq(b:GetText(), "Test fight")
    if F.test then F.ToggleTest() end
end)

T("DisplaySpell: ranked, by id, top rank labelled, plain otherwise", function()
    local L, D = ctx.L, ctx.D
    local top = function(n) return n == "Power Word: Shield" and 5 or nil end
    eq(L.DisplaySpell("Power Word: Shield", nil, top), "Power Word: Shield (Rank 5, top)")
    eq(L.DisplaySpell("Power Word: Shield(Rank 4)", nil, top), "Power Word: Shield (Rank 4)")
    eq(L.DisplaySpell(2055, function(id) return L.RankOfId(D.spellRanks, id) end), "Heal (Rank 2)")
    eq(L.DisplaySpell("Fear Ward", nil, top), "Fear Ward")
    eq(L.ZoneShortLine("max", function(k) return k == "spell2" and "Power Word: Shield" or nil end, nil, top),
        "Right third: Power Word: Shield (Rank 5, top)")
end)

T("Test fight: the right third names its top rank", function()
    local F = sns.Frames
    F.StartFight()
    local bar = F.buttons[2]
    local z = bar.zones[3]
    z.zone = "max"
    local pz = F.byUnit.player.zones[3]
    pz:SetAttribute("type2", "spell"); pz:SetAttribute("spell2", "Power Word: Shield")
    local oldRanks, oldUE = sns.ranks, env.UnitExists
    sns.ranks = { ["Power Word: Shield"] = { 1, 2, 3, 4, 5 } }
    env.UnitExists = function(u) return u == "player" end
    F.ShowWouldCast(z, "RightButton")
    env.UnitExists, sns.ranks = oldUE, oldRanks
    eq(F.lastWouldCast, "Power Word: Shield (Rank 5, top) on " .. bar.fake.name)
    -- off (the default): nothing shown
    env.SanctumDB.frames.fightCastText = false
    F.lastWouldCast = nil
    env.UnitExists = function(u) return u == "player" end
    F.ShowWouldCast(z, "RightButton")
    env.UnitExists = oldUE
    eq(F.lastWouldCast, nil, "cast text off by default")
    F.StopFight(true)
    if F.test then F.ToggleTest() end
end)
