-- Loads QuestieDB's Forever data and Sightseer's planner outside the game.
-- Run from .sources/QuestieDB (QuestieDB's emulator resolves paths from there); tools/plan.sh does that.
local project = assert(os.getenv("SIGHTSEER_DIR"), "set SIGHTSEER_DIR")
local client = dofile("emulator/client.lua")
local metadata = dofile("emulator/metadata.lua")
client.install({})
metadata.load("./QuestieDB.toc", "QuestieDB")
metadata.loadAddon("./QuestieDB.toc", "QuestieDB", ".", "forever")

local ns = {}
for _, file in ipairs({ "Planner/Util.lua", "Planner/Geography.lua", "Planner/Wings.lua", "Planner/Levels.lua", "Planner/XP.lua", "Planner/Catalog.lua", "Planner/Tour.lua", "Planner/Next.lua" }) do
    assert(loadfile(project .. "/" .. file))("Sightseer", ns)
end
ns.LibQuestieDB = GetLibQuestieDB(6, "Sightseer")

local names = {}
for symbol, id in pairs(ns.LibQuestieDB.Enum.zoneIDs) do
    if not names[id] or #symbol < #names[id] then names[id] = symbol end
end
function ns.ZoneName(id)
    local symbol = names[id]
    if not symbol then return "zone " .. tostring(id) end
    return (symbol:lower():gsub("_", " "):gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
end
return ns
