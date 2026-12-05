-- Sanctum Mini / Insights.lua
-- Local usage counts, so a month of play shows what is used and what is not.
-- Nothing leaves your PC: it is all in SanctumCharDB.insights (per character), kept for
-- 45 days and capped in size. /sanc insights off stops it; /sanc insights export shows it.
--
-- Clicks are seen with PostClick hooks on the bars and thirds: the hook runs after the
-- secure click, only reads attributes, and never changes anything, so it cannot block a cast.

local _, ns = ...
local I = {}
ns.Insights = I
local D, L, C = ns.Data, ns.Logic, ns.C

local CLICK_WINDOW = 1.0     -- seconds between a click and its UNIT_SPELLCAST_SENT
local RANK_WINDOW = 0.2      -- a "wrong rank" verdict needs the cast this soon after the click
local ACT_WINDOW = 60        -- an alert cleared within this many seconds counts as acted on

---------------------------------------------------------------------------
-- Storage
---------------------------------------------------------------------------
function I.Enabled()
    return ns.db ~= nil and ns.cdb ~= nil and not ns.db.insightsOff
end

function I.Store()
    local cdb = ns.cdb
    if type(cdb.insights) ~= "table" or cdb.insights.v ~= L.INS_VERSION then
        cdb.insights = { v = L.INS_VERSION, days = {}, notes = {}, since = L.InsDayKey(date, time()) }
    end
    local ins = cdb.insights
    if type(ins.days) ~= "table" then ins.days = {} end
    if type(ins.notes) ~= "table" then ins.notes = {} end
    return ins
end

-- Settings worth knowing about for the review: one snapshot per day.
function I.ConfigSnapshot()
    local f = ns.db.frames or {}
    local cfg = {
        style = ns.BarStyle(), downrank = f.downrank and true or false, barW = f.width, barH = f.height, scale = f.scale,
        selfFirst = f.showSelfFirst and true or false, goals = ns.db.goals and ns.db.goals.shown and true or false,
        build = ns.cdb.talentBuild or "-", seqKey = ns.cdb.seqKey or "-",
    }
    for _, slot in ipairs(D.clickSlots) do
        local v = ns.cdb.bindings and ns.cdb.bindings[slot.key]
        cfg["bind " .. slot.key] = (v and v ~= "") and v or "-"
    end
    local bw = ns.cdb.buffWatch
    local n, panel = 0, 0
    for _, e in ipairs(bw and bw.list or {}) do
        n = n + 1
        if L.IsPanelEntry(e) then panel = panel + 1 end
    end
    cfg.buffsTracked, cfg.buffsOnPanel = n, panel
    return cfg
end

function I.Day()
    local ins = I.Store()
    local key = L.InsDayKey(date, time())
    local d = ins.days[key]
    if not d then
        d = L.InsNewDay()
        ins.days[key] = d
        L.InsTrim(ins)
    end
    if not d.cfg then
        local ok, cfg = pcall(I.ConfigSnapshot)
        if ok then d.cfg = cfg end
    end
    d.lvl = UnitLevel("player")
    return d
end

-- Count something: I.Count("ui", "options"), I.Count("seq"), I.Count("pet").
function I.Count(field, key, n)
    if not I.Enabled() then return end
    local d = I.Day()
    if key == nil then
        d[field] = (tonumber(d[field]) or 0) + (n or 1)
    else
        if type(d[field]) ~= "table" then d[field] = {} end
        L.InsBump(d[field], key, n)
    end
end

---------------------------------------------------------------------------
-- Clicks and the casts they lead to
---------------------------------------------------------------------------
local pending          -- last click: { key, base, t, id, zone }
local seqAt = -100
local guidSource = {}  -- castGUID -> { src = "click"|"seq"|"other", key = click key }
local guidCount = 0

local function unitKind(btn)
    local bar = btn.bar or btn
    local unit = bar.unit or ""
    if bar.fake and not UnitExists(unit) then return "test" end
    if unit == "player" then return "self" end
    if unit:find("pet") then return "pet" end
    return "party"
end

-- What a click resolves to on this button: "Flash Heal", "Heal(Rank 2)", "@target", "-".
function I.ResolveClick(btn, button)
    local num = L.InsButtonNumber(button)
    local mod = L.InsModPrefix(IsAltKeyDown and IsAltKeyDown(), IsControlKeyDown and IsControlKeyDown(),
                               IsShiftKeyDown and IsShiftKeyDown())
    local slot = L.InsSlotFor(D.clickSlots, mod, num)
    local slotKey = slot and slot.key or (mod .. tostring(num))
    local kind = btn:GetAttribute(mod .. "type" .. tostring(num))
    local value, id = "-", nil
    if kind == "spell" then
        local v = btn:GetAttribute(mod .. "spell" .. tostring(num))
        if type(v) == "number" then
            id = v
            local name, rank = L.RankOfId(D.spellRanks, v)
            value = name and L.RankedSpellName(name, rank) or ("spell " .. v)
        elseif type(v) == "string" then
            value = v
        end
    elseif kind == "target" then value = "@target"
    elseif kind == "togglemenu" then value = "@menu"
    elseif kind then value = "@" .. tostring(kind) end
    return slotKey, value, id
end

function I.OnClick(btn, button)
    if not I.Enabled() then return end
    local ok, err = pcall(function()
        local slotKey, value, id = I.ResolveClick(btn, button)
        local zone = btn.zone or "bar"
        local kind = unitKind(btn)
        local key = L.InsClickKey(kind, zone, slotKey, value)
        I.Count("clk", key)
        if kind == "test" then pending = nil; return end   -- rehearsal: no cast will follow
        local base = L.InsBaseSpell(value)
        -- A ranked click (by id) that never reached UNIT_SPELLCAST_SENT: if that keeps
        -- happening, this client will not cast lower ranks that way (self-check says so).
        -- Not counted while casting or on the global cooldown, or when the game said why (error, failed).
        if pending and pending.id and not pending.explained and ns.Checks and not I.Busy() then
            ns.Checks.OnZoneMiss(pending)
        end
        pending = { key = key, base = base, t = GetTime(), id = id, zone = zone, value = value }
        if ns.Checks then ns.Checks.OnClickSeen(btn, zone, value) end
    end)
    if not ok then ns.ReportError("insights click", err) end
end

-- Casting, channelling or on the global cooldown: a click that casts nothing is expected.
function I.Busy()
    for _, fn in ipairs({ UnitCastingInfo or false, UnitChannelInfo or false }) do
        if fn then
            local v = fn("player")
            if C.issecret(v) or v ~= nil then return true end
        end
    end
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, cd = pcall(C_Spell.GetSpellCooldown, 61304)   -- the global cooldown
        if ok and cd and not C.issecret(cd.duration) and type(cd.duration) == "number" and cd.duration > 0 then return true end
    end
    return false
end

-- The game explained why the last click did nothing (out of range, no mana...).
function I.Explain()
    if pending then pending.explained = true end
end

function I.OnSeqPress()
    seqAt = GetTime()
    I.Count("seq")
end

local function remember(guid, rec)
    if C.issecret(guid) or guid == nil then return end
    if guidCount > 200 then guidSource, guidCount = {}, 0 end
    if not guidSource[guid] then guidCount = guidCount + 1 end
    guidSource[guid] = rec
end

function I.OnSent(_, unit, _, castGUID, spellID)
    if unit ~= "player" or not I.Enabled() then return end
    local now = GetTime()
    local name = C.GetSpellName(spellID)
    local rec
    if pending and now - pending.t <= CLICK_WINDOW and (pending.base == nil or name == nil or pending.base == name) then
        rec = { src = "click", key = pending.key }
        if ns.Checks and pending.zone ~= "bar" and now - pending.t <= RANK_WINDOW then
            ns.Checks.OnZoneCast(pending, spellID, name)
        end
        pending = nil
    elseif now - seqAt <= CLICK_WINDOW then
        rec = { src = "seq" }
    else
        rec = { src = "other" }
    end
    remember(castGUID, rec)
end

function I.OnResult(event, unit, castGUID)
    if unit ~= "player" or not I.Enabled() then return end
    if C.issecret(castGUID) or castGUID == nil then return end
    local rec = guidSource[castGUID]
    if not rec then return end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        I.Count("cast", rec.src)
        if rec.key then
            I.Count("ok", rec.key)
            if rec.key:find("^pet/") then I.Count("pet") end
            if ns.Checks then ns.Checks.OnClickCast() end
        end
        guidSource[castGUID] = nil
    elseif rec.key then
        I.Count("fail", rec.key)
        guidSource[castGUID] = nil
    end
end

function I.OnFailedUnmatched(_, unit)
    if unit == "player" then I.Explain() end
end

---------------------------------------------------------------------------
-- Alerts: fired, then acted on (cleared within a minute) or left
---------------------------------------------------------------------------
local alertSince = {}
function I.OnAlerts(alerts)
    if not I.Enabled() or alerts == nil then return end
    local now = GetTime()
    local live = {}
    for _, a in ipairs(alerts) do
        if a.id then
            live[a.id] = true
            if not alertSince[a.id] then
                alertSince[a.id] = now
                I.Count("alert", a.id .. " fired")
            end
        end
    end
    for id, t in pairs(alertSince) do
        if not live[id] then
            I.Count("alert", id .. ((now - t <= ACT_WINDOW) and " acted" or " late"))
            alertSince[id] = nil
        end
    end
end

---------------------------------------------------------------------------
-- Time: minutes solo, in a group, in dungeons, in combat
---------------------------------------------------------------------------
function I.Minute()
    if not I.Enabled() then return end
    local d = I.Day()
    if type(d.min) ~= "table" then d.min = {} end
    local inGroup = IsInGroup and IsInGroup()
    L.InsBump(d.min, inGroup and "group" or "solo")
    local _, itype = IsInInstance()
    if itype == "party" or itype == "raid" then L.InsBump(d.min, "dungeon") end
    if InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) then L.InsBump(d.min, "combat") end
    L.InsBump(d.min, "total")
end

---------------------------------------------------------------------------
-- Copy window (shared with the self-check)
---------------------------------------------------------------------------
function ns.ShowCopyWindow(title, text)
    local f = I.copy
    if not f then
        f = CreateFrame("Frame", "SanctumCopyWindow", UIParent, "BackdropTemplate")
        f:SetSize(560, 420)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        tinsert(UISpecialFrames, "SanctumCopyWindow")
        local edge = f:CreateTexture(nil, "BACKGROUND", nil, -1); edge:SetPoint("TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", 1, -1)
        edge:SetColorTexture(0.30, 0.32, 0.38, 1)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.067, 0.075, 0.094, 1)
        local top = f:CreateTexture(nil, "BORDER"); top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(24)
        top:SetColorTexture(0.11, 0.12, 0.155, 1)
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); f.title:SetPoint("TOPLEFT", 10, -5)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", 2, 2)
        local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("BOTTOMLEFT", 10, 8)
        hint:SetText("|cff999999Ctrl+A then Ctrl+C to copy.|r")
        local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 10, -32); sf:SetPoint("BOTTOMRIGHT", -30, 28)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetFontObject(ChatFontNormal); eb:SetWidth(510)
        eb:SetMaxLetters(0)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        sf:SetScrollChild(eb)
        f.edit = eb
        I.copy = f
    end
    f.title:SetText(title or "Sanctum Mini")
    f.edit:SetText((text or ""):gsub("|", "||"))
    f:Show()
    f.edit:SetFocus(); f.edit:HighlightText()
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
function I.Export()
    local ins = ns.cdb and ns.cdb.insights
    return L.InsExportText(ins, ("Sanctum Mini %s insights, %s level %s"):format(ns.version, ns.class or "?",
        tostring(UnitLevel("player"))))
end

function I.Command(rest)
    local cmd, arg = (rest or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "off" then
        ns.db.insightsOff = true
        ns.Print("insights off: nothing more is recorded (what is saved stays until /sanc insights reset)")
    elseif cmd == "on" then
        ns.db.insightsOff = nil
        ns.Print("insights on: usage is counted locally, nothing leaves your PC")
    elseif cmd == "note" then
        if arg == "" then ns.Print("usage: /sanc insights note <text>"); return end
        local ins = I.Store()
        ins.notes[#ins.notes + 1] = { d = L.InsDayKey(date, time()), text = arg:sub(1, 200) }
        L.InsTrim(ins)
        ns.Print("note saved")
    elseif cmd == "reset" then
        if arg:lower() ~= "confirm" then
            ns.Print("this deletes this character's insights: type /sanc insights reset confirm")
            return
        end
        ns.cdb.insights = nil
        ns.Print("insights reset")
    elseif cmd == "size" then
        local ins = ns.cdb.insights
        local n = #L.InsDayKeys(ins and ins.days)
        ns.Print("insights: %d days, about %d KB (cap %d KB)", n, math.floor(L.InsSize(ins) / 1024),
            math.floor(L.INS_HARD_BYTES / 1024))
    else
        ns.ShowCopyWindow("Sanctum Mini: insights", I.Export())
    end
end

---------------------------------------------------------------------------
-- Init: hooks are installed once, out of combat
---------------------------------------------------------------------------
local function hookFn(tbl, name, fn)
    if type(tbl) ~= "table" or type(tbl[name]) ~= "function" then return end
    if hooksecurefunc then
        hooksecurefunc(tbl, name, fn)
    else
        local orig = tbl[name]
        tbl[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
    end
end

function I.HookButtons()
    if InCombatLockdown() then return ns.RunOOC("insightshooks", I.HookButtons) end
    for _, b in ipairs(ns.Frames and ns.Frames.AllButtons and ns.Frames.AllButtons() or {}) do
        if not b.sancInsights then
            b.sancInsights = true
            b:HookScript("PostClick", I.OnClick)
        end
    end
    local seq = ns.Sequence and ns.Sequence.button
    if seq and not seq.sancInsights then
        seq.sancInsights = true
        seq:HookScript("PostClick", I.OnSeqPress)
    end
end

function I.Init()
    I.Store()
    I.HookButtons()
    ns.OnUnit("UNIT_SPELLCAST_SENT", "player", I.OnSent)
    ns.OnUnit("UNIT_SPELLCAST_SUCCEEDED", "player", I.OnResult)
    ns.OnUnit("UNIT_SPELLCAST_FAILED", "player", I.OnResult)
    ns.OnUnit("UNIT_SPELLCAST_INTERRUPTED", "player", I.OnResult)
    ns.OnUnit("UNIT_SPELLCAST_FAILED", "player", I.OnFailedUnmatched)
    ns.On("UI_ERROR_MESSAGE", I.Explain)
    ns.errorListeners[#ns.errorListeners + 1] = function(where, _, key)
        I.Count("err", (tostring(where) .. ": " .. tostring(key)):sub(1, 100))
    end
    hookFn(ns.BuffWatch, "UpdatePanel", I.OnAlerts)
    local windows = {
        { ns.Options, "Toggle", "options" }, { ns.Talents, "Toggle", "talents" }, { ns.Goals, "Toggle", "goals" },
        { ns.BuffWatch, "ToggleMenu", "buffwatch" }, { ns.Sequence, "ToggleLog", "castlog" },
    }
    for _, w in ipairs(windows) do
        local label = w[3]
        hookFn(w[1], w[2], function() I.Count("ui", label) end)
    end
    if C_Timer and C_Timer.NewTicker then
        I.ticker = C_Timer.NewTicker(60, function() pcall(I.Minute) end)
    else
        local acc = 0
        I.ticker = CreateFrame("Frame")
        I.ticker:SetScript("OnUpdate", function(_, elapsed)
            acc = acc + elapsed
            if acc >= 60 then acc = 0; I.Minute() end
        end)
    end
    if not ns.db.insightsNotice then
        ns.db.insightsNotice = true
        ns.Print("new in %s: Sanctum Mini counts which heals, thirds and windows you use, to help tune it. "
            .. "It stays in your SavedVariables, nothing leaves your PC. /sanc insights to see it, /sanc insights off to stop.",
            ns.version)
    end
end
