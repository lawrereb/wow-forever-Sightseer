local addonName, ns = ...

-- Builds one character's quest catalog from QuestieDB: which quests they can do, where each
-- one happens, and how quests depend on each other. Reads only LibQuestieDB, so the same code
-- runs in game and in the offline tools.
local Catalog = {}
ns.Catalog = Catalog

local Util, Geography = ns.Util, ns.Geography

-- Negative zoneOrSort values that mark class quests.
local CLASS_SORT = {
    WARRIOR = -81, SHAMAN = -82, PALADIN = -141, MAGE = -161, ROGUE = -162,
    HUNTER = -261, PRIEST = -262, DRUID = -263, WARLOCK = -61,
}

local REPEATABLE = 1

-- Quest givers whose quests are organic bonuses, not tour objectives: the Stormwind library
-- book hand-ins ("bring back this book you found"). Credited if done, never planned.
local BONUS_GIVERS = {
    [211033] = true, -- Garion Wendell
    [5497] = true,   -- Jennea Cannon
}

local function givenByBonusNpc(startedBy)
    for _, npc in ipairs(startedBy and startedBy[1] or {}) do
        if BONUS_GIVERS[npc] then return true end
    end
    return false
end

-- QuestieDB returns 0 for an absent numeric field.
local function set(value)
    if value == nil or value == 0 then return nil end
    return value
end

-- character = { raceId, classToken, faction = "Horde"|"Alliance" }
function Catalog.Build(LibQuestieDB, character)
    local Q, Npc, Obj, Item = LibQuestieDB.Quest, LibQuestieDB.Npc, LibQuestieDB.Object, LibQuestieDB.Item
    local zoneDB = LibQuestieDB.Support.Get("ZoneDB")
    local parentOf = loadstring(zoneDB.private.subZoneToParentZone)()
    local dungeons = zoneDB.private.dungeons
    local questXP = LibQuestieDB.Support.Get("QuestXP").db

    local raceBit = LibQuestieDB.Enum.raceMaskById[character.raceId]
    local classBit = LibQuestieDB.Enum.classKeys[character.classToken]
    local classSort = CLASS_SORT[character.classToken]
    local factionLetter = character.faction == "Horde" and "H" or "A"
    assert(raceBit and classBit, "Sightseer: unknown race or class")

    -- Dungeons that share a name (Dire Maul's wings) become one entry under the lowest ID.
    local canonical = {}
    for id, entry in pairs(dungeons) do
        if not Geography.excludedAreas[id] then
            local name = entry[1]
            if not canonical[name] or id < canonical[name] then canonical[name] = id end
        end
    end
    local dungeonOfArea = {}
    for id, entry in pairs(dungeons) do
        if not Geography.excludedAreas[id] then
            local main = canonical[entry[1]]
            dungeonOfArea[id] = main
            for _, alt in ipairs(entry[2] or {}) do dungeonOfArea[alt] = main end
        end
    end

    local function topZone(zone)
        local guard = 0
        while parentOf[zone] and guard < 6 do
            zone = parentOf[zone]
            guard = guard + 1
        end
        return zone
    end

    -- First spawn of a set of spawns, as zone and coordinates.
    local function firstSpawn(spawns)
        if not spawns then return nil end
        local bestZone, bestPoint
        for zone, points in pairs(spawns) do
            if points[1] and points[1][1] and points[1][1] >= 0 and (not bestZone or zone < bestZone) then
                bestZone, bestPoint = zone, points[1]
            end
        end
        if bestZone then return topZone(bestZone), bestPoint[1], bestPoint[2] end
    end

    local function npcFriendly(id)
        local f = Npc.friendlyToFaction(id)
        return f == nil or f:find(factionLetter, 1, true) ~= nil
    end

    -- Where a quest starts, and whether our faction can take it.
    local function starter(id)
        local by = Q.startedBy(id) or {}
        local npcs, objects, items = by[1], by[2], by[3]
        local anyNpc, friendly = false, false
        for _, npc in ipairs(npcs or {}) do
            anyNpc = true
            if npcFriendly(npc) then
                friendly = true
                local zone, x, y = firstSpawn(Npc.spawns(npc))
                if zone then return true, zone, x, y, { kind = "npc", id = npc } end
            end
        end
        for _, object in ipairs(objects or {}) do
            local zone, x, y = firstSpawn(Obj.spawns(object))
            if zone then return true, zone, x, y, { kind = "object", id = object } end
        end
        for _, item in ipairs(items or {}) do
            for _, npc in ipairs(Item.npcDrops(item) or {}) do
                local zone, x, y = firstSpawn(Npc.spawns(npc))
                if zone then return true, zone, x, y, { kind = "item", id = item } end
            end
            for _, object in ipairs(Item.objectDrops(item) or {}) do
                local zone, x, y = firstSpawn(Obj.spawns(object))
                if zone then return true, zone, x, y, { kind = "item", id = item } end
            end
        end
        if anyNpc and not friendly then return false end
        return true
    end

    local function finisherZone(id)
        local by = Q.finishedBy(id) or {}
        for _, npc in ipairs(by[1] or {}) do
            local zone, x, y = firstSpawn(Npc.spawns(npc))
            if zone then return zone, x, y end
        end
        for _, object in ipairs(by[2] or {}) do
            local zone, x, y = firstSpawn(Obj.spawns(object))
            if zone then return zone, x, y end
        end
    end

    -- The zone most objective targets live in: where a class quest actually sends you.
    local function objectiveZone(id)
        local objectives = Q.objectives(id)
        if not objectives then return nil end
        local votes = {}
        local function vote(spawns)
            for zone in pairs(spawns or {}) do
                local top = topZone(zone)
                votes[top] = (votes[top] or 0) + 1
            end
        end
        for _, o in ipairs(objectives[1] or {}) do vote(Npc.spawns(o[1])) end
        for _, o in ipairs(objectives[2] or {}) do vote(Obj.spawns(o[1])) end
        for _, o in ipairs(objectives[3] or {}) do
            for _, npc in ipairs(Item.npcDrops(o[1]) or {}) do vote(Npc.spawns(npc)) end
            for _, object in ipairs(Item.objectDrops(o[1]) or {}) do vote(Obj.spawns(object)) end
        end
        for _, o in ipairs(objectives[5] or {}) do
            for _, npc in ipairs(o[1] or {}) do vote(Npc.spawns(npc)) end
        end
        local best, bestVotes
        for zone, n in pairs(votes) do
            if not bestVotes or n > bestVotes or (n == bestVotes and zone < best) then best, bestVotes = zone, n end
        end
        return best
    end

    local function hasObjectives(id)
        local objectives = Q.objectives(id)
        if not objectives then return false end
        for i = 1, 6 do
            if objectives[i] and next(objectives[i]) then return true end
        end
        return false
    end

    local quests, excluded = {}, {}
    local xpByLevel = {}
    local breadcrumbs = {}

    for _, id in ipairs(Q.GetAllIds()) do
        local reason
        local sort = Q.zoneOrSort(id) or 0
        if not Util.HasBit(Q.requiredRaces(id), raceBit) then
            reason = "race"
        elseif not Util.HasBit(Q.requiredClasses(id), classBit) then
            reason = "class"
        elseif (Q.specialFlags(id) or 0) % 2 == REPEATABLE then
            reason = "repeatable"
        elseif (Q.questLevel(id) or 0) >= 60 and (Q.requiredLevel(id) or 1) <= 10 then
            -- Level-60 quests open at level 1 are reward claims (e.g. Legacy Rewards).
            reason = "claim"
        elseif givenByBonusNpc(Q.startedBy(id)) then
            reason = "bonus"
        elseif set(Q.breadcrumbForQuestId(id)) then
            reason = "breadcrumb"
        elseif Q.requiredSkill(id) or Q.requiredMinRep(id) or set(Q.requiredSpell(id))
            or set(Q.requiredSpecialization(id)) or Q.requiredRanks(id) then
            reason = "requirement"
        elseif set(Q.parentQuest(id)) or set(Q.availableStartingWith(id)) then
            reason = "subquest"
        elseif sort < 0 and sort ~= classSort then
            reason = "sort"
        elseif sort > 0 and Geography.excludedAreas[topZone(sort)] then
            reason = "area"
        end

        local ok, startZone, sx, sy, giver
        if not reason then
            ok, startZone, sx, sy, giver = starter(id)
            if not ok then reason = "faction" end
        elseif reason == "breadcrumb" then
            -- Not planned as quests, but kept as pointers into the zone their target quest is in.
            local bok, bzone, bx, by, bgiver = starter(id)
            if bok and bzone then
                breadcrumbs[#breadcrumbs + 1] = {
                    id = id, target = Q.breadcrumbForQuestId(id), req = Q.requiredLevel(id) or 1,
                    maxLevel = set(Q.requiredMaxLevel(id)), startZone = bzone, x = bx, y = by, giver = bgiver,
                }
            end
        end

        if reason then
            excluded[id] = reason
        else
            local q = {
                id = id,
                req = Q.requiredLevel(id) or 1,
                maxLevel = set(Q.requiredMaxLevel(id)),
                preGroup = Q.preQuestGroup(id),
                preSingle = Q.preQuestSingle(id),
                exclusive = Q.exclusiveTo(id),
                next = set(Q.nextQuestInChain(id)),
                startZone = startZone, x = sx, y = sy, giver = giver,
                sx = sx, sy = sy, finishZone = finisherZone(id),
            }
            local level = Q.questLevel(id) or 0
            if level <= 0 then level = math.max(q.req, 1) end
            q.level = level
            local row = questXP[id]
            q.xp = row and row[2] or 0
            if q.xp > 0 then
                xpByLevel[level] = xpByLevel[level] or {}
                table.insert(xpByLevel[level], q.xp)
            end

            if sort == classSort then
                q.kind = "class"
                local zone = objectiveZone(id) or finisherZone(id) or startZone
                -- A city or dungeon target means a trip to the zone it sits in.
                if zone and dungeonOfArea[zone] then zone = topZone(dungeons[dungeonOfArea[zone]][3]) end
                if zone and Geography.cityNeighbour[zone] then zone = Geography.cityNeighbour[zone] end
                q.zone = zone
            elseif dungeonOfArea[sort] then
                q.kind = "dungeon"
                q.dungeon = dungeonOfArea[sort]
                q.zone = startZone
            else
                local zone = topZone(sort)
                if dungeonOfArea[zone] then
                    q.kind = "dungeon"
                    q.dungeon = dungeonOfArea[zone]
                    q.zone = startZone
                elseif Geography.cityNeighbour[zone] then
                    -- City quests are errands done from the zone outside the gates, unless the
                    -- work is elsewhere: then they belong to the zone (or dungeon) where it is.
                    local work = hasObjectives(id) and objectiveZone(id)
                    if hasObjectives(id) and not work then
                        q.zone = nil
                    elseif work and dungeonOfArea[work] then
                        q.kind = "dungeon"
                        q.dungeon = dungeonOfArea[work]
                        q.zone = startZone
                    elseif work and work ~= zone and work ~= Geography.cityNeighbour[zone] then
                        q.kind = "zone"
                        q.zone = Geography.cityNeighbour[work] or work
                    else
                        q.kind = "city"
                        q.city = zone
                        q.zone = Geography.cityNeighbour[zone]
                    end
                else
                    q.kind = "zone"
                    q.zone = zone
                end
            end
            if q.zone and q.kind ~= "class" and startZone ~= q.zone then
                -- Coordinates only help ordering inside the quest's own zone.
                local fz, fx, fy = finisherZone(id)
                if fz == q.zone then q.x, q.y = fx, fy else q.x, q.y = nil, nil end
            end
            local pack = q.zone and Geography.packZone[q.zone]
            -- Zone 0 holds unfinished and placeholder quests ("REUSE ME", "<NYI>").
            if not q.zone or q.zone == 0 then
                excluded[id] = "nowhere"
            elseif pack and not pack.natives[character.raceId] and not character[pack.setting] then
                excluded[id] = "pack"
            else
                quests[id] = q
            end
        end
    end

    -- Quests missing from QuestXP get the median reward of quests at their level.
    local medianXP = {}
    for level, list in pairs(xpByLevel) do medianXP[level] = Util.Median(list) end
    for _, q in pairs(quests) do
        if q.xp == 0 then
            local guess
            for d = 0, 5 do
                guess = medianXP[q.level - d] or medianXP[q.level + d]
                if guess then break end
            end
            q.xp, q.xpEstimated = guess or 0, true
        end
    end

    -- Index by zone and dungeon.
    local byZone, byDungeon = {}, {}
    for _, q in pairs(quests) do
        if q.kind == "dungeon" then
            byDungeon[q.dungeon] = byDungeon[q.dungeon] or {}
            table.insert(byDungeon[q.dungeon], q)
        else
            byZone[q.zone] = byZone[q.zone] or {}
            table.insert(byZone[q.zone], q)
        end
    end
    local function byId(a, b) return a.id < b.id end
    for _, list in pairs(byZone) do table.sort(list, byId) end
    for _, list in pairs(byDungeon) do table.sort(list, byId) end

    -- Mob levels inside each dungeon, from NPC spawns. Level 1-4 entries are critters and
    -- friendly NPCs, so they're left out.
    local mobLevels = {}
    for _, npc in ipairs(Npc.GetAllIds()) do
        local spawns = Npc.spawns(npc)
        if spawns then
            for area in pairs(spawns) do
                local d = dungeonOfArea[area]
                if d then
                    local level = Npc.maxLevel(npc) or Npc.minLevel(npc)
                    if level and level >= 5 and level <= 63 then
                        mobLevels[d] = mobLevels[d] or {}
                        table.insert(mobLevels[d], level)
                    end
                end
            end
        end
    end

    -- Split dungeons with wings: each wing becomes its own dungeon, and each quest moves to the
    -- wing it needs. Kill targets in several wings mean the last of them; an item that drops in
    -- several wings can come from any, so the one nearest the quest's level; no evidence at all
    -- also means the nearest by level.
    local wingInfo = {}
    for dungeonId, wings in pairs(ns.Wings or {}) do
        if byDungeon[dungeonId] or dungeons[dungeonId] then
            local wingOfNpc, wingOfObject = {}, {}
            for _, wing in ipairs(wings) do
                local levels = {}
                for _, npc in ipairs(wing.npcs or {}) do
                    wingOfNpc[npc] = wing
                    local level = Npc.maxLevel(npc) or Npc.minLevel(npc)
                    if level and level >= 5 then levels[#levels + 1] = level end
                end
                for _, object in ipairs(wing.objects or {}) do wingOfObject[object] = wing end
                table.sort(levels)
                wing.levels = levels
                wing.level = Util.Percentile(levels, 0.5)
            end
            local function nearest(candidates, level)
                local best
                for _, wing in ipairs(candidates) do
                    if wing.level and (not best or math.abs(wing.level - level) < math.abs(best.level - level)) then
                        best = wing
                    end
                end
                return best
            end
            local function highest(candidates)
                local best
                for _, wing in ipairs(candidates) do
                    if wing.level and (not best or wing.level > best.level) then best = wing end
                end
                return best
            end
            local function placeQuest(q)
                local objectives = Q.objectives(q.id) or {}
                local kills, sources = {}, {}
                for _, o in ipairs(objectives[1] or {}) do kills[#kills + 1] = wingOfNpc[o[1]] end
                for _, o in ipairs(objectives[5] or {}) do
                    for _, npc in ipairs(o[1] or {}) do kills[#kills + 1] = wingOfNpc[npc] end
                end
                for _, o in ipairs(objectives[2] or {}) do sources[#sources + 1] = wingOfObject[o[1]] end
                for _, o in ipairs(objectives[3] or {}) do
                    for _, npc in ipairs(Item.npcDrops(o[1]) or {}) do sources[#sources + 1] = wingOfNpc[npc] end
                    for _, object in ipairs(Item.objectDrops(o[1]) or {}) do sources[#sources + 1] = wingOfObject[object] end
                end
                if #kills > 0 then return highest(kills) end
                if #sources > 0 then return nearest(sources, q.level) end
                return nearest(wings, q.level)
            end
            -- Take the list out first: one wing reuses the dungeon's own ID.
            local unsplit = byDungeon[dungeonId] or {}
            byDungeon[dungeonId] = nil
            for _, q in ipairs(unsplit) do
                local wing = placeQuest(q)
                q.dungeon = wing.id
                byDungeon[wing.id] = byDungeon[wing.id] or {}
                table.insert(byDungeon[wing.id], q)
            end
            for _, wing in ipairs(wings) do
                if byDungeon[wing.id] then table.sort(byDungeon[wing.id], byId) end
                wingInfo[wing.id] = { wing = wing, parent = dungeonId }
            end
            canonical[dungeons[dungeonId][1]] = nil
        end
    end

    local dungeonInfo = {}
    local function describe(id, name, parentArea, mobs)
        local questLevels = {}
        for _, q in ipairs(byDungeon[id] or {}) do questLevels[#questLevels + 1] = q.level end
        table.sort(questLevels)
        local published = ns.PublishedLevels and ns.PublishedLevels[id]
        -- A published range beats the few creature levels traces caught inside these instances.
        if published then
            local low, high = published[1], published[2]
            dungeonInfo[id] = {
                id = id,
                name = name,
                parentZone = topZone(parentArea),
                hasQuests = #questLevels > 0,
                level = math.floor((low + high) / 2),
                low = low,
                high = high,
                best = #questLevels > 0 and Util.Percentile(questLevels, 0.5) or math.floor((low + high) / 2),
                levelSource = published[3],
            }
            return
        end
        -- Too few mob levels to trust and nothing published: fall back to the quest levels.
        if #mobs < 2 then mobs = questLevels end
        if #mobs == 0 then return end
        dungeonInfo[id] = {
            id = id,
            name = name,
            parentZone = topZone(parentArea),
            hasQuests = #questLevels > 0,
            -- Typical mob level, used to judge the dungeon's colour for the character.
            level = Util.Percentile(mobs, 0.5),
            low = Util.Percentile(mobs, 0.1),
            high = Util.Percentile(mobs, 0.9),
            -- Best level for a single quest run.
            best = Util.Percentile(#questLevels > 0 and questLevels or mobs, 0.5),
        }
    end
    for id, entry in pairs(wingInfo) do
        describe(id, entry.wing.name, dungeons[entry.parent][3], entry.wing.levels)
    end
    for name, id in pairs(canonical) do
        local mobs = mobLevels[id] or {}
        table.sort(mobs)
        if #mobs < 5 then mobs = {} end
        describe(id, name, dungeons[id][3], mobs)
    end

    return {
        quests = quests,
        excluded = excluded,
        byZone = byZone,
        byDungeon = byDungeon,
        dungeons = dungeonInfo,
        character = character,
        TopZone = topZone,
        breadcrumbs = breadcrumbs,
        -- Name of whoever gives a quest: an NPC, an object, or an item that drops.
        GiverName = function(giver)
            if not giver then return nil end
            if giver.kind == "npc" then return Npc.name(giver.id) end
            if giver.kind == "object" then return Obj.name(giver.id) end
            local name = Item.name(giver.id)
            return name and (name .. " (dropped item)")
        end,
    }
end

-- Prerequisites of quest q are met given the done set (quest id -> true).
function Catalog.PrereqsMet(catalog, q, done)
    if q.preGroup then
        for _, pre in ipairs(q.preGroup) do
            if not done[pre] and catalog.excluded[pre] ~= "breadcrumb" then return false end
        end
    end
    if q.preSingle then
        local any = false
        for _, pre in ipairs(q.preSingle) do
            if done[pre] or catalog.excluded[pre] == "breadcrumb" then any = true break end
        end
        if not any then return false end
    end
    if q.exclusive then
        for _, other in ipairs(q.exclusive) do
            if done[other] then return false end
        end
    end
    if q.next and done[q.next] then return false end
    return true
end

-- Can quest q be accepted right now?
function Catalog.Available(catalog, q, done, level)
    if done[q.id] or q.req > level then return false end
    if q.maxLevel and q.maxLevel > 0 and level > q.maxLevel then return false end
    return Catalog.PrereqsMet(catalog, q, done)
end
