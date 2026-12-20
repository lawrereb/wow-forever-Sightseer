-- Planner checks against real QuestieDB Forever data. Run: TOOL=test tools/plan.sh
local ns = dofile(os.getenv("SIGHTSEER_DIR") .. "/tools/offline.lua")
local L, Catalog, Tour, Util = ns.LibQuestieDB, ns.Catalog, ns.Tour, ns.Util
local failures, checks = 0, 0
local function check(ok, message)
    checks = checks + 1
    if not ok then failures = failures + 1 print("FAIL: " .. message) end
end

local characters = {
    { raceId = 6, classToken = "WARRIOR", faction = "Horde", home = 215 },
    { raceId = 1, classToken = "MAGE", faction = "Alliance", home = 12 },
    { raceId = 5, classToken = "PRIEST", faction = "Horde", home = 85 },
    { raceId = 4, classToken = "DRUID", faction = "Alliance", home = 141 },
}

for _, ch in ipairs(characters) do
    local catalog = Catalog.Build(L, ch)
    local label = ch.classToken .. " race " .. ch.raceId
    check(catalog.excluded[78124] == "bonus" or catalog.excluded[78124] == "faction", label .. ": library book quest is not planned")
    check(catalog.excluded[96339] ~= nil, label .. ": Legacy Reward claim is not planned")
    local orders = {}
    for _, visits in ipairs({ 1, 2, 3 }) do
        for _, name in ipairs({ "Alpha", "Bravo", "Charlie" }) do
            local plan = Tour.Plan(catalog, { level = 1, seed = Util.HashString(name), settings = { visitsPerZone = visits } })
            local tag = label .. " visits " .. visits .. " " .. name
            check(plan.finalLevel >= 60, tag .. ": reaches 60 (got " .. plan.finalLevel .. ")")
            check(plan.stops[1].kind == "zone" and plan.stops[1].zone == ch.home, tag .. ": starts in home zone")
            local perZone, order = {}, {}
            for _, s in ipairs(plan.stops) do
                check(s.kind == "gap" or #s.quests > 0, tag .. ": no empty stops")
                if s.kind == "zone" then
                    perZone[s.zone] = (perZone[s.zone] or 0) + 1
                    if not s.extra then check(perZone[s.zone] <= visits, tag .. ": visit limit kept") end
                    order[#order + 1] = s.zone
                end
            end
            if visits == 1 then orders[#orders + 1] = table.concat(order, ",") end
            local again = Tour.Plan(catalog, { level = 1, seed = Util.HashString(name), settings = { visitsPerZone = visits } })
            check(#again.stops == #plan.stops, tag .. ": same seed gives the same tour")
        end
    end
    check(orders[1] ~= orders[2] or orders[2] ~= orders[3], label .. ": different names give different tours")
end

-- Dungeon flags.
local tauren = Catalog.Build(L, characters[1])
local function dungeonStops(flags)
    local plan = Tour.Plan(tauren, { level = 1, seed = 7, settings = { dungeons = flags } })
    local runs = {}
    for _, s in ipairs(plan.stops) do
        if s.kind == "dungeon" then runs[s.dungeon] = (runs[s.dungeon] or 0) + 1 end
    end
    return runs
end
check((dungeonStops({ [718] = "once" })[718] or 0) == 1, "Wailing Caverns once: one run")
check((dungeonStops({})[718] or 0) == 0, "unflagged dungeon: no run")
check((dungeonStops({ [796] = "range" })[796] or 0) >= 1, "Scarlet Monastery range: at least one run")

-- Starting mid-way keeps the current zone first.
local mid = Tour.Plan(tauren, { level = 24, seed = 7, currentZone = 331 })
check(mid.stops[1].zone == 331, "current zone stays first")

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
