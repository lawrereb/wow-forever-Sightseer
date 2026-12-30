local addonName, ns = ...

-- "Where to next?": picks one zone that suits the character's level right now, partly at random,
-- favouring zones in or next to where open and upcoming class quests send them. Each candidate
-- is judged by simulating one visit with the tour planner (Tour.Plan with `only`), so class
-- errands, call-to-arms pointers and dungeon pickups come with the pick. Travel only breaks ties:
-- the point is not to take the same road every time.
local Util, Geography, XP, Catalog, Tour = ns.Util, ns.Geography, ns.XP, ns.Catalog, ns.Tour

local Next = {}
ns.Next = Next

Next.MIN_QUESTS = 6           -- a zone needs this many quests for you to be worth going to
Next.MAX_GREY_SHARE = 0.5     -- and no more than half of them grey
Next.CLASS_LOOKAHEAD = 3      -- class quests opening within this many levels count
local TRAVEL_WEIGHT = 0.1
local PATTERN_WEIGHT = 0.7

local function isGrey(q, level)
    return q.level <= XP.GreyLevel(math.floor(level))
end

-- Class quests open now or within a few levels, not grey, prerequisites met.
function Next.ClassQuestsSoon(catalog, state)
    local list = {}
    for _, q in pairs(catalog.quests) do
        if q.kind == "class" and not state.done[q.id] and q.req <= state.level + Next.CLASS_LOOKAHEAD
            and not isGrey(q, state.level) and not (q.maxLevel and state.level > q.maxLevel)
            and Catalog.PrereqsMet(catalog, q, state.done) then
            list[#list + 1] = q
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

-- What's left for you in a zone: open, non-grey zone and class quests there.
function Next.Here(catalog, state, zone)
    local list = {}
    for _, q in ipairs(catalog.byZone[zone] or {}) do
        if (q.kind == "zone" or q.kind == "class") and not isGrey(q, state.level)
            and Catalog.Available(catalog, q, state.done, state.level) then
            list[#list + 1] = q
        end
    end
    table.sort(list, function(a, b)
        if a.req ~= b.req then return a.req < b.req end
        return a.id < b.id
    end)
    return list
end

-- Simulates one visit to the zone and summarises it.
function Next.Evaluate(catalog, zone, state)
    local settings = {}
    for k, v in pairs(state.settings or {}) do settings[k] = v end
    settings.visitsPerZone = 1   -- a pick is the whole zone in one go
    local sim = Tour.Plan(catalog, {
        level = state.level, xp = state.xp, done = state.done, position = state.position,
        only = zone, seed = 1, settings = settings,
    })
    local info = { zone = zone, quests = {}, errands = {}, pickups = {}, runs = {}, grey = 0, zoneQuests = 0 }
    for _, stop in ipairs(sim.stops) do
        if stop.kind == "zone" then
            info.first = info.first or stop
            info.arrive = info.arrive or stop.arrive
            info.leave = stop.leave
            for _, id in ipairs(stop.quests) do
                local q = catalog.quests[id]
                info.quests[#info.quests + 1] = id
                if stop.errands and stop.errands[id] then
                    info.errands[#info.errands + 1] = id
                elseif q.kind == "zone" then
                    info.zoneQuests = info.zoneQuests + 1
                    if isGrey(q, stop.arrive) then info.grey = info.grey + 1 end
                end
            end
            for _, id in ipairs(stop.pickups or {}) do info.pickups[#info.pickups + 1] = id end
        elseif stop.kind == "dungeon" then
            info.runs[#info.runs + 1] = stop.dungeon
        end
    end
    info.greyShare = info.zoneQuests > 0 and info.grey / info.zoneQuests or 1
    info.viable = info.zoneQuests >= Next.MIN_QUESTS and info.greyShare <= Next.MAX_GREY_SHARE
    return info
end

local function score(catalog, info, state, soon)
    local zone = info.zone
    local s = math.min(info.zoneQuests / 12, 2) + 2 * (1 - info.greyShare)
    -- Class quests open now or soon: be in the area when they come up. Each destination zone
    -- counts once (a class chain is one trip), more if it's this zone than if it's next door.
    local inZone, nextDoor = false, {}
    for _, q in ipairs(soon) do
        if q.zone == zone then
            inZone = true
        elseif Geography.AreNeighbours(zone, q.zone) then
            nextDoor[q.zone] = true
        end
    end
    local neighbours = 0
    for _ in pairs(nextDoor) do neighbours = neighbours + 1 end
    s = s + (inZone and 1.5 or 0) + math.min(neighbours, 2) * 0.8
    s = s + math.min(#info.pickups, 3) * 0.5
    for dungeonId, mode in pairs((state.settings or {}).dungeons or {}) do
        local d = catalog.dungeons[dungeonId]
        if mode == "farm" and d and Tour.Farming(d, state.level) and Geography.TravelCost(zone, d.parentZone) <= 2 then
            s = s + 0.7
        end
    end
    if state.position then
        s = s - Geography.TravelCost(state.position, zone) * TRAVEL_WEIGHT
        local memory = (state.settings or {}).patternMemory or {}
        s = s - (memory[state.position .. ">" .. zone] or 0) * PATTERN_WEIGHT
    end
    return s
end

-- state = { level, xp, done = {id = true}, position = zoneId?, settings = { variety, dungeons,
--           patternMemory }, rejected = {zoneId = true}, seed }
-- Returns { pick = info?, others = {info, ...}, viable = n }.
function Next.Pick(catalog, state)
    Geography.SetFaction(catalog.character.faction)
    local rng = Util.NewRNG(state.seed or 1)
    local variety = (state.settings or {}).variety or 0.5
    local rejected = state.rejected or {}
    local soon = Next.ClassQuestsSoon(catalog, state)

    -- A new character does their own starting zone first.
    if state.level <= 5 then
        local home = Geography.startZone[catalog.character.raceId]
        if home and not rejected[home] and #Next.Here(catalog, state, home) > 0 then
            local info = Next.Evaluate(catalog, home, state)
            return { pick = info, others = {}, viable = 1 }
        end
    end

    -- Other races' starting zones are a last resort: picked only when no other zone fits at all
    -- (not merely because the others were passed over this round).
    local home = Geography.startZone[catalog.character.raceId]
    local otherStart = {}
    for _, zone in pairs(Geography.startZone) do
        if zone ~= home then otherStart[zone] = true end
    end

    local candidates, fallback, passedOver = {}, {}, false
    for zone, list in pairs(catalog.byZone) do
        if rejected[zone] and not otherStart[zone] then passedOver = true end
        if zone ~= state.position and not rejected[zone] then
            -- Cheap filter before simulating: enough open, non-grey zone quests right now.
            local open = 0
            for _, q in ipairs(list) do
                if q.kind == "zone" and not isGrey(q, state.level)
                    and Catalog.Available(catalog, q, state.done, state.level) then
                    open = open + 1
                end
            end
            if open >= Next.MIN_QUESTS / 2 then
                local info = Next.Evaluate(catalog, zone, state)
                if info.viable then
                    info.score = score(catalog, info, state, soon)
                    local list = otherStart[zone] and fallback or candidates
                    list[#list + 1] = info
                end
            end
        end
    end
    if #candidates == 0 and not passedOver then candidates = fallback end
    table.sort(candidates, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.zone < b.zone
    end)
    if #candidates == 0 then return { others = {}, viable = 0 } end

    local temperature = 0.4 + variety * 2.4
    local pick = Util.SoftmaxPick(candidates, function(c) return c.score end, temperature, rng)
    local others = {}
    for _, c in ipairs(candidates) do
        if c ~= pick and #others < 2 then others[#others + 1] = c end
    end
    return { pick = pick, others = others, viable = #candidates }
end

-- "Once" dungeons at their level now: run at least at best - 1, not grey, not offered before.
function Next.DungeonsDue(catalog, state)
    local due = {}
    for dungeonId, mode in pairs((state.settings or {}).dungeons or {}) do
        local d = catalog.dungeons[dungeonId]
        if d and mode == "once" and not (state.offered or {})[dungeonId]
            and state.level >= d.best - 1 and XP.GreyLevel(state.level) < d.level then
            due[#due + 1] = dungeonId
        elseif d and mode == "farm" and Tour.Farming(d, state.level) then
            due[#due + 1] = dungeonId
        end
    end
    table.sort(due)
    return due
end
