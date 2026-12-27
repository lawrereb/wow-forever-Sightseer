-- Strict stand-ins for the WoW frames the addon uses, for the offline smoke test.
--
-- Each widget type has only the methods listed here, and each was checked against the Forever
-- UI source: widget methods in Blizzard_APIDocumentationGenerated/Simple*APIDocumentation.lua,
-- template methods in the template's mixin. Calling any other method fails the way the game
-- does ("attempt to call method 'X' (a nil value)"), so a typo or a method Forever lacks is
-- caught offline. Reading an unset field gives nil, as in the game.
--
-- When the addon needs a new method, check it exists in Forever first, then add it here.

local FakeUI = {}

-- Atlases the addon draws, each checked against AtlasInfo.lua in Ketho's Forever dump.
FakeUI.atlases = {}
for _, atlas in ipairs({ "checkbox-minimal", "checkmark-minimal", "QuestNormal", "QuestTurnin", "Dungeon",
    "FlightMaster", "Waypoint-MapPin-Tracked", "common-icon-checkmark", "common-icon-redx",
    "common-button-list-plus", "common-button-list-minus" }) do
    FakeUI.atlases[atlas] = true
end

local state = setmetatable({}, { __mode = "k" })   -- frame -> its fake internal state

local function inherit(base, extra)
    local t = {}
    for k, v in pairs(base or {}) do t[k] = v end
    for k, v in pairs(extra) do t[k] = v end
    return t
end

local newFrame   -- forward declaration

-- SimpleScriptRegionAPI and SimpleScriptRegionResizingAPI: shared by frames and font strings.
local Region = {
    SetPoint = function(self, ...)
        local points = state[self].points
        points[#points + 1] = { ... }
    end,
    ClearAllPoints = function(self) state[self].points = {} end,
    GetPoint = function() return "CENTER", nil, "CENTER", 12, 34 end,
    SetShown = function(self, shown) if shown then self:Show() else self:Hide() end end,
    SetSize = function(self, w, h) state[self].width, state[self].height = w, h end,
    SetWidth = function(self, w) state[self].width = w end,
    SetHeight = function(self, h) state[self].height = h end,
    -- OnShow/OnHide fire when visibility changes, as in the game.
    Show = function(self)
        local s = state[self]
        if s.shown then return end
        s.shown = true
        if s.scripts.OnShow then s.scripts.OnShow(self) end
    end,
    Hide = function(self)
        local s = state[self]
        if not s.shown then return end
        s.shown = false
        if s.scripts.OnHide then s.scripts.OnHide(self) end
    end,
    IsShown = function(self) return state[self].shown end,
    SetScript = function(self, name, fn) state[self].scripts[name] = fn end,
    EnableMouse = function() end,
    SetAllPoints = function(self, target) state[self].points = { { "ALL", target } } end,
    SetAlpha = function() end,
    GetWidth = function(self) return state[self].width or 100 end,
    GetCenter = function() return 500, 400 end,
}

-- SimpleTextureBaseAPI (textures are regions).
local Texture = inherit(Region, {
    SetTexture = function(self, path) state[self].texture = path end,
    SetColorTexture = function(self, r, g, b, a) state[self].color = { r, g, b, a } end,
    SetTexCoord = function() end,
    SetAtlas = function(self, atlas)
        assert(FakeUI.atlases[atlas], "no atlas " .. tostring(atlas) .. "; check it and add it")
        state[self].atlas = atlas
    end,
    SetGradient = function(self, _, low, high) state[self].gradient = { low, high } end,
})

-- SimpleFontStringAPI.
local FontString = inherit(Region, {
    SetText = function(self, text) state[self].text = text end,
    SetJustifyH = function() end,
    SetJustifyV = function() end,
    GetText = function(self) return state[self].text end,
    SetTextColor = function(self, r, g, b) state[self].color = { r, g, b } end,
    SetFontObject = function(self, font)
        assert(font, "SetFontObject needs a font")
        state[self].font = font
    end,
    SetShadowColor = function() end,
    SetShadowOffset = function() end,
    SetSpacing = function() end,
    SetWordWrap = function() end,
    -- Rough: 6 pixels a letter, wrapped at the set width.
    GetStringHeight = function(self)
        local lines = 0
        for line in ((state[self].text or "") .. "\n"):gmatch("(.-)\n") do
            lines = lines + math.max(1, math.ceil(#line * 6 / (state[self].width or 10000)))
        end
        return lines * 13
    end,
})

-- SimpleFrameAPI.
local Frame = inherit(Region, {
    CreateFontString = function(self, _, _, font) return newFrame("FontString", nil, self, font) end,
    CreateTexture = function(self, _, layer, _, sublevel)
        local texture = newFrame("Texture", nil, self)
        state[texture].layer = layer
        return texture
    end,
    SetFrameStrata = function(self, strata) state[self].strata = strata end,
    SetFrameLevel = function() end,
    GetFrameLevel = function() return 1 end,
    SetToplevel = function(self, on) state[self].toplevel = on end,
    Raise = function(self) state[self].raised = true end,
    SetClipsChildren = function(self, clips) state[self].clips = clips end,
    SetDontSavePosition = function() end,
    GetEffectiveScale = function() return 1 end,
    RegisterEvent = function(self, event) state[self].events[event] = true end,
    UnregisterEvent = function(self, event) state[self].events[event] = nil end,
    RegisterForDrag = function() end,
    SetMovable = function() end,
    SetClampedToScreen = function() end,
    StartMoving = function() end,
    StopMovingOrSizing = function() end,
})

-- SimpleButtonAPI.
local Button = inherit(Frame, {
    SetText = function(self, text) state[self].text = text end,
    SetEnabled = function(self, enabled) state[self].enabled = enabled and true or false end,
    RegisterForClicks = function() end,
    SetHighlightTexture = function() end,
})

-- SimpleScrollFrameAPI.
local ScrollFrame = inherit(Frame, {
    SetScrollChild = function(self, child) state[self].scrollChild = child end,
    GetScrollChild = function(self) return state[self].scrollChild end,
})

-- Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua, ScrollBarMixin.
local EventFrame = inherit(Frame, { SetHideIfUnscrollable = function() end })

local WIDGETS = {
    EventFrame = EventFrame,
    Frame = Frame,
    Button = Button,
    ScrollFrame = ScrollFrame,
    FontString = FontString,
    Texture = Texture,
}

-- Blizzard_SharedXML/Shared/Slider/MinimalSlider.lua, MinimalSliderWithSteppersMixin, plus
-- RegisterCallback from CallbackRegistryMixin. Init on an already-built slider fires
-- OnValueChanged when the value changes, as the real one does through the handler set by the
-- previous Init.
local function fire(self, event, ...)
    for _, handler in ipairs(state[self].callbacks[event] or {}) do handler.func(handler.owner, ...) end
end
local MinimalSlider = {
    Init = function(self, value, minValue, maxValue, steps, formatters)
        local s = state[self]
        assert(type(value) == "number", "slider Init needs a number value")
        assert(minValue < maxValue and steps > 0, "slider Init needs a range and steps")
        local changed = s.initialized and s.value ~= value
        s.value, s.min, s.max, s.steps, s.formatters, s.initialized = value, minValue, maxValue, steps, formatters, true
        if changed then fire(self, "OnValueChanged", value) end
    end,
    SetEnabled = function(self, enabled) state[self].enabled = enabled and true or false end,
    RegisterCallback = function(self, event, func, owner)
        local list = state[self].callbacks[event] or {}
        list[#list + 1] = { func = func, owner = owner }
        state[self].callbacks[event] = list
    end,
}

-- What each template adds. An unknown template fails, so a new one has to be checked and added.
local TEMPLATES = {
    ScrollFrameTemplate = { children = { ScrollBar = "EventFrame" } },   -- ScrollFrame_OnLoad
    MinimalSliderWithSteppersTemplate = { methods = MinimalSlider },
}

local all = {}

function newFrame(widgetType, template, parent, font)
    local methods = WIDGETS[widgetType]
    if not methods then error("fake UI has no widget type " .. tostring(widgetType), 3) end
    local extra = {}
    if template then
        local spec = TEMPLATES[template]
        if not spec then error("fake UI has no template " .. template .. "; check it and add it", 3) end
        extra = spec
    end
    if extra.methods then methods = inherit(methods, extra.methods) end
    local frame = setmetatable({}, { __index = methods })
    state[frame] = { widgetType = widgetType, template = template, shown = true, enabled = true,
        scripts = {}, events = {}, callbacks = {}, points = {}, parent = parent, font = font, children = {} }
    if parent then table.insert(state[parent].children, frame) end
    for key, childType in pairs(extra.children or {}) do frame[key] = newFrame(childType, nil, frame) end
    all[#all + 1] = frame
    return frame
end

function FakeUI.CreateFrame(widgetType, name, parent, template)
    local frame = newFrame(widgetType, template, parent)
    if name then _G[name] = frame end
    return frame
end

-- The fake internal state of a frame: text, shown, enabled, scripts, events, radios, value...
function FakeUI.State(frame)
    return assert(state[frame], "not a fake frame")
end

-- Fires an event at every frame registered for it, as the game would.
function FakeUI.FireEvent(event, ...)
    for _, frame in ipairs(all) do
        local s = state[frame]
        if s.events[event] and s.scripts.OnEvent then s.scripts.OnEvent(frame, event, ...) end
    end
end

-- Moves a slider the way a player would: the value changes and OnValueChanged fires.
function FakeUI.MoveSlider(slider, value)
    local s = state[slider]
    assert(s.initialized, "slider moved before Init")
    assert(value >= s.min and value <= s.max, "slider moved outside its range")
    s.value = value
    fire(slider, "OnValueChanged", value)
end

function FakeUI.Click(button)
    local s = state[button]
    assert(s.enabled, "clicked a disabled button")
    assert(s.scripts.OnClick, "button has no OnClick")
    s.scripts.OnClick(button, "LeftButton")
end

-- Installs the globals the addon touches.
function FakeUI.Install()
    CreateFrame = FakeUI.CreateFrame
    UIParent = newFrame("Frame")
    Minimap = newFrame("Frame")
    GetCursorPosition = function() return 600, 400 end
    PlaySound = function(kit) FakeUI.lastSound = kit end
    SOUNDKIT = { IG_QUEST_LIST_COMPLETE = 618 }
    local tooltipLines = {}
    GameTooltip = {
        SetOwner = function() tooltipLines = {} end,
        SetText = function(_, text) tooltipLines[1] = text end,
        AddLine = function(_, text) tooltipLines[#tooltipLines + 1] = text end,
        Show = function() FakeUI.tooltip = tooltipLines end,
        Hide = function() end,
    }
    CreateColor = function(r, g, b, a) return { r, g, b, a } end
    GameFontNormal, GameFontHighlight = "GameFontNormal", "GameFontHighlight"
    UISpecialFrames = {}
    tinsert = table.insert
    MinimalSliderWithSteppersMixin = {
        Label = { Left = 1, Right = 2, Top = 3, Min = 4, Max = 5 },   -- EnumUtil.MakeEnum order
        Event = { OnValueChanged = "OnValueChanged", OnInteractStart = "OnInteractStart",
            OnInteractEnd = "OnInteractEnd" },
    }
end

return FakeUI
