-- Sanctum / Frames.lua
-- Own party frames: player + party1-4 as SecureUnitButtons with click-casting.
-- Static unit slots (party units are always contiguous) + RegisterUnitWatch,
-- so nothing protected is touched in combat.

local _, ns = ...
local F = {}
ns.Frames = F

local D, L, C = ns.Data, ns.Logic, ns.C
local UNITS = { "player", "party1", "party2", "party3", "party4" }
local TEX = "Interface\\TargetingFrame\\UI-StatusBar"
local MANA_H = 6

F.buttons, F.byUnit = {}, {}
F.layoutListeners = {}

-- Other modules follow the bars (layout or lock changes) through this list.
function F.OnLayout(fn) F.layoutListeners[#F.layoutListeners + 1] = fn end
local function notifyLayout()
    for _, fn in ipairs(F.layoutListeners) do
        local ok, err = pcall(fn)
        if not ok and ns.ReportError then ns.ReportError("layout listener", err) end
    end
end
F.canDispel, F.rangeSpell, F.report = {}, nil, {}

local FAKE = {
    party1 = { name = "Tankadin", class = "PALADIN", hp = 0.92, mana = 0.6, aggro = true },
    party2 = { name = "Stabbsy",  class = "ROGUE",   hp = 0.45, mana = 0.8, power = 3, debuff = "Poison" },
    party3 = { name = "Frostbyte", class = "MAGE",   hp = 0.18, mana = 0.3, debuff = "Magic" },
    party4 = { name = "Dotsworth", class = "WARLOCK", hp = 0,   mana = 0.5, dead = true },
}

local function abbrev(n)
    if n >= 10000 then return ("%.0fk"):format(n / 1000) end
    if n >= 1000 then return ("%.1fk"):format(n / 1000) end
    return tostring(math.floor(n))
end

local function classColour(class)
    local c = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
    if c then return c.r, c.g, c.b end
    return 0.2, 0.8, 0.2
end

-- Own power colours (Blizzard's mana blue is near-invisible at 6px).
local POWER_COLOURS = {
    [0] = { 0.25, 0.55, 1.0 },  -- mana
    [1] = { 0.9, 0.15, 0.15 },  -- rage
    [2] = { 1.0, 0.5, 0.25 },   -- focus
    [3] = { 1.0, 0.9, 0.2 },    -- energy
}
local function powerColour(pt)
    local c = POWER_COLOURS[pt or 0] or POWER_COLOURS[0]
    return c[1], c[2], c[3]
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------
local function makeBorder(b)
    local o = CreateFrame("Frame", nil, b)
    o:SetAllPoints()
    o:SetFrameLevel(b:GetFrameLevel() + 5)
    local t = {}
    for i = 1, 4 do t[i] = o:CreateTexture(nil, "OVERLAY") end
    t[1]:SetPoint("TOPLEFT"); t[1]:SetPoint("TOPRIGHT"); t[1]:SetHeight(2)
    t[2]:SetPoint("BOTTOMLEFT"); t[2]:SetPoint("BOTTOMRIGHT"); t[2]:SetHeight(2)
    t[3]:SetPoint("TOPLEFT"); t[3]:SetPoint("BOTTOMLEFT"); t[3]:SetWidth(2)
    t[4]:SetPoint("TOPRIGHT"); t[4]:SetPoint("BOTTOMRIGHT"); t[4]:SetWidth(2)
    b.borderTex = t
    b.overlay = o
end

local function setBorder(b, r, g, bl, a)
    for _, t in ipairs(b.borderTex) do t:SetColorTexture(r, g, bl, a or 1) end
end

-- Optional downrank zones: three secure child buttons per bar (left third = lowest rank,
-- middle = middle rank, right = highest). Created hidden and without attributes; shown and
-- configured only out of combat by F.ApplyZones, and only when the option is on.
-- Tooltips (0.8.1): none at all in combat unless the option is on; beside the bar, not in
-- the corner; out of combat a short line for the third, the full binding list with Shift.
function F.TooltipAllowed()
    if ns.db.frames.combatTooltips then return true end
    return not F.InCombat()
end

-- In combat for real, or in a rehearsal fight (F.simCombat, see Test fight below).
function F.InCombat()
    if F.simCombat then return true end
    if InCombatLockdown() then return true end
    local c = UnitAffectingCombat and UnitAffectingCombat("player")
    if C.issecret(c) then return true end
    return c and true or false
end

local function describeId(id) return L.RankOfId(D.spellRanks, id) end
-- Your best known rank of a spell, when you know more than one (for "(Rank 5, top)").
function F.TopRank(name)
    local list = ns.ranks and ns.ranks[name]
    if type(list) == "table" and #list > 1 then return list[#list] end
    return nil
end

local function zoneTooltip(z)
    local b = z.bar
    if not UnitExists(b.unit) or not F.TooltipAllowed() then return end
    GameTooltip:SetOwner(z, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("BOTTOMLEFT", b, "TOPRIGHT", 4, 0)
    GameTooltip:SetUnit(b.unit)
    -- Read-only: shows exactly what this zone's attributes will cast.
    local get = function(k) return z:GetAttribute(k) end
    if IsShiftKeyDown and IsShiftKeyDown() then
        local label = ({ low = "Left third", mid = "Middle third", max = "Right third" })[z.zone]
        GameTooltip:AddLine(label, 0.7, 0.7, 0.7)
        local top = b.zones[#b.zones]
        for _, line in ipairs(L.ZoneTooltipLines(z.zone, get, function(k) return top:GetAttribute(k) end,
            D.clickSlots, describeId, F.TopRank)) do
            GameTooltip:AddLine(line, 1, 1, 1)
        end
    else
        GameTooltip:AddLine(L.ZoneShortLine(z.zone, get, describeId, F.TopRank), 1, 1, 1)
        GameTooltip:AddLine("Shift: every binding", 0.5, 0.5, 0.5)
    end
    GameTooltip:Show()
end

local function createZones(b, i)
    b.zones = {}
    for n, key in ipairs(L.ZONES) do
        local z = CreateFrame("Button", "SanctumUnitButton" .. i .. "Zone" .. n, b, "SecureUnitButtonTemplate")
        z.bar, z.zone = b, key
        z:SetAttribute("unit", b.unit)
        z:RegisterForClicks(ns.ClickEdge())
        z:SetFrameLevel(b:GetFrameLevel() + 10)
        local hl = z:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.12)
        -- Spell-per-third style: a faint tint per third so the boundaries are visible.
        local tint = z:CreateTexture(nil, "ARTWORK")
        tint:SetAllPoints()
        local c = ({ { 0.35, 0.6, 1 }, { 0.4, 1, 0.5 }, { 1, 0.8, 0.3 } })[n]
        tint:SetColorTexture(c[1], c[2], c[3], 0.10)
        tint:Hide()
        z.tint = tint
        z:SetScript("OnEnter", zoneTooltip)
        z:SetScript("OnLeave", function() GameTooltip:Hide() end)
        z:Hide()
        b.zones[n] = z
    end
    -- Faint divider lines on the (non-secure) overlay so the zones are visible.
    b.zoneLines = {}
    for n = 1, 2 do
        local t = b.overlay:CreateTexture(nil, "OVERLAY")
        t:SetWidth(1)
        t:SetColorTexture(1, 1, 1, 0.25)
        t:Hide()
        b.zoneLines[n] = t
    end
end

local function createButton(i, unit)
    local db = ns.db.frames
    local b = CreateFrame("Button", "SanctumUnitButton" .. i, F.anchor, "SecureUnitButtonTemplate")
    b.unit = unit
    b:SetAttribute("unit", unit)
    b:RegisterForClicks(ns.ClickEdge())
    b:SetSize(db.width, db.height)

    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0, 0, 0, 0.75)

    b.health = CreateFrame("StatusBar", nil, b)
    b.health:SetStatusBarTexture(TEX)
    b.health:SetMinMaxValues(0, 1)

    b.predict = b.health:CreateTexture(nil, "ARTWORK")
    b.predict:SetTexture(TEX)
    b.predict:SetVertexColor(0.3, 1, 0.3, 0.45)
    b.predict:Hide()

    b.mana = CreateFrame("StatusBar", nil, b)
    b.mana:SetStatusBarTexture(TEX)
    b.mana:SetMinMaxValues(0, 1)
    b.mana:SetStatusBarColor(powerColour(0))
    local mbg = b.mana:CreateTexture(nil, "BACKGROUND")
    mbg:SetAllPoints()
    mbg:SetColorTexture(0.05, 0.1, 0.25, 1)

    makeBorder(b)
    local o = b.overlay

    b.nameText = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.nameText:SetPoint("TOPLEFT", 5, -5)
    b.nameText:SetJustifyH("LEFT")
    b.hpText = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.hpText:SetPoint("BOTTOMRIGHT", -4, MANA_H + 4)
    b.statusText = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.statusText:SetPoint("CENTER", 0, 2)

    -- Tracked-aura corner squares, top-right, growing left.
    b.ind = {}
    for k = 1, 4 do
        local t = o:CreateTexture(nil, "OVERLAY")
        t:SetSize(8, 8)
        t:SetPoint("TOPRIGHT", -3 - (k - 1) * 10, -3)
        t:Hide()
        b.ind[k] = t
    end
    -- Missing group buff dot, bottom-left.
    b.buffDot = o:CreateTexture(nil, "OVERLAY")
    b.buffDot:SetSize(6, 6)
    b.buffDot:SetPoint("BOTTOMLEFT", 4, MANA_H + 5)
    b.buffDot:SetColorTexture(0.7, 0.4, 1, 1)
    b.buffDot:Hide()
    -- Debuff icons, right side above hp text.
    b.debuffs = {}
    for k = 1, 2 do
        local t = o:CreateTexture(nil, "OVERLAY")
        t:SetSize(14, 14)
        t:SetPoint("RIGHT", -4 - (k - 1) * 16, 3)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t:Hide()
        b.debuffs[k] = t
    end

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.12)

    b:SetScript("OnEnter", function(self)
        if UnitExists(self.unit) and F.TooltipAllowed() then
            GameTooltip:SetOwner(self, "ANCHOR_NONE")
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPRIGHT", 4, 0)
            GameTooltip:SetUnit(self.unit)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:HookScript("OnShow", function(self) F.UpdateUnit(self); F.UpdateAuras(self); F.PlaceGrip() end)
    b:HookScript("OnHide", function() F.PlaceGrip() end)

    createZones(b, i)
    F.LayoutButton(b)
    RegisterUnitWatch(b)
    return b
end

function F.LayoutButton(b)
    local db = ns.db.frames
    b:SetSize(db.width, db.height)
    local manaH = db.showMana and MANA_H or 0
    b.health:ClearAllPoints()
    b.health:SetPoint("TOPLEFT", 2, -2)
    b.health:SetPoint("BOTTOMRIGHT", -2, 2 + manaH)
    b.mana:ClearAllPoints()
    b.mana:SetPoint("BOTTOMLEFT", 2, 2)
    b.mana:SetPoint("BOTTOMRIGHT", -2, 2)
    b.mana:SetHeight(math.max(manaH, 1))
    b.mana:SetShown(db.showMana)
    b.nameText:SetWidth(db.width - 40)
    if b.zones then   -- downrank zones: equal thirds (sizes only change out of combat, like the bar itself)
        local third = db.width / 3
        for n, z in ipairs(b.zones) do
            z:ClearAllPoints()
            z:SetPoint("TOPLEFT", b, "TOPLEFT", (n - 1) * third, 0)
            z:SetSize(third, db.height)
        end
        for n, t in ipairs(b.zoneLines) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", b.overlay, "TOPLEFT", n * third, -4)
            t:SetPoint("BOTTOMLEFT", b.overlay, "BOTTOMLEFT", n * third, 4)
        end
    end
end

function F.Layout()
    local db = ns.db.frames
    for idx, b in ipairs(F.buttons) do
        local pos = db.showSelfFirst and idx or ((idx == 1) and #F.buttons or idx - 1)
        b.pos = pos
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", F.anchor, "TOPLEFT", 0, -((pos - 1) * (db.height + db.spacing)))
        F.LayoutButton(b)
    end
    F.anchor:SetSize(db.width, #F.buttons * (db.height + db.spacing))
    F.anchor:SetScale(db.scale)
    F.PlaceGrip()
    notifyLayout()
end

-- Every secure button that click-casts: the bars and their thirds (pets join in 0.9.0).
function F.AllButtons()
    local out = {}
    for _, b in ipairs(F.buttons) do
        out[#out + 1] = b
        for _, z in ipairs(b.zones or {}) do out[#out + 1] = z end
    end
    return out
end

-- Bars currently on screen, and the bottom-most one (the grip sits on it).
function F.VisibleBars()
    local n, last = 0, nil
    for _, b in ipairs(F.buttons) do
        if b:IsShown() then
            n = n + 1
            if not last or (b.pos or 0) > (last.pos or 0) then last = b end
        end
    end
    return n, last
end

function F.PlaceGrip()
    local g = F.grip
    if not g then return end
    local _, last = F.VisibleBars()
    g:ClearAllPoints()
    g:SetPoint("TOPLEFT", last or F.anchor, last and "BOTTOMRIGHT" or "TOPRIGHT", -6, 6)
end

function F.Reposition()
    local db = ns.db.frames
    F.anchor:ClearAllPoints()
    F.anchor:SetPoint(db.point, UIParent, db.point, db.x, db.y)
end

function F.UpdateLock()
    F.handle:SetShown(not ns.db.frames.locked)
    if F.grip then F.grip:SetShown(not ns.db.frames.locked) end
    notifyLayout()
end

---------------------------------------------------------------------------
-- Resize grip (bottom-right, unlocked only). Drag right/left = bar width,
-- drag down/up = bar height. Out of combat only (bars are secure frames).
---------------------------------------------------------------------------
local function buildGrip()
    local db = ns.db.frames
    local g = CreateFrame("Button", nil, F.anchor)
    g:SetSize(16, 16)
    g:SetFrameLevel(F.anchor:GetFrameLevel() + 20)
    g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    local sx, sy, sw, sh
    local function stop(self)
        self:SetScript("OnUpdate", nil)
        F.UpdateAll()
        ns.Print("bar size %d x %d", db.width, db.height)
    end
    g:SetScript("OnMouseDown", function(self)
        if InCombatLockdown() then ns.Print("can't resize in combat"); return end
        local s = F.anchor:GetEffectiveScale()
        sx, sy = GetCursorPosition(); sx, sy = sx / s, sy / s
        sw, sh = db.width, db.height
        local bars = math.max(1, (F.VisibleBars()))
        local acc = 0
        self:SetScript("OnUpdate", function(_, elapsed)
            if InCombatLockdown() then stop(self); return end
            local x, y = GetCursorPosition(); x, y = x / s, y / s
            local w, h = L.ClampBarSize(sw + (x - sx), sh + (sy - y) / bars)
            if w ~= db.width or h ~= db.height then
                db.width, db.height = w, h
                F.Layout()
                acc = acc + elapsed
                if acc > 0.1 then acc = 0; F.UpdateAll() end
            end
        end)
    end)
    g:SetScript("OnMouseUp", function(self) if self:GetScript("OnUpdate") then stop(self) end end)
    g:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Resize bars")
        GameTooltip:AddLine("Drag sideways for width, up/down for height.", 1, 1, 1)
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function() GameTooltip:Hide() end)
    F.grip = g
end

-- Single entry point for lock changes (header button, minimap, options, slash).
function F.SetLocked(v)
    ns.db.frames.locked = v and true or false
    F.UpdateLock()
    if ns.db.frames.locked then
        ns.Print("frames locked - right-click the minimap icon or /sanc unlock to move them")
    else
        ns.Print("frames unlocked - drag the blue bar, click Lock when done")
    end
    if ns.Options and ns.Options.Refresh then ns.Options.Refresh() end
end

---------------------------------------------------------------------------
-- Click-casting
---------------------------------------------------------------------------
-- A bar that really casts: always the player bar; party bars unless test mode shows fakes.
function F.IsLive(b)
    return not (F.test and b.unit ~= "player")
end

function F.ApplyBindings()
    if InCombatLockdown() then return ns.RunOOC("bindings", F.ApplyBindings) end
    local attrs, report = L.BuildClickAttributes(ns.cdb.bindings, D.clickSlots, ns.IsKnown)
    for _, b in ipairs(F.buttons) do
        for _, slot in ipairs(D.clickSlots) do
            for _, k in ipairs(L.SlotAttributeKeys(slot)) do b:SetAttribute(k, nil) end
        end
        -- Test mode: fake bars cast nothing (there is nobody real to cast on).
        if F.IsLive(b) then
            for k, v in pairs(attrs) do b:SetAttribute(k, v) end
        end
    end
    F.report = report
    F.rangeSpell = attrs["spell1"]
    F.canDispel = L.DispelTypes(D.dispelSpells, ns.IsKnown)
    for _, b in ipairs(F.buttons) do F.UpdateAuras(b) end
    F.ApplyZones()
end

-- Downrank zones. Option off (default): every zone is hidden and has no attributes, so the
-- single bar behaves exactly as before. Option on: each zone gets the same bindings with the
-- rank chosen automatically from the ranks you know. Protected, so out of combat only.
function F.ApplyZones()
    if InCombatLockdown() then return ns.RunOOC("zones", F.ApplyZones) end
    local style = ns.BarStyle()
    local on = style ~= "bar"
    local zattrs, info
    if on then
        zattrs, info = L.BuildZoneAttributes(ns.cdb.bindings, D.clickSlots, ns.IsKnown, ns.ranks, D.downrankable, {
            level = ns.PlayerLevel(), rankData = D.spellRanks,
            window = D.spellRankLevelPenalty and D.spellRankLevelPenalty.window,
            byName = ns.db.frames.rankCast == "name",
            mode = style, spells = ns.cdb.zones and ns.cdb.zones.spells,
        })
    end
    for _, b in ipairs(F.buttons) do
        if b.zones then
            for n, z in ipairs(b.zones) do
                for _, slot in ipairs(D.clickSlots) do
                    for _, k in ipairs(L.SlotAttributeKeys(slot)) do z:SetAttribute(k, nil) end
                end
                z:SetAttribute("type1", nil)
                if on and F.IsLive(b) then
                    for k, v in pairs(zattrs[z.zone]) do z:SetAttribute(k, v) end
                end
                z:SetShown(on)
                if z.tint then z.tint:SetShown(style == "spells") end
            end
            for _, t in ipairs(b.zoneLines) do t:SetShown(on) end
        end
    end
    F.zoneInfo = info
    F.style = style
end

-- Bars and their thirds follow the click edge (the thirds used to be missed, so they
-- could stop responding after the CVar changed mid-session).
function F.SyncClickEdge()
    local edge = ns.ClickEdge()
    for _, b in ipairs(F.buttons) do
        b:RegisterForClicks(edge)
        for _, z in ipairs(b.zones or {}) do z:RegisterForClicks(edge) end
    end
end

---------------------------------------------------------------------------
-- Updates
---------------------------------------------------------------------------
-- Secret values: WoW: Forever (like retail Midnight) returns some unit values
-- (confirmed: UnitPower) as "secret" numbers/booleans. Widgets accept them
-- (StatusBar:SetValue, SetAlphaFromBoolean, FontString:SetText), but addon Lua
-- may not do arithmetic, compare or branch on them. Every value is checked
-- with issecret() before maths; anything secret goes straight to a widget.
local issecret = C.issecret

local function plain(v) if issecret(v) then return nil end return v end

local function guarded(name, fn)
    return function(b)
        local ok, err = pcall(fn, b)
        if not ok then ns.ReportError(name, err) end
    end
end

local function data(b)
    local unit = b.unit
    if UnitExists(unit) then
        local _, class = UnitClass(unit)
        local pt = UnitPowerType(unit)
        return {
            name = UnitName(unit), class = plain(class),
            hp = UnitHealth(unit), max = UnitHealthMax(unit),
            power = plain(pt) or 0, pow = UnitPower(unit, pt), pmax = UnitPowerMax(unit, pt),
            dead = plain(UnitIsDeadOrGhost(unit)), ghost = plain(UnitIsGhost(unit)),
            offline = plain(UnitIsConnected(unit)) == false,
            incoming = C.IncomingHeals(unit),
        }
    end
    local f = b.fake
    if f then
        return { name = f.name, class = f.class, hp = f.hp * 3000, max = 3000, power = f.power or 0,
                 pow = f.mana, pmax = 1, dead = f.dead, offline = false,
                 incoming = (f.hp > 0 and f.hp < 0.5) and 600 or 0 }
    end
end

local function updateUnit(b)
    local d = data(b)
    if not d then return end
    local db = ns.db.frames
    b.nameText:SetText(d.name or "?")

    -- Health bar: raw values straight into the widget (secret-safe).
    b.health:SetMinMaxValues(0, d.max or 1)
    if d.dead then b.health:SetValue(0) else b.health:SetValue(d.hp or 0) end

    -- Maths only when the numbers are plain.
    local hp, max = plain(d.hp), plain(d.max)
    local frac
    if hp and max and max > 0 then frac = math.min(hp / max, 1) end

    if d.offline or d.dead then
        b.health:SetStatusBarColor(0.35, 0.35, 0.35)
    elseif db.classColours and d.class then
        b.health:SetStatusBarColor(classColour(d.class))
    elseif frac then
        b.health:SetStatusBarColor(1 - frac, frac, 0)
    else
        b.health:SetStatusBarColor(0.2, 0.8, 0.2)
    end
    if d.offline then b.statusText:SetText("OFFLINE")
    elseif d.ghost then b.statusText:SetText("GHOST")
    elseif d.dead then b.statusText:SetText("DEAD")
    else b.statusText:SetText("") end

    if frac and not d.dead and not d.offline and max - hp > 0 then
        b.hpText:SetText("-" .. abbrev(max - hp))
    else
        b.hpText:SetText("")
    end

    -- Incoming heal overlay (plain numbers only).
    local inc = plain(d.incoming) or 0
    local w = b.health:GetWidth()
    if frac and inc > 0 and not d.dead and frac < 1 and w and w > 0 then
        local incFrac = math.min(inc / max, 1 - frac)
        b.predict:ClearAllPoints()
        b.predict:SetPoint("TOPLEFT", b.health, "TOPLEFT", w * frac, 0)
        b.predict:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", w * frac, 0)
        b.predict:SetWidth(math.max(w * incFrac, 1))
        b.predict:Show()
    else
        b.predict:Hide()
    end

    if db.showMana then
        b.mana:SetMinMaxValues(0, d.pmax or 1)
        b.mana:SetValue(d.pow or 0)
        b.mana:SetStatusBarColor(powerColour(d.power))
    end
    F.UpdateBorder(b)
end
F.UpdateUnit = guarded("UpdateUnit", updateUnit)

local function updateAuras(b)
    local unit = b.unit
    for _, t in ipairs(b.ind) do t:Hide() end
    for _, t in ipairs(b.debuffs) do t:Hide() end
    b.buffDot:Hide()
    b.dispel = nil

    if not UnitExists(unit) then
        local f = b.fake
        if f and f.debuff and F.canDispel[f.debuff] then
            b.dispel = f.debuff
            b.debuffs[1]:SetTexture("Interface\\Icons\\Spell_Holy_DispelMagic"); b.debuffs[1]:Show()
        end
        F.UpdateBorder(b)
        return
    end

    -- Each aura list is read once per update (it used to be once per tracked aura).
    local lists = {}
    local function list(filter)
        local l = lists[filter]
        if not l then
            l = {}
            C.ForEachAura(unit, filter, function(a) l[#l + 1] = a end)
            lists[filter] = l
        end
        return l
    end

    -- Tracked aura indicators. Secret aura fields are skipped, never compared.
    local tracked = D.trackedAuras[ns.class] or {}
    local slot = 0
    for _, ta in ipairs(tracked) do
        local found = false
        for _, a in ipairs(list(ta.filter)) do
            local name, src = plain(a.name), plain(a.sourceUnit)
            if name == ta.name and (not ta.mine or src == "player") then found = true; break end
        end
        if found then
            slot = slot + 1
            local t = b.ind[slot]
            if t then t:SetColorTexture(ta.colour[1], ta.colour[2], ta.colour[3], 1); t:Show() end
        end
    end

    -- Debuffs: dispellable first. Icons are passed through even if secret.
    local debuffs = {}
    for _, a in ipairs(list("HARMFUL")) do
        debuffs[#debuffs + 1] = { icon = a.icon, dispelName = plain(a.dispelName) }
    end
    b.dispel = L.PickDispel(debuffs, F.canDispel)
    table.sort(debuffs, function(x, y)
        local dx = x.dispelName and F.canDispel[x.dispelName] and 1 or 0
        local dy = y.dispelName and F.canDispel[y.dispelName] and 1 or 0
        return dx > dy
    end)
    for k = 1, math.min(2, #debuffs) do
        b.debuffs[k]:SetTexture(debuffs[k].icon)
        b.debuffs[k]:Show()
    end

    -- Missing group buff (only when you know it, out of combat, unit alive).
    local gb = D.groupBuff[ns.class]
    if gb and ns.IsKnown(gb[1]) and not InCombatLockdown() and plain(UnitIsDeadOrGhost(unit)) == false then
        local has = false
        for _, a in ipairs(list("HELPFUL")) do
            local name = plain(a.name)
            for _, n in ipairs(gb) do if name == n then has = true end end
            if has then break end
        end
        b.buffDot:SetShown(not has)
    end
    F.UpdateBorder(b)
end
F.UpdateAuras = guarded("UpdateAuras", updateAuras)

local function updateBorder(b)
    local unit = b.unit
    if b.dispel then
        local c = D.dispelColours[b.dispel] or { 1, 1, 1 }
        setBorder(b, c[1], c[2], c[3], 1)
        return
    end
    local aggro = false
    if UnitExists(unit) then
        local s = UnitThreatSituation and plain(UnitThreatSituation(unit))
        aggro = s ~= nil and s >= 2
    elseif b.fake then
        aggro = b.fake.aggro
    end
    local isTarget = false
    if UnitExists(unit) and UnitExists("target") then
        local g1, g2 = plain(UnitGUID(unit)), plain(UnitGUID("target"))
        isTarget = g1 ~= nil and g1 == g2
    end
    if aggro then setBorder(b, 1, 0.1, 0.1, 1)
    elseif isTarget then setBorder(b, 1, 1, 1, 0.9)
    else setBorder(b, 0, 0, 0, 1) end
end
F.UpdateBorder = guarded("UpdateBorder", updateBorder)

-- Range: secret booleans go to SetAlphaFromBoolean, plain ones are branched on.
local function applyRange(b, r)
    if issecret(r) then
        if b.SetAlphaFromBoolean then b:SetAlphaFromBoolean(r, 1, 0.4) else b:SetAlpha(1) end
        return true
    end
    if r == nil then return false end
    b:SetAlpha(r and 1 or 0.4)
    return true
end

local function updateRange(b)
    local unit = b.unit
    if not UnitExists(unit) or unit == "player" then b:SetAlpha(1); return end
    if F.rangeSpell and applyRange(b, C.IsSpellInRange(F.rangeSpell, unit)) then return end
    if UnitInRange then
        local r, checked = UnitInRange(unit)
        if issecret(r) then applyRange(b, r); return end
        if plain(checked) and r ~= nil then b:SetAlpha(r and 1 or 0.4); return end
    end
    b:SetAlpha(1)
end
F.UpdateRange = guarded("UpdateRange", updateRange)

function F.UpdateAll()
    for _, b in ipairs(F.buttons) do
        if b:IsShown() then F.UpdateUnit(b); F.UpdateAuras(b); F.UpdateRange(b) end
    end
end

---------------------------------------------------------------------------
-- Test mode
---------------------------------------------------------------------------
function F.ToggleTest()
    if InCombatLockdown() then ns.Print("not in combat"); return end
    if F.test and F.fight then F.StopFight(true) end
    F.test = not F.test
    for _, b in ipairs(F.buttons) do
        if b.unit ~= "player" then
            if F.test then
                b.fake = FAKE[b.unit]
                UnregisterUnitWatch(b)
                b:Show()
            else
                b.fake = nil
                RegisterUnitWatch(b)
            end
        end
    end
    F.ApplyBindings()   -- fake bars lose their click settings, real ones get them back
    F.UpdateAll()
    ns.Print("test mode %s", F.test and "on" or "off")
end

---------------------------------------------------------------------------
-- Test fight (0.8.2): the fake party in a scripted fight, with the addon behaving as in
-- combat (tooltips hidden). Clicks on a fake bar cannot cast (nobody real to target), so a
-- line above the bar says what would have gone off. Ends on its button, /sanc test fight,
-- turning test mode off, or a real fight starting.
---------------------------------------------------------------------------
local FIGHT_TICK = 0.5
local DEBUFFS = { "Magic", "Poison", "Disease", "Curse" }

-- One step of the fight script. Pure apart from the fake tables; n = tick number.
function F.FightStep(fakes, n, rand)
    rand = rand or math.random
    for unit, f in pairs(fakes) do
        if not f.dead then
            local hit = (unit == "party1") and 0.06 or 0.03
            if rand() < 0.35 then f.hp = f.hp - hit * (1 + rand() * 2) end
            f.hp = math.min(1, f.hp + 0.015)
            f.mana = math.max(0, (f.mana or 1) - 0.004)
            if f.hp <= 0 then f.hp = 0; f.dead = true; f.diedAt = n end
            if rand() < 0.04 then
                if f.debuff then f.debuff = nil else f.debuff = DEBUFFS[math.random(#DEBUFFS)] end
            end
        elseif f.diedAt and n - f.diedAt >= 20 then
            f.dead, f.diedAt, f.hp = false, nil, 0.4   -- battle res
        end
        f.aggro = false
    end
    local tank = fakes.party1
    if tank then tank.aggro = true end
    if n % 16 >= 12 then   -- now and then something else pulls threat
        local other = fakes["party" .. (2 + (n % 3))]
        if other then other.aggro = true; if tank then tank.aggro = false end end
    end
end

local function freshFakes()
    local out = {}
    for unit, f in pairs(FAKE) do
        local c = {}
        for k, v in pairs(f) do c[k] = v end
        c.dead, c.hp = false, math.max(c.hp, 0.6)
        out[unit] = c
    end
    return out
end

function F.FightTick()
    if not F.fight then return end
    F.fightN = (F.fightN or 0) + 1
    F.FightStep(F.fightFakes, F.fightN)
    for _, b in ipairs(F.buttons) do
        if b.unit ~= "player" then b.fake = F.fightFakes[b.unit] end
    end
    F.UpdateAll()
end

function F.StartFight()
    if InCombatLockdown() then ns.Print("not in combat"); return end
    if not F.test then F.ToggleTest() end
    F.fightFakes, F.fightN = freshFakes(), 0
    F.fight, F.simCombat = true, true
    GameTooltip:Hide()
    if C_Timer and C_Timer.NewTicker then
        F.fightTicker = C_Timer.NewTicker(FIGHT_TICK, F.FightTick)
    else
        local acc = 0
        F.fightTicker = F.fightTicker or CreateFrame("Frame")
        F.fightTicker:SetScript("OnUpdate", function(_, e)
            acc = acc + e
            if acc >= FIGHT_TICK then acc = 0; F.FightTick() end
        end)
    end
    F.FightTick()
    ns.Print("test fight started: click the fake bars to rehearse, tooltips act as in combat. Stop it with the same button")
    if ns.Options and ns.Options.Refresh then ns.Options.Refresh() end
end

function F.StopFight(quiet)
    if not F.fight then return end
    F.fight, F.simCombat = false, false
    if F.fightTicker then
        if F.fightTicker.Cancel then F.fightTicker:Cancel(); F.fightTicker = nil
        elseif F.fightTicker.SetScript then F.fightTicker:SetScript("OnUpdate", nil) end
    end
    for _, b in ipairs(F.buttons) do
        if b.unit ~= "player" and F.test then b.fake = FAKE[b.unit] end
        if b.castText then b.castText:Hide() end
    end
    F.UpdateAll()
    if not quiet then ns.Print("test fight stopped") end
    if ns.Options and ns.Options.Refresh then ns.Options.Refresh() end
end

function F.ToggleFight()
    if F.fight then F.StopFight() else F.StartFight() end
end

-- What a click on a fake bar would have cast, shown above that bar for a moment.
function F.ShowWouldCast(btn, button)
    if not ns.db.frames.fightCastText then return end
    local bar = btn.bar or btn
    local f = bar.fake
    if not f or UnitExists(bar.unit) or not ns.Insights then return end
    -- Fake bars have no click settings: read what the same spot on your own bar would cast.
    local mirror = F.byUnit.player
    if btn.zone and btn.bar and mirror and mirror.zones then
        for n, z in ipairs(btn.bar.zones) do if z == btn then btn = mirror.zones[n] end end
    elseif mirror then
        btn = mirror
    end
    local slotKey, value, id = ns.Insights.ResolveClick(btn, button)
    local mod, num = slotKey:match("^(.-)(%d)$")
    local raw = id or (mod and btn:GetAttribute((mod or "") .. "spell" .. num))
    if raw and value ~= "-" and value:sub(1, 1) ~= "@" then value = L.DisplaySpell(raw, describeId, F.TopRank) end
    if not bar.castText then
        bar.castText = bar.overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        bar.castText:SetPoint("BOTTOM", bar, "TOP", 0, 2)
    end
    local text = (value == "-" and "nothing bound" or value) .. " on " .. (f.name or "?")
    if f.dead and value ~= "-" then text = text .. " (dead)" end
    bar.castText:SetText(text)
    bar.castText:Show()
    bar.castShownAt = GetTime()
    F.lastWouldCast = text
    if C_Timer and C_Timer.After then
        C_Timer.After(1.5, function()
            if bar.castShownAt and GetTime() - bar.castShownAt >= 1.4 then bar.castText:Hide() end
        end)
    end
end

---------------------------------------------------------------------------
-- Init
---------------------------------------------------------------------------
function F.Init()
    local db = ns.db.frames
    local anchor = CreateFrame("Frame", "SanctumPartyAnchor", UIParent)
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    F.anchor = anchor
    F.Reposition()

    local h = CreateFrame("Frame", nil, anchor)
    h:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 2)
    h:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 2)
    h:SetHeight(14)
    h:EnableMouse(true)
    h:RegisterForDrag("LeftButton")
    local ht = h:CreateTexture(nil, "BACKGROUND"); ht:SetAllPoints(); ht:SetColorTexture(0.11, 0.12, 0.155, 0.9)
    local hs = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); hs:SetPoint("LEFT", 4, 0); hs:SetText("Sanctum - drag")
    -- Lock button on the header.
    local lb = CreateFrame("Button", nil, h)
    lb:SetSize(36, 14)
    lb:SetPoint("RIGHT", -1, 0)
    local lbg = lb:CreateTexture(nil, "ARTWORK"); lbg:SetAllPoints(); lbg:SetColorTexture(0.15, 0.165, 0.20, 1)
    local lt = lb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); lt:SetPoint("CENTER"); lt:SetText("Lock")
    local lhl = lb:CreateTexture(nil, "HIGHLIGHT"); lhl:SetAllPoints(); lhl:SetColorTexture(1, 1, 1, 0.2)
    lb:SetScript("OnClick", function() F.SetLocked(true) end)
    lb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Lock frames")
        GameTooltip:AddLine("Unlock again: right-click the minimap icon,", 1, 1, 1)
        GameTooltip:AddLine("the Options window, or /sanc unlock", 1, 1, 1)
        GameTooltip:Show()
    end)
    lb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    h:SetScript("OnDragStart", function() if not InCombatLockdown() then anchor:StartMoving() end end)
    h:SetScript("OnDragStop", function()
        anchor:StopMovingOrSizing()
        local p, _, _, x, y = anchor:GetPoint()
        db.point, db.x, db.y = p, x, y
    end)
    F.handle = h
    buildGrip()
    F.PlaceGrip()

    for i, unit in ipairs(UNITS) do
        local b = createButton(i, unit)
        F.buttons[i] = b
        F.byUnit[unit] = b
    end
    F.Layout()
    F.UpdateLock()
    F.ApplyBindings()

    local function unitEvent(_, unit)
        local b = unit and F.byUnit[unit]
        if b and b:IsShown() then F.UpdateUnit(b) end
    end
    local units = {}
    for u in pairs(F.byUnit) do units[#units + 1] = u end
    table.sort(units)
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT",
                         "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION", "UNIT_NAME_UPDATE",
                         "UNIT_HEAL_PREDICTION", "UNIT_THREAT_SITUATION_UPDATE" }) do
        ns.OnUnit(e, units, unitEvent)
    end
    ns.OnUnit("UNIT_AURA", units, function(_, unit)
        local b = unit and F.byUnit[unit]
        if b and b:IsShown() then F.UpdateAuras(b) end
    end)
    ns.On("GROUP_ROSTER_UPDATE", F.UpdateAll)
    ns.On("PLAYER_ENTERING_WORLD", F.UpdateAll)
    ns.On("PLAYER_REGEN_DISABLED", F.UpdateAll)
    -- A real fight ends a rehearsal one.
    ns.On("PLAYER_REGEN_DISABLED", function() if F.fight then F.StopFight() end end)
    -- Entering combat with the cursor resting on a bar: put its tooltip away.
    ns.On("PLAYER_REGEN_DISABLED", function()
        if F.TooltipAllowed() or not GameTooltip.GetOwner then return end
        local owner = GameTooltip:GetOwner()
        if owner and (owner.zones or owner.bar) and (F.byUnit[owner.unit or (owner.bar and owner.bar.unit)]) then
            GameTooltip:Hide()
        end
    end)
    ns.On("PLAYER_REGEN_ENABLED", F.UpdateAll)
    ns.On("PLAYER_TARGET_CHANGED", function() for _, b in ipairs(F.buttons) do F.UpdateBorder(b) end end)

    local acc = 0
    anchor:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.2 then return end
        acc = 0
        for _, b in ipairs(F.buttons) do
            if b:IsShown() then F.UpdateRange(b); F.UpdateBorder(b) end
        end
    end)
    -- Rehearsal clicks on fake bars (read-only hook, after the secure click).
    for _, btn in ipairs(F.AllButtons()) do
        btn:HookScript("PostClick", function(self, button)
            if self.bar and self.bar.fake or self.fake then pcall(F.ShowWouldCast, self, button) end
        end)
    end
    F.ready = true
    F.UpdateAll()
end
