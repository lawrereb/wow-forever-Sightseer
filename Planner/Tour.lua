local addonName, ns = ...

-- The tour planner. Simulates levelling one zone visit at a time: pick the next zone, do every
-- quest it offers until nothing is left that the character can take, then fit in class trips
-- and flagged dungeon runs as their levels come due.
local Tour = {}
ns.Tour = Tour

local Util, Geography, XP, Catalog = ns.Util, ns.Geography, ns.XP, ns.Catalog

Tour.defaults = {
    visitsPerZone = 1,     -- 1-3: how many separate trips a zone may take
    variety = 0.5,         -- 0 = always the best-scoring zone, 1 = loose
    mobXPFactor = 0.5,     -- kill XP earned alongside quests, as a share of quest XP
    dungeonRunXP = 0.4,    -- kill XP of one dungeon run, as a share of the level
    patternWeight = 0.7,   -- penalty for repeating a zone-to-zone step another character took
    stopAtMaxLevel = true,
}

-- Share of a zone's quests a visit should be able to finish, by visits allowed. One visit means
-- arriving late enough that little is still too high when you leave; Forever's grey quests still
-- pay half XP, so arriving late costs less than arriving early.
local REQUIRED_COVERAGE = { 0.75, 0.45, 0.25 }

local MAX_STOPS = 250
local MIN_STOP_QUESTS = 6
local MAX_GREY_SHARE = 0.5

local function setting(options, key)
    local s = options.settings or {}
    if s[key] ~= nil then return s[key] end
    return Tour.defaults[key]
end

-- A farmed dungeon is run from just below its entry level until its typical mobs go grey.
function Tour.Farming(info, level)
    return level >= info.low - 1 and info.level > XP.GreyLevel(level)
end

-- Kill XP of a run by the dungeon's colour: full while yellow or harder, less once green.
function Tour.RunXPFactor(info, level)
    if info.level <= XP.GreyLevel(level) then return 0 end
    if info.level <= XP.GreenTop(level) then return 0.5 end
    return 1
end

-- options = {
--   level, xp, done = {questId = true}, seed, position = zoneId?, currentZone = zoneId?,
--   only = zoneId? (simulate one visit to that zone and return),
--   settings = { visitsPerZone, variety, dungeons = {[dungeonId] = "once"|"farm"},
--                patternMemory = {["from>to"] = count}, ... },
-- }
function Tour.Plan(catalog, options)
    Geography.SetFaction(catalog.character.faction)
    local state = { level = options.level or 1, xp = options.xp or 0 }
    local done = {}
    for id in pairs(options.done or {}) do done[id] = true end
    local rng = Util.NewRNG(options.seed or 1)
    local visitsPerZone = math.max(1, math.min(3, setting(options, "visitsPerZone")))
    local variety = setting(options, "variety")
    local mobXPFactor = setting(options, "mobXPFactor")
    local dungeonRunXP = setting(options, "dungeonRunXP")
    local patternWeight = setting(options, "patternWeight")
    local patternMemory = (options.settings or {}).patternMemory or {}
    local flagged = (options.settings or {}).dungeons or {}
    local stopAtMax = setting(options, "stopAtMaxLevel")

    local visits, stops, transitions = {}, {}, {}
    local position = options.position
    local dungeonState = {}
    local pickedUp = {}

    local function complete(q)
        done[q.id] = true
        local reward = XP.QuestReward(q.xp, q.level, state.level)
        XP.Gain(state, reward * (1 + mobXPFactor))
    end

    local function availableIn(zone, kinds)
        local list = {}
        for _, q in ipairs(catalog.byZone[zone] or {}) do
            if (not kinds or kinds[q.kind]) and Catalog.Available(catalog, q, done, state.level) then
                list[#list + 1] = q
            end
        end
        return list
    end

    local function nearest(list, x, y)
        local best, bestScore
        for _, q in ipairs(list) do
            local score
            if x and q.x then
                local dx, dy = q.x - x, q.y - y
                score = dx * dx + dy * dy
            else
                score = 1e6 + q.req * 100 + q.level
            end
            if not bestScore or score < bestScore or (score == bestScore and q.id < best.id) then
                best, bestScore = q, score
            end
        end
        return best
    end

    -- Flagged dungeon quests whose giver stands in this zone get picked up on the way.
    -- Where a dungeon quest is picked up from: its giver's zone, or for a city giver the zone
    -- next to the city (tours don't stop in cities).
    local function pickupZone(q)
        local z = q.startZone or q.zone
        return Geography.cityNeighbour[z] or z
    end

    local function collectPickups(zone, stop)
        for dungeonId in pairs(flagged) do
            for _, q in ipairs(catalog.byDungeon[dungeonId] or {}) do
                if pickupZone(q) == zone and not pickedUp[q.id] and Catalog.Available(catalog, q, done, state.level) then
                    pickedUp[q.id] = true
                    stop.pickups[#stop.pickups + 1] = q.id
                end
            end
        end
    end

    -- Class quests that are open and not grey yet.
    local function openClassQuests()
        local list = {}
        local grey = XP.GreyLevel(state.level)
        for _, q in pairs(catalog.quests) do
            if q.kind == "class" and q.level > grey and Catalog.Available(catalog, q, done, state.level) then
                list[#list + 1] = q
            end
        end
        table.sort(list, function(a, b) return a.id < b.id end)
        return list
    end

    -- "In the area": the zone itself or one border away.
    local function inArea(zone, q)
        return q.zone == zone or Geography.AreNeighbours(zone, q.zone)
    end

    -- A breadcrumb quest picked up where the character is (or one border away) that leads into
    -- the zone: the "call to arms" for the move. Breadcrumbs are optional, so they're pointers,
    -- not planned work.
    local function breadcrumbInto(zone)
        if not position or position == zone then return nil end
        local best, bestCost
        for _, b in ipairs(catalog.breadcrumbs or {}) do
            local target = catalog.quests[b.target]
            if target and target.zone == zone and not done[b.id] and not done[target.id]
                and b.req <= state.level and not (b.maxLevel and state.level > b.maxLevel)
                and b.startZone ~= zone then
                local cost = Geography.TravelCost(position, b.startZone)
                if cost <= 1 and (not best or cost < bestCost or (cost == bestCost and b.id < best.id)) then
                    best, bestCost = b, cost
                end
            end
        end
        return best
    end

    -- Where to head first in a zone: the quest giver handing out the most of this stop's quests.
    local function entryPoint(stop)
        local count, first = {}, {}
        for _, id in ipairs(stop.quests) do
            local q = catalog.quests[id]
            if q and q.giver and q.startZone == stop.zone and q.sx then
                local key = q.giver.kind .. q.giver.id
                count[key] = (count[key] or 0) + 1
                first[key] = first[key] or q
            end
        end
        local bestKey
        for key, n in pairs(count) do
            if not bestKey or n > count[bestKey] or (n == count[bestKey] and key < bestKey) then bestKey = key end
        end
        if not bestKey then return nil end
        local q = first[bestKey]
        return { giver = q.giver, zone = stop.zone, x = q.sx, y = q.sy, quests = count[bestKey] }
    end

    local runOnceDungeonNow   -- defined below; lets a "once" dungeon interrupt a long stop

    local function visitZone(zone, extra, resumed)
        if not resumed then visits[zone] = (visits[zone] or 0) + 1 end
        local stop = {
            kind = "zone", zone = zone, visit = visits[zone], extra = extra or nil, resumed = resumed or nil,
            arrive = XP.Fractional(state), quests = {}, pickups = {},
        }
        local crumb = not resumed and breadcrumbInto(zone)
        if crumb then
            done[crumb.id] = true
            stop.breadcrumb = { id = crumb.id, giver = crumb.giver, zone = crumb.startZone, x = crumb.x, y = crumb.y }
        elseif not resumed and position and position ~= zone then
            -- No marked breadcrumb: a quest from the last stop that's turned in here works as one.
            local last = stops[#stops]
            for _, id in ipairs(last and last.zone and last.quests or {}) do
                local q = catalog.quests[id]
                if q and q.finishZone == zone then
                    stop.handoff = id
                    break
                end
            end
        end
        if position and position ~= zone then
            transitions[#transitions + 1] = position .. ">" .. zone
        end
        local x, y
        local interrupted = false
        while not (stopAtMax and state.level >= XP.MAX_LEVEL) do
            collectPickups(zone, stop)
            -- A "once" dungeon whose moment arrives mid-stop is run now, then the zone resumes.
            if #stop.quests > 0 and runOnceDungeonNow and runOnceDungeonNow(true) then
                interrupted = true
                break
            end
            local q = nearest(availableIn(zone), x, y)
            if not q then break end
            complete(q)
            stop.quests[#stop.quests + 1] = q.id
            if q.x then x, y = q.x, q.y end
        end
        if interrupted then
            stop.leave = XP.Fractional(state)
            stop.entry = entryPoint(stop)
            stops[#stops + 1] = stop
            position = zone
            runOnceDungeonNow(false)
            return visitZone(zone, extra, true)
        end
        collectPickups(zone, stop)
        -- Class quests next door are done while in the area, then the zone gets another look in
        -- case the levels gained opened more of it.
        for _ = 1, 3 do
            local errands = {}
            for _, q in ipairs(openClassQuests()) do
                if q.zone ~= zone and inArea(zone, q) then errands[#errands + 1] = q end
            end
            if #errands == 0 then break end
            for _, q in ipairs(errands) do
                if Catalog.Available(catalog, q, done, state.level) then
                    complete(q)
                    stop.quests[#stop.quests + 1] = q.id
                    stop.errands = stop.errands or {}
                    stop.errands[q.id] = q.zone
                end
            end
            while not (stopAtMax and state.level >= XP.MAX_LEVEL) do
                local q = nearest(availableIn(zone), x, y)
                if not q then break end
                complete(q)
                stop.quests[#stop.quests + 1] = q.id
            end
        end
        stop.leave = XP.Fractional(state)
        stop.entry = entryPoint(stop)
        position = zone
        stops[#stops + 1] = stop
    end

    -- Quick look ahead: if the character went to this zone now and did every zone quest whose
    -- level allows, how much of the zone would they finish and how much of it would be grey?
    -- Ignores prerequisites and travel, so it's optimistic, which is fine for ranking.
    local function project(zone)
        local list = {}
        for _, q in ipairs(catalog.byZone[zone] or {}) do
            if q.kind == "zone" and not done[q.id] then list[#list + 1] = q end
        end
        if #list == 0 then return nil end
        table.sort(list, function(a, b)
            if a.req ~= b.req then return a.req < b.req end
            return a.id < b.id
        end)
        local sim = { level = state.level, xp = state.xp }
        local taken, covered, grey, levels = {}, 0, 0, {}
        local progress = true
        while progress do
            progress = false
            for i, q in ipairs(list) do
                if not taken[i] and q.req <= sim.level and not (q.maxLevel and sim.level > q.maxLevel) then
                    taken[i] = true
                    covered = covered + 1
                    if q.level <= XP.GreyLevel(sim.level) then grey = grey + 1 end
                    XP.Gain(sim, XP.QuestReward(q.xp, q.level, sim.level) * (1 + mobXPFactor))
                    progress = true
                end
            end
        end
        for _, q in ipairs(list) do levels[#levels + 1] = q.level end
        return {
            total = #list,
            covered = covered,
            coverage = covered / #list,
            greyShare = covered > 0 and grey / covered or 0,
            median = Util.Median(levels),
        }
    end

    -- Pull toward zones with class quests waiting in or next to them, stronger the longer they've
    -- waited, so the tour goes where they are instead of detouring to them. Set per choice.
    local classPull = {}
    local function classPullOf(zone)
        return classPull[zone] or 0
    end
    local function computeClassPull(candidates)
        classPull = {}
        local open = openClassQuests()
        if #open == 0 then return end
        for _, zone in ipairs(candidates) do
            local pull = 0
            for _, q in ipairs(open) do
                if inArea(zone, q) then
                    pull = pull + 1 + 0.5 * math.min(math.max(state.level - q.req, 0), 6)
                end
            end
            classPull[zone] = math.min(pull, 5)
        end
    end

    -- How good a zone is as the next stop. nil means not a candidate.
    local function scoreZone(zone, ignoreVisitLimit)
        if not ignoreVisitLimit and (visits[zone] or 0) >= visitsPerZone then return nil end
        local available, classHere, pickupsHere = 0, 0, 0
        for _, q in ipairs(catalog.byZone[zone] or {}) do
            if not done[q.id] and Catalog.Available(catalog, q, done, state.level) then
                if q.kind == "zone" then
                    available = available + 1
                elseif q.kind == "class" then
                    classHere = classHere + 1
                end
            end
        end
        if available < (ignoreVisitLimit and 1 or 2) then return nil end
        local p = project(zone)
        if not p then return nil end
        if not ignoreVisitLimit and p.covered < MIN_STOP_QUESTS then return nil end
        -- No stop where most of the work would be grey (grey quests still pay half in Forever,
        -- so without this, dense low zones get swept late). Only the fallback, used when
        -- nothing else qualifies, may still pick one.
        if not ignoreVisitLimit and p.greyShare > MAX_GREY_SHARE then return nil end

        for dungeonId in pairs(flagged) do
            for _, q in ipairs(catalog.byDungeon[dungeonId] or {}) do
                if pickupZone(q) == zone and not pickedUp[q.id] and not done[q.id] and q.req <= state.level + 4 then
                    pickupsHere = pickupsHere + 1
                end
            end
        end

        -- Fewer visits allowed means a zone must be closer to done-able in one go.
        local needed = REQUIRED_COVERAGE[visitsPerZone]
        local score = 3 * p.coverage - 4 * p.greyShare
            - math.max(0, needed - p.coverage) * 10
            + math.min(p.covered / 20, 2)
            + classPullOf(zone)
            + math.min(pickupsHere, 3) * 0.7
            - Geography.TravelCost(position, zone) * 0.8
        -- Zones about to go grey get pushed up so big zones aren't skipped for good.
        if p.median then
            local levelsLeft = p.median + 5 - state.level
            if levelsLeft >= 0 and levelsLeft < 8 then score = score + (8 - levelsLeft) * 0.4 end
        end
        if position then
            score = score - (patternMemory[position .. ">" .. zone] or 0) * patternWeight
        end
        for dungeonId, mode in pairs(flagged) do
            local info = catalog.dungeons[dungeonId]
            if mode == "farm" and info and Tour.Farming(info, state.level)
                and Geography.TravelCost(zone, info.parentZone) <= 2 then
                score = score + 0.5
            end
        end
        return score
    end

    local function chooseZone(ignoreVisitLimit)
        local candidates, scores = {}, {}
        local zones = {}
        for zone in pairs(catalog.byZone) do zones[#zones + 1] = zone end
        computeClassPull(zones)
        for zone in pairs(catalog.byZone) do
            local s = scoreZone(zone, ignoreVisitLimit)
            if s then
                candidates[#candidates + 1] = zone
                scores[zone] = s
            end
        end
        if options.onChoose then options.onChoose(XP.Fractional(state), scores) end
        if #candidates == 0 then return nil end
        table.sort(candidates)
        -- Only zones close to the best are in the running, so variety never means nonsense.
        local best = -math.huge
        for _, z in ipairs(candidates) do best = math.max(best, scores[z]) end
        local window = 2 + variety * 4
        local shortlist = {}
        for _, z in ipairs(candidates) do
            if scores[z] >= best - window then shortlist[#shortlist + 1] = z end
        end
        return Util.SoftmaxPick(shortlist, function(z) return scores[z] end, variety * 4, rng)
    end

    -- Last resort for class quests: the tour is pulled toward them and does them as errands from
    -- the zone next door, but one about to go grey (within two levels) that the tour hasn't
    -- reached becomes a short detour: at most two zones, within two borders.
    local CLASS_TRIP_REACH, CLASS_TRIP_ZONES = 2, 2

    local function classTrip()
        local origin = position
        -- Grey class quests aren't worth a detour; they're still done when passing through.
        local function inReach(q)
            return Geography.TravelCost(origin, q.zone) <= CLASS_TRIP_REACH and state.level - q.level < 6
        end
        local due = false
        for _, q in pairs(catalog.quests) do
            if q.kind == "class" and q.level <= XP.GreyLevel(state.level + 2) and inReach(q)
                and Catalog.Available(catalog, q, done, state.level) then
                due = true
                break
            end
        end
        if not due then return end
        local stop = { kind = "class", arrive = XP.Fractional(state), quests = {}, zones = {} }
        local zonesUsed = {}
        for _ = 1, 30 do
            local list = {}
            for _, q in pairs(catalog.quests) do
                if q.kind == "class" and inReach(q) and (zonesUsed[q.zone] or #stop.zones < CLASS_TRIP_ZONES)
                    and (q.level <= XP.GreyLevel(state.level + 2) or q.zone == position
                        or Geography.AreNeighbours(position, q.zone))
                    and Catalog.Available(catalog, q, done, state.level) then
                    list[#list + 1] = q
                end
            end
            if #list == 0 then break end
            table.sort(list, function(a, b)
                local ca, cb = Geography.TravelCost(position, a.zone), Geography.TravelCost(position, b.zone)
                if ca ~= cb then return ca < cb end
                return a.id < b.id
            end)
            local q = list[1]
            complete(q)
            stop.quests[#stop.quests + 1] = q.id
            if not zonesUsed[q.zone] then
                zonesUsed[q.zone] = true
                stop.zones[#stop.zones + 1] = q.zone
            end
            position = q.zone
        end
        stop.leave = XP.Fractional(state)
        stops[#stops + 1] = stop
    end

    local function runDungeon(dungeonId, info, farm)
        local stop = {
            kind = "dungeon", dungeon = dungeonId, farm = farm or nil, arrive = XP.Fractional(state),
            quests = {}, detours = {},
        }
        for _, q in ipairs(catalog.byDungeon[dungeonId] or {}) do
            if Catalog.Available(catalog, q, done, state.level) then
                if not pickedUp[q.id] then stop.detours[#stop.detours + 1] = q.id end
                complete(q)
                stop.quests[#stop.quests + 1] = q.id
            end
        end
        XP.Gain(state, (XP.ToNextLevel(state.level) or 0) * dungeonRunXP * Tour.RunXPFactor(info, state.level))
        stop.leave = XP.Fractional(state)
        position = info.parentZone
        stops[#stops + 1] = stop
        local ds = dungeonState[dungeonId] or {}
        ds.runs = (ds.runs or 0) + 1
        stop.run = ds.runs
        dungeonState[dungeonId] = ds
    end

    -- "Once" dungeons whose moment has come: not run yet, at or past their best level minus
    -- one, and not grey. With checkOnly, just says whether there are any.
    local function onceDue(dungeonId)
        local info = catalog.dungeons[dungeonId]
        local ds = dungeonState[dungeonId] or {}
        return info and flagged[dungeonId] == "once" and (ds.runs or 0) == 0
            and state.level >= info.best - 1 and XP.GreyLevel(state.level) < info.level
    end
    function runOnceDungeonNow(checkOnly)
        local ids = {}
        for id in pairs(flagged) do
            if onceDue(id) then ids[#ids + 1] = id end
        end
        if checkOnly then return #ids > 0 end
        table.sort(ids)
        for _, id in ipairs(ids) do runDungeon(id, catalog.dungeons[id], false) end
        return #ids > 0
    end

    -- Called after every zone stop: a farmed dungeon gets one run per stop while it's in range.
    local function dungeonsDue()
        local ids = {}
        for id in pairs(flagged) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, dungeonId in ipairs(ids) do
            local mode, info = flagged[dungeonId], catalog.dungeons[dungeonId]
            local ds = dungeonState[dungeonId] or {}
            if info and mode == "once" then
                -- One run at the dungeon's best level; quests open by then are done in it.
                if onceDue(dungeonId) then runDungeon(dungeonId, info, false) end
            elseif info and mode == "farm" and Tour.Farming(info, state.level) then
                runDungeon(dungeonId, info, true)
            end
        end
    end

    -- options.only: simulate a single visit to that zone (with any class errands and a "once"
    -- dungeon that interrupts it) and stop. "Where to next?" uses this to judge each candidate.
    if options.only then
        if #availableIn(options.only) > 0 then visitZone(options.only) end
        return { stops = stops, transitions = transitions, finalLevel = XP.Fractional(state), done = done }
    end

    -- A new character does their own starting zone first, wherever they stand and whatever an
    -- earlier plan locked in; the tour picks up from the level that leaves them at.
    if state.level <= 5 then
        local home = Geography.startZone[catalog.character.raceId]
        if home and #availableIn(home) > 0 then options.currentZone = home end
    end

    -- A zone the player is already part-way through stays the current stop.
    if options.currentZone and #availableIn(options.currentZone) > 0 then
        visitZone(options.currentZone)
        dungeonsDue()
        classTrip()
    end

    while #stops < MAX_STOPS and not (stopAtMax and state.level >= XP.MAX_LEVEL) do
        local zone = chooseZone(false)
        local extra = false
        if not zone then
            zone = chooseZone(true)
            extra = true
        end
        if not zone then
            stops[#stops + 1] = { kind = "gap", arrive = XP.Fractional(state) }
            break
        end
        visitZone(zone, extra)
        dungeonsDue()
        classTrip()
    end

    return {
        stops = stops,
        transitions = transitions,
        finalLevel = XP.Fractional(state),
        done = done,
    }
end
