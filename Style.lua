local addonName, ns = ...

-- The look shared by the window and the pop-up, coloured by the character's faction. Nothing here uses Blizzard's window, close button or dropdown
-- templates: in gamepad mode those run Blizzard's focus code from addon code, which later gets
-- Blizzard's own protected calls blocked in Sightseer's name.
local Style = {}
ns.Style = Style

Style.ICON = "Interface\\AddOns\\Sightseer\\media\\icon.png"   -- PNGs need the extension

local PALETTES = {
    -- Night blue and brass, after the passport icon.
    Alliance = {
        window = { 0.035, 0.05, 0.095, 0.97 },
        header = { 0.06, 0.085, 0.155, 1 },
        card = { 0.075, 0.1, 0.175, 1 },
        cardHover = { 0.12, 0.16, 0.26, 1 },
        line = { 0.2, 0.25, 0.37, 1 },
        accent = { 0.945, 0.76, 0.294, 1 },
        accentHover = { 1, 0.86, 0.47, 1 },
        ink = { 0.07, 0.08, 0.13 },
        text = { 0.93, 0.92, 0.88 },
        muted = { 0.6, 0.65, 0.75 },
    },
    -- Maroon and burnished copper-gold.
    Horde = {
        window = { 0.17, 0.035, 0.05, 0.97 },
        header = { 0.27, 0.055, 0.075, 1 },
        card = { 0.27, 0.075, 0.09, 1 },
        cardHover = { 0.38, 0.12, 0.13, 1 },
        line = { 0.5, 0.2, 0.19, 1 },
        accent = { 0.93, 0.64, 0.33, 1 },
        accentHover = { 1, 0.76, 0.47, 1 },
        ink = { 0.13, 0.04, 0.04 },
        text = { 0.95, 0.91, 0.86 },
        muted = { 0.82, 0.68, 0.64 },
    },
}

-- The colours in use. Filled in place at login, before any window is built, so files can keep
-- a reference to it.
Style.color = {}
function Style.UseFaction(faction)
    for name, value in pairs(PALETTES[faction] or PALETTES.Alliance) do Style.color[name] = value end
end
Style.UseFaction()

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function() Style.UseFaction((UnitFactionGroup("player"))) end)

local color = Style.color

function Style.Fill(parent, layer, fill, sublevel)
    local texture = parent:CreateTexture(nil, layer, nil, sublevel or 0)
    texture:SetColorTexture(unpack(fill))
    return texture
end

-- A one-pixel outline just inside the frame's edge.
function Style.Outline(frame, fill)
    local edges = {}
    for i, points in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = Style.Fill(frame, "BORDER", fill)
        edge:SetPoint(points[1])
        edge:SetPoint(points[2])
        if i <= 2 then edge:SetHeight(1) else edge:SetWidth(1) end
        edges[i] = edge
    end
    return edges
end

function Style.Text(parent, font, fill)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetTextColor(unpack(fill or color.text))
    text:SetJustifyH("LEFT")
    return text
end

-- A flat button. `primary` is the accent-coloured one; there is one per view.
function Style.Button(parent, label, width, height, primary, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    local rest, hover = primary and color.accent or color.card, primary and color.accentHover or color.cardHover
    local back = Style.Fill(button, "BACKGROUND", rest)
    back:SetAllPoints()
    if not primary then Style.Outline(button, color.line) end
    button.Label = Style.Text(button, primary and "GameFontNormal" or "GameFontHighlightSmall", primary and color.ink or color.text)
    if primary then button.Label:SetShadowColor(0, 0, 0, 0) end
    button.Label:SetPoint("CENTER")
    button.Label:SetText(label)
    button:SetScript("OnEnter", function() back:SetColorTexture(unpack(hover)) end)
    button:SetScript("OnLeave", function() back:SetColorTexture(unpack(rest)) end)
    button:SetScript("OnClick", onClick)
    return button
end

-- A labelled tick box; the label is part of the click area. onChange(on) runs on clicks only.
function Style.Check(parent, label, width, onChange)
    local check = CreateFrame("Button", nil, parent)
    check:SetSize(width, 24)
    local box = check:CreateTexture(nil, "ARTWORK")
    box:SetAtlas("checkbox-minimal")
    box:SetSize(20, 20)
    box:SetPoint("LEFT")
    local tick = check:CreateTexture(nil, "OVERLAY")
    tick:SetAtlas("checkmark-minimal")
    tick:SetAllPoints(box)
    check.Label = Style.Text(check, "GameFontHighlight")
    check.Label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    check.Label:SetText(label)
    function check:SetOn(on)
        self.on = on and true or false
        tick:SetShown(self.on)
    end
    function check:SetUsable(usable)
        self:SetEnabled(usable)
        self:SetAlpha(usable and 1 or 0.5)
    end
    check:SetScript("OnEnter", function(self) self.Label:SetTextColor(unpack(color.accent)) end)
    check:SetScript("OnLeave", function(self) self.Label:SetTextColor(unpack(color.text)) end)
    check:SetScript("OnClick", function(self)
        self:SetOn(not self.on)
        onChange(self.on)
    end)
    check:SetOn(false)
    return check
end

-- Side-by-side choices with one lit. choices = { { value, label }, ... }; value may be nil.
function Style.Segments(parent, choices, width, height, onPick)
    local group = CreateFrame("Frame", nil, parent)
    group:SetSize(width, height)
    group.buttons = {}
    local each = width / #choices
    for i, choice in ipairs(choices) do
        local button = CreateFrame("Button", nil, group)
        button:SetSize(each - 1, height)
        button:SetPoint("LEFT", (i - 1) * each, 0)
        button.Back = Style.Fill(button, "BACKGROUND", color.card)
        button.Back:SetAllPoints()
        button.Label = Style.Text(button, "GameFontHighlightSmall")
        button.Label:SetPoint("CENTER")
        button.Label:SetText(choice[2])
        button:SetScript("OnEnter", function(self)
            if not self.lit then self.Back:SetColorTexture(unpack(color.cardHover)) end
        end)
        button:SetScript("OnLeave", function(self)
            if not self.lit then self.Back:SetColorTexture(unpack(color.card)) end
        end)
        button:SetScript("OnClick", function()
            group:SetValue(choice[1])
            onPick(choice[1])
        end)
        group.buttons[i] = button
    end
    function group:SetValue(value)
        for i, choice in ipairs(choices) do
            local button = self.buttons[i]
            button.lit = choice[1] == value
            -- An unset "off" stays quiet, so the flags that are set stand out.
            local fill = button.lit and (value == nil and color.line or color.accent) or color.card
            button.Back:SetColorTexture(unpack(fill))
            button.Label:SetTextColor(unpack(button.lit and value ~= nil and color.ink or button.lit and color.text or color.muted))
        end
    end
    return group
end

-- A scroll area with Blizzard's slim scroll bar in the 20 pixels to its right.
function Style.Scroll(parent, width)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width, 10)
    scroll:SetScrollChild(child)
    return scroll, child
end
