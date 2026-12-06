-- Sanctum test suite. Run from the addon folder:  lua5.1 tests/run.lua
-- Part 1: pure Logic tests. Part 2: secure step snippet. Part 3: smoke-load of
-- every file against a mocked WoW API, driving login, test mode, options, goals.

local pass, fail = 0, 0
local function T(name, fn)
    local ok, err = pcall(fn)
    if ok then pass = pass + 1; print("  PASS  " .. name)
    else fail = fail + 1; print("  FAIL  " .. name .. "\n        " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected [" .. tostring(b) .. "] got [" .. tostring(a) .. "]", 2) end
end

local ns = {}
assert(loadfile("Data.lua"))("Sanctum", ns)
assert(loadfile("Logic.lua"))("Sanctum", ns)
assert(loadfile("TalentData.lua"))("Sanctum", ns)
local L, D = ns.Logic, ns.Data

local function knownSet(list)
    local s = {}
    for _, n in ipairs(list) do s[n] = true end
    return function(n) return s[n] == true end, s
end

print("== Logic: parsing")
-- T1: priority list splits and trims, ignores empties
T("SplitPriority trims and drops empties", function()
    local r = L.SplitPriority(" Heal | |Lesser Heal|")
    eq(#r, 2); eq(r[1], "Heal"); eq(r[2], "Lesser Heal")
end)
-- T2: non-string input is safe
T("SplitPriority(nil) -> empty", function() eq(#L.SplitPriority(nil), 0) end)
-- T3: CRLF text and blank lines
T("ParseLines handles CRLF and blank lines", function()
    local r = L.ParseLines("a\r\n\r\n  b  \n\nc")
    eq(#r, 3); eq(r[2], "b")
end)

print("== Logic: binding resolution")
-- T4: first known spell in the chain wins (level 16 priest has Heal)
T("ResolveBinding picks first known", function()
    local k = knownSet({ "Lesser Heal", "Heal" })
    local kind, spell, st = L.ResolveBinding("Greater Heal|Heal|Lesser Heal", k)
    eq(kind, "spell"); eq(spell, "Heal"); eq(st, "ok")
end)
-- T5: level 5 priest knows none of the chain except Lesser Heal
T("ResolveBinding falls through to lowest", function()
    local _, spell = L.ResolveBinding("Flash Heal|Lesser Heal", knownSet({ "Lesser Heal" }))
    eq(spell, "Lesser Heal")
end)
-- T6: nothing known -> unknown, no spell
T("ResolveBinding unknown", function()
    local kind, spell, st = L.ResolveBinding("Prayer of Healing", knownSet({}))
    eq(kind, "spell"); eq(spell, nil); eq(st, "unknown")
end)
-- T7: special tokens are case-insensitive
T("ResolveBinding @Target / @MENU", function()
    eq((L.ResolveBinding("@Target", knownSet({}))), "target")
    eq((L.ResolveBinding(" @MENU ", knownSet({}))), "menu")
end)
-- T8: empty / nil
T("ResolveBinding empty -> none", function()
    eq((L.ResolveBinding("", knownSet({}))), "none")
    eq((L.ResolveBinding(nil, knownSet({}))), "none")
end)

print("== Logic: click attributes")
-- T9: priest kit at level 10: attributes map to secure keys
T("BuildClickAttributes priest lvl10", function()
    local k = knownSet({ "Lesser Heal", "Renew", "Power Word: Shield", "Power Word: Fortitude", "Resurrection" })
    local a, report = L.BuildClickAttributes(D.classKits.PRIEST, D.clickSlots, k)
    eq(a["type1"], "spell"); eq(a["spell1"], "Lesser Heal")
    eq(a["type2"], "spell"); eq(a["spell2"], "Renew")
    eq(a["shift-spell2"], "Power Word: Shield")
    eq(a["alt-type1"], "target")
    eq(a["ctrl-type2"], nil, "Dispel Magic not known yet")
    eq(#report, #D.clickSlots)
end)
-- T10: plain left always does something
T("BuildClickAttributes left-click safety net", function()
    local a = L.BuildClickAttributes({ ["1"] = "Unknown Spell" }, D.clickSlots, knownSet({}))
    eq(a["type1"], "target")
end)
-- T11: nil bindings table is tolerated
T("BuildClickAttributes nil bindings", function()
    local a = L.BuildClickAttributes(nil, D.clickSlots, knownSet({}))
    eq(a["type1"], "target")
end)
-- T12: every slot owns exactly its type+spell keys
T("SlotAttributeKeys", function()
    local keys = L.SlotAttributeKeys({ mod = "shift-", button = 2 })
    eq(keys[1], "shift-type2"); eq(keys[2], "shift-spell2")
end)

print("== Logic: dispel")
-- T13: priest with Dispel Magic + Cure Disease
T("DispelTypes priest", function()
    local d = L.DispelTypes(D.dispelSpells, knownSet({ "Dispel Magic", "Cure Disease" }))
    eq(d.Magic, true); eq(d.Disease, true); eq(d.Poison, nil); eq(d.Curse, nil)
end)
-- T14: first dispellable debuff chosen, non-dispellable ignored
T("PickDispel", function()
    local can = { Magic = true }
    eq(L.PickDispel({ { dispelName = "Curse" }, { dispelName = nil }, { dispelName = "Magic" } }, can), "Magic")
    eq(L.PickDispel({ { dispelName = "Poison" } }, can), nil)
    eq(L.PickDispel(nil, can), nil)
end)

print("== Logic: sequence")
-- T15: keyPress + step + post joined per step
T("BuildSequenceMacros joins lines", function()
    local m, e = L.BuildSequenceMacros({ keyPress = { "/tar" }, steps = { "/cast A", " ", "/cast B" }, postMacro = { "/p" } })
    eq(#e, 0); eq(#m, 2); eq(m[1], "/tar\n/cast A\n/p"); eq(m[2], "/tar\n/cast B\n/p")
end)
-- T16: over-length step skipped with error, others kept
T("BuildSequenceMacros macro limit", function()
    local long = "/cast " .. string.rep("x", 1100)
    local m, e = L.BuildSequenceMacros({ steps = { "/cast A", long } })
    eq(#m, 1); eq(#e, 1)
end)
-- T17: empty / invalid
T("BuildSequenceMacros invalid", function()
    local m, e = L.BuildSequenceMacros(nil); eq(#m, 0); eq(#e, 1)
    m, e = L.BuildSequenceMacros({ steps = {} }); eq(#m, 0); eq(#e, 1)
end)
-- T18: default priest sequence fits the limit
T("Default priest sequence builds", function()
    local m, e = L.BuildSequenceMacros(D.defaultSequences.PRIEST)
    eq(#e, 0); eq(#m, 5)
end)


print("== Logic: sequence spell awareness")
-- T: spell extraction handles conditionals, reset=, !, null, ranks, ; alternatives
T("SpellsInMacroLine parses /cast and /castsequence", function()
    local r = L.SpellsInMacroLine("/castsequence [harm,nodead] reset=target Shadow Word: Pain, null")
    eq(#r, 1); eq(r[1], "Shadow Word: Pain")
    r = L.SpellsInMacroLine("/cast [mod:shift,@player] Power Word: Shield; [harm] !Shoot")
    eq(#r, 2); eq(r[1], "Power Word: Shield"); eq(r[2], "Shoot")
    r = L.SpellsInMacroLine("/cast Heal(Rank 2)")
    eq(r[1], "Heal")
    eq(#L.SpellsInMacroLine("/targetenemy [noharm][dead]"), 0)
    eq(#L.SpellsInMacroLine(nil), 0)
end)
-- T: lines with unknown spells are held back and reported
T("FilterSequence holds back unlearned spells", function()
    local known = knownSet({ "Shadow Word: Pain", "Mind Blast" })
    local out, waiting = L.FilterSequence(D.defaultSequences.PRIEST, known)
    eq(#out.steps, 4, "Mind Flay step dropped, Shoot always allowed")
    eq(#out.keyPress, 1, "PW:S keypress dropped")
    eq(table.concat(waiting, ","), "Mind Flay,Power Word: Shield")
    local out2, w2 = L.FilterSequence(D.defaultSequences.PRIEST,
        knownSet({ "Shadow Word: Pain", "Mind Blast", "Mind Flay", "Power Word: Shield" }))
    eq(#out2.steps, 5); eq(#w2, 0)
end)
T("FilterSequence nil-safe", function()
    local out, w = L.FilterSequence(nil, knownSet({}))
    eq(#out.steps, 0); eq(#w, 0)
end)

print("== Logic: talents")
local PT = ns.TalentData.PRIEST
-- T: every shipped build is legal (row gates, prerequisites, max ranks, <= 51 points)
for _, b in ipairs(PT.builds) do
    T("Build legal: " .. b.key, function()
        local pts = L.ExpandBuild(b.order)
        local errs = L.ValidateBuild(pts, PT.talents, 10)
        eq(#errs, 0, table.concat(errs, "; "))
        assert(#pts <= 51)
    end)
end
-- T: split label matches actual points per tree
for _, b in ipairs(PT.builds) do
    T("Build split label: " .. b.key, function()
        local c = { 0, 0, 0 }
        for _, a in ipairs(L.ExpandBuild(b.order)) do c[PT.talents[a].tree] = c[PT.talents[a].tree] + 1 end
        eq(table.concat(c, "/"), b.split)
    end)
end
-- T: validator catches illegal orders
T("ValidateBuild rejects bad orders", function()
    eq(#L.ValidateBuild(L.ExpandBuild("HN"), PT.talents) > 0, true, "row 3 with 0 points")
    eq(#L.ValidateBuild(L.ExpandBuild("Wand*3"), PT.talents) > 0, true, "over max")
    eq(#L.ValidateBuild(L.ExpandBuild("Bogus"), PT.talents) > 0, true, "unknown")
    local s = "TD*5 IPWS*2 SilRes*3 SW"
    eq(#L.ValidateBuild(L.ExpandBuild(s), PT.talents) > 0, true, "Soul Warding needs IPWS 3/3")
end)
-- T: plan at level 15 for the holy dungeon build
T("TalentPlan level 15, no API", function()
    local pts = L.ExpandBuild(PT.builds[1].order)
    local plan = L.TalentPlan(pts, 15, nil, 10)
    eq(plan.pointsNow, 6)
    eq(plan.nextLevel, 16); eq(plan.nextAbbr, "HS"); eq(plan.nextRank, 4)
    eq(plan.rows[1].abbr, "IR"); eq(plan.rows[1].planned, 3); eq(plan.rows[1].status, "done")
    eq(plan.rows[2].abbr, "HS"); eq(plan.rows[2].planned, 3)
    eq(plan.rows[3].abbr, "DF"); eq(plan.rows[3].planned, 0)
    eq(plan.rows[4].status, "future")
    eq(plan.offPlan, nil)
end)
-- T: plan compares against actual ranks
T("TalentPlan with actual ranks", function()
    local pts = L.ExpandBuild(PT.builds[1].order)
    local plan = L.TalentPlan(pts, 15, { IR = 3, HS = 1, ST = 2 }, 10)
    eq(plan.rows[1].status, "done"); eq(plan.rows[2].status, "partial")
    eq(table.concat(plan.offPlan, ","), "ST")
    plan = L.TalentPlan(pts, 15, {}, 10)
    eq(plan.rows[1].status, "missing")
end)
-- T: below 10 and at 60
T("TalentPlan edges", function()
    local pts = L.ExpandBuild(PT.builds[1].order)
    eq(L.TalentPlan(pts, 5, nil).pointsNow, 0)
    eq(L.TalentPlan(pts, 5, nil).nextLevel, 10)
    local p60 = L.TalentPlan(pts, 60, nil)
    eq(p60.pointsNow, 51); eq(p60.nextLevel, nil)
end)

-- T: resize clamps and rounds
T("ClampBarSize", function()
    local w, h = L.ClampBarSize(130.4, 40.6); eq(w, 130); eq(h, 41)
    w, h = L.ClampBarSize(10, 5); eq(w, 60); eq(h, 18)
    w, h = L.ClampBarSize(999, 999); eq(w, 300); eq(h, 80)
    w, h = L.ClampBarSize(nil, nil); eq(w, 60); eq(h, 18)
end)

T("KeyFromInput", function()
    eq(L.KeyFromInput("1", false, false, false), "1")
    eq(L.KeyFromInput("F", true, true, true), "ALT-CTRL-SHIFT-F")
    eq(L.KeyFromInput("LSHIFT", false, false, true), nil)
    eq(L.KeyFromInput("ESCAPE"), "cancel")
    eq(L.KeyFromInput(nil), nil)
end)

print("== Logic: step builder")
-- T: every mode round-trips through BuildStep/ParseStep
T("BuildStep/ParseStep round trip", function()
    for _, m in ipairs(L.STEP_MODES) do
        local line = L.BuildStep("Mind Blast", m.key)
        local sp, mode = L.ParseStep(line)
        eq(sp, "Mind Blast", m.key); eq(mode, m.key)
    end
end)
T("BuildStep exact text", function()
    eq(L.BuildStep("Shadow Word: Pain", "dot"), "/castsequence [harm,nodead] reset=target Shadow Word: Pain, null")
    eq(L.BuildStep("Power Word: Shield", "self"), "/cast [@player] Power Word: Shield")
    eq(L.BuildStep("Renew", "heal"), "/cast [@mouseover,help,nodead][@player] Renew")
    eq(L.BuildStep("Shoot", "enemy"), "/cast [harm,nodead] !Shoot")
    eq(L.BuildStep("  ", "enemy"), nil)
end)
T("ParseStep: wand and custom lines", function()
    local sp, m = L.ParseStep("/cast [harm,nodead] !Shoot"); eq(sp, "Shoot"); eq(m, "enemy")
    eq(L.ParseStep("/startattack"), nil)
    eq(L.ParseStep("/cast [mod:shift] Fade"), nil)
end)
T("DefaultStepMode", function()
    eq(L.DefaultStepMode("Shadow Word: Pain", false), "dot")
    eq(L.DefaultStepMode("Power Word: Shield", true), "self")
    eq(L.DefaultStepMode("Smite", false), "enemy")
end)
T("NextStepMode cycles", function()
    eq(L.NextStepMode("enemy"), "dot"); eq(L.NextStepMode("heal"), "enemy"); eq(L.NextStepMode("bogus"), "enemy")
end)
-- T: the bug Don hit - a wrapped line split in two would be SAID in chat
T("JoinContinuations rejoins split lines", function()
    local r = L.JoinContinuations({ "/castsequence [harm,nodead] reset=target", "Shadow Word: Pain, null", "/cast Mind Blast", "" })
    eq(#r, 2); eq(r[1], "/castsequence [harm,nodead] reset=target Shadow Word: Pain, null")
    eq(#L.JoinContinuations({ "orphan" }), 1)
end)
T("FilterSequence never emits a non-slash line", function()
    local seq = { steps = { "/castsequence [harm,nodead] reset=target", "Shadow Word: Pain, null" } }
    local out = L.FilterSequence(seq, knownSet({ "Shadow Word: Pain" }))
    eq(#out.steps, 1)
    for _, l in ipairs(out.steps) do eq(l:sub(1, 1), "/") end
end)

print("== Logic: spell status")
local function ctxFor(level, known, buildKey)
    local b
    for _, x in ipairs(PT.builds) do if x.key == buildKey then b = x end end
    local active = {}
    for _, a in ipairs(PT.activeTalents) do active[PT.talents[a].name] = a end
    return { level = level, isKnown = knownSet(known), trainer = PT.trainer, activeTalents = active,
             talents = PT.talents, points = L.ExpandBuild(b.order), buildLabel = b.label }
end
-- T: Don's case - level 15, Holy build, Mind Flay in the sequence
T("SpellStatus: talent not in build", function()
    local st = L.SpellStatus("Mind Flay", ctxFor(15, {}, "holy_dungeon"))
    eq(st.state, "talent_notinbuild"); assert(st.text:find("Shadow talent"), st.text)
end)
T("SpellStatus: talent later / due", function()
    local st = L.SpellStatus("Mind Flay", ctxFor(15, {}, "shadow_solo"))
    eq(st.state, "talent_later"); eq(st.level, 24)
    st = L.SpellStatus("Mind Flay", ctxFor(25, {}, "shadow_solo"))
    eq(st.state, "talent_due"); assert(st.text:find("row 3"), st.text)
end)
T("SpellStatus: level vs trainer vs known", function()
    eq(L.SpellStatus("Holy Fire", ctxFor(15, {}, "holy_dungeon")).state, "level")
    eq(L.SpellStatus("Holy Fire", ctxFor(15, {}, "holy_dungeon")).level, 20)
    eq(L.SpellStatus("Heal", ctxFor(17, {}, "holy_dungeon")).state, "trainer")
    eq(L.SpellStatus("Heal", ctxFor(17, { "Heal" }, "holy_dungeon")).state, "known")
    eq(L.SpellStatus("Shoot", ctxFor(5, {}, "holy_dungeon")).state, "known")
    eq(L.SpellStatus("Made Up", ctxFor(5, {}, "holy_dungeon")).state, "unknown")
end)
T("SpellStatusShort labels", function()
    eq(L.SpellStatusShort({ state = "level", level = 20 }), "lvl 20")
    eq(L.SpellStatusShort({ state = "talent_notinbuild" }), "not in build")
end)
-- T: templates drop talent spells the build never takes
T("SequenceFromTemplate per build", function()
    local active = {}
    for _, a in ipairs(PT.activeTalents) do active[PT.talents[a].name] = a end
    local holy = L.SequenceFromTemplate(PT.sequences.shadow, L.ExpandBuild(PT.builds[1].order), active)
    for _, l in ipairs(holy.steps) do assert(not l:find("Mind Flay"), "holy build must not get Mind Flay") end
    local sh = L.SequenceFromTemplate(PT.sequences.shadow, L.ExpandBuild(PT.builds[4].order), active)
    local mf = 0; for _, l in ipairs(sh.steps) do if l:find("Mind Flay") then mf = mf + 1 end end
    eq(mf, 2)
    local disc = L.SequenceFromTemplate(PT.sequences.disc, L.ExpandBuild(PT.builds[2].order), active)
    local pen = false; for _, l in ipairs(disc.steps) do if l:find("Penance") then pen = true end end
    eq(pen, true)
    for _, l in ipairs(sh.steps) do eq(l:sub(1, 1), "/") end
end)
T("Every build maps to a sequence template", function()
    for _, b in ipairs(PT.builds) do assert(PT.sequences[PT.buildSequence[b.key]], b.key) end
end)

T("BuildPriorityMacro: one macro, steps in order", function()
    local m, e = L.BuildPriorityMacro({ keyPress = { "/targetenemy [noharm][dead]" },
        steps = { "/castsequence [harm,nodead] reset=target Shadow Word: Pain, null", "/cast [harm,nodead] Mind Blast", "", "/cast [harm,nodead] !Shoot" } })
    eq(#e, 0); eq(#m, 1)
    eq(m[1], "/targetenemy [noharm][dead]\n/castsequence [harm,nodead] reset=target Shadow Word: Pain, null\n/cast [harm,nodead] Mind Blast\n/cast [harm,nodead] !Shoot")
    m, e = L.BuildPriorityMacro({ steps = {} }); eq(#m, 0); eq(#e, 1)
    local big = {}
    for i = 1, 40 do big[i] = "/cast [harm,nodead] Some Long Spell Name Number " .. i end
    m, e = L.BuildPriorityMacro({ steps = big }); eq(#m, 0); assert(e[1]:find("limit"))
end)

print("== Logic: cast log")
T("LogPush collapses repeated casts and caps size", function()
    local log = {}
    L.LogPush(log, { kind = "press", step = 1 }, 5)
    L.LogPush(log, { kind = "cast", spell = "Shoot" }, 5)
    L.LogPush(log, { kind = "cast", spell = "Shoot" }, 5)
    L.LogPush(log, { kind = "cast", spell = "Shoot" }, 5)
    eq(#log, 2); eq(log[2].count, 3)
    L.LogPush(log, { kind = "fail", spell = "Mind Blast" }, 5)
    L.LogPush(log, { kind = "cast", spell = "Shoot" }, 5)
    eq(#log, 4, "a different entry in between starts a new Shoot line")
    for i = 1, 10 do L.LogPush(log, { kind = "press", step = i }, 5) end
    eq(#log, 5); eq(log[5].step, 10)
end)
T("LogLines newest first", function()
    local log = { { step = 1 }, { step = 2 }, { step = 3 } }
    local o = L.LogLines(log, 2)
    eq(#o, 2); eq(o[1].step, 3); eq(o[2].step, 2)
    eq(#L.LogLines({}, 5), 0)
end)

print("== Logic: secure step snippet (simulated)")
-- T19: the restricted snippet cycles 1..n and wraps
T("Step snippet cycles", function()
    local attrs = { ["sanc-n"] = 3, ["sanc-m1"] = "A", ["sanc-m2"] = "B", ["sanc-m3"] = "C" }
    local self = { GetAttribute = function(_, k) return attrs[k] end, SetAttribute = function(_, k, v) attrs[k] = v end, CallMethod = function(_, m, a) attrs._called = (attrs._called or '') .. m .. a .. ';' end }
    local src = assert(io.open("Sequence.lua")):read("*a")
    local body = src:match("STEP_SNIPPET = %[%[(.-)%]%]")
    local fn = assert(loadstring("local self = ...\n" .. body))
    local seen = {}
    for i = 1, 7 do fn(self); seen[i] = attrs.macrotext end
    eq(table.concat(seen), "ABCABCA")
    assert(attrs._called:find("SanctumOnStep1;SanctumOnStep2;SanctumOnStep3;SanctumOnStep1"), attrs._called)
end)
-- T20: n = 0 does nothing
T("Step snippet with no steps", function()
    local attrs = { ["sanc-n"] = 0 }
    local self = { GetAttribute = function(_, k) return attrs[k] end, SetAttribute = function(_, k, v) attrs[k] = v end, CallMethod = function(_, m, a) attrs._called = (attrs._called or '') .. m .. a .. ';' end }
    local body = assert(io.open("Sequence.lua")):read("*a"):match("STEP_SNIPPET = %[%[(.-)%]%]")
    assert(loadstring("local self = ...\n" .. body))(self)
    eq(attrs.macrotext, nil)
end)

print("== Logic: goals")
local G = D.goals
local function fullGear(req, enchanted)
    local s = {}
    for _, slot in ipairs(G.gearSlots) do
        s[slot.id] = { reqLevel = req, itemLevel = req + 5, durCur = 50, durMax = 50, enchanted = enchanted }
    end
    return s
end
-- T21: fully geared lvl 20 priest, no problems in gear
T("Gear all OK", function()
    -- enchanted: enchants are checked from 15 since 0.5.1
    local sec = L.EvaluateGear({ level = 20, slots = fullGear(18, true) }, G, "PRIEST")
    eq(sec.status, L.OK); eq(#sec.items, 0); eq(sec.checked, #G.gearSlots)
end)
-- T22: empty chest at level 10 is red; empty neck at 10 is fine
T("Gear empty slots respect emptyFrom", function()
    local slots = fullGear(8, false); slots[5] = { empty = true }; slots[2] = { empty = true }
    local sec = L.EvaluateGear({ level = 10, slots = slots }, G, "PRIEST")
    eq(sec.status, L.BAD); eq(#sec.items, 1); assert(sec.items[1].text:find("Chest"))
end)
-- T23: stale thresholds - 10 below amber, 16 below red
T("Gear staleness", function()
    local s = fullGear(30, true)
    s[7] = { reqLevel = 20, durCur = 1, durMax = 1, enchanted = true }  -- legs, 10 below
    s[8] = { reqLevel = 14, durCur = 1, durMax = 1, enchanted = true }  -- feet, 16 below
    local sec = L.EvaluateGear({ level = 30, slots = s }, G, "PRIEST")
    local st = {}
    for _, it in ipairs(sec.items) do st[it.text:match("^(%w+)")] = it.status end
    eq(st.Legs, L.WARN); eq(st.Feet, L.BAD)
end)
-- T24: no reqLevel falls back to ilvl-5
T("EffectiveItemLevel fallback", function()
    eq(L.EffectiveItemLevel({ reqLevel = 0, itemLevel = 25 }), 20)
    eq(L.EffectiveItemLevel({ reqLevel = 12 }), 12)
    eq(L.EffectiveItemLevel({}), nil)
end)
-- T25: enchants only flagged from the configured level
T("Enchant gating", function()
    local a = L.EvaluateGear({ level = 39, slots = fullGear(36, false), enchantFromLevel = 40 }, G, "PRIEST")
    eq(#a.items, 0)
    local b = L.EvaluateGear({ level = 40, slots = fullGear(36, false), enchantFromLevel = 40 }, G, "PRIEST")
    eq(b.status, L.BAD); eq(#b.items, 5, "6 enchantable slots, Hands skipped until 60")
end)
-- E1: the best reachable enchant is named, nil when nothing is reachable yet
T("EnchantFor picks the best tier for the level", function()
    local list = G.enchants["Chest"]
    eq(L.EnchantFor(list, 7), nil)
    eq(L.EnchantFor(list, 8), "Minor Intellect")
    eq(L.EnchantFor(list, 21), "Lesser Intellect")
    eq(L.EnchantFor(list, 22), "Intellect")
    eq(L.EnchantFor(list, 60), "Major Intellect")
    eq(L.EnchantFor(nil, 60), nil)
    eq(L.EnchantFor({}, 60), nil)
end)
-- E2: at 15 the message names the enchant to get, per slot
T("Enchant suggestions at 15", function()
    local sec = L.EvaluateGear({ level = 15, slots = fullGear(12, false), enchantFromLevel = 15 }, G, "PRIEST")
    local t = {}
    for _, it in ipairs(sec.items) do t[it.text:match("^([%w ]+):")] = it.text end
    eq(t.Chest, "Chest: no enchant - get Lesser Intellect")
    eq(t.Back, "Back: no enchant - get Lesser Protection")
    eq(t.Wrist, "Wrist: no enchant - get Minor Spirit")
    eq(t.Feet, "Feet: no enchant - get Minor Stamina")
    eq(t.Hands, nil, "no healer glove enchant before 60")
    eq(t["Main Hand"], nil, "one-hander: nothing worth it before 22")
end)
-- E3: a two-handed weapon (staff) gets its own list and is flagged from 15
T("Two-hand weapon enchant", function()
    local s = fullGear(12, false); s[16].twoHand = true
    local sec = L.EvaluateGear({ level = 15, slots = s, enchantFromLevel = 15 }, G, "PRIEST")
    local found
    for _, it in ipairs(sec.items) do if it.text:find("^Main Hand") then found = it.text end end
    eq(found, "Main Hand: no enchant - get Lesser Intellect")
end)
-- E4: below the configured level nothing is flagged, even with suggestions available
T("Enchant level setting still gates suggestions", function()
    local sec = L.EvaluateGear({ level = 30, slots = fullGear(28, false), enchantFromLevel = 31 }, G, "PRIEST")
    eq(#sec.items, 0)
end)
-- E5: enchanted slots stay quiet; Hands flagged at 60 with the raid source named
T("Enchanted slots OK, Hands at 60", function()
    eq(#L.EvaluateGear({ level = 60, slots = fullGear(58, true), enchantFromLevel = 15 }, G, "PRIEST").items, 0)
    local sec = L.EvaluateGear({ level = 60, slots = fullGear(58, false), enchantFromLevel = 15 }, G, "PRIEST")
    local hands
    for _, it in ipairs(sec.items) do if it.text:find("^Hands") then hands = it.text end end
    eq(hands, "Hands: no enchant - get Healing Power (Ahn'Qiraj)")
end)
-- E6: suggestion data well formed - ascending levels, names present, every enchantable slot covered
T("Enchant table well formed", function()
    eq(G.enchantFromLevel, 15)
    for _, slot in ipairs(G.gearSlots) do
        if slot.enchant then assert(G.enchants[slot.name], "no suggestions for " .. slot.name) end
    end
    for key, list in pairs(G.enchants) do
        local last = 0
        for _, t in ipairs(list) do
            assert(t.lvl >= last and t.lvl <= 60, key .. " levels out of order")
            assert(type(t.name) == "string" and #t.name > 0, key .. " name")
            assert(not t.name:find("\226\128\147") and not t.name:find("\226\128\148"), "dash in " .. t.name)
            last = t.lvl
        end
    end
end)
-- T26: durability thresholds
T("Durability", function()
    local s = fullGear(10, false)
    s[5].durCur, s[5].durMax = 10, 100   -- 10% red
    s[7].durCur, s[7].durMax = 35, 100   -- 35% amber
    local sec = L.EvaluateGear({ level = 10, slots = s }, G, "PRIEST")
    eq(#sec.items, 2); eq(sec.status, L.BAD)
end)
-- T27: wand slot ignored for paladin
T("Wand slot only for wand classes", function()
    local s = fullGear(20, true); s[18] = { empty = true }
    eq(#L.EvaluateGear({ level = 20, slots = s }, G, "PALADIN").items, 0)
    eq(#L.EvaluateGear({ level = 20, slots = s }, G, "PRIEST").items, 1)
end)
-- T28: consumables tiers
T("Consumables best tier ok / lower tier warn / none bad", function()
    local snap = { level = 16, counts = { [1205] = 20, [929] = 5, [858] = 0 } }
    local sec = L.EvaluateConsumables(snap, G, "PRIEST")
    local by = {}
    for _, it in ipairs(sec.items) do by[it.text:match("^([%a ]+):")] = it.status end
    eq(by["Drink"], L.OK)
    eq(by["Healing Potion"], L.OK)
    eq(by["Mana Potion"], L.BAD)           -- none
    snap.counts[1205] = 0; snap.counts[1179] = 25  -- only Ice Cold Milk at 16
    sec = L.EvaluateConsumables(snap, G, "PRIEST")
    for _, it in ipairs(sec.items) do if it.text:find("^Drink") then eq(it.status, L.WARN) end end
end)
-- T29: conjured water counts as the same tier
T("Conjured water counts at its tier", function()
    local sec = L.EvaluateConsumables({ level = 15, counts = { [2136] = 20 } }, G, "PRIEST")
    for _, it in ipairs(sec.items) do if it.text:find("^Drink") then eq(it.status, L.OK) end end
end)
-- T30: live client required level overrides table level
T("Live reqLevel overrides table", function()
    -- pretend Forever moved Melon Juice to level 20: at 16 the best tier is Ice Cold Milk
    local sec = L.EvaluateConsumables({ level = 16, counts = { [1179] = 20 }, itemReqLevel = { [1205] = 20, [2136] = 20 } }, G, "PRIEST")
    for _, it in ipairs(sec.items) do if it.text:find("^Drink") then eq(it.status, L.OK) end end
end)
-- T31: warriors skip drink/mana; below consumablesFrom nothing
T("Consumables class & level gating", function()
    local sec = L.EvaluateConsumables({ level = 20, counts = {} }, G, "WARRIOR")
    for _, it in ipairs(sec.items) do assert(not it.text:find("Drink") and not it.text:find("Mana")) end
    eq(L.EvaluateConsumables({ level = 4, counts = {} }, G, "PRIEST"), nil)
end)
-- T32: self-buffs only for known spells and out of combat
T("Buffs", function()
    local snap = { level = 20, known = { ["Power Word: Fortitude"] = true }, buffs = {} }
    local sec = L.EvaluateBuffs(snap, G, "PRIEST")
    eq(#sec.items, 1); eq(sec.status, L.BAD)
    snap.buffs["Prayer of Fortitude"] = true
    eq(L.EvaluateBuffs(snap, G, "PRIEST").status, L.OK)
    snap.inCombat = true
    eq(L.EvaluateBuffs(snap, G, "PRIEST"), nil)
end)
-- T33: Well Fed only nagged inside instances
T("Well Fed in instance", function()
    local sec = L.EvaluateBuffs({ level = 30, known = {}, buffs = {}, inInstance = true }, G, "PRIEST")
    eq(sec.items[1].status, L.WARN)
    eq(L.EvaluateBuffs({ level = 30, known = {}, buffs = {} }, G, "PRIEST"), nil)
end)
-- T34: reagents and bag space
T("Reagents & bags", function()
    local sec = L.EvaluateReagents({ known = { ["Prayer of Fortitude"] = true }, counts = { [17028] = 4 }, freeSlots = 2 }, G, "PRIEST")
    eq(#sec.items, 2); eq(sec.status, L.WARN)
    eq(L.EvaluateReagents({ known = {}, counts = {}, freeSlots = 10 }, G, "PRIEST"), nil)
end)
-- T35: overall roll-up is the worst section
T("EvaluateGoals overall", function()
    local slots = fullGear(5, false); slots[5] = { empty = true }
    local secs, overall = L.EvaluateGoals({ level = 6, slots = slots, counts = {}, buffs = {}, known = {} }, G, "PRIEST")
    eq(overall, L.BAD); assert(#secs >= 2)
end)

---------------------------------------------------------------------------
print("== Logic: training (0.6.0)")
local TDp = ns.TalentData
local function trainingSnap(level, knownList, cache)
    local k = {}
    for _, n in ipairs(knownList or {}) do k[n] = true end
    return { level = level, known = k,
             training = { levels = TDp.PRIEST.trainer, skip = TDp.PRIEST.trainerSkip, cache = cache } }
end
-- TR1: no trainer visit yet - static rank 1 spells you are high enough for and don't know
T("Training: static rank 1 spells due, plus the visit-trainer nudge", function()
    local sec = L.EvaluateTraining(trainingSnap(8, { "Smite", "Lesser Heal", "Power Word: Fortitude", "Shoot",
        "Shadow Word: Pain", "Power Word: Shield" }), D.goals, "PRIEST")
    eq(sec.title, "Training"); eq(sec.status, L.BAD)
    eq(sec.items[1].text, "Trainer: Fade - level 8")      -- same level sorts by name
    eq(sec.items[2].text, "Trainer: Renew - level 8")
    eq(sec.items[#sec.items].text, "Open your class trainer once to track new ranks")
    eq(sec.items[#sec.items].status, L.WARN)
end)
-- TR2: spells above your level are never listed
T("Training: nothing above your level", function()
    local sec = L.EvaluateTraining(trainingSnap(1, { "Smite", "Lesser Heal", "Power Word: Fortitude", "Shoot" }), D.goals, "PRIEST")
    eq(#sec.items, 1, "only the nudge"); eq(sec.status, L.WARN)
end)
-- TR3: racials (race-only) are skipped in the static check
T("Training: racials are not demanded of every priest", function()
    local sec = L.EvaluateTraining(trainingSnap(10, {}), D.goals, "PRIEST")
    for _, it in ipairs(sec.items) do
        assert(not it.text:find("Starshards") and not it.text:find("Desperate Prayer") and not it.text:find("Divine Grace"), it.text)
    end
end)
-- TR4: with a trainer cache: ranks ready at your level, used and too-high ones left out, cost in the title
T("Training: trainer cache lists ready ranks with cost", function()
    local cache = { services = {
        { name = "Heal", rank = "Rank 2", req = 22, state = "unavailable", cost = 1500 },
        { name = "Renew", rank = "Rank 3", req = 20, state = "available", cost = 1000 },
        { name = "Smite", rank = "Rank 4", req = 22, state = "unavailable", cost = 900 },
        { name = "Lesser Heal", rank = "Rank 3", req = 10, state = "used", cost = 100 },
        { name = "Flash Heal", rank = "Rank 3", req = 28, state = "unavailable", cost = 5000 },
    } }
    local sec = L.EvaluateTraining(trainingSnap(22, {}, cache), D.goals, "PRIEST")
    eq(sec.ready, 3)
    eq(sec.items[1].text, "Trainer: Renew (Rank 3) - level 20")
    eq(sec.items[2].text, "Trainer: Heal (Rank 2) - level 22")
    eq(sec.items[3].text, "Trainer: Smite (Rank 4) - level 22")
    eq(sec.title, "Training (3 ready, 34s)")
    for _, it in ipairs(sec.items) do assert(not it.text:find("Open your class trainer"), "no nudge once cached") end
end)
-- TR5: cache present and nothing due -> green "Nothing new to train"
T("Training: up to date is green", function()
    local cache = { services = { { name = "Heal", rank = "Rank 2", req = 30, state = "unavailable", cost = 1 } } }
    local sec = L.EvaluateTraining(trainingSnap(22, {}, cache), D.goals, "PRIEST")
    eq(sec.status, L.OK); eq(#sec.items, 1); eq(sec.items[1].text, "Nothing new to train")
end)
-- TR6: long lists collapse to "...and N more"
T("Training: more than 6 ready collapses", function()
    local sv = {}
    for i = 1, 9 do sv[i] = { name = "Spell" .. i, rank = "Rank 2", req = 10, state = "available", cost = 0 } end
    local sec = L.EvaluateTraining(trainingSnap(20, {}, { services = sv }), D.goals, "PRIEST")
    eq(#sec.items, 7); eq(sec.items[7].text, "...and 3 more at your trainer")
end)
-- TR7: class quest spells are amber with their own wording, and show even with a cache
T("Training: class quest spells (Druid Bear Form)", function()
    local snap = { level = 10, known = { Wrath = true }, training = { levels = TDp.DRUID.trainer,
        quest = TDp.DRUID.trainerQuest, cache = { services = {} } } }
    local sec = L.EvaluateTraining(snap, D.goals, "DRUID")
    local found
    for _, it in ipairs(sec.items) do if it.text == "Class quest: Bear Form - from level 10" then found = it end end
    assert(found, "bear form quest line"); eq(found.status, L.WARN)
    for _, it in ipairs(sec.items) do assert(not it.text:find("Trainer: Bear Form"), "never sent to the trainer") end
end)
-- TR8: no training data (non-healer) -> no section
T("Training: no data, no section", function()
    eq(L.EvaluateTraining({ level = 10 }, D.goals, "WARRIOR"), nil)
end)
-- TR9: trainer list -> cache keeps class spells only, rejects weapon/profession trainers
T("TrainerCacheFrom keeps class spells, rejects other trainers", function()
    local levels = TDp.PRIEST.trainer
    local c = L.TrainerCacheFrom({
        { name = "Renew", rank = "Rank 3", state = "available", req = 20, cost = 1000 },
        { name = "Mind Flay", rank = "Rank 2", state = "unavailable", req = 28, cost = 0 },  -- ranked talent spell
        { name = "Staves", rank = "", state = "available", req = 1, cost = 1000 },           -- weapon skill
        { name = "Holy", state = "header" },
    }, levels, {})
    eq(#c.services, 2); eq(c.services[1].name, "Renew"); eq(c.services[2].name, "Mind Flay")
    eq(L.TrainerCacheFrom({ { name = "Staves", rank = "", state = "available", req = 1 } }, levels, {}), nil,
        "weapon master is not a class trainer")
    eq(L.TrainerCacheFrom(nil, levels, {}), nil)
end)
-- TR10: money formatting
T("FormatMoney", function()
    eq(L.FormatMoney(0), "0c"); eq(L.FormatMoney(5), "5c"); eq(L.FormatMoney(1500), "15s")
    eq(L.FormatMoney(21005), "2g 10s 5c"); eq(L.FormatMoney(nil), "0c")
end)
-- TR11: the goals panel includes Training right after Gear
T("EvaluateGoals includes Training after Gear", function()
    local snap = trainingSnap(8, {}); snap.slots = fullGear(6, true)
    local sections = L.EvaluateGoals(snap, D.goals, "PRIEST")
    eq(sections[1].title, "Gear"); eq(sections[2].title, "Training")
end)

print("== Logic: buff watch (0.6.0)")
-- BW1: up / missing / time left, first matching aura wins
T("BuffWatchState: up with time left, missing, accept list", function()
    local tracked = {
        { key = "Power Word: Fortitude", accept = { "Power Word: Fortitude", "Prayer of Fortitude" }, icon = 1 },
        { key = "Inner Fire", accept = { "Inner Fire" }, icon = 2 },
        { key = "Well Fed", accept = { "Well Fed" } },
    }
    local auras = { ["Prayer of Fortitude"] = { icon = 9, expirationTime = 1600 }, ["Well Fed"] = { icon = 7, expirationTime = 0 } }
    local st = L.BuffWatchState(tracked, auras, 1000)
    eq(st[1].up, true); eq(st[1].remaining, 600); eq(st[1].icon, 9, "live icon when up")
    eq(st[2].up, false); eq(st[2].icon, 2, "saved icon when missing"); eq(st[2].remaining, nil)
    eq(st[3].up, true); eq(st[3].remaining, nil, "no expiry -> no timer")
end)
-- BW2: weapon imbue uses the weapon enchant, not auras
T("BuffWatchState: weapon imbue", function()
    local tracked = { { key = "Weapon imbue", weapon = true } }
    eq(L.BuffWatchState(tracked, {}, 0, { mainHand = true, mainHandMs = 90000 })[1].remaining, 90)
    eq(L.BuffWatchState(tracked, {}, 0, { mainHand = false })[1].up, false)
    eq(L.BuffWatchState(tracked, {}, 0, nil)[1].up, false, "no weapon info -> missing")
end)
-- IM1: tooltip durations in min / sec / hour; junk gives nil
T("ParseDurationText: min, sec, hour, junk", function()
    eq(L.ParseDurationText("Rockbiter 3 (59 min)"), 3540)
    eq(L.ParseDurationText("Flametongue 2 (30 sec)"), 30)
    eq(L.ParseDurationText("Windfury 1 (1 hour)"), 3600)
    eq(L.ParseDurationText("Windfury Blade (Heroic)"), nil, "not a time")
    eq(L.ParseDurationText(nil), nil, "nil input")
end)
-- IM2: the green imbue line on the weapon tooltip is found; other lines are not imbues
T("ImbueFromTooltip: imbue line, no line, unreadable, look-alike item", function()
    local up, secs = L.ImbueFromTooltip({ "Worn Mace", "One-Hand", "Rockbiter 3 (59 min)", "Durability 20 / 20" })
    eq(up, true); eq(secs, 3540)
    up, secs = L.ImbueFromTooltip({ "Worn Mace", "Rockbiter 3" })
    eq(up, true, "no time shown still counts"); eq(secs, nil)
    eq(L.ImbueFromTooltip({ "Worn Mace", "One-Hand" }), false, "readable, no imbue")
    eq(L.ImbueFromTooltip({ "Windfury Blade (Heroic)" }), false, "item named after an imbue")
    eq(L.ImbueFromTooltip({ "Windfury Totem 1 (5 min)" }), false, "totem is not your imbue")
    eq(L.ImbueFromTooltip(nil), nil, "unreadable -> unknown")
end)
-- IM3: an imbue shown as an aura is picked up, ordinary buffs are not
T("ImbueFromAuras", function()
    local up, exp = L.ImbueFromAuras({ ["Arcane Intellect"] = {}, ["Rockbiter Weapon"] = { expirationTime = 500 } })
    eq(up, true); eq(exp, 500)
    eq(L.ImbueFromAuras({ ["Arcane Intellect"] = {} }), false)
    eq(L.ImbueFromAuras(nil), false, "nil is safe")
end)
-- IM4: source order and the Forever case (API says false, tooltip shows the imbue)
T("ResolveWeapon: source order", function()
    local w = L.ResolveWeapon({ api = { has = true, ms = 60000 } }, 100)
    eq(w.mainHand, true); eq(w.mainHandMs, 60000); eq(w.source, "enchant api")
    w = L.ResolveWeapon({ api = { has = false }, aura = { up = true, exp = 160 } }, 100)
    eq(w.source, "aura"); eq(w.mainHandMs, 60000)
    w = L.ResolveWeapon({ api = { has = false }, aura = { up = false }, tooltip = { up = true, secs = 3540 } }, 100)
    eq(w.mainHand, true, "Forever: API false, tooltip up"); eq(w.mainHandMs, 3540000); eq(w.source, "tooltip")
    w = L.ResolveWeapon({ api = { has = false }, tooltip = { up = false }, cast = { at = 90, dur = 3600 } }, 100)
    eq(w.mainHand, false, "readable tooltip beats the cast timer")
    eq(L.ResolveWeapon({ noWeapon = true, api = { has = true } }, 100).mainHand, false, "no weapon -> missing")
end)
-- IM5: cast timer: running, expired, default duration, clock reset after a PC restart
T("ResolveWeapon: cast timer fallback", function()
    local w = L.ResolveWeapon({ api = { has = false }, cast = { at = 100, dur = 600 } }, 160)
    eq(w.mainHand, true); eq(w.mainHandMs, 540000); eq(w.source, "cast timer")
    eq(L.ResolveWeapon({ cast = { at = 100, dur = 600 } }, 800).mainHand, false, "timer ran out")
    eq(L.ResolveWeapon({ cast = { at = 100 } }, 3000).mainHand, true, "default 60 min")
    eq(L.ResolveWeapon({ cast = { at = 5000, dur = 600 } }, 100).mainHand, false, "cast time in the future -> ignored")
    eq(L.ResolveWeapon(nil, nil).mainHand, false, "nil is safe")
end)
-- BW3: empty / nil inputs are safe
T("BuffWatchState: empty inputs", function()
    eq(#L.BuffWatchState(nil, nil, nil), 0)
    eq(L.BuffWatchState({ { key = "X" } }, nil, nil)[1].up, false, "accept defaults to key")
end)
-- BW4: dropdown rows: learnt class buffs, Well Fed, then current auras, ticks from saved list
T("BuffWatchCandidates: known class buffs, Well Fed, current buffs", function()
    local known = { ["Power Word: Fortitude"] = true, ["Inner Fire"] = true }
    local current = { ["Arcane Intellect"] = 135932, ["Prayer of Fortitude"] = 1, ["Well Fed"] = 2 }
    local tracked = { { key = "Inner Fire" } }
    local rows = L.BuffWatchCandidates(D.buffWatch.PRIEST, known, current, tracked)
    local labels = {}
    for _, r in ipairs(rows) do labels[#labels + 1] = r.label end
    eq(table.concat(labels, ","), "Power Word: Fortitude,Inner Fire,Well Fed,Arcane Intellect",
        "Prayer of Fortitude folded into PW:F, unlearnt buffs hidden")
    eq(rows[2].checked, true); eq(rows[1].checked, false)
    eq(rows[4].icon, 135932)
end)
-- BW5: a tracked buff stays in the list after it falls off you
T("BuffWatchCandidates: tracked aura buff stays listed when gone", function()
    local rows = L.BuffWatchCandidates(D.buffWatch.PRIEST, {}, {}, { { key = "Arcane Intellect", label = "Arcane Intellect" } })
    eq(rows[#rows].key, "Arcane Intellect"); eq(rows[#rows].checked, true)
end)
-- BW6: Shaman imbue entry appears once any imbue is known; Paladin grouped entries
T("BuffWatchCandidates: needs lists and grouped entries", function()
    local rows = L.BuffWatchCandidates(D.buffWatch.SHAMAN, { ["Rockbiter Weapon"] = true }, {}, {})
    eq(rows[1].key, "Weapon imbue"); eq(rows[1].weapon, true)
    local prow = L.BuffWatchCandidates(D.buffWatch.PALADIN, { ["Devotion Aura"] = true, ["Seal of Righteousness"] = true }, {}, {})
    eq(prow[1].label, "Aura (any)"); eq(prow[2].label, "Seal (any)")
end)
-- BW7: time formatting
T("FormatRemaining", function()
    eq(L.FormatRemaining(nil), ""); eq(L.FormatRemaining(0), ""); eq(L.FormatRemaining(45.7), "45s")
    eq(L.FormatRemaining(90), "2m"); eq(L.FormatRemaining(1799), "30m"); eq(L.FormatRemaining(3600), "1h")
end)

print("== Logic: alert panel (0.7.0)")
-- AP1: expiry fallback. A stale aura list (combat read blocked) still lists the buff,
-- but its expiry time has passed, so it counts as gone. Before expiry it is still up.
T("BuffWatchState: expired aura in a stale read counts as gone", function()
    local tracked = { { key = "Inner Fire", accept = { "Inner Fire" } } }
    local stale = { ["Inner Fire"] = { expirationTime = 1010 } }
    eq(L.BuffWatchState(tracked, stale, 1011)[1].up, false, "past expiry")
    eq(L.BuffWatchState(tracked, stale, 1010)[1].up, false, "exactly at expiry")
    local st = L.BuffWatchState(tracked, stale, 1005)[1]
    eq(st.up, true); eq(st.remaining, 5)
    -- no expiry (0 or missing) never times out
    eq(L.BuffWatchState(tracked, { ["Inner Fire"] = { expirationTime = 0 } }, 99999)[1].up, true)
end)
-- AP2: debuff entries read the harmful list only; a buff of the same name does not count
T("BuffWatchState: debuffs read the harmful list", function()
    local tracked = { { key = "Weakened Soul", harmful = true } }
    eq(L.BuffWatchState(tracked, { ["Weakened Soul"] = {} }, 0, nil, {})[1].up, false, "helpful list ignored")
    local st = L.BuffWatchState(tracked, {}, 1000, nil, { ["Weakened Soul"] = { icon = 5, expirationTime = 1015 } })[1]
    eq(st.up, true); eq(st.remaining, 15); eq(st.harmful, true); eq(st.icon, 5)
    eq(L.BuffWatchState(tracked, {}, 0, nil, nil)[1].up, false, "nil harmful list is safe")
end)
-- AP3: modes. Buffs default to the bar; debuffs always use the panel (default "present").
T("AlertMode / IsPanelEntry / DefaultAlertMode", function()
    eq(L.AlertMode({ key = "X" }), nil); eq(L.IsPanelEntry({ key = "X" }), false)
    eq(L.AlertMode({ key = "X", alert = "missing" }), "missing")
    eq(L.AlertMode({ key = "X", alert = "present" }), "present")
    eq(L.AlertMode({ key = "X", alert = "rubbish" }), nil, "unknown mode falls back to bar")
    eq(L.AlertMode({ key = "D", harmful = true }), "present", "debuff with no mode")
    eq(L.AlertMode({ key = "D", harmful = true, alert = "missing" }), "missing")
    eq(L.AlertMode(nil), nil); eq(L.IsPanelEntry(nil), false)
    eq(L.DefaultAlertMode(true), "present"); eq(L.DefaultAlertMode(false), nil)
end)
-- AP4: mode button cycles. Buffs: bar -> gone -> on -> bar. Debuffs never go to the bar.
T("NextAlertMode and labels", function()
    eq(L.NextAlertMode(nil, false), "missing")
    eq(L.NextAlertMode("missing", false), "present")
    eq(L.NextAlertMode("present", false), nil)
    eq(L.NextAlertMode("present", true), "missing")
    eq(L.NextAlertMode("missing", true), "present")
    eq(L.NextAlertMode(nil, true), "present")
    eq(L.AlertModeLabel(nil), "Bar"); eq(L.AlertModeLabel("missing"), "Panel: gone"); eq(L.AlertModeLabel("present"), "Panel: on")
end)
-- AP5: "Panel: gone": alert when missing, amber warning inside the window, hidden otherwise
T("AlertState: missing mode, alert and warning", function()
    local tracked = { { key = "A", alert = "missing" }, { key = "B", alert = "missing" },
                      { key = "C", alert = "missing" }, { key = "D", alert = "missing" }, { key = "Bar" } }
    local states = { { label = "A", up = false }, { label = "B", up = true, remaining = 20 },
                     { label = "C", up = true, remaining = 300 }, { label = "D", up = true },
                     { label = "Bar", up = false } }
    local out = L.AlertState(tracked, states, 30)
    eq(#out, 2, "only A (gone) and B (inside warning window)")
    eq(out[1].key, "A"); eq(out[1].level, "alert"); eq(out[1].id, "+A")
    eq(out[2].key, "B"); eq(out[2].level, "warn"); eq(out[2].remaining, 20)
    eq(#L.AlertState(tracked, states, 0), 1, "warnings off")
    eq(#L.AlertState(tracked, states, nil), 1, "warnings nil = off")
    eq(L.AlertState(tracked, states, 30)[1].key, "A", "bar entry never listed even though missing")
end)
-- AP6: "Panel: on": alert while present (debuffs, procs), nothing when gone, never a warning
T("AlertState: present mode", function()
    local tracked = { { key = "Weakened Soul", harmful = true }, { key = "Clearcasting", alert = "present" } }
    local out = L.AlertState(tracked, { { label = "WS", up = true, remaining = 5 }, { label = "CC", up = false } }, 30)
    eq(#out, 1); eq(out[1].level, "alert", "present + short time is still an alert, not a warning")
    eq(out[1].id, "-Weakened Soul"); eq(out[1].harmful, true)
    out = L.AlertState(tracked, { { up = false }, { up = true } }, 30)
    eq(#out, 1); eq(out[1].key, "Clearcasting")
end)
-- AP7: sound trigger. Quiet on the first check (login), counts only new red alerts.
T("NewAlerts: first check quiet, new alerts counted once", function()
    local a = { { id = "+A", level = "alert" }, { id = "+B", level = "warn" } }
    local n, set = L.NewAlerts(nil, a)
    eq(n, 0, "first check after login is quiet"); eq(set["+A"], true); eq(set["+B"], nil, "warnings never sound")
    n, set = L.NewAlerts(set, a); eq(n, 0, "still alerting, no repeat")
    n, set = L.NewAlerts(set, { { id = "+A", level = "alert" }, { id = "-C", level = "alert" } }); eq(n, 1)
    n, set = L.NewAlerts(set, {}); eq(n, 0)
    n = L.NewAlerts(set, { { id = "+A", level = "alert" } }); eq(n, 1, "comes back after clearing")
    eq((L.NewAlerts(nil, nil)), 0, "nil inputs")
end)
-- AP8b: bar icon size clamp
T("ClampBuffIconSize keeps bar icons between 16 and 44 px", function()
    eq(L.ClampBuffIconSize(nil), 22, "unset -> 0.6.0 size"); eq(L.ClampBuffIconSize(30), 30)
    eq(L.ClampBuffIconSize(4), 16); eq(L.ClampBuffIconSize(500), 44); eq(L.ClampBuffIconSize("x"), 22)
    for _, v in ipairs(L.BUFF_ICON_SIZES) do eq(L.ClampBuffIconSize(v), v, "every choice is in range") end
end)
-- AP8: warning time is Off or 10 to 30 s; out-of-range saved values and junk are clamped
T("ClampWarn: Off, or 10 to 30 seconds", function()
    eq(table.concat(L.WARN_CHOICES, ","), "0,10,15,20,25,30")
    eq(L.ClampWarn(15), 15); eq(L.ClampWarn(10), 10); eq(L.ClampWarn(30), 30)
    eq(L.ClampWarn(0), 0, "off stays off"); eq(L.ClampWarn(-3), 0)
    eq(L.ClampWarn(5), 10, "below 10 but not off"); eq(L.ClampWarn(60), 30, "60 from a test build")
    eq(L.ClampWarn(nil), 30, "unset -> default"); eq(L.ClampWarn("x"), 30, "junk -> default")
    eq(L.ClampWarn(17.6), 18)
end)
-- AP9: the sound list: eight shipped sounds, the game's raid warning, off; no own-file option
T("Alert sound list and saved-choice fallback", function()
    local keys = {}
    for _, x in ipairs(D.alertSounds) do keys[#keys + 1] = x.key; assert(not x.custom, "no own-file entry") end
    eq(table.concat(keys, ","), "trombone,duck,boing,kazoo,cuckoo,slide,honk,awooga,raid,off")
    eq(L.ValidSound(D.alertSounds, "awooga"), "awooga")
    eq(L.ValidSound(D.alertSounds, "custom"), "trombone", "test build's own-file choice falls back")
    eq(L.ValidSound(D.alertSounds, nil), "trombone"); eq(L.ValidSound(nil, "x"), nil)
end)
-- AP10: what to play for each choice
T("AlertSound resolves file, game sound, off", function()
    local list = D.alertSounds
    local k, v = L.AlertSound(list, "trombone"); eq(k, "file"); eq(v, "Interface\\AddOns\\SanctumMini\\Sounds\\SadTrombone.ogg")
    k, v = L.AlertSound(list, "honk"); eq(k, "file"); eq(v, "Interface\\AddOns\\SanctumMini\\Sounds\\HonkHonk.ogg")
    k, v = L.AlertSound(list, "raid"); eq(k, "kit"); eq(v, 8959)
    eq(L.AlertSound(list, "custom"), nil, "removed option plays nothing")
    eq(L.AlertSound(list, "off"), nil); eq(L.AlertSound(nil, "trombone"), nil)
end)
-- AP11: every shipped sound file exists on disk
T("Shipped alert sounds exist", function()
    for _, s in ipairs(D.alertSounds) do
        if s.file then
            local rel = s.file:gsub("^Interface\\AddOns\\SanctumMini\\", ""):gsub("\\", "/")
            local h = io.open(rel, "rb"); assert(h, "missing " .. rel); h:close()
        end
    end
end)
-- AP13: debuff rows: class list, then ALL, kept tracked, then anything harmful on you now
T("DebuffWatchCandidates", function()
    local tracked = { { key = "Weakened Soul", harmful = true }, { key = "Curse of Agony", harmful = true },
                      { key = "Inner Fire" } }
    local rows = L.DebuffWatchCandidates(D.debuffWatch.PRIEST, D.debuffWatch.ALL, { ["Poison"] = 77, ["Weakened Soul"] = 1 }, tracked)
    local labels = {}
    for _, r in ipairs(rows) do labels[#labels + 1] = r.label; eq(r.harmful, true) end
    eq(table.concat(labels, ","), "Weakened Soul,Resurrection Sickness,Recently Bandaged,Curse of Agony,Poison")
    eq(rows[1].checked, true); eq(rows[2].checked, false); eq(rows[4].checked, true); eq(rows[5].icon, 77)
    eq(#L.DebuffWatchCandidates(nil, nil, nil, nil), 0, "nil inputs")
    -- the buff list never re-adds a tracked debuff as a buff
    local brows = L.BuffWatchCandidates(D.buffWatch.PRIEST, {}, {}, tracked)
    for _, r in ipairs(brows) do assert(r.key ~= "Curse of Agony", "debuff leaked into buff rows") end
end)
-- AP14: invalid inputs never error
T("AlertState: nil and short inputs", function()
    eq(#L.AlertState(nil, nil, 30), 0)
    eq(#L.AlertState({ { key = "A", alert = "missing" } }, {}, 30), 0, "no state for entry")
end)

print("== Logic: talents for every healing class")
local HEALERS = { "PRIEST", "DRUID", "PALADIN", "SHAMAN" }
for _, cls in ipairs(HEALERS) do
    local cd = ns.TalentData[cls]
    -- C1: the class has talent data at all (the planner showed "Priest only" before 0.5.0)
    T(cls .. ": has talent data", function()
        assert(cd, "no TalentData for " .. cls)
        assert(cd.builds and #cd.builds > 0, "no builds")
        eq(#cd.trees, 3)
    end)
    if cd then
        -- C2: every talent sits in a real tree and row, has a sane max, and its prerequisite exists in the same tree
        T(cls .. ": talent table well formed", function()
            local n = 0
            for abbr, t in pairs(cd.talents) do
                n = n + 1
                assert(t.tree >= 1 and t.tree <= 3, abbr .. " tree")
                assert(t.row >= 1 and t.row <= 7, abbr .. " row")
                assert(t.max >= 1 and t.max <= 5, abbr .. " max")
                if t.pre then
                    local p = cd.talents[t.pre]
                    assert(p, abbr .. " prerequisite " .. t.pre .. " missing")
                    eq(p.tree, t.tree, abbr .. " prerequisite in another tree")
                    assert(p.row <= t.row, abbr .. " prerequisite below it")
                end
            end
            assert(n >= 40, "only " .. n .. " talents")
        end)
        -- C3: talent names are unique, so reading spent ranks by name can't mix two talents up
        T(cls .. ": talent names unique", function()
            local seen = {}
            for abbr, t in pairs(cd.talents) do
                assert(not seen[t.name], t.name .. " used by " .. abbr .. " and " .. tostring(seen[t.name]))
                seen[t.name] = abbr
            end
        end)
        -- C4: every build is legal (row gates, maxed prerequisites, max ranks, <= 51 points)
        for _, b in ipairs(cd.builds) do
            T(cls .. " build legal: " .. b.key, function()
                local pts = L.ExpandBuild(b.order)
                local errs = L.ValidateBuild(pts, cd.talents, 10)
                eq(#errs, 0, table.concat(errs, "; "))
                assert(#pts <= 51)
            end)
            -- C5: the split shown in the planner title matches the real points per tree
            T(cls .. " build split: " .. b.key, function()
                local c = { 0, 0, 0 }
                for _, a in ipairs(L.ExpandBuild(b.order)) do c[cd.talents[a].tree] = c[cd.talents[a].tree] + 1 end
                eq(table.concat(c, "/"), b.split)
            end)
            -- C6: published text rules - sourced, no em or en dashes
            T(cls .. " build text: " .. b.key, function()
                assert(b.source and #b.source > 0, "no source")
                for _, f in ipairs({ b.label, b.source }) do
                    assert(not f:find("\226\128\147") and not f:find("\226\128\148"), "dash in: " .. f)
                end
            end)
        end
        -- C7: build keys unique and the default build exists
        T(cls .. ": build keys unique, default exists", function()
            local seen, hasDefault = {}, false
            for _, b in ipairs(cd.builds) do
                assert(not seen[b.key], "duplicate key " .. b.key); seen[b.key] = true
                if b.key == cd.defaultBuild then hasDefault = true end
            end
            eq(hasDefault, true, "defaultBuild " .. tostring(cd.defaultBuild))
        end)
        -- C8: every active talent is a real talent
        T(cls .. ": activeTalents exist", function()
            for _, a in ipairs(cd.activeTalents) do assert(cd.talents[a], a) end
        end)
        -- C9: every build maps to a template, and the template builds within the macro limit
        T(cls .. ": every build has a working sequence", function()
            local active = {}
            for _, a in ipairs(cd.activeTalents) do active[cd.talents[a].name] = a end
            for _, b in ipairs(cd.builds) do
                local tpl = cd.sequences[cd.buildSequence[b.key]]
                assert(tpl, b.key .. " has no sequence template")
                local seq = L.SequenceFromTemplate(tpl, L.ExpandBuild(b.order), active)
                assert(#seq.steps > 0, b.key .. " sequence is empty")
                local _, e = L.BuildSequenceMacros(seq)
                eq(#e, 0, b.key .. ": " .. table.concat(e, "; "))
            end
        end)
        -- C10: trainer table has level-1 spells and nothing past 60
        T(cls .. ": trainer levels sane", function()
            local ones = 0
            for spell, lvl in pairs(cd.trainer) do
                assert(lvl >= 1 and lvl <= 60, spell .. " level " .. lvl)
                if lvl == 1 then ones = ones + 1 end
            end
            assert(ones >= 2, "no level 1 spells")
        end)
    end
    -- C11: first-login default sequence exists for the class and fits the macro limit
    T(cls .. ": default sequence builds", function()
        local seq = D.defaultSequences[cls]
        assert(seq, "no default sequence")
        local m, e = L.BuildSequenceMacros(seq)
        eq(#e, 0, table.concat(e, "; ")); eq(#m, #seq.steps)
    end)
    -- C12: frames track at least one aura for every healer
    T(cls .. ": tracked auras present", function()
        assert(#(D.trackedAuras[cls] or {}) > 0, "no tracked auras")
    end)
end
-- C13: non-Priest classes carry their own tree letters for the planner
T("Tree tags for non-Priest healers", function()
    for _, cls in ipairs({ "DRUID", "PALADIN", "SHAMAN" }) do eq(#ns.TalentData[cls].treeTags, 3, cls) end
end)
-- C14: a level 25 Druid on the default build has Swiftmend planned, Wild Growth still future
T("Druid plan at 25", function()
    local cd = ns.TalentData.DRUID
    local plan = L.TalentPlan(L.ExpandBuild(cd.builds[1].order), 25, nil, 10)
    eq(plan.pointsNow, 16)
    local st = {}
    for _, r in ipairs(plan.rows) do st[r.abbr] = r.status end
    eq(st.Swiftm, "future", "Swiftmend is point 20, not yet planned")
    eq(st.GoN, "done"); eq(st.IRejuv, "future"); eq(st.WGrowth, "future")
end)
-- C15: Shaman Riptide is only reachable after Healing Way is maxed
T("Shaman Riptide needs Healing Way 3/3", function()
    local cd = ns.TalentData.SHAMAN
    local bad = "IHW*5 TidF*5 HFocus*3 WS NGrace TotF*2 MTT RT*2 HWay*2 NS RT Purif*5 Rip"
    eq(#L.ValidateBuild(L.ExpandBuild(bad), cd.talents) > 0, true)
end)
-- C16: Paladin seals in templates are once-per-target steps, never spammed every press
T("Paladin seals are dot steps", function()
    for _, tpl in pairs(ns.TalentData.PALADIN.sequences) do
        for _, s in ipairs(tpl.steps) do
            if s[1]:find("^Seal of") then eq(s[2], "dot", s[1]) end
        end
        for _, l in ipairs(tpl.keyPress) do assert(not l:find("Seal of"), "seal in keyPress") end
    end
end)

print("== Smoke: load all files against a mocked WoW API")
---------------------------------------------------------------------------
local function mockEnv()
    local env = setmetatable({}, { __index = _G })
    local events = {}
    local frames = {}
    local function newObj(kind, name)
        local o = { _attrs = {}, _shown = true, _kind = kind, _scripts = {} }
        local mt = {}
        mt.__index = function(t, k)
            local fixed = {
                GetAttribute = function(self, a) return self._attrs[a] end,
                SetAttribute = function(self, a, v) self._attrs[a] = v end,
                IsShown = function(self) return self._shown end,
                Show = function(self) self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end,
                Hide = function(self)
                    local was = self._shown
                    self._shown = false
                    if was and self._scripts.OnHide then self._scripts.OnHide(self) end   -- like the client
                end,
                SetShown = function(self, v) if v then self:Show() else self:Hide() end end,
                GetWidth = function(self) return self._w or 120 end, GetHeight = function(self) return self._h or 30 end,
                SetWidth = function(self, w) self._w = w end,
                SetHeight = function(self, h) self._h = h end,
                -- 6 px per character; wraps when a width is set (0 = unwrapped)
                GetStringWidth = function(self) return #(self._text or "") * 6 end,
                GetStringHeight = function(self)
                    local tw = #(self._text or "") * 6
                    if self._w and self._w > 0 and tw > self._w then return 13 * math.ceil(tw / self._w) end
                    return 13
                end,
                GetFrameLevel = function() return 1 end,
                GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end,
                GetText = function(self) return self._text or "" end,
                SetText = function(self, v) self._text = v end,
                HasFocus = function() return false end,
                GetChecked = function(self) return self._checked or false end,
                SetChecked = function(self, v) self._checked = v and true or false end,
                SetScript = function(self, s, f) self._scripts[s] = f end,
                GetScript = function(self, s) return self._scripts[s] end,
                GetEffectiveScale = function() return 1 end,
                HookScript = function(self, s, f) self._scripts[s] = f end,
                RegisterEvent = function(self, e) events[e] = self end,
                -- like the client: the frame gets e only for that unit (recorded as "e:unit")
                RegisterUnitEvent = function(self, e, u1, u2)
                    events[e .. ":" .. tostring(u1)] = self
                    if u2 then events[e .. ":" .. tostring(u2)] = self end
                end,
                CreateTexture = function() return newObj("Texture") end,
                CreateFontString = function() return newObj("FontString") end,
            }
            if fixed[k] then return fixed[k] end
            if type(k) == "string" and k:match("^%u") then return function() end end
            return nil
        end
        setmetatable(o, mt)
        if name then env[name] = o end
        frames[#frames + 1] = o
        return o
    end
    env.CreateFrame = function(kind, name, parent) local o = newObj(kind, name); o._parent = parent; return o end
    env.UIParent = newObj("Frame")
    env.GameTooltip = newObj("GameTooltip")
    env.GameTooltip_SetDefaultAnchor = function() end
    env.UISpecialFrames = {}
    env.tinsert = table.insert
    env.SlashCmdList = {}
    env.print = function() end
    env.InCombatLockdown = function() return false end
    env.UnitAffectingCombat = function() return false end
    env.UnitClass = function() return "Priest", "PRIEST" end
    env.UnitLevel = function() return 20 end
    env.UnitExists = function(u) return u == "player" end
    env.UnitName = function() return "Haruspex" end
    env.UnitHealth = function() return 800 end
    env.UnitHealthMax = function() return 1000 end
    env.UnitPowerType = function() return 0 end
    env.UnitPower = function() return 500 end
    env.UnitPowerMax = function() return 1000 end
    env.UnitIsDeadOrGhost = function() return false end
    env.UnitIsGhost = function() return false end
    env.UnitIsConnected = function() return true end
    env.UnitGUID = function(u) return u end
    env.UnitThreatSituation = function() return 0 end
    env.UnitInRange = function() return true, true end
    env.IsInInstance = function() return false, "none" end
    env.GetInventoryItemLink = function(_, slot) if slot == 5 then return "|Hitem:123:0:0|h[Robe]|h" end end
    env.GetInventoryItemDurability = function() return 40, 50 end
    env.GetItemInfo = function() return "x", "y", 2, 22, 17 end
    env.GetItemCount = function() return 3 end
    env.GetContainerNumFreeSlots = function() return 5, 0 end
    env.GetNumSpellTabs = function() return 1 end
    env.GetSpellTabInfo = function() return "General", nil, 0, 3 end
    local book = { "Lesser Heal", "Renew", "Power Word: Fortitude" }
    env.GetSpellBookItemName = function(i) return book[i] end
    env.GetSpellBookItemInfo = function() return "SPELL" end
    env.GetBuildInfo = function() return "1.60.1", "70205", "", 16001 end
    env.RegisterUnitWatch = function() end
    env.UnregisterUnitWatch = function() end
    env.SecureHandlerWrapScript = function() end
    env.ClearOverrideBindings = function() end
    env.SetOverrideBindingClick = function(_, _, key, btn) env._bound = key .. ">" .. btn end
    env.GetCVarBool = function() return false end
    env.C_Timer = { After = function(_, fn) fn() end }
    env.RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 } }
    env.ChatFontNormal = {}
    env.Minimap = newObj("Frame")
    env.GetCursorPosition = function() return 0, 0 end
    env.IsShiftKeyDown = function() return env._shift end
    env.HideUIPanel = function() end
    env.Settings = { RegisterCanvasLayoutCategory = function() return {} end, RegisterAddOnCategory = function() env._settings = true end }
    env.GetSpellBookItemTexture = function() return "icon" end
    env.IsPassiveSpell = function(i) return i == 99 end
    -- Secret-value simulation: arithmetic / ordering on these raises, like Forever.
    local SECRET_MT = {
        __add = function() error("attempt to perform arithmetic on a secret number value") end,
        __sub = function() error("attempt to perform arithmetic on a secret number value") end,
        __div = function() error("attempt to perform arithmetic on a secret number value") end,
        __mul = function() error("attempt to perform arithmetic on a secret number value") end,
        __lt = function() error("attempt to compare a secret value") end,
        __le = function() error("attempt to compare a secret value") end,
        __concat = function() error("attempt to concatenate a secret value") end,
    }
    env.secret = function(v) return setmetatable({ v = v }, SECRET_MT) end
    env.issecretvalue = function(v) return type(v) == "table" and getmetatable(v) == SECRET_MT end
    env.GetNumTalentTabs = function() return 2 end
    env.GetNumTalents = function() return 1 end
    env.GetTalentInfo = function(tab) if tab == 2 then return "Improved Renew", nil, 1, 2, 3, 3 end return "Wand Specialization", nil, 1, 2, 0, 2 end
    env.IsControlKeyDown = function() return false end
    env.date = os.date
    env.time = os.time
    env.GetTime = function() return 1000.25 end
    env._events = events
    return env
end

local env = mockEnv()
local sns = {}
T("All files load in TOC order", function()
    for line in io.lines((function() for _, f in ipairs({"SanctumMini_Camelot.toc", "Sanctum_Camelot.toc", "Sanctum.toc"}) do local h = io.open(f); if h then h:close(); return f end end end)()) do
        if line:match("%.lua$") then
            local chunk = assert(loadfile(line))
            setfenv(chunk, env)
            chunk("Sanctum", sns)
        end
    end
end)
local function fire(event, ...)
    for _, fn in ipairs(sns.handlers[event] or {}) do fn(event, ...) end
    -- Unit-scoped handlers (ns.OnUnit) get the event only for their own unit, like the client.
    local unit = ...
    local byUnit = sns.unitHandlers and sns.unitHandlers[event]
    if byUnit and unit ~= nil then
        for _, fn in ipairs(byUnit[unit] or {}) do fn(event, ...) end
    end
end
-- BuffWatch (0.7.1+) only sets BW.dirty on UNIT_AURA and updates on its next OnUpdate frame.
-- fireAura = fire the event, then run that one frame tick (0.01 s: well under the 0.5 s timer,
-- so only the dirty flag can cause an Update).
local function tickBW(dt)
    local drv = sns.BuffWatch and sns.BuffWatch.driver
    if drv then drv._scripts.OnUpdate(drv, dt or 0.01) end
end
local function fireAura(unit) fire("UNIT_AURA", unit); tickBW() end
env.SanctumDB = { goals = { enchantFromLevel = 20 } }   -- a 0.5.0 user who had set 20
T("ADDON_LOADED creates saved vars with priest kit", function()
    fire("ADDON_LOADED", "Sanctum")
    eq(env.SanctumDB.goals.enchantFromLevel, 15, "0.5.1 lowers enchant checks to 15 once")
    eq(env.SanctumDB.goals.enchant15, true)
    eq(env.SanctumCharDB.bindings["2"], "Renew")
    eq(env.SanctumCharDB.sequence.name, "Priest levelling DPS")
end)
T("PLAYER_LOGIN builds frames, bindings, sequence, goals", function()
    fire("PLAYER_LOGIN")
    eq(#sns.Frames.buttons, 5)
    local b = sns.Frames.buttons[1]
    eq(b:GetAttribute("unit"), "player")
    eq(b:GetAttribute("spell1"), "Lesser Heal")
    eq(b:GetAttribute("spell2"), "Renew")
    eq(b:GetAttribute("shift-spell3"), "Power Word: Fortitude")
    -- mock spellbook has no attack spells: only the !Shoot step is active
    eq(sns.Sequence.count, 1)
    eq(env.SanctumSeqButton:GetAttribute("sanc-n"), 1)
end)
T("Learning a spell re-applies bindings", function()
    env.GetSpellTabInfo = function() return "General", nil, 0, 4 end
    env.GetSpellBookItemName = function(i) return ({ "Lesser Heal", "Renew", "Power Word: Fortitude", "Heal" })[i] end
    fire("SPELLS_CHANGED")
    eq(sns.Frames.buttons[1]:GetAttribute("spell1"), "Heal")
end)
T("Unit events and test mode run", function()
    fire("UNIT_HEALTH", "player"); fire("UNIT_AURA", "player"); fire("GROUP_ROSTER_UPDATE")
    env.SlashCmdList.SANCTUM("test"); env.SlashCmdList.SANCTUM("test")
end)
-- G1: the goals panel widens to fit long lines, caps at 420 and wraps beyond that
T("Goals panel fits its text", function()
    local G2 = sns.Goals
    G2.Draw({ { title = "Consumables", status = 1, items = {
        { text = "Healing Potion: 6, lower tier - upgrade to Healing Potion", status = 1 } } } }, 1)
    local w = G2.frame:GetWidth()
    assert(w > 260 and w <= 420, "width " .. w)
    local fs = G2.frame.lines[2]
    assert(10 + fs:GetStringWidth() + 10 <= w + 1, "line fits inside the panel")
    G2.Draw({ { title = "Gear", status = 2, items = {
        { text = string.rep("x", 120), status = 2 } } } }, 2)
    eq(G2.frame:GetWidth(), 420, "capped")
    assert(G2.frame:GetHeight() >= 8 + 24 + 13 * 2, "wrapped line adds height")
    G2.Draw({ { title = "Gear", status = 0, items = {} } }, 0)
    eq(G2.frame:GetWidth(), 260, "shrinks back")
end)
-- G2: the X, the slash command and the Options tick always agree
T("Goals close button syncs Options checkbox", function()
    env.SlashCmdList.SANCTUM("")   -- open options
    local O = sns.Options
    assert(O.frame and O.frame:IsShown(), "options open")
    local goalsCb = O.frame.checks[5].cb   -- 5th Display option is "Goals panel"
    sns.Goals.SetShown(true)
    eq(goalsCb:GetChecked(), true)
    -- the panel's X
    sns.Goals.frame.closeButton:GetScript("OnClick")()
    eq(env.SanctumDB.goals.shown, false); eq(sns.Goals.frame:IsShown(), false)
    eq(goalsCb:GetChecked(), false, "tick cleared while Options is open")
    -- slash toggle back on updates the tick too
    env.SlashCmdList.SANCTUM("goals")
    eq(sns.Goals.frame:IsShown(), true); eq(goalsCb:GetChecked(), true)
    -- the checkbox setter is explicit, never inverts
    sns.Goals.SetShown(true)
    eq(sns.Goals.frame:IsShown(), true, "setting true twice stays shown")
    sns.Goals.SetShown(false); sns.Goals.SetShown(false)
    eq(sns.Goals.frame:IsShown(), false, "setting false twice stays hidden")
    sns.Goals.SetShown(true)
end)
T("Slash: options, goals, bind, probe, help", function()
    env.SlashCmdList.SANCTUM("")
    env.SlashCmdList.SANCTUM("goals"); env.SlashCmdList.SANCTUM("goals")
    env.SlashCmdList.SANCTUM("bind f")
    eq(env._bound, "F>SanctumSeqButton")
    eq(env.SanctumCharDB.seqKey, "F")
    env.SlashCmdList.SANCTUM("probe"); env.SlashCmdList.SANCTUM("seq"); env.SlashCmdList.SANCTUM("help")
    env.SlashCmdList.SANCTUM("lock"); env.SlashCmdList.SANCTUM("defaults")
end)
T("Combat queue defers protected work", function()
    local inCombat = true
    env.InCombatLockdown = function() return inCombat end
    env.SanctumCharDB.bindings["1"] = "Renew"
    sns.Frames.ApplyBindings()
    eq(sns.Frames.buttons[1]:GetAttribute("spell1"), "Heal", "unchanged in combat")
    inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    eq(sns.Frames.buttons[1]:GetAttribute("spell1"), "Renew", "applied after combat")
end)

T("Spellbook scan builds sorted castable list", function()
    local names = {}
    for _, sp in ipairs(sns.spellList) do names[#names + 1] = sp.name end
    eq(table.concat(names, ","), "Heal,Lesser Heal,Power Word: Fortitude,Renew")
end)
T("Minimap button and Settings entry created", function()
    assert(env.SanctumMinimapButton, "minimap button")
    eq(env._settings, true)
    env.SlashCmdList.SANCTUM("minimap"); eq(env.SanctumDB.minimap.shown, false)
    env.SlashCmdList.SANCTUM("minimap"); eq(env.SanctumDB.minimap.shown, true)
end)
T("Lock/unlock via SetLocked", function()
    env.SlashCmdList.SANCTUM("unlock"); eq(env.SanctumDB.frames.locked, false)
    sns.Frames.SetLocked(true); eq(env.SanctumDB.frames.locked, true)
end)
T("Spell picker: pick, filter, shift-click fallback, clear", function()
    sns.Options.frame:Show()
    local captured
    sns.Options.OpenPicker(env.UIParent, "Left", function(item, shift) captured = { item, shift } end)
    local p = sns.Options.picker
    eq(#p.items, 3 + 4, "3 specials + 4 spells")
    p.filter:SetText("ren"); p:Fill()
    eq(#p.items, 1); eq(p.items[1].value, "Renew")
    p.rows[1]._scripts.OnClick(p.rows[1])
    eq(captured[1].value, "Renew")
    local row = sns.Options.frame.rows[3]
    row.pick({ value = "Heal", spell = true }, false)
    eq(env.SanctumCharDB.bindings["3"], "Heal")
    row.pick({ value = "Lesser Heal", spell = true }, true)
    eq(env.SanctumCharDB.bindings["3"], "Heal|Lesser Heal", "shift appends fallback")
    eq(sns.Frames.buttons[1]:GetAttribute("spell3"), "Heal", "applied to frames")
    row.pick({ value = "@target" }, true)
    eq(env.SanctumCharDB.bindings["3"], "@target", "special replaces even with shift")
    row.pick({ value = "" }, false)
    eq(env.SanctumCharDB.bindings["3"], "")
    eq(sns.Frames.buttons[1]:GetAttribute("type3"), nil, "cleared")
end)
T("Options refresh with picker icons does not error", function()
    sns.Options.Refresh()
end)

T("Secret UnitPower/UnitHealth/range do not error (Forever)", function()
    local errs = {}
    local oldPrint = sns.Print
    sns.Print = function(fmt, ...) errs[#errs + 1] = string.format(fmt, ...) end
    env.UnitPower = function() return env.secret(400) end
    env.UnitHealth = function() return env.secret(700) end
    env.UnitThreatSituation = function() return env.secret(3) end
    env.UnitExists = function(u) return u == "player" or u == "party1" end
    env.UnitInRange = function() return env.secret(true), env.secret(true) end
    env.C_Spell = { IsSpellInRange = function() return env.secret(false) end }
    local b = sns.Frames.buttons[2]
    local alphaSecret
    b.SetAlphaFromBoolean = function(_, v) alphaSecret = v end
    sns.Frames.UpdateUnit(sns.Frames.buttons[1])
    sns.Frames.UpdateUnit(b); sns.Frames.UpdateAuras(b); sns.Frames.UpdateBorder(b); sns.Frames.UpdateRange(b)
    sns.Print = oldPrint
    eq(#errs, 0, table.concat(errs, " | "))
    assert(env.issecretvalue(alphaSecret), "range went through SetAlphaFromBoolean")
    env.C_Spell = nil
end)
T("Talent planner opens, reads talents, cycles builds", function()
    env.SlashCmdList.SANCTUM("talents")
    local f = sns.Talents.frame
    assert(f and f:IsShown())
    local plan = sns.Talents.Plan()
    eq(plan.pointsNow, 11, "level 20 mock")
    eq(plan.rows[1].actual, 3, "Improved Renew read from GetTalentInfo")
    local first = sns.Talents.CurrentBuild().key
    sns.Talents.Refresh()
end)
-- S1: the planner renders for every healing class with its own tree letters,
-- and a non-healer gets the healing-classes message, not "Priest only"
T("Talent planner renders for every healer, explains non-healers", function()
    local f = sns.Talents.frame
    local oldClass, oldBuild = sns.class, sns.cdb.talentBuild
    sns.cdb.talentBuild = nil
    for cls, tag in pairs({ DRUID = "R|r", PALADIN = "H|r", SHAMAN = "R|r" }) do
        sns.class = cls
        sns.Talents.Refresh()
        local b = sns.Talents.CurrentBuild()
        eq(b.key, ns.TalentData[cls].defaultBuild, cls)
        local row = f.rows[1]:GetText()
        assert(row and row:find(tag, 1, true), cls .. " row: " .. tostring(row))
    end
    sns.class = "WARRIOR"
    sns.Talents.Refresh()
    local src = f.source:GetText()
    assert(src:find("healing classes"), src)
    assert(not src:find("Priest only"), src)
    sns.class, sns.cdb.talentBuild = oldClass, oldBuild
    sns.Talents.Refresh()
end)
T("Level-up prints next talent", function()
    local msgs = {}
    local oldPrint = sns.Print
    sns.Print = function(fmt, ...) msgs[#msgs + 1] = string.format(fmt, ...) end
    fire("PLAYER_LEVEL_UP", 16)
    sns.Print = oldPrint
    assert(msgs[1] and msgs[1]:find("Holy Specialization 4/5"), tostring(msgs[1]))
end)
T("Sequence holds back unknown spells and announces when learned", function()
    env.SanctumCharDB.sequence = sns.Copy(sns.Data.defaultSequences.PRIEST)
    sns.Sequence.Build()
    local w = table.concat(sns.Sequence.waiting, ",")
    assert(w:find("Mind Flay"), w)
    local msgs = {}
    local oldPrint = sns.Print
    sns.Print = function(fmt, ...) msgs[#msgs + 1] = string.format(fmt, ...) end
    env.GetSpellTabInfo = function() return "General", nil, 0, 5 end
    env.GetSpellBookItemName = function(i) return ({ "Lesser Heal", "Renew", "Power Word: Fortitude", "Heal", "Mind Flay" })[i] end
    fire("SPELLS_CHANGED")
    sns.Print = oldPrint
    local found = false
    for _, m in ipairs(msgs) do if m:find("Mind Flay is now active") then found = true end end
    assert(found, table.concat(msgs, " | "))
end)

T("Blocked aura reads stop quietly", function()
    env.C_UnitAuras = { GetAuraDataByIndex = function() error("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'Sanctum'") end }
    local n = 0
    sns.C.ForEachAura("party1", "HELPFUL", function() n = n + 1 end)
    eq(n, 0); assert((sns.C.auraBlocked or 0) >= 1)
    env.C_UnitAuras = nil
end)

T("Resize grip drags bar size, blocked in combat", function()
    local g = sns.Frames.grip
    assert(g, "grip exists")
    local cx, cy = 100, 100
    env.GetCursorPosition = function() return cx, cy end
    g._scripts.OnMouseDown(g)
    cx, cy = 150, 50   -- +50 wide, 50 down over 5 bars = +10 high
    g._scripts.OnUpdate(g, 0.2)
    g._scripts.OnMouseUp(g)
    eq(env.SanctumDB.frames.width, 180); eq(env.SanctumDB.frames.height, 50)
    env.InCombatLockdown = function() return true end
    g._scripts.OnMouseDown(g)
    eq(g._scripts.OnUpdate, nil, "no drag in combat")
    env.InCombatLockdown = function() return false end
end)

T("Grip follows the last visible bar (solo)", function()
    local F = sns.Frames
    for i = 2, 5 do F.buttons[i]._shown = false end
    local n, last = F.VisibleBars()
    eq(n, 1); eq(last, F.buttons[1])
    for i = 2, 3 do F.buttons[i]._shown = true end
    n, last = F.VisibleBars()
    eq(n, 3); eq(last, F.buttons[3])
    F.PlaceGrip()
    for i = 4, 5 do F.buttons[i]._shown = true end
end)

T("Step rows: add, cycle target, move, remove", function()
    sns.Options.frame:Show()
    env.SanctumCharDB.sequence.steps = { "/cast [harm,nodead] Mind Blast" }
    sns.Options.RefreshSteps()
    local f = sns.Options.frame
    -- add Power Word: Shield via the + Add step picker
    local onPick
    local orig = sns.Options.OpenPicker
    sns.Options.OpenPicker = function(a, t, fn, ns2) onPick = fn; eq(ns2, true, "no specials for steps"); orig(a, t, fn, ns2) end
    f.stepAdd._scripts.OnClick(f.stepAdd)
    onPick({ value = "Power Word: Shield" })
    sns.Options.OpenPicker = orig
    local st = env.SanctumCharDB.sequence.steps
    eq(#st, 2); eq(st[2], "/cast [@player] Power Word: Shield", "helpful spell defaults to On me")
    -- cycle target mode on row 2: self -> heal
    local row2 = f.stepRows[2]
    eq(row2.modeKey, "self")
    row2.mode._scripts.OnClick(row2.mode)
    eq(st[2], "/cast [@mouseover,help,nodead][@player] Power Word: Shield")
    -- move row 2 up
    local up
    for _, c in ipairs({}) do end
    st[1], st[2] = st[2], st[1]; sns.Options.RefreshSteps()
    eq(f.stepRows[1].spell, "Power Word: Shield")
    -- remove via table and rebuild
    table.remove(st, 1); sns.Options.RefreshSteps()
    eq(#st, 1); eq(f.stepRows[2]._shown, false)
end)

T("Build default loads the right sequence; notices fire once", function()
    env.SanctumCharDB.talentBuild = "holy_dungeon"
    local seq = sns.Talents.DefaultSequence()
    eq(seq.name, "Holy levelling")
    for _, l in ipairs(seq.steps) do assert(not l:find("Mind Flay")) end
    env.SanctumCharDB.sequence = { name = "x", keyPress = {}, steps = { "/cast [harm,nodead] Mind Flay" }, postMacro = {} }
    env.GetSpellTabInfo = function() return "General", nil, 0, 1 end
    env.GetSpellBookItemName = function() return "Lesser Heal" end
    fire("SPELLS_CHANGED")
    local msgs = {}
    local oldPrint = sns.Print
    sns.Print = function(fmt, ...) msgs[#msgs + 1] = string.format(fmt, ...) end
    sns.Talents.ResetNotices()
    sns.Talents.CheckAndNotify(); sns.Talents.CheckAndNotify()
    sns.Print = oldPrint
    local n = 0
    for _, m in ipairs(msgs) do if m:find("Mind Flay is a Shadow talent") then n = n + 1 end end
    eq(n, 1, "told exactly once: " .. table.concat(msgs, " | "))
    sns.Options.RefreshSteps()
    assert(sns.Options.frame.stepRows[1].name:GetText():find("not in build"))
end)

T("Cast log records presses, casts, fails, errors and persists", function()
    env.SanctumCharDB.seqLog = {}
    env.C_Spell = { GetSpellName = function(id) return ({ [589] = "Shadow Word: Pain", [5019] = "Shoot" })[id] end }
    sns.Sequence.stepLabels = { "Shadow Word: Pain", "Shoot" }
    env.SanctumSeqButton.SanctumOnStep(env.SanctumSeqButton, 1)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 589)
    fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "g", 589)
    env.SanctumSeqButton.SanctumOnStep(env.SanctumSeqButton, 2)
    fire("UI_ERROR_MESSAGE", 51, "Spell is not ready yet.")
    fire("UNIT_SPELLCAST_FAILED", "player", "g", 5019)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 5019)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 5019)
    local log = env.SanctumCharDB.seqLog
    eq(#log, 6, "party cast ignored, wand shots collapsed")
    eq(log[1].kind, "press"); eq(log[1].spell, "Shadow Word: Pain")
    eq(log[2].kind, "cast")
    eq(log[4].kind, "error"); eq(log[4].reason, "Spell is not ready yet.")
    eq(log[6].count, 2)
    env.SlashCmdList.SANCTUM("log")
    assert(sns.Sequence.logFrame:IsShown())
    env.C_Spell = nil
end)

T("Priority mode builds a single macro and logs as priority", function()
    env.time = os.time
    env.SanctumCharDB.sequence = { name = "p", keyPress = {}, steps = { "/cast [harm,nodead] !Shoot", "/cast [harm,nodead] !Shoot" }, postMacro = {}, mode = "priority" }
    sns.Sequence.Build()
    eq(env.SanctumSeqButton:GetAttribute("sanc-n"), 1)
    assert(env.SanctumSeqButton:GetAttribute("sanc-m1"):find("Shoot\n/cast"), "both steps in one macro")
    eq(sns.Sequence.stepLabels[1], "priority (first usable)")
    env.SanctumCharDB.sequence.mode = "sequential"
    sns.Sequence.Build()
    eq(env.SanctumSeqButton:GetAttribute("sanc-n"), 2)
end)


print("== Smoke: training scan and buff watch (0.6.0)")
T("Trainer visit is cached and the goals panel lists the ready rank", function()
    env.UnitLevel = function() return 20 end
    local svc = {
        { "Renew", "Rank 3", "available", 20, 1000 },
        { "Heal", "Rank 2", "unavailable", 22, 1500 },
        { "Staves", "", "available", 1, 1000 },
    }
    local filters = { available = 1, unavailable = 0 }
    env.GetNumTrainerServices = function() return #svc end
    env.GetTrainerServiceInfo = function(i)
        local s = svc[i]
        if s[3] == "unavailable" and filters.unavailable == 0 then return nil end
        return s[1], s[2], s[3]
    end
    env.GetTrainerServiceLevelReq = function(i) return svc[i][4] end
    env.GetTrainerServiceCost = function(i) return svc[i][5] end
    env.GetTrainerServiceTypeFilter = function(t) return filters[t] end
    env.SetTrainerServiceTypeFilter = function(t, v) filters[t] = v end
    env.IsTradeskillTrainer = function() return false end
    fire("TRAINER_SHOW")
    local c = env.SanctumCharDB.trainer
    assert(c and c.services, "cached")
    eq(#c.services, 2, "weapon skill dropped"); eq(c.services[2].name, "Heal", "unavailable read too")
    eq(filters.unavailable, false, "player's filter put back (0.9.7: filters are set with true/false)")
    sns.Goals.SetShown(true)
    local snap = sns.Goals.Snapshot()
    local sec = sns.Logic.EvaluateTraining(snap, sns.Data.goals, "PRIEST")
    eq(sec.items[1].text, "Trainer: Renew (Rank 3) - level 20")
    -- the panel draws it
    sns.Goals.Refresh()
    local seen = false
    for _, fs in ipairs(sns.Goals.frame.lines) do if fs:GetText():find("Renew %(Rank 3%)") then seen = true end end
    assert(seen, "Training line drawn")
    -- a profession trainer never overwrites the cache
    env.IsTradeskillTrainer = function() return true end
    svc = {}
    fire("TRAINER_SHOW")
    eq(#env.SanctumCharDB.trainer.services, 2)
    env.IsTradeskillTrainer = function() return false end
end)

T("Buff watch: pick from dropdown, icon shows, flashes when missing", function()
    local BWm = sns.BuffWatch
    assert(BWm.ready and BWm.holder, "buff watch started")
    eq(BWm.holder:IsShown(), false, "nothing tracked, nothing shown")
    -- the aura API: Inner Fire up for 10 minutes
    local auras = { { name = "Inner Fire", icon = 135926, expirationTime = 1600.25 } }
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, filter) if filter == "HELPFUL" then return auras[i] end end }
    env.SlashCmdList.SANCTUM("buffs")
    local m = BWm.menu
    assert(m and m:IsShown(), "dropdown open")
    local row
    for _, r in ipairs(m.rows) do if r.row and r.row.key == "Inner Fire" then row = r end end
    assert(row, "Inner Fire offered (currently on you)")
    row:SetChecked(true); row:GetScript("OnClick")(row)
    eq(env.SanctumCharDB.buffWatch.list[1].key, "Inner Fire")
    eq(BWm.holder:IsShown(), true)
    local icon = BWm.icons[1]
    eq(icon:IsShown(), true); eq(icon.state.up, true); eq(icon.time:GetText(), "10m")
    eq(BWm.flashing, false)
    -- it falls off -> missing, flashing
    auras = {}
    fireAura("player")
    eq(icon.state.up, false); eq(BWm.flashing, true); eq(icon.time:GetText(), "")
    -- party aura events never touch it
    auras = { { name = "Inner Fire", icon = 135926, expirationTime = 1600.25 } }
    fireAura("party1")
    eq(icon.state.up, false, "party1 aura ignored")
    fireAura("player")
    eq(icon.state.up, true)
    -- hide while up
    env.SanctumCharDB.buffWatch.hideWhileUp = true
    BWm.Update()
    eq(BWm.holder:IsShown(), false, "all up and hidden")
    env.SanctumCharDB.buffWatch.hideWhileUp = false
    -- combat block: an unreadable aura list keeps the last state instead of flashing
    env.C_UnitAuras = { GetAuraDataByIndex = function() error("Auras cannot be accessed when secret") end }
    BWm.Update()
    eq(icon.state.up, true, "blocked read keeps last known state")
    -- untick (rows re-sort once something is tracked, so find it again)
    for _, r in ipairs(m.rows) do if r.row and r.row.key == "Inner Fire" then row = r end end
    eq(row:GetChecked(), true, "shown ticked")
    row:SetChecked(false); row:GetScript("OnClick")(row)
    eq(#env.SanctumCharDB.buffWatch.list, 0); eq(BWm.holder:IsShown(), false)
    m:Hide()
    env.C_UnitAuras = nil
end)

-- IM6: the Forever case end to end: GetWeaponEnchantInfo says no, the tooltip says Rockbiter
T("Buff watch: weapon imbue read from tooltip, then cast timer", function()
    local BWm = sns.BuffWatch
    local cdb = env.SanctumCharDB.buffWatch
    local saved = cdb.list
    cdb.list = { { key = "Weapon imbue", label = "Weapon imbue (main hand)", weapon = true } }
    env.GetWeaponEnchantInfo = function() return false, nil end
    local lines = { { leftText = "Worn Mace" }, { leftText = "Rockbiter 3 (59 min)" } }
    env.C_TooltipInfo = { GetInventoryItem = function() return { lines = lines } end }
    BWm.Update()
    eq(BWm.icons[1].state.up, true, "tooltip line -> up")
    eq(BWm.icons[1].state.remaining, 3540)
    eq(BWm.weaponSources.result, "up via tooltip")
    -- the imbue wears off: tooltip still readable, no line -> missing
    lines = { { leftText = "Worn Mace" } }
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "readable tooltip without imbue -> missing")
    -- tooltip unreadable: your Rockbiter cast starts the timer
    env.C_TooltipInfo = nil
    env.C_Spell = env.C_Spell or {}
    local oldName = env.C_Spell.GetSpellName
    env.C_Spell.GetSpellName = function(id) if id == 8017 then return "Rockbiter Weapon" end return "Other" end
    fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "g", 8017)
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "a party member's cast is ignored")
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 8017)
    BWm.Update()
    eq(BWm.icons[1].state.up, true, "own cast -> up via timer")
    eq(BWm.weaponSources.result, "up via cast timer")
    -- probe prints the weapon lines without erroring
    env.SlashCmdList.SANCTUM("probe")
    env.C_Spell.GetSpellName = oldName
    env.GetWeaponEnchantInfo = nil
    cdb.imbueCastAt, cdb.imbueItem, cdb.imbueSecs = nil, nil, nil
    cdb.list = saved
    BWm.Update()
end)

T("Buff watch sits above your bar, below it when you're at the bottom", function()
    local BWm, Fr = sns.BuffWatch, sns.Frames
    local where
    BWm.holder.SetPoint = function(_, p, rel, rp, x, y) where = { p, rel, rp, x, y } end
    env.SanctumDB.frames.showSelfFirst = true; Fr.Layout()
    eq(where[1], "BOTTOMLEFT"); eq(where[2], Fr.byUnit.player)
    Fr.SetLocked(false); eq(where[5], 19, "clears the drag header when unlocked")
    Fr.SetLocked(true); eq(where[5], 3)
    env.SanctumDB.frames.showSelfFirst = false; Fr.Layout()
    eq(where[1], "TOPLEFT"); eq(where[3], "BOTTOMLEFT")
    env.SanctumDB.frames.showSelfFirst = true; Fr.Layout()
end)

T("Options has a Buff watch button that opens the window", function()
    sns.Options.frame:Show()
    local b = sns.Options.frame.buffWatchButton
    assert(b, "button"); b:GetScript("OnClick")(b)
    assert(sns.BuffWatch.menu:IsShown())
    sns.Options.frame:GetScript("OnHide")()
    eq(sns.BuffWatch.menu:IsShown(), true, "a separate window: closing Options leaves it open")
    sns.BuffWatch.menu:Hide()
end)

T("Buff watch window moves by its title bar and reopens where it was left", function()
    local BWm = sns.BuffWatch
    env.SlashCmdList.SANCTUM("buffs")
    local m = BWm.menu
    assert(m.titleBar, "title bar")
    eq(env.SanctumCharDB.buffWatch.menuPos, nil, "never moved")
    m.titleBar:GetScript("OnDragStart")(m.titleBar)
    m.titleBar:GetScript("OnDragStop")(m.titleBar)
    local pos = env.SanctumCharDB.buffWatch.menuPos
    eq(pos.point, "CENTER"); eq(pos.x, 0); eq(pos.y, 0)
    local placed
    local oldSetPoint = m.SetPoint
    m.SetPoint = function(_, p, rel, rp, x, y) placed = { p, rel, rp, x, y } end
    m:Hide(); env.SlashCmdList.SANCTUM("buffs")
    eq(placed[1], "CENTER"); eq(placed[2], env.UIParent, "anchored to the screen, not the Options button")
    m.SetPoint = oldSetPoint
    m:Hide()
end)

print("== Smoke: alert panel (0.7.0)")
local function findRow(m, key, harmful)
    for _, r in ipairs(m.rows) do
        if r.row and r.row.key == key and (r.row.harmful and true or false) == (harmful and true or false) then return r end
    end
end
env._sounds = {}
env.PlaySoundFile = function(path) env._sounds[#env._sounds + 1] = path; return true end
env.PlaySound = function(kit) env._sounds[#env._sounds + 1] = kit; return true end

-- SM1: an upgraded character gets a locked, hidden panel: nothing appears until opted in
T("Alert panel: defaults after upgrade, locked and hidden", function()
    local p = env.SanctumCharDB.buffWatch.panel
    eq(p.locked, true); eq(p.size, 44); eq(p.sound, "trombone"); eq(p.warnSecs, 30); eq(p.soundFile, nil, "no own-file setting")
    assert(sns.BuffWatch.panel, "panel built")
    eq(sns.BuffWatch.panel:IsShown(), false)
end)

-- SM2: a buff moved to the panel: first use unlocks for placing, then flashes when it falls off
T("Alert panel: buff on 'Panel: gone' flashes red when it falls off, one sound", function()
    local BWm = sns.BuffWatch
    local p = env.SanctumCharDB.buffWatch.panel
    local auras = { { name = "Inner Fire", icon = 135926, expirationTime = 1600.25 } }
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, filter) if filter == "HELPFUL" then return auras[i] end end }
    env.SlashCmdList.SANCTUM("buffs")
    local m = BWm.menu
    local row = findRow(m, "Inner Fire")
    row:SetChecked(true); row:GetScript("OnClick")(row)
    row = findRow(m, "Inner Fire")
    eq(row.mode:IsShown(), true, "mode button shows once ticked"); eq(row.mode.text:GetText(), "Bar")
    eq(BWm.icons[1]:IsShown(), true, "starts on the bar")
    row.mode:GetScript("OnClick")(row.mode)
    eq(env.SanctumCharDB.buffWatch.list[1].alert, "missing")
    eq(findRow(m, "Inner Fire").mode.text:GetText(), "Panel: gone")
    eq(BWm.icons[1]:IsShown(), false, "left the bar")
    eq(p.locked, false, "first use unlocks the panel for placing")
    eq(BWm.panel:IsShown(), true, "unlocked preview shows")
    eq(BWm.panel.icons[1].alert.key, "Inner Fire")
    eq(BWm.panel.icons[1].alert.level, "idle", "buff is up: dimmed in the preview, not flashing")
    eq(BWm.panel.flashing, false)
    -- "Hide icons while the buff is up" applies to the preview too
    m.hideCheck:SetChecked(true); m.hideCheck:GetScript("OnClick")(m.hideCheck)
    eq(env.SanctumCharDB.buffWatch.hideWhileUp, true)
    eq(BWm.panel.icons[1].alert.label, "Alerts show here", "up buff hidden, placeholder kept for dragging")
    m.hideCheck:SetChecked(false); m.hideCheck:GetScript("OnClick")(m.hideCheck)
    eq(BWm.panel.icons[1].alert.key, "Inner Fire", "unticked: back")
    -- lock it from the dropdown
    m.lockCheck:SetChecked(true); m.lockCheck:GetScript("OnClick")(m.lockCheck)
    eq(p.locked, true); eq(p.placed, true)
    eq(BWm.panel:IsShown(), false, "locked and the buff is up: hidden")
    -- it falls off
    env._sounds = {}
    auras = {}
    fireAura("player")
    eq(BWm.panel:IsShown(), true, "pops up")
    local icon = BWm.panel.icons[1]
    eq(icon.alert.level, "alert"); eq(icon.glow:IsShown(), true); eq(BWm.panel.flashing, true)
    eq(#env._sounds, 1); eq(env._sounds[1], "Interface\\AddOns\\SanctumMini\\Sounds\\SadTrombone.ogg")
    BWm.PanelTick(0.1)   -- pulse runs without error
    fireAura("player")
    eq(#env._sounds, 1, "no repeat while still missing")
    -- recast with 20s left: amber warning inside the 30s window, no flash, no sound
    auras = { { name = "Inner Fire", icon = 135926, expirationTime = 1020.25 } }
    fireAura("player")
    eq(BWm.panel:IsShown(), true); eq(icon.alert.level, "warn"); eq(icon.time:GetText(), "20s")
    eq(icon.glow:IsShown(), false); eq(BWm.panel.flashing, false); eq(#env._sounds, 1)
    -- full duration: hidden again
    auras = { { name = "Inner Fire", icon = 135926, expirationTime = 1600.25 } }
    fireAura("player")
    eq(BWm.panel:IsShown(), false)
    -- dead: hidden even if missing
    auras = {}
    env.UnitIsDeadOrGhost = function() return true end
    BWm.Update(); eq(BWm.panel:IsShown(), false, "hidden while dead")
    env.UnitIsDeadOrGhost = function() return false end
    BWm.Update(); eq(BWm.panel:IsShown(), true)
    m:Hide()
end)

-- SM3: expiry vs blocked reads. CHANGED AGAIN in 0.7.3: Forever blocks every aura read in combat, so a
-- buff's known expiry is now believed in a blocked read (own recasts are seen from the cast event).
-- Previously CHANGED in 0.7.1 (review fix): this test used to assert that a
-- BLOCKED read after the stored expiry passed shows the buff missing. That encoded the false-alert
-- bug (the buff may have been recast mid-fight), so a blocked read now holds the last known state;
-- the timer-ran-out rule still applies to clean reads.
T("Expiry vs blocked reads: a passed buff expiry counts even when blocked; clean read too", function()
    local BWm = sns.BuffWatch
    local list = env.SanctumCharDB.buffWatch.list
    list[1].alert = nil                       -- back to the bar
    local auras = { { name = "Inner Fire", icon = 135926, expirationTime = 1010 } }
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, filter) if filter == "HELPFUL" then return auras[i] end end }
    BWm.Update()
    eq(BWm.icons[1].state.up, true)
    env.C_UnitAuras = { GetAuraDataByIndex = function() error("Auras cannot be accessed when secret") end }
    local oldTime = env.GetTime
    env.GetTime = function() return 1011 end
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "blocked read: known expiry passed, gone (0.7.3)")
    eq(BWm.flashing, true)
    env.GetTime = function() return 1005 end
    BWm.lastAuras = { ["Inner Fire"] = { icon = 135926, expirationTime = 1010 } }
    BWm.Update()
    eq(BWm.icons[1].state.up, true, "blocked read before expiry: held up")
    eq(BWm.icons[1].state.stale, true, "time left is not trusted")
    env.GetTime = function() return 1011 end
    -- a clean read that still lists the buff with a passed expiry (the timer genuinely ran out)
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, filter) if filter == "HELPFUL" then return auras[i] end end }
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "clean read + timer ran out: gone")
    eq(BWm.flashing, true)
    env.GetTime = oldTime
end)

-- Fix 1 (0.7.1 review): pure-logic checks for the blocked flag and the stale amber warning.
T("BuffWatchState: blocked list: passed buff expiry is gone (0.7.3); no amber warning from stale expiry", function()
    local tracked = { { key = "Inner Fire", alert = "missing" } }
    local old = { ["Inner Fire"] = { expirationTime = 1010 } }
    -- expiry passed: clean read -> gone; blocked (helpful) -> also gone since 0.7.3
    eq(L.BuffWatchState(tracked, old, 1011)[1].up, false, "clean: gone")
    eq(L.BuffWatchState(tracked, old, 1011, nil, nil, { helpful = true })[1].up, false, "blocked: gone too")
    local st = L.BuffWatchState(tracked, old, 1005, nil, nil, { helpful = true })[1]
    eq(st.up, true, "blocked, before expiry: held"); eq(st.remaining, 5); eq(st.stale, true)
    eq(L.BuffWatchState(tracked, old, 1011, nil, nil, { harmful = true })[1].up, false, "other list blocked: no effect")
    -- still ahead of expiry but inside the warning window: a blocked/estimated expiry must not warn
    local near = { ["Inner Fire"] = { expirationTime = 1020 } }
    local clean = L.BuffWatchState(tracked, near, 1000)
    eq(L.AlertState(tracked, clean, 30)[1].level, "warn", "clean read warns")
    local held = L.BuffWatchState(tracked, near, 1000, nil, nil, { helpful = true })
    eq(#L.AlertState(tracked, held, 30), 0, "blocked: no amber warning from a stale expiry")
    local est = L.BuffWatchState(tracked, { ["Inner Fire"] = { expirationTime = 1020, estimated = true } }, 1000)
    eq(#L.AlertState(tracked, est, 30), 0, "secret-expiry estimate: no amber warning")
    -- estimated expiry that has passed on a clean read: the buff is listed, so it is up
    eq(L.BuffWatchState(tracked, { ["Inner Fire"] = { expirationTime = 1010, estimated = true } }, 1011)[1].up, true)
    -- harmful list blocked
    local dt = { { key = "Weakened Soul", harmful = true } }
    eq(L.BuffWatchState(dt, {}, 1011, nil, { ["Weakened Soul"] = { expirationTime = 1010 } }, { harmful = true })[1].up, true)
end)

T("BuffWatch: recast mid-fight during blocked reads does not flash missing (0.7.3: seen from the cast)", function()
    local BWm = sns.BuffWatch
    env.SanctumCharDB.buffWatch.list = { { key = "Inner Fire", label = "Inner Fire", alert = "missing" } }
    env.SanctumCharDB.buffWatch.panel.locked = true           -- hidden unless there is a live alert
    local auras = { { name = "Inner Fire", icon = 1, expirationTime = 1010 } }
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, f) if f == "HELPFUL" then return auras[i] end end }
    local oldTime = env.GetTime
    BWm.Update()
    env.C_UnitAuras = { GetAuraDataByIndex = function() error("Auras cannot be accessed when secret") end }
    env.GetTime = function() return 1015 end                -- old expiry has passed, reads blocked
    local oldSpell = env.C_Spell
    env.C_Spell = { GetSpellName = function(id) return ({ [588] = "Inner Fire" })[id] end }
    fire("UNIT_SPELLCAST_SENT", "player", nil, "cast-if", 588)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-if", 588)   -- you recast it (seen from the cast event)
    env.C_Spell = oldSpell
    BWm.Update()
    eq(BWm.panel:IsShown(), false, "no false missing alert")
    -- a secret expiry on a clean read: estimate flagged, never compared
    auras = { { name = "Inner Fire", icon = 1, expirationTime = env.secret(1) } }
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, f) if f == "HELPFUL" then return auras[i] end end }
    BWm.lastAuras = { ["Inner Fire"] = { expirationTime = 1020 } }
    env.GetTime = function() return 1000 end
    eq(BWm.ReadAuras()["Inner Fire"].estimated, true)
    BWm.Update()
    eq(BWm.panel:IsShown(), false, "secret-expiry refresh: no amber warning from the old expiry")
    env.GetTime = oldTime
    env.C_UnitAuras = nil
    env.SanctumCharDB.buffWatch.list = {}
    BWm.Update()
end)

-- SM4: debuffs on you: offered, default 'Panel: on', flash while present
T("Debuff watch: Weakened Soul offered, flashes while on you", function()
    local BWm = sns.BuffWatch
    local harm = {}
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, filter) if filter == "HARMFUL" then return harm[i] end end }
    env.SanctumCharDB.buffWatch.list = {}
    BWm.Update()
    env.SlashCmdList.SANCTUM("buffs")
    local m = BWm.menu
    local row = findRow(m, "Weakened Soul", true)
    assert(row, "offered to a priest")
    eq(row.text:GetText(), "|cffff7373Weakened Soul|r", "debuffs shown in red")
    row:SetChecked(true); row:GetScript("OnClick")(row)
    local e = env.SanctumCharDB.buffWatch.list[1]
    eq(e.harmful, true); eq(e.alert, "present")
    eq(findRow(m, "Weakened Soul", true).mode.text:GetText(), "Panel: on")
    eq(BWm.holder:IsShown(), false, "debuffs never on the bar")
    eq(BWm.panel:IsShown(), false, "not on you: hidden")
    env._sounds = {}
    BWm.lastSound = nil   -- the mock clock never moves; clear the 2 s sound throttle
    harm = { { name = "Weakened Soul", icon = 136193, expirationTime = 1015.25 } }
    fireAura("player")
    eq(BWm.panel:IsShown(), true); eq(BWm.panel.icons[1].alert.level, "alert"); eq(#env._sounds, 1)
    -- flip to 'Panel: gone' (vice versa)
    row = findRow(m, "Weakened Soul", true)
    row.mode:GetScript("OnClick")(row.mode)
    eq(e.alert, "missing")
    eq(BWm.panel.icons[1].alert.level, "warn", "on you with 15s left: amber, about to drop")
    harm = { { name = "Weakened Soul", icon = 136193, expirationTime = 1100.25 } }
    fireAura("player")
    eq(BWm.panel:IsShown(), false, "on you with plenty left: hidden")
    harm = {}
    fireAura("player")
    eq(BWm.panel:IsShown(), true)
    row = findRow(m, "Weakened Soul", true)
    row:SetChecked(false); row:GetScript("OnClick")(row)
    eq(#env.SanctumCharDB.buffWatch.list, 0); eq(BWm.panel:IsShown(), false)
    m:Hide()
end)

-- SM5: sound, warning and bar size dropdowns
T("Sound, warning and bar size dropdowns", function()
    local BWm = sns.BuffWatch
    local p = env.SanctumCharDB.buffWatch.panel
    env.SlashCmdList.SANCTUM("buffs")
    local m = BWm.menu
    eq(m.soundButton.text:GetText(), "Sad Trombone"); eq(m.warnButton.text:GetText(), "30 sec")
    -- sound dropdown: every sound listed by name, picking one plays it
    eq(m.soundList:IsShown(), false)
    m.soundButton:GetScript("OnClick")(m.soundButton); eq(m.soundList:IsShown(), true)
    eq(#m.soundList.items, 10); eq(m.soundList.items[4].text:GetText(), "Kazoo Fanfare")
    eq(m.soundList.items[8].text:GetText(), "Awooga"); eq(m.soundList.items[10].text:GetText(), "Off")
    env._sounds = {}
    local si = m.soundList.items[7]
    si:GetScript("OnClick")(si)
    eq(p.sound, "honk"); eq(m.soundButton.text:GetText(), "Honk Honk"); eq(m.soundList:IsShown(), false)
    eq(env._sounds[1], "Interface\\AddOns\\SanctumMini\\Sounds\\HonkHonk.ogg", "previewed on pick")
    eq(m.fileBox, nil, "no own-file box")
    -- warning dropdown: Off, 10 to 30 s; only one dropdown open at a time
    eq(m.warnList:IsShown(), false)
    m.warnButton:GetScript("OnClick")(m.warnButton); eq(m.warnList:IsShown(), true, "dropdown opens")
    eq(#m.warnList.items, 6); eq(m.warnList.items[1].text:GetText(), "Off")
    eq(m.warnList.items[2].text:GetText(), "10 seconds"); eq(m.warnList.items[6].text:GetText(), "30 seconds")
    m.soundButton:GetScript("OnClick")(m.soundButton)
    eq(m.warnList:IsShown(), false, "opening another closes this one"); eq(m.soundList:IsShown(), true)
    m.soundButton:GetScript("OnClick")(m.soundButton); eq(m.soundList:IsShown(), false)
    m.warnButton:GetScript("OnClick")(m.warnButton)
    local it = m.warnList.items[3]
    it:GetScript("OnClick")(it)
    eq(p.warnSecs, 15); eq(m.warnList:IsShown(), false, "closes on pick"); eq(m.warnButton.text:GetText(), "15 sec")
    m.warnButton:GetScript("OnClick")(m.warnButton); m.warnButton:GetScript("OnClick")(m.warnButton)
    eq(m.warnList:IsShown(), false, "second click closes")
    -- Off: no amber warning at all
    m.warnButton:GetScript("OnClick")(m.warnButton)
    it = m.warnList.items[1]; it:GetScript("OnClick")(it)
    eq(p.warnSecs, 0); eq(m.warnButton.text:GetText(), "Off")
    p.warnSecs = 30
    -- game sound, off, and the removed /sanc alert sound command does nothing harmful
    env._sounds = {}
    p.sound = "raid"; BWm.PlayAlert(true); eq(env._sounds[1], 8959)
    env.SlashCmdList.SANCTUM("alert sound readme.txt"); eq(p.sound, "raid", "no own-file command")
    p.sound = "off"; env._sounds = {}; BWm.PlayAlert(true); eq(#env._sounds, 0)
    p.sound = "trombone"
    -- bar icon size dropdown: default 22, pick 30, icons follow
    eq(BWm.BarSize(), 22, "0.6.0 size by default"); eq(m.barSizeButton.text:GetText(), "22 px")
    m.barSizeButton:GetScript("OnClick")(m.barSizeButton); eq(m.barSizeList:IsShown(), true)
    eq(#m.barSizeList.items, 7); eq(m.barSizeList.items[1].text:GetText(), "16 px")
    local bi = m.barSizeList.items[5]; eq(bi.value, 30)
    bi:GetScript("OnClick")(bi)
    eq(env.SanctumCharDB.buffWatch.barSize, 30); eq(BWm.BarSize(), 30)
    eq(m.barSizeList:IsShown(), false); eq(m.barSizeButton.text:GetText(), "30 px")
    env.SanctumCharDB.buffWatch.barSize = 99; eq(BWm.BarSize(), 44, "out of range clamped")
    env.SanctumCharDB.buffWatch.barSize = nil
    m:Hide()
end)

-- SM6: /sanc alert commands and the resize grip limits
T("/sanc alert lock/unlock/reset and resize grip limits", function()
    local BWm = sns.BuffWatch
    local p = env.SanctumCharDB.buffWatch.panel
    env.SlashCmdList.SANCTUM("alert unlock"); eq(p.locked, false)
    eq(BWm.panel:IsShown(), true, "unlocked with nothing set shows a placeholder")
    eq(BWm.panel.icons[1].alert.label, "No alerts set")
    eq(BWm.panel.grip:IsShown(), true)
    local cx = 0
    local oldCursor = env.GetCursorPosition
    env.GetCursorPosition = function() return cx, 0 end
    BWm.panel.grip:GetScript("OnMouseDown")(BWm.panel.grip)
    cx = 30; BWm.PanelTick(0.01); eq(p.size, 74)
    cx = 500; BWm.PanelTick(0.01); eq(p.size, 96, "max")
    cx = -500; BWm.PanelTick(0.01); eq(p.size, 24, "min")
    BWm.panel.grip:GetScript("OnMouseUp")(BWm.panel.grip)
    cx = 200; BWm.PanelTick(0.01); eq(p.size, 24, "grip released")
    env.GetCursorPosition = oldCursor
    env.SlashCmdList.SANCTUM("alert reset"); eq(p.size, 44); eq(p.y, 180)
    env.SlashCmdList.SANCTUM("alert"); eq(p.locked, true, "bare /sanc alert toggles")
    eq(BWm.panel:IsShown(), false); eq(BWm.panel.grip:IsShown(), false)
    env.SlashCmdList.SANCTUM("alert lock"); eq(p.locked, true)
    env.SlashCmdList.SANCTUM("alert nonsense")   -- prints help, no error
    env.C_UnitAuras = nil
end)

---------------------------------------------------------------------------
-- Helpers for the hardening tests below
---------------------------------------------------------------------------
-- Capture everything ns.Print writes (it goes through the env's global print). Returns the
-- list and a restore function.
local function capturePrint(e)
    local out, old = {}, e.print
    e.print = function(s) out[#out + 1] = tostring(s) end
    return out, function() e.print = old end
end
local function countMatching(list, plain)
    local n = 0
    for _, s in ipairs(list) do if s:find(plain, 1, true) then n = n + 1 end end
    return n
end
-- A second, independent copy of Core (+Data/Logic) in its own mocked env, for tests that need a
-- clean namespace: version lookup and saved-variable initialisation.
local function freshCore(setup)
    local e = mockEnv()
    if setup then setup(e) end
    local n = {}
    for _, f in ipairs({ "Core.lua", "Data.lua", "TalentData.lua", "Logic.lua" }) do
        local chunk = assert(loadfile(f)); setfenv(chunk, e); chunk("Sanctum", n)
    end
    return e, n
end
local function fireIn(n, event, ...)
    for _, fn in ipairs(n.handlers[event] or {}) do fn(event, ...) end
end

print("== Hardening: BuffWatch secrets, cap and update batching")
-- H1: a secret aura NAME cannot be matched, so the read is incomplete: nil + blocked counter,
-- and Update keeps the last good list instead of flashing everything as missing.
T("BuffWatch: secret aura name -> ReadAuras nil, auraBlocked +1, lastAuras kept", function()
    local BWm, C = sns.BuffWatch, sns.C
    env.SanctumCharDB.buffWatch.list = { { key = "Inner Fire", label = "Inner Fire" } }
    local auras = { { name = "Inner Fire", icon = 1, expirationTime = 1600.25 } }
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, f) if f == "HELPFUL" then return auras[i] end end }
    BWm.Update()
    local good = BWm.lastAuras
    assert(good and good["Inner Fire"], "good read stored")
    eq(BWm.icons[1].state.up, true)
    auras = { { name = env.secret("Inner Fire"), icon = 1, expirationTime = 1600.25 } }
    local before = C.auraBlocked or 0
    eq(BWm.ReadAuras(), nil, "incomplete read returns nil")
    eq(C.auraBlocked, before + 1, "counted as blocked")
    BWm.Update()
    -- 0.7.3: a blocked read keeps the last known state (merged copy, nothing readable to add)
    eq(BWm.lastAuras["Inner Fire"].expirationTime, good["Inner Fire"].expirationTime, "last known state kept")
    eq(BWm.lastAuras["Inner Fire"].fresh, nil, "not flagged fresh")
    eq(BWm.icons[1].state.up, true, "buff still shown as up, not flashing missing")
    env.C_UnitAuras = nil
end)

-- H2: a secret expirationTime is never compared (the mock's secret raises on any comparison or
-- arithmetic). The last known expiry is kept while still in the future, else dropped.
T("BuffWatch: secret expirationTime is never compared", function()
    local BWm = sns.BuffWatch
    local auras = { { name = "Inner Fire", icon = 1, expirationTime = 1600.25 } }
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, f) if f == "HELPFUL" then return auras[i] end end }
    BWm.Update()
    auras = { { name = "Inner Fire", icon = 1, expirationTime = env.secret(1) } }
    local r = BWm.ReadAuras()
    assert(r, "read succeeds")
    eq(r["Inner Fire"].expirationTime, 1600.25, "previous future expiry kept")
    assert(not env.issecretvalue(r["Inner Fire"].expirationTime), "the secret itself is never stored")
    BWm.lastAuras["Inner Fire"].expirationTime = 900          -- GetTime() is 1000.25: already expired
    eq(BWm.ReadAuras()["Inner Fire"].expirationTime, nil, "stale previous expiry dropped")
    BWm.lastAuras = nil                                        -- no history at all
    eq(BWm.ReadAuras()["Inner Fire"].expirationTime, nil, "no history -> no expiry")
    BWm.Update()                                               -- full update path: no error, buff up
    eq(BWm.icons[1].state.up, true)
    -- a secret ICON is also dropped quietly
    auras = { { name = "Inner Fire", icon = env.secret(5), expirationTime = 1600.25 } }
    eq(BWm.ReadAuras()["Inner Fire"].icon, nil)
    env.C_UnitAuras = nil
end)

-- H3: the bar holds at most 8 entries; a 9th is refused with a visible message.
T("BuffWatch: SetTracked refuses a 9th entry and prints the full message", function()
    local BWm = sns.BuffWatch
    env.SanctumCharDB.buffWatch.list = {}
    local list = env.SanctumCharDB.buffWatch.list
    for i = 1, 8 do list[i] = { key = "Buff" .. i, label = "Buff " .. i } end
    local out, restore = capturePrint(env)
    BWm.SetTracked({ key = "Extra", label = "Extra Buff" }, true)
    eq(#out, 1, "exactly one message")
    -- wording changed again: the cap is now 8 TRACKED buffs in total (bar + panel)
    eq(out[1], "|cff66ccffSanctum|r: buff watch is full (8 tracked): untick one before adding Extra Buff")
    eq(#list, 8, "still 8")
    for _, t in ipairs(list) do assert(t.key ~= "Extra", "9th not added") end
    -- re-ticking something already tracked removes then re-adds it: not blocked, no message
    BWm.SetTracked({ key = "Buff1", label = "Buff 1" }, true)
    eq(#out, 1, "no new message"); eq(#list, 8)
    -- untick one, and the new one fits
    BWm.SetTracked({ key = "Buff3", label = "Buff 3" }, false)
    eq(#list, 7)
    BWm.SetTracked({ key = "Extra", label = "Extra Buff" }, true)
    restore()
    eq(#list, 8); eq(list[8].key, "Extra")
    env.SanctumCharDB.buffWatch.list = {}
    BWm.Update()
end)

-- Fix 3 (superseded): the 8 cap is now TOTAL (bar + panel), so panel entries DO use up slots.
T("BuffWatch: total cap counts panel entries too", function()
    local BWm = sns.BuffWatch
    env.SanctumCharDB.buffWatch.panel.locked = true
    local list = {}
    env.SanctumCharDB.buffWatch.list = list
    for i = 1, 4 do list[i] = { key = "Bar" .. i, label = "Bar " .. i } end
    for i = 1, 4 do list[#list + 1] = { key = "Pan" .. i, label = "Pan " .. i, alert = "missing" } end
    local out, restore = capturePrint(env)
    BWm.SetTracked({ key = "Bar5", label = "Bar 5" }, true)
    eq(#out, 1, "9th entry refused even though only 4 are on the bar"); eq(#list, 8)
    restore()
    env.SanctumCharDB.buffWatch.list = {}
    BWm.Update()
end)

-- Total cap T1: adding up to 8 tracked buffs works and prints nothing.
T("BuffWatch total cap: adding up to 8 works silently", function()
    local BWm = sns.BuffWatch
    env.SanctumCharDB.buffWatch.list = {}
    local list = env.SanctumCharDB.buffWatch.list
    local out, restore = capturePrint(env)
    for i = 1, 8 do BWm.SetTracked({ key = "Cap" .. i, label = "Cap " .. i }, true) end
    restore()
    eq(#out, 0, "no messages"); eq(#list, 8)
    env.SanctumCharDB.buffWatch.list = {}
    BWm.Update()
end)

-- Total cap T2: the 9th is refused with the full message and the list is unchanged.
T("BuffWatch total cap: 9th add refused with a message", function()
    local BWm = sns.BuffWatch
    env.SanctumCharDB.buffWatch.list = {}
    local list = env.SanctumCharDB.buffWatch.list
    for i = 1, 8 do BWm.SetTracked({ key = "Cap" .. i, label = "Cap " .. i }, true) end
    local out, restore = capturePrint(env)
    BWm.SetTracked({ key = "Cap9", label = "Cap 9" }, true)
    restore()
    eq(#out, 1); assert(out[1]:find("buff watch is full %(8 tracked%)"), out[1])
    eq(#list, 8)
    for _, t in ipairs(list) do assert(t.key ~= "Cap9", "9th not added") end
    env.SanctumCharDB.buffWatch.list = {}
    BWm.Update()
end)

-- Total cap T3: removing one frees a slot; removing an untracked key is harmless.
T("BuffWatch total cap: remove one then add works again", function()
    local BWm = sns.BuffWatch
    env.SanctumCharDB.buffWatch.list = {}
    local list = env.SanctumCharDB.buffWatch.list
    for i = 1, 8 do BWm.SetTracked({ key = "Cap" .. i, label = "Cap " .. i }, true) end
    BWm.SetTracked({ key = "Cap4", label = "Cap 4" }, false)
    eq(#list, 7)
    local out, restore = capturePrint(env)
    BWm.SetTracked({ key = "Cap9", label = "Cap 9" }, true)
    restore()
    eq(#out, 0); eq(#list, 8); eq(list[8].key, "Cap9")
    env.SanctumCharDB.buffWatch.list = {}
    BWm.Update()
end)

-- Total cap T4: an over-cap saved list (mixed bar/panel, 10 entries) is kept intact, warned about
-- by the login warning, and no new buff can be added until it is back under the limit.
T("BuffWatch total cap: over-cap saved list preserved, warned, adds blocked", function()
    local BWm = sns.BuffWatch
    local list = {}
    env.SanctumCharDB.buffWatch.list = list
    for i = 1, 5 do list[#list + 1] = { key = "B" .. i } end
    for i = 1, 5 do list[#list + 1] = { key = "P" .. i, alert = "missing" } end
    local out, restore = capturePrint(env)
    BWm.WarnOverflow()
    eq(#out, 1, "one warning (5 bar, 5 panel: neither per-place limit hit, total is)")
    assert(out[1]:find("10 buffs saved") and out[1]:find("limit is 8"), out[1])
    eq(#list, 10, "nothing deleted or truncated")
    for k in pairs(out) do out[k] = nil end
    BWm.SetTracked({ key = "New", label = "New" }, true)
    eq(#out, 1, "add refused while over the cap"); eq(#list, 10)
    -- ticking an already-tracked buff (remove + re-add) when over the cap is refused too, never grows the list
    BWm.SetTracked({ key = "B1", label = "B1" }, false)
    BWm.SetTracked({ key = "B2", label = "B2" }, false)
    eq(#list, 8)
    for k in pairs(out) do out[k] = nil end
    BWm.WarnOverflow(); eq(#out, 0, "back at 8: silent")
    restore()
    env.SanctumCharDB.buffWatch.list = {}
    BWm.Update()
end)

-- Total cap T5: with a full list of 8, cycling every entry's mode many times never puts more than
-- 8 entries on the bar, and every bar entry stays drawn (none pushed past the icon limit).
T("BuffWatch total cap: cycling modes never lands a buff on a full bar", function()
    local BWm = sns.BuffWatch
    env.SanctumCharDB.buffWatch.panel.locked = true
    env.SanctumCharDB.buffWatch.list = {}
    local list = env.SanctumCharDB.buffWatch.list
    for i = 1, 8 do BWm.SetTracked({ key = "Cyc" .. i, label = "Cyc " .. i }, true) end
    eq(#list, 8)
    for round = 1, 7 do
        for i = 1, 8 do
            if (i + round) % 2 == 0 then BWm.CycleMode({ key = "Cyc" .. i }) end
            local bar = 0
            for _, t in ipairs(list) do if not L.IsPanelEntry(t) then bar = bar + 1 end end
            assert(bar <= 8, "bar entries never exceed 8")
        end
    end
    BWm.Update()
    for i, t in ipairs(list) do
        if not L.IsPanelEntry(t) then assert(BWm.icons[i], "bar entry " .. i .. " has an icon") end
    end
    eq(#list, 8, "cycling never changes the count")
    env.SanctumCharDB.buffWatch.list = {}
    BWm.Update()
end)

T("BuffWatch: saved list over a limit prints a one-time warning in Init (WarnOverflow)", function()
    local BWm = sns.BuffWatch
    local list = {}
    env.SanctumCharDB.buffWatch.list = list
    for i = 1, 10 do list[i] = { key = "B" .. i } end
    local out, restore = capturePrint(env)
    BWm.WarnOverflow()
    eq(#out, 1, "bar overflow warned once"); assert(out[1]:find("10 bar entries"), out[1])
    eq(#list, 10, "nothing deleted")
    for i = 1, 13 do list[#list + 1] = { key = "P" .. i, alert = "missing" } end
    out[1] = nil; for k in pairs(out) do out[k] = nil end
    BWm.WarnOverflow()
    eq(#out, 2, "bar and panel overflow both reported")
    for i = #list, 1, -1 do if i > 8 then table.remove(list, i) end end
    for k in pairs(out) do out[k] = nil end
    BWm.WarnOverflow(); eq(#out, 0, "within limits: silent")
    restore()
    env.SanctumCharDB.buffWatch.list = {}
    BWm.Update()
end)

-- Fix 4 (0.7.1 review): the OnUpdate driver must not be parented to UIParent (Alt-Z hides it).
T("BuffWatch: OnUpdate driver is not parented to UIParent", function()
    local drv = sns.BuffWatch.driver
    assert(drv and drv._scripts.OnUpdate, "driver exists with an OnUpdate")
    assert(drv._parent ~= env.UIParent, "not a child of UIParent")
end)

-- H4: UNIT_AURA only flags the watcher; the next frame does one Update however many events came.
T("BuffWatch: a burst of UNIT_AURA gives one BW.Update", function()
    local BWm = sns.BuffWatch
    local calls, orig = 0, BWm.Update
    BWm.Update = function(...) calls = calls + 1; return orig(...) end
    BWm.dirty = false; BWm.acc = 0
    for _ = 1, 25 do fire("UNIT_AURA", "player") end
    eq(calls, 0, "the events themselves update nothing"); eq(BWm.dirty, true)
    tickBW(0.01)
    eq(calls, 1, "one Update for 25 events"); eq(BWm.dirty, false)
    tickBW(0.01)
    eq(calls, 1, "next frame: nothing pending, timer not due")
    -- other units never set the flag
    fire("UNIT_AURA", "party1"); fire("UNIT_AURA", "target")
    eq(BWm.dirty, false); tickBW(0.01); eq(calls, 1)
    -- the 0.5 s heartbeat still runs without any event (timers tick down)
    tickBW(0.6); eq(calls, 2)
    BWm.Update = orig
end)

print("== Hardening: Core event bus, combat queue, unit events, version")
-- H5: handler isolation. Dispatched through the real OnEvent script (the fire() helper bypasses it).
T("Core: a throwing handler does not stop the others; error prints once", function()
    local order = {}
    sns.On("SANC_T_ERR", function() order[#order + 1] = "first" end)
    sns.On("SANC_T_ERR", function() error("sanc-test-boom", 0) end)
    sns.On("SANC_T_ERR", function() order[#order + 1] = "third" end)
    local ev = env._events["SANC_T_ERR"]
    assert(ev and ev._scripts.OnEvent, "event frame found")
    local out, restore = capturePrint(env)
    ev._scripts.OnEvent(ev, "SANC_T_ERR")
    ev._scripts.OnEvent(ev, "SANC_T_ERR")
    restore()
    eq(table.concat(order, ","), "first,third,first,third", "handlers around the thrower ran both times")
    eq(countMatching(out, "sanc-test-boom"), 1, "same error printed once, not per event")
end)
-- safecall forwards the first occurrence of each distinct error to geterrorhandler().
local function dispatch(name)
    local ev = env._events[name]
    assert(ev and ev._scripts.OnEvent, "event frame found")
    ev._scripts.OnEvent(ev, name)
end
T("Core: first occurrence of an error is forwarded to geterrorhandler once", function()
    local old, got = env.geterrorhandler, {}
    env.geterrorhandler = function() return function(e) got[#got + 1] = e end end
    sns.On("SANC_T_GEH", function() error("sanc-test-geh", 0) end)
    local out, restore = capturePrint(env)
    dispatch("SANC_T_GEH"); dispatch("SANC_T_GEH"); dispatch("SANC_T_GEH")
    restore(); env.geterrorhandler = old
    eq(#got, 1, "forwarded once"); eq(got[1], "sanc-test-geh")
    eq(countMatching(out, "sanc-test-geh"), 1, "chat line once")
end)
T("Core: a broken or missing geterrorhandler never breaks dispatch", function()
    local old = env.geterrorhandler
    local ran = 0
    sns.On("SANC_T_GEH2", function() error("sanc-test-geh2", 0) end)
    sns.On("SANC_T_GEH2", function() ran = ran + 1 end)
    env.geterrorhandler = function() error("handler lookup exploded") end
    dispatch("SANC_T_GEH2")
    env.geterrorhandler = "not a function"
    sns.On("SANC_T_GEH3", function() error("sanc-test-geh3", 0) end)
    dispatch("SANC_T_GEH3")
    env.geterrorhandler = nil
    sns.On("SANC_T_GEH4", function() error("sanc-test-geh4", 0) end)
    dispatch("SANC_T_GEH4")
    env.geterrorhandler = old
    eq(ran, 1, "other handler still ran")
end)
T("Core: errors differing only in addresses/numbers dedupe to one", function()
    local old, got = env.geterrorhandler, {}
    env.geterrorhandler = function() return function(e) got[#got + 1] = e end end
    local n = 0
    sns.On("SANC_T_DEDUPE", function() n = n + 1; error(("sanc-dedupe table: 0x%x value %d"):format(0x1000 + n * 7, n * 31), 0) end)
    local out, restore = capturePrint(env)
    for _ = 1, 5 do dispatch("SANC_T_DEDUPE") end
    restore(); env.geterrorhandler = old
    eq(#got, 1, "one forward for five varying messages")
    eq(countMatching(out, "sanc-dedupe"), 1, "one chat line")
end)
T("Core: seen-errors table is capped (old errors can report again after the reset)", function()
    local old, got = env.geterrorhandler, {}
    env.geterrorhandler = function() return function(e) got[#got + 1] = e end end
    local msg = "sanc-cap-first"
    sns.On("SANC_T_CAP", function() error(msg, 0) end)
    dispatch("SANC_T_CAP"); dispatch("SANC_T_CAP")
    eq(#got, 1)
    for i = 1, 60 do                       -- 60 distinct (non-digit) messages blow past the cap
        local letters = ""
        for c = 1, 4 do letters = letters .. string.char(97 + (i * 7 + c * 3) % 26) end
        msg = "sanc-cap-" .. letters .. string.rep("z", i)
        dispatch("SANC_T_CAP")
    end
    msg = "sanc-cap-first"
    local before = #got
    dispatch("SANC_T_CAP")
    env.geterrorhandler = old
    eq(#got, before + 1, "first message reported again after the table was reset")
    assert(before <= 62, "forwards bounded by distinct messages")
end)

-- H6: the combat queue. Combat stays "true" during the flush (the event can fire before the
-- lockdown flag clears), so a fn that re-queues must land in the NEXT flush, not be lost or loop.
T("Core: OOC queue flush survives a throwing fn and re-queueing", function()
    local inCombat, oldIC = true, env.InCombatLockdown
    env.InCombatLockdown = function() return inCombat end
    local ran = {}
    sns.RunOOC("sanc_t_a", function() error("sanc-test-ooc", 0) end)
    sns.RunOOC("sanc_t_b", function()
        ran.b = (ran.b or 0) + 1
        sns.RunOOC("sanc_t_c", function() ran.c = (ran.c or 0) + 1 end)   -- re-queued mid-flush
    end)
    sns.RunOOC("sanc_t_d", function() ran.d = true end)
    eq(ran.b, nil, "nothing runs in combat")
    local out, restore = capturePrint(env)
    fire("PLAYER_REGEN_ENABLED")
    eq(ran.b, 1, "fn after/before the thrower ran"); eq(ran.d, true)
    eq(ran.c, nil, "re-queued fn waits for the next flush")
    eq(countMatching(out, "sanc-test-ooc"), 1, "thrower reported once")
    fire("PLAYER_REGEN_ENABLED")
    restore()
    env.InCombatLockdown = oldIC
    eq(ran.c, 1, "re-queued fn ran on the next flush")
    eq(ran.b, 1, "flushed entries are not run twice")
    eq(countMatching(out, "sanc-test-ooc"), 1, "thrower not retried")
end)
T("Core: RunOOC runs immediately out of combat and returns true", function()
    local hit = 0
    eq(sns.RunOOC("sanc_t_now", function() hit = hit + 1 end), true)
    eq(hit, 1)
    local oldIC = env.InCombatLockdown
    env.InCombatLockdown = function() return true end
    eq(sns.RunOOC("sanc_t_later", function() hit = hit + 10 end), false)
    -- same key twice: the later fn replaces the earlier (only the newest request matters)
    sns.RunOOC("sanc_t_later", function() hit = hit + 100 end)
    env.InCombatLockdown = oldIC
    fire("PLAYER_REGEN_ENABLED")
    eq(hit, 101, "latest fn for a key wins")
end)

-- H8: version string comes from the TOC via GetAddOnMetadata, with a hard-coded fallback.
T("Core: version read from mocked GetAddOnMetadata", function()
    local asked
    local _, n = freshCore(function(e)
        e.GetAddOnMetadata = function(addon, field) asked = addon .. "/" .. field; return "9.8.7" end
    end)
    eq(n.version, "9.8.7"); eq(asked, "Sanctum/Version")
    -- C_AddOns variant wins over the legacy global when both exist
    _, n = freshCore(function(e)
        e.C_AddOns = { GetAddOnMetadata = function() return "5.5.5" end }
        e.GetAddOnMetadata = function() return "1.1.1" end
    end)
    eq(n.version, "5.5.5")
end)
local FALLBACK = "0.9.7"   -- single constant: must match the fallback in Core.lua
T("Core: version falls back to " .. FALLBACK .. " (no API, error, empty, wrong type)", function()
    local _, n = freshCore()
    eq(n.version, FALLBACK, "API missing")
    _, n = freshCore(function(e) e.GetAddOnMetadata = function() error("boom") end end)
    eq(n.version, FALLBACK, "API throws")
    _, n = freshCore(function(e) e.GetAddOnMetadata = function() return "" end end)
    eq(n.version, FALLBACK, "empty string")
    _, n = freshCore(function(e) e.GetAddOnMetadata = function() return nil end end)
    eq(n.version, FALLBACK, "nil")
    _, n = freshCore(function(e) e.GetAddOnMetadata = function() return 7 end end)
    eq(n.version, FALLBACK, "number")
end)

print("== Hardening: saved variables")
-- H9: dbVersion migrations
T("SavedVars: legacy DB with enchant15 and no dbVersion is not migrated twice", function()
    local e, n = freshCore(function(e) e.SanctumDB = { goals = { enchantFromLevel = 40, enchant15 = true } } end)
    fireIn(n, "ADDON_LOADED", "Sanctum")
    eq(e.SanctumDB.dbVersion, 1)
    eq(e.SanctumDB.goals.enchantFromLevel, 40, "the user's own 40 survives: step 1 already ran")
    fireIn(n, "ADDON_LOADED", "Sanctum")          -- second load changes nothing
    eq(e.SanctumDB.dbVersion, 1); eq(e.SanctumDB.goals.enchantFromLevel, 40)
end)
T("SavedVars: legacy DB without enchant15 migrates once to dbVersion 1", function()
    local e, n = freshCore(function(e) e.SanctumDB = { goals = { enchantFromLevel = 40 } } end)
    fireIn(n, "ADDON_LOADED", "Sanctum")
    eq(e.SanctumDB.dbVersion, 1); eq(e.SanctumDB.goals.enchantFromLevel, 15); eq(e.SanctumDB.goals.enchant15, true)
    e.SanctumDB.goals.enchantFromLevel = 33       -- user changes it afterwards
    fireIn(n, "ADDON_LOADED", "Sanctum")
    eq(e.SanctumDB.goals.enchantFromLevel, 33, "not clobbered on the next login")
end)
T("SavedVars: brand-new install ends at dbVersion 1; wrong-typed dbVersion is re-derived", function()
    local e, n = freshCore()
    fireIn(n, "ADDON_LOADED", "Sanctum")
    eq(e.SanctumDB.dbVersion, 1); eq(e.SanctumDB.goals.enchantFromLevel, 15)
    e, n = freshCore(function(e) e.SanctumDB = { dbVersion = "1", goals = { enchantFromLevel = 40, enchant15 = true } } end)
    fireIn(n, "ADDON_LOADED", "Sanctum")
    eq(e.SanctumDB.dbVersion, 1, "string dbVersion replaced by a number"); eq(e.SanctumDB.goals.enchantFromLevel, 40)
    e, n = freshCore(function(e) e.SanctumDB = { dbVersion = 1, goals = { enchantFromLevel = 40 } } end)
    fireIn(n, "ADDON_LOADED", "Sanctum")
    eq(e.SanctumDB.goals.enchantFromLevel, 40, "dbVersion 1 means step 1 is done")
end)
-- H10: missing / garbage containers
T("SavedVars: nil or string SanctumDB / SanctumCharDB fall back to defaults", function()
    for _, junk in ipairs({ "nil", "string", "number" }) do
        local bad = ({ ["nil"] = nil, string = "corrupt", number = 42 })[junk]
        local e, n = freshCore(function(e) e.SanctumDB = bad; e.SanctumCharDB = bad end)
        local ok, err = pcall(fireIn, n, "ADDON_LOADED", "Sanctum")
        assert(ok, junk .. ": " .. tostring(err))
        eq(type(e.SanctumDB), "table", junk); eq(type(e.SanctumCharDB), "table", junk)
        eq(e.SanctumDB.frames.width, 130, junk); eq(e.SanctumDB.minimap.shown, true, junk)
        eq(e.SanctumDB.goals.enchantFromLevel, 15, junk); eq(e.SanctumDB.dbVersion, 1, junk)
        eq(e.SanctumCharDB.bindings["2"], "Renew", junk .. ": priest kit")
        eq(e.SanctumCharDB.sequence.name, "Priest levelling DPS", junk)
        eq(type(e.SanctumCharDB.buffWatch.list), "table", junk)
        eq(e.SanctumCharDB.buffWatch.panel.size, 44, junk)
        assert(n.db == e.SanctumDB and n.cdb == e.SanctumCharDB, junk .. ": ns.db/cdb point at the new tables")
    end
end)
T("SavedVars: wrong-typed individual values reset to defaults", function()
    local e, n = freshCore(function(e)
        e.SanctumDB = { frames = { x = "left", locked = "yes", width = {}, scale = true, point = 5, spacing = 7 },
                        minimap = "gone", goals = { enchantFromLevel = "20", shown = 1, onlyProblems = "no" } }
        e.SanctumCharDB = { bindings = "x", sequence = 5, buffWatch = { list = "none",
                            panel = { size = "big", locked = "no", x = {}, warnSecs = 15, sound = false } } }
    end)
    local ok, err = pcall(fireIn, n, "ADDON_LOADED", "Sanctum")
    assert(ok, tostring(err))
    local f, g = e.SanctumDB.frames, e.SanctumDB.goals
    eq(f.x, -320, "string x"); eq(f.locked, false, "string locked"); eq(f.width, 130, "table width")
    eq(f.scale, 1, "boolean scale"); eq(f.point, "CENTER", "number point"); eq(f.spacing, 7, "valid value kept")
    eq(type(e.SanctumDB.minimap), "table"); eq(e.SanctumDB.minimap.angle, 200, "string minimap -> table defaults")
    eq(g.enchantFromLevel, 15, "string level"); eq(g.shown, true, "number shown"); eq(g.onlyProblems, false)
    local cd = e.SanctumCharDB
    eq(type(cd.bindings), "table"); eq(cd.bindings["2"], "Renew")
    eq(cd.sequence.name, "Priest levelling DPS"); eq(type(cd.buffWatch.list), "table")
    local p = cd.buffWatch.panel
    eq(p.size, 44); eq(p.locked, true); eq(p.x, 0); eq(p.sound, "trombone"); eq(p.warnSecs, 15, "valid value kept")
end)

print("== Hardening: Goals refresh batching")
-- Goals schedules its flush with C_Timer.After(0.75, ...) (QUEUE_DELAY). The default mock runs
-- timers instantly, so these tests capture that one timer and run it by hand. Snapshot calls are
-- counted by wrapping G.Snapshot.
local function goalsHarness(body)
    local G = sns.Goals
    local oldAfter, oldIC, oldSnap = env.C_Timer.After, env.InCombatLockdown, G.Snapshot
    local h = { timers = {}, snaps = 0, combat = false }
    env.InCombatLockdown = function() return h.combat end
    env.C_Timer.After = function(d, fn)
        if d == 0.75 then h.timers[#h.timers + 1] = fn else fn() end
    end
    function h.run() local t = h.timers; h.timers = {}; for _, fn in ipairs(t) do fn() end end
    G.SetShown(true)                      -- Refresh needs the panel visible
    G.Snapshot = function(...) h.snaps = h.snaps + 1; if h.inSnap then h.inSnap() end; return oldSnap(...) end
    G.Queue(); h.run()                    -- drain anything dirty from earlier tests
    h.snaps = 0
    local ok, err = pcall(body, h)
    env.C_Timer.After, env.InCombatLockdown, G.Snapshot = oldAfter, oldIC, oldSnap
    h.combat = false
    if not ok then error(err, 0) end
end
-- H11
T("Goals: a burst of UNIT_AURA collapses into one snapshot", function()
    goalsHarness(function(h)
        for _ = 1, 20 do fire("UNIT_AURA", "player") end
        fire("UNIT_AURA", "party1")                       -- not the player: ignored
        eq(#h.timers, 1, "one timer for 20 events"); eq(h.snaps, 0, "nothing yet")
        h.run()
        eq(h.snaps, 1, "one snapshot")
        fire("UNIT_AURA", "player")
        eq(#h.timers, 1, "a later event schedules a fresh flush"); h.run(); eq(h.snaps, 2)
        h.run(); eq(h.snaps, 2, "nothing left dirty")
    end)
end)
T("Goals: events raised during the refresh itself do not re-trigger it", function()
    goalsHarness(function(h)
        h.inSnap = function() fire("GET_ITEM_INFO_RECEIVED"); fire("UNIT_AURA", "player") end
        fire("UNIT_AURA", "player"); h.run()
        eq(h.snaps, 1); eq(#h.timers, 0, "no follow-up flush scheduled")
        h.inSnap = nil
    end)
end)
-- H12
T("Goals: nothing snapshots in combat; one refresh after PLAYER_REGEN_ENABLED", function()
    goalsHarness(function(h)
        h.combat = true
        for _ = 1, 10 do fire("UNIT_AURA", "player") end
        fire("PLAYER_REGEN_DISABLED"); fire("BAG_UPDATE_DELAYED"); fire("GET_ITEM_INFO_RECEIVED")
        eq(#h.timers, 0, "no timers scheduled in combat"); eq(h.snaps, 0)
        h.combat = false
        fire("PLAYER_REGEN_ENABLED")
        eq(#h.timers, 1, "combat end schedules exactly one flush")
        h.run()
        eq(h.snaps, 1, "one refresh")
        h.run(); eq(h.snaps, 1)
    end)
end)
T("Goals: a flush that fires while still in combat does not snapshot, and is not lost", function()
    goalsHarness(function(h)
        h.combat = true
        fire("PLAYER_REGEN_ENABLED")           -- lockdown can still read true on the event
        h.run()
        eq(h.snaps, 0, "InCombatLockdown re-checked at flush time")
        h.combat = false
        fire("UNIT_AURA", "player"); h.run()   -- still dirty, so the next event refreshes
        eq(h.snaps, 1)
    end)
end)

-- Fix 2 (0.7.1 review): item info arrives after the flush, so it is retried once per requested
-- item ID per scan cycle; IDs the scan never asked for are ignored.
T("Goals: GET_ITEM_INFO_RECEIVED only for requested IDs, one retry per ID per cycle", function()
    goalsHarness(function(h)
        fire("UNIT_AURA", "player"); h.run()                  -- a scan: records the requested IDs
        local id = sns.Data.goals.consumables[1].tiers[1].id
        assert(id, "a consumable id")
        h.snaps = 0
        fire("GET_ITEM_INFO_RECEIVED", 99999999, true)
        eq(#h.timers, 0, "an ID the scan never asked for is ignored")
        fire("GET_ITEM_INFO_RECEIVED", id, true)
        eq(#h.timers, 1, "a requested ID triggers one retry"); h.run(); eq(h.snaps, 1)
        fire("GET_ITEM_INFO_RECEIVED", id, false)
        eq(#h.timers, 0, "same ID again in the same cycle: no second retry"); h.run(); eq(h.snaps, 1)
        -- any other trigger starts a new cycle: one more retry is allowed
        fire("UNIT_AURA", "player"); h.run(); eq(h.snaps, 2)
        fire("GET_ITEM_INFO_RECEIVED", id, true)
        eq(#h.timers, 1, "new cycle: one retry again"); h.run(); eq(h.snaps, 3)
    end)
end)

print("== Hardening: version consistency")
-- H13: TOC, CHANGELOG and the ns.version fallback must agree (they drift on every release).
local function readFile(path)
    local h = io.open(path, "r"); if not h then return nil end
    local s = h:read("*a"); h:close(); return s
end
local function tocPath()
    for _, f in ipairs({ "SanctumMini_Camelot.toc", "Sanctum_Camelot.toc", "Sanctum.toc" }) do
        if readFile(f) then return f end
    end
end
T("Version: TOC '## Version' == CHANGELOG top entry == ns.version fallback", function()
    local toc = readFile(tocPath()); assert(toc, "TOC readable")
    local tocVer = toc:match("\n?## Version:%s*([^\r\n]+)")
    assert(tocVer, "TOC has a ## Version line")
    tocVer = tocVer:gsub("%s+$", "")
    local log = readFile("CHANGELOG.md"); assert(log, "CHANGELOG readable")
    local topVer = log:match("##%s*%[([^%]]+)%]")
    assert(topVer, "CHANGELOG has a [x.y.z] entry")
    eq(topVer, tocVer, "CHANGELOG top entry vs TOC")
    eq(sns.version, tocVer, "ns.version fallback (no metadata API in the mock) vs TOC")
    local _, n = freshCore()
    eq(n.version, tocVer, "fresh Core fallback vs TOC")
    assert(tocVer:match("^%d+%.%d+%.%d+$"), "semver-shaped: " .. tocVer)
end)

-- Regression (0.7.0 health bars frozen): UNIT_HEALTH for player and party1 reaches F.UpdateUnit
-- through the frame registered for the event. 0.8.0: one frame per unit (RegisterUnitEvent),
-- and nothing is registered for units without a bar (nameplates).
T("Frames: UNIT_HEALTH for player/party reaches the unit frame update", function()
    local F = sns.Frames
    local orig, hit = F.UpdateUnit, 0
    F.UpdateUnit = function() hit = hit + 1 end
    for _, u in ipairs({ "player", "party1" }) do
        local ev = env._events["UNIT_HEALTH:" .. u]
        assert(ev and ev._scripts.OnEvent, "a frame is registered for UNIT_HEALTH on " .. u)
        local b = F.byUnit[u]
        if b then b:Show() end
        ev._scripts.OnEvent(ev, "UNIT_HEALTH", u)
    end
    eq(env._events["UNIT_HEALTH:nameplate1"], nil, "no nameplate registration")
    eq(env._events["UNIT_AURA"], nil, "UNIT_AURA is never registered for every unit")
    F.UpdateUnit = orig
    assert(hit >= 2, "player and party1 health events each updated a frame (hits=" .. hit .. ")")
end)

print("== Downranking: pure logic")
-- DR1: rank text parsing, including junk
T("ParseRank: 'Rank 3' -> 3; junk -> nil", function()
    eq(L.ParseRank("Rank 3"), 3); eq(L.ParseRank("Rank 10"), 10)
    eq(L.ParseRank(""), nil); eq(L.ParseRank(nil), nil); eq(L.ParseRank(5), nil)
    eq(L.ParseRank("Apprentice"), nil); eq(L.ParseRank("Rank 0"), nil)
end)
-- DR2: recording is sorted, de-duplicated, ignores junk
T("RecordRank sorts, dedupes and ignores junk", function()
    local r = {}
    eq(L.RecordRank(r, "Heal", "Rank 3"), true); L.RecordRank(r, "Heal", "Rank 1"); L.RecordRank(r, "Heal", "Rank 2")
    eq(L.RecordRank(r, "Heal", "Rank 2"), false, "duplicate")
    eq(L.RecordRank(r, "Heal", ""), false); eq(L.RecordRank(r, nil, "Rank 1"), false); eq(L.RecordRank(nil, "Heal", "Rank 1"), false)
    eq(table.concat(r.Heal, ","), "1,2,3"); eq(r[""], nil)
end)
-- DR3: normal case, 3 ranks
T("PickRanks 3 ranks -> lowest, middle, highest", function()
    local lo, mid, hi = L.PickRanks({ 1, 2, 3 }); eq(lo, 1); eq(mid, 2); eq(hi, 3)
end)
-- DR4: one rank, all zones the same
T("PickRanks 1 rank -> all the same", function()
    local lo, mid, hi = L.PickRanks({ 4 }); eq(lo, 4); eq(mid, 4); eq(hi, 4)
end)
-- DR5: two ranks: documented choice is low, max, max
T("PickRanks 2 ranks -> low, max, max", function()
    local lo, mid, hi = L.PickRanks({ 2, 1 }); eq(lo, 1); eq(mid, 2); eq(hi, 2)
end)
-- DR6: middle is the one nearest the middle of the known ranks (upper median)
T("PickRanks mid is the median of the known ranks", function()
    local _, m5 = L.PickRanks({ 1, 2, 3, 4, 5 }); eq(m5, 3)
    local _, m4 = L.PickRanks({ 1, 2, 3, 4 }); eq(m4, 3)
    local lo, m7, hi = L.PickRanks({ 1, 2, 3, 4, 5, 6, 7 }); eq(lo, 1); eq(m7, 4); eq(hi, 7)
end)
-- DR7: gaps (unlearned ranks) use only what is known; unsorted and duplicate input is cleaned
T("PickRanks uses only known ranks, handles gaps/unsorted/duplicates", function()
    local lo, mid, hi = L.PickRanks({ 7, 1, 4, 4, 1 }); eq(lo, 1); eq(mid, 4); eq(hi, 7)
end)
-- DR8: no data / invalid input
T("PickRanks invalid input -> nil", function()
    eq(L.PickRanks(nil), nil); eq(L.PickRanks({}), nil); eq(L.PickRanks("x"), nil)
    eq(L.PickRanks({ "a", 0, -1, 1.5 }), nil)
end)
-- DR9: spell naming
T("RankedSpellName", function()
    eq(L.RankedSpellName("Healing Touch", 2), "Healing Touch(Rank 2)")
    eq(L.RankedSpellName("Healing Touch", nil), "Healing Touch")
    eq(L.RankedSpellName("Healing Touch", 0), "Healing Touch")
    eq(L.RankedSpellName(nil, 1), nil)
end)

print("== Downranking: zone attributes")
local drKit = { ["1"] = "Healing Touch", ["2"] = "Rejuvenation", ["3"] = "Rebirth", ["shift-1"] = "@target", ["ctrl-2"] = "Remove Curse|Cure Poison" }
local drRanks = { ["Healing Touch"] = { 1, 2, 3, 4, 5 }, ["Rejuvenation"] = { 1 }, ["Rebirth"] = { 1, 2, 3 } }
local drKnown = knownSet({ "Healing Touch", "Rejuvenation", "Rebirth", "Cure Poison" })
-- DR10: heal expands across zones; max is exactly the normal attributes
T("BuildZoneAttributes: heal gets low/mid/max ranks, max == normal bar", function()
    local z, info = L.BuildZoneAttributes(drKit, D.clickSlots, drKnown, drRanks, D.downrankable)
    local base = L.BuildClickAttributes(drKit, D.clickSlots, drKnown)
    eq(z.low.spell1, "Healing Touch(Rank 1)"); eq(z.mid.spell1, "Healing Touch(Rank 3)"); eq(z.max.spell1, "Healing Touch")
    for k, v in pairs(base) do eq(z.max[k], v, k) end
    for k in pairs(z.max) do eq(base[k] ~= nil, true, k) end
    eq(info["1"].low, 1); eq(info["1"].mid, 3); eq(info["1"].max, 5)
end)
-- DR11: one rank known -> same cast in every zone
T("BuildZoneAttributes: one rank known -> zones agree", function()
    local z = L.BuildZoneAttributes(drKit, D.clickSlots, drKnown, drRanks, D.downrankable)
    eq(z.low.spell2, "Rejuvenation(Rank 1)"); eq(z.mid.spell2, "Rejuvenation(Rank 1)"); eq(z.max.spell2, "Rejuvenation")
end)
-- DR12: non-heals, target tokens and priority fall-through cast normally everywhere
T("BuildZoneAttributes: utility spells, @target and priority lists unchanged", function()
    local z = L.BuildZoneAttributes(drKit, D.clickSlots, drKnown, drRanks, D.downrankable)
    for _, zone in ipairs(L.ZONES) do
        eq(z[zone].spell3, "Rebirth", "Rebirth is not a downrank spell")
        eq(z[zone]["shift-type1"], "target")
        eq(z[zone]["ctrl-spell2"], "Cure Poison")
        eq(z[zone].type1, "spell")
    end
end)
-- DR13: no rank data / nil tables -> identical to normal in every zone
T("BuildZoneAttributes: no rank data or bad tables -> normal casting", function()
    local base = L.BuildClickAttributes(drKit, D.clickSlots, drKnown)
    for _, args in ipairs({ { {}, D.downrankable }, { false, D.downrankable }, { drRanks, false }, { { ["Healing Touch"] = {} }, D.downrankable } }) do
        local z, info = L.BuildZoneAttributes(drKit, D.clickSlots, drKnown, args[1] or nil, args[2] or nil)
        for _, zone in ipairs(L.ZONES) do for k, v in pairs(base) do eq(z[zone][k], v, zone .. " " .. k) end end
        eq(next(info), nil)
    end
end)
-- DR14: a spell that is not known is never ranked (rank data alone is not enough)
T("BuildZoneAttributes: unknown spell gets nothing", function()
    local z = L.BuildZoneAttributes({ ["1"] = "Healing Touch" }, D.clickSlots, knownSet({}), drRanks, D.downrankable)
    eq(z.low.spell1, nil); eq(z.low.type1, "target")
end)
-- DR15: the downrankable list is heals only
T("Data: downrankable contains heals, not utility", function()
    eq(D.downrankable["Healing Touch"], true); eq(D.downrankable["Flash Heal"], true)
    eq(D.downrankable["Resurrection"], nil); eq(D.downrankable["Dispel Magic"], nil); eq(D.downrankable["Power Word: Fortitude"], nil)
end)

print("== Downranking: smoke (mocked client)")
-- Earlier smoke tests leave the mock in assorted states: pin a known spellbook and the priest kit first.
local function drSetup(book)
    env.InCombatLockdown = function() return false end
    env.GetSpellTabInfo = function() return "General", nil, 0, #book end
    env.GetSpellBookItemName = function(i) if book[i] then return book[i][1], book[i][2] end end
    sns.cdb.bindings = sns.Copy(D.classKits.PRIEST)
    sns.db.frames.downrank = false
    sns.cdb.zones.mode = nil   -- 0.9.0: no per-character pick, so the old tick decides
    fire("SPELLS_CHANGED")
end
local drBook = { { "Lesser Heal", "Rank 1" }, { "Lesser Heal", "Rank 2" }, { "Lesser Heal", "Rank 3" }, { "Heal", "Rank 1" }, { "Renew", "Rank 1" } }
-- DR16: option defaults off, and with it off the zones are hidden with no attributes
T("Downrank defaults OFF; zones hidden and empty; bar attributes untouched", function()
    drSetup(drBook)
    eq(sns.db.frames.downrank, false)
    local b = sns.Frames.buttons[1]
    eq(#b.zones, 3)
    for _, z in ipairs(b.zones) do eq(z:IsShown(), false); eq(z:GetAttribute("spell1"), nil); eq(z:GetAttribute("type1"), nil) end
    eq(b:GetAttribute("spell1"), "Heal")
end)
-- DR16b: a brand-new save, and an old save that predates the option, both get downrank = false
T("Downrank default is false for new and pre-existing saves", function()
    local e, n = freshCore()
    fireIn(n, "ADDON_LOADED", "Sanctum")
    eq(e.SanctumDB.frames.downrank, false)
    local e2, n2 = freshCore(function(env2) env2.SanctumDB = { frames = { width = 200 }, goals = { enchantFromLevel = 15 } } end)
    fireIn(n2, "ADDON_LOADED", "Sanctum")
    eq(e2.SanctumDB.frames.downrank, false); eq(e2.SanctumDB.frames.width, 200, "existing settings kept")
    local e3, n3 = freshCore(function(env3) env3.SanctumDB = { frames = { downrank = "yes" } } end)
    fireIn(n3, "ADDON_LOADED", "Sanctum")
    eq(e3.SanctumDB.frames.downrank, false, "corrupt value falls back to off")
end)
-- DR17: turning it on (0.9.0: Ranks per third, from the style chooser) configures zones from the
-- spellbook ranks; bar stays as is
T("Downrank ON: zones get ranked spells from learned ranks", function()
    drSetup(drBook)
    eq(table.concat(sns.ranks["Lesser Heal"], ","), "1,2,3")
    local b = sns.Frames.buttons[1]
    eq(b:GetAttribute("spell1"), "Heal", "bar unchanged while option off")
    env.SlashCmdList.SANCTUM("")
    sns.Options.frame.styleButton._scripts.OnClick(sns.Options.frame.styleButton)
    local card = sns.StyleChooser.frame.cards[2]
    eq(card.mode, "ranks")
    card.button._scripts.OnClick(card.button)
    eq(sns.cdb.zones.mode, "ranks")
    for _, z in ipairs(b.zones) do eq(z:IsShown(), true) end
    -- 0.8.0: spells with a rank table cast by spell id (Heal rank 1 = 2054, Renew rank 1 = 139)
    eq(b.zones[1]:GetAttribute("spell1"), 2054)
    eq(b.zones[3]:GetAttribute("spell1"), "Heal")
    eq(b.zones[1]:GetAttribute("spell2"), 139)
    eq(b:GetAttribute("spell1"), "Heal", "bar itself still unchanged")
end)
-- DR18: in combat nothing is touched; it applies on PLAYER_REGEN_ENABLED
T("Downrank toggle in combat is queued, not applied", function()
    drSetup(drBook)
    local b = sns.Frames.buttons[1]
    sns.db.frames.downrank = true; sns.Frames.ApplyZones()
    eq(b.zones[1]:IsShown(), true)
    env.InCombatLockdown = function() return true end
    sns.db.frames.downrank = false
    sns.Frames.ApplyZones()
    eq(b.zones[1]:IsShown(), true, "untouched in combat")
    eq(b.zones[1]:GetAttribute("spell1"), 2054, "attributes untouched in combat")
    env.InCombatLockdown = function() return false end
    fire("PLAYER_REGEN_ENABLED")
    eq(b.zones[1]:IsShown(), false); eq(b.zones[1]:GetAttribute("spell1"), nil)
end)
-- DR19: level-up rescans out of combat and refreshes the zones
T("Downrank: level-up picks up new ranks", function()
    drSetup(drBook)
    sns.db.frames.downrank = true
    sns.Frames.ApplyZones()
    env.GetSpellTabInfo = function() return "General", nil, 0, 6 end
    env.GetSpellBookItemName = function(i)
        local t = { { "Lesser Heal", "Rank 1" }, { "Lesser Heal", "Rank 2" }, { "Lesser Heal", "Rank 3" }, { "Heal", "Rank 1" }, { "Heal", "Rank 2" }, { "Heal", "Rank 3" } }
        if t[i] then return t[i][1], t[i][2] end
    end
    fire("PLAYER_LEVEL_UP")
    local b = sns.Frames.buttons[1]
    eq(b.zones[1]:GetAttribute("spell1"), 2054); eq(b.zones[2]:GetAttribute("spell1"), 2055)
    env.SanctumDB.frames.downrank = false
    sns.Frames.ApplyZones()
    eq(b.zones[2]:IsShown(), false)
end)
print("== Downranking: zone tooltip text")
local tipSlots = { { key = "1", mod = "", button = 1, label = "Left" }, { key = "2", mod = "", button = 2, label = "Right" }, { key = "shift-1", mod = "shift-", button = 1, label = "Shift + Left" } }
local function tipGet(t) return function(k) return t[k] end end
-- DR21: 3+ ranks: low/mid show their rank, max shows the plain name as the highest rank
T("ZoneTooltipLines: 3+ ranks", function()
    local z, _ = L.BuildZoneAttributes({ ["1"] = "Healing Touch" }, tipSlots, drKnown, drRanks, D.downrankable)
    eq(L.ZoneTooltipLines("low", tipGet(z.low), tipGet(z.max), tipSlots)[1], "Left: Healing Touch (Rank 1)")
    eq(L.ZoneTooltipLines("mid", tipGet(z.mid), tipGet(z.max), tipSlots)[1], "Left: Healing Touch (Rank 3)")
    eq(L.ZoneTooltipLines("max", tipGet(z.max), tipGet(z.max), tipSlots)[1], "Left: Healing Touch (highest rank)")
end)
-- DR22: 2 ranks: mid and max are both the top rank (mid shows the ranked name, max the plain one)
T("ZoneTooltipLines: 2 ranks", function()
    local z = L.BuildZoneAttributes({ ["1"] = "Healing Touch" }, tipSlots, drKnown, { ["Healing Touch"] = { 1, 2 } }, D.downrankable)
    eq(L.ZoneTooltipLines("low", tipGet(z.low), tipGet(z.max), tipSlots)[1], "Left: Healing Touch (Rank 1)")
    eq(L.ZoneTooltipLines("mid", tipGet(z.mid), tipGet(z.max), tipSlots)[1], "Left: Healing Touch (Rank 2)")
end)
-- DR23: 1 rank: every zone says Rank 1 (its only rank), max says highest
T("ZoneTooltipLines: 1 rank", function()
    local z = L.BuildZoneAttributes({ ["2"] = "Rejuvenation" }, tipSlots, drKnown, drRanks, D.downrankable)
    eq(L.ZoneTooltipLines("low", tipGet(z.low), tipGet(z.max), tipSlots)[1], "Right: Rejuvenation (Rank 1)")
    eq(L.ZoneTooltipLines("max", tipGet(z.max), tipGet(z.max), tipSlots)[1], "Right: Rejuvenation (highest rank)")
end)
-- DR24: non-ranked spell: low zone says it is the same as the right third
T("ZoneTooltipLines: non-ranked spell -> same as the right third", function()
    local z = L.BuildZoneAttributes({ ["1"] = "Rebirth" }, tipSlots, drKnown, drRanks, D.downrankable)
    eq(L.ZoneTooltipLines("low", tipGet(z.low), tipGet(z.max), tipSlots)[1], "Left: Rebirth - same as the right third")
end)
-- DR25: missing attributes / bad input: plain message, no error; @target bindings are not listed
T("ZoneTooltipLines: missing attributes and bad input", function()
    eq(L.ZoneTooltipLines("low", tipGet({}), tipGet({}), tipSlots)[1], "No ranked spell set for this zone")
    eq(L.ZoneTooltipLines("low", nil, nil, tipSlots)[1], "No ranked spell set for this zone")
    eq(L.ZoneTooltipLines("low", tipGet({}), nil, nil)[1], "No ranked spell set for this zone")
    local z = L.BuildZoneAttributes({ ["shift-1"] = "@target" }, tipSlots, drKnown, drRanks, D.downrankable)
    eq(L.ZoneTooltipLines("low", tipGet(z.low), tipGet(z.max), tipSlots)[1], "No ranked spell set for this zone")
    eq(L.ZoneTooltipLines("low", tipGet({ spell1 = "Heal(Rank 2)" }), nil, tipSlots)[1], "Left: Heal (Rank 2)", "no getMax is fine")
end)
-- DR20: README and CHANGELOG mention it, 0.7.1 entry kept
T("Docs mention downranking; 0.7.1 entry kept", function()
    local rd, cl = readFile("README.md"), readFile("CHANGELOG.md")
    assert(rd:lower():find("downrank"), "README"); assert(cl:lower():find("downrank"), "CHANGELOG")
    assert(cl:match("##%s*%[0%.7%.1%]"), "0.7.1 entry still present")
end)


print("== 0.7.3: buff watch in combat and bounced casts")
-- CB1: partial read merge: readable auras are fresh, the rest keep their last state, inputs untouched
T("MergeAuraRead: fresh flags, last kept, old fresh dropped, inputs unchanged", function()
    local last = { ["Inner Fire"] = { icon = 1, expirationTime = 900, fresh = true }, ["Stamina"] = { expirationTime = 2000 } }
    local seen = { ["Inner Fire"] = { icon = 2, expirationTime = 1500 } }
    local m = L.MergeAuraRead(last, seen)
    eq(m["Inner Fire"].expirationTime, 1500, "seen wins"); eq(m["Inner Fire"].fresh, true)
    eq(m["Stamina"].expirationTime, 2000, "unseen kept"); eq(m["Stamina"].fresh, nil, "unseen not fresh")
    eq(last["Inner Fire"].expirationTime, 900, "last untouched"); assert(m ~= last)
    local m2 = L.MergeAuraRead(m, nil)
    eq(m2["Inner Fire"].fresh, nil, "fresh dropped on the next merge")
    eq(next(L.MergeAuraRead(nil, nil)), nil, "nil inputs -> empty")
end)
-- CB2: in a blocked list a fresh aura is trusted (expired -> gone, time shown), a held one is not
T("BuffWatchState: fresh aura in a blocked list is trusted", function()
    local tracked = { { key = "Inner Fire" } }
    local blocked = { helpful = true }
    eq(L.BuffWatchState(tracked, { ["Inner Fire"] = { expirationTime = 1020 } }, 1011, nil, nil, blocked)[1].stale, true, "held, stale")
    eq(L.BuffWatchState(tracked, { ["Inner Fire"] = { expirationTime = 1010, fresh = true } }, 1011, nil, nil, blocked)[1].up,
       false, "fresh and expired: gone")
    local st = L.BuffWatchState(tracked, { ["Inner Fire"] = { expirationTime = 1100, fresh = true } }, 1000, nil, nil, blocked)[1]
    eq(st.up, true); eq(st.remaining, 100); eq(st.stale, nil, "fresh: time left trusted")
end)
-- CB3: covered entries show as up (no alert), real ups and debuffs are not covered
T("BuffWatchState: covered entries", function()
    local tracked = { { key = "Power Word: Fortitude", accept = { "Power Word: Fortitude" }, alert = "missing" },
                      { key = "Inner Fire", alert = "missing" }, { key = "Weakened Soul", harmful = true } }
    local cov = { ["Power Word: Fortitude"] = true, ["Inner Fire"] = true, ["Weakened Soul"] = true }
    local st = L.BuffWatchState(tracked, { ["Inner Fire"] = { expirationTime = 0 } }, 1000, nil, {}, nil, cov)
    eq(st[1].up, true); eq(st[1].covered, true, "missing but covered")
    eq(st[2].up, true); eq(st[2].covered, nil, "really up: not marked covered")
    eq(st[3].up, false, "debuffs are never covered")
    eq(#L.AlertState(tracked, st, 30), 0, "no alert for a covered buff")
    eq(L.BuffWatchState(tracked, {}, 1000)[1].up, false, "no covered set: missing as before")
end)
-- CB4: when a bounce stops covering its buff
T("BounceHolds: blocked holds, any reference aura gone ends it, timeout, blocked bounce learns names", function()
    eq(L.BounceHolds(nil, {}, 0), false)
    local b = L.NewBounce({ Stamina = true, ["Well Fed"] = true }, 1000)
    eq(L.BounceHolds(b, nil, 1100), true, "blocked read: holds")
    eq(L.BounceHolds(b, { Stamina = {}, ["Well Fed"] = {}, Other = {} }, 1100), true, "all still there")
    eq(L.BounceHolds(b, { ["Well Fed"] = {} }, 1100), false, "stronger buff may have gone")
    eq(L.BounceHolds(b, { Stamina = {}, ["Well Fed"] = {} }, 1000 + L.BOUNCE_MAX_SECS + 1), false, "timed out")
    local src = { Stamina = true }
    local c = L.NewBounce(src, 1); src.Other = true
    eq(c.names.Other, nil, "names copied")
    local blind = L.NewBounce(nil, 1000)
    eq(L.BounceHolds(blind, nil, 1001), true)
    eq(L.BounceHolds(blind, { Stamina = {} }, 1002), true, "first clean read becomes the reference")
    eq(blind.names.Stamina, true)
    eq(L.BounceHolds(blind, {}, 1003), false, "then ends when it goes")
end)
-- CB5: only bounces on yourself count
T("BounceIsSelf: SENT target, no SENT with/without a friendly target", function()
    eq(L.BounceIsSelf("", "Mrs", true), true, "self-only spell (empty target)")
    eq(L.BounceIsSelf("Mrs", "Mrs", true), true, "cast on you")
    eq(L.BounceIsSelf("Bob", "Mrs", false), false, "cast on someone else")
    eq(L.BounceIsSelf(false, "Mrs", false), false, "secret target: unknown")
    eq(L.BounceIsSelf(nil, "Mrs", false), true, "no SENT, no friendly target")
    eq(L.BounceIsSelf(nil, "Mrs", true), false, "no SENT, friendly target")
end)
-- CB6: smoke: a blocked slot no longer hides the readable auras after it; a mid-fight recast shows
T("BuffWatch: readable aura after a blocked slot is seen (recast in combat shows up)", function()
    local BWm, C = sns.BuffWatch, sns.C
    BWm.bounced = {}
    env.SanctumCharDB.buffWatch.list = { { key = "Inner Fire", label = "Inner Fire", alert = "missing" } }
    env.C_UnitAuras = { GetAuraDataByIndex = function() end }
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "starts missing")
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, f)
        if f ~= "HELPFUL" then return end
        if i == 1 then error("Auras cannot be accessed when secret") end
        if i == 2 then return { name = "Inner Fire", icon = 1, expirationTime = 1600.25 } end
    end }
    local before = C.auraBlocked or 0
    local r, seen = BWm.ReadAuras()
    eq(r, nil, "blocked read still returns nil"); assert(seen and seen["Inner Fire"], "readable aura returned")
    eq(C.auraBlocked, before + 1, "one blocked slot counted")
    BWm.Update()
    eq(BWm.icons[1].state.up, true, "recast picked up mid-fight")
    eq(BWm.icons[1].state.remaining, 600, "time left from this read")
    env.C_UnitAuras = nil
end)
-- CB7: smoke: bounce on yourself covers the entry until the stronger buff goes
local function bounceSetup(auraList)
    local BWm = sns.BuffWatch
    BWm.bounced, BWm.sent, BWm.failed, BWm.bounceAt = {}, nil, nil, nil
    env.SanctumCharDB.buffWatch.list = { { key = "Power Word: Fortitude", label = "Power Word: Fortitude",
        accept = { "Power Word: Fortitude", "Prayer of Fortitude" }, alert = "missing" } }
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, f) if f == "HELPFUL" then return auraList[i] end end }
    local oldName = env.C_Spell and env.C_Spell.GetSpellName
    env.C_Spell = env.C_Spell or {}
    env.C_Spell.GetSpellName = function(id) return ({ [1243] = "Power Word: Fortitude", [588] = "Inner Fire" })[id] end
    return BWm, function() env.C_Spell.GetSpellName = oldName; env.C_UnitAuras = nil end
end
T("BuffWatch: bounced cast on yourself shows covered, clears when the stronger buff goes", function()
    local auras = { { name = "Stamina", icon = 9, expirationTime = 0 } }
    local BWm, restore = bounceSetup(auras)
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "missing before")
    fire("UNIT_SPELLCAST_SENT", "player", "", "g", 1243)
    fire("UI_ERROR_MESSAGE", 0, "A more powerful spell is already active")
    fire("UNIT_SPELLCAST_FAILED", "player", "g", 1243)
    BWm.Update()
    eq(BWm.icons[1].state.up, true, "covered counts as up"); eq(BWm.icons[1].state.covered, true)
    eq(BWm.panel:IsShown(), false, "no missing alert while covered")
    table.remove(auras, 1)                                   -- the scroll wears off
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "missing again"); eq(BWm.bounced["Power Word: Fortitude"], nil)
    restore()
end)
T("BuffWatch: bounce on someone else, or another error, does not cover", function()
    local BWm, restore = bounceSetup({ { name = "Stamina", icon = 9, expirationTime = 0 } })
    fire("UNIT_SPELLCAST_SENT", "player", "Bob", "g", 1243)
    fire("UI_ERROR_MESSAGE", 0, "A more powerful spell is already active")
    fire("UNIT_SPELLCAST_FAILED", "player", "g", 1243)
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "cast on Bob: not covered")
    fire("UNIT_SPELLCAST_SENT", "player", "", "g", 1243)
    fire("UI_ERROR_MESSAGE", 0, "Not enough mana")
    fire("UNIT_SPELLCAST_FAILED", "player", "g", 1243)
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "other error: not covered")
    fire("UNIT_SPELLCAST_SENT", "player", "", "g", 588)
    fire("UI_ERROR_MESSAGE", 0, "A more powerful spell is already active")
    fire("UNIT_SPELLCAST_FAILED", "player", "g", 588)         -- untracked spell
    BWm.Update()
    eq(next(BWm.bounced), nil, "untracked spell: nothing marked")
    restore()
end)
T("BuffWatch: real buff seen up drops the bounce; death clears bounces", function()
    local auras = { { name = "Stamina", icon = 9, expirationTime = 0 } }
    local BWm, restore = bounceSetup(auras)
    fire("UNIT_SPELLCAST_SENT", "player", "", "g", 1243)
    fire("UI_ERROR_MESSAGE", 0, "A more powerful spell is already active")
    fire("UNIT_SPELLCAST_FAILED", "player", "g", 1243)
    BWm.Update()
    auras[2] = { name = "Prayer of Fortitude", icon = 3, expirationTime = 0 }
    BWm.Update()
    eq(BWm.icons[1].state.covered, nil); eq(BWm.bounced["Power Word: Fortitude"], nil, "dropped once really up")
    BWm.bounced["Power Word: Fortitude"] = L.NewBounce(nil, 1000)
    fire("PLAYER_DEAD")
    eq(next(BWm.bounced), nil, "cleared on death")
    restore()
end)

-- CB7b: only buffs that could be the stronger one are watched; bounces survive a reload
T("BounceRefs: own spells and short buffs are left out, unknown lengths kept, nothing left keeps all", function()
    local names = { ["First Aid Kit"] = true, ["Power Word: Shield"] = true, Renew = true, Inspiration = true,
                    ["Arcane Intellect"] = true, ["Battle Shout"] = true }
    local known = { ["Power Word: Shield"] = true, Renew = true }
    local durs = { ["Power Word: Shield"] = 30, Inspiration = 15, ["Arcane Intellect"] = 3600, ["Battle Shout"] = 180 }
    local r = L.BounceRefs(names, known, durs)
    eq(r["First Aid Kit"], true, "no known length: kept"); eq(r["Arcane Intellect"], true, "long buff from someone else: kept")
    eq(r["Power Word: Shield"], nil, "own spell"); eq(r.Renew, nil, "own spell")
    eq(r.Inspiration, nil, "short"); eq(r["Battle Shout"], nil, "short (3 min)")
    eq(L.BounceRefs(nil, known, durs), nil, "blocked read")
    local all = L.BounceRefs({ Renew = true, Inspiration = true }, known, durs)
    eq(all.Renew, true); eq(all.Inspiration, true, "nothing left: every name kept, as before")
    local plain = L.BounceRefs({ Stamina = true })
    eq(plain.Stamina, true, "no known set or lengths")
    eq(names.Renew, true, "input not changed")
end)
T("RestoreBounces: recent ones come back on this session's clock, old or broken ones do not", function()
    local saved = { A = { names = { Kit = true }, wall = 5000, at = 77 }, Old = { names = {}, wall = 5000 - L.BOUNCE_MAX_SECS - 1 },
                    Blind = { wall = 4990 }, Future = { wall = 6000 }, Bad = "x", NoWall = { names = {} } }
    local r = L.RestoreBounces(saved, 5100, 40)
    eq(r.A.at, -60, "100 s old"); eq(r.A.names.Kit, true); eq(r.A.wall, 5000)
    eq(r.Blind.names, nil, "blind bounce stays blind"); eq(r.Blind.at, -70)
    eq(r.Old, nil); eq(r.Future, nil); eq(r.Bad, nil); eq(r.NoWall, nil)
    eq(L.BounceHolds(r.A, { Kit = {} }, 40), true, "still covers")
    eq(L.BounceHolds(r.A, { Kit = {} }, 40 + L.BOUNCE_MAX_SECS), false, "the hour still counts from the bounce")
    eq(next(L.RestoreBounces(nil, 1, 1)), nil); eq(next(L.RestoreBounces(saved, nil, 1)), nil)
end)
T("BuffWatch: cover stays when your own shield drops, ends when the stronger buff goes", function()
    local auras = { { name = "First Aid Kit", icon = 9, expirationTime = 0 },
                    { name = "Power Word: Shield", icon = 2, expirationTime = 0, duration = 30 },
                    { name = "Inspiration", icon = 4, expirationTime = 0, duration = 15 } }
    local BWm, restore = bounceSetup(auras)
    local oldKnown = sns.known
    sns.known = { ["Power Word: Shield"] = true, ["Power Word: Fortitude"] = true }
    BWm.Update()
    fire("UNIT_SPELLCAST_SENT", "player", "", "g", 1243)
    fire("UI_ERROR_MESSAGE", 0, "A more powerful spell is already active")
    fire("UNIT_SPELLCAST_FAILED", "player", "g", 1243)
    BWm.Update()
    eq(BWm.icons[1].state.covered, true, "covered")
    table.remove(auras, 3); table.remove(auras, 2)           -- shield and Inspiration drop off
    BWm.Update()
    eq(BWm.icons[1].state.covered, true, "still covered"); eq(BWm.panel:IsShown(), false, "no alert")
    table.remove(auras, 1)                                   -- the kit buff goes
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "missing again")
    sns.known = oldKnown
    restore()
end)
T("BuffWatch: a bounce is kept in the saved variables and comes back after a reload", function()
    local auras = { { name = "First Aid Kit", icon = 9, expirationTime = 0 } }
    local BWm, restore = bounceSetup(auras)
    local cdb = env.SanctumCharDB.buffWatch
    fire("UNIT_SPELLCAST_SENT", "player", "", "g", 1243)
    fire("UI_ERROR_MESSAGE", 0, "A more powerful spell is already active")
    fire("UNIT_SPELLCAST_FAILED", "player", "g", 1243)
    local b = BWm.bounced["Power Word: Fortitude"]
    assert(b and type(b.wall) == "number", "bounce stamped with the wall clock")
    cdb.bounced = { ["Power Word: Fortitude"] = { names = b.names, wall = b.wall } }   -- as saved
    BWm.bounced = L.RestoreBounces(cdb.bounced, b.wall + 120, env.GetTime())           -- as Init does
    BWm.Update()
    eq(BWm.icons[1].state.covered, true, "covered after the reload")
    BWm.bounced, cdb.bounced = {}, nil
    restore()
end)

T("BuffWatch: a SENT target in another form of your own name still counts as you", function()
    local BWm, restore = bounceSetup({ { name = "First Aid Kit", icon = 9, expirationTime = 0 } })
    local oldIs = env.UnitIsUnit
    env.UnitIsUnit = function(a, b) return a == "Haruspex Mrs" and b == "player" end
    fire("UNIT_SPELLCAST_SENT", "player", "Haruspex Mrs", "g", 1243)
    fire("UI_ERROR_MESSAGE", 0, "A more powerful spell is already active")
    fire("UNIT_SPELLCAST_FAILED", "player", "g", 1243)
    assert(BWm.bounced["Power Word: Fortitude"], "full name: covered")
    BWm.bounced = {}
    fire("UNIT_SPELLCAST_SENT", "player", "Scouse Diablo", "g", 1243)
    fire("UI_ERROR_MESSAGE", 0, "A more powerful spell is already active")
    fire("UNIT_SPELLCAST_FAILED", "player", "g", 1243)
    eq(next(BWm.bounced), nil, "someone else: not covered")
    env.UnitIsUnit = oldIs
    restore()
end)


-- CB8: closing the Buff watch window locks an unlocked alert panel (and says so once)
T("BuffWatch: closing the window locks an unlocked alert panel", function()
    local BWm = sns.BuffWatch
    local p = env.SanctumCharDB.buffWatch.panel
    local oldPrint = env.print
    env._printed = {}
    env.print = function(x) env._printed[#env._printed + 1] = tostring(x) end
    BWm.SetPanelLocked(true)
    BWm.ToggleMenu(); assert(BWm.menu:IsShown(), "window open")
    BWm.SetPanelLocked(false)
    local n = #env._printed
    BWm.ToggleMenu()                                         -- close (same path as the X button / Escape)
    eq(p.locked, true, "locked on close"); eq(p.placed, true, "position kept")
    eq(#env._printed, n + 1, "one message")
    assert(env._printed[#env._printed]:find("alert panel locked"), "message text")
    BWm.ToggleMenu(); n = #env._printed
    BWm.menu:Hide()                                          -- already locked: nothing to say
    eq(p.locked, true); eq(#env._printed, n, "no message when already locked")
    BWm.SetPanelLocked(false)                                -- /sanc alert unlock with the window closed
    eq(p.locked, false, "stays unlocked with no window to close")
    BWm.SetPanelLocked(true)
    env.print = oldPrint
end)

-- CB9: combat (all reads blocked): timers count, own recasts are seen from the cast event
T("BuffWatchState: debuff in a blocked read is still held past expiry", function()
    local dt = { { key = "Weakened Soul", harmful = true } }
    eq(L.BuffWatchState(dt, {}, 1011, nil, { ["Weakened Soul"] = { expirationTime = 1010 } }, { harmful = true })[1].up, true)
    eq(L.BuffWatchState(dt, {}, 1011, nil, { ["Weakened Soul"] = { expirationTime = 1010 } })[1].up, false, "clean: gone")
    eq(L.BuffWatchState({ { key = "Inner Fire" } }, { ["Inner Fire"] = { expirationTime = 1010, estimated = true } },
       1011, nil, nil, { helpful = true })[1].up, true, "estimated buff expiry is never believed")
end)
T("BuffWatch combat: duration learnt; expiry flashes missing; self recast shows up with a timer", function()
    local BWm = sns.BuffWatch
    BWm.bounced, BWm.sent = {}, nil
    env.SanctumCharDB.buffWatch.list = { { key = "Inner Fire", label = "Inner Fire", alert = "missing", accept = { "Inner Fire" } } }
    env.SanctumCharDB.buffWatch.durations = nil
    local oldTime, oldSpell = env.GetTime, env.C_Spell
    env.C_Spell = { GetSpellName = function(id) return ({ [588] = "Inner Fire", [1243] = "Power Word: Fortitude" })[id] end }
    local now = 1000
    env.GetTime = function() return now end
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, i, f)
        if f == "HELPFUL" and i == 1 then return { name = "Inner Fire", icon = 7, expirationTime = 1600, duration = 600 } end
    end }
    BWm.Update()
    eq(env.SanctumCharDB.buffWatch.durations["Inner Fire"], 600, "duration learnt and saved")
    -- combat: everything blocked
    env.C_UnitAuras = { GetAuraDataByIndex = function() error("Auras cannot be accessed when secret") end }
    now = 1300; BWm.Update()
    eq(BWm.icons[1].state.up, true, "before expiry: up"); eq(BWm.icons[1].state.remaining, 300)
    now = 1601; BWm.Update()
    eq(BWm.icons[1].state.up, false, "known expiry passed in combat: missing straight away")
    eq(BWm.panel:IsShown(), true, "alert shows")
    -- recast on someone else: not yours
    fire("UNIT_SPELLCAST_SENT", "player", "Bob", "c1", 588)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 588)
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "cast on Bob: still missing")
    -- recast on yourself (self-only spells have no target)
    fire("UNIT_SPELLCAST_SENT", "player", nil, "c2", 588)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 588)
    BWm.Update()
    eq(BWm.icons[1].state.up, true, "recast seen in combat"); eq(BWm.icons[1].state.remaining, 600, "timer from learnt duration")
    eq(BWm.panel:IsShown(), false, "alert cleared")
    now = 1900; BWm.Update()
    eq(BWm.icons[1].state.up, true, "held through later blocked reads"); eq(BWm.icons[1].state.remaining, 301)
    now = 2202; BWm.Update()
    eq(BWm.icons[1].state.up, false, "recast timer runs out too")
    -- SUCCEEDED whose SENT was for another cast id: falls back to your target (none: you)
    fire("UNIT_SPELLCAST_SENT", "player", "Bob", "c3", 588)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c4", 588)
    BWm.Update()
    eq(BWm.icons[1].state.up, true, "no matching SENT, no friendly target: yours")
    -- an untracked spell changes nothing; no learnt duration means up with no timer
    env.SanctumCharDB.buffWatch.durations = nil
    BWm.lastAuras = {}
    fire("UNIT_SPELLCAST_SENT", "player", nil, "c5", 1243)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c5", 1243)
    eq(BWm.lastAuras["Power Word: Fortitude"], nil, "untracked: ignored")
    fire("UNIT_SPELLCAST_SENT", "player", nil, "c6", 588)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c6", 588)
    BWm.Update()
    eq(BWm.icons[1].state.up, true); eq(BWm.icons[1].state.remaining, nil, "no duration known: no timer")
    -- leaving combat: the clean read is the truth again
    env.C_UnitAuras = { GetAuraDataByIndex = function() end }
    BWm.Update()
    eq(BWm.icons[1].state.up, false, "clean read: gone")
    env.GetTime, env.C_Spell, env.C_UnitAuras = oldTime, oldSpell, nil
end)

-- Extra suites: tests/*_spec.lua, each a chunk called with a context table.
-- Pure specs use ctx.T, ctx.eq, ctx.L, ctx.D, ctx.ns; smoke specs also get the mocked env.
do
    local ctx = { T = T, eq = eq, L = L, D = D, ns = ns, env = env, sns = sns, fire = fire,
                  tickBW = tickBW, knownSet = knownSet, mockEnv = mockEnv }
    local specs = {}
    local p = io.popen and io.popen("ls tests/*_spec.lua 2>/dev/null")
    if p then for f in p:lines() do specs[#specs + 1] = f end; p:close() end
    table.sort(specs)
    for _, f in ipairs(specs) do
        print("== " .. f)
        local chunk, err = loadfile(f)
        if not chunk then fail = fail + 1; print("  FAIL  load " .. f .. "\n        " .. tostring(err))
        else
            local ok, e = pcall(chunk, ctx)
            if not ok then fail = fail + 1; print("  FAIL  run " .. f .. "\n        " .. tostring(e)) end
        end
    end
end

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
