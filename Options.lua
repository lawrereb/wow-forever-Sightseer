local addonName, ns = ...

-- The settings window. Per character: variety and a mode for every dungeon, with where to pick
-- up flagged dungeons' quests. Account-wide: Skyborne pack and minimap button.
local Options = {}
ns.Options = Options

local page, category
local varietySlider
local routeText, routeScroll, packCheck, toastCheck, minimapCheck
local dungeonRows = {}

-- The page's controls by name, for the offline smoke test. Filled in when the page is built;
-- controls.dungeons maps each dungeon id to its dropdown.
Options.controls = { dungeons = {} }
local refreshing = false   -- re-initialising sliders fires their change callback; ignore it then

local COLUMN_WIDTH = 300
local DUNGEON_MODES = { { nil, "Off" }, { "once", "Once" }, { "farm", "Farm" } }

local function settings()
    return ns.Game.CharDB().settings
end

local function header(parent, text, anchor, y)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
    label:SetText(text)
    return label
end

local function slider(parent, anchor, label, minValue, maxValue, steps, format, onChange)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10)
    title:SetText(label)
    local control = CreateFrame("Frame", nil, parent, "MinimalSliderWithSteppersTemplate")
    control:SetWidth(200)
    control:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    control.minValue, control.maxValue, control.steps = minValue, maxValue, steps
    control.formatters = { [MinimalSliderWithSteppersMixin.Label.Right] = format }
    control:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        if not refreshing then onChange(value) end
    end, control)
    return control, title
end

local function button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Flagged dungeons' quests you can still get: giver, place and level, so they're picked up in time.
local function renderRoute()
    local catalog = ns.Game.Catalog()
    local lines = {}
    local flagged = {}
    for id in pairs(settings().dungeons or {}) do
        if catalog.dungeons[id] then flagged[#flagged + 1] = id end
    end
    table.sort(flagged, function(a, b) return catalog.dungeons[a].level < catalog.dungeons[b].level end)
    if #flagged == 0 then
        lines[1] = "|cff999999Flag a dungeon Once or Farm to see where its quests are given out.|r"
    end
    for _, dungeonId in ipairs(flagged) do
        local info = catalog.dungeons[dungeonId]
        lines[#lines + 1] = string.format("|cffffd200%s quests|r |cff999999(%s, mobs %d-%d)|r", info.name,
            settings().dungeons[dungeonId], info.low, info.high)
        local quests = ns.Game.DungeonQuests(dungeonId)
        for _, q in ipairs(quests) do lines[#lines + 1] = "  " .. ns.Game.PickupText(q.id) end
        if #quests == 0 then lines[#lines + 1] = "  |cff999999none left for you|r" end
        lines[#lines + 1] = " "
    end
    routeText:SetText(table.concat(lines, "\n"))
    routeScroll:GetScrollChild():SetHeight(routeText:GetStringHeight() + 10)
end

local function buildDungeonRows(parent)
    local catalog = ns.Game.Catalog()
    if not catalog or #dungeonRows > 0 then return end
    local ids = {}
    for id in pairs(catalog.dungeons) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b)
        local da, db = catalog.dungeons[a], catalog.dungeons[b]
        if da.level ~= db.level then return da.level < db.level end
        return da.name < db.name
    end)
    for i, id in ipairs(ids) do
        local info = catalog.dungeons[id]
        local row = CreateFrame("Frame", nil, parent)
        row:SetSize(COLUMN_WIDTH - 30, 26)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * 26)
        local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        name:SetPoint("LEFT")
        name:SetWidth(COLUMN_WIDTH - 150)
        name:SetJustifyH("LEFT")
        name:SetText(string.format("%s |cff999999%d-%d%s|r", info.name, info.low, info.high,
            info.hasQuests and "" or ", no quests"))
        local dropdown = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
        dropdown:SetWidth(100)
        dropdown:SetPoint("RIGHT")
        dropdown:SetupMenu(function(_, rootDescription)
            for _, choice in ipairs(DUNGEON_MODES) do
                local mode, text = choice[1], choice[2]
                rootDescription:CreateRadio(text,
                    function() return settings().dungeons[id] == mode end,
                    function()
                        ns.Game.SetDungeonMode(id, mode)
                        print("|cff7fbfffSightseer|r: " .. ns.Game.DescribeDungeon(id))
                    end)
            end
        end)
        dungeonRows[#dungeonRows + 1] = { row = row, dropdown = dropdown }
        Options.controls.dungeons[id] = dropdown
    end
    parent:SetHeight(#ids * 26 + 10)
end

-- Sightseer's settings live in their own window, not inside Blizzard's settings panel: that
-- panel is protected, and addon code running inside it (opening it, or our dropdown menus) can
-- leave it unable to save key bindings when it closes ("blocked action").
local function build()
    page = CreateFrame("Frame", "SightseerOptionsFrame", UIParent, "BasicFrameTemplateWithInset")
    page:SetSize(COLUMN_WIDTH * 2 + 90, 560)
    page:SetPoint("CENTER")
    page:SetMovable(true)
    page:EnableMouse(true)
    page:RegisterForDrag("LeftButton")
    page:SetScript("OnDragStart", page.StartMoving)
    page:SetScript("OnDragStop", page.StopMovingOrSizing)
    page:SetClampedToScreen(true)
    page.TitleText:SetText("Sightseer settings")
    tinsert(UISpecialFrames, "SightseerOptionsFrame")
    page:Hide()

    local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -32)
    title:SetText("Sightseer")
    local who = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    who:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    page.who = who

    -- Left column: picking, checkboxes, dungeons.
    local routeHeader = header(page, "Where to next?", who, -14)
    varietySlider = slider(page, routeHeader, "Variety (0 = best zone, 1 = wander)", 0, 1, 20,
        function(v) return string.format("%.2f", v) end,
        function(v)
            settings().variety = math.floor(v * 20 + 0.5) / 20
        end)

    packCheck = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    packCheck:SetPoint("TOPLEFT", varietySlider, "BOTTOMLEFT", -4, -8)
    packCheck.Text:SetText("Skyborne Heroic Pack owned (all characters)")
    packCheck:SetScript("OnClick", function(self)
        ns.Game.SetSkybornePack(self:GetChecked())
    end)

    toastCheck = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    toastCheck:SetPoint("TOPLEFT", packCheck, "BOTTOMLEFT", 0, 2)
    toastCheck.Text:SetText("Pop-up when it's time to move on")
    toastCheck:SetScript("OnClick", function(self)
        settings().toast = self:GetChecked()
    end)

    local previewButton = button(page, "Preview", 70, function() ns.Toast.Preview() end)
    previewButton:SetPoint("LEFT", toastCheck.Text, "RIGHT", 8, 0)
    Options.controls.toastPreview = previewButton

    minimapCheck = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    minimapCheck:SetPoint("TOPLEFT", toastCheck, "BOTTOMLEFT", 0, 2)
    minimapCheck.Text:SetText("Minimap button (all characters)")
    minimapCheck:SetScript("OnClick", function(self)
        ns.Minimap.SetShown(self:GetChecked())
    end)

    local dungeonHeader = header(page, "Dungeons", minimapCheck, -12)
    local dungeonScroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    dungeonScroll:SetPoint("TOPLEFT", dungeonHeader, "BOTTOMLEFT", 0, -6)
    dungeonScroll:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 16, 16)
    dungeonScroll:SetWidth(COLUMN_WIDTH)
    local dungeonList = CreateFrame("Frame", nil, dungeonScroll)
    dungeonList:SetSize(COLUMN_WIDTH - 30, 10)
    dungeonScroll:SetScrollChild(dungeonList)
    page.dungeonList = dungeonList

    -- Right column: where flagged dungeons' quests are given out.
    local routeTitle = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    routeTitle:SetPoint("TOPLEFT", page, "TOPLEFT", COLUMN_WIDTH + 50, -66)
    routeTitle:SetText("Dungeon quests")
    routeScroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    routeScroll:SetPoint("TOPLEFT", routeTitle, "BOTTOMLEFT", 0, -6)
    routeScroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -30, 16)
    local routeChild = CreateFrame("Frame", nil, routeScroll)
    routeChild:SetSize(COLUMN_WIDTH, 10)
    routeScroll:SetScrollChild(routeChild)
    routeText = routeChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    routeText:SetPoint("TOPLEFT")
    routeText:SetWidth(COLUMN_WIDTH)
    routeText:SetJustifyH("LEFT")
    routeText:SetJustifyV("TOP")

    local c = Options.controls
    c.page, c.variety, c.route = page, varietySlider, routeText
    c.skybornePack, c.toast, c.minimap = packCheck, toastCheck, minimapCheck

    page:SetScript("OnShow", function() Options.Refresh() end)
end

-- Brings every control in line with the saved settings.
function Options.Refresh()
    if not page or not page:IsShown() then return end
    local game = ns.Game
    if not game.Catalog() then return end
    local s = settings()
    refreshing = true
    page.who:SetText("Settings for " .. game.CharKey() .. ". Each character keeps its own.")
    varietySlider:Init(s.variety or ns.Tour.defaults.variety, varietySlider.minValue,
        varietySlider.maxValue, varietySlider.steps, varietySlider.formatters)
    refreshing = false
    -- Skyborne characters own the pack by definition; others can say whether the account does.
    packCheck:SetChecked(game.SkybornePack())
    packCheck:SetEnabled(not game.IsSkyborne())
    toastCheck:SetChecked(s.toast ~= false)
    minimapCheck:SetChecked(ns.Minimap.IsShown())
    buildDungeonRows(page.dungeonList)
    for _, row in ipairs(dungeonRows) do row.dropdown:GenerateMenu() end
    renderRoute()
end

function Options.Open()
    if not page then build() end
    if page:IsShown() then page:Hide() else page:Show() end
end

-- Blizzard's AddOns list gets a plain page that only says where the settings are: no controls
-- and no code of ours runs inside the protected panel.
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    if not ns.LibQuestieDB then return end
    build()
    local info = CreateFrame("Frame")
    local heading = info:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 16, -16)
    heading:SetText("Sightseer")
    local text = info:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -10)
    text:SetWidth(520)
    text:SetJustifyH("LEFT")
    text:SetText("Sightseer's settings have their own window. Close this panel, then type /sights options or right-click the minimap button.")
    category = Settings.RegisterCanvasLayoutCategory(info, "Sightseer")
    Settings.RegisterAddOnCategory(category)
    Options.controls.infoPage = info
end)
