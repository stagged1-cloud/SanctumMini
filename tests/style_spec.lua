-- 0.9.0: bar styles (whole bar / ranks per third / spell per third) and the first-run chooser.
local ctx = ...
local T, eq, L, D = ctx.T, ctx.eq, ctx.L, ctx.D
local env, sns = ctx.env, ctx.sns

local known = { Heal = true, Renew = true, Levitate = true, ["Power Word: Shield"] = true, ["Flash Heal"] = true }
local isKnown = function(n) return known[n] == true end

T("NormaliseZones: repairs bad data, keeps good cells", function()
    local z = L.NormaliseZones({ mode = "weird", spells = { ["1"] = { low = "Renew", mid = 5, max = "  " }, nope = { low = "X" }, ["2"] = "junk" }, showAll = "yes" }, D.clickSlots)
    eq(z.mode, nil); eq(z.spells["1"].low, "Renew"); eq(z.spells["1"].mid, nil); eq(z.spells["1"].max, nil)
    eq(z.spells.nope, nil); eq(z.spells["2"], nil); eq(z.showAll, false)
    local fresh = L.NormaliseZones(nil, D.clickSlots)
    eq(fresh.mode, nil); eq(next(fresh.spells), nil)
end)

T("EffectiveStyle: the player's pick wins, else the old downrank tick", function()
    eq(L.EffectiveStyle({ mode = "spells" }, true), "spells")
    eq(L.EffectiveStyle({}, true), "ranks")
    eq(L.EffectiveStyle({}, false), "bar")
    eq(L.EffectiveStyle(nil, nil), "bar")
end)

T("Spell per third: each third casts its own spell; empty or unknown keeps the click's spell", function()
    local spells = { ["1"] = { low = "Renew", mid = "Levitate", max = "Power Word: Shield" },
                     ["2"] = { low = "Unknown Spell", mid = "@target" }, ["shift-1"] = { max = "Heal(Rank 2)" } }
    local z = L.BuildZoneAttributes({ ["1"] = "Heal", ["2"] = "Flash Heal", ["shift-1"] = "Renew" }, D.clickSlots, isKnown,
        {}, D.downrankable, { mode = "spells", spells = spells })
    eq(z.low.spell1, "Renew"); eq(z.mid.spell1, "Levitate"); eq(z.max.spell1, "Power Word: Shield")
    eq(z.low.spell2, "Flash Heal", "unknown cell keeps the click's spell")
    eq(z.mid.type2, "target"); eq(z.mid.spell2, nil)
    eq(z.max.spell2, "Flash Heal", "empty cell keeps the click's spell")
    eq(z.max["shift-spell1"], "Heal(Rank 2)", "exact rank typed by hand")
    eq(z.low["shift-spell1"], "Renew")
end)

T("Spell per third: no ranks are applied in that style", function()
    local z = L.BuildZoneAttributes({ ["1"] = "Heal" }, D.clickSlots, isKnown, { Heal = { 1, 2, 3, 4 } }, D.downrankable,
        { mode = "spells", spells = {}, level = 34, rankData = D.spellRanks, window = 16 })
    eq(z.low.spell1, "Heal"); eq(z.mid.spell1, "Heal")
end)

---------------------------------------------------------------------------
-- Smoke
---------------------------------------------------------------------------
T("Style chooser: shown once at first login, closing keeps the style", function()
    eq(sns.cdb.styleChosen, true, "first run marked")
    local f = sns.StyleChooser.frame
    assert(f, "chooser built at first login")
    eq(#f.cards, 3)
    eq(f.cards[1].mode, "bar"); eq(f.cards[2].mode, "ranks"); eq(f.cards[3].mode, "spells")
end)

T("Spell per third on the bars: thirds shown and tinted, cells applied, bar style hides them", function()
    local F = sns.Frames
    env.InCombatLockdown = function() return false end
    sns.cdb.bindings["1"] = "Heal"
    sns.cdb.zones.spells = { ["1"] = { low = "Renew", max = "Power Word: Shield" } }
    local oldKnown = sns.IsKnown
    sns.IsKnown = isKnown
    sns.SetBarStyle("spells")
    local b = F.buttons[1]
    for _, z in ipairs(b.zones) do eq(z:IsShown(), true); eq(z.tint:IsShown(), true) end
    eq(b.zones[1]:GetAttribute("spell1"), "Renew")
    eq(b.zones[2]:GetAttribute("spell1"), "Heal", "empty middle cell: the click's spell")
    eq(b.zones[3]:GetAttribute("spell1"), "Power Word: Shield")
    sns.SetBarStyle("ranks")
    for _, z in ipairs(b.zones) do eq(z.tint:IsShown(), false); eq(z:IsShown(), true) end
    sns.SetBarStyle("bar")
    for _, z in ipairs(b.zones) do eq(z:IsShown(), false); eq(z:GetAttribute("spell1"), nil) end
    sns.IsKnown = oldKnown
end)

T("Style changes in combat wait for combat to end", function()
    local b = sns.Frames.buttons[1]
    sns.SetBarStyle("bar")
    env.InCombatLockdown = function() return true end
    sns.SetBarStyle("spells")
    eq(b.zones[1]:IsShown(), false, "untouched in combat")
    env.InCombatLockdown = function() return false end
    ctx.fire("PLAYER_REGEN_ENABLED")
    eq(b.zones[1]:IsShown(), true)
    sns.SetBarStyle("bar")
end)

T("Options: the grid replaces the click list in Spell per third; cells pick and clear", function()
    env.InCombatLockdown = function() return false end
    env.SlashCmdList.SANCTUM("style spells")
    eq(sns.BarStyle(), "spells")
    local O = sns.Options
    if not (O.frame and O.frame:IsShown()) then env.SlashCmdList.SANCTUM("") end
    O.Refresh()
    eq(O.frame.grid:IsShown(), true)
    eq(O.frame.rows[1].edit:IsShown(), false, "click list hidden")
    local g = O.frame.grid
    eq(g.rows[1].cells.low:IsShown(), true); eq(g.rows[3].cells.low:IsShown(), false, "only left and right click at first")
    g.allCb:SetChecked(true); g.allCb._scripts.OnClick(g.allCb)
    eq(g.rows[3].cells.low:IsShown(), true, "All clicks shows every row")
    O.SetCell("2", "mid", "Levitate")
    eq(sns.cdb.zones.spells["2"].mid, "Levitate")
    local cell = g.rows[2].cells.mid
    cell._scripts.OnClick(cell, "RightButton")
    eq(sns.cdb.zones.spells["2"], nil, "right-click clears")
    env.SlashCmdList.SANCTUM("style ranks")
    O.Refresh()
    eq(O.frame.grid:IsShown(), false); eq(O.frame.rows[1].edit:IsShown(), true)
    eq(O.frame.styleButton:GetText(), "Ranks per third")
    sns.cdb.zones.showAll = false
    env.SlashCmdList.SANCTUM("style bar")
end)

T("Chooser: Use this sets the style and closes", function()
    sns.StyleChooser.Show()
    local card = sns.StyleChooser.frame.cards[3]
    card.button._scripts.OnClick(card.button)
    eq(sns.cdb.zones.mode, "spells")
    eq(sns.StyleChooser.frame:IsShown(), false)
    sns.SetBarStyle("bar")
end)

T("Insights record the bar style", function()
    local cfg = sns.Insights.ConfigSnapshot()
    eq(cfg.style, sns.BarStyle())
end)

T("Chooser bars: outlined, and the fill rises and falls within the bar", function()
    local SC = sns.StyleChooser
    local lo, hi = 1, 0
    for i = 0, 200 do
        local v = SC.Fill(i * 0.1, 2.1)
        if v < lo then lo = v end
        if v > hi then hi = v end
    end
    assert(lo >= 0.05 and hi <= 1, "stays inside the bar")
    assert(hi - lo > 0.3, "visibly moves")
    local f = SC.frame or SC.Build()
    SC.Animate(f, 0.5)
    local b = f.cards[1].bar
    assert(b.hp:GetWidth() > 0, "fill drawn")
end)
