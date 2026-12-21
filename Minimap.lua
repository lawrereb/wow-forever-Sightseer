local addonName, ns = ...

-- Minimap button: left-click opens the settings window, right-click the tour window. Drag it
-- around the minimap's edge. Shown or hidden for the whole account.
local MinimapButton = {}
ns.Minimap = MinimapButton

local ICON = "Interface\\AddOns\\Sightseer\\media\\icon"
local button

local function db()
    SightseerDB = SightseerDB or {}
    SightseerDB.minimap = SightseerDB.minimap or { angle = 200 }
    return SightseerDB.minimap
end

local function place()
    local angle = math.rad(db().angle or 200)
    local radius = Minimap:GetWidth() / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- Follows the cursor around the minimap while dragging.
local function onUpdate()
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / scale, cy / scale
    db().angle = math.deg(math.atan2(cy - my, cx - mx)) % 360
    place()
end

-- Left-click: a new "where to next?" pick, shown in the window.
local function whereNext()
    ns.Game.WhereNext()
    ns.Panel.Show()
end

local function build()
    button = CreateFrame("Button", "SightseerMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(20, 20)
    background:SetPoint("TOPLEFT", 7, -5)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 6, -5)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then ns.Options.Open() else whereNext() end
    end)
    button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", onUpdate) end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Sightseer")
        GameTooltip:AddLine("Left-click: where to next?", 1, 1, 1)
        GameTooltip:AddLine("Right-click: settings", 1, 1, 1)
        GameTooltip:AddLine("Drag: move around the minimap", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    place()
end

function MinimapButton.IsShown()
    return not db().hide
end

function MinimapButton.SetShown(shown)
    db().hide = not shown
    if not button then build() end
    if shown then button:Show() else button:Hide() end
    if ns.Options then ns.Options.Refresh() end
end

-- Addon compartment (the puzzle-piece menu by the minimap): same clicks as the button.
function Sightseer_OnCompartmentClick(_, mouseButton)
    if mouseButton == "RightButton" then ns.Options.Open() else whereNext() end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    if not ns.LibQuestieDB then return end
    build()
    if db().hide then button:Hide() end
end)
