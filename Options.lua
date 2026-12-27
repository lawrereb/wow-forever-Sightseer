local addonName, ns = ...

-- The settings view of the Sightseer window. Per character: variety, the pop-up and a mode for
-- every dungeon, which opens to show where its quests are given out. Account-wide: Skyborne
-- pack and minimap button. Nothing is registered with Blizzard's settings panel: that panel is
-- protected, and addon frames inside it can leave it unable to save key bindings.
local Options = {}
ns.Options = Options

local Style = ns.Style
local color = Style.color

local ROW = 30
local MODE_WIDTH = 156
local DUNGEON_MODES = { { nil, "Off" }, { "once", "Once" }, { "farm", "Farm" } }

local list, listWidth
local who, varietySlider, packCheck, toastCheck, minimapCheck
local dungeonTop
local dungeonRows = {}
local refreshing = false   -- re-initialising the slider fires its change callback; ignore it then

-- The controls by name, for the offline smoke test. controls.dungeons maps each dungeon id to
-- its row: row.modes.buttons are Off, Once, Farm; row.name opens row.quests.
Options.controls = { dungeons = {} }

local function settings()
    return ns.Game.CharDB().settings
end

local function heading(text, y)
    local label = Style.Text(list, "GameFontNormal", color.accent)
    label:SetPoint("TOPLEFT", 0, -y)
    label:SetText(text)
    local line = Style.Fill(list, "BACKGROUND", color.line)
    line:SetPoint("TOPLEFT", 0, -y - 18)
    line:SetSize(listWidth, 1)
    return y + 28
end

local function buildSlider(y)
    local label = Style.Text(list, "GameFontHighlight")
    label:SetPoint("TOPLEFT", 0, -y - 4)
    label:SetText("Variety")
    local low = Style.Text(list, "GameFontHighlightSmall", color.muted)
    low:SetPoint("TOPLEFT", 90, -y - 5)
    low:SetText("best fit")
    varietySlider = CreateFrame("Frame", nil, list, "MinimalSliderWithSteppersTemplate")
    varietySlider:SetSize(210, 24)
    varietySlider:SetPoint("TOPLEFT", 140, -y)
    local high = Style.Text(list, "GameFontHighlightSmall", color.muted)
    high:SetPoint("LEFT", varietySlider, "RIGHT", 6, 0)
    high:SetText("wander")
    varietySlider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        if not refreshing then settings().variety = math.floor(value * 20 + 0.5) / 20 end
    end, varietySlider)
    return y + 34
end

local function buildDungeonRow(id, info)
    local row = CreateFrame("Frame", nil, list)
    row:SetSize(listWidth, ROW)
    row.name = CreateFrame("Button", nil, row)
    row.name:SetSize(listWidth - MODE_WIDTH - 8, 24)
    row.name:SetPoint("TOPLEFT")
    row.arrow = row.name:CreateTexture(nil, "ARTWORK")
    row.arrow:SetPoint("LEFT")
    local label = Style.Text(row.name, "GameFontHighlight")
    label:SetPoint("LEFT", 18, 0)
    label:SetWidth(listWidth - MODE_WIDTH - 76)
    label:SetWordWrap(false)
    label:SetText(info.name)
    local range = Style.Text(row.name, "GameFontHighlightSmall", color.muted)
    range:SetPoint("RIGHT")
    range:SetText(info.low .. "-" .. info.high)
    row.quests = Style.Text(row, "GameFontHighlightSmall", color.muted)
    row.quests:SetPoint("TOPLEFT", 18, -ROW + 2)
    row.quests:SetWidth(listWidth - 24)
    row.quests:SetSpacing(3)
    row.modes = Style.Segments(row, DUNGEON_MODES, MODE_WIDTH, 22, function(mode)
        ns.Game.SetDungeonMode(id, mode)
        ns.Game.Say(ns.Game.DescribeDungeon(id))
    end)
    row.modes:SetPoint("TOPRIGHT", 0, -1)
    row.name:SetScript("OnEnter", function() label:SetTextColor(unpack(color.accent)) end)
    row.name:SetScript("OnLeave", function() label:SetTextColor(unpack(color.text)) end)
    row.name:SetScript("OnClick", function()
        row.open = not row.open
        Options.Refresh()
    end)
    row.id = id
    return row
end

local function buildDungeonRows()
    local dungeons, ids = ns.Game.Catalog().dungeons, {}
    for id in pairs(dungeons) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b)
        if dungeons[a].level ~= dungeons[b].level then return dungeons[a].level < dungeons[b].level end
        return dungeons[a].name < dungeons[b].name
    end)
    for i, id in ipairs(ids) do
        dungeonRows[i] = buildDungeonRow(id, dungeons[id])
        Options.controls.dungeons[id] = dungeonRows[i]
    end
end

-- Stacks the rows, with the opened ones' quests (giver, place, level) underneath.
local function layoutDungeons()
    local y = dungeonTop
    for _, row in ipairs(dungeonRows) do
        row.modes:SetValue(settings().dungeons[row.id])
        row.arrow:SetAtlas(row.open and "common-button-list-minus" or "common-button-list-plus")
        row.arrow:SetSize(11, row.open and 3 or 11)
        local height = ROW
        if row.open then
            local lines = {}
            for _, q in ipairs(ns.Game.DungeonQuests(row.id)) do lines[#lines + 1] = ns.Game.PickupText(q.id) end
            row.quests:SetText(#lines > 0 and table.concat(lines, "\n") or "No quests left for you.")
            height = ROW + row.quests:GetStringHeight() + 8
        end
        row.quests:SetShown(row.open or false)
        row:SetHeight(height)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        y = y + height
    end
    list:SetHeight(y)
end

-- Fills the window's settings view; called once by the window.
function Options.Build(view, width, pad)
    listWidth = width - 20
    local scroll
    scroll, list = Style.Scroll(view, listWidth)
    scroll:SetPoint("TOPLEFT", pad, -pad)
    scroll:SetPoint("BOTTOMRIGHT", -(pad + 20), pad)

    who = Style.Text(list, "GameFontHighlightSmall", color.muted)
    who:SetPoint("TOPLEFT")

    local y = buildSlider(heading("Picking a zone", 24))
    toastCheck = Style.Check(list, "Tell me when it's time to move on", 290, function(on)
        settings().toast = on
    end)
    toastCheck:SetPoint("TOPLEFT", 0, -y)
    local preview = Style.Button(list, "Preview", 70, 22, false, function() ns.Toast.Preview() end)
    preview:SetPoint("TOPRIGHT", 0, -y - 1)

    y = heading("All characters", y + 40)
    minimapCheck = Style.Check(list, "Minimap button", 290, function(on) ns.Minimap.SetShown(on) end)
    minimapCheck:SetPoint("TOPLEFT", 0, -y)
    packCheck = Style.Check(list, "I own the Skyborne Heroic Pack", 290, function(on) ns.Game.SetSkybornePack(on) end)
    packCheck:SetPoint("TOPLEFT", 0, -y - 28)

    y = heading("Dungeons", y + 68)
    local help = Style.Text(list, "GameFontHighlightSmall", color.muted)
    help:SetPoint("TOPLEFT", 0, -y)
    help:SetWidth(listWidth)
    help:SetText("Once: a single run at its level. Farm: keep running it until it's grey. Click a name to see where its quests start.")
    dungeonTop = y + 36

    local c = Options.controls
    c.who, c.variety, c.toast, c.toastPreview = who, varietySlider, toastCheck, preview
    c.minimap, c.skybornePack = minimapCheck, packCheck
end

-- Brings every control in line with the saved settings.
function Options.Refresh()
    if not ns.Panel.IsShowing("settings") then return end
    local game = ns.Game
    if not game.Catalog() then
        who:SetText("QuestieDB isn't loaded, so there's nothing to set up.")
        return
    end
    local s = settings()
    who:SetText("For " .. game.CharKey() .. ". Each character keeps its own.")
    refreshing = true
    varietySlider:Init(s.variety or ns.Tour.defaults.variety, 0, 1, 20, {})
    refreshing = false
    -- Skyborne characters own the pack by definition; others can say whether the account does.
    packCheck:SetOn(game.SkybornePack())
    packCheck:SetUsable(not game.IsSkyborne())
    toastCheck:SetOn(s.toast ~= false)
    minimapCheck:SetOn(ns.Minimap.IsShown())
    if #dungeonRows == 0 then buildDungeonRows() end
    layoutDungeons()
end

function Options.Open()
    ns.Panel.Toggle("settings")
end
