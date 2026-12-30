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
                check(s.kind == "gap" or s.kind == "dungeon" or #s.quests > 0, tag .. ": no empty stops")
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
local function dungeonRuns(flags)
    local plan = Tour.Plan(tauren, { level = 1, seed = 7, settings = { dungeons = flags } })
    local runs = {}
    for _, s in ipairs(plan.stops) do
        if s.kind == "dungeon" then
            runs[s.dungeon] = runs[s.dungeon] or {}
            table.insert(runs[s.dungeon], s.arrive)
        end
    end
    return runs
end
check(#(dungeonRuns({ [718] = "once" })[718] or {}) == 1, "Wailing Caverns once: one run")
check(dungeonRuns({})[718] == nil, "unflagged dungeon: no run")
local sm = tauren.dungeons[796]
local smRuns = dungeonRuns({ [796] = "farm" })[796] or {}
check(#smRuns >= 3, "Scarlet Monastery farm: several runs (got " .. #smRuns .. ")")
for _, level in ipairs(smRuns) do
    check(ns.XP.GreyLevel(math.floor(level)) < sm.level, "farm runs only while the dungeon isn't grey (run at " .. level .. ")")
end
-- A dungeon with no quests for this character can still be farmed.
local questless
for id, info in pairs(tauren.dungeons) do
    if not info.hasQuests and info.high < 60 then questless = id break end
end
check(questless ~= nil, "some dungeon has no quests for a Tauren warrior")
if questless then
    check(#(dungeonRuns({ [questless] = "farm" })[questless] or {}) >= 1, "questless dungeon " .. tauren.dungeons[questless].name .. " can be farmed")
end
local direMaul = 0
for _, info in pairs(tauren.dungeons) do if info.name == "Dire Maul" then direMaul = direMaul + 1 end end
check(direMaul == 1, "Dire Maul's wings are one entry")

-- Scarlet Monastery is four wings, in rising level order.
local wingLevels = {}
for _, id in ipairs({ 796, 10008, 10009, 10010 }) do
    local info = tauren.dungeons[id]
    check(info ~= nil and info.name:find("Scarlet Monastery: ", 1, true) == 1, "SM wing " .. id .. " exists")
    wingLevels[#wingLevels + 1] = info and info.level or 0
end
for i = 2, #wingLevels do check(wingLevels[i] >= wingLevels[i - 1], "SM wings rise in level") end
local plainSM = 0
for _, info in pairs(tauren.dungeons) do if info.name == "Scarlet Monastery" then plainSM = plainSM + 1 end end
check(plainSM == 0, "no undivided Scarlet Monastery entry")
check(#(dungeonRuns({ [796] = "once" })[796] or {}) == 1, "Graveyard once runs even with no open quest")

-- Forever-only dungeons use their published ranges; raids stay off the list.
local drowned = tauren.dungeons[16550]
check(drowned and drowned.low == 35 and drowned.high == 42 and drowned.levelSource ~= nil, "Drowned City uses its published 35-42")
check(tauren.dungeons[16871] == nil, "The Barrow Deeps (raid) is not a dungeon")
for id, published in pairs(ns.PublishedLevels) do
    local info = tauren.dungeons[id]
    check(info ~= nil, "published dungeon " .. id .. " is listed")
    if info then check(info.low == published[1] and info.high == published[2], info.name .. " uses its published range") end
end

-- Forever zones and travel (sources in Planner/Geography.lua).
do
    local G = ns.Geography
    G.SetFaction("Horde")
    check(G.TravelCost(16593, 215) == 2, "Horde airship from Zephras lands in Mulgore")
    check(G.TravelCost(16593, 17) == 3, "Zephras to the Barrens is the airship plus one border")
    check(G.TravelCost(16593, 12) == 5, "Zephras to Elwynn is a long trip for the Horde")
    G.SetFaction("Alliance")
    check(G.TravelCost(16593, 36) == 2, "Alliance airship from Zephras lands in Alterac Mountains")
    check(G.TravelCost(16593, 215) == 5, "Mulgore is a long trip from Zephras for the Alliance")
    check(G.AreNeighbours(16591, 3) and G.AreNeighbours(16591, 46), "Riverglades borders Badlands and Burning Steppes")
    check(G.AreNeighbours(16651, 405), "Shen'dralas borders Desolace")
    check(G.AreNeighbours(25, 51), "Blackrock Mountain borders Searing Gorge")
    check(G.excludedAreas[16606], "Darkspear Islands battleground excluded")
    check(not tauren.byZone[16606] and not tauren.byZone[0], "no battleground or zone-0 quests in the catalog")
end

-- Skyborne Heroic Pack: other races tour Zephras Isle only when the account owns it.
do
    local function zephras(raceId, faction, pack)
        local c = Catalog.Build(L, { raceId = raceId, classToken = "MAGE", faction = faction, skybornePack = pack })
        return #(c.byZone[16593] or {})
    end
    check(zephras(1, "Alliance", false) == 0, "no pack: humans get no Zephras quests")
    check(zephras(1, "Alliance", true) > 50, "pack: humans can tour Zephras")
    check(zephras(95, "Alliance", false) > 50, "Skyborne always get Zephras")
end

-- New characters do their own starting zone first, wherever they stand and whatever was locked in.
do
    local starts = { {1,"WARRIOR","Alliance"}, {2,"WARRIOR","Horde"}, {3,"WARRIOR","Alliance"}, {4,"WARRIOR","Alliance"},
        {5,"WARRIOR","Horde"}, {6,"WARRIOR","Horde"}, {7,"WARRIOR","Alliance"}, {8,"WARRIOR","Horde"},
        {95,"MAGE","Alliance"}, {96,"MAGE","Horde"} }
    for _, s in ipairs(starts) do
        local c = Catalog.Build(L, { raceId = s[1], classToken = s[2], faction = s[3] })
        local home = ns.Geography.startZone[s[1]]
        local capital = ns.Geography.capital[s[3]]
        for _, opts in ipairs({ { position = capital }, { position = capital, currentZone = 17 }, {} }) do
            opts.level, opts.seed = 1, 7
            local plan = Tour.Plan(c, opts)
            check(plan.stops[1].zone == home, "race " .. s[1] .. " starts at home (" .. home .. ") not " .. tostring(plan.stops[1].zone))
        end
    end
end

-- No ordinary stop where most of the work is grey. The rule judges quests as the level rises
-- through the stop, this check at arrival, so allow a little slack.
do
    local worst, stops = 0, 0
    for n = 1, 10 do
        local plan = Tour.Plan(tauren, { level = 1, seed = Util.HashString("Grey" .. n) })
        for i, stop in ipairs(plan.stops) do
            if stop.kind == "zone" and i > 1 and not stop.extra and #stop.quests > 0 then
                local grey = 0
                for _, id in ipairs(stop.quests) do
                    if tauren.quests[id].level <= ns.XP.GreyLevel(math.floor(stop.arrive)) then grey = grey + 1 end
                end
                worst = math.max(worst, grey / #stop.quests)
                stops = stops + 1
            end
        end
    end
    check(stops > 50 and worst <= 0.65, string.format("no mostly-grey stops (worst %.0f%% over %d stops)", worst * 100, stops))
end

-- Class quests: the tour goes to them and does them from next door; separate detours are rare.
do
    local trips, errands = 0, 0
    for n = 1, 10 do
        local plan = Tour.Plan(tauren, { level = 1, seed = Util.HashString("Class" .. n) })
        for _, stop in ipairs(plan.stops) do
            if stop.kind == "class" then trips = trips + 1 end
            for _ in pairs(stop.errands or {}) do errands = errands + 1 end
            for id, zone in pairs(stop.errands or {}) do
                check(ns.Geography.AreNeighbours(stop.zone, zone), "errand " .. id .. " is next door")
            end
        end
    end
    check(errands > 10, "class errands happen from neighbouring zones (" .. errands .. ")")
    check(trips <= 5, "separate class detours are rare (" .. trips .. " in 10 tours)")
end

-- Dungeon pickups, "once" timing, and pointers into each zone (orc shaman, Ragefire Chasm).
do
    local orc = Catalog.Build(L, { raceId = 2, classToken = "SHAMAN", faction = "Horde" })
    local ran, onRoute, detoured, entries, zoneStops, pointers, resumedOk = 0, 0, 0, 0, 0, 0, true
    for n = 1, 10 do
        local plan = Tour.Plan(orc, { level = 1, seed = Util.HashString("Rfc" .. n), settings = { dungeons = { [2437] = "once" } } })
        local visits = {}
        for i, stop in ipairs(plan.stops) do
            if stop.kind == "dungeon" and stop.dungeon == 2437 then
                ran = ran + 1
                detoured = detoured + #(stop.detours or {})
                local info = orc.dungeons[2437]
                check(stop.arrive >= info.best - 1 and ns.XP.GreyLevel(math.floor(stop.arrive)) < info.level,
                    string.format("RFC run at %.1f is in its window", stop.arrive))
            end
            onRoute = onRoute + #(stop.pickups or {})
            if stop.kind == "zone" then
                zoneStops = zoneStops + 1
                if stop.entry then entries = entries + 1 end
                if i > 1 and not stop.resumed and (stop.breadcrumb or stop.handoff or stop.entry) then pointers = pointers + 1 end
                if stop.resumed then
                    local prev = plan.stops[i - 1]
                    if not (prev.kind == "dungeon" and plan.stops[i - 2].zone == stop.zone) then resumedOk = false end
                else
                    visits[stop.zone] = (visits[stop.zone] or 0) + 1
                end
            end
        end
        for zone, n2 in pairs(visits) do check(n2 <= 1, "resumed stops don't use up visits (zone " .. zone .. ")") end
    end
    check(ran == 10, "every tour runs a once-flagged RFC in its window (" .. ran .. "/10)")
    -- Every RFC quest is either picked up on the way or flagged to fetch before the run.
    check(onRoute + detoured == 10 * #orc.byDungeon[2437] and onRoute > 0,
        string.format("every RFC quest is accounted for (%d on the way + %d to fetch)", onRoute, detoured))
    check(resumedOk, "a resumed zone always follows a dungeon run that interrupted it")
    check(entries >= zoneStops * 0.9, string.format("zone stops name a place to head for (%d/%d)", entries, zoneStops))
    check(pointers > 0, "zone changes come with a pointer")
end

-- "Where to next?" picks.
do
    local Next, XP, Geography = ns.Next, ns.XP, ns.Geography
    -- A character part-way through: everything well below their level done.
    local function stateFor(c, level, position)
        local done = {}
        for id, q in pairs(c.quests) do if q.level < level - 2 then done[id] = true end end
        return { level = level, xp = 0, done = done, position = position, settings = { variety = 0.5 } }
    end
    for _, ch in ipairs(characters) do
        local c = Catalog.Build(L, ch)
        for _, level in ipairs({ 12, 20, 30, 40, 50 }) do
            local state = stateFor(c, level, Geography.capital[ch.faction])
            local seen, n, viable = {}, 0, 0
            for seed = 1, 8 do
                state.seed = seed
                local r = Next.Pick(c, state)
                viable = r.viable
                if r.pick then
                    n = n + 1
                    seen[r.pick.zone] = true
                    local p = r.pick
                    check(p.viable and p.greyShare <= Next.MAX_GREY_SHARE,
                        string.format("%s L%d pick %d is viable", ch.classToken, level, p.zone))
                    for _, id in ipairs(p.quests) do
                        local q = c.quests[id]
                        check(not q.faction or q.faction == ch.faction, "picks hold only your faction's quests")
                    end
                end
            end
            check(n == 8, string.format("%s L%d always gets a pick (%d/8, %d viable)", ch.classToken, level, n, viable))
            local distinct = 0
            for _ in pairs(seen) do distinct = distinct + 1 end
            check(distinct >= math.min(3, viable), string.format("%s L%d picks vary (%d zones over 8 clicks)", ch.classToken, level, distinct))
        end
    end

    -- Travel only breaks ties: from Durotar at 12, zones across the sea still come up.
    local orc = Catalog.Build(L, { raceId = 2, classToken = "WARRIOR", faction = "Horde" })
    local state = stateFor(orc, 12, 14)
    local far = 0
    for seed = 1, 40 do
        state.seed = seed
        local r = Next.Pick(orc, state)
        if r.pick and Geography.TravelCost(14, r.pick.zone) >= 3 then far = far + 1 end
    end
    check(far >= 4, "far zones still get picked from Durotar (" .. far .. "/40)")

    -- Clicking again passes over rejected zones.
    state.seed = 1
    local first = Next.Pick(orc, state).pick.zone
    state.rejected = { [first] = true }
    for seed = 1, 10 do
        state.seed = seed
        local r = Next.Pick(orc, state)
        check(r.pick and r.pick.zone ~= first, "a passed-over zone isn't picked again")
    end
    state.rejected = nil

    -- Class quests pull picks toward them: the same character with and without an open class
    -- quest chain, counting picks in or next to the class quests' zones.
    local function nearClass(c, st)
        local soon = Next.ClassQuestsSoon(c, st)
        local zones = {}
        for _, q in ipairs(soon) do zones[q.zone] = true end
        local near = 0
        for seed = 1, 40 do
            st.seed = seed
            local r = Next.Pick(c, st)
            if r.pick then
                local z = r.pick.zone
                local hit = zones[z]
                for cz in pairs(zones) do if Geography.AreNeighbours(z, cz) then hit = true end end
                if hit then near = near + 1 end
            end
        end
        return near, #soon
    end
    local pulled, without = 0, 0
    for _, ch in ipairs(characters) do
        local c = Catalog.Build(L, ch)
        for _, level in ipairs({ 10, 20, 30 }) do
            local st = stateFor(c, level, Geography.capital[ch.faction])
            local soon = Next.ClassQuestsSoon(c, st)
            if #soon > 0 then
                local withNear = nearClass(c, st)
                -- Same state with the class quests done: which zones would it pick then?
                local zones = {}
                for _, q in ipairs(soon) do zones[q.zone] = true end
                local st2 = stateFor(c, level, Geography.capital[ch.faction])
                for _, q in pairs(c.quests) do if q.kind == "class" then st2.done[q.id] = true end end
                local near2 = 0
                for seed = 1, 40 do
                    st2.seed = seed
                    local r = Next.Pick(c, st2)
                    if r.pick then
                        local z, hit = r.pick.zone, zones[r.pick.zone]
                        for cz in pairs(zones) do if Geography.AreNeighbours(z, cz) then hit = true end end
                        if hit then near2 = near2 + 1 end
                    end
                end
                pulled, without = pulled + withNear, without + near2
            end
        end
    end
    check(pulled > without * 1.15, string.format("open class quests pull picks toward them (%d near vs %d without)", pulled, without))

    -- Other races' starting zones are never picked while another zone fits.
    local starts = {}
    for _, z in pairs(Geography.startZone) do starts[z] = true end
    local startPicks, picks = 0, 0
    for _, ch in ipairs(characters) do
        local c = Catalog.Build(L, ch)
        for _, level in ipairs({ 6, 8, 10, 12, 14 }) do
            local st = stateFor(c, level, Geography.capital[ch.faction])
            for seed = 1, 10 do
                st.seed = seed
                local r = Next.Pick(c, st)
                if r.pick then
                    picks = picks + 1
                    local z = r.pick.zone
                    if starts[z] and z ~= Geography.startZone[ch.raceId] then startPicks = startPicks + 1 end
                    for _, o in ipairs(r.others) do
                        check(not (starts[o.zone] and o.zone ~= Geography.startZone[ch.raceId]),
                            "other races' starting zones aren't offered as alternatives")
                    end
                end
            end
        end
    end
    check(picks > 0 and startPicks == 0, string.format("no other race's starting zone picked (%d of %d)", startPicks, picks))

    -- New characters do their own starting zone first.
    local fresh = { level = 1, xp = 0, done = {}, position = 14, settings = {}, seed = 3 }
    local r = Next.Pick(orc, fresh)
    check(r.pick and r.pick.zone == Geography.startZone[2], "a new orc's first pick is their own starting zone")
end

-- Fresh plans: alts at the same level with the same finished quests, no position, still spread out.
local firsts = {}
local done30 = Tour.Plan(tauren, { level = 1, seed = 1 }).done
local sameState = {}
for id in pairs(done30) do
    local q = tauren.quests[id]
    if q and q.level <= 20 then sameState[id] = true end
end
local distinct = 0
for i = 1, 8 do
    local plan = Tour.Plan(tauren, { level = 22, done = sameState, seed = Util.HashString("Alt" .. i), position = ns.Geography.capital.Horde })
    local first = plan.stops[1].zone
    if first and not firsts[first] then firsts[first] = true distinct = distinct + 1 end
end
check(distinct >= 3, "eight alts with identical progress start in at least 3 different zones (got " .. distinct .. ")")

-- Starting mid-way keeps the current zone first.
local mid = Tour.Plan(tauren, { level = 24, seed = 7, currentZone = 331 })
check(mid.stops[1].zone == 331, "current zone stays first")

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
