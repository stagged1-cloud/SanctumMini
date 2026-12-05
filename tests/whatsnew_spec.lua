-- 0.9.6: What's new window.
local ctx = ...
local T, eq, L = ctx.T, ctx.eq, ctx.L
local env, sns = ctx.env, ctx.sns

T("CompareVersions and WhatsNewSince", function()
    eq(L.CompareVersions("0.9.10", "0.9.6"), 1); eq(L.CompareVersions("0.8.0", "0.8.0"), 0)
    eq(L.CompareVersions("0.7.3", "0.8"), -1)
    local list = { { v = "0.8.0", lines = { "a" } }, { v = "0.9.0", lines = { "b" } }, { v = "1.0.0", lines = { "c" } } }
    local got = L.WhatsNewSince(list, "0.8.0", "0.9.6")
    eq(#got, 1); eq(got[1].v, "0.9.0")
    eq(#L.WhatsNewSince(list, nil, "0.9.6"), 2)
end)

T("What's new content: welcome for a new character, notes since last seen otherwise", function()
    local WN = sns.WhatsNew
    local title, lines = WN.Content(true, nil, "0.9.6")
    eq(title, "Welcome to Sanctum Mini"); assert(#lines >= 3)
    title, lines = WN.Content(false, nil, "0.9.6")
    assert(title:find("0.9.6", 1, true)); assert(#lines >= 8, "a save from 0.7.3 sees everything since")
    local _, few = WN.Content(false, "0.9.5", "0.9.6")
    eq(#few, 1)
    local _, none = WN.Content(false, "0.9.6", "0.9.6")
    eq(#none, 0)
end)

T("Notes follow the publishing rules and cover the current version", function()
    local WN = sns.WhatsNew
    local found = false
    for _, e in ipairs(WN.NOTES) do
        if e.v == sns.version then found = true end
        for _, l in ipairs(e.lines) do
            assert(not l:find("\226\128\148", 1, true) and not l:find("\226\128\147", 1, true), l)
            assert(not l:lower():find("c" .. "laude", 1, true), l)
        end
    end
    eq(found, true, "a note for " .. sns.version)
end)

T("First login: What's new shows first, the style chooser after it closes", function()
    local WN, SC = sns.WhatsNew, sns.StyleChooser
    assert(WN.frame and WN.frame:IsShown() or sns.cdb.seenVersion == sns.version, "shown at login or already closed")
    sns.cdb.styleChosen = nil
    sns.cdb.seenVersion = nil
    if SC.frame then SC.frame:Hide() end
    WN.pendingFirstRun = true
    WN.Show(false)
    eq(WN.frame:IsShown(), true)
    WN.frame.ok._scripts.OnClick(WN.frame.ok)
    eq(WN.frame:IsShown(), false)
    eq(sns.cdb.seenVersion, sns.version, "recorded")
    eq(SC.frame:IsShown(), true, "chooser next")
    SC.frame:Hide()
end)

T("/sanc new and the Options button show every note", function()
    env.SlashCmdList.SANCTUM("new")
    eq(sns.WhatsNew.frame:IsShown(), true)
    assert(#sns.WhatsNew.lastLines >= 8)
    sns.WhatsNew.Close(true)
    env.SlashCmdList.SANCTUM("")
    local b = sns.Options.frame.newButton
    b._scripts.OnClick(b)
    eq(sns.WhatsNew.frame:IsShown(), true)
    sns.WhatsNew.Close(true)
end)

T("Escape (hiding the window) records the version and moves the first run on", function()
    local WN, SC = sns.WhatsNew, sns.StyleChooser
    sns.cdb.seenVersion, sns.cdb.styleChosen = nil, nil
    if SC.frame then SC.frame:Hide() end
    WN.pendingFirstRun = true
    WN.Show(false)
    WN.frame:Hide()
    if WN.frame._scripts.OnHide then WN.frame._scripts.OnHide(WN.frame) end
    eq(sns.cdb.seenVersion, sns.version)
    eq(SC.frame:IsShown(), true)
    SC.frame:Hide()
end)

T("Test mode: fake bars lose their click settings and get them back after", function()
    local F = sns.Frames
    env.InCombatLockdown = function() return false end
    if F.test then F.ToggleTest() end
    sns.cdb.bindings["1"] = "Heal"
    F.ApplyBindings()
    local party = F.buttons[2]
    assert(party:GetAttribute("type1"), "live party bar has a click")
    F.ToggleTest()
    eq(party:GetAttribute("type1"), nil, "fake bar cannot cast")
    eq(F.byUnit.player:GetAttribute("type1") ~= nil, true, "your own bar still casts")
    F.ToggleTest()
    assert(party:GetAttribute("type1"), "restored")
end)

T("Rehearsal clicks never count against the rank self-check", function()
    local F, K, I = sns.Frames, sns.Checks, sns.Insights
    if not F.test then F.ToggleTest() end
    K.zoneMisses = 0
    local oldUE = env.UnitExists
    env.UnitExists = function(u) return u == "player" end
    local z = F.buttons[2].zones[1]
    z.zone = "low"
    for _ = 1, 5 do I.OnClick(z, "LeftButton") end
    env.UnitExists = oldUE
    eq(K.zoneMisses, 0)
    F.ToggleTest()
end)
