-- Sanctum Mini / StyleChooser.lua
-- First-run choice of how the bars work (0.9.0), with a small drawing of each style.
-- Shown once per character, a few seconds after login, out of combat; again from the Bar
-- style button in Options or /sanc style. Closing it keeps the current style.

local _, ns = ...
local SC = {}
ns.StyleChooser = SC
local L = ns.Logic

local STYLES = {
    { mode = "bar", title = "Whole bar",
      text = "Each mouse click casts one spell, wherever you click on the bar. Simple and familiar.",
      parts = { "Heal" } },
    { mode = "ranks", title = "Ranks per third",
      text = "The click picks the spell, the third picks the rank: left a low rank to save mana, right your best.",
      parts = { "Heal R2", "Heal R3", "Heal R4" }, caption = "Left click: Heal" },
    { mode = "spells", title = "Spell per third",
      text = "Each third casts its own spell for each click. You choose them in Options.",
      parts = { "Renew", "Levitate", "Shield" }, caption = "Left click", tint = true },
}
local TINTS = { { 0.35, 0.6, 1 }, { 0.4, 1, 0.5 }, { 1, 0.8, 0.3 } }

local function fs(parent, text, template)
    local f = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    f:SetText(text or "")
    return f
end

-- A drawn bar: a white outline round the whole bar, a green health fill that rises and falls
-- like a bar in play (see SC.Animate), and its parts separated by thin lines.
local function drawBar(parent, style, w, h)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(w, h)
    local bg = bar:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.08, 0.08, 0.1, 1)
    local hp = bar:CreateTexture(nil, "BORDER"); hp:SetPoint("TOPLEFT", 1, -1); hp:SetPoint("BOTTOMLEFT", 1, 1)
    hp:SetWidth((w - 2) * 0.7); hp:SetColorTexture(0.15, 0.55, 0.2, 1)
    bar.hp, bar.fillW = hp, w - 2
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
                            { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
        local e = bar:CreateTexture(nil, "OVERLAY", nil, 2)
        e:SetPoint(side[1]); e:SetPoint(side[2])
        if side[3] then e:SetWidth(side[3]) else e:SetHeight(side[4]) end
        e:SetColorTexture(1, 1, 1, 0.85)
    end
    local n = #style.parts
    local part = w / n
    for i, text in ipairs(style.parts) do
        if style.tint then
            local t = bar:CreateTexture(nil, "ARTWORK")
            t:SetPoint("TOPLEFT", (i - 1) * part, 0); t:SetSize(part, h)
            local c = TINTS[i]; t:SetColorTexture(c[1], c[2], c[3], 0.22)
        end
        if i > 1 then
            local line = bar:CreateTexture(nil, "OVERLAY")
            line:SetPoint("TOPLEFT", (i - 1) * part, -2); line:SetSize(1, h - 4); line:SetColorTexture(1, 1, 1, 0.6)
        end
        local label = fs(bar, text)
        label:SetPoint("CENTER", bar, "LEFT", (i - 0.5) * part, 0)
    end
    return bar
end

function SC.Build()
    local f = CreateFrame("Frame", "SanctumStyleChooser", UIParent, "BackdropTemplate")
    f:SetSize(660, 236); f:SetPoint("CENTER", 0, 80)
    f:SetFrameStrata("DIALOG"); f:SetToplevel(true); f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tinsert(UISpecialFrames, "SanctumStyleChooser")
    local edge = f:CreateTexture(nil, "BACKGROUND", nil, -1); edge:SetPoint("TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0.30, 0.32, 0.38, 1)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.067, 0.075, 0.094, 1)
    local top = f:CreateTexture(nil, "BORDER"); top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(26)
    top:SetColorTexture(0.11, 0.12, 0.155, 1)
    local title = fs(f, "Sanctum Mini: how should your bars work?", "GameFontNormalLarge"); title:SetPoint("TOPLEFT", 10, -5)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", 2, 2)
    local sub = fs(f, "|cff999999You can change this any time: Bar style button in Options, or /sanc style.|r")
    sub:SetPoint("BOTTOMLEFT", 12, 10)
    f.cards = {}
    for i, st in ipairs(STYLES) do
        local card = CreateFrame("Frame", nil, f)
        card:SetSize(206, 172); card:SetPoint("TOPLEFT", 10 + (i - 1) * 216, -34)
        local cbg = card:CreateTexture(nil, "BACKGROUND"); cbg:SetAllPoints(); cbg:SetColorTexture(1, 1, 1, 0.04)
        card.border = card:CreateTexture(nil, "BORDER"); card.border:SetPoint("TOPLEFT", -1, 1); card.border:SetPoint("BOTTOMRIGHT", 1, -1)
        card.border:SetColorTexture(1, 0.82, 0, 0.8)
        local inner = card:CreateTexture(nil, "BORDER", nil, 1); inner:SetAllPoints(); inner:SetColorTexture(0.075, 0.083, 0.105, 1)
        local h = fs(card, st.title, "GameFontNormal"); h:SetPoint("TOP", 0, -10)
        if st.caption then
            local cap = fs(card, "|cffaaaaaa" .. st.caption .. "|r"); cap:SetPoint("TOP", 0, -34)
        end
        local bar = drawBar(card, st, 180, 28); bar:SetPoint("TOP", 0, -50)
        bar.phase = i * 2.1
        card.bar = bar
        local t = fs(card, st.text); t:SetPoint("TOPLEFT", 12, -92); t:SetWidth(182); t:SetJustifyH("LEFT")
        card.current = fs(card, "|cffffd100Current|r"); card.current:SetPoint("TOPRIGHT", -8, -34)
        local b = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
        b:SetSize(120, 22); b:SetPoint("BOTTOM", 0, 12); b:SetText("Use this")
        b:SetScript("OnClick", function() SC.Pick(st.mode) end)
        card.button, card.mode = b, st.mode
        f.cards[i] = card
    end
    -- The bars rise and fall while the window is open (OnUpdate stops when it is hidden).
    f.t = 0
    f:SetScript("OnUpdate", function(self, elapsed) SC.Animate(self, elapsed) end)
    f:Hide()
    SC.frame = f
    return f
end

-- Health between about 45% and 95%, a slow wave with a little wobble, different per card.
function SC.Fill(t, phase)
    local v = 0.70 + 0.20 * math.sin(t * 1.1 + phase) + 0.05 * math.sin(t * 3.7 + phase * 2)
    if v < 0.05 then v = 0.05 elseif v > 1 then v = 1 end
    return v
end

function SC.Animate(f, elapsed)
    f.t = (f.t or 0) + (elapsed or 0)
    for _, card in ipairs(f.cards) do
        local b = card.bar
        if b and b.hp then b.hp:SetWidth(b.fillW * SC.Fill(f.t, b.phase)) end
    end
end

function SC.Refresh()
    local f = SC.frame
    if not f then return end
    local cur = ns.BarStyle()
    for _, card in ipairs(f.cards) do
        local on = card.mode == cur
        card.border:SetShown(on)
        card.current:SetShown(on)
    end
end

function SC.Show()
    local f = SC.frame or SC.Build()
    ns.cdb.styleChosen = true   -- seen once is enough; closing keeps the current style
    SC.Refresh()
    f:Show()
    f:Raise()
end

function SC.Pick(mode)
    ns.SetBarStyle(mode)
    if ns.Insights then ns.Insights.Count("opt", "style " .. mode) end
    SC.frame:Hide()
    ns.Print("bar style: %s", L.BAR_STYLE_NAMES[mode])
    if mode == "spells" then
        ns.Print("pick a spell for each third in Options (empty thirds cast the click's normal spell)")
        if ns.Options and ns.Options.Toggle and not (ns.Options.frame and ns.Options.frame:IsShown()) then ns.Options.Toggle() end
    end
end

-- First run: once per character, after login settles, out of combat. Closing without a pick
-- keeps the current style and counts as chosen.
function SC.Init()
    if ns.cdb.styleChosen then return end
    -- The What's new window goes first and opens this one when it is closed.
    if ns.WhatsNew and ns.WhatsNew.pendingFirstRun then return end
    SC.FirstRun()
end

function SC.FirstRun()
    if ns.cdb.styleChosen then return end
    local function show()
        ns.RunOOC("stylechooser", function()
            if ns.cdb.styleChosen then return end
            ns.cdb.styleChosen = true
            SC.Show()
        end)
    end
    if C_Timer and C_Timer.After then C_Timer.After(4, show) else show() end
end
