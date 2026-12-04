-- 0.8.1: bar and third tooltips stay out of the way.
local ctx = ...
local T, eq, L, D = ctx.T, ctx.eq, ctx.L, ctx.D
local env, sns = ctx.env, ctx.sns

T("ZoneShortLine: one line from left and right click, ids named", function()
    local attrs = { spell1 = 2055, spell2 = "Renew(Rank 1)" }
    local line = L.ZoneShortLine("low", function(k) return attrs[k] end, function(id) return L.RankOfId(D.spellRanks, id) end)
    eq(line, "Left third: Heal (Rank 2) / Renew (Rank 1)")
    eq(L.ZoneShortLine("max", function() return nil end), "Right third: nothing bound")
    eq(L.ZoneShortLine("mid", function(k) return k == "spell1" and "Flash Heal" or nil end), "Middle third: Flash Heal")
end)

local function capture()
    local lines, shown = {}, false
    local tip = env.GameTooltip
    local old = { tip.AddLine, tip.Show, tip.SetUnit }
    tip.AddLine = function(_, t) lines[#lines + 1] = t end
    tip.Show = function() shown = true end
    tip.SetUnit = function() lines[#lines + 1] = "<unit>" end
    return lines, function() return shown end, function() tip.AddLine, tip.Show, tip.SetUnit = old[1], old[2], old[3] end
end

T("Tooltips: nothing at all in combat by default", function()
    local b = sns.Frames.buttons[1]
    local z = b.zones[1]
    local oldIC = env.InCombatLockdown
    env.InCombatLockdown = function() return true end
    env.SanctumDB.frames.combatTooltips = false
    local lines, wasShown, restore = capture()
    z._scripts.OnEnter(z)
    b._scripts.OnEnter(b)
    restore(); env.InCombatLockdown = oldIC
    eq(#lines, 0); eq(wasShown(), false)
end)

T("Tooltips: in combat with the option on, out of combat short, Shift full", function()
    local b = sns.Frames.buttons[1]
    local z = b.zones[1]
    z.zone = "low"
    z:SetAttribute("spell1", 2054); z:SetAttribute("spell2", 139)
    local oldIC = env.InCombatLockdown
    -- out of combat, no Shift: unit + one line + hint
    env._shift = false
    local lines, wasShown, restore = capture()
    z._scripts.OnEnter(z)
    restore()
    eq(wasShown(), true); eq(lines[2], "Left third: Heal (Rank 1) / Renew (Rank 1)"); eq(#lines, 3)
    -- Shift: the full list
    env._shift = true
    lines, wasShown, restore = capture()
    z._scripts.OnEnter(z)
    restore(); env._shift = false
    assert(#lines > 3, "full list with Shift")
    -- in combat with the option on
    env.InCombatLockdown = function() return true end
    env.SanctumDB.frames.combatTooltips = true
    lines, wasShown, restore = capture()
    z._scripts.OnEnter(z)
    restore()
    eq(wasShown(), true)
    env.SanctumDB.frames.combatTooltips = false
    env.InCombatLockdown = oldIC
end)

T("Tooltips in combat: off by default for new and existing saves", function()
    eq(env.SanctumDB.frames.combatTooltips, false)
end)
