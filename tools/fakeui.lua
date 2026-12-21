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
    SetPoint = function() end,
    ClearAllPoints = function() end,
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
    SetAllPoints = function() end,
    SetAlpha = function() end,
    GetWidth = function(self) return state[self].width or 100 end,
    GetCenter = function() return 500, 400 end,
}

-- SimpleTextureBaseAPI (textures are regions).
local Texture = inherit(Region, {
    SetTexture = function(self, path) state[self].texture = path end,
    SetColorTexture = function(self, r, g, b, a) state[self].color = { r, g, b, a } end,
    SetTexCoord = function() end,
})

-- SimpleFontStringAPI.
local FontString = inherit(Region, {
    SetText = function(self, text) state[self].text = text end,
    SetJustifyH = function() end,
    SetJustifyV = function() end,
    GetStringHeight = function(self)
        local _, lines = (state[self].text or ""):gsub("\n", "")
        return (lines + 1) * 12
    end,
})

-- SimpleFrameAPI.
local Frame = inherit(Region, {
    CreateFontString = function(self) return newFrame("FontString") end,
    CreateTexture = function(self) return newFrame("Texture") end,
    SetFrameStrata = function() end,
    SetFrameLevel = function() end,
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

-- SimpleCheckboxAPI (a CheckButton is a Button). A click toggles the check before OnClick runs.
local CheckButton = inherit(Button, {
    SetChecked = function(self, checked) state[self].checked = checked and true or false end,
    GetChecked = function(self) return state[self].checked or false end,
})

-- SimpleScrollFrameAPI.
local ScrollFrame = inherit(Frame, {
    SetScrollChild = function(self, child) state[self].scrollChild = child end,
    GetScrollChild = function(self) return state[self].scrollChild end,
})

-- Blizzard_Menu/DropdownButton.lua, DropdownButtonMixin. GenerateMenu re-runs the generator, as
-- the real one does to refresh the shown selection; the radios it made are kept for inspection.
local function runGenerator(self)
    local radios = {}
    local root = {
        CreateRadio = function(_, text, isSelected, setSelected, data)
            radios[#radios + 1] = { text = text, isSelected = isSelected, setSelected = setSelected, data = data }
        end,
    }
    state[self].generator(self, root)
    state[self].radios = radios
end
local DropdownButton = inherit(Button, {
    SetupMenu = function(self, generator)
        state[self].generator = generator
        runGenerator(self)
    end,
    GenerateMenu = function(self) runGenerator(self) end,
})

local WIDGETS = {
    Frame = Frame,
    Button = Button,
    ScrollFrame = ScrollFrame,
    DropdownButton = DropdownButton,
    CheckButton = CheckButton,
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
    BasicFrameTemplateWithInset = { children = { TitleText = "FontString" } },   -- BaseBasicFrameTemplate
    UIPanelButtonTemplate = {},
    UICheckButtonTemplate = { children = { Text = "FontString" } },   -- CheckButtonTemplates.xml
    UIPanelScrollFrameTemplate = {},
    WowStyle1DropdownTemplate = {},
    MinimalSliderWithSteppersTemplate = { methods = MinimalSlider },
}

local all = {}

function newFrame(widgetType, template)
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
        scripts = {}, events = {}, callbacks = {} }
    for key, childType in pairs(extra.children or {}) do frame[key] = newFrame(childType) end
    all[#all + 1] = frame
    return frame
end

function FakeUI.CreateFrame(widgetType, name, parent, template)
    local frame = newFrame(widgetType, template)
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
    if s.widgetType == "CheckButton" then s.checked = not s.checked end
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
    UISpecialFrames = {}
    tinsert = table.insert
    MinimalSliderWithSteppersMixin = {
        Label = { Left = 1, Right = 2, Top = 3, Min = 4, Max = 5 },   -- EnumUtil.MakeEnum order
        Event = { OnValueChanged = "OnValueChanged", OnInteractStart = "OnInteractStart",
            OnInteractEnd = "OnInteractEnd" },
    }
    local categories = {}
    Settings = {
        RegisterCanvasLayoutCategory = function(frame, name)
            local category = { frame = frame, name = name, id = #categories + 1 }
            function category:GetID() return self.id end
            categories[category.id] = category
            return category, {}
        end,
        RegisterAddOnCategory = function(category) category.registered = true end,
        -- Takes the numeric id, like the real one; shows the page and calls its OnRefresh.
        OpenToCategory = function(id)
            assert(type(id) == "number", "OpenToCategory takes the category's numeric id")
            local category = assert(categories[id], "no category with id " .. id)
            assert(category.registered, "category opened before RegisterAddOnCategory")
            state[category.frame].shown = true
            if category.frame.OnRefresh then category.frame:OnRefresh() end
            FakeUI.opened = category
        end,
    }
    FakeUI.categories = categories
end

return FakeUI
