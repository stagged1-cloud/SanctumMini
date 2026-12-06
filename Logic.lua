-- Sanctum / Logic.lua
-- Pure functions only: no WoW API calls, no globals written.
-- Everything here is covered by tests/run.lua (plain Lua 5.1).

local _, ns = ...
ns.Logic = ns.Logic or {}
local L = ns.Logic

L.OK, L.WARN, L.BAD = 0, 1, 2

function L.Trim(s)
    if type(s) ~= "string" then return "" end
    s = s:gsub("^%s+", "")
    s = s:gsub("%s+$", "")
    return s
end

-- "A | B|C" -> { "A", "B", "C" }
function L.SplitPriority(value)
    local out = {}
    if type(value) ~= "string" then return out end
    for part in value:gmatch("[^|]+") do
        local p = L.Trim(part)
        if p ~= "" then out[#out + 1] = p end
    end
    return out
end

-- Multi-line text -> list of non-empty trimmed lines.
function L.ParseLines(text)
    local out = {}
    if type(text) ~= "string" then return out end
    text = text:gsub("\r", "")
    for line in (text .. "\n"):gmatch("(.-)\n") do
        local t = L.Trim(line)
        if t ~= "" then out[#out + 1] = t end
    end
    return out
end

-- Resolve one binding value.
-- returns kind ("none"|"target"|"menu"|"spell"), spell (resolved name or nil), status ("ok"|"unknown"|"none")
function L.ResolveBinding(value, isKnown)
    local v = L.Trim(value)
    if v == "" then return "none", nil, "none" end
    local lower = v:lower()
    if lower == "@target" then return "target", nil, "ok" end
    if lower == "@menu" then return "menu", nil, "ok" end
    local list = L.SplitPriority(v)
    for _, name in ipairs(list) do
        if isKnown(name) then return "spell", name, "ok" end
    end
    return "spell", nil, "unknown"
end

-- One cell of the spell-per-third grid. Like ResolveBinding, plus an exact rank typed by hand
-- ("Heal(Rank 2)") when the spell itself is known.
function L.ResolveCell(value, isKnown)
    local v = L.Trim(value)
    local name = v:match("^(.-)%s*%(Rank %d+%)$")
    if name and isKnown(name) then return "spell", (v:gsub("%s+%(", "(")), "ok" end
    return L.ResolveBinding(v, isKnown)
end

-- Grid picker entries (0.9.4): one per spell, and for spells you know in several ranks a
-- "top rank" entry (plain name, follows training) plus one entry per known rank. A rank learnt
-- more than `window` levels below `level` is marked weak. levelsFor(name) -> { [rank] = lvl }.
-- skip(name) -> true hides a spell (the damage filter). Returns { name, value, spell, rank, weak }.
function L.PickerRankItems(spellList, ranks, level, levelsFor, window, skip)
    local out = {}
    for _, sp in ipairs(spellList or {}) do
        if not (skip and skip(sp.name)) then
            local list = ranks and ranks[sp.name]
            if type(list) == "table" and #list > 1 then
                out[#out + 1] = { name = sp.name .. " (top rank)", value = sp.name, icon = sp.icon, spell = true }
                local lv = type(levelsFor) == "function" and levelsFor(sp.name) or nil
                for _, r in ipairs(list) do
                    local learnt = lv and lv[r]
                    local weak = type(level) == "number" and type(learnt) == "number" and learnt < level - (window or 16)
                    out[#out + 1] = { name = ("%s (Rank %d)%s"):format(sp.name, r, weak and ", weak" or ""),
                                      value = ("%s(Rank %d)"):format(sp.name, r), icon = sp.icon, spell = true,
                                      rank = r, weak = weak }
                end
            else
                out[#out + 1] = { name = sp.name, value = sp.name, icon = sp.icon, spell = true }
            end
        end
    end
    return out
end

-- New top ranks of spells that grid cells have fixed to a lower rank (0.9.5).
-- spells: zones.spells; before/after: ranks tables { [name] = { 1, 2, ... } }.
-- Returns { { name, newRank, cells = { { key, zone, rank } } } }, sorted by name.
function L.PinnedUpgrades(spells, before, after)
    local out = {}
    if type(spells) ~= "table" or type(before) ~= "table" or type(after) ~= "table" then return out end
    local function top(list)
        local m
        for _, v in ipairs(type(list) == "table" and list or {}) do if not m or v > m then m = v end end
        return m
    end
    local byName = {}
    for key, row in pairs(spells) do
        if type(row) == "table" then
            for _, zone in ipairs(L.ZONES) do
                local v = row[zone]
                local name, r
                if type(v) == "string" then name, r = v:match("^(.-)%s*%(Rank (%d+)%)$") end
                r = tonumber(r)
                if name and r then
                    local newTop, oldTop = top(after[name]), top(before[name])
                    if newTop and oldTop and newTop > oldTop and r < newTop then
                        local e = byName[name]
                        if not e then e = { name = name, newRank = newTop, cells = {} }; byName[name] = e end
                        e.cells[#e.cells + 1] = { key = key, zone = zone, rank = r }
                    end
                end
            end
        end
    end
    for _, e in pairs(byName) do
        table.sort(e.cells, function(a, b)
            if a.key ~= b.key then return a.key < b.key end
            return a.zone < b.zone
        end)
        out[#out + 1] = e
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- "0.9.10" > "0.9.6": compare dotted versions numerically. Returns -1, 0 or 1.
function L.CompareVersions(a, b)
    local function parts(v)
        local t = {}
        for n in tostring(v or ""):gmatch("%d+") do t[#t + 1] = tonumber(n) end
        return t
    end
    local pa, pb = parts(a), parts(b)
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    return 0
end

-- What's new (0.9.6): entries newer than `seen` and not newer than `current`, newest first.
-- list = { { v = "0.9.0", lines = { ... } }, ... }
function L.WhatsNewSince(list, seen, current)
    local out = {}
    for _, e in ipairs(list or {}) do
        if (seen == nil or L.CompareVersions(e.v, seen) > 0) and (current == nil or L.CompareVersions(e.v, current) <= 0) then
            out[#out + 1] = e
        end
    end
    table.sort(out, function(a, b) return L.CompareVersions(a.v, b.v) > 0 end)
    return out
end

-- Short text for a grid box: "Heal(Rank 2)" -> "Heal R2".
function L.ShortCell(v)
    if type(v) ~= "string" then return v end
    return (v:gsub("%s*%(Rank (%d+)%)$", " R%1"))
end

-- Bar styles (0.9.0), per character:
--   "bar"    each click casts one spell, wherever you click on the bar
--   "ranks"  each third casts a different rank of the click's spell (downranking)
--   "spells" each third casts its own spell for each click
L.BAR_STYLES = { "bar", "ranks", "spells" }
L.BAR_STYLE_NAMES = { bar = "Whole bar", ranks = "Ranks per third", spells = "Spell per third" }

function L.IsBarStyle(m) return m == "bar" or m == "ranks" or m == "spells" end

-- Repair the per-character zones table: { mode = style or nil, spells = { [slotKey] = { low, mid, max } },
-- showAll = bool }. mode stays nil until the player picks a style (the old account flag decides).
function L.NormaliseZones(z, slots)
    if type(z) ~= "table" then z = {} end
    if not L.IsBarStyle(z.mode) then z.mode = nil end
    if type(z.spells) ~= "table" then z.spells = {} end
    local valid = {}
    for _, s in ipairs(slots or {}) do valid[s.key] = true end
    for key, row in pairs(z.spells) do
        if not valid[key] or type(row) ~= "table" then
            z.spells[key] = nil
        else
            for k, v in pairs(row) do
                if (k ~= "low" and k ~= "mid" and k ~= "max") or type(v) ~= "string" or L.Trim(v) == "" then row[k] = nil end
            end
        end
    end
    z.showAll = z.showAll == true
    return z
end

-- The style in force: the player's pick, else the old downrank tick (account-wide).
function L.EffectiveStyle(zones, legacyDownrank)
    if type(zones) == "table" and L.IsBarStyle(zones.mode) then return zones.mode end
    return legacyDownrank == true and "ranks" or "bar"
end

-- Every attribute key a slot can own, so stale ones can be cleared.
function L.SlotAttributeKeys(slot)
    return { slot.mod .. "type" .. slot.button, slot.mod .. "spell" .. slot.button }
end

-- bindings: { [slot.key] = value }, slots: Data.clickSlots
-- returns attrs { [attrKey] = value }, report { {slot, value, kind, spell, status} }
function L.BuildClickAttributes(bindings, slots, isKnown)
    local attrs, report = {}, {}
    bindings = bindings or {}
    for _, slot in ipairs(slots) do
        local value = bindings[slot.key]
        local kind, spell, status = L.ResolveBinding(value, isKnown)
        local tKey = slot.mod .. "type" .. slot.button
        if kind == "spell" and spell then
            attrs[tKey] = "spell"
            attrs[slot.mod .. "spell" .. slot.button] = spell
        elseif kind == "target" then
            attrs[tKey] = "target"
        elseif kind == "menu" then
            attrs[tKey] = "togglemenu"
        end
        report[#report + 1] = { slot = slot, value = value, kind = kind, spell = spell, status = status }
    end
    -- Safety net: a plain left click must always do something.
    if not attrs["type1"] then attrs["type1"] = "target" end
    return attrs, report
end

---------------------------------------------------------------------------
-- Downranking (optional, off by default). Each unit bar is split into three zones,
-- left to right: low, mid and max rank. The mouse button still picks the spell.
---------------------------------------------------------------------------
L.ZONES = { "low", "mid", "max" }

-- Spellbook sub-text ("Rank 3") -> 3. nil for anything that is not a rank.
function L.ParseRank(sub)
    if type(sub) ~= "string" then return nil end
    local n = tonumber(sub:match("(%d+)"))
    if n and n >= 1 and n == math.floor(n) then return n end
    return nil
end

-- Record one learned rank for a spell: ranks[name] = sorted, de-duplicated list of rank numbers.
-- Entries with no readable rank number are ignored. Returns true if something was recorded.
function L.RecordRank(ranks, name, sub)
    local r = L.ParseRank(sub)
    if type(ranks) ~= "table" or type(name) ~= "string" or name == "" or not r then return false end
    local list = ranks[name]
    if not list then list = {}; ranks[name] = list end
    for _, v in ipairs(list) do if v == r then return false end end
    list[#list + 1] = r
    table.sort(list)
    return true
end

-- Learned ranks of a spell -> low, mid, max rank numbers; nil when there is no usable rank data.
--   1 rank known:  low = mid = max.
--   2 ranks known: low, max, max (mid takes the higher rank, so only the left third is "economy").
--   3+ ranks:      lowest, the upper median (index floor(n/2)+1), highest.
-- Junk (non-numbers, zero, negatives, duplicates, unsorted input) is cleaned first.
-- 0.8.0: with the player's level and each rank's learn level (levels[rank]), the low rank is
-- the lowest one learnt within `window` levels of yours (far lower ranks are penalised), and
-- mid is the upper median of the ranks from there up. Without levels: the old rule above.
function L.PickRanks(list, level, levels, window)
    if type(list) ~= "table" then return nil end
    local seen, clean = {}, {}
    for _, v in ipairs(list) do
        if type(v) == "number" and v >= 1 and v == math.floor(v) and not seen[v] then
            seen[v] = true
            clean[#clean + 1] = v
        end
    end
    local n = #clean
    if n == 0 then return nil end
    table.sort(clean)
    if type(level) == "number" and type(levels) == "table" then
        local floor = level - (window or 10)
        local usable = {}
        for _, r in ipairs(clean) do
            local lvl = levels[r]
            if type(lvl) ~= "number" or lvl >= floor then usable[#usable + 1] = r end
        end
        if #usable == 0 then usable = { clean[n] } end
        local u = #usable
        return usable[1], usable[math.floor(u / 2) + 1], usable[u]
    end
    return clean[1], clean[math.floor(n / 2) + 1], clean[n]
end

-- Learn levels by rank number from a rank table ({ {id, lvl}, ... }): { [1] = 16, ... }.
function L.RankLevels(rankList)
    if type(rankList) ~= "table" then return nil end
    local out = {}
    for i, r in ipairs(rankList) do out[i] = r.lvl end
    return out
end

-- Ranks you know from a rank table, by spell id: isKnownId(id) -> bool. Returns a sorted list.
function L.RanksFromIds(rankList, isKnownId)
    local out = {}
    if type(rankList) ~= "table" or type(isKnownId) ~= "function" then return out end
    for i, r in ipairs(rankList) do
        if r.id and isKnownId(r.id) then out[#out + 1] = i end
    end
    return out
end

-- Spell id -> "Heal", 2 using rank tables ({ [name] = { {id, lvl}, ... } }), or nil.
function L.RankOfId(rankData, id)
    if type(rankData) ~= "table" or type(id) ~= "number" then return nil end
    for name, list in pairs(rankData) do
        for i, r in ipairs(list) do if r.id == id then return name, i end end
    end
    return nil
end

-- "Heal" + 2 -> "Heal(Rank 2)"; anything unusable returns the plain name (cast highest rank).
function L.RankedSpellName(name, rank)
    if type(name) ~= "string" then return name end
    if type(rank) ~= "number" or rank < 1 then return name end
    return ("%s(Rank %d)"):format(name, rank)
end

-- Per-zone secure attributes.
-- Returns zones = { low = attrs, mid = attrs, max = attrs } and info = { [slot.key] = { spell, low, mid, max } }
-- (info only for slots that really are downranked). The max zone is always exactly the normal
-- BuildClickAttributes result, so it casts the highest rank by plain name like the single bar does.
-- A spell is only downranked when it is in `canDownrank` ({ [name] = true }) AND has rank data;
-- anything else (utility, buffs, target, menu, unknown rank data) casts normally in every zone.
-- opts (0.8.0, optional): { level = player level, rankData = Data.spellRanks, window = 10 }.
-- With rankData a ranked zone casts by spell id (works whether or not the spellbook lists
-- ranks); spells without a rank table keep the "Name(Rank N)" form. opts.byName forces the
-- name form for every spell (the fallback if a client will not cast lower ranks by id).
-- opts.mode (0.9.0): "ranks" (default, above) or "spells": each third casts its own spell per
-- click from opts.spells[slot.key][zone]; an empty or unknown cell keeps that click's bar spell.
function L.BuildZoneAttributes(bindings, slots, isKnown, ranks, canDownrank, opts)
    local base, report = L.BuildClickAttributes(bindings, slots, isKnown)
    local zones = { low = {}, mid = {}, max = {} }
    for k, v in pairs(base) do zones.low[k] = v; zones.mid[k] = v; zones.max[k] = v end
    local info = {}
    if opts and opts.mode == "spells" then
        local cells = type(opts.spells) == "table" and opts.spells or {}
        for _, slot in ipairs(slots) do
            local row = cells[slot.key]
            if type(row) == "table" then
                for _, zone in ipairs(L.ZONES) do
                    local kind, spell = L.ResolveCell(row[zone], isKnown)
                    -- An exact rank: cast by spell id like the rank style; a rank you do not
                    -- know (any more) falls back to the click's own spell.
                    if kind == "spell" and spell then
                        local rname, r = spell:match("^(.-)%(Rank (%d+)%)$")
                        r = tonumber(r)
                        if rname and r then
                            local have = type(ranks) == "table" and ranks[rname]
                            local knownRank = not have
                            if have then for _, x in ipairs(have) do if x == r then knownRank = true end end end
                            if not knownRank then
                                kind, spell = "none", nil
                            else
                                local rd = opts.rankData and opts.rankData[rname]
                                if rd and rd[r] and rd[r].id and not opts.byName then spell = rd[r].id end
                            end
                        end
                    end
                    local tKey, sKey = slot.mod .. "type" .. slot.button, slot.mod .. "spell" .. slot.button
                    local z = zones[zone]
                    if kind == "spell" and spell then z[tKey] = "spell"; z[sKey] = spell
                    elseif kind == "target" then z[tKey] = "target"; z[sKey] = nil
                    elseif kind == "menu" then z[tKey] = "togglemenu"; z[sKey] = nil end
                    -- "none" or an unknown spell: the zone keeps the bar's own binding
                end
            end
        end
        return zones, info, report
    end
    if type(ranks) ~= "table" or type(canDownrank) ~= "table" then return zones, info, report end
    for _, r in ipairs(report) do
        local slot, spell = r.slot, r.spell
        if r.kind == "spell" and spell and canDownrank[spell] then
            local rd = opts and opts.rankData and opts.rankData[spell]
            local lo, mid, hi
            if rd then
                lo, mid, hi = L.PickRanks(ranks[spell], opts.level, L.RankLevels(rd), opts.window)
            else
                lo, mid, hi = L.PickRanks(ranks[spell])
            end
            if lo then
                local key = slot.mod .. "spell" .. slot.button
                local function value(rank)
                    if rd and rd[rank] and rd[rank].id and not opts.byName then return rd[rank].id end
                    return L.RankedSpellName(spell, rank)
                end
                zones.low[key] = value(lo)
                zones.mid[key] = value(mid)
                -- max stays the plain name: always the best rank, even if the spellbook scan is stale
                info[slot.key] = { spell = spell, low = lo, mid = mid, max = hi }
            end
        end
    end
    return zones, info, report
end

-- Tooltip text for one zone, built from the attributes the zone really has (so it can't drift
-- from what it casts). get(key) / getMax(key) read the zone's and the right-hand zone's attributes.
-- Returns a list of strings, one per spell binding; never writes anything.
-- describe(v) (optional) turns a numeric spell id into "Heal", 2.
function L.ZoneTooltipLines(zone, get, getMax, slots, describe, topRank)
    local lines = {}
    if type(get) == "function" then
        for _, slot in ipairs(slots or {}) do
            local key = slot.mod .. "spell" .. slot.button
            local v = get(key)
            if type(v) == "number" then
                local name, rank
                if type(describe) == "function" then name, rank = describe(v) end
                v = name and rank and L.RankedSpellName(name, rank) or ("spell " .. v)
            end
            if type(v) == "string" and v ~= "" then
                local name, rank = v:match("^(.-)%(Rank (%d+)%)$")
                local text
                if rank then text = ("%s (Rank %s)"):format(name, rank)
                elseif zone == "max" then
                    local top = type(topRank) == "function" and topRank(v) or nil
                    text = top and ("%s (Rank %d, top)"):format(v, top) or (v .. " (highest rank)")
                elseif type(getMax) == "function" and getMax(key) == v then text = v .. " - same as the right third"
                else text = v end
                lines[#lines + 1] = slot.label .. ": " .. text
            end
        end
    end
    if #lines == 0 then lines[1] = "No ranked spell set for this zone" end
    return lines
end

-- Display text for what a click casts (0.8.3). "Heal(Rank 2)" -> "Heal (Rank 2)"; a numeric id
-- via describe(id); a plain name (cast as your best rank) -> "Power Word: Shield (Rank 5, top)"
-- when topRank(name) knows the number, else the plain name. Display only: casting is unchanged.
function L.DisplaySpell(v, describe, topRank)
    if type(v) == "number" then
        local name, rank
        if type(describe) == "function" then name, rank = describe(v) end
        if name and rank then return ("%s (Rank %d)"):format(name, rank) end
        return "spell " .. v
    end
    if type(v) ~= "string" or v == "" then return v end
    local n, r = v:match("^(.-)%s*%(Rank (%d+)%)$")
    if n then return ("%s (Rank %s)"):format(n, r) end
    local top = type(topRank) == "function" and topRank(v) or nil
    if type(top) == "number" then return ("%s (Rank %d, top)"):format(v, top) end
    return v
end

-- One short line for a third: "Left third: Heal (Rank 2) / Renew (Rank 1)" from its left and
-- right click. describe(id) names a numeric spell id. Never more than one line.
function L.ZoneShortLine(zone, get, describe, topRank)
    local label = ({ low = "Left third", mid = "Middle third", max = "Right third" })[zone] or "Bar"
    local parts = {}
    for _, key in ipairs({ "spell1", "spell2" }) do
        local v = type(get) == "function" and get(key) or nil
        if v ~= nil and v ~= "" then
            local text = L.DisplaySpell(v, describe, topRank)
            if type(text) == "string" and not text:find("^spell %d") then parts[#parts + 1] = text end
        end
    end
    if #parts == 0 then return label .. ": nothing bound" end
    return label .. ": " .. table.concat(parts, " / ")
end

-- Set of dispel types the player can remove, from known spells.
function L.DispelTypes(dispelSpells, isKnown)
    local out = {}
    for spell, types in pairs(dispelSpells) do
        if isKnown(spell) then
            for t in pairs(types) do out[t] = true end
        end
    end
    return out
end

-- Pick the debuff to highlight: first dispellable one wins.
-- debuffs: list of { dispelName = "Magic" | ... }
function L.PickDispel(debuffs, canDispel)
    for _, d in ipairs(debuffs or {}) do
        if d.dispelName and canDispel[d.dispelName] then return d.dispelName end
    end
    return nil
end

L.MACRO_LIMIT = 1023

-- seq = { keyPress = {...}, steps = {...}, postMacro = {...} }
-- returns list of macrotext strings (one per step) and a list of error strings.
function L.BuildSequenceMacros(seq)
    local macros, errors = {}, {}
    if type(seq) ~= "table" or type(seq.steps) ~= "table" then
        errors[#errors + 1] = "sequence has no steps"
        return macros, errors
    end
    for i, step in ipairs(seq.steps) do
        local s = L.Trim(step)
        if s ~= "" then
            local lines = {}
            for _, l in ipairs(seq.keyPress or {}) do
                local t = L.Trim(l); if t ~= "" then lines[#lines + 1] = t end
            end
            lines[#lines + 1] = s
            for _, l in ipairs(seq.postMacro or {}) do
                local t = L.Trim(l); if t ~= "" then lines[#lines + 1] = t end
            end
            local text = table.concat(lines, "\n")
            if #text > L.MACRO_LIMIT then
                errors[#errors + 1] = ("step %d is %d chars (limit %d) - skipped"):format(i, #text, L.MACRO_LIMIT)
            else
                macros[#macros + 1] = text
            end
        end
    end
    if #macros == 0 and #errors == 0 then errors[#errors + 1] = "sequence has no steps" end
    return macros, errors
end

---------------------------------------------------------------------------
-- Goals
---------------------------------------------------------------------------
local WAND_CLASSES = { PRIEST = true, MAGE = true, WARLOCK = true }
local NO_MANA = { WARRIOR = true, ROGUE = true }

local function worst(a, b) if b > a then return b end return a end

local function tierLevel(tier, snap)
    local live = snap.itemReqLevel and snap.itemReqLevel[tier.id]
    if live and live > 0 then return live end
    return tier.lvl
end

-- Effective "level" of a worn item: its required level, or ilvl-5 when it has none.
function L.EffectiveItemLevel(s)
    if s.reqLevel and s.reqLevel > 0 then return s.reqLevel end
    if s.itemLevel and s.itemLevel > 0 then return math.max(1, s.itemLevel - 5) end
    return nil
end

function L.EvaluateGear(snap, G, class)
    local items, status = {}, L.OK
    local level = snap.level
    local checked = 0
    for _, slot in ipairs(G.gearSlots) do
        if not (slot.id == 18 and not WAND_CLASSES[class]) then
            checked = checked + 1
            local s = snap.slots and snap.slots[slot.id]
            local st, msgs = L.OK, {}
            if not s or s.empty then
                if level >= slot.emptyFrom then st = L.BAD; msgs[#msgs + 1] = "empty" end
            else
                local eff = L.EffectiveItemLevel(s)
                if eff then
                    local gap = level - eff
                    if gap >= G.staleBad then st = worst(st, L.BAD); msgs[#msgs + 1] = ("lvl %d item - replace"):format(eff)
                    elseif gap >= G.staleWarn then st = worst(st, L.WARN); msgs[#msgs + 1] = ("lvl %d item - aging"):format(eff) end
                end
                if s.durMax and s.durMax > 0 and s.durCur then
                    local pct = s.durCur / s.durMax
                    if pct <= G.durBad then st = worst(st, L.BAD); msgs[#msgs + 1] = ("durability %d%%"):format(pct * 100)
                    elseif pct <= G.durWarn then st = worst(st, L.WARN); msgs[#msgs + 1] = ("durability %d%%"):format(pct * 100) end
                end
                if slot.enchant and level >= (snap.enchantFromLevel or G.enchantFromLevel) and not s.enchanted then
                    -- With a suggestion list, only flag once something on it is reachable at this level.
                    local list = L.EnchantList(G, slot, s)
                    local pick = L.EnchantFor(list, level)
                    if not list then
                        st = worst(st, L.BAD); msgs[#msgs + 1] = "no enchant"
                    elseif pick then
                        st = worst(st, L.BAD); msgs[#msgs + 1] = "no enchant - get " .. pick
                    end
                end
            end
            if st ~= L.OK then
                items[#items + 1] = { text = slot.name .. ": " .. table.concat(msgs, ", "), status = st }
                status = worst(status, st)
            end
        end
    end
    return { title = "Gear", status = status, items = items, compact = true, checked = checked }
end

-- Suggestion list for a gear slot (two-handers have their own), or nil.
function L.EnchantList(G, slot, s)
    local e = G and G.enchants
    if not e then return nil end
    if slot.id == 16 and s and s.twoHand then return e["Two-Hand"] end
    return e[slot.name]
end

-- Best enchant on the list available at this level, or nil.
function L.EnchantFor(list, level)
    local best
    for _, t in ipairs(list or {}) do
        if level >= t.lvl and (not best or t.lvl >= best.lvl) then best = t end
    end
    return best and best.name
end

function L.EvaluateConsumables(snap, G, class)
    local items, status = {}, L.OK
    local level = snap.level
    if level < G.consumablesFrom then return nil end
    for _, c in ipairs(G.consumables) do
        local skip = (c.from and level < c.from)
            or ((c.label == "Mana Potion" or c.label == "Drink") and NO_MANA[class])
        if not skip then
            local bestLvl, bestName = nil, nil
            for _, t in ipairs(c.tiers) do
                local tl = tierLevel(t, snap)
                if tl <= level and (not bestLvl or tl > bestLvl) then bestLvl, bestName = tl, t.name end
            end
            if bestLvl then
                local countBest, countAny = 0, 0
                for _, t in ipairs(c.tiers) do
                    local tl = tierLevel(t, snap)
                    local n = (snap.counts and snap.counts[t.id]) or 0
                    if tl <= level then countAny = countAny + n end
                    if tl == bestLvl then countBest = countBest + n end
                end
                local st, text
                if countBest >= c.min then
                    st, text = L.OK, ("%s: %d"):format(c.label, countBest)
                elseif countAny >= c.min then
                    st, text = L.WARN, ("%s: %d, lower tier - upgrade to %s"):format(c.label, countAny, bestName)
                elseif countAny > 0 then
                    st, text = L.BAD, ("%s: only %d (want %d) - %s"):format(c.label, countAny, c.min, bestName)
                else
                    st, text = L.BAD, ("%s: none - get %s"):format(c.label, bestName)
                end
                items[#items + 1] = { text = text, status = st }
                status = worst(status, st)
            end
        end
    end
    if #items == 0 then return nil end
    return { title = "Consumables", status = status, items = items }
end

function L.EvaluateBuffs(snap, G, class)
    local items, status = {}, L.OK
    if snap.inCombat then return nil end
    local list = G.selfBuffs[class] or {}
    for _, b in ipairs(list) do
        if snap.known and snap.known[b.spell] then
            local has = false
            for _, a in ipairs(b.accept) do if snap.buffs and snap.buffs[a] then has = true end end
            local st = has and L.OK or L.BAD
            items[#items + 1] = { text = b.spell .. (has and ": up" or ": missing"), status = st }
            status = worst(status, st)
        end
    end
    if snap.inInstance and snap.level >= 10 then
        local has = snap.buffs and snap.buffs["Well Fed"]
        local st = has and L.OK or L.WARN
        items[#items + 1] = { text = "Well Fed" .. (has and ": up" or ": not active"), status = st }
        status = worst(status, st)
    end
    if #items == 0 then return nil end
    return { title = "Buffs", status = status, items = items }
end

function L.EvaluateReagents(snap, G, class)
    local items, status = {}, L.OK
    for _, r in ipairs(G.reagents[class] or {}) do
        if snap.known and snap.known[r.spell] then
            local n = 0
            for _, id in ipairs(r.ids) do n = n + ((snap.counts and snap.counts[id]) or 0) end
            local st = (n >= r.min and L.OK) or (n > 0 and L.WARN) or L.BAD
            items[#items + 1] = { text = ("%s: %d"):format(r.label, n), status = st }
            status = worst(status, st)
        end
    end
    if snap.freeSlots and snap.freeSlots < G.minFreeBagSlots then
        items[#items + 1] = { text = ("Bag space: %d free"):format(snap.freeSlots), status = L.WARN }
        status = worst(status, L.WARN)
    end
    if #items == 0 then return nil end
    return { title = "Reagents & bags", status = status, items = items }
end

-- Training: what you can learn now.
-- snap.training = {
--   levels = { [spell] = level }  rank-1 trainer levels (TalentData),
--   skip   = { [spell] = true }   racials (not every race gets them),
--   quest  = { [spell] = true }   learned from a class quest, not the trainer,
--   cache  = { services = { { name, rank, req, state, cost } } } from the last trainer visit,
-- }
-- With a trainer cache, the cache is the source of truth for trainer spells and ranks.
-- Without one, rank 1 spells come from the static levels and a one-off nudge asks you
-- to open the trainer so higher ranks can be tracked.
L.TRAINING_MAX_LINES = 6

function L.EvaluateTraining(snap, G, class)
    local tr = snap.training
    if not tr or not tr.levels then return nil end
    local level, known = snap.level or 1, snap.known or {}
    local ready, quests, cost = {}, {}, 0
    local cache = tr.cache and tr.cache.services
    if cache then
        for _, s in ipairs(cache) do
            local req = tonumber(s.req) or 0
            -- No state at all (old caches): a rankless known spell counts as trained. With a state
            -- (every Forever row) only "used" does, or new ranks of known spells would hide.
            local trained = s.state == "used"
                or (s.state == nil and (s.rank == nil or s.rank == "") and known[s.name])
            if not trained and req <= level and s.name then
                ready[#ready + 1] = { name = s.name, rank = s.rank, req = req }
                cost = cost + (tonumber(s.cost) or 0)
            end
        end
    end
    for spell, lvl in pairs(tr.levels) do
        if lvl <= level and not known[spell] and not (tr.skip and tr.skip[spell]) then
            if tr.quest and tr.quest[spell] then
                quests[#quests + 1] = { name = spell, req = lvl }
            elseif not cache then
                ready[#ready + 1] = { name = spell, req = lvl }
            end
        end
    end
    local function byLevel(a, b)
        if a.req ~= b.req then return a.req < b.req end
        if a.name ~= b.name then return a.name < b.name end
        return (a.rank or "") < (b.rank or "")
    end
    table.sort(ready, byLevel); table.sort(quests, byLevel)

    local items, status = {}, L.OK
    local shown = 0
    for _, r in ipairs(ready) do
        shown = shown + 1
        if shown <= L.TRAINING_MAX_LINES then
            local rank = (r.rank and r.rank ~= "") and (" (" .. r.rank .. ")") or ""
            items[#items + 1] = { text = ("Trainer: %s%s - level %d"):format(r.name, rank, r.req), status = L.BAD }
        end
    end
    if #ready > L.TRAINING_MAX_LINES then
        items[#items + 1] = { text = ("...and %d more at your trainer"):format(#ready - L.TRAINING_MAX_LINES), status = L.BAD }
    end
    if #ready > 0 then status = L.BAD end
    for _, q in ipairs(quests) do
        items[#items + 1] = { text = ("Class quest: %s - from level %d"):format(q.name, q.req), status = L.WARN }
        status = worst(status, L.WARN)
    end
    if not cache then
        items[#items + 1] = { text = "Open your class trainer once to track new ranks", status = L.WARN }
        status = worst(status, L.WARN)
    elseif #items == 0 then
        items[#items + 1] = { text = "Nothing new to train", status = L.OK }
    end
    local title = "Training"
    if #ready > 0 and cost > 0 then title = ("Training (%d ready, %s)"):format(#ready, L.FormatMoney(cost)) end
    return { title = title, status = status, items = items, cost = cost, ready = #ready }
end

-- Copper -> "1g 20s 5c" (zero parts dropped).
function L.FormatMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then return "0c" end
    local g, sv, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if sv > 0 then parts[#parts + 1] = sv .. "s" end
    if c > 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

-- GetTrainerServiceInfo(i) returns name, rank, state on the classic client but
-- name, state, icon on Forever (no rank at all). Returns state, rank for either order.
local TRAINER_STATES = { available = true, unavailable = true, used = true, header = true }
function L.NormaliseTrainerService(second, third)
    if type(second) == "string" and TRAINER_STATES[second] then
        return second, nil
    end
    local state = (type(third) == "string" and TRAINER_STATES[third]) and third or nil
    local rank = (type(second) == "string" and second ~= "") and second or nil
    return state, rank
end

-- "Rank N" from a rank table ({ {id, lvl}, ... }, rank 1 first) when the trainer gives none:
-- the rank whose level matches the service's required level. nil for single-rank spells.
function L.RankFromLevel(rankList, req)
    if type(rankList) ~= "table" or #rankList < 2 or type(req) ~= "number" then return nil end
    for i, r in ipairs(rankList) do
        if r.lvl == req then return ("Rank %d"):format(i) end
    end
    return nil
end

-- Trainer service list -> cache entries. services = { { name, rank, state, req, cost } }
-- as read from the trainer window. Keeps class spells only: names the static trainer
-- table knows, spells already in the spellbook, or anything with a rank.
-- Returns nil when nothing looks like a class spell (weapon master, profession trainer).
-- rankTable (optional, Data.spellRanks) fills in "Rank N" when the client gives no rank.
function L.TrainerCacheFrom(services, levels, known, rankTable)
    local out, classLike = {}, false
    for _, s in ipairs(services or {}) do
        if s.name and s.state ~= "header" then
            local isRank = type(s.rank) == "string" and s.rank:find("%d") ~= nil
            local inTable = levels and levels[s.name] ~= nil
            if inTable then classLike = true end
            if inTable or isRank or (known and known[s.name]) then
                local req = tonumber(s.req) or 0
                local rank = (type(s.rank) == "string" and s.rank ~= "") and s.rank or nil
                if not rank and rankTable then rank = L.RankFromLevel(rankTable[s.name], req) end
                out[#out + 1] = { name = s.name, rank = rank, state = s.state,
                                  req = req, cost = tonumber(s.cost) or 0 }
            end
        end
    end
    if not classLike then return nil end
    return { services = out }
end

---------------------------------------------------------------------------
-- Buff watch (self only)
---------------------------------------------------------------------------
-- Seconds -> short label: 1h, 12m, 45s.
function L.FormatRemaining(sec)
    if type(sec) ~= "number" or sec <= 0 then return "" end
    if sec >= 3600 then return ("%dh"):format(math.floor(sec / 3600 + 0.5)) end
    if sec >= 60 then return ("%dm"):format(math.floor(sec / 60 + 0.5)) end
    return ("%ds"):format(math.floor(sec))
end

-- tracked = { { key, label, accept = {names}, weapon = bool, icon } }
-- auras   = { [name] = { icon, expirationTime, duration } } (your helpful auras)
-- weapon  = { mainHand = bool, mainHandMs = number } (temporary weapon enchant)
-- Returns { { key, label, icon, up, remaining } } in tracked order.
-- blocked = { helpful = bool, harmful = bool } (optional): that list is the last known one because
-- the latest aura read was blocked. Its time left is not trusted (st.stale), so the alert panel
-- will not show an amber warning from it. 0.7.3: a buff whose known expiry has passed is gone
-- even when blocked (Forever blocks every aura read in combat; your own recasts are seen from
-- the cast event and update the list, see BW.OnBuffCast). A debuff in a blocked list is still
-- held, as before. An aura flagged fresh (read in this update, see L.MergeAuraRead) is trusted.
-- covered = { [key] = true } (optional, 0.7.3): entries whose cast bounced off a stronger buff
-- ("A more powerful spell is already active"). Shown as up (st.covered) while not seen up.
function L.BuffWatchState(tracked, auras, now, weapon, harmful, blocked, covered)
    local out = {}
    auras = auras or {}
    harmful = harmful or {}
    blocked = blocked or {}
    covered = covered or {}
    for _, t in ipairs(tracked or {}) do
        local st = { key = t.key, label = t.label or t.key, icon = t.icon, up = false, harmful = t.harmful }
        if t.weapon then
            st.up = weapon and weapon.mainHand and true or false
            if st.up and weapon.mainHandMs then st.remaining = weapon.mainHandMs / 1000 end
        else
            -- Debuffs (harmful = true) are read from the harmful aura list.
            local src = t.harmful and harmful or auras
            local held = (t.harmful and blocked.harmful or (not t.harmful and blocked.helpful)) and true or false
            for _, name in ipairs(t.accept or { t.key }) do
                local a = src[name]
                local exp = a and tonumber(a.expirationTime)
                local guess = a and (a.estimated or (held and not a.fresh))   -- expiry is not from this read
                -- Past its expiry time it has fallen off. A buff's expiry is believed even in a blocked
                -- read (unless it is an estimate); a debuff in a blocked read is held instead.
                local trustExp = not guess or (not t.harmful and not a.estimated)
                if a and exp and exp > 0 and now and exp <= now and trustExp then a = nil end
                if a then
                    st.up = true
                    st.icon = a.icon or st.icon
                    if guess then st.stale = true end
                    if exp and exp > 0 and now and exp > now then st.remaining = exp - now end
                    break
                end
            end
            if not st.up and not t.harmful and covered[t.key] then
                st.up = true
                st.covered = true
            end
        end
        out[#out + 1] = st
    end
    return out
end

-- 0.7.3: a partly blocked aura read (some auras secret in combat). last = the last known list,
-- seen = the auras that were readable in this read. Readable ones are flagged fresh (their state
-- is from this read, so it is trusted); the rest keep their last known state. Fresh flags from an
-- earlier read are dropped. Returns a new table; neither input is changed.
function L.MergeAuraRead(last, seen)
    local out = {}
    for name, a in pairs(last or {}) do
        out[name] = { icon = a.icon, expirationTime = a.expirationTime, estimated = a.estimated }
    end
    for name, a in pairs(seen or {}) do
        out[name] = { icon = a.icon, expirationTime = a.expirationTime, estimated = a.estimated, fresh = true }
    end
    return out
end

-- 0.7.3: "A more powerful spell is already active" on a tracked buff cast on yourself.
-- names = set of helpful aura names on you when it bounced (one of them is the stronger buff),
-- or nil when that read was blocked; at = GetTime().
L.BOUNCE_MAX_SECS = 3600
function L.NewBounce(names, at)
    local copy
    if names then
        copy = {}
        for n in pairs(names) do copy[n] = true end
    end
    return { names = copy, at = at }
end

-- Which of the buffs on you could be the stronger one. names = set of helpful aura names on you
-- (nil when the read was blocked: returns nil). Left out, because they cannot be what blocked
-- the cast and they come and go all the time (a shield or a heal over time dropping used to end
-- the cover within seconds): your own spells (known = set of spell names you know) and short
-- buffs (durations = { [name] = full seconds }, L.BOUNCE_REF_MAX_SHORT or less). If that leaves
-- nothing, every name is kept, as before.
L.BOUNCE_REF_MAX_SHORT = 180
function L.BounceRefs(names, known, durations)
    if not names then return nil end
    local refs, n = {}, 0
    for name in pairs(names) do
        local d = durations and tonumber(durations[name])
        local short = d and d > 0 and d <= L.BOUNCE_REF_MAX_SHORT
        if not (known and known[name]) and not short then
            refs[name] = true
            n = n + 1
        end
    end
    if n == 0 then
        for name in pairs(names) do refs[name] = true end
    end
    return refs
end

-- Bounces kept in the saved variables, so a reload or relog does not bring the alert back.
-- saved = { [key] = { names, wall } } (wall = time() at the bounce), wallNow = time(),
-- now = GetTime(). Returns a new table of the ones still inside L.BOUNCE_MAX_SECS, with `at`
-- moved onto this session's clock.
function L.RestoreBounces(saved, wallNow, now)
    local out = {}
    if type(saved) ~= "table" or type(wallNow) ~= "number" or type(now) ~= "number" then return out end
    for key, b in pairs(saved) do
        local wall = type(b) == "table" and tonumber(b.wall)
        local age = wall and (wallNow - wall)
        if type(key) == "string" and age and age >= 0 and age <= L.BOUNCE_MAX_SECS then
            local names
            if type(b.names) == "table" then
                names = {}
                for n in pairs(b.names) do if type(n) == "string" then names[n] = true end end
            end
            out[key] = { names = names, at = now - age, wall = wall }
        end
    end
    return out
end

-- Does a bounce still cover its buff? current = helpful aura list from a clean read, or nil when
-- the read was blocked (nothing to check against, so it holds). It ends when any aura that was on
-- you at the bounce has gone (the stronger buff may be the one that fell off), or after
-- L.BOUNCE_MAX_SECS. A bounce taken during a blocked read uses the first clean read as its
-- reference (b.names is filled in).
function L.BounceHolds(b, current, now)
    if type(b) ~= "table" then return false end
    if now and b.at and now - b.at > L.BOUNCE_MAX_SECS then return false end
    if not current then return true end
    if not b.names then
        b.names = {}
        for n in pairs(current) do b.names[n] = true end
        return true
    end
    for n in pairs(b.names) do
        if not current[n] then return false end
    end
    return true
end

-- Is a bounce error about a cast on yourself? sentTarget = target name from UNIT_SPELLCAST_SENT
-- for that cast (nil when no SENT was seen), myName = UnitName("player");
-- targetIsOther = true when your current target is someone else you could buff.
function L.BounceIsSelf(sentTarget, myName, targetIsOther)
    if sentTarget ~= nil then
        return sentTarget == "" or sentTarget == myName
    end
    return not targetIsOther
end

---------------------------------------------------------------------------
-- Weapon imbue detection. Forever returns nothing from GetWeaponEnchantInfo
-- for Shaman imbues, so the main-hand state is worked out from several sources.
---------------------------------------------------------------------------
L.IMBUE_WORDS = { "Rockbiter", "Flametongue", "Frostbrand", "Windfury" }
L.IMBUE_SPELLS = { ["Rockbiter Weapon"] = true, ["Flametongue Weapon"] = true,
                   ["Frostbrand Weapon"] = true, ["Windfury Weapon"] = true }
L.IMBUE_DEFAULT_SECS = 3600   -- Forever imbues last 60 min (vanilla was 5)

local function imbueWord(text)
    if type(text) ~= "string" then return nil end
    for _, w in ipairs(L.IMBUE_WORDS) do
        if text:sub(1, #w) == w and not text:find("Totem") then return w end
    end
    return nil
end

-- "(59 min)" / "(30 sec)" / "(1 hour)" -> seconds, or nil.
function L.ParseDurationText(text)
    if type(text) ~= "string" then return nil end
    local n, unit = text:match("%((%d+)%s*(%a+)%)")
    n = tonumber(n)
    if not n then return nil end
    unit = unit:lower()
    if unit:find("^s") then return n end
    if unit:find("^m") then return n * 60 end
    if unit:find("^h") then return n * 3600 end
    return nil
end

-- Tooltip lines of the main-hand item (strings). nil = tooltip not readable (unknown).
-- Returns false when readable and no imbue line, else true, secondsLeft (may be nil).
function L.ImbueFromTooltip(lines)
    if type(lines) ~= "table" then return nil end
    for _, text in ipairs(lines) do
        -- "Rockbiter 3 (59 min)", or "Rockbiter 3" with no time. An item called "Windfury Blade" does not match.
        if imbueWord(text) then
            local secs = L.ParseDurationText(text)
            if secs or text:match("^%a+ %d+%s*$") then return true, secs end
        end
    end
    return false
end

-- Helpful auras { [name] = { expirationTime } }: an imbue aura, if Forever shows one.
-- Returns true, expirationTime (may be nil) or false.
function L.ImbueFromAuras(auras)
    for name, a in pairs(auras or {}) do
        if imbueWord(name) then return true, a and tonumber(a.expirationTime) end
    end
    return false
end

-- src = { api = { has, ms }, aura = { up, exp }, tooltip = { up, secs } or nil (unreadable),
--         noWeapon = bool, cast = { at, dur } }
-- Order: enchant API, imbue aura, tooltip (authoritative when readable), cast timer.
-- Returns { mainHand = bool, mainHandMs = number|nil, source = string }.
function L.ResolveWeapon(src, now)
    src = src or {}
    now = now or 0
    if src.noWeapon then return { mainHand = false, source = "no weapon" } end
    local api = src.api
    if api and api.has then return { mainHand = true, mainHandMs = tonumber(api.ms), source = "enchant api" } end
    local aura = src.aura
    if aura and aura.up then
        local exp = tonumber(aura.exp)
        local ms = (exp and exp > now) and (exp - now) * 1000 or nil
        return { mainHand = true, mainHandMs = ms, source = "aura" }
    end
    local tip = src.tooltip
    if tip then
        if tip.up then
            return { mainHand = true, mainHandMs = tip.secs and tip.secs * 1000 or nil, source = "tooltip" }
        end
        return { mainHand = false, source = "tooltip" }
    end
    local cast = src.cast
    if cast and tonumber(cast.at) then
        local left = cast.at + (tonumber(cast.dur) or L.IMBUE_DEFAULT_SECS) - now
        if cast.at <= now and left > 0 then return { mainHand = true, mainHandMs = left * 1000, source = "cast timer" } end
    end
    return { mainHand = false, source = "none" }
end

-- Rows for the Buff watch dropdown.
-- classList = D.buffWatch[class]; known = set of spell names; current = { [name] = icon }
-- tracked = saved list. Class buffs show once you know any spell that casts them
-- (or when already tracked); then Well Fed; then anything currently on you.
-- Returns { { key, label, accept, weapon, icon, checked } }.
function L.BuffWatchCandidates(classList, known, current, tracked)
    local isTracked = {}
    for _, t in ipairs(tracked or {}) do isTracked[t.key] = true end
    local rows, covered = {}, {}
    local function add(e)
        if covered[e.key] then return end
        e.checked = isTracked[e.key] or false
        rows[#rows + 1] = e
        covered[e.key] = true
        for _, n in ipairs(e.accept or {}) do covered[n] = true end
    end
    for _, e in ipairs(classList or {}) do
        local learnt = false
        for _, n in ipairs(e.needs or e.accept or {}) do if known and known[n] then learnt = true end end
        if learnt or isTracked[e.key] then
            add({ key = e.key, label = e.label or e.key, accept = e.accept, weapon = e.weapon, icon = e.icon })
        end
    end
    add({ key = "Well Fed", label = "Well Fed", accept = { "Well Fed" } })
    -- Tracked entries that came from "currently on you" stay listed after they fall off.
    for _, t in ipairs(tracked or {}) do
        if not covered[t.key] and not t.harmful then add({ key = t.key, label = t.label or t.key, accept = t.accept or { t.key },
                                         weapon = t.weapon, icon = t.icon }) end
    end
    local names = {}
    for name in pairs(current or {}) do if not covered[name] then names[#names + 1] = name end end
    table.sort(names)
    for _, name in ipairs(names) do
        local icon = current[name]
        add({ key = name, label = name, accept = { name }, icon = icon ~= true and icon or nil })
    end
    return rows
end

-- Debuff rows for the Buff watch dropdown (debuffs on you only).
-- classList = D.debuffWatch[class]; common = D.debuffWatch.ALL; current = { [name] = icon }
-- harmful auras on you now; tracked = saved list. Same row shape as BuffWatchCandidates,
-- every row flagged harmful.
function L.DebuffWatchCandidates(classList, common, current, tracked)
    local isTracked = {}
    for _, t in ipairs(tracked or {}) do if t.harmful then isTracked[t.key] = true end end
    local rows, covered = {}, {}
    local function add(e)
        if covered[e.key] then return end
        e.harmful = true
        e.checked = isTracked[e.key] or false
        rows[#rows + 1] = e
        covered[e.key] = true
        for _, n in ipairs(e.accept or {}) do covered[n] = true end
    end
    for _, list in ipairs({ classList or {}, common or {} }) do
        for _, e in ipairs(list) do
            add({ key = e.key, label = e.label or e.key, accept = e.accept or { e.key }, icon = e.icon })
        end
    end
    for _, t in ipairs(tracked or {}) do
        if t.harmful then add({ key = t.key, label = t.label or t.key, accept = t.accept or { t.key }, icon = t.icon }) end
    end
    local names = {}
    for name in pairs(current or {}) do if not covered[name] then names[#names + 1] = name end end
    table.sort(names)
    for _, name in ipairs(names) do
        local icon = current[name]
        add({ key = name, label = name, accept = { name }, icon = icon ~= true and icon or nil })
    end
    return rows
end

---------------------------------------------------------------------------
-- Alert panel (0.7.0)
-- Each tracked entry has a mode (entry.alert):
--   nil       = small icon on your bar (buffs only, the 0.6.0 behaviour)
--   "missing" = alert panel: flashes red when it is NOT on you
--   "present" = alert panel: flashes red while it IS on you
-- Debuffs never sit on the bar; they default to "present".
---------------------------------------------------------------------------
function L.AlertMode(entry)
    if not entry then return nil end
    if entry.alert == "missing" or entry.alert == "present" then return entry.alert end
    if entry.harmful then return "present" end
    return nil
end

function L.IsPanelEntry(entry) return L.AlertMode(entry) ~= nil end

function L.DefaultAlertMode(harmful) return harmful and "present" or nil end

-- Mode button cycle. Buffs: bar -> missing -> present -> bar. Debuffs: present <-> missing.
function L.NextAlertMode(mode, harmful)
    if harmful then return mode == "present" and "missing" or "present" end
    if mode == nil then return "missing" end
    if mode == "missing" then return "present" end
    return nil
end

function L.AlertModeLabel(mode)
    if mode == "missing" then return "Panel: gone" end
    if mode == "present" then return "Panel: on" end
    return "Bar"
end

-- What the alert panel shows. tracked = saved list; states = BuffWatchState(tracked, ...) in the
-- same order; warnSecs = amber warning this long before a "missing" buff runs out (0/nil = never).
-- Returns { { id, key, label, icon, level = "alert"|"warn", remaining, mode, harmful } }.
function L.AlertState(tracked, states, warnSecs)
    local out = {}
    for i, t in ipairs(tracked or {}) do
        local st = states and states[i]
        local mode = L.AlertMode(t)
        if st and mode then
            local level
            if mode == "missing" then
                if not st.up then
                    level = "alert"
                elseif warnSecs and warnSecs > 0 and st.remaining and st.remaining <= warnSecs and not st.stale then
                    level = "warn"
                end
            elseif st.up then
                level = "alert"
            end
            if level then
                out[#out + 1] = { id = (t.harmful and "-" or "+") .. t.key, key = t.key, label = st.label,
                                  icon = st.icon, level = level, remaining = st.remaining, mode = mode,
                                  harmful = t.harmful }
            end
        end
    end
    return out
end

-- Alerts that have just started (for the sound). prev = set from the last check, or nil on the
-- first check after login so alerts already showing stay quiet. Returns newCount, newSet.
function L.NewAlerts(prev, shown)
    local set, n = {}, 0
    for _, a in ipairs(shown or {}) do
        if a.level == "alert" then
            set[a.id] = true
            if prev and not prev[a.id] then n = n + 1 end
        end
    end
    return n, set
end

-- Bar icon sizes offered in the dropdown (pixels); 22 is the 0.6.0 size.
L.BUFF_ICON_SIZES = { 16, 20, 22, 26, 30, 36, 44 }
function L.ClampBuffIconSize(px)
    px = tonumber(px) or 22
    if px < 16 then return 16 end
    if px > 44 then return 44 end
    return math.floor(px + 0.5)
end

-- Warning times offered in the dropdown (Off, or 10 to 30 s), and a clamp for saved values.
L.WARN_CHOICES = { 0, 10, 15, 20, 25, 30 }
function L.ClampWarn(secs)
    secs = tonumber(secs) or 30
    if secs <= 0 then return 0 end
    if secs < 10 then return 10 end
    if secs > 30 then return 30 end
    return math.floor(secs + 0.5)
end

-- A saved sound choice that is no longer offered (e.g. a test build's own-file option)
-- falls back to the first sound.
function L.ValidSound(list, key)
    for _, s in ipairs(list or {}) do if s.key == key then return key end end
    return list and list[1] and list[1].key
end

-- What to play: returns "file", path | "kit", id | nil (off or unknown).
function L.AlertSound(list, key)
    for _, s in ipairs(list or {}) do
        if s.key == key then
            if s.file then return "file", s.file end
            if s.kit then return "kit", s.kit end
            return nil
        end
    end
    return nil
end

-- Returns ordered list of sections plus overall status.
function L.EvaluateGoals(snap, G, class)
    local sections, overall = {}, L.OK
    local fns = { L.EvaluateGear, L.EvaluateTraining, L.EvaluateConsumables, L.EvaluateBuffs, L.EvaluateReagents }
    for _, fn in ipairs(fns) do
        local sec = fn(snap, G, class)
        if sec then
            sections[#sections + 1] = sec
            overall = worst(overall, sec.status)
        end
    end
    return sections, overall
end

---------------------------------------------------------------------------
-- Sequence spell awareness
---------------------------------------------------------------------------
-- Spells that are always usable even if a spellbook scan misses them.
L.ALWAYS_KNOWN = { ["Shoot"] = true, ["Attack"] = true, ["Auto Shot"] = true }

-- Spell names referenced by a /cast or /castsequence line.
function L.SpellsInMacroLine(line)
    local out = {}
    if type(line) ~= "string" then return out end
    for sub in (line .. "\n"):gmatch("(.-)\n") do
        local cmd, rest = sub:match("^%s*/(%S+)%s*(.*)$")
        cmd = cmd and cmd:lower()
        if cmd == "cast" or cmd == "castsequence" then
            for clause in (rest .. ";"):gmatch("([^;]*);") do
                clause = (clause:gsub("%b[]", ""))
                clause = (clause:gsub("reset=%S+", ""))
                for part in clause:gmatch("[^,]+") do
                    local n = L.Trim(part)
                    n = (n:gsub("^!", ""))
                    n = L.Trim((n:gsub("%(.-%)%s*$", "")))
                    if n ~= "" and n:lower() ~= "null" then out[#out + 1] = n end
                end
            end
        end
    end
    return out
end

-- Drops lines that reference spells you don't know yet. Returns the filtered
-- sequence plus a sorted list of the spells it is waiting for.
function L.FilterSequence(seq, isKnown)
    local waitingSet = {}
    local function ok(line)
        local good = true
        for _, n in ipairs(L.SpellsInMacroLine(line)) do
            if not (L.ALWAYS_KNOWN[n] or isKnown(n)) then waitingSet[n] = true; good = false end
        end
        return good
    end
    local function filter(list)
        local o = {}
        for _, l in ipairs(list or {}) do if ok(l) then o[#o + 1] = l end end
        return o
    end
    local J = L.JoinContinuations
    local out = { name = seq and seq.name, keyPress = filter(J(seq and seq.keyPress)),
                  steps = filter(J(seq and seq.steps)), postMacro = filter(J(seq and seq.postMacro)) }
    local waiting = {}
    for n in pairs(waitingSet) do waiting[#waiting + 1] = n end
    table.sort(waiting)
    return out, waiting
end

---------------------------------------------------------------------------
-- Talent plans
---------------------------------------------------------------------------
-- "Wand*2 ST*5 MF" -> { "Wand", "Wand", "ST", "ST", ... } (one entry per point)
function L.ExpandBuild(str)
    local pts = {}
    for tok in (str or ""):gmatch("%S+") do
        local n, k = tok:match("^([^*]+)%*?(%d*)$")
        for _ = 1, tonumber(k) or 1 do pts[#pts + 1] = n end
    end
    return pts
end

-- talents: { [abbr] = { tree=, row=, max=, pre= } }. Returns list of errors.
function L.ValidateBuild(points, talents, startLevel)
    local errs, ranks, spent = {}, {}, {}
    startLevel = startLevel or 10
    for i, a in ipairs(points) do
        local t = talents[a]
        local lvl = startLevel + i - 1
        if not t then
            errs[#errs + 1] = ("L%d unknown talent %s"):format(lvl, a)
        else
            local inTree = spent[t.tree] or 0
            if inTree < 5 * (t.row - 1) then errs[#errs + 1] = ("L%d %s row %d needs %d points in tree"):format(lvl, a, t.row, 5 * (t.row - 1)) end
            if t.pre and (ranks[t.pre] or 0) < talents[t.pre].max then errs[#errs + 1] = ("L%d %s needs %s maxed"):format(lvl, a, t.pre) end
            if (ranks[a] or 0) >= t.max then errs[#errs + 1] = ("L%d %s over max rank"):format(lvl, a) end
            ranks[a] = (ranks[a] or 0) + 1
            spent[t.tree] = inTree + 1
        end
    end
    if #points > 51 then errs[#errs + 1] = ("%d points (max 51)"):format(#points) end
    return errs
end

-- Plan state at a level.
-- actual: { [abbr] = rank } or nil when the talent API is unavailable.
-- Returns { rows = { {abbr, planned (by now), total, actual, firstLevel, status} },
--           pointsNow, nextLevel, nextAbbr, nextRank }
-- status: "done" | "missing" | "partial" | "future"
function L.TalentPlan(points, level, actual, startLevel)
    startLevel = startLevel or 10
    local pointsNow = math.max(0, math.min(#points, level - startLevel + 1))
    local order, rowsBy = {}, {}
    for i, a in ipairs(points) do
        local r = rowsBy[a]
        if not r then
            r = { abbr = a, planned = 0, total = 0, firstLevel = startLevel + i - 1 }
            rowsBy[a] = r
            order[#order + 1] = r
        end
        r.total = r.total + 1
        if i <= pointsNow then r.planned = r.planned + 1 end
    end
    for _, r in ipairs(order) do
        r.actual = actual and (actual[r.abbr] or 0) or nil
        if r.planned == 0 then r.status = "future"
        elseif r.actual == nil then r.status = "done"
        elseif r.actual >= r.planned then r.status = "done"
        elseif r.actual > 0 then r.status = "partial"
        else r.status = "missing" end
    end
    local plan = { rows = order, pointsNow = pointsNow }
    local nxt = pointsNow + 1
    if points[nxt] then
        plan.nextLevel = startLevel + nxt - 1
        plan.nextAbbr = points[nxt]
        local rank = 0
        for i = 1, nxt do if points[i] == points[nxt] then rank = rank + 1 end end
        plan.nextRank = rank
    end
    -- Points the player has spent off-plan (only when actual ranks are known).
    if actual then
        local offPlan = {}
        for a, rk in pairs(actual) do
            local planned = rowsBy[a] and rowsBy[a].planned or 0
            if rk > planned then offPlan[#offPlan + 1] = a end
        end
        table.sort(offPlan)
        plan.offPlan = offPlan
    end
    return plan
end

-- Bar size limits for the resize grip.
L.BAR_W_MIN, L.BAR_W_MAX, L.BAR_H_MIN, L.BAR_H_MAX = 60, 300, 18, 80
function L.ClampBarSize(w, h)
    w = math.floor((w or 0) + 0.5)
    h = math.floor((h or 0) + 0.5)
    w = math.max(L.BAR_W_MIN, math.min(L.BAR_W_MAX, w))
    h = math.max(L.BAR_H_MIN, math.min(L.BAR_H_MAX, h))
    return w, h
end

-- Key capture for the sequence binding. Returns a binding string such as
-- "SHIFT-F" or "1", "cancel" for Escape, or nil for a bare modifier press.
local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
                        LMETA = true, RMETA = true, UNKNOWN = true }
function L.KeyFromInput(key, alt, ctrl, shift)
    if type(key) ~= "string" or key == "" or MODIFIER_KEYS[key] then return nil end
    if key == "ESCAPE" then return "cancel" end
    return (alt and "ALT-" or "") .. (ctrl and "CTRL-" or "") .. (shift and "SHIFT-" or "") .. key
end

---------------------------------------------------------------------------
-- Sequence step builder (used by the step picker rows)
---------------------------------------------------------------------------
L.STEP_MODES = {
    { key = "enemy", label = "On enemy" },
    { key = "dot",   label = "Enemy, once" },
    { key = "self",  label = "On me" },
    { key = "heal",  label = "Mouseover/me" },
}
-- Damage-over-time spells: default to "once per target" so they aren't recast every loop.
L.DOT_SPELLS = { ["Shadow Word: Pain"] = true, ["Devouring Plague"] = true, ["Hex of Weakness"] = true,
                 ["Vampiric Touch"] = true, ["Corruption"] = true, ["Curse of Agony"] = true,
                 ["Immolate"] = true, ["Moonfire"] = true, ["Insect Swarm"] = true, ["Serpent Sting"] = true }

function L.BuildStep(spell, mode)
    spell = L.Trim(spell)
    if spell == "" then return nil end
    if mode == "dot" then return ("/castsequence [harm,nodead] reset=target %s, null"):format(spell) end
    if mode == "self" then return "/cast [@player] " .. spell end
    if mode == "heal" then return "/cast [@mouseover,help,nodead][@player] " .. spell end
    -- "!" stops a repeat press toggling auto-repeat (wand) off.
    if spell == "Shoot" then spell = "!Shoot" end
    return "/cast [harm,nodead] " .. spell
end

-- Recognises lines the builder wrote. Returns spell, mode or nil (custom line).
function L.ParseStep(line)
    line = L.Trim(line)
    local s = line:match("^/castsequence %[harm,nodead%] reset=target (.-), null$")
    if s then return s, "dot" end
    s = line:match("^/cast %[@mouseover,help,nodead%]%[@player%] (.+)$")
    if s then return s, "heal" end
    s = line:match("^/cast %[@player%] (.+)$")
    if s then return s, "self" end
    s = line:match("^/cast %[harm,nodead%] (.+)$")
    if s then return (s:gsub("^!", "")), "enemy" end
    return nil
end

function L.DefaultStepMode(spell, helpful)
    if L.DOT_SPELLS[spell] then return "dot" end
    if helpful then return "self" end
    return "enemy"
end

function L.NextStepMode(mode)
    for i, m in ipairs(L.STEP_MODES) do
        if m.key == mode then return L.STEP_MODES[i % #L.STEP_MODES + 1].key end
    end
    return L.STEP_MODES[1].key
end

function L.StepModeLabel(mode)
    for _, m in ipairs(L.STEP_MODES) do if m.key == mode then return m.label end end
    return "Custom"
end

-- A macro line that doesn't start with "/" or "#" would be *said in chat*.
-- Treat it as a wrapped continuation of the previous line.
function L.JoinContinuations(lines)
    local out = {}
    for _, l in ipairs(lines or {}) do
        local t = L.Trim(l)
        if t ~= "" then
            local c = t:sub(1, 1)
            if c ~= "/" and c ~= "#" and #out > 0 then
                out[#out] = out[#out] .. " " .. t
            else
                out[#out + 1] = t
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Why isn't a spell usable yet? (level, trainer, talent)
---------------------------------------------------------------------------
-- Level at which a build first takes a talent, or nil.
function L.BuildLevelOf(points, abbr, startLevel)
    startLevel = startLevel or 10
    for i, a in ipairs(points or {}) do if a == abbr then return startLevel + i - 1 end end
    return nil
end

-- ctx = { level, isKnown(fn), trainer = {name=lvl}, activeTalents = {name=abbr},
--         talents = TalentData talents, points = expanded build, buildLabel }
-- Returns { state, text, level, abbr }
--   known | level (not high enough) | trainer (go train) | talent_later |
--   talent_due (spend the point) | talent_notinbuild | unknown
function L.SpellStatus(spell, ctx)
    if ctx.isKnown(spell) or L.ALWAYS_KNOWN[spell] then return { state = "known", text = "" } end
    local abbr = ctx.activeTalents and ctx.activeTalents[spell]
    if abbr then
        local t = ctx.talents[abbr]
        local treeName = ((ctx.trees or { "Discipline", "Holy", "Shadow" })[t.tree]) or "?"
        local at = L.BuildLevelOf(ctx.points, abbr, 10)
        if not at then
            return { state = "talent_notinbuild", abbr = abbr,
                text = ("%s is a %s talent your build (%s) never takes - remove this step or pick a build that has it"):format(
                    spell, treeName, ctx.buildLabel or "?") }
        end
        if ctx.level >= at then
            return { state = "talent_due", abbr = abbr, level = at,
                text = ("Spend a talent point: %s (%s, row %d) - your build takes it at level %d"):format(
                    spell, treeName, t.row, at) }
        end
        return { state = "talent_later", abbr = abbr, level = at,
            text = ("%s talent - your build takes it at level %d"):format(spell, at) }
    end
    local lvl = ctx.trainer and ctx.trainer[spell]
    if lvl then
        if ctx.level >= lvl then
            return { state = "trainer", level = lvl, text = ("Train %s at your class trainer (available from level %d)"):format(spell, lvl) }
        end
        return { state = "level", level = lvl, text = ("%s is learned at level %d"):format(spell, lvl) }
    end
    return { state = "unknown", text = spell .. " is not in your spellbook" }
end

-- Short label for a greyed step row.
function L.SpellStatusShort(st)
    if st.state == "level" then return "lvl " .. st.level end
    if st.state == "trainer" then return "train it" end
    if st.state == "talent_later" then return "talent @" .. st.level end
    if st.state == "talent_due" then return "spend talent" end
    if st.state == "talent_notinbuild" then return "not in build" end
    if st.state == "unknown" then return "unknown" end
    return ""
end

-- Builds a sequence from a template, dropping steps whose talent spell the
-- build never takes.
function L.SequenceFromTemplate(tpl, points, activeTalents)
    local inBuild = {}
    for _, a in ipairs(points or {}) do inBuild[a] = true end
    local steps = {}
    for _, s in ipairs(tpl.steps) do
        local abbr = activeTalents and activeTalents[s[1]]
        if not abbr or inBuild[abbr] then steps[#steps + 1] = L.BuildStep(s[1], s[2]) end
    end
    local kp = {}
    for _, l in ipairs(tpl.keyPress or {}) do kp[#kp + 1] = l end
    return { name = tpl.name, keyPress = kp, steps = steps, postMacro = {} }
end

---------------------------------------------------------------------------
-- Cast log ring buffer (oldest first). Repeated successful casts of the same
-- spell in a row (wand shots) collapse into one entry with a count.
---------------------------------------------------------------------------
function L.LogPush(log, entry, max)
    local last = log[#log]
    if entry.kind == "cast" and last and last.kind == "cast" and last.spell == entry.spell then
        last.count = (last.count or 1) + 1
        last.time = entry.time
        return log
    end
    log[#log + 1] = entry
    while #log > (max or 80) do table.remove(log, 1) end
    return log
end

-- Newest first, at most n entries.
function L.LogLines(log, n)
    local out = {}
    for i = #log, math.max(1, #log - n + 1), -1 do out[#out + 1] = log[i] end
    return out
end

-- Priority mode: every step goes into ONE macro, top to bottom. On each press
-- WoW tries the lines in order; a line that can't cast (cooldown, no mana,
-- castsequence already on "null") falls through to the next, so the first
-- usable spell fires. Returns { macro } and errors.
function L.BuildPriorityMacro(seq)
    local lines = {}
    local function add(list)
        for _, l in ipairs(list or {}) do
            local t = L.Trim(l); if t ~= "" then lines[#lines + 1] = t end
        end
    end
    add(seq and seq.keyPress); add(seq and seq.steps); add(seq and seq.postMacro)
    local hasStep = false
    for _, l in ipairs((seq and seq.steps) or {}) do if L.Trim(l) ~= "" then hasStep = true end end
    if not hasStep then return {}, { "sequence has no steps" } end
    local text = table.concat(lines, "\n")
    if #text > L.MACRO_LIMIT then
        return {}, { ("priority macro is %d chars (limit %d) - remove a step"):format(#text, L.MACRO_LIMIT) }
    end
    return { text }, {}
end

---------------------------------------------------------------------------
-- Insights (0.8.0): local usage counts, kept per day. Pure helpers.
---------------------------------------------------------------------------
L.INS_VERSION = 1
L.INS_KEEP_DAYS = 45
L.INS_SOFT_BYTES, L.INS_HARD_BYTES = 64 * 1024, 128 * 1024
L.INS_KEY_CAP = 200     -- distinct keys per counter table per day

-- Mouse button name -> number used by the click slots ("LeftButton" -> 1).
local BUTTON_NUM = { LeftButton = 1, RightButton = 2, MiddleButton = 3, Button4 = 4, Button5 = 5 }
function L.InsButtonNumber(button)
    if type(button) == "number" then return button end
    return BUTTON_NUM[button] or tonumber(tostring(button or ""):match("(%d+)$"))
end

-- Modifier prefix in the order the secure template uses: "alt-ctrl-shift-".
function L.InsModPrefix(alt, ctrl, shift)
    return (alt and "alt-" or "") .. (ctrl and "ctrl-" or "") .. (shift and "shift-" or "")
end

-- The click slot (Data.clickSlots entry) for a modifier prefix and button, or nil.
function L.InsSlotFor(slots, mod, buttonNum)
    for _, s in ipairs(slots or {}) do
        if s.mod == mod and s.button == buttonNum then return s end
    end
    return nil
end

-- "Heal(Rank 2)" -> "Heal", 2 ; "Heal" -> "Heal", nil ; anything else -> nil.
function L.InsBaseSpell(v)
    if type(v) ~= "string" or v == "" then return nil end
    local name, rank = v:match("^(.-)%(Rank (%d+)%)$")
    if name then return name, tonumber(rank) end
    return v, nil
end

-- Click key: "party/low/shift-2/Flash Heal". Unbound clicks use "-" for the spell.
-- "/" not "|": a "|" followed by a letter is a colour or link escape in game text.
function L.InsClickKey(kind, zone, slotKey, spell)
    return table.concat({ kind or "?", zone or "bar", slotKey or "?", spell or "-" }, "/")
end

-- Add n (default 1) to t[key], refusing new keys once the table holds L.INS_KEY_CAP of them.
function L.InsBump(t, key, n)
    if type(t) ~= "table" or key == nil then return false end
    if t[key] == nil then
        local count = t["#"] or 0
        if count >= L.INS_KEY_CAP then
            t["(other)"] = (t["(other)"] or 0) + (n or 1)
            return false
        end
        t["#"] = count + 1
    end
    t[key] = (t[key] or 0) + (n or 1)
    return true
end

-- Day key from a date() function and a time; "2026-12-05".
function L.InsDayKey(dateFn, t)
    if type(dateFn) ~= "function" then return "unknown" end
    return dateFn("%Y-%m-%d", t)
end

-- A fresh day bucket.
function L.InsNewDay()
    return { clk = {}, ok = {}, fail = {}, cast = {}, seq = 0, alert = {}, ui = {}, cmd = {},
             err = {}, min = {}, opt = {}, pet = 0 }
end

-- Rough serialised size of a table in bytes (keys + values + punctuation).
function L.InsSize(v, depth)
    depth = depth or 0
    if depth > 12 then return 0 end
    local tv = type(v)
    if tv == "string" then return #v + 4 end
    if tv == "number" or tv == "boolean" then return 8 end
    if tv ~= "table" then return 4 end
    local n = 4
    for k, x in pairs(v) do n = n + L.InsSize(k, depth + 1) + L.InsSize(x, depth + 1) + 4 end
    return n
end

-- Sorted day keys, oldest first.
function L.InsDayKeys(days)
    local keys = {}
    for k in pairs(days or {}) do if type(k) == "string" then keys[#keys + 1] = k end end
    table.sort(keys)
    return keys
end

-- Drop days beyond keepDays (oldest first), then keep dropping the oldest until the size is
-- under the soft cap (never the newest day). Returns the number of days dropped.
function L.InsTrim(ins, keepDays, softBytes)
    if type(ins) ~= "table" or type(ins.days) ~= "table" then return 0 end
    local keys, dropped = L.InsDayKeys(ins.days), 0
    while #keys > (keepDays or L.INS_KEEP_DAYS) do
        ins.days[table.remove(keys, 1)] = nil; dropped = dropped + 1
    end
    while #keys > 1 and L.InsSize(ins) > (softBytes or L.INS_SOFT_BYTES) do
        ins.days[table.remove(keys, 1)] = nil; dropped = dropped + 1
    end
    if type(ins.notes) == "table" then
        while #ins.notes > 50 do table.remove(ins.notes, 1) end
    end
    return dropped
end

-- Sum one counter table over every day: { [key] = total }.
function L.InsTotals(ins, field)
    local out = {}
    for _, d in pairs(type(ins) == "table" and ins.days or {}) do
        local t = d[field]
        if type(t) == "table" then
            for k, n in pairs(t) do
                if k ~= "#" and type(n) == "number" then out[k] = (out[k] or 0) + n end
            end
        elseif type(t) == "number" then
            out[field] = (out[field] or 0) + t
        end
    end
    return out
end

-- Sorted list of { key, n } from a totals table, biggest first.
function L.InsTop(totals, limit)
    local list = {}
    for k, n in pairs(totals or {}) do list[#list + 1] = { key = k, n = n } end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.key < b.key end)
    if limit then while #list > limit do table.remove(list) end end
    return list
end

-- Plain text summary for copy and paste (no colour codes).
function L.InsExportText(ins, header)
    local out = {}
    local function add(s) out[#out + 1] = s end
    add(header or "Sanctum Mini insights")
    if type(ins) ~= "table" or type(ins.days) ~= "table" then add("no data"); return table.concat(out, "\n") end
    local keys = L.InsDayKeys(ins.days)
    add(("days: %d (%s to %s)"):format(#keys, keys[1] or "-", keys[#keys] or "-"))
    local function section(title, field, limit)
        local top = L.InsTop(L.InsTotals(ins, field), limit)
        if #top == 0 then return end
        add(""); add(title)
        for _, e in ipairs(top) do add(("  %6d  %s"):format(e.n, e.key)) end
    end
    section("Clicks (unit/zone/slot/spell)", "clk", 40)
    section("Click casts that went off", "ok", 25)
    section("Click casts that failed", "fail", 25)
    section("Casts by source", "cast")
    section("Sequence presses", "seq")
    section("Alerts", "alert")
    section("Windows opened", "ui")
    section("Options changed", "opt", 30)
    section("Commands", "cmd")
    section("Minutes", "min")
    section("Heals on pets", "pet")
    section("Errors", "err", 15)
    local last = keys[#keys] and ins.days[keys[#keys]]
    if last and type(last.cfg) == "table" then
        add(""); add("Settings on " .. keys[#keys])
        local ck = {}
        for k in pairs(last.cfg) do ck[#ck + 1] = k end
        table.sort(ck)
        for _, k in ipairs(ck) do add(("  %s = %s"):format(k, tostring(last.cfg[k]))) end
    end
    if type(ins.notes) == "table" and #ins.notes > 0 then
        add(""); add("Notes")
        for _, n in ipairs(ins.notes) do add(("  %s  %s"):format(n.d or "?", n.text or "")) end
    end
    return table.concat(out, "\n")
end

---------------------------------------------------------------------------
-- Self-check (0.8.0): what the client really supports, recorded as checks run.
-- status: "pass" | "fail" | "info" | "wait"
---------------------------------------------------------------------------
L.CHECK_ORDER = { "ranks", "rankids", "rankcast", "talentapi", "trainer", "unitevents", "auras",
                  "clickhook", "blocked", "pets", "gearapi", "addons" }
L.CHECK_LABELS = {
    ranks = "Spellbook shows spell ranks",
    rankids = "Lower ranks detected by spell ID",
    rankcast = "Each third casts its own rank",
    talentapi = "Talent tree readable",
    trainer = "Trainer list order",
    unitevents = "Party updates arrive per unit",
    auras = "Aura reads in combat",
    clickhook = "Click tracking on the bars",
    blocked = "No blocked actions",
    pets = "Pet values in combat",
    gearapi = "Gear and tooltip APIs",
    addons = "Gear addons loaded",
}

-- Record a result; returns true when the status changed.
function L.CheckSet(results, id, status, detail, stamp)
    if type(results) ~= "table" or not id then return false end
    local old = results[id]
    local changed = not old or old.status ~= status or old.detail ~= detail
    results[id] = { status = status, detail = detail, at = stamp or (old and old.at) }
    return changed
end

-- Lines for chat or the copy window, in a fixed order; unknown ids last.
function L.CheckLines(results)
    local lines, seen = {}, {}
    local function line(id)
        local r = results[id] or { status = "wait", detail = "not run yet" }
        lines[#lines + 1] = { id = id, status = r.status, label = L.CHECK_LABELS[id] or id, detail = r.detail or "" }
        seen[id] = true
    end
    for _, id in ipairs(L.CHECK_ORDER) do line(id) end
    local extra = {}
    for id in pairs(results or {}) do if not seen[id] then extra[#extra + 1] = id end end
    table.sort(extra)
    for _, id in ipairs(extra) do line(id) end
    return lines
end

-- Count of each status.
function L.CheckSummary(results)
    local s = { pass = 0, fail = 0, info = 0, wait = 0 }
    for _, l in ipairs(L.CheckLines(results or {})) do s[l.status] = (s[l.status] or 0) + 1 end
    return s
end
