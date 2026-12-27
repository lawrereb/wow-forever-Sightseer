local addonName, ns = ...

-- The move-on pop-up: when the zone you're in has nothing left for you, it names a pick for
-- where to go next and how to get in. Click it to open the window; it fades after a while.
local Toast = {}
ns.Toast = Toast

local SHOW_SECONDS = 15
local frame, title, body
local token = 0

local function build()
    local Style = ns.Style
    local color = Style.color
    frame = CreateFrame("Button", "SightseerToast", UIParent)
    frame:SetSize(380, 74)
    frame:SetPoint("TOP", 0, -140)
    frame:SetFrameStrata("DIALOG")
    Style.Fill(frame, "BACKGROUND", color.window):SetAllPoints()
    Style.Outline(frame, color.line)
    local edge = Style.Fill(frame, "ARTWORK", color.accent)
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(3)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(Style.ICON)
    icon:SetSize(44, 44)
    icon:SetPoint("LEFT", 14, 0)
    title = Style.Text(frame, "Fancy18Font", color.accent)
    title:SetPoint("TOPLEFT", 70, -12)
    title:SetText("Time to move on")
    body = Style.Text(frame, "GameFontHighlight")
    body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    body:SetWidth(296)
    frame:RegisterForClicks("LeftButtonUp")
    frame:SetScript("OnClick", function(self)
        self:Hide()
        ns.Panel.Show()
    end)
    frame:Hide()
end

-- doneZone: the zone you've finished; pick: the "where to next?" pick (Next.Evaluate result).
function Toast.MoveOn(doneZone, pick)
    if not frame then build() end
    local Game = ns.Game
    local lines = { (doneZone and (Game.ZoneName(doneZone) .. " is done. ") or "") .. "Next: " .. Game.ZoneName(pick.zone) }
    local pointer = Game.PointerText(pick.first)
    if pointer then lines[#lines + 1] = pointer end
    body:SetText(table.concat(lines, "\n"))
    frame:SetHeight(math.max(74, body:GetStringHeight() + 50))
    frame:Show()
    frame:Raise()
    PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
    print("|cff7fbfffSightseer|r: " .. table.concat(lines, ". "))
    token = token + 1
    local mine = token
    C_Timer.After(SHOW_SECONDS, function()
        if mine == token then frame:Hide() end
    end)
end

-- For the settings window: shows what the pop-up looks like, with the current pick (making one
-- if there isn't one yet).
function Toast.Preview()
    local result = ns.Game.Suggestion()
    if not (result and result.pick) then result = ns.Game.WhereNext() end
    if result and result.pick then Toast.MoveOn(ns.Game.CurrentZone(), result.pick) end
end
