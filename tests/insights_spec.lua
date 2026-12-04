-- 0.8.0 Insights and self-check.
local ctx = ...
local T, eq, L, D = ctx.T, ctx.eq, ctx.L, ctx.D
local env, sns, fire = ctx.env, ctx.sns, ctx.fire

---------------------------------------------------------------------------
-- Pure helpers
---------------------------------------------------------------------------
T("Insights: button numbers, modifier prefix, slot lookup", function()
    eq(L.InsButtonNumber("LeftButton"), 1); eq(L.InsButtonNumber("Button5"), 5); eq(L.InsButtonNumber(2), 2)
    eq(L.InsModPrefix(false, true, true), "ctrl-shift-"); eq(L.InsModPrefix(nil, nil, nil), "")
    eq(L.InsSlotFor(D.clickSlots, "shift-", 2).key, "shift-2")
    eq(L.InsSlotFor(D.clickSlots, "alt-ctrl-", 1), nil)
end)

T("Insights: base spell and click key", function()
    local n, r = L.InsBaseSpell("Heal(Rank 2)"); eq(n, "Heal"); eq(r, 2)
    n, r = L.InsBaseSpell("Flash Heal"); eq(n, "Flash Heal"); eq(r, nil)
    eq(L.InsBaseSpell(""), nil)
    eq(L.InsClickKey("party", "low", "2", "Renew"), "party/low/2/Renew")
    eq(L.InsClickKey("self", nil, "5", nil), "self/bar/5/-")
end)

T("Insights: InsBump caps distinct keys per table", function()
    local t = {}
    for i = 1, L.INS_KEY_CAP + 5 do L.InsBump(t, "k" .. i) end
    eq(t["#"], L.INS_KEY_CAP); eq(t["(other)"], 5)
    L.InsBump(t, "k1", 3); eq(t.k1, 4, "existing keys still count")
end)

T("Insights: trim drops days past the window and oversized history, never today", function()
    local ins = { days = {}, notes = {} }
    for i = 1, 50 do ins.days[("2026-%02d-%02d"):format(10 + math.floor((i - 1) / 28), ((i - 1) % 28) + 1)] = L.InsNewDay() end
    eq(L.InsTrim(ins, 45), 5)
    eq(#L.InsDayKeys(ins.days), 45)
    local big = { days = { ["2026-12-01"] = { blob = string.rep("x", 5000) }, ["2026-12-02"] = { blob = string.rep("y", 5000) } } }
    L.InsTrim(big, 45, 6000)
    eq(big.days["2026-12-01"], nil); assert(big.days["2026-12-02"], "newest day kept")
end)

T("Insights: export text lists clicks, settings and notes, no colour codes or dashes", function()
    local d = L.InsNewDay()
    L.InsBump(d.clk, "party/low/2/Renew", 7); L.InsBump(d.clk, "self|bar|1|Heal", 2)
    d.seq = 3; d.cfg = { downrank = true, barW = 121 }
    local text = L.InsExportText({ days = { ["2026-12-05"] = d }, notes = { { d = "2026-12-05", text = "first dungeon" } } })
    assert(text:find("party/low/2/Renew", 1, true), text)
    assert(text:find("downrank = true", 1, true), text)
    assert(text:find("first dungeon", 1, true), text)
    assert(not text:find("|c", 1, true), "no colour codes")
    assert(not text:find("\226\128\148", 1, true), "no em dash")
end)

T("Self-check: lines in a fixed order, summary counts", function()
    local res = {}
    L.CheckSet(res, "ranks", "pass", "ok")
    L.CheckSet(res, "blocked", "fail", "blocked: X")
    eq(L.CheckSet(res, "ranks", "pass", "ok"), false, "same result is not a change")
    local lines = L.CheckLines(res)
    eq(lines[1].id, "ranks"); eq(lines[1].status, "pass")
    local s = L.CheckSummary(res)
    eq(s.pass, 1); eq(s.fail, 1); eq(s.wait, #L.CHECK_ORDER - 2)
end)

---------------------------------------------------------------------------
-- Smoke
---------------------------------------------------------------------------
T("Insights and Checks started at login without errors", function()
    for _, e in ipairs(sns.initErrors or {}) do
        assert(not e:find("^Insights") and not e:find("^Checks"), e)
    end
    assert(env.SanctumCharDB.insights and env.SanctumCharDB.insights.v == L.INS_VERSION, "store made")
    assert(env.SanctumCharDB.checks and env.SanctumCharDB.checks.results, "checks store made")
end)

T("Insights: a click on a third is counted and linked to its cast", function()
    local I = sns.Insights
    env.SanctumDB.insightsOff = nil
    env.SanctumCharDB.insights = nil
    local b = sns.Frames.buttons[1]
    local z = b.zones[1]
    z.zone = "low"
    z:SetAttribute("type2", "spell"); z:SetAttribute("spell2", 139)
    local t = 7000
    local oldTime = env.GetTime
    env.GetTime = function() return t end
    env._shift = false
    I.OnClick(z, "RightButton")
    local d = I.Day()
    eq(d.clk["self/low/2/Renew(Rank 1)"], 1)
    fire("UNIT_SPELLCAST_SENT", "player", "Me", "cg1", 139)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cg1", 139)
    eq(d.ok["self/low/2/Renew(Rank 1)"], 1, "cast linked to the click")
    eq(d.cast.click, 1)
    eq(env.SanctumCharDB.checks.results.rankcast.status, "pass", "client cast the asked rank")
    -- a cast with no click is "other"
    t = t + 5
    fire("UNIT_SPELLCAST_SENT", "player", "Me", "cg2", 2054)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cg2", 2054)
    eq(d.cast.other, 1)
    -- the client upgrading the rank is reported
    t = t + 5
    I.OnClick(z, "RightButton")
    fire("UNIT_SPELLCAST_SENT", "player", "Me", "cg3", 6074)
    eq(env.SanctumCharDB.checks.results.rankcast.status, "fail")
    env.GetTime = oldTime
end)

T("Insights: off means nothing is counted", function()
    local I = sns.Insights
    env.SanctumDB.insightsOff = true
    local before = sns.Logic.InsSize(env.SanctumCharDB.insights)
    I.OnClick(sns.Frames.buttons[1], "LeftButton")
    I.Count("ui", "options")
    eq(sns.Logic.InsSize(env.SanctumCharDB.insights), before)
    env.SanctumDB.insightsOff = nil
end)

T("Insights: alerts fired then acted on", function()
    local I = sns.Insights
    local t = 9000
    local oldTime = env.GetTime
    env.GetTime = function() return t end
    I.OnAlerts({ { id = "+Test Buff" } })
    t = t + 20
    I.OnAlerts({})
    local d = I.Day()
    eq(d.alert["+Test Buff fired"], 1); eq(d.alert["+Test Buff acted"], 1)
    env.GetTime = oldTime
end)

T("Slash: insights, note, reset needs confirm, check, check copy", function()
    local S = env.SlashCmdList.SANCTUM
    S("insights note tank was a druid")
    eq(env.SanctumCharDB.insights.notes[#env.SanctumCharDB.insights.notes].text, "tank was a druid")
    S("insights reset")
    assert(env.SanctumCharDB.insights, "not reset without confirm")
    S("insights reset confirm")
    eq(env.SanctumCharDB.insights, nil)
    S("insights")
    S("insights size")
    S("check run"); S("check"); S("check copy")
    assert(env.SanctumCharDB.checks.results.gearapi, "quick checks ran")
end)

T("Self-check: a blocked action by this addon is a problem; another addon's is ignored", function()
    local K = sns.Checks
    K.OnBlocked("ADDON_ACTION_BLOCKED", "SomeOtherAddon", "CastSpell()")
    assert(env.SanctumCharDB.checks.results.blocked == nil or env.SanctumCharDB.checks.results.blocked.status ~= "fail")
    K.OnBlocked("ADDON_ACTION_BLOCKED", sns.addonName, "SanctumUnitButton1:SetAttribute()")
    eq(env.SanctumCharDB.checks.results.blocked.status, "fail")
end)

T("Self-check: trainer order is recorded from the first row", function()
    sns.Checks.OnTrainerRow("unavailable", 252997)
    eq(env.SanctumCharDB.checks.results.trainer.status, "pass")
    assert(env.SanctumCharDB.checks.results.trainer.detail:find("Forever"))
end)

T("Ranks by name fallback: /sanc ranks name switches the thirds to Heal(Rank N)", function()
    local z = L.BuildZoneAttributes({ ["1"] = "Heal" }, D.clickSlots, function(n) return n == "Heal" end,
        { Heal = { 1, 2, 3 } }, D.downrankable, { level = 30, rankData = D.spellRanks, window = 10, byName = true })
    eq(z.low.spell1, "Heal(Rank 2)")
    env.SlashCmdList.SANCTUM("ranks name")
    eq(env.SanctumDB.frames.rankCast, "name")
    env.SlashCmdList.SANCTUM("ranks id")
    eq(env.SanctumDB.frames.rankCast, "id")
end)

T("Self-check: three ranked clicks that cast nothing are reported", function()
    local K = sns.Checks
    env.SanctumCharDB.checks.results.rankcast = nil
    K.zoneMisses = 0
    for _ = 1, 3 do K.OnZoneMiss({ zone = "low", id = 2054 }) end
    eq(env.SanctumCharDB.checks.results.rankcast.status, "fail")
end)
