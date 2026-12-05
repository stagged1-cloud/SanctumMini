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

---------------------------------------------------------------------------
-- 0.9.4: every rank in the grid picker, exact ranks per third
---------------------------------------------------------------------------
T("PickerRankItems: top rank plus each known rank, weak ranks marked, damage filter", function()
    local list = { { name = "Heal" }, { name = "Fear Ward" }, { name = "Mind Blast" } }
    local items = L.PickerRankItems(list, { Heal = { 1, 2, 3, 4 } }, 40,
        function(n) return n == "Heal" and { 16, 22, 28, 34 } or nil end, 16,
        function(n) return n == "Mind Blast" end)
    local names = {}
    for _, it in ipairs(items) do names[#names + 1] = it.name end
    eq(table.concat(names, ","), "Heal (top rank),Heal (Rank 1), weak,Heal (Rank 2), weak,Heal (Rank 3),Heal (Rank 4),Fear Ward")
    eq(items[1].value, "Heal"); eq(items[3].value, "Heal(Rank 2)"); eq(items[2].weak, true)
    eq(#L.PickerRankItems(list, {}, 40, nil, 16, nil), 3, "no filter: everything")
    eq(L.ShortCell("Heal(Rank 2)"), "Heal R2"); eq(L.ShortCell("Renew"), "Renew")
end)

T("Exact rank in a third casts that rank by id; an unknown rank falls back", function()
    local spells = { ["1"] = { low = "Heal(Rank 2)", mid = "Heal(Rank 9)", max = "Heal" } }
    local z = L.BuildZoneAttributes({ ["1"] = "Renew" }, D.clickSlots, isKnown, { Heal = { 1, 2, 3 } }, D.downrankable,
        { mode = "spells", spells = spells, rankData = D.spellRanks })
    eq(z.low.spell1, 2055, "Heal rank 2 by id")
    eq(z.mid.spell1, "Renew", "rank 9 not known: the click's spell")
    eq(z.max.spell1, "Heal")
    local byName = L.BuildZoneAttributes({ ["1"] = "Renew" }, D.clickSlots, isKnown, { Heal = { 1, 2, 3 } }, D.downrankable,
        { mode = "spells", spells = spells, rankData = D.spellRanks, byName = true })
    eq(byName.low.spell1, "Heal(Rank 2)")
end)

T("Grid picker: opens beside the grid, ranks listed, no fallback hint", function()
    env.InCombatLockdown = function() return false end
    env.SlashCmdList.SANCTUM("style spells")
    local O = sns.Options
    if not (O.frame and O.frame:IsShown()) then env.SlashCmdList.SANCTUM("") end
    O.Refresh()
    local oldList, oldRanks = sns.spellList, sns.ranks
    sns.spellList = { { name = "Heal", icon = 1 }, { name = "Renew", icon = 2 } }
    sns.ranks = { Heal = { 1, 2, 3 } }
    local cell = O.frame.grid.rows[1].cells.low
    cell._scripts.OnClick(cell, "LeftButton")
    local p = O.picker
    eq(p.gridMode, true); eq(p.hint:IsShown(), false); eq(p.allSpells:IsShown(), true)
    local names = {}
    for _, it in ipairs(p.items) do names[#names + 1] = it.name end
    assert(table.concat(names, ","):find("Heal (Rank 2)", 1, true), table.concat(names, ","))
    -- pick rank 2
    for _, it in ipairs(p.items) do if it.value == "Heal(Rank 2)" then p.onPick(it) end end
    eq(sns.cdb.zones.spells["1"].low, "Heal(Rank 2)")
    eq(O.frame.grid.rows[1].cells.low.text:GetText(), "Heal R2")
    -- the normal click list keeps its picker
    O.OpenPicker(env.UIParent, "Left click", function() end)
    eq(p.gridMode, false); eq(p.hint:IsShown(), true)
    sns.spellList, sns.ranks = oldList, oldRanks
    sns.cdb.zones.spells = {}
    env.SlashCmdList.SANCTUM("style bar")
end)

---------------------------------------------------------------------------
-- 0.9.5: new rank learnt while a third is fixed to an older one
---------------------------------------------------------------------------
T("PinnedUpgrades: only fixed lower ranks of a spell that gained a new top rank", function()
    local spells = { ["1"] = { low = "Flash Heal(Rank 3)", mid = "Renew(Rank 5)", max = "Flash Heal" },
                     ["2"] = { low = "Flash Heal(Rank 2)" } }
    local before = { ["Flash Heal"] = { 1, 2, 3 }, Renew = { 1, 2, 3, 4, 5 } }
    local after = { ["Flash Heal"] = { 1, 2, 3, 4 }, Renew = { 1, 2, 3, 4, 5 } }
    local ups = L.PinnedUpgrades(spells, before, after)
    eq(#ups, 1); eq(ups[1].name, "Flash Heal"); eq(ups[1].newRank, 4)
    eq(#ups[1].cells, 2, "both fixed Flash Heal thirds; top-rank entry and Renew untouched")
    eq(ups[1].cells[1].key, "1"); eq(ups[1].cells[1].rank, 3)
    eq(#L.PinnedUpgrades(spells, after, after), 0, "nothing new: nothing offered")
end)

T("Rank notice: shown after a new rank, Use moves the thirds up, Keep leaves them", function()
    env.InCombatLockdown = function() return false end
    sns.SetBarStyle("spells")
    sns.cdb.zones.spells = { ["1"] = { low = "Flash Heal(Rank 3)" } }
    local RN = sns.RankNotice
    RN.Offer({ { name = "Flash Heal", newRank = 4, cells = { { key = "1", zone = "low", rank = 3 } } } })
    eq(RN.frame:IsShown(), true)
    eq(RN.frame.use:GetText(), "Use Rank 4"); eq(RN.frame.keep:GetText(), "Keep Rank 3")
    assert(RN.frame.body:GetText():find("Left click, left third still casts Rank 3", 1, true), RN.frame.body:GetText())
    RN.frame.use._scripts.OnClick(RN.frame.use)
    eq(sns.cdb.zones.spells["1"].low, "Flash Heal(Rank 4)"); eq(RN.frame:IsShown(), false)
    sns.cdb.zones.spells = { ["1"] = { low = "Flash Heal(Rank 3)" } }
    RN.Offer({ { name = "Flash Heal", newRank = 4, cells = { { key = "1", zone = "low", rank = 3 } } } })
    RN.frame.keep._scripts.OnClick(RN.frame.keep)
    eq(sns.cdb.zones.spells["1"].low, "Flash Heal(Rank 3)", "kept")
end)

T("Rank notice: waits for combat to end; learning in the spellbook triggers it", function()
    local RN = sns.RankNotice
    if RN.frame then RN.frame:Hide() end
    sns.SetBarStyle("spells")
    sns.cdb.zones.spells = { ["1"] = { low = "Heal(Rank 1)" } }
    env.GetSpellTabInfo = function() return "General", nil, 0, 2 end
    env.GetSpellBookItemName = function(i) return ({ { "Heal", "Rank 1" }, { "Heal", "Rank 2" } })[i][1], ({ "Rank 1", "Rank 2" })[i] end
    sns.RebuildFromSpells(true)
    env.GetSpellTabInfo = function() return "General", nil, 0, 3 end
    env.GetSpellBookItemName = function(i) return "Heal", ({ "Rank 1", "Rank 2", "Rank 3" })[i] end
    env.InCombatLockdown = function() return true end
    sns.RebuildFromSpells(true)
    assert(not (RN.frame and RN.frame:IsShown()), "not in combat")
    env.InCombatLockdown = function() return false end
    ctx.fire("PLAYER_REGEN_ENABLED")
    eq(RN.frame:IsShown(), true)
    assert(RN.frame.body:GetText():find("Heal (Rank 3) learnt", 1, true), RN.frame.body:GetText())
    RN.Dismiss()
    sns.cdb.zones.spells = {}
    sns.SetBarStyle("bar")
end)
