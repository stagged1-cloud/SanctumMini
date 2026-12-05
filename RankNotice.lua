-- Sanctum Mini / RankNotice.lua
-- When you learn a new rank of a spell that a third (Spell per third style) has fixed to an
-- older rank, a small window offers to move those thirds up. Never shown in combat: it waits
-- until combat ends. Several ranks learnt together share one window.

local _, ns = ...
local RN = {}
ns.RankNotice = RN
local D = ns.Data

local THIRD = { low = "left third", mid = "middle third", max = "right third" }

local function slotLabel(key)
    for _, s in ipairs(D.clickSlots) do if s.key == key then return s.label end end
    return key
end

local function fs(parent, text, template)
    local f = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    f:SetText(text or "")
    f:SetJustifyH("LEFT")
    return f
end

-- Merge new offers into what is waiting (same spell: the newest rank wins).
function RN.Offer(ups)
    RN.pending = RN.pending or {}
    for _, u in ipairs(ups or {}) do
        local found
        for i, p in ipairs(RN.pending) do if p.name == u.name then RN.pending[i] = u; found = true end end
        if not found then RN.pending[#RN.pending + 1] = u end
    end
    ns.RunOOC("ranknotice", RN.Show)
end

-- Text lines for the waiting offers.
function RN.Lines(pending)
    local lines = {}
    for _, u in ipairs(pending or {}) do
        lines[#lines + 1] = ("|cffffd100%s (Rank %d) learnt|r"):format(u.name, u.newRank)
        for _, c in ipairs(u.cells) do
            lines[#lines + 1] = ("  %s, %s still casts Rank %d"):format(slotLabel(c.key), THIRD[c.zone] or c.zone, c.rank)
        end
    end
    return lines
end

function RN.Build()
    local f = CreateFrame("Frame", "SanctumRankNotice", UIParent, "BackdropTemplate")
    f:SetSize(380, 120); f:SetPoint("TOP", 0, -140)
    f:SetFrameStrata("DIALOG"); f:SetToplevel(true); f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local edge = f:CreateTexture(nil, "BACKGROUND", nil, -1); edge:SetPoint("TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0.30, 0.32, 0.38, 1)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.067, 0.075, 0.094, 1)
    local top = f:CreateTexture(nil, "BORDER"); top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(24)
    top:SetColorTexture(0.11, 0.12, 0.155, 1)
    local title = fs(f, "Sanctum Mini: new rank learnt", "GameFontNormal"); title:SetPoint("TOPLEFT", 10, -5)
    f.body = fs(f, ""); f.body:SetPoint("TOPLEFT", 12, -32); f.body:SetWidth(356)
    f.use = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.use:SetSize(150, 22); f.use:SetPoint("BOTTOMLEFT", 12, 10)
    f.use:SetScript("OnClick", function() RN.Apply() end)
    f.keep = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.keep:SetSize(150, 22); f.keep:SetPoint("BOTTOMRIGHT", -12, 10)
    f.keep:SetScript("OnClick", function() RN.Dismiss() end)
    f:Hide()
    RN.frame = f
    return f
end

function RN.Show()
    if not RN.pending or #RN.pending == 0 then return end
    local f = RN.frame or RN.Build()
    local lines = RN.Lines(RN.pending)
    f.body:SetText(table.concat(lines, "\n"))
    f:SetHeight(72 + #lines * 13)
    if #RN.pending == 1 then
        local u = RN.pending[1]
        local old = u.cells[1].rank
        local same = true
        for _, c in ipairs(u.cells) do if c.rank ~= old then same = false end end
        f.use:SetText(("Use Rank %d"):format(u.newRank))
        f.keep:SetText(same and ("Keep Rank %d"):format(old) or "Keep as they are")
    else
        f.use:SetText("Use the new ranks")
        f.keep:SetText("Keep as they are")
    end
    f:Show()
    f:Raise()
end

-- Move every listed third up to the new rank.
function RN.Apply()
    local spells = ns.cdb.zones.spells
    for _, u in ipairs(RN.pending or {}) do
        for _, c in ipairs(u.cells) do
            local row = spells[c.key]
            if row then row[c.zone] = ("%s(Rank %d)"):format(u.name, u.newRank) end
        end
    end
    RN.pending = {}
    if RN.frame then RN.frame:Hide() end
    if ns.Frames and ns.Frames.ready then ns.Frames.ApplyZones() end
    if ns.Options and ns.Options.Refresh then ns.Options.Refresh() end
end

function RN.Dismiss()
    RN.pending = {}
    if RN.frame then RN.frame:Hide() end
end
