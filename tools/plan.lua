-- Prints a tour. Usage (via tools/plan.sh):
--   plan.sh --race=6 --class=WARRIOR --name=Shaamon --visits=1 --variety=0.5 --dungeon=796:farm
local ns = dofile(os.getenv("SIGHTSEER_DIR") .. "/tools/offline.lua")
local RACES = {
    [1] = "Alliance", [3] = "Alliance", [4] = "Alliance", [7] = "Alliance", [95] = "Alliance",
    [2] = "Horde", [5] = "Horde", [6] = "Horde", [8] = "Horde", [96] = "Horde",
}
local opts = { race = "6", class = "WARRIOR", name = "Example", visits = "1", variety = "0.5", dungeons = {} }
for _, a in ipairs(arg) do
    local k, v = a:match("^%-%-(%w+)=(.*)$")
    if k == "dungeon" then table.insert(opts.dungeons, v) elseif k then opts[k] = v end
end
local raceId = tonumber(opts.race)
local L = ns.LibQuestieDB
local catalog = ns.Catalog.Build(L, { raceId = raceId, classToken = opts.class, faction = RACES[raceId] })
local flagged = {}
for _, d in ipairs(opts.dungeons) do
    local id, mode = d:match("^(%d+):(%a+)$")
    flagged[tonumber(id)] = mode
end
local t = os.clock()
local plan = ns.Tour.Plan(catalog, {
    level = 1, xp = 0, done = {}, seed = ns.Util.HashString(opts.name),
    settings = { visitsPerZone = tonumber(opts.visits), variety = tonumber(opts.variety), dungeons = flagged },
})
local elapsed = os.clock() - t
local count = 0 for _ in pairs(catalog.quests) do count = count + 1 end
print(string.format("%s: %d quests in catalog, planned in %.2fs, ends at level %.1f", opts.name, count, elapsed, plan.finalLevel))
for i, s in ipairs(plan.stops) do
    local where
    if s.kind == "zone" then
        where = ns.ZoneName(s.zone) .. (s.visit > 1 and (" (visit " .. s.visit .. ")") or "") .. (s.extra and " [extra]" or "")
    elseif s.kind == "dungeon" then
        where = "DUNGEON " .. catalog.dungeons[s.dungeon].name .. (s.farm and (" farm run " .. s.run) or "")
            .. (#s.detours > 0 and (" (" .. #s.detours .. " detour pickups)") or "")
    elseif s.kind == "class" then
        local z = {} for _, id in ipairs(s.zones) do z[#z + 1] = ns.ZoneName(id) end
        where = "CLASS TRIP " .. table.concat(z, " > ")
    else
        where = "GAP: no quests left, grind"
    end
    print(string.format("%3d  %5.1f -> %5.1f  %-50s %3d quests%s", i, s.arrive, s.leave or s.arrive, where, #(s.quests or {}),
        (s.pickups and #s.pickups > 0) and (" +" .. #s.pickups .. " dungeon pickups") or ""))
    if opts.verbose and s.quests then
        for _, id in ipairs(s.quests) do print("        " .. L.Quest.name(id) .. " (" .. id .. ")") end
    end
end
