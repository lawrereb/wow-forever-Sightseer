-- Loads the addon in TOC order against stubbed WoW functions, runs the slash commands and
-- renders the panel. Catches load-order and runtime errors; says nothing about real UI layout.
local project = assert(os.getenv("SIGHTSEER_DIR"))
local client = dofile("emulator/client.lua")
local metadata = dofile("emulator/metadata.lua")
client.install({})
metadata.load("./QuestieDB.toc", "QuestieDB")
metadata.loadAddon("./QuestieDB.toc", "QuestieDB", ".", "forever")

local lastText
local frames = {}
local function fakeFrame()
    local f = { shown = true, scripts = {}, callbacks = {}, TitleText = { SetText = function() end } }
    frames[#frames + 1] = f
    local special = {
        IsShown = function(t) return t.shown end,
        Show = function(t) t.shown = true end,
        Hide = function(t) t.shown = false end,
        SetScript = function(t, name, fn) t.scripts[name] = fn end,
        RegisterCallback = function(t, event, fn, owner) t.callbacks[event] = function(...) return fn(owner, ...) end end,
        SetupMenu = function(t, generator) t.generator = generator end,
        CreateFontString = function()
            local fs = fakeFrame()
            fs.SetText = function(_, text) lastText = text; fs.text = text end
            fs.GetStringHeight = function() return 100 end
            return fs
        end,
        GetScrollChild = function() return fakeFrame() end,
    }
    return setmetatable(f, { __index = function(_, k) return special[k] or function() return nil end end })
end
CreateFrame = function() return fakeFrame() end
UIParent, UISpecialFrames = fakeFrame(), {}
tinsert = table.insert
MinimalSliderWithSteppersMixin = { Label = { Right = 2 }, Event = { OnValueChanged = "OnValueChanged" } }
local openedCategory
Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, GetID = function() return 99 end }, {} end,
    RegisterAddOnCategory = function(category) openedCategory = category end,
    OpenToCategory = function(id) openedCategory.frame.shown = true; openedCategory.frame:OnRefresh() end,
}
UnitName = function() return "Shaamon" end
GetRealmName = function() return "Test" end
UnitClass = function() return "Warrior", "WARRIOR" end
UnitRace = function() return "Tauren", "Tauren", 6 end
UnitFactionGroup = function() return "Horde" end
UnitLevel = function() return tonumber(os.getenv("LEVEL") or 1) end
UnitXP = function() return 0 end
InCombatLockdown = function() return false end
C_Map = { GetBestMapForUnit = function() return 1412 end, GetAreaInfo = function(id) return "Area" .. id end }
C_QuestLog = { GetAllCompletedQuestIDs = function() return {} end, IsOnQuest = function() return false end,
    IsQuestFlaggedCompleted = function() return false end }
C_Timer = { After = function(_, fn) fn() end }
SlashCmdList = {}

local ns = {}
for line in io.lines(project .. "/Sightseer.toc") do
    if line:match("%.lua$") then
        assert(loadfile(project .. "/" .. line:gsub("\\", "/")))("Sightseer", ns)
    end
end
local slash = SlashCmdList.SIGHTSEER
slash("help")
slash("dungeons")
slash("dungeon scarlet farm")
slash("dungeon nosuchplace farm")
slash("visits 2")
slash("")
print(lastText)
local before = lastText
slash("fresh")
slash("reroll")
slash("reroll")
print("fresh/reroll changed the panel:", lastText ~= before)

-- Settings page: log in, open it, move the sliders, flag a dungeon, step through draws.
for _, f in ipairs(frames) do
    if f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_LOGIN") end
end
assert(openedCategory, "settings category registered")
slash("options")
local sliders, dropdowns = {}, {}
for _, f in ipairs(frames) do
    if f.callbacks.OnValueChanged then sliders[#sliders + 1] = f end
    if rawget(f, "generator") then dropdowns[#dropdowns + 1] = f end
end
print("sliders:", #sliders, "dungeon dropdowns:", #dropdowns)
sliders[1].callbacks.OnValueChanged(2)     -- visits per zone
sliders[2].callbacks.OnValueChanged(0.8)   -- variety
local radios = {}
dropdowns[1].generator(dropdowns[1], { CreateRadio = function(_, text, isSelected, setSelected)
    radios[#radios + 1] = { text = text, isSelected = isSelected, setSelected = setSelected }
end })
print("radio choices:", radios[1].text, radios[2].text, radios[3].text, "selected Off:", radios[1].isSelected())
radios[3].setSelected()
print("after choosing Farm, Farm selected:", radios[3].isSelected())
local settings = SightseerCharDB.settings
print("saved:", "visits", settings.visitsPerZone, "variety", settings.variety)
local routes = {}
for _, f in ipairs(frames) do
    if type(rawget(f, "text")) == "string" and f.text:find("Ends at level") then routes[#routes + 1] = f end
end
local routeBefore = routes[#routes].text
SlashCmdList.SIGHTSEER("reroll")
print("route text changed after a new draw:", routes[#routes].text ~= routeBefore)
print(routes[#routes].text:sub(1, 300))
