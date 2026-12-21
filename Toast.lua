local addonName, ns = ...

-- The move-on pop-up: when the zone you're in is done, says where the tour goes next and how
-- to get there. Click it to open the tour window; it fades on its own after a while.
local Toast = {}
ns.Toast = Toast

local SHOW_SECONDS = 15
local frame, title, body
local token = 0

local function build()
    frame = CreateFrame("Button", "SightseerToast", UIParent)
    frame:SetSize(380, 74)
    frame:SetPoint("TOP", 0, -140)
    frame:SetFrameStrata("DIALOG")
    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.04, 0.07, 0.15, 0.9)
    local edge = frame:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(3)
    edge:SetColorTexture(0.95, 0.76, 0.29, 1)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\Sightseer\\media\\icon")
    icon:SetSize(40, 40)
    icon:SetPoint("LEFT", 12, 0)
    title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, 2)
    title:SetText("Time to move on")
    body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    body:SetWidth(300)
    body:SetJustifyH("LEFT")
    frame:RegisterForClicks("LeftButtonUp")
    frame:SetScript("OnClick", function(self)
        self:Hide()
        ns.Panel.Show()
    end)
    frame:Hide()
end

-- doneZone: the zone just finished; nextStop: the plan's new first stop.
function Toast.MoveOn(doneZone, nextStop)
    if not frame then build() end
    local Game = ns.Game
    local nextTitle = ns.Panel.StopTitle(nextStop, Game.Catalog())
    -- A dungeon whose moment came mid-zone interrupts it; the zone isn't done in that case.
    local lines = { nextStop.kind == "dungeon" and ("Time for " .. nextTitle .. ".")
        or (Game.ZoneName(doneZone) .. " is done. Next: " .. nextTitle) }
    local pointer = nextStop.kind == "zone" and Game.PointerText(nextStop)
    if pointer then lines[#lines + 1] = pointer end
    body:SetText(table.concat(lines, "\n"))
    frame:SetHeight(math.max(74, body:GetStringHeight() + 40))
    frame:Show()
    PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
    print("|cff7fbfffSightseer|r: " .. table.concat(lines, " "))
    token = token + 1
    local mine = token
    C_Timer.After(SHOW_SECONDS, function()
        if mine == token then frame:Hide() end
    end)
end

-- For the settings window: shows what the pop-up looks like.
function Toast.Preview()
    local plan = ns.Game.Plan()
    local first = plan and plan.stops[1]
    if first then Toast.MoveOn(first.zone or ns.Game.CurrentZone(), plan.stops[2] or first) end
end
