-- Sanctum / Core.lua
-- Namespace, saved variables, API compat shims, event bus, combat queue, slash commands.

local ADDON, ns = ...
-- Read from the TOC so the login message can't drift; "0.9.6" if the API is missing.
local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.version = "0.9.6"
if getMeta then
    local ok, v = pcall(getMeta, ADDON, "Version")
    if ok and type(v) == "string" and v ~= "" then ns.version = v end
end
ns.addonName = ADDON
ns.Data = ns.Data or {}
ns.Logic = ns.Logic or {}

local PREFIX = "|cff66ccffSanctum|r: "
function ns.Print(...) print(PREFIX .. string.format(...)) end

---------------------------------------------------------------------------
-- Compat: WoW: Forever runs a modern client on vanilla data. Prefer C_* APIs,
-- fall back to the legacy globals. Everything degrades to nil, never errors.
---------------------------------------------------------------------------
local C = {}
ns.C = C

function C.GetSpellIcon(spell)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spell)
        if ok and info then return info.iconID end
    end
    if GetSpellInfo then
        local ok, _, _, icon = pcall(GetSpellInfo, spell)
        if ok then return icon end
    end
end

-- One shared secret-value test (looked up per call so a late-loading API is still seen).
function C.issecret(v)
    local f = issecretvalue
    if f then return f(v) and true or false end
    return false
end

-- Spell id -> name, or nil (also nil when the id or the name is secret).
function C.GetSpellName(id)
    if C.issecret(id) or id == nil then return nil end
    local name
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id); if ok then name = n end
    end
    if not name and GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id); if ok then name = n end
    end
    if C.issecret(name) or name == nil then return nil end
    return name
end

function C.IsSpellInRange(spell, unit)
    if C_Spell and C_Spell.IsSpellInRange then
        -- May be a secret boolean: returned untouched, never tested here.
        local ok, r = pcall(C_Spell.IsSpellInRange, spell, unit)
        if ok then return r end
    end
    if IsSpellInRange then
        local ok, r = pcall(IsSpellInRange, spell, unit)
        if ok and r ~= nil then return r == 1 end
    end
    return nil
end

C.AURA_FAIL_LIMIT = 3
-- Calls fn(auraTable) for each aura; fn returning true stops the loop.
function C.ForEachAura(unit, filter, fn)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        -- Forever blocks reading some auras in combat ("Auras cannot be accessed
        -- when secret"). That raises an error, so each read is protected; a blocked
        -- slot is skipped (0.7.3: it used to stop the loop, losing every readable
        -- aura after it) and C.auraBlocked records it for /sanc probe.
        -- 0.8.0: three blocked slots in a row end the read. A fully blocked list used to
        -- cost 40 failing calls per read, several reads per event, in every pull.
        local fails = 0
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
            if not ok then
                C.auraBlocked = (C.auraBlocked or 0) + 1
                fails = fails + 1
                if fails >= C.AURA_FAIL_LIMIT then return end
            elseif not a then
                return
            elseif fn(a) then
                return
            else
                fails = 0
            end
        end
    elseif UnitAura then
        for i = 1, 40 do
            local name, icon, count, dispelType, duration, expirationTime, source, _, _, spellId = UnitAura(unit, i, filter)
            if not name then return end
            if fn({ name = name, icon = icon, applications = count, dispelName = dispelType, duration = duration,
                    expirationTime = expirationTime, sourceUnit = source, spellId = spellId }) then return end
        end
    end
end

function C.GetItemCount(id)
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, id)
        if ok and n then return n end
    end
    if GetItemCount then return GetItemCount(id) or 0 end
    return 0
end

-- returns itemLevel, reqLevel (nil if not cached)
function C.GetItemLevels(item)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not fn then return end
    local ok, _, _, _, ilvl, req = pcall(fn, item)
    if ok then return ilvl, req end
end

-- True when the item is a two-handed weapon (staves etc.), nil when unknown.
function C.IsTwoHand(item)
    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if inst then
        local ok, _, _, _, loc = pcall(inst, item)
        if ok and loc then return loc == "INVTYPE_2HWEAPON" end
    end
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if fn then
        local ok, _, _, _, _, _, _, _, _, loc = pcall(fn, item)
        if ok and loc then return loc == "INVTYPE_2HWEAPON" end
    end
end

function C.NumFreeBagSlots()
    local free = 0
    local numSlots = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    if not numSlots then return nil end
    for bag = 0, 4 do
        local n, bagType = numSlots(bag)
        if n and (bagType == nil or bagType == 0) then free = free + n end
    end
    return free
end

function C.IncomingHeals(unit)
    if UnitGetIncomingHeals then
        local ok, n = pcall(UnitGetIncomingHeals, unit)
        if ok then return n or 0 end
    end
    return 0
end

-- Is this exact spell id (one rank) learnt? nil when no API can tell.
function C.IsSpellIdKnown(id)
    if IsPlayerSpell then
        local ok, r = pcall(IsPlayerSpell, id)
        if ok and r ~= nil and not C.issecret(r) then return r and true or false end
    end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, r = pcall(C_SpellBook.IsSpellKnown, id)
        if ok and r ~= nil and not C.issecret(r) then return r and true or false end
    end
    if IsSpellKnown then
        local ok, r = pcall(IsSpellKnown, id)
        if ok and r ~= nil and not C.issecret(r) then return r and true or false end
    end
    return false
end

-- What each downrank third casts for a known downrankable spell, for /sanc probe and the
-- self-check: { { name, ranks = "1,2,3,4", source, low, mid, max } }.
function C.RankReport()
    local out = {}
    local level = ns.PlayerLevel()
    local names = {}
    for name in pairs(ns.Data.downrankable or {}) do if ns.known[name] then names[#names + 1] = name end end
    table.sort(names)
    for _, name in ipairs(names) do
        local list = ns.ranks[name]
        local rd = ns.Data.spellRanks and ns.Data.spellRanks[name]
        local lo, mid, hi
        if rd then lo, mid, hi = ns.Logic.PickRanks(list, level, ns.Logic.RankLevels(rd),
                ns.Data.spellRankLevelPenalty and ns.Data.spellRankLevelPenalty.window)
        else lo, mid, hi = ns.Logic.PickRanks(list) end
        out[#out + 1] = { name = name, ranks = list and table.concat(list, ",") or "none",
                          source = ns.rankSource and ns.rankSource[name] or "none", low = lo, mid = mid, max = hi }
    end
    return out
end

-- Known-spell set built from the spellbook (names, highest rank implied).
ns.known, ns.spellList, ns.ranks = {}, {}, {}
function C.ScanSpellbook()
    local known, castable, ranks = {}, {}, {}
    local function add(name, icon, passive, sub)
        known[name] = true
        -- Learned ranks (spellbook sub-text "Rank N"), used only by the optional downrank zones.
        ns.Logic.RecordRank(ranks, name, sub)
        if not passive and not castable[name] then castable[name] = icon or true end
    end
    local okModern = false
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and Enum and Enum.SpellBookSpellBank then
        okModern = pcall(function()
            local bank = Enum.SpellBookSpellBank.Player
            for t = 1, C_SpellBook.GetNumSpellBookSkillLines() do
                local line = C_SpellBook.GetSpellBookSkillLineInfo(t)
                if line then
                    for i = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                        local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
                        if info and info.name and info.itemType ~= (Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell) then
                            local sub = info.subName
                            if sub == nil and C_SpellBook.GetSpellBookItemName then
                                local _, s2 = C_SpellBook.GetSpellBookItemName(i, bank)
                                sub = s2
                            end
                            add(info.name, info.iconID, info.isPassive, sub)
                        end
                    end
                end
            end
        end)
        okModern = okModern and next(known) ~= nil
        if not okModern then known, castable, ranks = {}, {}, {} end
    end
    if not okModern and GetNumSpellTabs then
        pcall(function()
            for t = 1, GetNumSpellTabs() do
                local _, _, offset, num = GetSpellTabInfo(t)
                for i = offset + 1, offset + num do
                    local name, sub = GetSpellBookItemName(i, BOOKTYPE_SPELL or "spell")
                    local kind = GetSpellBookItemInfo and GetSpellBookItemInfo(i, BOOKTYPE_SPELL or "spell")
                    if name and kind ~= "FUTURESPELL" then
                        local icon = GetSpellBookItemTexture and GetSpellBookItemTexture(i, BOOKTYPE_SPELL or "spell")
                        local passive = IsPassiveSpell and IsPassiveSpell(i, BOOKTYPE_SPELL or "spell")
                        add(name, icon, passive, sub)
                    end
                end
            end
        end)
    end
    -- 0.8.0: if the spellbook does not list ranks (Forever may show one entry per spell),
    -- learnt ranks come from the spell ids in Data.spellRanks instead.
    ns.rankSource = {}
    for name in pairs(ranks) do ns.rankSource[name] = "book" end
    for name, list in pairs(ns.Data.spellRanks or {}) do
        if known[name] and not (ranks[name] and #ranks[name] > 1) then
            local byId = ns.Logic.RanksFromIds(list, C.IsSpellIdKnown)
            if #byId > 0 then ranks[name] = byId; ns.rankSource[name] = "id" end
        end
    end
    ns.known = known
    ns.ranks = ranks
    -- Sorted castable list for the spell picker: { {name=, icon=} }
    local list = {}
    for name, icon in pairs(castable) do list[#list + 1] = { name = name, icon = icon ~= true and icon or nil } end
    table.sort(list, function(a, b) return a.name < b.name end)
    ns.spellList = list
    return known
end

function ns.IsKnown(name) return ns.known[name] == true end

-- Is a spell friendly (heal/buff)? API first, then a fallback list.
local HELPFUL_FALLBACK = {
    ["Power Word: Shield"] = true, ["Power Word: Fortitude"] = true, ["Prayer of Fortitude"] = true,
    ["Inner Fire"] = true, ["Renew"] = true, ["Lesser Heal"] = true, ["Heal"] = true, ["Flash Heal"] = true,
    ["Greater Heal"] = true, ["Prayer of Healing"] = true, ["Fear Ward"] = true, ["Divine Spirit"] = true,
    ["Shadow Protection"] = true, ["Dispel Magic"] = false, ["Cure Disease"] = true, ["Abolish Disease"] = true,
    ["Fade"] = true, ["Desperate Prayer"] = true, ["Divine Grace"] = true, ["Binding Heal"] = true,
    ["Prayer of Mending"] = true, ["Penance"] = false, ["Elune's Grace"] = true, ["Inner Focus"] = true,
    ["Power Infusion"] = true,
}
function ns.IsHelpful(name)
    if HELPFUL_FALLBACK[name] ~= nil then return HELPFUL_FALLBACK[name] end
    if C_Spell and C_Spell.IsSpellHelpful then
        local ok, r = pcall(C_Spell.IsSpellHelpful, name)
        if ok and type(r) == "boolean" then return r end
    end
    if IsHelpfulSpell then
        local ok, r = pcall(IsHelpfulSpell, name)
        if ok and r ~= nil then return r and true or false end
    end
    return false
end

-- Damage only (0.9.4, for the grid picker's filter): the client calls it harmful and not
-- helpful. Spells that can go either way (Dispel Magic, Penance) are kept. Unknown: kept.
local EITHER_WAY = { ["Dispel Magic"] = true, Penance = true, ["Holy Shock"] = true }
function ns.IsDamageOnly(name)
    if EITHER_WAY[name] or HELPFUL_FALLBACK[name] then return false end
    local function ask(fnA, fnB)
        local fn = fnA or fnB
        if not fn then return nil end
        local ok, r = pcall(fn, name)
        if ok and not C.issecret(r) and r ~= nil then return r and true or false end
        return nil
    end
    local harmful = ask(C_Spell and C_Spell.IsSpellHarmful, IsHarmfulSpell)
    local helpful = ask(C_Spell and C_Spell.IsSpellHelpful, IsHelpfulSpell)
    return harmful == true and helpful ~= true
end

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------
local defaults = {
    frames = { x = -320, y = 60, point = "CENTER", locked = false, scale = 1, width = 130, height = 40,
               spacing = 3, classColours = true, showMana = true, showSelfFirst = true,
               downrank = false,     -- optional three-zone rank bars, off by default
               rankCast = "id",      -- how a third casts a lower rank: "id" (spell id) or "name" ("Heal(Rank 2)")
               combatTooltips = false,     -- bar and third tooltips in combat (off: none at all)
               fightCastText = false },    -- Test fight: show what a fake-bar click would cast
    minimap = { shown = true, angle = 200 },
    goals = { shown = true, x = 320, y = 120, point = "CENTER", enchantFromLevel = 15, onlyProblems = false },
}

local function applyDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            applyDefaults(dst[k], v)
        elseif type(dst[k]) ~= type(v) then   -- nil or corrupt (wrong type) falls back to the default
            dst[k] = v
        end
    end
end

local function copy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = copy(v) end
    return o
end
ns.Copy = copy

function ns.ClassKit(class)
    return ns.Data.classKits[class] or ns.Data.classKits.DEFAULT
end

-- Ordered SavedVariables migrations; SanctumDB.dbVersion is the number of steps already run.
local migrations = {
    -- 1 (0.5.1): enchant checks start at 15 (was 40) now that they name the enchant to get.
    function(db)
        if db.goals.enchantFromLevel > 15 then db.goals.enchantFromLevel = 15 end
        db.goals.enchant15 = true   -- legacy flag, still set for old readers
    end,
}

-- Per-character migrations; SanctumCharDB.dbVersion counts the steps already run.
-- Each runs once per character, so alts upgrade independently when they log in.
local charMigrations = {
    -- 1 (0.8.0): the Forever trainer returned name, state, icon, so the 0.6-0.7 cache holds
    -- icon ids as states and "unavailable" as ranks: drop it (the next trainer visit rebuilds it).
    -- Trim the sequence log to the new size and forget learnt durations of untracked buffs.
    function(cdb)
        local tr = cdb.trainer
        if type(tr) == "table" then
            local bad = type(tr.services) ~= "table"
            for _, s in ipairs(type(tr.services) == "table" and tr.services or {}) do
                if type(s) ~= "table" or type(s.state) ~= "string" then bad = true; break end
            end
            if bad then cdb.trainer = nil else tr.at = nil end
        elseif tr ~= nil then
            cdb.trainer = nil
        end
        if type(cdb.seqLog) == "table" and #cdb.seqLog > 50 then
            local keep = {}
            for i = #cdb.seqLog - 49, #cdb.seqLog do keep[#keep + 1] = cdb.seqLog[i] end
            cdb.seqLog = keep
        end
        local bw = cdb.buffWatch
        if type(bw) == "table" and type(bw.durations) == "table" then
            local tracked = {}
            for _, e in ipairs(type(bw.list) == "table" and bw.list or {}) do
                if type(e) == "table" then
                    for _, n in ipairs(type(e.accept) == "table" and e.accept or {}) do tracked[n] = true end
                    if e.key then tracked[e.key] = true end
                    if e.label then tracked[e.label] = true end
                end
            end
            for name in pairs(bw.durations) do
                if not tracked[name] then bw.durations[name] = nil end
            end
        end
    end,
}
ns.charMigrations = charMigrations

-- Runs the per-character migrations not yet applied. Corrupt versions restart from 0.
function ns.MigrateChar(cdb)
    if type(cdb.dbVersion) ~= "number" or cdb.dbVersion < 0 or cdb.dbVersion ~= math.floor(cdb.dbVersion) then
        cdb.dbVersion = 0
    end
    for i = cdb.dbVersion + 1, #charMigrations do
        local ok, err = pcall(charMigrations[i], cdb)
        if not ok then ns.ReportError("migration " .. i, err) end
        cdb.dbVersion = i
    end
end

local function initDB()
    if type(SanctumDB) ~= "table" then SanctumDB = {} end
    applyDefaults(SanctumDB, defaults)
    -- Pre-dbVersion saves: the old enchant15 flag means step 1 already ran.
    if type(SanctumDB.dbVersion) ~= "number" then
        SanctumDB.dbVersion = SanctumDB.goals.enchant15 and 1 or 0
    end
    for i = SanctumDB.dbVersion + 1, #migrations do
        migrations[i](SanctumDB)
        SanctumDB.dbVersion = i
    end
    -- A character with no save yet is new to the addon (the What's new window welcomes it).
    ns.freshChar = type(SanctumCharDB) ~= "table"
    if type(SanctumCharDB) ~= "table" then SanctumCharDB = {} end
    local _, class = UnitClass("player")
    ns.class = class
    if type(SanctumCharDB.bindings) ~= "table" then SanctumCharDB.bindings = copy(ns.ClassKit(class)) end
    if type(SanctumCharDB.sequence) ~= "table" then
        SanctumCharDB.sequence = copy(ns.Data.defaultSequences[class] or ns.Data.defaultSequences.DEFAULT)
    end
    SanctumCharDB.auraLog = nil   -- debug log saved by a 0.7.3 test build
    ns.MigrateChar(SanctumCharDB)
    -- 0.9.0 bar style and the spell-per-third grid (repaired on every load).
    SanctumCharDB.zones = ns.Logic.NormaliseZones(SanctumCharDB.zones, ns.Data.clickSlots)
    if type(SanctumCharDB.buffWatch) ~= "table" then SanctumCharDB.buffWatch = {} end
    if type(SanctumCharDB.buffWatch.list) ~= "table" then SanctumCharDB.buffWatch.list = {} end
    -- 0.7.0 alert panel. Locked by default so nothing appears until an entry is set to the panel.
    if type(SanctumCharDB.buffWatch.panel) ~= "table" then SanctumCharDB.buffWatch.panel = {} end
    applyDefaults(SanctumCharDB.buffWatch.panel, {
        point = "CENTER", relPoint = "CENTER", x = 0, y = 180, size = 44,
        locked = true, warnSecs = 30, sound = "trombone",
    })
    ns.db, ns.cdb = SanctumDB, SanctumCharDB
end

---------------------------------------------------------------------------
-- Combat queue: protected work requested in combat runs on PLAYER_REGEN_ENABLED.
---------------------------------------------------------------------------
local queue = {}
function ns.RunOOC(key, fn)
    if InCombatLockdown() then
        queue[key] = fn
        return false
    end
    fn()
    return true
end

---------------------------------------------------------------------------
-- Click edge matching ActionButtonUseKeyDown (TMM lesson: wrong edge = dead buttons).
---------------------------------------------------------------------------
function ns.ClickEdge()
    local down = false
    if C_CVar and C_CVar.GetCVarBool then down = C_CVar.GetCVarBool("ActionButtonUseKeyDown")
    elseif GetCVarBool then down = GetCVarBool("ActionButtonUseKeyDown") end
    return down and "AnyDown" or "AnyUp"
end

---------------------------------------------------------------------------
-- Event bus
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ns.handlers = {}
local registered = {}   -- events already registered on ev

-- One handler error must not skip the rest. The first occurrence of each distinct error is
-- forwarded to geterrorhandler() (scriptErrors / BugSack) and printed once in chat.
-- The dedupe key has addresses and digit runs stripped so changing values can't defeat it.
local seenErrors, seenCount = {}, 0
local SEEN_CAP = 50
ns.errorListeners = {}
-- Shared error report: every caught error in the addon goes through here.
-- where: short label ("event", "UpdateUnit"...). Listeners (Insights) see every call;
-- chat and the error handler only see the first of each distinct message.
function ns.ReportError(where, err)
    err = tostring(err)
    local key = err:gsub("0x%x+", "0x"):gsub("%d+", "#")
    for _, fn in ipairs(ns.errorListeners) do pcall(fn, where, err, key) end
    if seenErrors[key] then return end
    if seenCount >= SEEN_CAP then seenErrors, seenCount = {}, 0 end
    seenErrors[key] = true
    seenCount = seenCount + 1
    local geh = geterrorhandler
    if type(geh) == "function" then
        pcall(function()
            local h = geh()
            if type(h) == "function" then h(err) end
        end)
    end
    ns.Print("|cffff4040%s error:|r %s", where or "", err)
end

local function safecall(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then ns.ReportError("event", err) end
end

function ns.On(event, fn)
    if not registered[event] then
        registered[event] = true
        pcall(ev.RegisterEvent, ev, event)
    end
    ns.handlers[event] = ns.handlers[event] or {}
    table.insert(ns.handlers[event], fn)
end
-- Unit events for named units only (player, party1-4, pets), so the party frames never
-- see nameplate or raid traffic. One small frame per unit, registered with
-- RegisterUnitEvent; clients without it fall back to one shared frame that filters.
ns.unitHandlers = {}     -- [event][unit] = { fn, ... }
local unitFrames = {}
local function unitDispatch(_, event, unit, ...)
    local byUnit = ns.unitHandlers[event]
    local list = byUnit and unit and byUnit[unit]
    if list and ns.Checks and ns.Checks.OnUnitEvent then ns.Checks.OnUnitEvent(unit) end
    if list then
        for _, fn in ipairs(list) do safecall(fn, event, unit, ...) end
    end
end
function ns.OnUnit(event, units, fn)
    if type(units) == "string" then units = { units } end
    ns.unitHandlers[event] = ns.unitHandlers[event] or {}
    for _, unit in ipairs(units) do
        local list = ns.unitHandlers[event][unit]
        if not list then list = {}; ns.unitHandlers[event][unit] = list end
        list[#list + 1] = fn
        local f = unitFrames[unit]
        if not f then
            f = CreateFrame("Frame")
            f:SetScript("OnEvent", unitDispatch)
            unitFrames[unit] = f
        end
        f.events = f.events or {}
        if not f.events[event] then
            f.events[event] = true
            local ok = f.RegisterUnitEvent and pcall(f.RegisterUnitEvent, f, event, unit)
            if not ok then
                -- Fallback: one shared frame for every unit; unitDispatch filters by unit.
                local shared = unitFrames["*"]
                if not shared then
                    shared = CreateFrame("Frame"); shared:SetScript("OnEvent", unitDispatch)
                    shared.events = {}; unitFrames["*"] = shared
                end
                if not shared.events[event] then shared.events[event] = true; pcall(shared.RegisterEvent, shared, event) end
            end
        end
    end
end

ev:SetScript("OnEvent", function(_, event, ...)
    local list = ns.handlers[event]
    if list then
        for _, fn in ipairs(list) do
            safecall(fn, event, ...)
        end
    end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    -- Swap first: fn() may call RunOOC and re-queue mid-iteration.
    local q = queue
    queue = {}
    for _, fn in pairs(q) do safecall(fn) end
end)

ns.On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    initDB()
end)

ns.On("PLAYER_LOGIN", function()
    C.ScanSpellbook()
    ns.ranksScanned = true
    -- Each module starts in isolation: one failure is reported, the rest still load.
    ns.initErrors = {}
    local function safe(name, fn)
        if not fn then return end
        local ok, err = xpcall(fn, function(e)
            return tostring(e) .. (debugstack and ("\n" .. debugstack(2, 3, 0)) or "")
        end)
        if not ok then
            ns.initErrors[#ns.initErrors + 1] = name .. ": " .. err
            ns.Print("|cffff4040%s failed to start:|r %s", name, err)
        end
    end
    safe("Frames", ns.Frames and ns.Frames.Init)
    safe("Sequence", ns.Sequence and ns.Sequence.Init)
    safe("Goals", ns.Goals and ns.Goals.Init)
    safe("BuffWatch", ns.BuffWatch and ns.BuffWatch.Init)
    safe("Minimap", ns.Minimap and ns.Minimap.Init)
    safe("Talents", ns.Talents and ns.Talents.Init)
    safe("Insights", ns.Insights and ns.Insights.Init)
    safe("Checks", ns.Checks and ns.Checks.Init)
    safe("WhatsNew", ns.WhatsNew and ns.WhatsNew.Init)
    safe("StyleChooser", ns.StyleChooser and ns.StyleChooser.Init)
    safe("Settings", ns.Options and ns.Options.RegisterSettings)
    ns.Print("v%s loaded - /sanc for options, /sanc help for commands.", ns.version)
end)

-- Fingerprint of what you know (names and ranks), so a SPELLS_CHANGED that changed
-- nothing (the client sends many) rebuilds nothing.
function C.KnownHash()
    local parts = {}
    for name in pairs(ns.known) do
        local r = ns.ranks[name]
        parts[#parts + 1] = r and (name .. "#" .. table.concat(r, ",")) or name
    end
    table.sort(parts)
    return table.concat(parts, "|")
end

ns.spellRebuilds = 0
local lastHash
local function copyRanks(r)
    local out = {}
    for name, list in pairs(r or {}) do
        local c = {}
        for i, v in ipairs(list) do c[i] = v end
        out[name] = c
    end
    return out
end

local function rebuildFromSpells(force)
    -- 0.9.5: ranks before the scan, to spot a new rank of a spell a third has fixed.
    local before = ns.ranksScanned and copyRanks(ns.ranks) or nil
    C.ScanSpellbook()
    ns.ranksScanned = true
    if before and ns.RankNotice and ns.cdb and ns.cdb.zones and ns.BarStyle() == "spells" then
        local ups = ns.Logic.PinnedUpgrades(ns.cdb.zones.spells, before, ns.ranks)
        if #ups > 0 then ns.RankNotice.Offer(ups) end
    end
    local h = C.KnownHash() .. "@" .. tostring(UnitLevel and UnitLevel("player"))
    if not force and h == lastHash then return end
    lastHash = h
    ns.spellRebuilds = ns.spellRebuilds + 1
    if ns.Frames and ns.Frames.ready then ns.RunOOC("bindings", ns.Frames.ApplyBindings) end
    if ns.Sequence and ns.Sequence.button then ns.Sequence.Build() end
    if ns.Goals and ns.Goals.ready then (ns.Goals.Queue or ns.Goals.Refresh)() end
    if ns.Options and ns.Options.Refresh then ns.Options.Refresh() end
end
ns.RebuildFromSpells = rebuildFromSpells

-- A burst of events (login, respec, training five spells) becomes one rebuild 0.2 s later.
local spellsPending = false
local function onSpellsChanged()
    if spellsPending then return end
    spellsPending = true
    local function run() spellsPending = false; rebuildFromSpells(false) end
    if C_Timer and C_Timer.After then C_Timer.After(0.2, run) else run() end
end
ns.On("SPELLS_CHANGED", onSpellsChanged)
-- Ranks follow your level and talents too: rescan (out of combat; queued if needed).
local function onRanksMayChange()
    -- Forced: UnitLevel can still report the old level this soon, so the hash may not change.
    ns.RunOOC("rankscan", function() rebuildFromSpells(true) end)
end
ns.On("PLAYER_LEVEL_UP", function(_, newLevel)
    if type(newLevel) == "number" then ns.levelUpTo = newLevel end
    onRanksMayChange()
end)
ns.On("PLAYER_LEVEL_CHANGED", onRanksMayChange)

-- Bar style for this character: "bar", "ranks" or "spells" (see Logic.BAR_STYLES).
function ns.BarStyle()
    return ns.Logic.EffectiveStyle(ns.cdb and ns.cdb.zones, ns.db and ns.db.frames.downrank)
end

-- Pick a style; the bars follow out of combat (queued in combat).
function ns.SetBarStyle(mode)
    if not ns.Logic.IsBarStyle(mode) then return false end
    ns.cdb.zones.mode = mode
    ns.cdb.styleChosen = true
    if ns.Frames and ns.Frames.ready then
        if InCombatLockdown() then ns.Print("bar style will change when combat ends") end
        ns.Frames.ApplyZones()
    end
    if ns.Options and ns.Options.Refresh then ns.Options.Refresh() end
    return true
end

-- Your level, trusting a just-announced level-up over a UnitLevel that may still lag.
function ns.PlayerLevel()
    local l = UnitLevel and UnitLevel("player") or 1
    if C.issecret(l) or type(l) ~= "number" then l = 1 end
    if ns.levelUpTo and ns.levelUpTo > l then return ns.levelUpTo end
    return l
end
ns.On("CHARACTER_POINTS_CHANGED", onRanksMayChange)
ns.On("ACTIVE_TALENT_GROUP_CHANGED", onRanksMayChange)

ns.On("CVAR_UPDATE", function(_, name)
    if name and tostring(name):lower() == "actionbuttonusekeydown" then
        ns.RunOOC("clickedge", function()
            if ns.Frames then ns.Frames.SyncClickEdge() end
        end)
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function probe()
    ns.Print("probe - WOW_PROJECT_ID=%s, interface=%s", tostring(WOW_PROJECT_ID), tostring(select(4, GetBuildInfo())))
    local apis = {
        "C_Spell.GetSpellInfo", "C_Spell.IsSpellInRange", "C_UnitAuras.GetAuraDataByIndex", "UnitAura",
        "C_SpellBook.GetNumSpellBookSkillLines", "GetNumSpellTabs", "UnitGetIncomingHeals",
        "C_Container.GetContainerNumFreeSlots", "UnitThreatSituation", "UnitInRange",
        "issecretvalue", "GetTalentInfo", "GetNumTalentTabs", "C_SpecializationInfo", "C_ClassTalents", "C_Traits",
    }
    for _, path in ipairs(apis) do
        local a, b = path:match("^([^%.]+)%.?(.*)$")
        local v = _G[a]
        if b ~= "" then v = type(v) == "table" and v[b] or nil end
        ns.Print("  %s: %s", path, v and "|cff00ff00yes|r" or "|cffff4040no|r")
    end
    local n = 0; for _ in pairs(ns.known) do n = n + 1 end
    ns.Print("  known spells: %d, click edge: %s", n, ns.ClickEdge())
    ns.Print("  sequence steps built: %s", tostring(ns.Sequence and ns.Sequence.count))
    ns.Print("  auras blocked (secret) this session: %d", C.auraBlocked or 0)
    for _, r in ipairs(C.RankReport()) do
        ns.Print("  %s: ranks %s (%s) - thirds cast %s / %s / %s", r.name, r.ranks, r.source,
            tostring(r.low or "-"), tostring(r.mid or "-"), tostring(r.max or "-"))
    end
    if ns.BuffWatch and ns.BuffWatch.ReadWeapon and ns.cdb and ns.cdb.buffWatch then
        local ok = pcall(ns.BuffWatch.ReadWeapon, nil)
        local w = ok and ns.BuffWatch.weaponSources
        if w then
            ns.Print("  weapon imbue: %s", w.result)
            ns.Print("    enchant api: %s | aura: %s", tostring(w.api), w.aura)
            ns.Print("    tooltip: %s | %s", w.tooltip, w.cast)
        else
            ns.Print("  weapon imbue: read failed")
        end
    end
    if ns.Talents and ns.Talents.ReadActual then
        local a = ns.Talents.ReadActual()
        local nt = 0; for _ in pairs(a or {}) do nt = nt + 1 end
        ns.Print("  talents readable via: %s (%d talents with points)", ns.Talents.readMethod or "none", nt)
    end
    for _, e in ipairs((ns.Sequence and ns.Sequence.errors) or {}) do ns.Print("  |cffff4040seq:|r %s", e) end
    for _, e in ipairs(ns.initErrors or {}) do ns.Print("  |cffff4040init:|r %s", e) end
    if #(ns.initErrors or {}) == 0 then ns.Print("  init: all modules started") end
end

SLASH_SANCTUM1, SLASH_SANCTUM2 = "/sanc", "/sanctum"
SlashCmdList.SANCTUM = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if ns.Insights then ns.Insights.Count("cmd", cmd == "" and "options" or cmd) end
    if cmd == "insights" or cmd == "insight" then
        ns.Insights.Command(rest)
    elseif cmd == "check" or cmd == "checks" then
        ns.Checks.Command(rest)
    elseif cmd == "" or cmd == "options" or cmd == "config" then
        ns.Options.Toggle()
    elseif cmd == "lock" or cmd == "unlock" then
        ns.Frames.SetLocked(cmd == "lock")
    elseif cmd == "log" then
        ns.Sequence.ToggleLog()
    elseif cmd == "talents" or cmd == "talent" then
        ns.Talents.Command(rest)
    elseif cmd == "minimap" then
        ns.Minimap.Toggle()
    elseif cmd == "new" or cmd == "whatsnew" then
        ns.WhatsNew.Show(true)
    elseif cmd == "style" then
        local m = (rest or ""):lower()
        if ns.Logic.IsBarStyle(m) then
            ns.SetBarStyle(m)
            ns.Print("bar style: %s", ns.Logic.BAR_STYLE_NAMES[m])
        elseif ns.StyleChooser then
            ns.StyleChooser.Show()
        end
    elseif cmd == "test" then
        if (rest or ""):lower() == "fight" then ns.Frames.ToggleFight() else ns.Frames.ToggleTest() end
    elseif cmd == "goals" then
        ns.Goals.Toggle()
    elseif cmd == "buffs" or cmd == "buff" then
        ns.BuffWatch.ToggleMenu()
    elseif cmd == "alert" or cmd == "alerts" then
        ns.BuffWatch.AlertCommand(rest)
    elseif cmd == "bind" then
        ns.Sequence.Bind(rest)
    elseif cmd == "unbind" then
        ns.Sequence.Bind(nil)
    elseif cmd == "seq" then
        ns.Sequence.Report()
    elseif cmd == "ranks" then
        local mode = (rest or ""):lower()
        if mode == "id" or mode == "name" then
            ns.db.frames.rankCast = mode
            if ns.Frames and ns.Frames.ready then ns.RunOOC("zones", ns.Frames.ApplyZones) end
            ns.Print("lower ranks now cast by %s", mode == "id" and "spell id" or "name, e.g. Heal(Rank 2)")
        else
            ns.Print("lower ranks cast by %s. /sanc ranks id or /sanc ranks name to change it", ns.db.frames.rankCast)
        end
    elseif cmd == "probe" then
        probe()
    elseif cmd == "reset" then
        ns.RunOOC("reset", function()
            ns.db.frames.point, ns.db.frames.x, ns.db.frames.y = "CENTER", -320, 60
            ns.db.goals.point, ns.db.goals.x, ns.db.goals.y = "CENTER", 320, 120
            ns.Frames.Reposition(); ns.Goals.Reposition()
        end)
        ns.Print("positions reset")
    elseif cmd == "defaults" then
        ns.RunOOC("defaults", function()
            ns.cdb.bindings = copy(ns.ClassKit(ns.class))
            ns.Frames.ApplyBindings()
            if ns.Options.Refresh then ns.Options.Refresh() end
        end)
        ns.Print("click bindings reset to the %s kit", ns.class or "default")
    else
        ns.Print("commands:")
        ns.Print("  /sanc log - sequence cast log")
        ns.Print("  /sanc talents - talent planner   /sanc minimap - show/hide the minimap icon")
        ns.Print("  /sanc - options   /sanc lock|unlock   /sanc test   /sanc goals   /sanc buffs - buff watch")
        ns.Print("  /sanc alert - lock/unlock the alert panel   /sanc alert reset|test")
        ns.Print("  /sanc bind <KEY> - bind the sequence button (e.g. /sanc bind F)   /sanc unbind")
        ns.Print("  /sanc seq - sequence status   /sanc defaults - reset click bindings   /sanc reset - positions")
        ns.Print("  /sanc new - what is new in this version")
        ns.Print("  /sanc style - choose how the bars work (bar | ranks | spells)")
        ns.Print("  /sanc test fight - rehearse with the fake party in a scripted fight")
        ns.Print("  /sanc check - self-check (copy|run)   /sanc probe - full API diagnostic")
        ns.Print("  /sanc insights - your usage summary (on|off|note <text>|size|reset)")
        ns.Print("  /sanc talents dump - save the live talent tree for checking")
    end
end
