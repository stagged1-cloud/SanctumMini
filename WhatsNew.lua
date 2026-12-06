-- Sanctum Mini / WhatsNew.lua
-- A short "What's new" window, once per character per version: the highlights since the
-- version that character last saw. A character new to the addon gets a welcome instead.
-- Shown a few seconds after login, out of combat; the bar style chooser opens after it on a
-- first run. /sanc new or the What's new button in Options shows it again.

local _, ns = ...
local WN = {}
ns.WhatsNew = WN
local L = ns.Logic

-- Highlights per version (add a line here for each release; no long dashes).
WN.NOTES = {
    { v = "0.9.7", lines = {
        "Buff watch: a buff covered by a stronger one (the game refuses your cast) no longer keeps alerting.",
        "The training checklist refreshes when you open your class trainer, whatever its filters show.",
    } },
    { v = "0.9.6", lines = {
        "This window: what is new after each update. /sanc new shows it again.",
    } },
    { v = "0.9.5", lines = {
        "Learn a new rank of a spell a third is fixed to and a small window offers to move it up.",
    } },
    { v = "0.9.4", lines = {
        "Spell per third: the picker lists every rank, so each third can cast an exact rank. Weak low ranks are greyed.",
    } },
    { v = "0.9.0", lines = {
        "Bar styles, per character: Whole bar, Ranks per third (downranking) or Spell per third (a different spell on each third of a bar).",
        "Spell per third is set in a grid in Options: click a box to pick a spell, right-click to clear.",
    } },
    { v = "0.8.2", lines = {
        "Test fight button in Options: a fake party in a scripted fight, to rehearse your clicks.",
    } },
    { v = "0.8.1", lines = {
        "No bar tooltips in combat. Out of combat one short line, hold Shift for every binding.",
    } },
    { v = "0.8.0", lines = {
        "Talent trees and spell data brought up to date with the live game.",
        "Training checklist fixed: open your class trainer once to rebuild it.",
        "Self-check (/sanc check) and local usage insights (/sanc insights, nothing leaves your PC).",
    } },
}

WN.WELCOME = {
    "Sanctum Mini puts you and your party on click-to-heal bars.",
    "Each mouse click on a bar casts a spell on that player: set them in Options (/sanc).",
    "Choose how the bars work next: one spell per click, a different rank per third, or a different spell per third.",
    "The goals panel tracks gear, enchants and training for your level; Buff watch flags missing buffs.",
    "Test fight in Options lets you rehearse with a fake party.",
}

local function fs(parent, text, template)
    local f = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    f:SetText(text or "")
    f:SetJustifyH("LEFT")
    return f
end

-- Lines to show: welcome for a new character, else the notes since the version last seen.
-- A save from before 0.9.6 has no version recorded: treat it as 0.7.3 (the last release).
function WN.Content(fresh, seen, current)
    if fresh then return "Welcome to Sanctum Mini", WN.WELCOME end
    local lines = {}
    for _, e in ipairs(L.WhatsNewSince(WN.NOTES, seen or "0.7.3", current)) do
        for _, l in ipairs(e.lines) do lines[#lines + 1] = l end
    end
    return ("What's new in Sanctum Mini %s"):format(current or ""), lines
end

function WN.Build()
    local f = CreateFrame("Frame", "SanctumWhatsNew", UIParent, "BackdropTemplate")
    f:SetSize(480, 200); f:SetPoint("CENTER", 0, 80)
    f:SetFrameStrata("DIALOG"); f:SetToplevel(true); f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tinsert(UISpecialFrames, "SanctumWhatsNew")
    -- However it closes (button, X, Escape), the version is recorded and a first run moves on.
    f:SetScript("OnHide", function() WN.Finish() end)
    local edge = f:CreateTexture(nil, "BACKGROUND", nil, -1); edge:SetPoint("TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0.30, 0.32, 0.38, 1)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.067, 0.075, 0.094, 1)
    local top = f:CreateTexture(nil, "BORDER"); top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(26)
    top:SetColorTexture(0.11, 0.12, 0.155, 1)
    f.title = fs(f, "", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 10, -5)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() WN.Close() end)
    f.body = fs(f, ""); f.body:SetPoint("TOPLEFT", 14, -36); f.body:SetWidth(452); f.body:SetSpacing(4)
    f.style = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.style:SetSize(150, 22); f.style:SetPoint("BOTTOMLEFT", 12, 10); f.style:SetText("Choose bar style")
    f.style:SetScript("OnClick", function()
        WN.Close(true)
        if ns.StyleChooser then ns.StyleChooser.Show() end
    end)
    f.ok = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.ok:SetSize(110, 22); f.ok:SetPoint("BOTTOMRIGHT", -12, 10); f.ok:SetText("Got it")
    f.ok:SetScript("OnClick", function() WN.Close() end)
    f:Hide()
    WN.frame = f
    return f
end

-- all: show every note (from /sanc new or the Options button), not just the unseen ones.
function WN.Show(all)
    local f = WN.frame or WN.Build()
    local title, lines
    if all then
        title, lines = WN.Content(false, "0.0.0", ns.version)
    else
        title, lines = WN.Content(WN.fresh, WN.seen, ns.version)
    end
    local bullets = {}
    for _, l in ipairs(lines) do bullets[#bullets + 1] = "|cffffd100-|r  " .. l end
    f.title:SetText(title)
    f.body:SetText(table.concat(bullets, "\n"))
    local h = f.body.GetStringHeight and f.body:GetStringHeight() or 0
    if type(h) ~= "number" or h <= 0 then h = #bullets * 30 end
    f:SetHeight(math.max(150, h + 86))
    f:Show()
    f:Raise()
    WN.lastLines = lines
end

-- Closing records the version as seen; on a first run the bar style chooser comes next.
function WN.Close(skipChooser)
    WN.skipChooser = skipChooser
    if WN.frame and WN.frame:IsShown() then WN.frame:Hide() else WN.Finish() end
end

function WN.Finish()
    if WN.finishing then return end
    WN.finishing = true
    ns.cdb.seenVersion = ns.version
    local first, skip = WN.pendingFirstRun, WN.skipChooser
    WN.pendingFirstRun, WN.skipChooser = false, nil
    if first and not skip and ns.StyleChooser and not ns.cdb.styleChosen then
        ns.StyleChooser.FirstRun()
    end
    WN.finishing = false
end

function WN.Init()
    WN.fresh = ns.freshChar and true or false
    WN.seen = ns.cdb.seenVersion
    local due = WN.fresh or WN.seen == nil or L.CompareVersions(ns.version, WN.seen) > 0
    if not due then return end
    local _, lines = WN.Content(WN.fresh, WN.seen, ns.version)
    if #lines == 0 then ns.cdb.seenVersion = ns.version; return end
    WN.pendingFirstRun = true
    local function show() ns.RunOOC("whatsnew", function() WN.Show(false) end) end
    if C_Timer and C_Timer.After then C_Timer.After(3, show) else show() end
end
