local addonName, ns = ...

-- The tour window: the current zone with its quests, then the stops after it.
local Panel = {}
ns.Panel = Panel

local frame, text

-- The window's parts by name, for the offline smoke test. Filled in when the window is built.
Panel.controls = {}

local DONE, ACTIVE, TODO = "|cff66cc66done|r", "|cffffd200in log|r", "|cff999999to do|r"

local function questName(id)
    return ns.LibQuestieDB.Quest.name(id) or ("quest " .. id)
end

function Panel.StopTitle(stop, catalog)
    local Game = ns.Game
    if stop.kind == "zone" then
        local title = Game.ZoneName(stop.zone)
        if stop.resumed then
            title = title .. " (continued)"
        elseif stop.visit > 1 then
            title = title .. " (visit " .. stop.visit .. ")"
        end
        return title
    elseif stop.kind == "dungeon" then
        local title = "Dungeon: " .. catalog.dungeons[stop.dungeon].name
        if stop.farm then title = title .. " (farm run " .. stop.run .. ")" end
        return title
    elseif stop.kind == "class" then
        local zones = {}
        for _, z in ipairs(stop.zones) do zones[#zones + 1] = Game.ZoneName(z) end
        return "Class quests: " .. table.concat(zones, ", ")
    end
    return "No quests left: grind to the next zone"
end

local function render()
    local plan, catalog = ns.Game.Plan(), ns.Game.Catalog()
    if not plan or not catalog then
        text:SetText("Nothing planned yet.")
        return
    end
    local lines = {}
    local first = plan.stops[1]
    if first then
        lines[#lines + 1] = string.format("|cffffd200Now:|r %s  (level %.1f to %.1f)", Panel.StopTitle(first, catalog),
            first.arrive, first.leave or first.arrive)
        for _, id in ipairs(first.quests or {}) do
            local status = C_QuestLog.IsOnQuest(id) and ACTIVE or TODO
            if C_QuestLog.IsQuestFlaggedCompleted(id) then status = DONE end
            local line = "   " .. status .. "  " .. questName(id)
            -- Class quests done from here in the zone next door.
            local errandZone = first.errands and first.errands[id]
            if errandZone then line = line .. "  |cff999999(class quest, " .. ns.Game.ZoneName(errandZone) .. ")|r" end
            lines[#lines + 1] = line
        end
        for _, id in ipairs(first.pickups or {}) do
            lines[#lines + 1] = "   |cff7fbfffpick up for a dungeon|r  " .. (ns.Game.PickupText(id) or questName(id))
        end
        for _, id in ipairs(first.detours or {}) do
            lines[#lines + 1] = "   |cff7fbfffdetour to pick up|r  " .. (ns.Game.PickupText(id) or questName(id))
        end
        -- Where the tour goes next and how to get into it, like a call-to-arms board.
        local nextStop = plan.stops[2]
        if nextStop then
            lines[#lines + 1] = " "
            lines[#lines + 1] = "|cffffd200Next:|r " .. Panel.StopTitle(nextStop, catalog)
            local pointer = nextStop.kind == "zone" and not nextStop.resumed and ns.Game.PointerText(nextStop)
            if pointer then lines[#lines + 1] = "   " .. pointer end
        end
        lines[#lines + 1] = " "
    end
    lines[#lines + 1] = "|cffffd200Then:|r"
    for i = 2, #plan.stops do
        local stop = plan.stops[i]
        lines[#lines + 1] = string.format("   %.0f-%.0f  %s  (%d quests)", stop.arrive, stop.leave or stop.arrive,
            Panel.StopTitle(stop, catalog), #(stop.quests or {}))
    end
    text:SetText(table.concat(lines, "\n"))
    frame.scroll:GetScrollChild():SetHeight(text:GetStringHeight() + 20)
end

local function build()
    frame = CreateFrame("Frame", "SightseerFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(460, 520)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    frame.TitleText:SetText("Sightseer")
    tinsert(UISpecialFrames, "SightseerFrame")

    local options = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    options:SetSize(80, 20)
    options:SetPoint("TOPRIGHT", -30, -3)
    options:SetText("Settings")
    options:SetScript("OnClick", function() ns.Options.Open() end)

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -32)
    scroll:SetPoint("BOTTOMRIGHT", -32, 12)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(410, 10)
    scroll:SetScrollChild(child)
    frame.scroll = scroll

    text = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT")
    text:SetWidth(410)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    frame:Hide()
    Panel.controls.frame, Panel.controls.text, Panel.controls.settingsButton = frame, text, options
end

function Panel.IsShown()
    return frame and frame:IsShown()
end

function Panel.Refresh()
    if frame and frame:IsShown() then render() end
end

-- Shows the window without replanning, for commands that have just made their own plan.
function Panel.Show()
    if not frame then build() end
    frame:Show()
    render()
end

function Panel.Toggle()
    if not frame then build() end
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
        ns.Game.Replan()
        render()
    end
end
