-- Shared stubs for the ForeverSettings tests. run.js loads this file as HARNESS_SRC; a test starts with
--   local H = assert(load(HARNESS_SRC, "=harness"))()
-- ADDON_SRC and BENCH_SRC hold the addon sources ("" when Bench.lua does not exist yet).
-- The tests run under Lua 5.3 (fengari) but the game runs Lua 5.1: addon code stays within 5.1.
local H = {}
local results = {}

function H.check(name, cond, detail)
    results[#results + 1] = (cond and "PASS " or "FAIL ") .. name .. (cond and "" or ("  -- " .. tostring(detail)))
end

function H.results() return table.concat(results, "\n") end

-- Runs fn under pcall; the test passes when fn returns true. An error is a FAIL carrying its message,
-- so a missing function shows as a named failure instead of aborting the whole file.
function H.test(name, fn)
    local ok, res, detail = pcall(fn)
    if ok and res == true then
        H.check(name, true)
    elseif ok then
        H.check(name, false, detail or "assertion false")
    else
        H.check(name, false, tostring(res))
    end
end

-- Frames and timers belong to one boot; the next boot starts with none.
local frames, timers, clock = {}, {}, 0

local function runTimers()
    local progressed = true
    while progressed do
        progressed = false
        for i, t in ipairs(timers) do
            if t.due <= clock then
                table.remove(timers, i)
                t.fn()
                progressed = true
                break
            end
        end
    end
end

local function tick(dt)
    clock = clock + dt
    runTimers()
end

local noLines = false       -- set by H.boot (opts.lines = false): a client whose frames have no CreateLine

-- The named parts of the game's templates (Blizzard_SharedXML). A frame whose template has no such part answers nil, as the
-- client does, where every other capitalised name is a method that does nothing.
local PART = {}
for _, part in ipairs({ "Left", "Middle", "Right", "Text", "Bg", "NineSlice", "Inset", "CloseButton", "TitleContainer", "TitleText",
    "PortraitContainer", "TopTileStreaks", "Track", "Thumb", "Begin", "End", "Cursor" }) do PART[part] = true end
local TEMPLATES                                     -- template name -> function(frame) adding its parts

-- The calls a font string, an edit box and a button share for their font objects.
local function addFontCalls(f)
    function f:SetFontObject(object)
        assert(type(object) == "table" and object.members, "SetFontObject needs a font object")
        self._fontObject, self._textColor, self._justifyH = object, nil, nil
    end
    function f:SetJustifyH(h) self._justifyH = h end
    function f:GetJustifyH() return self._justifyH or "CENTER" end
    function f:GetFontObject() return self._fontObject end
    function f:SetFont(path) return not BADFONTS[path] end
    function f:SetTextColor(r, g, b, a) self._textColor = { r, g, b, a } end
    function f:GetTextColor()
        local c = self._textColor or (self._fontObject and self._fontObject.color) or { 1, 1, 1 }
        return c[1], c[2], c[3], c[4] or 1
    end
end

-- A region's scale on screen: its own times that of every parent.
local function effectiveScale(region)
    local scale = 1
    while region do scale, region = scale * (region._scale or 1), region.parent end
    return scale
end
-- How many pixels of the screen `size` units of a region cover: the screen is 768 units high at scale 1, whatever its pixels.
function H.pixels(region, size) return size * effectiveScale(region) * select(2, GetPhysicalScreenSize()) / 768 end

local function makeFrame(kind, name, parent, template)
    local f = { kind = kind, name = name, parent = parent, template = template, events = {}, scripts = {}, shown = true,
        children = {}, fontStrings = {}, textures = {}, lines = {}, enabled = true, checked = false }
    if parent and parent.children then parent.children[#parent.children + 1] = f end
    -- A line records its end points, thickness and colour, so a test can read what a graph would look like. A client
    -- without lines answers `false` here, so `type(frame.CreateLine) == "function"` is the test for them.
    if noLines then
        f.CreateLine = false
    else
        function f:CreateLine()
            local line = { kind = "Line", shown = true, parent = self }
            function line:SetStartPoint(...) self._start = { ... } end
            function line:SetEndPoint(...) self._end = { ... } end
            function line:SetThickness(t) self._thickness = t end
            function line:SetColorTexture(r, g, b, a) self._color = { r, g, b, a } end
            function line:Show() self.shown = true end
            function line:Hide() self.shown = false end
            function line:IsShown() return self.shown end
            setmetatable(line, { __index = function(_, k)
                if type(k) == "string" and k:match("^%u") then return function() return H.noop end end
            end })
            self.lines[#self.lines + 1] = line
            return line
        end
    end
    function f:SetScale(s) self._scale = s end
    function f:GetEffectiveScale() return effectiveScale(self) end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:GetScript(k) return self.scripts[k] end
    function f:HookScript(k, fn)
        local first = self.scripts[k]
        self.scripts[k] = first and function(...) first(...) fn(...) end or fn
    end
    addFontCalls(f)
    function f:SetNormalFontObject(o) self._normalFont = o end
    function f:SetHighlightFontObject(o) self._highlightFont = o end
    function f:SetDisabledFontObject(o) self._disabledFont = o end
    function f:SetAlpha(a) self._alpha = a end
    -- How far a scroll frame has been scrolled. Only a move tells OnVerticalScroll; a test gives it a range and a height.
    function f:SetVerticalScroll(v)
        if v == self:GetVerticalScroll() then return end
        self._scroll = v
        if self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self, v) end
    end
    function f:GetVerticalScroll() return self._scroll or 0 end
    function f:GetVerticalScrollRange() return self._range or 0 end
    function f:GetHeight() return self._height or 0 end
    -- Showing and hiding run OnShow and OnHide on a real change of state, after it, as the client does.
    function f:Show()
        local was = self.shown
        self.shown = true
        if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function f:Hide()
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function f:IsShown() return self.shown end
    function f:SetPoint(...) self._point = { ... } end
    function f:SetSize(w, h) self._width, self._height = w, h end
    function f:SetText(text)
        self._text = text
        if self.Text then self.Text:SetText(text) end
    end
    function f:GetText() return self._text end
    function f:SetEnabled(on) self.enabled = on and true or false end
    function f:IsEnabled() return self.enabled end
    function f:LockHighlight() self.locked = true end
    function f:UnlockHighlight() self.locked = false end
    function f:SetChecked(on) self.checked = on and true or false end
    function f:GetChecked() return self.checked end
    -- The pictures a check button shows when ticked, and when ticked but disabled (the client draws the second one then).
    function f:SetCheckedTexture(tex) self._checkedTexture = tex end
    function f:SetDisabledCheckedTexture(tex) self._disabledCheckedTexture = tex end
    -- A slider keeps its range and value; changing the value in code runs OnValueChanged with userInput false, as the client's
    -- does (a test fires the script itself, with userInput true, to play a drag).
    function f:SetMinMaxValues(lo, hi) self._min, self._max = lo, hi end
    function f:SetValueStep(step) self._step = step end
    function f:SetValue(v)
        local changed = self._value ~= v
        self._value = v
        if changed and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v, false) end
    end
    function f:GetValue() return self._value end
    -- A click on an enabled button runs its OnClick script; a check button flips first, as the client's does.
    function f:Click()
        if not self.enabled then return end
        if self.kind == "CheckButton" then self.checked = not self.checked end
        local fn = self.scripts.OnClick
        if fn then fn(self) end
    end
    -- A font string is a text holder that belongs to the frame that created it.
    function f:CreateFontString(fsName, layer, fsTemplate)
        local fs = { kind = "FontString", name = fsName, layer = layer, template = fsTemplate, shown = true, parent = self }
        function fs:SetText(text) self._text = text end
        function fs:GetText() return self._text end
        function fs:Show() self.shown = true end
        function fs:Hide() self.shown = false end
        function fs:IsShown() return self.shown end
        -- Where a font string stands and in what colour, so a test can read what a window would look like.
        function fs:SetPoint(...) self._point = { ... } end
        function fs:ClearAllPoints() self._point = nil end
        function fs:SetWidth(w) self._width = w end

        function fs:SetJustifyV(v) self._justifyV = v end
        function fs:SetWordWrap(on) self._wordWrap = on end
        addFontCalls(fs)
        -- The client's answer for how tall the text is once wrapped; a test sets STRINGHEIGHT(fs) to simulate it, else the
        -- answer is not a number and the addon falls back to a count of lines.
        function fs:GetStringHeight()
            if STRINGHEIGHT then return STRINGHEIGHT(self) end
            return H.noop
        end
        setmetatable(fs, { __index = function(_, k)
            if type(k) == "string" and k:match("^%u") then return function() return H.noop end end
        end })
        self.fontStrings[#self.fontStrings + 1] = fs
        return fs
    end
    -- A texture records its colour, size and position, so a test can read what a chart would look like.
    function f:CreateTexture(texName, layer)
        local tex = { kind = "Texture", name = texName, layer = layer, shown = true, parent = self }
        -- A real texture has no SetText (a font string does): calling it raises, as it does in the client.
        function tex:SetText() error("a texture has no SetText") end
        function tex:SetColorTexture(r, g, b, a) self._color = { r, g, b, a } end
        -- A picture from a file, which part of it (SetTexCoord: left, right, top, bottom) and its tint (SetVertexColor).
        function tex:SetTexture(path) self._texture = path end
        function tex:SetTexCoord(l, r, t, b) self._texCoord = { l, r, t, b } end
        function tex:SetVertexColor(r, g, b, a) self._vertex = { r, g, b, a } end
        function tex:SetAlpha(a) self._alpha = a end
        function tex:SetWidth(w) self._width = w end
        function tex:SetHeight(h) self._height = h end
        function tex:GetEffectiveScale() return effectiveScale(self) end
        function tex:SetSize(w, h) self._width, self._height = w, h end
        -- _point is the last anchor given; _points every anchor in order (a texture anchored at two corners stretches between them).
        function tex:SetPoint(...)
            self._point = { ... }
            self._points = self._points or {}
            self._points[#self._points + 1] = { ... }
        end
        function tex:ClearAllPoints() self._point, self._points = nil, nil end
        function tex:Show() self.shown = true end
        function tex:Hide() self.shown = false end
        function tex:IsShown() return self.shown end
        setmetatable(tex, { __index = function(_, k)
            if type(k) == "string" and k:match("^%u") then return function() return H.noop end end
        end })
        self.textures[#self.textures + 1] = tex
        return tex
    end
    -- Any other capitalised method (SetSize, SetMovable ...) does nothing and can be chained.
    setmetatable(f, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") and not PART[k] then return function() return H.noop end end
    end })
    frames[#frames + 1] = f
    if template then assert(TEMPLATES[template], "no such template: " .. tostring(template))(f) end
    return f
end

-- The colour a button's label shows now: its disabled font's while it is off, else its normal one's.
function H.labelColor(b)
    local font = b.enabled and b._normalFont or b._disabledFont
    return font and font.color
end

-- MinimalScrollBar (Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua) keeps how far it is (0 to 1) and how much is in sight, and
-- hides itself while everything is, once told to.
local function between(v) return math.max(0, math.min(1, v)) end
local function moveBar(bar, pct)
    bar.pct = between(pct)
    for _, fn in ipairs(bar.callbacks) do fn(bar.pct) end
end
local function scrollBarParts(bar)
    bar.pct, bar.extent, bar.step, bar.callbacks = 0, 0, 0, {}
    function bar:SetHideIfUnscrollable(on) self.hides = on end
    function bar:SetVisibleExtentPercentage(v)
        self.extent = between(v)
        local scrolls = self.extent > 0 and self.extent < 1
        if self.hides then if scrolls then self:Show() else self:Hide() end end
    end
    function bar:ScrollStepInDirection(direction) moveBar(self, self.pct + direction * self.step) end
    bar.Track = makeFrame("Frame", nil, bar)
    bar.Track.Thumb = makeFrame("Frame", nil, bar.Track)
    for _, owner in ipairs({ bar.Track, bar.Track.Thumb }) do
        owner.Begin, owner.Middle, owner.End = owner:CreateTexture(), owner:CreateTexture(), owner:CreateTexture()
    end
end
local function threeSlice(f) f.Left, f.Middle, f.Right = f:CreateTexture(), f:CreateTexture(), f:CreateTexture() end
local function inset(f) f.Bg, f.NineSlice = f:CreateTexture(), makeFrame("Frame", nil, f) end
TEMPLATES = {
    ButtonFrameTemplate = function(f)
        inset(f)
        f.TopTileStreaks, f.PortraitContainer = f:CreateTexture(), makeFrame("Frame", nil, f)
        f.TitleContainer = makeFrame("Frame", nil, f)
        f.TitleContainer.TitleText = f.TitleContainer:CreateFontString()
        f.CloseButton = makeFrame("Button", nil, f)
        f.Inset = makeFrame("Frame", nil, f)
        inset(f.Inset)
    end,
    UIPanelButtonTemplate = function(f)
        threeSlice(f)
        f.Text = f:CreateFontString()
    end,
    UICheckButtonTemplate = function(f)
        f.Text = f:CreateFontString()
        f._checkedTexture = f:CreateTexture()
    end,
    MinimalScrollBar = scrollBarParts,
    UIDropDownMenuTemplate = function() end,
}

-- What Theme.lua asks of the client: font objects for each alphabet, hooks, and ScrollUtil. BADFONTS[path] = true is a font
-- file the client cannot load.
local FONTS = { roman = 12, russian = 12, korean = 12, simplifiedchinese = 15, traditionalchinese = 13 }
local Font = {}
Font.__index = Font
function Font:GetFontObjectForAlphabet(alphabet)
    local m = self.members[alphabet]
    return { GetFont = function() return m.file, m.height, m.flags end }
end
function Font:SetTextColor(r, g, b) self.color = { r, g, b } end
local function installLooks()
    local function gameFont()
        local members = {}
        for alphabet, height in pairs(FONTS) do members[alphabet] = { file = "game-" .. alphabet, height = height, flags = "" } end
        return setmetatable({ members = members, color = { 1, 1, 1 } }, Font)
    end
    _G.BADFONTS = {}
    _G.GameFontHighlight, _G.GameFontHighlightSmall, _G.GameFontHighlightLarge = gameFont(), gameFont(), gameFont()
    local names = {}
    _G.CreateFontFamily = function(name, members)
        assert(not names[name], "a second font family named " .. name)
        names[name] = true
        local byAlphabet = {}
        for _, m in ipairs(members) do byAlphabet[m.alphabet] = { file = m.file, height = m.height, flags = m.flags } end
        return setmetatable({ members = byAlphabet, color = { 1, 1, 1 } }, Font)
    end
    _G.hooksecurefunc = function(owner, name, fn)
        local original = assert(owner[name], name)
        owner[name] = function(...)
            original(...)
            fn(...)
        end
    end
    _G.unpack = _G.unpack or table.unpack
    _G.geterrorhandler = function() return function(err) ERRORS[#ERRORS + 1] = tostring(err) end end
    _G.ERRORS = {}
    _G.ButtonFrameTemplate_HidePortrait = function() end
    _G.ButtonFrameTemplate_HideButtonBar = function() end
    -- Blizzard_SharedXML/Shared/Scroll/ScrollUtil.lua: the bar and the frame move each other.
    _G.ScrollUtil = { InitScrollFrameWithScrollBar = function(scroll, bar)
        local function echo(self, offset)
            local range = self:GetVerticalScrollRange()
            moveBar(bar, range > 0 and offset / range or 0)
        end
        scroll:SetScript("OnVerticalScroll", echo)
        function scroll:SetPanExtent(v) self.pan = v end
        scroll:SetScript("OnScrollRangeChanged", function(self, _, range)
            self._range = range
            echo(self, self:GetVerticalScroll())
            bar.step = range > 0 and between(self.pan / range) or 0
            bar:SetVisibleExtentPercentage(self:GetHeight() > 0 and self:GetHeight() / (range + self:GetHeight()) or 0)
        end)
        scroll:SetScript("OnMouseWheel", function(_, delta) bar:ScrollStepInDirection(-delta) end)
        bar.callbacks[#bar.callbacks + 1] = function(pct) scroll:SetVerticalScroll(pct * scroll:GetVerticalScrollRange()) end
    end }
end

-- The player's UI, to install between two boots (opts.host). Each records what it was asked to paint in .calls as { name, object }.
local function recorder(calls, name) return function(object) calls[#calls + 1] = { name, object } end end

-- EllesmereUI's published skinning calls. It hands them over at its own PLAYER_LOGIN, so e.login() does it here.
function H.ellesmere()
    local host = { calls = {}, font = "eui.ttf", accent = { 0, 0.8, 0.6 }, looks = {} }
    local S = {}
    for _, name in ipairs({ "Shell", "Panel", "Inset", "Button", "EditBox", "Checkbox", "ScrollBar", "CloseButton" }) do
        S[name] = recorder(host.calls, name)
    end
    -- Its Button fades every texture the button has by then, except those it is told to keep.
    function S.Button(b)
        host.calls[#host.calls + 1] = { "Button", b }
        for _, tex in ipairs(b.textures) do tex:SetAlpha(0) end
    end
    host.S = S
    function S.GetAccentColor() return host.accent[1], host.accent[2], host.accent[3] end
    function S.GetPanelColor() return 0.07, 0.07, 0.07, 1 end
    function S.GetFont() return host.font, "OUTLINE" end
    function S.OnLooksChanged(fn) host.looks[#host.looks + 1] = fn end
    function host.changed() for _, fn in ipairs(host.looks) do fn() end end
    _G.EllesmereUI = { RegisterSkin = function(name, fn)
        assert(name == "ForeverSettings", "register under the addon's folder name")
        host.handOver = function() fn(S) end
    end }
    return host
end

-- ElvUI's calls as openly licensed addons use them.
function H.elvui()
    local host = { calls = {} }
    local S = {}
    for _, name in ipairs({ "HandlePortraitFrame", "HandleFrame", "HandleButton", "HandleCloseButton", "HandleEditBox",
        "HandleCheckBox", "HandleTrimScrollBar" }) do
        S[name] = function(_, object) host.calls[#host.calls + 1] = { name, object } end
    end
    host.E = { media = { normFont = "elv.ttf", rgbvaluecolor = { 0.1, 0.5, 0.8 }, bordercolor = { 0, 0, 0 },
        backdropcolor = { 0.1, 0.1, 0.1 }, backdropfadecolor = { 0.06, 0.06, 0.06, 0.8 } } }
    function host.E:GetModule(name) if name == "Skins" then return S end end
    function host.E:UpdateMedia() end
    _G.ElvUI = { host.E }
    return host
end

H.noop = setmetatable({}, { __index = function(_, k)
    if type(k) == "string" and k:match("^%u") then return function() return H.noop end end
end })

function H.frames() return frames end

local function snapshotFrames()
    local list = {}
    for i, f in ipairs(frames) do list[i] = f end
    return list
end

-- opts.fresh          forget the saved variables (a first ever login)
-- opts.noload         do not fire ADDON_LOADED for the addon
-- opts.useC           expose the C_CVar namespace and make the global SetCVar unusable
-- opts.bench          false: do not load Bench.lua (default: load it when it exists)
-- opts.nounitspeed    leave GetUnitSpeed undefined
-- opts.console        "new" (default), "legacy" or "none": which console-list function the client has
-- opts.noDefault      GetCVarDefault raises for every name (a client with no default to give)
-- opts.skin           false: do not load Theme.lua and Skin.lua (default: load them when they exist)
-- opts.host           "ellesmere" or "elvui": that UI is installed too; env.host is its stand-in (H.ellesmere, H.elvui)
-- opts.profiles       false: do not load Profiles.lua (default: load it when it exists)
-- opts.guide          false: do not load Guide.lua (default: load it when it exists)
-- opts.recommend      false: do not load Recommend.lua (default: load it when it exists)
-- opts.results        false: do not load Results.lua (default: load it when it exists)
-- opts.names          false: do not load Names.lua (default: load it when it exists)
-- opts.settings       false: do not load Settings.lua (default: load it when it exists)
-- opts.graph          false: do not load Graph.lua (default: load it when it exists)
-- opts.lines          false: the frames have no CreateLine (an older client)
-- opts.defaults       false: a real first install, which forces nothing. Otherwise a first login finds saved variables that
--                     already force groundEffectDensity at 64 (what the addon used to seed): most tests need one forced entry
function H.boot(cvars, opts)
    opts = opts or {}
    noLines = opts.lines == false
    if opts.fresh then _G.ForeverSettingsDB = nil end
    frames, timers, clock = {}, {}, 0

    _G.CVARS = cvars
    _G.OUT = {}
    _G.COMBAT = false
    _G.SETFAIL = {}
    _G.SPEED = 0
    _G.FALLING = false
    _G.NOUNITSPEED = opts.nounitspeed or false
    _G.GAMETIME = { 12, 0 }
    _G.DERIVED = {}
    _G.LOCKED = {}
    _G.EXTRACMDS = {}

    _G.GETHOOK = nil        -- a test may set this: called with the CVar name before every GetCVar answers
    _G.STRINGHEIGHT = nil   -- a test may set this: called with a font string, answers its wrapped height
    _G.SETLOG = {}          -- every SetCVar call, by name, in order
    _G.GetCVar = function(n)
        if GETHOOK then GETHOOK(n) end
        local value = CVARS[n]
        if value == nil and type(n) == "string" then      -- the client answers CVar names without regard to case
            for name, v in pairs(CVARS) do
                if name:lower() == n:lower() then return v end
            end
        end
        return value
    end
    _G.SetCVar = function(n, v)
        SETLOG[#SETLOG + 1] = n
        if opts.useC then error("global SetCVar must not be used when C_CVar exists") end
        if SETFAIL[n] == "error" then error("boom") end
        if LOCKED[n] and COMBAT then error("locked in combat") end
        if SETFAIL[n] == "clamp" then return true end
        local key = n                                           -- the client answers CVar names without regard to case
        if CVARS[key] == nil and type(n) == "string" then
            for name in pairs(CVARS) do
                if name:lower() == n:lower() then key = name break end
            end
        end
        if CVARS[key] == nil then error("Unknown CVar") end
        -- SETFAIL[n] = { ask = a, to = b }: asked for a, the client keeps b instead (a clamp that moves the value).
        local moved = type(SETFAIL[n]) == "table" and tostring(v) == SETFAIL[n].ask
        CVARS[key] = moved and SETFAIL[n].to or tostring(v)
        local derive = DERIVED[key]
        if derive then derive(CVARS[key], CVARS) end
        return true
    end
    _G.GetCVarDefault = function(n)
        if opts.noDefault then error("no default for " .. tostring(n)) end
        return "D" .. n
    end
    _G.InCombatLockdown = function() return COMBAT end
    _G.SHIFT = false        -- a test sets this to hold the Shift key down
    _G.IsShiftKeyDown = function() return SHIFT == true end
    _G.print = function(s) OUT[#OUT + 1] = s end
    _G.SlashCmdList = {}
    _G.C_CVar = nil
    if opts.useC then
        _G.C_CVar = {
            GetCVar = function(n) return CVARS[n] end,
            SetCVar = function(n, v) CVARS[n] = tostring(v) return true end,
        }
    end
    -- The console list: "new" (default) is C_Console.GetAllCommands, "legacy" the older global ConsoleGetAllCommands,
    -- "none" has neither (what the real Forever client turned out to offer).
    local function consoleList()
        local list = {}
        for name in pairs(CVARS) do list[#list + 1] = { command = name } end
        table.sort(list, function(a, b) return a.command < b.command end)
        for _, name in ipairs(EXTRACMDS) do list[#list + 1] = { command = name } end
        return list
    end
    local console = opts.console or "new"
    _G.C_Console, _G.ConsoleGetAllCommands = nil, nil
    if console == "new" then
        _G.C_Console = { GetAllCommands = consoleList }
    elseif console == "legacy" then
        _G.ConsoleGetAllCommands = consoleList
    end
    if NOUNITSPEED then _G.GetUnitSpeed = nil else _G.GetUnitSpeed = function() return SPEED end end
    _G.IsFalling = function() return FALLING end
    _G.GetRealZoneText = function() return "Test Zone" end
    _G.IsInInstance = function() return false, "none" end
    _G.GetNumGroupMembers = function() return 0 end
    _G.GetPhysicalScreenSize = function() return 3440, 1440 end
    _G.GetGameTime = function() return GAMETIME[1], GAMETIME[2] end
    _G.time = function() return 1790000000 end
    _G.C_Timer = { After = function(sec, fn) timers[#timers + 1] = { due = clock + sec, fn = fn } end }
    _G.CreateFrame = makeFrame

    -- The client's UI surface that UI.lua touches. Menu systems are chosen with opts.menu: "new" (default), "old", "none".
    _G.UIParent = makeFrame("Frame", "UIParent")
    UIParent:SetScale(768 / 1440)                   -- one unit is one pixel, until a test sets another scale
    -- As in Blizzard_SharedXML/PixelUtil.lua.
    _G.PixelUtil = { GetNearestPixelSize = function(size, scale, minPixels)
        if size == 0 and (not minPixels or minPixels == 0) then return 0 end
        local unit = 768 / select(2, GetPhysicalScreenSize())
        local pixels = math.floor(size * scale / unit + 0.5)
        if minPixels then pixels = math.max(pixels, minPixels) end
        return pixels * unit / scale
    end }
    _G.Minimap = makeFrame("Frame", "Minimap")
    function Minimap:GetWidth() return 140 end
    function Minimap:GetCenter() return 1000, 800 end
    function Minimap:GetEffectiveScale() return 1 end
    _G.UISpecialFrames = {}
    _G.tinsert = table.insert
    _G.tremove = table.remove
    _G.CURSOR = { 1000, 800 }
    _G.GetCursorPosition = function() return CURSOR[1], CURSOR[2] end
    installLooks()
    _G.EllesmereUI, _G.ElvUI = nil, nil
    local host = opts.host and H[opts.host]()
    -- A forbidden tooltip raises at any call but IsForbidden, as the client's does.
    _G.GameTooltip = { lines = {}, shown = false, forbidden = false }
    function GameTooltip:IsForbidden() return self.forbidden end
    function GameTooltip:SetOwner(owner) assert(not self.forbidden, "forbidden"); self.owner = owner; self.lines = {} end
    function GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
    function GameTooltip:SetText(text) self.lines = { text } end
    function GameTooltip:Show() self.shown = true end
    function GameTooltip:Hide() assert(not self.forbidden, "forbidden"); self.shown = false end
    _G.MENUCALLS = { items = {}, levels = {} }
    _G.MenuUtil, _G.UIDropDownMenu_Initialize, _G.ToggleDropDownMenu = nil, nil, nil
    _G.UIDropDownMenu_CreateInfo, _G.UIDropDownMenu_AddButton, _G.UIDropDownMenu_AddSeparator = nil, nil, nil
    local menu = opts.menu or "new"
    if menu == "new" then
        local function node(list)
            local n = {}
            function n:CreateTitle(text) list[#list + 1] = { kind = "title", text = text } end
            function n:CreateDivider() list[#list + 1] = { kind = "divider" } end
            function n:CreateCheckbox(text, isSelected, setSelected)
                local entry = { kind = "check", text = text, isSelected = isSelected, fn = setSelected }
                list[#list + 1] = entry
                local element = {}
                function element:SetEnabled(on) entry.disabled = not on end
                function element:SetTooltip(fn) entry.tooltip = fn end
                return element
            end
            function n:CreateButton(text, fn)
                local entry = { kind = fn and "button" or "submenu", text = text, fn = fn, children = {} }
                list[#list + 1] = entry
                local child = node(entry.children)
                function child:SetEnabled(on) entry.disabled = not on end
                function child:SetTooltip(tip) entry.tooltip = tip end
                return child
            end
            return n
        end
        _G.MenuUtil = { CreateContextMenu = function(owner, generator)
            MENUCALLS.owner = owner
            MENUCALLS.items = {}
            generator(owner, node(MENUCALLS.items))
        end }
    elseif menu == "old" then
        _G.UIDropDownMenu_Initialize = function(_, init, display) MENUCALLS.init, MENUCALLS.display = init, display end
        _G.UIDropDownMenu_CreateInfo = function() return {} end
        _G.UIDropDownMenu_AddButton = function(info, level)
            local l = MENUCALLS.levels[level or 1]
            l[#l + 1] = info
        end
        _G.UIDropDownMenu_AddSeparator = function(level)
            local l = MENUCALLS.levels[level or 1]
            l[#l + 1] = { separator = true }
        end
        _G.ToggleDropDownMenu = function(_, _, frame, anchor)
            MENUCALLS.anchor = anchor
            MENUCALLS.levels = { {}, {} }
            MENUCALLS.init(frame, 1)
            for _, info in ipairs(MENUCALLS.levels[1]) do
                if info.hasArrow then MENUCALLS.init(frame, 2, info.menuList) end
            end
        end
    end

    local ns = {}
    assert(load(ADDON_SRC, "=ForeverSettings.lua"))("ForeverSettings", ns)
    if opts.names ~= false and NAMES_SRC and NAMES_SRC ~= "" then
        assert(load(NAMES_SRC, "=Names.lua"))("ForeverSettings", ns)
    end
    if opts.advanced ~= false and ADVANCED_SRC and ADVANCED_SRC ~= "" then
        assert(load(ADVANCED_SRC, "=Advanced.lua"))("ForeverSettings", ns)
    end
    if opts.bench ~= false and BENCH_SRC and BENCH_SRC ~= "" then
        assert(load(BENCH_SRC, "=Bench.lua"))("ForeverSettings", ns)
    end
    if opts.profiles ~= false and PROFILES_SRC and PROFILES_SRC ~= "" then
        assert(load(PROFILES_SRC, "=Profiles.lua"))("ForeverSettings", ns)
    end
    if opts.recommend ~= false and RECOMMEND_SRC and RECOMMEND_SRC ~= "" then
        assert(load(RECOMMEND_SRC, "=Recommend.lua"))("ForeverSettings", ns)
    end
    if opts.ui ~= false and UI_SRC and UI_SRC ~= "" then
        assert(load(UI_SRC, "=UI.lua"))("ForeverSettings", ns)
    end
    if opts.skin ~= false and THEME_SRC and THEME_SRC ~= "" then
        assert(load(THEME_SRC, "=Theme.lua"))("ForeverSettings", ns)
    end
    if opts.skin ~= false and SKIN_SRC and SKIN_SRC ~= "" then
        assert(load(SKIN_SRC, "=Skin.lua"))("ForeverSettings", ns)
    end
    if opts.settings ~= false and SETTINGS_SRC and SETTINGS_SRC ~= "" then
        assert(load(SETTINGS_SRC, "=Settings.lua"))("ForeverSettings", ns)
    end
    if opts.graph ~= false and GRAPH_SRC and GRAPH_SRC ~= "" then
        assert(load(GRAPH_SRC, "=Graph.lua"))("ForeverSettings", ns)
    end
    if opts.guide ~= false and GUIDE_SRC and GUIDE_SRC ~= "" then
        assert(load(GUIDE_SRC, "=Guide.lua"))("ForeverSettings", ns)
    end
    if opts.results ~= false and RESULTS_SRC and RESULTS_SRC ~= "" then
        assert(load(RESULTS_SRC, "=Results.lua"))("ForeverSettings", ns)
    end

    local env = { ns = ns, host = host }
    function env.fire(e, ...)
        for _, f in ipairs(snapshotFrames()) do
            local fn = f.scripts.OnEvent
            if fn and f.events[e] then fn(f, e, ...) end
        end
    end
    function env.slash(m) SlashCmdList.FOREVERSETTINGS(m) end
    -- The end of a login: the host UI hands its calls over, and the look is decided a frame later.
    function env.login()
        if host and host.handOver then host.handOver() end
        env.fire("PLAYER_LOGIN")
        tick(0.01)
    end
    -- Calls every shown frame's OnUpdate with dt = costFn(CVARS) until `seconds` of frame time has passed.
    function env.pump(seconds, costFn)
        local t, n = 0, 0
        while t < seconds do
            local dt = costFn(CVARS)
            assert(dt > 0, "costFn must return a positive frame time")
            for _, f in ipairs(snapshotFrames()) do
                local fn = f.scripts.OnUpdate
                if fn and f.shown then fn(f, dt) end
            end
            t = t + dt
            n = n + 1
            tick(dt)
        end
        return n
    end
    -- Lets C_Timer.After callbacks come due without any frames being drawn.
    function env.advance(seconds) tick(seconds) end
    if not opts.noload then
        if _G.ForeverSettingsDB == nil and opts.defaults ~= false then _G.ForeverSettingsDB = { want = { groundEffectDensity = "64" } } end
        env.fire("ADDON_LOADED", "ForeverSettings")
    end
    return env
end

return H
