-- Release guards: what ships must follow the publishing rules.
-- Shipped text: every file the TOC loads, the TOC itself, README and CHANGELOG.
local ctx = ...
local T, eq = ctx.T, ctx.eq

local function tocFile()
    for _, f in ipairs({ "SanctumMini_Camelot.toc", "SanctumMini.toc" }) do
        local h = io.open(f); if h then h:close(); return f end
    end
end

local function shipped()
    local toc = tocFile()
    local list = { toc, "README.md", "CHANGELOG.md" }
    for line in io.lines(toc) do
        line = line:gsub("\r", "")
        if line:match("%.lua$") then list[#list + 1] = line end
    end
    return list
end

local function read(f)
    local h = assert(io.open(f, "rb")); local s = h:read("*a"); h:close(); return s
end

local EN_DASH, EM_DASH = "\226\128\147", "\226\128\148"
local FORBIDDEN = "c" .. "laude"   -- split so this file does not match itself

T("Shipped files: no en or em dashes", function()
    for _, f in ipairs(shipped()) do
        local s = read(f)
        local at = s:find(EN_DASH, 1, true) or s:find(EM_DASH, 1, true)
        if at then
            local line = select(2, s:sub(1, at):gsub("\n", "")) + 1
            error(("%s line %d has an en or em dash"):format(f, line))
        end
    end
end)

T("Shipped files: no assistant name", function()
    for _, f in ipairs(shipped()) do
        local s = read(f):lower()
        local at = s:find(FORBIDDEN, 1, true)
        if at then
            local line = select(2, s:sub(1, at):gsub("\n", "")) + 1
            error(("%s line %d names the assistant"):format(f, line))
        end
    end
end)

T("Every file in the TOC exists and every addon .lua is in the TOC", function()
    local inToc = {}
    for _, f in ipairs(shipped()) do
        if f:match("%.lua$") then
            inToc[f] = true
            local h = io.open(f); assert(h, "missing " .. f); h:close()
        end
    end
    local p = io.popen("ls *.lua")
    for f in p:lines() do eq(inToc[f], true, f .. " not in the TOC") end
    p:close()
end)

T("Packaging ignores tests and workspace files", function()
    local s = read(".pkgmeta")
    assert(s:find("- tests", 1, true), "tests not ignored")
    assert(s:find('"_*"', 1, true), "_* not ignored")
end)
