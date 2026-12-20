-- Loads the addon in TOC order against stubbed WoW functions, runs the slash commands and
-- renders the panel. Catches load-order and runtime errors; says nothing about real UI layout.
local project = assert(os.getenv("SIGHTSEER_DIR"))
local client = dofile("emulator/client.lua")
local metadata = dofile("emulator/metadata.lua")
client.install({})
metadata.load("./QuestieDB.toc", "QuestieDB")
metadata.loadAddon("./QuestieDB.toc", "QuestieDB", ".", "forever")

local lastText
local function fakeFrame()
    local f = { shown = true, TitleText = {} }
    local mt = { __index = function(t, k)
        return function(self, ...)
            if k == "IsShown" then return t.shown end
            if k == "Show" then t.shown = true end
            if k == "Hide" then t.shown = false end
            if k == "CreateFontString" then
                local fs = fakeFrame()
                fs.SetText = function(_, s) lastText = s end
                fs.GetStringHeight = function() return 100 end
                return fs
            end
            if k == "GetScrollChild" then return fakeFrame() end
            return nil
        end
    end }
    f.TitleText.SetText = function() end
    return setmetatable(f, mt)
end
CreateFrame = function() return fakeFrame() end
UIParent, UISpecialFrames = fakeFrame(), {}
tinsert = table.insert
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
