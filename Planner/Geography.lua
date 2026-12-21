local addonName, ns = ...

-- Which zones touch which, so the planner can prefer short hops. Hand-written from the Classic
-- maps; area IDs are AreaTable IDs as QuestieDB uses them. Forever-only zones without a known
-- place get a neutral travel cost until the game tells us their continent (see SetContinent).
local Geography = {}
ns.Geography = Geography

local KALIMDOR, EASTERN_KINGDOMS = "Kalimdor", "Eastern Kingdoms"

local continentOf = {}
local neighbours = {}

local function link(a, b)
    neighbours[a] = neighbours[a] or {}
    neighbours[b] = neighbours[b] or {}
    neighbours[a][b] = true
    neighbours[b][a] = true
end

local function region(continent, edges)
    for _, edge in ipairs(edges) do
        local a = edge[1]
        continentOf[a] = continent
        for i = 2, #edge do
            continentOf[edge[i]] = continent
            link(a, edge[i])
        end
    end
end

region(KALIMDOR, {
    { 14, 17, 1637 },                 -- Durotar: The Barrens, Orgrimmar
    { 215, 17, 1638 },                -- Mulgore: The Barrens, Thunder Bluff
    { 17, 331, 406, 400, 15 },        -- The Barrens: Ashenvale, Stonetalon, Thousand Needles, Dustwallow
    { 141, 148, 1657 },               -- Teldrassil: Darkshore, Darnassus
    { 148, 331 },                     -- Darkshore: Ashenvale
    { 331, 406, 361, 16, 616 },       -- Ashenvale: Stonetalon, Felwood, Azshara, Mount Hyjal
    { 406, 405 },                     -- Stonetalon: Desolace
    { 405, 357 },                     -- Desolace: Feralas
    { 400, 357, 440 },                -- Thousand Needles: Feralas, Tanaris
    { 440, 490 },                     -- Tanaris: Un'Goro
    { 490, 1377 },                    -- Un'Goro: Silithus
    { 361, 618, 493, 616 },           -- Felwood: Winterspring, Moonglade, Mount Hyjal
    { 618, 493, 616 },                -- Winterspring: Moonglade, Mount Hyjal
    -- Shen'dralas (Forever): on foot from Desolace through the Valley of Bones, the only
    -- neighbour its Warcraft Wiki page lists (read 2026-12-20, https://warcraft.wiki.gg/wiki/Shen%27dralas).
    { 16651, 405 },
})

region(EASTERN_KINGDOMS, {
    { 1, 1537, 38, 11 },              -- Dun Morogh: Ironforge, Loch Modan, Wetlands
    { 38, 11, 3 },                    -- Loch Modan: Wetlands, Badlands
    { 12, 1519, 40, 44, 10 },         -- Elwynn: Stormwind, Westfall, Redridge, Duskwood
    { 40, 10 },                       -- Westfall: Duskwood
    { 44, 10, 46 },                   -- Redridge: Duskwood, Burning Steppes
    { 10, 33, 41 },                   -- Duskwood: Stranglethorn, Deadwind Pass
    { 41, 8 },                        -- Deadwind Pass: Swamp of Sorrows
    { 8, 4 },                         -- Swamp of Sorrows: Blasted Lands
    { 46, 51 },                       -- Burning Steppes: Searing Gorge
    { 51, 3 },                        -- Searing Gorge: Badlands
    { 25, 51, 46 },                   -- Blackrock Mountain: Searing Gorge, Burning Steppes
    -- Riverglades (Forever), per its Warcraft Wiki adjacent-regions table (read 2026-12-20,
    -- https://warcraft.wiki.gg/wiki/Riverglades): Redridge, Badlands, Swamp of Sorrows,
    -- Burning Steppes on foot; its boat to Tanaris counts as any cross-continent trip.
    { 16591, 44, 3, 8, 46 },
    { 11, 45 },                       -- Wetlands: Arathi
    { 45, 267, 47 },                  -- Arathi: Hillsbrad, Hinterlands
    { 267, 36, 130, 47 },             -- Hillsbrad: Alterac, Silverpine, Hinterlands
    { 36, 28 },                       -- Alterac: Western Plaguelands
    { 130, 85 },                      -- Silverpine: Tirisfal
    { 85, 1497, 28 },                 -- Tirisfal: Undercity, Western Plaguelands
    { 28, 139, 47 },                  -- Western Plaguelands: Eastern Plaguelands, Hinterlands
})

-- A city's quests are done while visiting the zone outside its gates.
Geography.cityNeighbour = {
    [1637] = 14,   -- Orgrimmar -> Durotar
    [1638] = 215,  -- Thunder Bluff -> Mulgore
    [1497] = 85,   -- Undercity -> Tirisfal Glades
    [1519] = 12,   -- Stormwind -> Elwynn Forest
    [1537] = 1,    -- Ironforge -> Dun Morogh
    [1657] = 141,  -- Darnassus -> Teldrassil
}

-- Where a fresh plan assumes the character sets out from.
Geography.capital = { Horde = 1637, Alliance = 1519 }   -- Orgrimmar, Stormwind

-- Where each race begins. Skyborne (95, 96) start on Zephras Isle (from QuestieDB's zone notes;
-- unconfirmed in game).
Geography.startZone = {
    [1] = 12, [2] = 14, [3] = 1, [4] = 141, [5] = 85, [6] = 215, [7] = 1, [8] = 14,
    [95] = 16593, [96] = 16593,
}

-- Raids, battlegrounds and non-leveling areas never become tour stops.
Geography.excludedAreas = {
    [3277] = true, [3358] = true, [2597] = true,                 -- battlegrounds
    [16606] = true,                                              -- Darkspear Islands (Forever battleground)
    [1977] = true, [3428] = true, [3429] = true, [3456] = true,  -- ZG, AQ, Naxxramas
    [2717] = true, [2677] = true, [2159] = true,                 -- MC, BWL, Onyxia
    [16597] = true, [16871] = true,                              -- Forever raids: Hyjal Summit, The Barrow Deeps
    [16941] = true,                                              -- Forever's crafting quests
    [2257] = true, [2917] = true, [2918] = true,                 -- Deeprun Tram, PvP halls
}

function Geography.Continent(zone)
    return continentOf[zone]
end

-- Lets the in-game layer fill in zones the table above doesn't know.
function Geography.SetContinent(zone, continent)
    if continent and not continentOf[zone] then continentOf[zone] = continent end
end

local hopCache = {}

-- Number of zone borders between two zones on one continent, or nil when not connected.
local function hops(from, to)
    if from == to then return 0 end
    local key = from * 100000 + to
    if hopCache[key] ~= nil then return hopCache[key] or nil end
    local seen, frontier, depth = { [from] = true }, { from }, 0
    while #frontier > 0 and depth < 12 do
        depth = depth + 1
        local nextFrontier = {}
        for _, zone in ipairs(frontier) do
            for n in pairs(neighbours[zone] or {}) do
                if n == to then
                    hopCache[key] = depth
                    return depth
                end
                if not seen[n] then
                    seen[n] = true
                    nextFrontier[#nextFrontier + 1] = n
                end
            end
        end
        frontier = nextFrontier
    end
    hopCache[key] = false
    return nil
end

-- Zones that need a purchase for anyone but the races that start there. Zephras Isle: "Purchasing
-- at minimum the Heroic pack is required to complete the zone campaign" (Warcraft Wiki,
-- https://warcraft.wiki.gg/wiki/Zephras_Isle, read 2026-12-20). The game's API can't tell an
-- addon whether the pack is owned, so it's a setting.
Geography.packZone = {
    [16593] = { natives = { [95] = true, [96] = true }, setting = "skybornePack" },
}

-- Zones off the continents, reached by airship from a landing that depends on faction.
-- Zephras Isle: "Alliance players will get dropped off at Dalaran in Alterac Mountains, while
-- Horde players land at the Skywatcher Plateau in northwestern Mulgore" (Warcraft Wiki,
-- https://warcraft.wiki.gg/wiki/Zephras_Isle, read 2026-12-20).
Geography.airshipLanding = {
    [16593] = { Alliance = 36, Horde = 215 },
}
local AIRSHIP_COST = 2
local faction

-- The planner sets this from the character so airship zones land on the right side.
function Geography.SetFaction(f)
    faction = f
end

local landCost

-- Rough travel effort between zones: 0 same zone, ~1 per border, 5 for a boat or zeppelin.
function Geography.TravelCost(from, to)
    if not from or from == to then return 0 end
    for _, pair in ipairs({ { from, to }, { to, from } }) do
        local landing = Geography.airshipLanding[pair[1]]
        if landing then
            local land = faction and landing[faction]
            if not land then return 5 end
            return math.min(5, AIRSHIP_COST + landCost(land, pair[2]))
        end
    end
    return landCost(from, to)
end

function landCost(from, to)
    if not from or from == to then return 0 end
    local a, b = continentOf[from], continentOf[to]
    if not a or not b then return 3 end
    if a ~= b then return 5 end
    local h = hops(from, to)
    if not h then return 3 end
    return math.min(h, 4)
end

function Geography.AreNeighbours(a, b)
    return a == b or (neighbours[a] and neighbours[a][b]) or false
end
