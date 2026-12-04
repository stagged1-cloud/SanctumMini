-- Sanctum Mini / Checks.lua
-- Self-check: what this client really supports, so nobody has to type /run lines.
-- Quick checks run a few seconds after login, out of combat, and again when the game
-- build changes. The rest wait for the moment they need (a trainer window, a fight with a
-- pet in the group, your first click on a third) and record themselves.
-- Results are per character in SanctumCharDB.checks. /sanc check shows them.

local _, ns = ...
local K = {}
ns.Checks = K
local D, L, C = ns.Data, ns.Logic, ns.C

local function results()
    local cdb = ns.cdb
    if type(cdb.checks) ~= "table" then cdb.checks = {} end
    if type(cdb.checks.results) ~= "table" then cdb.checks.results = {} end
    return cdb.checks.results
end

local function stamp() return date and date("%Y-%m-%d %H:%M") or nil end

function K.Set(id, status, detail)
    if not ns.cdb then return end
    local changed = L.CheckSet(results(), id, status, detail, stamp())
    if changed and status == "fail" and K.ready then
        ns.Print("|cffff4040self-check:|r %s - %s (/sanc check)", L.CHECK_LABELS[id] or id, detail or "")
    end
end

local function build()
    local _, b = GetBuildInfo()
    return tostring(b or "?")
end

---------------------------------------------------------------------------
-- Quick checks (no setup needed)
---------------------------------------------------------------------------
function K.RunStatic()
    local any = function(t) return next(t or {}) ~= nil end
    -- Ranks in the spellbook, or by spell id.
    local book, ids, heals = 0, 0, 0
    for name in pairs(D.downrankable or {}) do
        if ns.known[name] then
            heals = heals + 1
            local src = ns.rankSource and ns.rankSource[name]
            local n = ns.ranks[name] and #ns.ranks[name] or 0
            if src == "book" and n > 1 then book = book + 1 elseif src == "id" and n > 1 then ids = ids + 1 end
        end
    end
    if book > 0 then
        K.Set("ranks", "pass", ("rank text listed for %d heals"):format(book))
    elseif ids > 0 then
        K.Set("ranks", "info", "no rank text; ranks found by spell id instead")
    elseif heals > 0 then
        K.Set("ranks", "wait", "learn a second rank of a heal, then /sanc check run")
    else
        K.Set("ranks", "wait", "no rankable heal known yet")
    end

    -- Can a single rank be detected by its spell id?
    local tested, found = 0, 0
    for name, list in pairs(D.spellRanks or {}) do
        if ns.known[name] and list[1] then
            tested = tested + 1
            if C.IsSpellIdKnown(list[1].id) then found = found + 1 end
        end
    end
    if tested == 0 then
        K.Set("rankids", "wait", "no rankable heal known yet")
    elseif found > 0 then
        K.Set("rankids", "pass", ("%d of %d heals detected by id"):format(found, tested))
    else
        K.Set("rankids", "fail", "no rank detected by spell id: thirds fall back to the highest rank")
    end

    -- Talent tree.
    if ns.Talents and ns.Talents.ReadActual then
        local ok = pcall(ns.Talents.ReadActual)
        local how = ns.Talents.readMethod
        if ok and how and how ~= "none" then K.Set("talentapi", "pass", "via " .. tostring(how))
        else K.Set("talentapi", "fail", "talents not readable: the planner works from your level only") end
    end

    -- Gear and tooltip APIs (for the gear advisor).
    local want = {
        { "C_Item.GetItemStats", C_Item and C_Item.GetItemStats },
        { "C_Item.GetItemInfo", C_Item and C_Item.GetItemInfo },
        { "C_TooltipInfo", C_TooltipInfo },
        { "TooltipDataProcessor", TooltipDataProcessor },
    }
    local missing = {}
    for _, w in ipairs(want) do if not w[2] then missing[#missing + 1] = w[1] end end
    if #missing == 0 then K.Set("gearapi", "pass", "item stats and tooltip hooks available")
    else K.Set("gearapi", "info", "missing: " .. table.concat(missing, ", ")) end

    -- Gear addons that share the job.
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    local loaded = {}
    for _, a in ipairs({ "Pawn", "Baganator", "GearQuestForever" }) do
        local ok, r = false, nil
        if isLoaded then ok, r = pcall(isLoaded, a) end
        if ok and r then loaded[#loaded + 1] = a end
    end
    K.Set("addons", "info", #loaded > 0 and table.concat(loaded, ", ") or "none")

    if not any(results().blocked) then K.Set("blocked", "pass", "none seen") end
end

---------------------------------------------------------------------------
-- Checks that wait for their moment (called from other modules)
---------------------------------------------------------------------------
-- Goals.ReadTrainer: which order GetTrainerServiceInfo returned.
function K.OnTrainerRow(second, third)
    if type(second) == "string" and ({ available = 1, unavailable = 1, used = 1, header = 1 })[second] then
        K.Set("trainer", "pass", "Forever order (name, state, icon): handled")
    elseif type(third) == "string" then
        K.Set("trainer", "pass", "classic order (name, rank, state)")
    end
end

-- Core: a unit event arrived through a per-unit frame.
function K.OnUnitEvent(unit)
    if unit and unit:find("^party") and not K.partySeen then
        K.partySeen = true
        K.Set("unitevents", "pass", "party updates arriving")
    end
end

-- Insights: a click on a bar or a third was seen.
function K.OnClickSeen(btn, zone, value)
    if not K.clickSeen then
        K.clickSeen = true
        K.Set("clickhook", "pass", "clicks are counted")
    end
    if InCombatLockdown() and not K.clickInCombat then
        K.clickInCombat = true
        K.Set("clickhook", "pass", "clicks are counted, also in combat")
    end
end

function K.OnClickCast() end

-- Insights: clicks on a third that asked for a rank by id and cast nothing at all.
K.zoneMisses = 0
function K.OnZoneMiss(p)
    K.zoneMisses = K.zoneMisses + 1
    local r = results().rankcast
    if K.zoneMisses >= 3 and not (r and r.status == "pass") then
        K.Set("rankcast", "fail", ("clicks on the %s third cast nothing: try /sanc ranks name"):format(p.zone or "?"))
    end
end

-- Insights: a click on a third led to a cast. Did the client cast the rank we asked for?
function K.OnZoneCast(p, spellID, name)
    K.zoneMisses = 0
    if C.issecret(spellID) then return end
    if p.id then
        if spellID == p.id then
            K.Set("rankcast", "pass", ("%s third cast %s as asked"):format(p.zone, p.value or "?"))
        else
            local n2, r2 = L.RankOfId(D.spellRanks, spellID)
            K.Set("rankcast", "fail", ("%s third asked for %s, the client cast %s"):format(p.zone, p.value or "?",
                n2 and L.RankedSpellName(n2, r2) or tostring(name or spellID)))
        end
    elseif p.zone ~= "max" and results().rankcast == nil then
        K.Set("rankcast", "info", "this third casts by name; rank not checked")
    end
end

-- After each fight: were aura reads blocked, and are pet values hidden?
local blockedAtPull = 0
function K.OnCombatStart()
    blockedAtPull = C.auraBlocked or 0
    for _, u in ipairs({ "pet", "partypet1", "partypet2", "partypet3", "partypet4" }) do
        if UnitExists(u) then
            local ok, h = pcall(UnitHealth, u)
            if ok then
                if C.issecret(h) then K.Set("pets", "info", "pet health hidden in combat: bar fills, no numbers")
                else K.Set("pets", "pass", "pet health readable in combat") end
            end
            break
        end
    end
end

function K.OnCombatEnd()
    local n = (C.auraBlocked or 0) - blockedAtPull
    if n > 0 then K.Set("auras", "info", ("some reads hidden in combat (%d last fight), handled"):format(n))
    elseif results().auras == nil then K.Set("auras", "pass", "readable in combat") end
end

-- The client blocked something this addon did: always a bug worth seeing.
function K.OnBlocked(_, addon, fn)
    if addon ~= ns.addonName then return end
    K.Set("blocked", "fail", "blocked: " .. tostring(fn))
end

---------------------------------------------------------------------------
-- Output
---------------------------------------------------------------------------
local COL = { pass = "|cff40ff40", fail = "|cffff4040", info = "|cffffd100", wait = "|cff999999" }
local WORD = { pass = "ok", fail = "PROBLEM", info = "note", wait = "waiting" }

function K.Text(colour)
    local out = {}
    local res = ns.cdb and ns.cdb.checks and ns.cdb.checks.results or {}
    for _, l in ipairs(L.CheckLines(res)) do
        local word = WORD[l.status] or l.status
        if colour then word = (COL[l.status] or "") .. word .. "|r" end
        out[#out + 1] = ("%s  %s: %s"):format(word, l.label, l.detail)
    end
    return out
end

function K.Report()
    local s = L.CheckSummary(ns.cdb.checks and ns.cdb.checks.results or {})
    ns.Print("self-check: %d ok, %d problems, %d notes, %d waiting", s.pass, s.fail, s.info, s.wait)
    for _, line in ipairs(K.Text(true)) do ns.Print("  %s", line) end
    ns.Print("  /sanc check copy - copy these lines, /sanc check run - run the quick checks again")
end

function K.Copy()
    local lines = K.Text(false)
    table.insert(lines, 1, ("Sanctum Mini %s self-check, %s level %s, build %s"):format(ns.version, ns.class or "?",
        tostring(UnitLevel("player")), build()))
    if ns.C.RankReport then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Ranks per third (low / mid / max):"
        for _, r in ipairs(ns.C.RankReport()) do
            lines[#lines + 1] = ("  %s: ranks %s (%s), thirds %s / %s / %s"):format(r.name, r.ranks, r.source,
                tostring(r.low or "-"), tostring(r.mid or "-"), tostring(r.max or "-"))
        end
    end
    ns.ShowCopyWindow("Sanctum Mini: self-check", table.concat(lines, "\n"))
end

function K.Command(rest)
    local cmd = ((rest or ""):match("^%s*(%S*)") or ""):lower()
    if cmd == "run" then
        if InCombatLockdown() then ns.Print("self-check runs after combat"); return ns.RunOOC("checks", K.RunAndReport) end
        K.RunAndReport()
    elseif cmd == "copy" then
        K.Copy()
    else
        K.Report()
    end
end

function K.RunAndReport() K.RunStatic(); K.Report() end

-- Login: quick checks a few seconds in, out of combat. A new game build starts afresh.
function K.Init()
    local store = ns.cdb.checks or {}
    ns.cdb.checks = store
    if store.build ~= build() then store.build = build(); store.results = {}; store.prompted = nil end
    results()
    ns.On("PLAYER_REGEN_DISABLED", K.OnCombatStart)
    ns.On("PLAYER_REGEN_ENABLED", K.OnCombatEnd)
    ns.On("ADDON_ACTION_BLOCKED", K.OnBlocked)
    ns.On("ADDON_ACTION_FORBIDDEN", K.OnBlocked)
    local function run()
        ns.RunOOC("checks", function()
            local ok, err = pcall(K.RunStatic)
            if not ok then ns.ReportError("self-check", err) end
            K.ready = true
            local s = L.CheckSummary(results())
            if s.fail > 0 and not store.prompted then
                store.prompted = true
                ns.Print("self-check found %d problem%s: /sanc check to see %s", s.fail, s.fail == 1 and "" or "s",
                    s.fail == 1 and "it" or "them")
            end
        end)
    end
    if C_Timer and C_Timer.After then C_Timer.After(5, run) else run() end
end
