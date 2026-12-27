local addonName, ns = ...

-- The Sightseer window. One frame with two views that swap in place: the journey (the pick on
-- its zone map, how to get in, and what's left where you stand) and the settings.
local Panel = {}
ns.Panel = Panel

local Style = ns.Style
local color = Style.color

local WIDTH, HEIGHT = 480, 600
local HEADER, PAD = 42, 14
local INNER = WIDTH - PAD * 2
local LIST_WIDTH = INNER - 20      -- leaves room for the scroll bar
local HERO_HEIGHT = 196
local MAX_HERE = 12

local frame, hero, list
local currentView

-- The window's parts by name, for the offline smoke test. Filled in when the window is built.
Panel.controls = {}

local function questName(id)
    return ns.LibQuestieDB.Quest.name(id) or ("quest " .. id)
end

local function plural(n, word)
    return n .. " " .. word .. (n == 1 and "" or "s")
end

-- The banner ------------------------------------------------------------------------------

local function buildHero(parent)
    hero = CreateFrame("Frame", nil, parent)
    hero:SetSize(INNER, HERO_HEIGHT)
    hero:SetPoint("TOPLEFT", PAD, -PAD)
    hero:SetClipsChildren(true)
    Style.Fill(hero, "BACKGROUND", color.card):SetAllPoints()

    -- Map tiles sit in a child frame so the banner clips them.
    hero.map = CreateFrame("Frame", nil, hero)
    hero.map:SetPoint("TOPLEFT")
    hero.map:SetSize(INNER, HERO_HEIGHT)
    hero.tiles = {}

    local over = CreateFrame("Frame", nil, hero)
    over:SetAllPoints()
    over:SetFrameLevel(hero.map:GetFrameLevel() + 2)
    local shade = over:CreateTexture(nil, "BACKGROUND")
    shade:SetPoint("BOTTOMLEFT")
    shade:SetPoint("BOTTOMRIGHT")
    shade:SetHeight(120)
    shade:SetColorTexture(1, 1, 1, 1)
    local r, g, b = unpack(color.window)
    shade:SetGradient("VERTICAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0))
    Style.Outline(over, color.line)

    hero.pin = over:CreateTexture(nil, "ARTWORK")
    hero.pin:SetAtlas("Waypoint-MapPin-Tracked")
    hero.pin:SetSize(30, 30)

    hero.detail = Style.Text(over, "GameFontHighlight")
    hero.detail:SetPoint("BOTTOMLEFT", 14, 12)
    hero.detail:SetWidth(INNER - 28)
    hero.name = Style.Text(over, "Fancy24Font", { 1, 1, 1 })
    hero.name:SetPoint("BOTTOMLEFT", hero.detail, "TOPLEFT", 0, 5)
    hero.name:SetWidth(INNER - 28)
    hero.name:SetShadowColor(0, 0, 0, 0.9)
    hero.name:SetShadowOffset(1, -1)
    hero.eyebrow = Style.Text(over, "GameFontNormalSmall", color.accent)
    hero.eyebrow:SetPoint("BOTTOMLEFT", hero.name, "TOPLEFT", 0, 5)
end

-- Fills the banner with a zone's map, as wide as the banner and scrolled to show the pin.
-- x, y are map percentages, or nil for no pin.
local function showMap(zone, x, y)
    for _, tile in ipairs(hero.tiles) do tile:Hide() end
    hero.pin:Hide()
    local map = zone and ns.Game.MapForZone(zone)
    local layers = map and C_Map.GetMapArtLayers(map)
    local files = map and C_Map.GetMapArtLayerTextures(map, 1)
    local layer = layers and layers[1]
    if not layer or not files or layer.layerWidth <= 0 then return end

    local scale = INNER / layer.layerWidth
    local full = layer.layerHeight * scale
    local wanted = (y or 45) / 100 * full - HERO_HEIGHT * 0.32
    local top = math.max(0, math.min(wanted, full - HERO_HEIGHT))
    local columns = math.ceil(layer.layerWidth / layer.tileWidth)
    local tileWidth, tileHeight = layer.tileWidth * scale, layer.tileHeight * scale
    for i, file in ipairs(files) do
        local tile = hero.tiles[i]
        if not tile then
            tile = hero.map:CreateTexture(nil, "BACKGROUND")
            hero.tiles[i] = tile
        end
        local column, row = (i - 1) % columns, math.floor((i - 1) / columns)
        tile:SetTexture(file)
        tile:SetSize(tileWidth, tileHeight)
        tile:ClearAllPoints()
        tile:SetPoint("TOPLEFT", column * tileWidth, top - row * tileHeight)
        tile:Show()
    end
    if x and y then
        hero.pin:ClearAllPoints()
        hero.pin:SetPoint("CENTER", hero, "TOPLEFT", x / 100 * INNER, top - y / 100 * full)
        hero.pin:Show()
    end
end

-- The list under the banner ---------------------------------------------------------------

local rows, used, listY = {}, 0, 0

local function nextRow()
    used = used + 1
    local row = rows[used]
    if not row then
        row = {
            icon = list:CreateTexture(nil, "ARTWORK"),
            text = Style.Text(list, "GameFontHighlight"),
            note = Style.Text(list, "GameFontHighlightSmall", color.muted),
            line = Style.Fill(list, "BACKGROUND", color.line),
        }
        row.note:SetJustifyH("RIGHT")
        rows[used] = row
    end
    for _, part in pairs(row) do
        part:ClearAllPoints()
        part:Hide()
    end
    return row
end

local function addHeading(text, note)
    local row = nextRow()
    if listY > 0 then listY = listY + 12 end
    row.text:SetFontObject(GameFontNormal)
    row.text:SetTextColor(unpack(color.accent))
    row.text:SetWidth(LIST_WIDTH - 130)
    row.text:SetText(text)
    row.text:SetPoint("TOPLEFT", 0, -listY)
    row.note:SetWidth(120)
    row.note:SetText(note or "")
    row.note:SetPoint("TOPRIGHT", 0, -listY - 1)
    row.line:SetPoint("TOPLEFT", 0, -listY - 18)
    row.line:SetSize(LIST_WIDTH, 1)
    row.text:Show()
    row.note:Show()
    row.line:Show()
    listY = listY + 26
end

local function addRow(atlas, text, note)
    local row = nextRow()
    local indent, noteWidth = atlas and 24 or 0, note and 110 or 0
    if atlas then
        row.icon:SetAtlas(atlas)
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("TOPLEFT", 0, -listY + 1)
        row.icon:Show()
    end
    row.text:SetFontObject(GameFontHighlight)
    row.text:SetTextColor(unpack(atlas and color.text or color.muted))
    row.text:SetWidth(LIST_WIDTH - indent - noteWidth)
    row.text:SetText(text)
    row.text:SetPoint("TOPLEFT", indent, -listY)
    row.text:Show()
    if note then
        row.note:SetWidth(noteWidth - 6)
        row.note:SetText(note)
        row.note:SetPoint("TOPRIGHT", 0, -listY - 1)
        row.note:Show()
    end
    listY = listY + math.max(16, row.text:GetStringHeight()) + 6
end

-- Drawing ---------------------------------------------------------------------------------

local function renderPick(catalog, result, pick, zone)
    local Game = ns.Game
    if not pick then
        hero.eyebrow:SetText("WHERE TO NEXT?")
        hero.name:SetText(result and "Nowhere fits just yet" or "Pick your next stop")
        hero.detail:SetText(result and "No zone suits your level right now. Grind a little, or try again." or
            "Ask for a zone that suits your level. Ask again for another.")
        showMap(zone)
        return
    end
    hero.eyebrow:SetText("NEXT STOP")
    hero.name:SetText(Game.ZoneName(pick.zone))
    hero.detail:SetText(string.format("%s  ·  about level %.0f to %.0f", plural(#pick.quests, "quest"),
        pick.arrive or 0, pick.leave or 0))
    local entry = pick.first and pick.first.entry
    if entry and entry.zone == pick.zone then
        showMap(pick.zone, entry.x, entry.y)
    else
        showMap(pick.zone)
    end

    local pointer = Game.PointerText(pick.first)
    if pointer then
        addHeading("Getting there")
        addRow("FlightMaster", pointer)
    end
    if #pick.errands + #pick.pickups + #pick.runs > 0 then
        addHeading("Along the way")
        for _, id in ipairs(pick.errands) do
            addRow("QuestNormal", questName(id) .. ", " .. Game.ZoneName(catalog.quests[id].zone), "class quest")
        end
        for _, id in ipairs(pick.pickups) do
            addRow("QuestNormal", Game.PickupText(id) or questName(id), "for a dungeon")
        end
        for _, id in ipairs(pick.runs) do
            addRow("Dungeon", catalog.dungeons[id].name, "at its level")
        end
    end
    if result.others and #result.others > 0 then
        local names = {}
        for _, other in ipairs(result.others) do names[#names + 1] = Game.ZoneName(other.zone) end
        addHeading("Also good", plural(result.viable, "zone") .. " fit")
        addRow(nil, table.concat(names, ", "))
    end
end

local function renderHere(zone, here)
    if not zone then return end
    addHeading("Here in " .. ns.Game.ZoneName(zone), #here > 0 and (#here .. " left") or nil)
    if #here == 0 then
        addRow("common-icon-checkmark", "Nothing left for you here.")
    end
    for i, q in ipairs(here) do
        if i > MAX_HERE then
            addRow(nil, "and " .. (#here - MAX_HERE) .. " more")
            break
        end
        local inLog = C_QuestLog.IsOnQuest(q.id)
        addRow(inLog and "QuestTurnin" or "QuestNormal", questName(q.id),
            inLog and "in your log" or q.kind == "class" and "class quest" or ("level " .. q.level))
    end
end

local function render()
    local catalog = ns.Game.Catalog()
    used, listY = 0, 0
    if catalog then
        local result = ns.Game.Suggestion()
        local zone, here = ns.Game.Here()
        renderPick(catalog, result, result and result.pick, zone)
        renderHere(zone, here)
    else
        hero.eyebrow:SetText("")
        hero.name:SetText("QuestieDB isn't loaded")
        hero.detail:SetText("Sightseer needs it to know where the quests are.")
        showMap(nil)
    end
    for i = used + 1, #rows do
        for _, part in pairs(rows[i]) do part:Hide() end
    end
    list:SetHeight(math.max(1, listY))
end

-- The window ------------------------------------------------------------------------------

local function savePosition()
    frame:StopMovingOrSizing()
    local point, _, relativePoint, x, y = frame:GetPoint()
    SightseerDB = SightseerDB or {}
    SightseerDB.window = { point = point, relativePoint = relativePoint, x = x, y = y }
end

local function buildHeader()
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() frame:StartMoving() end)
    header:SetScript("OnDragStop", savePosition)
    Style.Fill(header, "BACKGROUND", color.header):SetAllPoints()
    local rule = Style.Fill(header, "BORDER", color.accent)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(2)

    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(Style.ICON)
    icon:SetSize(26, 26)
    icon:SetPoint("LEFT", PAD, 1)
    frame.title = Style.Text(header, "Fancy18Font", color.accent)
    frame.title:SetPoint("LEFT", icon, "RIGHT", 10, 0)

    -- Hides the frame directly. Blizzard's close button goes through HideUIPanel, which refuses
    -- addon windows in combat and feeds Blizzard's gamepad focus code otherwise.
    local close = Style.Button(header, "", 26, 24, false, function() frame:Hide() end)
    close:SetPoint("RIGHT", -PAD, 1)
    local cross = close:CreateTexture(nil, "ARTWORK")
    cross:SetAtlas("common-icon-redx")
    cross:SetSize(12, 12)
    cross:SetPoint("CENTER")

    frame.switch = Style.Button(header, "Settings", 76, 24, false, function()
        Panel.SetView(currentView == "settings" and "journey" or "settings")
    end)
    frame.switch:SetPoint("RIGHT", close, "LEFT", -6, 0)
    Panel.controls.close = close
    Panel.controls.settingsButton = frame.switch
end

local function build()
    -- A new name, so the game doesn't restore the size and level it saved for the old windows.
    frame = CreateFrame("Frame", "SightseerWindow", UIParent)
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:SetDontSavePosition(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    local saved = SightseerDB and SightseerDB.window
    if saved then
        frame:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y)
    else
        frame:SetPoint("CENTER")
    end
    Style.Fill(frame, "BACKGROUND", color.window):SetAllPoints()
    tinsert(UISpecialFrames, "SightseerWindow")
    buildHeader()

    local views = {}
    for _, name in ipairs({ "journey", "settings" }) do
        local view = CreateFrame("Frame", nil, frame)
        view:SetPoint("TOPLEFT", 0, -HEADER)
        view:SetPoint("BOTTOMRIGHT")
        view:Hide()
        views[name] = view
    end
    frame.views = views

    local journey = views.journey
    buildHero(journey)
    local nextButton = Style.Button(journey, "Where to next?", INNER, 32, true, function() ns.Game.WhereNext() end)
    nextButton:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 0, -10)
    local scroll
    scroll, list = Style.Scroll(journey, LIST_WIDTH)
    scroll:SetPoint("TOPLEFT", nextButton, "BOTTOMLEFT", 0, -14)
    scroll:SetPoint("BOTTOMRIGHT", -(PAD + 20), PAD)

    ns.Options.Build(views.settings, INNER, PAD)
    Style.Outline(frame, color.line)

    local c = Panel.controls
    c.frame, c.views, c.hero, c.next = frame, views, hero, nextButton
end

-- What the journey list says, for the smoke test.
function Panel.ListText()
    local lines = {}
    for i = 1, used do
        lines[i] = (rows[i].text:GetText() or "") .. "  " .. (rows[i].note:IsShown() and rows[i].note:GetText() or "")
    end
    return table.concat(lines, "\n")
end

function Panel.IsShowing(view)
    return frame ~= nil and frame:IsShown() and currentView == view
end

function Panel.Refresh()
    if Panel.IsShowing("journey") then render() end
end

function Panel.SetView(view)
    currentView = view
    for name, part in pairs(frame.views) do part:SetShown(name == view) end
    frame.title:SetText(view == "settings" and "Settings" or "Sightseer")
    frame.switch.Label:SetText(view == "settings" and "Back" or "Settings")
    if view == "settings" then
        ns.Options.Refresh()
    else
        -- After a reload the saved pick hasn't been judged yet.
        if not ns.Game.Suggestion() then ns.Game.Refresh() end
        Panel.Refresh()
    end
end

-- Opens the window on a view, in front of anything else at its level.
function Panel.Show(view)
    if not frame then build() end
    frame:Show()
    frame:Raise()
    Panel.SetView(view or "journey")
end

function Panel.Toggle(view)
    view = view or "journey"
    if Panel.IsShowing(view) then
        frame:Hide()
    else
        if view == "journey" then ns.Game.Refresh() end
        Panel.Show(view)
    end
end
