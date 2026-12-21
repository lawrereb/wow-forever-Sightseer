local addonName, ns = ...

-- The Sightseer window: what's left where you stand, and "where to next?" with its pick.
local Panel = {}
ns.Panel = Panel

local frame, text

-- The window's parts by name, for the offline smoke test. Filled in when the window is built.
Panel.controls = {}

local DONE, ACTIVE, TODO = "|cff66cc66done|r", "|cffffd200in log|r", "|cff999999to do|r"
local GREY = "|cff999999"

local function questName(id)
    return ns.LibQuestieDB.Quest.name(id) or ("quest " .. id)
end

local function status(id)
    if C_QuestLog.IsQuestFlaggedCompleted(id) then return DONE end
    return C_QuestLog.IsOnQuest(id) and ACTIVE or TODO
end

local function render()
    local Game, catalog = ns.Game, ns.Game.Catalog()
    if not catalog then
        text:SetText("QuestieDB isn't loaded, so there's nothing to plan with.")
        return
    end
    local lines = {}
    local add = function(line) lines[#lines + 1] = line end

    local zone, here = Game.Here()
    if zone then
        add(string.format("|cffffd200Here:|r %s, %d quest%s left for you", Game.ZoneName(zone), #here, #here == 1 and "" or "s"))
        for i, q in ipairs(here) do
            if i > 12 then
                add(GREY .. "   and " .. (#here - 12) .. " more|r")
                break
            end
            local line = "   " .. status(q.id) .. "  " .. questName(q.id)
            if q.kind == "class" then line = line .. "  " .. GREY .. "(class quest)|r" end
            add(line)
        end
        add(" ")
    end

    local result, pick = Game.Suggestion(), Game.Suggestion() and Game.Suggestion().pick
    if not pick then
        add("|cffffd200Where to next?|r")
        add(result and "   No zone suits your level right now. Grind a little, or try again." or
            "   Click the button above for a pick. Click again for another.")
    else
        add(string.format("|cffffd200Next:|r %s  " .. GREY .. "(%d quests, about level %.0f to %.0f)|r",
            Game.ZoneName(pick.zone), #pick.quests, pick.arrive or 0, pick.leave or 0))
        local pointer = Game.PointerText(pick.first)
        if pointer then add("   " .. pointer) end
        for _, id in ipairs(pick.errands) do
            local q = catalog.quests[id]
            add("   |cff7fbfffclass quest nearby|r  " .. questName(id) .. "  " .. GREY .. "(" .. Game.ZoneName(q.zone) .. ")|r")
        end
        for _, id in ipairs(pick.pickups) do
            add("   |cff7fbfffpick up for a dungeon|r  " .. (Game.PickupText(id) or questName(id)))
        end
        for _, id in ipairs(pick.runs) do
            add("   |cff7fbfffdungeon at its level|r  " .. catalog.dungeons[id].name)
        end
        if result.others and #result.others > 0 then
            local names = {}
            for _, o in ipairs(result.others) do names[#names + 1] = Game.ZoneName(o.zone) end
            add(GREY .. "   Also good: " .. table.concat(names, ", ") .. " (" .. result.viable .. " zones fit)|r")
        end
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

    local nextButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    nextButton:SetSize(130, 22)
    nextButton:SetPoint("TOPLEFT", 12, -28)
    nextButton:SetText("Where to next?")
    nextButton:SetScript("OnClick", function() ns.Game.WhereNext() end)

    local options = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    options:SetSize(80, 20)
    options:SetPoint("TOPRIGHT", -30, -3)
    options:SetText("Settings")
    options:SetScript("OnClick", function() ns.Options.Open() end)

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -56)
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
    Panel.controls.next = nextButton
end

function Panel.IsShown()
    return frame and frame:IsShown()
end

function Panel.Refresh()
    if frame and frame:IsShown() then render() end
end

-- Shows the window as it is, for commands that have just picked.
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
        ns.Game.Refresh()
        render()
    end
end
