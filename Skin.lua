-- Skin.lua: the parts the addon's windows are made of. Windows, buttons, check boxes and scroll bars are the game's own templates,
-- painted by Theme.lua the way the player's UI paints its own. What has no template here (the page list, the slider, the dividers,
-- the round marks) is drawn in the theme's colours and follows them when they change.
-- Loaded after Theme.lua and before Settings.lua.
local addonName, ns = ...

local Theme = ns.Theme
local skin = {}
ns.skin = skin

-- A colour by name: one of the theme's roles and how strongly it shows, or a fixed colour whose meaning no theme changes.
-- Hover, pressed and selected are see-through, so they work on whatever ground the player's UI has.
local PALETTE = {
    divider = { "faint", 0.5 }, axis = { "faint" }, grid = { "faint", 0.4 },
    accent = { "accent" }, accentDim = { "accent", 0.5 }, selected = { "accent", 0.18 }, pressed = { "accent", 0.3 },
    text = { "text" }, hover = { "text", 0.08 }, dim = { "dim" }, textDisabled = { "faint" },
    clear = { { 0, 0, 0 }, 0 }, warning = { { 1, 0.6, 0.2 } }, danger = { { 0.88, 0.38, 0.38 } },
    -- Each profile has a colour of its own: its dot, its half of the switch in the title bar, its picks on the graph.
    profileOriginal = { { 0.706, 0.698, 0.663 } }, profileEveryday = { { 0.365, 0.792, 0.647 } },
    profileCrowded = { { 0.937, 0.624, 0.153 } }, profileMaximum = { { 0.941, 0.6, 0.482 } },
}

-- r, g, b, a of a colour, or nothing for a name there is none for. Ask each time: the theme can change it.
function skin.color(name)
    local c = PALETTE[name]
    if not c then return nil end
    local r, g, b = Theme.Color(c[1])
    return r, g, b, c[2] or 1
end

local painted = setmetatable({}, { __mode = "k" })      -- texture, line or disc -> { colour name, strength }

local function repaint(object, p)
    local r, g, b, a = skin.color(p[1])
    object:SetColorTexture(r, g, b, p[2] or a)
end

-- Colours a texture, a line or a disc by name, and again whenever the theme changes. `strength` (optional) replaces the colour's own.
function skin.paint(object, name, strength)
    local p = painted[object] or {}
    p[1], p[2] = name, strength
    painted[object] = p
    repaint(object, p)
end

Theme.OnChange(function()
    for object, p in pairs(painted) do
        repaint(object, p)
        -- EllesmereUI fades the textures a button has when it paints it; one made before the look was decided can be among them.
        if object.SetAlpha then object:SetAlpha(1) end
    end
end)

local function showIf(region, on)
    if on then region:Show() else region:Hide() end
end

local HEADER_HEIGHT = 36
local SIZES = { small = "small", normal = "body", large = "title" }

-- A line of text in a named colour, left-aligned; `width` (optional) is where it wraps.
function skin.text(parent, size, colorName, width)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    Theme.Text(fs, SIZES[size], PALETTE[colorName or "text"][1])
    fs:SetJustifyH("LEFT")
    if width then fs:SetWidth(width) end
    return fs
end

-- Gives a skin.text another named colour.
function skin.setColor(fs, name) Theme.Recolor(fs, PALETTE[name][1]) end

-- A round mark filling `frame`, a square of twice `radius`: four copies of one corner picture from the Media folder, flipped by
-- texture coordinates. `layer` and `kind` say which: "fill" is a disc, "ring" a one-pixel ring. There are pictures for a radius
-- of 4 and of 8. Paint it with skin.paint.
local MEDIA = "Interface/AddOns/" .. addonName .. "/Media/"
local FLIP = { TOPLEFT = { 0, 1, 0, 1 }, TOPRIGHT = { 1, 0, 0, 1 }, BOTTOMLEFT = { 0, 1, 1, 0 }, BOTTOMRIGHT = { 1, 0, 1, 0 } }

local function quarters(frame, layer, kind, radius)
    local set = { pictures = {} }
    for which, flip in pairs(FLIP) do
        local tex = frame:CreateTexture(nil, layer)
        tex:SetTexture(string.format("%s%s%d.tga", MEDIA, kind, radius))
        tex:SetTexCoord(flip[1], flip[2], flip[3], flip[4])
        tex:SetSize(radius, radius)
        tex:SetPoint(which, frame, which, 0, 0)
        set.pictures[#set.pictures + 1] = tex
    end
    function set:SetColorTexture(r, g, b, a)
        self._color = { r, g, b, a }
        for _, tex in ipairs(self.pictures) do tex:SetVertexColor(r, g, b, a) end
    end
    return set
end

-- A disc with a ring around it, drawn into `frame`. Returns { fill, edge }, to be painted.
function skin.disc(frame, radius)
    return { fill = quarters(frame, "BACKGROUND", "fill", radius), edge = quarters(frame, "BORDER", "ring", radius) }
end

-- A coloured dot, 8 pixels wide, used for the profile colours. dot:SetColorName(name) repaints it.
function skin.dot(parent, colorName)
    local dot = CreateFrame("Frame", nil, parent)
    dot:SetSize(8, 8)
    dot.fill = quarters(dot, "BACKGROUND", "fill", 4)
    function dot:SetColorName(name) skin.paint(self.fill, name) end
    dot:SetColorName(colorName or "dim")
    return dot
end

-- A one-pixel line in the divider colour, across the parent or, with `upright`, down it.
function skin.divider(parent, length, upright)
    local line = parent:CreateTexture(nil, "BORDER")
    skin.paint(line, "divider")
    Theme.Thin(line, upright and "SetWidth" or "SetHeight", 1)
    if length then line[upright and "SetHeight" or "SetWidth"](line, length) end
    return line
end

-- A selected button is washed in its colour, with a line of it along the bottom and its label in it. A selected button that is
-- switched off keeps the wash, so a read-only page still shows what the game has.
local WASH = 0.25
local function paintButton(b)
    local color = b.skinState.selected and b.markColor or nil
    local enabled = b:IsEnabled()
    if color then
        skin.paint(b.bg, color, WASH)
        skin.paint(b.bar, color)
    end
    showIf(b.bg, color)
    showIf(b.bar, color and enabled)
    local label = color or "text"
    if b.labelColor ~= label then
        b.labelColor = label
        local role = PALETTE[label][1]
        Theme.Label(b, "small", role, color and role or "accent", color and "dim" or "faint")
    end
end

-- The game's button with a small label on one line. b:SetSelected(on, colorName) marks it, in the accent or in a colour of its own.
function skin.button(parent, text, width, height)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, height or 24)
    b.skinState = { selected = false }
    b.label = b.Text
    b.label:SetWidth(width - 8)
    b.label:SetWordWrap(false)
    b:SetText(text)
    Theme.Add("button", b)
    b.bg = b:CreateTexture(nil, "BORDER")
    b.bg:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 1, 1)
    b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    Theme.Thin(b.bar, "SetHeight", 2)
    local setEnabled = b.SetEnabled
    function b:SetEnabled(on)
        setEnabled(self, on)
        paintButton(self)
    end
    function b:SetSelected(on, colorName)
        self.skinState.selected = on and true or false
        self.markColor = colorName or "accent"
        paintButton(self)
    end
    function b:SetLabel(label) self:SetText(label) end
    paintButton(b)
    return b
end

-- A row of the page list: no edge, its label at the left; the selected row is filled and has a two pixel accent bar; a disabled
-- row (a test running) shows its label in the disabled colour and does not light up.
local function paintRow(row)
    local state = row.skinState
    local fill, text
    if not row:IsEnabled() then
        fill, text = state.selected and "selected" or nil, "textDisabled"
    elseif state.pressed then
        fill, text = "pressed", "text"
    elseif state.selected then
        fill, text = "selected", "accent"
    else
        fill, text = state.hover and "hover" or nil, "text"
    end
    if fill then skin.paint(row.bg, fill) end
    showIf(row.bg, fill)
    showIf(row.bar, state.selected)
    skin.setColor(row.label, text)
end

function skin.navItem(parent, text, width, height)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(width, height)
    row.navItem = true
    row.skinState = { hover = false, pressed = false, selected = false }
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bar = row:CreateTexture(nil, "ARTWORK")
    skin.paint(row.bar, "accent")
    Theme.Thin(row.bar, "SetWidth", 2)
    row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    local label = skin.text(row, "normal", "text", width - 20)
    label:SetPoint("LEFT", row, "LEFT", 14, 0)
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)
    row.label = label
    row:SetFontString(label)
    row:SetText(text)
    local function set(key, on)
        return function(self)
            self.skinState[key] = on
            paintRow(self)
        end
    end
    row:SetScript("OnEnter", set("hover", true))
    row:SetScript("OnLeave", set("hover", false))
    row:SetScript("OnMouseDown", set("pressed", true))
    row:SetScript("OnMouseUp", set("pressed", false))
    function row:SetSelected(on)
        self.skinState.selected = on and true or false
        paintRow(self)
    end
    local setEnabled = row.SetEnabled
    function row:SetEnabled(on)
        setEnabled(self, on)
        paintRow(self)
    end
    function row:SetLabel(text2) self:SetText(text2) end
    paintRow(row)
    return row
end

-- The Everyday | Crowded rocker of a window's header: two buttons side by side. rocker:SetLit(side, colorName) marks "left",
-- "right" or neither (nil) in a colour; rocker:SetEnabled(on) enables both halves.
function skin.rocker(parent, leftText, rightText, width, height)
    local rocker = CreateFrame("Frame", nil, parent)
    rocker:SetSize(width, height)
    rocker.left = skin.button(rocker, leftText, width / 2, height)
    rocker.left:SetPoint("LEFT", rocker, "LEFT", 0, 0)
    rocker.right = skin.button(rocker, rightText, width / 2, height)
    rocker.right:SetPoint("RIGHT", rocker, "RIGHT", 0, 0)
    function rocker:SetLit(side, colorName)
        self.lit = side
        self.left:SetSelected(side == "left", colorName)
        self.right:SetSelected(side == "right", colorName)
    end
    function rocker:SetEnabled(on)
        self.left:SetEnabled(on)
        self.right:SetEnabled(on)
    end
    return rocker
end

-- The game's check box. Its picture has a margin of its own, so it is drawn larger than the 16 pixels the pages plan for:
-- place it with box:PlaceAt(parent, x, y), where those 16 pixels go.
local CHECK_SIZE, CHECK_MARGIN = 22, 3
function skin.check(parent)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetSize(CHECK_SIZE, CHECK_SIZE)
    Theme.Add("checkbox", box)
    function box:PlaceAt(relative, x, y)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", relative, "TOPLEFT", x - CHECK_MARGIN, CHECK_MARGIN - y)
    end
    return box
end

-- A horizontal slider: a thin track and a flat 10 by 16 thumb.
function skin.slider(parent, name, width, min, max, step)
    local slider = CreateFrame("Slider", name, parent)
    slider:SetSize(width, 16)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(min, max)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    local track = slider:CreateTexture(nil, "BACKGROUND")
    skin.paint(track, "axis")
    Theme.Thin(track, "SetHeight", 2)
    track:SetPoint("LEFT", slider, "LEFT", 0, 0)
    track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    skin.paint(thumb, "accent")
    thumb:SetSize(10, 16)
    slider:SetThumbTexture(thumb)
    return slider
end

-- A scroll area filling `parent`, with the game's slim scroll bar (`.bar`) at its right, which hides itself while everything
-- fits. The mouse wheel moves SCROLL_STEP pixels. Give it a child with SetScrollChild.
local SCROLL_STEP = 40
function skin.scroll(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, -10)
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -22, 10)
    scroll:EnableMouseWheel(true)
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    bar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -7, -10)
    bar:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -7, 10)
    bar:SetHideIfUnscrollable(true)
    ScrollUtil.InitScrollFrameWithScrollBar(scroll, bar)
    scroll:SetPanExtent(SCROLL_STEP)
    scroll.bar = bar
    Theme.Add("scrollbar", bar)
    return scroll
end

-- The game's tooltip, empty and placed at `owner`, or nil when the client does not let an addon touch it.
function skin.tooltip(owner, anchor)
    if not GameTooltip or GameTooltip:IsForbidden() then return nil end
    GameTooltip:SetOwner(owner, anchor)
    return GameTooltip
end

function skin.hideTooltip()
    if GameTooltip and not GameTooltip:IsForbidden() then GameTooltip:Hide() end
end

-- A window: the game's frame with no portrait, a header (the addon's icon, title, version, close button) that drags it, and
-- `.page`, the area under the header. Escape closes it. Hidden until shown.
function skin.window(name, width, height, title)
    local f = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(f)
    ButtonFrameTemplate_HideButtonBar(f)
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)

    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_HEIGHT - 1)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() f:StartMoving() end)
    header:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    f.header = header
    f.icon = header:CreateTexture(nil, "ARTWORK")
    f.icon:SetTexture(MEDIA .. "icon.tga")
    f.icon:SetSize(20, 20)
    f.icon:SetPoint("LEFT", header, "LEFT", 12, 0)
    f.titleText = f.TitleContainer.TitleText
    f.titleText:ClearAllPoints()
    f.titleText:SetPoint("LEFT", f.icon, "RIGHT", 8, 0)
    f.titleText:SetText(title or "")
    Theme.Text(f.titleText, "title", "accent")
    f.versionText = skin.text(header, "small", "dim")
    f.versionText:SetPoint("BOTTOMLEFT", f.titleText, "BOTTOMRIGHT", 8, 1)

    f.close = f.CloseButton
    f.close:ClearAllPoints()
    f.close:SetPoint("RIGHT", header, "RIGHT", -5, 0)
    f.close:SetScript("OnClick", function() f:Hide() end)   -- the template's own goes through the game's panel manager

    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -HEADER_HEIGHT)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    f.page = CreateFrame("Frame", nil, f)
    f.page:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -(HEADER_HEIGHT + 1))
    f.page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    Theme.Add("window", f)
    Theme.Add("inset", f.Inset)

    local listed = false
    for _, listedName in ipairs(UISpecialFrames) do
        if listedName == name then listed = true end
    end
    if not listed and name then tinsert(UISpecialFrames, name) end
    f:HookScript("OnShow", Theme.FitLines)
    f:Hide()
    return f
end
