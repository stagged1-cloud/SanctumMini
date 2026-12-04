-- 0.8.0 Steps 7 and 8: spell data hygiene (kits, downrank list, rank tables, reagents).
local ctx = ...
local T, eq, L, D = ctx.T, ctx.eq, ctx.L, ctx.D

local HEALERS = { "PRIEST", "DRUID", "PALADIN", "SHAMAN" }

-- Downrankable spells with no verified rank IDs yet (talent heals whose Forever IDs for
-- every rank could not be confirmed). They fall back to the spellbook rank scan.
local NO_RANK_TABLE = { ["Penance"] = true, ["Holy Shock"] = true, ["Riptide"] = true }

-- Spells whose top ranks share a learn level (Prayer of Healing ranks 4 and 5 are both 60).
local SAME_LEVEL_OK = { ["Prayer of Healing"] = true }

-- Removed or never added in WoW: Forever (R3); must not appear anywhere in Data.
local REMOVED = {
    "Binding Heal", "Sanctity Aura", "Earth Shield",
    "Blessing of Salvation", "Blessing of Light", "Blessing of Sanctuary",
    "Greater Blessing of Salvation", "Greater Blessing of Light", "Greater Blessing of Sanctuary",
}

local function isPosInt(v) return type(v) == "number" and v > 0 and v == math.floor(v) end

-- Walk every key and string value in a table tree; fn(str, path).
local function walkStrings(t, path, fn, seen)
    seen = seen or {}
    if seen[t] then return end
    seen[t] = true
    for k, v in pairs(t) do
        local p = path .. "." .. tostring(k)
        if type(k) == "string" then fn(k, p) end
        if type(v) == "string" then fn(v, p)
        elseif type(v) == "table" then walkStrings(v, p, fn, seen) end
    end
end

T("Data: every downrankable spell has a rank table or is allowlisted", function()
    for name in pairs(D.downrankable) do
        assert(D.spellRanks[name] or NO_RANK_TABLE[name], "no spellRanks for " .. name)
        assert(not (D.spellRanks[name] and NO_RANK_TABLE[name]), name .. " has ranks now: drop it from the allowlist")
    end
    for name in pairs(NO_RANK_TABLE) do eq(D.downrankable[name], true, name .. " allowlisted but not downrankable") end
    for name in pairs(D.spellRanks) do eq(D.downrankable[name], true, name .. " has ranks but is not downrankable") end
end)

T("Data: rank lists ascend by level with unique, sane IDs", function()
    local allIds = {}
    for name, ranks in pairs(D.spellRanks) do
        assert(type(ranks) == "table" and #ranks >= 1, name .. ": empty rank list")
        local prev
        for i, r in ipairs(ranks) do
            assert(isPosInt(r.id), ("%s rank %d: bad id"):format(name, i))
            assert(isPosInt(r.lvl) and r.lvl <= 60, ("%s rank %d: bad lvl"):format(name, i))
            assert(not allIds[r.id],
                ("%s rank %d: id %d already used by %s"):format(name, i, r.id, tostring(allIds[r.id])))
            allIds[r.id] = name
            if prev then
                if SAME_LEVEL_OK[name] then
                    assert(r.lvl >= prev, ("%s rank %d: level goes down"):format(name, i))
                else
                    assert(r.lvl > prev, ("%s rank %d: level not strictly ascending"):format(name, i))
                end
            end
            prev = r.lvl
        end
    end
end)

T("Data: rank tables cover the four healers and agree with RankFromLevel", function()
    eq(#D.spellRanks["Heal"], 4); eq(D.spellRanks["Heal"][1].id, 2054)
    eq(#D.spellRanks["Healing Touch"], 11); eq(#D.spellRanks["Holy Light"], 9); eq(#D.spellRanks["Healing Wave"], 10)
    eq(L.RankFromLevel(D.spellRanks["Heal"], 34), "Rank 4")
    eq(L.RankFromLevel(D.spellRanks["Flash of Light"], 20), "Rank 1")
    eq(L.RankFromLevel(D.spellRanks["Chain Heal"], 54), "Rank 3")
end)

T("Data: downrank penalty constants are numbers", function()
    local p = D.spellRankLevelPenalty
    assert(type(p) == "table", "missing D.spellRankLevelPenalty")
    eq(p.below, 20); eq(p.window, 16); assert(type(p.perLevel) == "number" and p.perLevel > 0 and p.perLevel < 1)
end)

T("Data: no removed spell names anywhere in Data", function()
    local bad = {}
    walkStrings(D, "D", function(s, path)
        for _, n in ipairs(REMOVED) do
            -- Whole-name match inside "A|B|C" lists, macro lines and plain names.
            local padded = "|" .. s .. "|"
            if s == n or padded:find("|" .. n .. "|", 1, true)
                or s:find(" " .. n .. "$") or s:find(" " .. n .. ",", 1, true) then
                bad[#bad + 1] = path .. " = " .. n
            end
        end
    end)
    eq(#bad, 0, table.concat(bad, "; "))
end)

T("Data: every kit slot key is a click slot; healer kits fill every slot", function()
    local slots = {}
    for _, s in ipairs(D.clickSlots) do slots[s.key] = true end
    for cls, kit in pairs(D.classKits) do
        for key, v in pairs(kit) do
            assert(slots[key], cls .. ": unknown slot key " .. tostring(key))
            eq(type(v), "string", cls .. " " .. key)
        end
    end
    for _, cls in ipairs(HEALERS) do
        for key in pairs(slots) do assert(D.classKits[cls][key], cls .. " kit missing slot " .. key) end
    end
end)

T("Data: Druid middle click is Revive and Rebirth stays reachable", function()
    eq(D.classKits.DRUID["3"], "Revive")
    local found
    for key, v in pairs(D.classKits.DRUID) do
        for part in v:gmatch("[^|]+") do if part == "Rebirth" then found = key end end
    end
    assert(found and found ~= "3", "Rebirth not bound on another slot")
    eq(D.classKits.PRIEST["5"], "Penance|Prayer of Mending|Fear Ward")
end)

T("Data: tracked auras include the new talent auras and fit the four corners", function()
    local function has(cls, n)
        for _, a in ipairs(D.trackedAuras[cls]) do if a.name == n then return true end end
    end
    assert(has("PRIEST", "Prayer of Mending"), "Prayer of Mending")
    assert(has("PALADIN", "Oath of Light"), "Oath of Light")
    for _, cls in ipairs(HEALERS) do
        assert(#D.trackedAuras[cls] <= 4, cls .. ": more tracked auras than corner squares")
        for _, a in ipairs(D.trackedAuras[cls]) do
            assert(a.filter == "HELPFUL" or a.filter == "HARMFUL", cls .. " " .. a.name)
            eq(#a.colour, 3, cls .. " " .. a.name .. " colour")
        end
    end
end)

T("Data: self buffs cover resistance auras and the Shaman shield", function()
    local acc = {}
    for _, n in ipairs(D.goals.selfBuffs.PALADIN[1].accept) do acc[n] = true end
    assert(acc["Fire Resistance Aura"] and acc["Frost Resistance Aura"] and acc["Shadow Resistance Aura"],
        "resistance auras")
    eq(D.goals.selfBuffs.SHAMAN[1].spell, "Lightning Shield")
end)

T("Data: reagent rows are well formed", function()
    for cls, rows in pairs(D.goals.reagents) do
        for i, r in ipairs(rows) do
            local where = ("%s reagent %d"):format(cls, i)
            assert(type(r.spell) == "string" and r.spell ~= "", where .. ": spell")
            assert(type(r.label) == "string" and r.label ~= "", where .. ": label")
            assert(isPosInt(r.min), where .. ": min")
            assert(type(r.ids) == "table" and #r.ids > 0, where .. ": ids")
            for _, id in ipairs(r.ids) do assert(isPosInt(id), where .. ": bad item id") end
        end
    end
    local function ids(cls, spell)
        for _, r in ipairs(D.goals.reagents[cls]) do if r.spell == spell then return table.concat(r.ids, ",") end end
    end
    eq(ids("PRIEST", "Prayer of Shadow Protection"), "17029")
    eq(ids("PALADIN", "Greater Blessing of Might"), "21177")
    eq(ids("DRUID", "Gift of the Wild"), "17021,17026")
end)

T("Data: EvaluateReagents reads the new rows", function()
    local snap = { known = { ["Gift of the Wild"] = true, ["Rebirth"] = true },
                   counts = { [17026] = 12, [17034] = 0 }, freeSlots = 20 }
    local res = L.EvaluateReagents(snap, D.goals, "DRUID")
    assert(res, "no reagent section")
    local texts = {}
    for _, it in ipairs(res.items) do texts[it.text] = it.status end
    eq(texts["Wild Berries / Thornroot: 12"], L.OK)
    eq(texts["Rebirth reagent: 0"], L.BAD)
end)
