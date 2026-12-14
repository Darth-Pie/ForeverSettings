-- Tests for Theme.lua and Skin.lua, the parts the addon's windows are made of and the look they take, driven through the shared
-- harness. What the real client draws is checked only in the game.
local H = assert(load(HARNESS_SRC, "=harness"))()
local test = H.test

local function boot(host)
    local e = H.boot({ graphicsShadowQuality = "2" }, { fresh = true, host = host })
    return e, e.ns.skin, e.ns.Theme
end
local function near(a, b) return a ~= nil and math.abs(a - b) < 0.002 end
local function colorIs(color, hex, alpha)
    if type(color) ~= "table" then return false end
    for i = 1, 3 do
        if not near(color[i], tonumber(hex:sub(i * 2 - 1, i * 2), 16) / 255) then return false end
    end
    return near(color[4] or 1, alpha or 1)
end
local function rgbIs(color, r, g, b) return type(color) == "table" and near(color[1], r) and near(color[2], g) and near(color[3], b) end
local function shownFill(b) return b.bg.shown and b.bg._color or nil end
-- How often the player's UI was asked to paint `object` by the call `name`.
local function asked(host, name, object)
    local n = 0
    for _, c in ipairs(host.calls) do
        if c[1] == name and c[2] == object then n = n + 1 end
    end
    return n
end
-- One of everything, for the tests that ask who painted it.
local function oneOfEach(skin)
    local w = skin.window("SkinTestWindow", 400, 300, "Title")
    return { window = w, button = skin.button(w.page, "Save", 100, 24), check = skin.check(w.page), scroll = skin.scroll(w.page),
        text = skin.text(w.page, "normal", "text"), line = skin.divider(w.page), row = skin.navItem(w.page, "Home", 149, 28) }
end

-- The addon's own look, and the colours no theme changes.
local OWN = { dim = { "9dac9f" }, text = { "e8e9da" }, accent = { "ddc07a" }, textDisabled = { "6b786e" }, divider = { "6b786e", 0.5 },
    warning = { "ff9933" }, danger = { "e06161" }, profileOriginal = { "b4b2a9" }, profileEveryday = { "5dcaa5" },
    profileCrowded = { "ef9f27" }, profileMaximum = { "f0997b" } }

test("SK-1 with no other UI the colours are the addon's own, and an unknown name answers nothing", function()
    local e, skin, theme = boot()
    e.login()
    local bad = {}
    for name, want in pairs(OWN) do
        if not colorIs({ skin.color(name) }, want[1], want[2]) then bad[#bad + 1] = name end
    end
    return #bad == 0 and skin.color("nosuchcolour") == nil and theme.Provider() == "own", table.concat(bad, ",")
end)

test("SK-2 a window has its size, a header with title and close button, a page under it, and Escape closes it, listed once", function()
    local _, skin = boot()
    local f = skin.window("SkinTestWindow", 780, 560, "ForeverSettings")
    local hidden = f.shown == false
    skin.window("SkinTestWindow", 780, 560, "ForeverSettings")
    local listed = 0
    for _, name in ipairs(UISpecialFrames) do if name == "SkinTestWindow" then listed = listed + 1 end end
    f:Show()
    f.close:Click()
    return hidden and f.name == "SkinTestWindow" and f._width == 780 and f._height == 560 and f.header ~= nil and f.page ~= nil
        and f.titleText._text == "ForeverSettings" and colorIs(f.titleText._textColor, "ddc07a") and f.shown == false and listed == 1, tostring(listed)
end)

test("SK-3 a window's header shows the gauge icon at 20 pixels at its left, with the title to its right and the version after the title", function()
    local _, skin = boot()
    local f = skin.window("SkinTestWindow", 780, 560, "ForeverSettings")
    local icon = f.icon
    local ip, tp, vp = icon._point, f.titleText._point, f.versionText._point
    return icon._texture == "Interface/AddOns/ForeverSettings/Media/icon.tga" and icon._width == 20 and icon._height == 20
        and ip[1] == "LEFT" and ip[2] == f.header and ip[4] == 12 and tp[1] == "LEFT" and tp[2] == icon and tp[3] == "RIGHT" and tp[4] == 8
        and vp[2] == f.titleText and vp[3] == "BOTTOMRIGHT", tostring(icon._texture)
end)

test("SK-4 a button keeps its label on one line at its width; selected it is washed in its colour with a line under it and the label in it", function()
    local _, skin = boot()
    local b = skin.button(UIParent, "Save as Everyday", 126, 28)
    local label = b._width == 126 and b._height == 28 and b.label._text == "Save as Everyday" and b.label._width == 118
        and b.label._wordWrap == false
    local plain = shownFill(b) == nil and b.bar.shown == false and colorIs(H.labelColor(b), "e8e9da")
    b:SetSelected(true)
    local accent = colorIs(shownFill(b), "ddc07a", 0.25) and b.bar.shown and colorIs(b.bar._color, "ddc07a") and colorIs(H.labelColor(b), "ddc07a")
        and b.bar._height == 2 and b.skinState.selected == true
    b:SetSelected(true, "profileCrowded")
    local own = colorIs(shownFill(b), "ef9f27", 0.25) and colorIs(b.bar._color, "ef9f27") and colorIs(H.labelColor(b), "ef9f27")
    b:SetSelected(false)
    b:SetLabel("Close")
    local back = shownFill(b) == nil and b.bar.shown == false and colorIs(H.labelColor(b), "e8e9da") and b.label._text == "Close"
        and b.skinState.selected == false
    return label and plain and accent and own and back, tostring(label) .. tostring(plain) .. tostring(accent) .. tostring(own) .. tostring(back)
end)

-- A read-only page greys its controls but still shows what the game has.
test("SK-5 a disabled button's label is greyed; a disabled selected one keeps its wash, without the line", function()
    local _, skin = boot()
    local b = skin.button(UIParent, "2", 50, 22)
    b:SetEnabled(false)
    local plain = shownFill(b) == nil and colorIs(H.labelColor(b), "6b786e") and b:IsEnabled() == false
    b:SetSelected(true)
    local held = colorIs(shownFill(b), "ddc07a", 0.25) and b.bar.shown == false and colorIs(H.labelColor(b), "9dac9f")
    b:SetEnabled(true)
    local back = b.bar.shown and colorIs(H.labelColor(b), "ddc07a")
    return plain and held and back, tostring(plain) .. tostring(held) .. tostring(back)
end)

test("SK-6 a page list row is flat: its label sits at the left, a selected row has a fill and an accent bar, hover and pressed show by colour", function()
    local _, skin = boot()
    local row = skin.navItem(UIParent, "Light and shadows", 149, 28)
    local label = row.label
    local left = label._point[1] == "LEFT" and label._point[4] == 14 and label._justifyH == "LEFT" and label._justifyV == "MIDDLE"
        and label._wordWrap == false and row._width == 149 and row._height == 28 and row._text == "Light and shadows" and row.navItem == true
    local normal = shownFill(row) == nil and colorIs(label._textColor, "e8e9da") and row.bar.shown == false
    row.scripts.OnEnter(row)
    local hover = colorIs(shownFill(row), "e8e9da", 0.08)
    row.scripts.OnMouseDown(row)
    local pressed = colorIs(shownFill(row), "ddc07a", 0.3)
    row.scripts.OnMouseUp(row)
    row.scripts.OnLeave(row)
    row:SetSelected(true)
    local selected = colorIs(shownFill(row), "ddc07a", 0.18) and row.bar.shown and colorIs(row.bar._color, "ddc07a") and row.bar._width == 2
        and colorIs(label._textColor, "ddc07a")
    row:SetSelected(false)
    local cleared = shownFill(row) == nil and row.bar.shown == false
    return left and normal and hover and pressed and selected and cleared,
        tostring(left) .. tostring(normal) .. tostring(hover) .. tostring(pressed) .. tostring(selected) .. tostring(cleared)
end)

-- A page row that cannot be used (a test running) has to look it.
test("SK-7 a disabled page row shows its label in the disabled colour and does not light up on hover; enabled again it looks as before", function()
    local _, skin = boot()
    local row = skin.navItem(UIParent, "Home", 150, 28)
    row:SetEnabled(false)
    local dim = colorIs(row.label._textColor, "6b786e")
    row.scripts.OnEnter(row)
    local noHover = shownFill(row) == nil
    row.scripts.OnLeave(row)
    row:SetEnabled(true)
    local back = colorIs(row.label._textColor, "e8e9da")
    row.scripts.OnEnter(row)
    return dim and noHover and back and colorIs(shownFill(row), "e8e9da", 0.08), tostring(dim) .. tostring(noHover) .. tostring(back)
end)

test("SK-8 a check box placed at a spot has its box there, its picture's margin outside it", function()
    local _, skin = boot()
    local box = skin.check(UIParent)
    box:PlaceAt(UIParent, 100, 40)
    local p = box._point
    box:SetChecked(true)
    return box.kind == "CheckButton" and box._width == 22 and box._height == 22 and p[1] == "TOPLEFT" and p[4] == 97 and p[5] == -37
        and box:GetChecked() == true, tostring(p[4]) .. " " .. tostring(p[5])
end)

test("SK-9 a slider keeps its range and step, on a thin track with a 10 by 16 thumb", function()
    local _, skin = boot()
    local slider = skin.slider(UIParent, "SkinTestSlider", 360, 50, 200, 5)
    local track, thumb
    for _, tex in ipairs(slider.textures) do
        if colorIs(tex._color, "6b786e") then track = tex end
        if colorIs(tex._color, "ddc07a") then thumb = tex end
    end
    return slider.kind == "Slider" and slider.name == "SkinTestSlider" and slider._width == 360 and slider._min == 50 and slider._max == 200
        and slider._step == 5 and track ~= nil and track._height == 2 and thumb ~= nil and thumb._width == 10 and thumb._height == 16,
        tostring(track) .. tostring(thumb)
end)

-- The round marks: four corner pictures from the addon's Media folder, tinted by SetVertexColor.
local COORDS = { TOPLEFT = "0,1,0,1", TOPRIGHT = "1,0,0,1", BOTTOMLEFT = "0,1,1,0", BOTTOMRIGHT = "1,0,1,0" }
local function cornersAre(frame, layer, file, radius)
    local n = 0
    for _, tex in ipairs(frame.textures) do
        if tex.layer == layer then
            n = n + 1
            local which = tex._point[1]
            if tex._texture ~= "Interface/AddOns/ForeverSettings/Media/" .. file or tex._width ~= radius or tex._height ~= radius
                or tex._point[3] ~= which or tex._point[4] ~= 0 or tex._point[5] ~= 0
                or table.concat(tex._texCoord, ",") ~= COORDS[which] then return false end
        end
    end
    return n == 4
end

test("SK-10 a disc is four fill corners under four ring corners, each flipped to its own corner; a dot is an 8 pixel one that can be recoloured", function()
    local _, skin = boot()
    local f = CreateFrame("Frame", nil, UIParent)
    local disc = skin.disc(f, 8)
    skin.paint(disc.fill, "accent")
    skin.paint(disc.edge, "dim")
    local drawn = cornersAre(f, "BACKGROUND", "fill8.tga", 8) and cornersAre(f, "BORDER", "ring8.tga", 8)
    for _, tex in ipairs(f.textures) do drawn = drawn and colorIs(tex._vertex, tex.layer == "BORDER" and "9dac9f" or "ddc07a") end
    local dot = skin.dot(UIParent, "profileCrowded")
    local made = dot._width == 8 and dot._height == 8 and cornersAre(dot, "BACKGROUND", "fill4.tga", 4) and #dot.textures == 4
        and colorIs(dot.textures[1]._vertex, "ef9f27")
    dot:SetColorName("profileMaximum")
    for _, tex in ipairs(dot.textures) do made = made and colorIs(tex._vertex, "f0997b") end
    return drawn and made, tostring(drawn) .. tostring(made)
end)

test("SK-11 a line of text is left-aligned in its colour and wraps at its width; it can take another colour", function()
    local _, skin = boot()
    local fs = skin.text(UIParent, "small", "dim", 120)
    local first = fs._width == 120 and fs._justifyH == "LEFT" and colorIs(fs._textColor, "9dac9f")
    skin.setColor(fs, "warning")
    return first and colorIs(fs._textColor, "ff9933"), tostring(first)
end)

test("SK-12 a rocker is two halves side by side; the lit half takes its colour, the other none; disabled, both names are greyed", function()
    local _, skin = boot()
    local r = skin.rocker(UIParent, "Everyday", "Crowded", 160, 22)
    local halves = r._width == 160 and r._height == 22 and r.left._width == 80 and r.right._width == 80 and r.left._point[1] == "LEFT"
        and r.right._point[1] == "RIGHT" and r.left.label._text == "Everyday" and r.right.label._text == "Crowded"
    r:SetLit("left", "profileEveryday")
    local left = r.lit == "left" and colorIs(shownFill(r.left), "5dcaa5", 0.25) and shownFill(r.right) == nil
    r:SetLit("right", "profileCrowded")
    local right = r.lit == "right" and colorIs(shownFill(r.right), "ef9f27", 0.25) and shownFill(r.left) == nil
    r:SetEnabled(false)
    local off = r.left.enabled == false and r.right.enabled == false and colorIs(H.labelColor(r.left), "6b786e")
        and colorIs(H.labelColor(r.right), "9dac9f") and r.right.bar.shown == false
    r:SetEnabled(true)
    r:SetLit(nil)
    local none = r.lit == nil and shownFill(r.left) == nil and shownFill(r.right) == nil and r.left.enabled == true
    return halves and left and right and off and none,
        tostring(halves) .. tostring(left) .. tostring(right) .. tostring(off) .. tostring(none)
end)

test("SK-13 a scroll area moves 40 pixels a wheel step within its range; its bar hides while everything fits", function()
    local _, skin = boot()
    local s = skin.scroll(UIParent)
    local bar = s.bar
    s._height = 200
    local function at(v) return math.abs(s:GetVerticalScroll() - v) < 1e-6 end
    local function wheel(delta, times) for _ = 1, times or 1 do s.scripts.OnMouseWheel(s, delta) end end
    s.scripts.OnScrollRangeChanged(s, 0, 300)
    local ranged = bar:IsShown()
    wheel(-1)
    local down = at(40)
    wheel(-1, 10)
    local bottom = at(300)
    wheel(1)
    local up = at(260)
    wheel(1, 10)
    local top = at(0)
    s.scripts.OnScrollRangeChanged(s, 0, 0)
    return s.kind == "ScrollFrame" and ranged and down and bottom and up and top and not bar:IsShown(),
        tostring(ranged) .. tostring(down) .. tostring(bottom) .. tostring(up) .. tostring(top)
end)

test("SK-14 the tooltip is empty and placed at its owner; one the game has locked is never touched", function()
    local _, skin = boot()
    GameTooltip.lines = { "old" }
    local tip = skin.tooltip(UIParent, "ANCHOR_TOP")
    local open = tip == GameTooltip and tip.owner == UIParent and #tip.lines == 0
    tip:Show()
    skin.hideTooltip()
    local closed = tip.shown == false
    GameTooltip.forbidden = true
    skin.hideTooltip()
    return open and closed and skin.tooltip(UIParent, "ANCHOR_TOP") == nil, tostring(open) .. tostring(closed)
end)

-- The player's UI.
test("TH-1 under EllesmereUI it paints every part once, and the colours and the font are its own", function()
    local e, skin, theme = boot("ellesmere")
    e.login()
    local made = oneOfEach(skin)
    local host = e.host
    local painted = asked(host, "Shell", made.window) == 1 and asked(host, "CloseButton", made.window.close) == 1
        and asked(host, "Inset", made.window.Inset) == 1 and asked(host, "Button", made.button) == 1
        and asked(host, "Checkbox", made.check) == 1 and asked(host, "ScrollBar", made.scroll.bar) == 1
    local colours = rgbIs({ skin.color("accent") }, 0, 0.8, 0.6) and rgbIs({ skin.color("text") }, 1, 1, 1)
        and colorIs({ skin.color("profileEveryday") }, "5dcaa5")
    local roman = made.text._fontObject.members.roman
    return theme.Provider() == "ellesmere" and painted and colours and roman.file == "eui.ttf" and made.text._fontObject.members.korean.file == "game-korean"
        and #ERRORS == 0, tostring(painted) .. tostring(colours) .. " " .. tostring(roman.file) .. table.concat(ERRORS, " ")
end)

test("TH-2 under ElvUI it paints every part once, and the colours and the font are its own", function()
    local e, skin, theme = boot("elvui")
    e.login()
    local made = oneOfEach(skin)
    local host = e.host
    local painted = asked(host, "HandlePortraitFrame", made.window) == 1 and asked(host, "HandleCloseButton", made.window.close) == 1
        and asked(host, "HandleButton", made.button) == 1 and asked(host, "HandleCheckBox", made.check) == 1
        and asked(host, "HandleTrimScrollBar", made.scroll.bar) == 1
    return theme.Provider() == "elvui" and painted and rgbIs({ skin.color("accent") }, 0.1, 0.5, 0.8)
        and made.text._fontObject.members.roman.file == "elv.ttf" and #ERRORS == 0, tostring(painted) .. table.concat(ERRORS, " ")
end)

test("TH-3 a new accent and font reach what is already on screen: text, selected button, page row, dot, line and slider", function()
    local e, skin = boot("ellesmere")
    e.login()
    local made = oneOfEach(skin)
    local accent = skin.text(UIParent, "normal", "accent")
    local recoloured = skin.text(UIParent, "normal", "text")
    skin.setColor(recoloured, "danger")
    local dot = skin.dot(UIParent, "accent")
    local profile = skin.dot(UIParent, "profileCrowded")
    made.button:SetSelected(true)
    made.row:SetSelected(true)
    e.host.accent, e.host.font = { 0.9, 0.1, 0.2 }, "new.ttf"
    e.host.changed()
    local function new(c) return rgbIs(c, 0.9, 0.1, 0.2) end
    return new(accent._textColor) and accent._fontObject.members.roman.file == "new.ttf" and new(shownFill(made.button)) and new(made.button.bar._color)
        and new(H.labelColor(made.button)) and new(made.row.bar._color) and new(made.row.label._textColor) and new(dot.textures[1]._vertex)
        and colorIs(profile.textures[1]._vertex, "ef9f27") and colorIs(recoloured._textColor, "e06161") and #ERRORS == 0,
        table.concat(ERRORS, " ")
end)

-- The decision waits a frame after PLAYER_LOGIN, and another addon may open a window before that.
test("TH-4 a window made before the look is decided is painted once it is", function()
    local e, skin = boot("ellesmere")
    local made = oneOfEach(skin)
    local before = #e.host.calls == 0
    e.login()
    return before and asked(e.host, "Shell", made.window) == 1 and asked(e.host, "Button", made.button) == 1
        and rgbIs(made.window.titleText._textColor, 0, 0.8, 0.6) and made.text._fontObject.members.roman.file == "eui.ttf", tostring(before)
end)

test("TH-5 an error in the player's UI is reported and the rest of the window is still painted", function()
    local e, skin = boot("elvui")
    local E = e.host.E
    local S = E:GetModule("Skins")
    S.HandleButton = function() error("boom") end
    S.HandleCheckBox = nil
    e.login()
    local made = oneOfEach(skin)
    return #ERRORS == 1 and ERRORS[1]:find("boom", 1, true) ~= nil and asked(e.host, "HandlePortraitFrame", made.window) == 1
        and asked(e.host, "HandleTrimScrollBar", made.scroll.bar) == 1, #ERRORS .. " " .. tostring(ERRORS[1])
end)

test("TH-7 when the player's UI raises over a colour, the font or signing up for changes, our own stand in and the window is painted", function()
    local e, skin = boot("ellesmere")
    local S = e.host.S
    for _, name in ipairs({ "GetAccentColor", "GetPanelColor", "GetFont", "OnLooksChanged" }) do
        S[name] = function() error("boom " .. name) end
    end
    local early = skin.window("ForeverSettingsTestEarly", "A window", 400, 300)
    e.login()
    local made = oneOfEach(skin)
    skin.color("accent")
    return asked(e.host, "Shell", early) == 1 and asked(e.host, "Shell", made.window) == 1 and colorIs({ skin.color("accent") }, "ddc07a")
        and made.text._fontObject.members.roman.file ~= "eui.ttf" and #ERRORS >= 3 and #ERRORS <= 4, #ERRORS .. " " .. table.concat(ERRORS, " ")
end)

test("TH-8 the mark of the level in use shows under EllesmereUI, which fades the textures a button has when it paints it", function()
    local shows = {}
    for i, early in ipairs({ false, true }) do
        local e, skin = boot("ellesmere")
        if not early then e.login() end
        local b = skin.button(UIParent, "High", 80, 24)
        b:SetSelected(true)
        if early then e.login() end
        shows[i] = b.bg.shown and b.bar.shown and (b.bg._alpha or 1) == 1 and (b.bar._alpha or 1) == 1
    end
    return shows[1] and shows[2], tostring(shows[1]) .. " " .. tostring(shows[2])
end)

test("TH-9 text keeps its side through a change, and a divider can be seen on ElvUI's dark ground", function()
    local e, skin = boot("ellesmere")
    e.login()
    local fs = skin.text(UIParent, "normal", "text")
    e.host.changed()
    local left = fs._justifyH == "LEFT"
    local e2, skin2 = boot("elvui")
    e2.login()
    local r, g, b = skin2.color("divider")
    return left and r + g + b > 1, tostring(left) .. " " .. r + g + b
end)

-- At this scale a unit is 1.2 pixels: a line one unit thick covers one pixel in some places and two in others.
local UNEVEN = 0.64

test("TL-1 the lines of the windows' parts are a whole number of pixels thick, whatever a unit is", function()
    local _, skin, theme = boot()
    UIParent:SetScale(UNEVEN)
    local slider = skin.slider(UIParent, nil, 100, 0, 1, 1)
    local px = {
        H.pixels(UIParent, skin.divider(UIParent)._height), H.pixels(UIParent, skin.divider(UIParent, nil, true)._width),
        H.pixels(UIParent, skin.button(UIParent, "High", 80, 24).bar._height) / 2,
        H.pixels(UIParent, skin.navItem(UIParent, "Home", 149, 28).bar._width) / 2,
        H.pixels(UIParent, slider.textures[1]._height) / 2,
    }
    for i, line in ipairs(theme.Outline(CreateFrame("Frame", nil, UIParent))) do
        px[#px + 1] = H.pixels(UIParent, i <= 2 and line._height or line._width)
    end
    local ok = #px == 9
    for _, n in ipairs(px) do ok = ok and near(n, 1) end
    return ok, table.concat(px, " ")
end)

test("TL-2 a divider takes its length along the way it runs", function()
    local _, skin = boot()
    local across, down = skin.divider(UIParent, 50), skin.divider(UIParent, 50, true)
    return across._width == 50 and down._height == 50, tostring(across._width) .. " " .. tostring(down._height)
end)

test("TL-3 a thin line never vanishes on a small scale", function()
    local _, skin = boot()
    UIParent:SetScale(0.2)
    local px = H.pixels(UIParent, skin.divider(UIParent)._height)
    return near(px, 1), tostring(px)
end)

test("TL-4 a window fits its lines again when it opens after the player changed the scale", function()
    local _, skin = boot()
    local w = skin.window("SkinTestWindow", 400, 300, "Title")
    local line = skin.divider(w.page)
    w:Show()
    w:Hide()
    UIParent:SetScale(UNEVEN)
    w:Show()
    local px = H.pixels(w.page, line._height)
    return near(px, 1), tostring(px)
end)

test("TH-6 with the addon's own look chosen, the player's UI is asked nothing", function()
    local e, skin, theme = boot("ellesmere")
    ForeverSettingsDB.ui = { theme = "own" }
    e.login()
    oneOfEach(skin)
    return theme.Provider() == "own" and #e.host.calls == 0 and colorIs({ skin.color("accent") }, "ddc07a"), tostring(theme.Provider())
end)

return H.results()
