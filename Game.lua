local addonName, ns = ...

-- Everything that talks to the game: who the character is, what they've done, saved settings,
-- "where to next?", events and the slash command. The planner itself never touches the WoW API.
local Game = {}
ns.Game = Game

local Util, Next = ns.Util, ns.Next

local catalog
local suggestion          -- the latest "where to next?" result: { pick, others, viable }
local hereCount           -- open quests left where the character stands, for the move-on toast
local turnedIn = {}
local refreshQueued = false

-- Name-Realm. GetRealmName can come back empty in Forever, so try the other realm sources.
local function realmName()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm == "" then realm = GetRealmName() end
    if not realm or realm == "" then realm = select(2, UnitFullName("player")) end
    if realm == "" then realm = nil end
    return realm
end

local function charKey()
    local name, realm = UnitName("player") or "?", realmName()
    if not realm then return name end
    return name .. "-" .. realm
end

local function say(text)
    print("|cff7fbfffSightseer|r: " .. text)
end
Game.Say = say

local function charDB()
    SightseerCharDB = SightseerCharDB or {}
    local db = SightseerCharDB
    db.settings = db.settings or {}
    db.settings.dungeons = db.settings.dungeons or {}
    return db
end

Game.CharDB = charDB
Game.CharKey = charKey

local function accountDB()
    SightseerDB = SightseerDB or {}
    SightseerDB.tours = SightseerDB.tours or {}
    -- Early versions saved "Name-" when the realm came back empty; move those to the full key.
    local key = charKey()
    local old = (UnitName("player") or "?") .. "-"
    if key ~= old and SightseerDB.tours[old] and not SightseerDB.tours[key] then
        SightseerDB.tours[key], SightseerDB.tours[old] = SightseerDB.tours[old], nil
    end
    return SightseerDB
end

function Game.ZoneName(areaId)
    return (areaId and C_Map.GetAreaInfo(areaId)) or ("zone " .. tostring(areaId))
end

local uiMapToArea, areaToUiMap
local function loadMaps()
    if uiMapToArea then return end
    local source = ns.LibQuestieDB.Support.Get("ZoneDB").private.uiMapIdToAreaId
    uiMapToArea, areaToUiMap = loadstring(source)(), {}
    for map, area in pairs(uiMapToArea) do
        if not areaToUiMap[area] or map < areaToUiMap[area] then areaToUiMap[area] = map end
    end
end

-- The world map ID of a zone, for its map art.
function Game.MapForZone(areaId)
    loadMaps()
    return areaToUiMap[areaId]
end

-- The top-level zone the player stands in, as an AreaTable ID.
function Game.CurrentZone()
    local map = C_Map.GetBestMapForUnit("player")
    if not map or not catalog then return nil end
    loadMaps()
    local area = uiMapToArea[map]
    return area and catalog.TopZone(area)
end

local function character()
    local _, classToken = UnitClass("player")
    local _, _, raceId = UnitRace("player")
    local account = accountDB()
    -- A Skyborne character means the account owns the Skyborne Heroic Pack.
    if raceId == 95 or raceId == 96 then account.skybornePack = true end
    return { raceId = raceId, classToken = classToken, faction = UnitFactionGroup("player"),
        skybornePack = account.skybornePack or false }
end

local function completedQuests()
    local done = {}
    for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do done[id] = true end
    -- The completed list can lag a turn-in, so remember this session's turn-ins too.
    for id in pairs(turnedIn) do done[id] = true end
    return done
end

-- Zone-to-zone moves other characters made, so this one can avoid copying them.
local function patternMemory()
    local memory, me = {}, charKey()
    for key, tour in pairs(accountDB().tours) do
        if key ~= me then
            for _, step in ipairs(tour.transitions or {}) do
                memory[step] = (memory[step] or 0) + 1
            end
        end
    end
    return memory
end

function Game.Catalog()
    if not catalog and ns.LibQuestieDB then
        catalog = ns.Catalog.Build(ns.LibQuestieDB, character())
    end
    return catalog
end

-- Account-wide: whether the Skyborne Heroic Pack is owned, which lets other races tour Zephras
-- Isle. Changing it rebuilds the quest catalog.
function Game.SkybornePack()
    return accountDB().skybornePack or false
end

function Game.IsSkyborne()
    local _, _, raceId = UnitRace("player")
    return raceId == 95 or raceId == 96
end

function Game.SetSkybornePack(owned)
    if Game.IsSkyborne() then owned = true end
    accountDB().skybornePack = owned and true or false
    catalog = nil
    suggestion = nil
    Game.Refresh()
end

-- What the pickers and panels need to know about the character right now.
local function currentState()
    local db = charDB()
    local settings = {}
    for k, v in pairs(db.settings) do settings[k] = v end
    settings.patternMemory = patternMemory()
    db.rejected = db.rejected or {}
    return {
        level = UnitLevel("player"),
        xp = UnitXP("player"),
        done = completedQuests(),
        position = Game.CurrentZone(),
        settings = settings,
        rejected = db.rejected,
        offered = db.offered or {},
        seed = Util.HashString(charKey() .. "#" .. (db.clicks or 0)),
    }
end
Game.State = currentState

function Game.Suggestion()
    return suggestion
end

-- What's left for you where you stand.
function Game.Here()
    if not Game.Catalog() then return nil, {} end
    local state = currentState()
    if not state.position then return nil, {} end
    return state.position, Next.Here(catalog, state, state.position)
end

-- Re-judges the saved pick (levels, errands and pointers change as you quest) without picking
-- a new one, and updates the windows.
function Game.Refresh()
    if not Game.Catalog() then return end
    local db = charDB()
    if db.next then
        local state = currentState()
        if state.position == db.next then
            -- You've arrived: the pick is now "here", and the next click starts a fresh round.
            db.rejected = {}
        end
        local info = Next.Evaluate(catalog, db.next, state)
        suggestion = suggestion or { others = {}, viable = 1 }
        suggestion.pick = info
    end
    if ns.Panel then ns.Panel.Refresh() end
    if ns.Options then ns.Options.Refresh() end
end

-- "Where to next?": a new pick. Clicking again passes over the last pick and the zone you're in;
-- once every viable zone has been passed over, the round starts again.
function Game.WhereNext()
    if not Game.Catalog() or InCombatLockdown() then return suggestion end
    local db = charDB()
    db.clicks = (db.clicks or 0) + 1
    db.rejected = db.rejected or {}
    if db.next then db.rejected[db.next] = true end
    local state = currentState()
    local result = Next.Pick(catalog, state)
    if not result.pick and next(db.rejected) then
        db.rejected = {}
        state = currentState()
        result = Next.Pick(catalog, state)
    end
    suggestion = result
    db.next = result.pick and result.pick.zone or nil
    if db.next and state.position then
        -- Remember the move so other characters' picks lean away from it.
        local tour = accountDB().tours[charKey()] or {}
        tour.transitions = tour.transitions or {}
        table.insert(tour.transitions, state.position .. ">" .. db.next)
        while #tour.transitions > 40 do table.remove(tour.transitions, 1) end
        accountDB().tours[charKey()] = tour
    end
    if ns.Panel then ns.Panel.Refresh() end
    if ns.Options then ns.Options.Refresh() end
    return result
end

-- One line on a flagged dungeon, so flagging one always gets an answer.
function Game.DescribeDungeon(id)
    local info, mode = catalog.dungeons[id], charDB().settings.dungeons[id]
    if not mode then return info.name .. ": off." end
    local level = UnitLevel("player")
    local XP = ns.XP
    if info.level <= XP.GreyLevel(level) then
        return string.format("%s: %s, but it's grey for you now.", info.name, mode)
    end
    if mode == "farm" then
        if ns.Tour.Farming(info, level) then
            return string.format("%s: farm. It's in range now; zones near it get a nudge.", info.name)
        end
        return string.format("%s: farm, from about level %d.", info.name, info.low - 1)
    end
    if level >= info.best - 1 then
        return string.format("%s: once. It's at its level now.", info.name)
    end
    return string.format("%s: once, best at about level %d. Pick up its quests on the way (see settings).",
        info.name, info.best)
end

-- Changing a dungeon flag re-picks around it.
function Game.SetDungeonMode(id, mode)
    charDB().settings.dungeons[id] = mode
    if charDB().next then Game.WhereNext() else Game.Refresh() end
end

-- How to get into a zone, for the tour window and the move-on toast. Takes a simulated stop.
function Game.PointerText(stop)
    if not stop then return nil end
    local name = function(id) return ns.LibQuestieDB.Quest.name(id) or ("quest " .. id) end
    local function at(zone, x, y)
        if x and y then return string.format("%s (%.0f, %.0f)", Game.ZoneName(zone), x, y) end
        return Game.ZoneName(zone)
    end
    if stop.breadcrumb then
        local b = stop.breadcrumb
        return string.format("Breadcrumb: \"%s\" from %s, %s", name(b.id), catalog.GiverName(b.giver) or "?", at(b.zone, b.x, b.y))
    end
    if stop.handoff then
        return string.format("Your quest \"%s\" takes you there", name(stop.handoff))
    end
    if stop.entry then
        local e = stop.entry
        return string.format("Head for %s, %s (%d quests)", catalog.GiverName(e.giver) or "?", at(e.zone, e.x, e.y), e.quests)
    end
end

-- Where to pick up a dungeon's quest, and at what level.
function Game.PickupText(id)
    local q = catalog.quests[id]
    if not q then return nil end
    local where = Game.ZoneName(q.startZone or q.zone)
    if q.sx then where = string.format("%s (%.0f, %.0f)", where, q.sx, q.sy) end
    return string.format("%s from %s, %s, level %d+", ns.LibQuestieDB.Quest.name(id) or ("quest " .. id),
        catalog.GiverName(q.giver) or "?", where, q.req)
end

-- A flagged dungeon's quests you haven't done and can still get (now or later), by level.
function Game.DungeonQuests(id)
    local done, list = completedQuests(), {}
    for _, q in ipairs(catalog.byDungeon[id] or {}) do
        if not done[q.id] and not (q.maxLevel and UnitLevel("player") > q.maxLevel) then list[#list + 1] = q end
    end
    table.sort(list, function(a, b)
        if a.req ~= b.req then return a.req < b.req end
        return a.id < b.id
    end)
    return list
end

-- After turn-ins and level-ups: refresh, and when the zone you're in has nothing left for you,
-- pick the next one and (if wanted) pop up the toast.
local function afterProgress()
    local zone, here = Game.Here()
    local before = hereCount
    hereCount = #here
    if zone and before and before > 0 and hereCount == 0 then
        local result = Game.WhereNext()
        if result.pick and charDB().settings.toast ~= false and ns.Toast then
            ns.Toast.MoveOn(zone, result.pick)
        end
        return
    end
    Game.Refresh()
end

local refreshQueued = false
local function queueRefresh()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(1, function()
        refreshQueued = false
        afterProgress()
    end)
end

local function findDungeon(text)
    local id = tonumber(text)
    if id and catalog.dungeons[id] then return id end
    text = text:lower()
    for dungeonId, info in pairs(catalog.dungeons) do
        if info.name:lower():find(text, 1, true) then return dungeonId end
    end
end

local function listDungeons()
    local ids = {}
    for id in pairs(catalog.dungeons) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) return catalog.dungeons[a].best < catalog.dungeons[b].best end)
    local flags = charDB().settings.dungeons
    for _, id in ipairs(ids) do
        local info = catalog.dungeons[id]
        say(string.format("%s: mobs %d-%d%s%s", info.name, info.low, info.high,
            info.hasQuests and "" or ", no quests for you", flags[id] and (" - " .. flags[id]) or ""))
    end
end

local HELP = {
    "/sights - show or hide the Sightseer window",
    "/sights next - where to next? (again for another pick)",
    "/sights variety 0-1 - 0 sticks to the best zone, 1 wanders more",
    "/sights dungeons - list dungeons and their mob levels",
    "/sights dungeon <name> once - one run, at its level",
    "/sights dungeon <name> farm - keep running it while it's at least green",
    "/sights dungeon <name> off - stop (e.g. you got your drops)",
    "/sights options - open the settings",
    "/sights skyborne on|off - whether you own the Skyborne Heroic Pack (lets other races visit Zephras Isle)",
    "/sights toast on|off - a pop-up when the zone you're in is done",
    "/sights minimap on|off - show or hide the minimap button",
}

SLASH_SIGHTSEER1 = "/sightseer"
SLASH_SIGHTSEER2 = "/sights"
SlashCmdList.SIGHTSEER = function(input)
    if not Game.Catalog() then
        say("QuestieDB isn't loaded, so there's nothing to plan with.")
        return
    end
    local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()
    local settings = charDB().settings
    if command == "" then
        ns.Panel.Toggle()
    elseif command == "next" then
        local result = Game.WhereNext()
        if result.pick then
            say("Next: " .. Game.ZoneName(result.pick.zone) .. ". " .. (Game.PointerText(result.pick.first) or ""))
        else
            say("No zone suits your level right now.")
        end
        ns.Panel.Show()
    elseif command == "variety" then
        local v = tonumber(rest)
        if not v or v < 0 or v > 1 then return say("variety must be between 0 and 1") end
        settings.variety = v
        say("Variety set to " .. v .. ".")
        Game.Refresh()
    elseif command == "dungeons" then
        listDungeons()
    elseif command == "dungeon" then
        local name, mode = rest:match("^(.-)%s+(%a+)$")
        mode = mode and mode:lower()
        if not name or (mode ~= "once" and mode ~= "farm" and mode ~= "off") then
            return say("usage: /sights dungeon <name> once|farm|off")
        end
        local id = findDungeon(name)
        if not id then return say("No dungeon matches \"" .. name .. "\". Try /sights dungeons.") end
        Game.SetDungeonMode(id, mode ~= "off" and mode or nil)
        say(Game.DescribeDungeon(id))
    elseif command == "skyborne" then
        rest = rest:lower()
        if rest ~= "on" and rest ~= "off" then
            return say("Skyborne Heroic Pack: " .. (Game.SkybornePack() and "owned" or "not owned") .. ". Use /sights skyborne on or off.")
        end
        if rest == "off" and Game.IsSkyborne() then
            return say("This character is Skyborne, so the pack is owned.")
        end
        Game.SetSkybornePack(rest == "on")
        say("Skyborne Heroic Pack: " .. (rest == "on" and "owned. Zephras Isle can come up." or "not owned. Zephras Isle is left out."))
    elseif command == "options" or command == "config" or command == "settings" then
        ns.Options.Open()
    elseif command == "toast" then
        rest = rest:lower()
        if rest ~= "on" and rest ~= "off" then
            return say("Move-on toast: " .. (settings.toast ~= false and "on" or "off") .. ". Use /sights toast on or off.")
        end
        settings.toast = rest == "on"
        say("Move-on toast " .. rest .. ".")
        if ns.Options then ns.Options.Refresh() end
    elseif command == "minimap" then
        rest = rest:lower()
        if rest ~= "on" and rest ~= "off" then
            return say("Use /sights minimap on or off.")
        end
        ns.Minimap.SetShown(rest == "on")
        say("Minimap button " .. rest .. ".")
    else
        for _, line in ipairs(HELP) do say(line) end
    end
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(self, event, ...)
    if self[event] then self[event](self, ...) end
end)
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("QUEST_TURNED_IN")
frame:RegisterEvent("PLAYER_LEVEL_UP")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
frame:RegisterEvent("ADDON_ACTION_BLOCKED")
frame:RegisterEvent("ADDON_ACTION_FORBIDDEN")

-- Keeps the last few actions the game blocked in Sightseer's name, with the code that ran, in
-- SightseerDB.blocked. The game's own logs don't record them.
local function recordBlocked(event, culprit, action)
    if culprit ~= addonName then return end
    local db = accountDB()
    db.blocked = db.blocked or {}
    table.insert(db.blocked, { event = event, action = action, combat = InCombatLockdown(),
        time = date("%Y-%m-%d %H:%M:%S"), stack = debugstack(3) })
    while #db.blocked > 20 do table.remove(db.blocked, 1) end
end

function frame:ADDON_ACTION_BLOCKED(...) recordBlocked("blocked", ...) end
function frame:ADDON_ACTION_FORBIDDEN(...) recordBlocked("forbidden", ...) end

function frame:PLAYER_LOGIN()
    -- Start counting what's left here, so finishing the zone can be noticed.
    if Game.Catalog() then
        local _, here = Game.Here()
        hereCount = #here
    end
end

function frame:QUEST_TURNED_IN(questId)
    turnedIn[questId] = true
    queueRefresh()
end

function frame:PLAYER_LEVEL_UP()
    queueRefresh()
end

function frame:ZONE_CHANGED_NEW_AREA()
    local _, here = Game.Here()
    hereCount = #here
    queueRefresh()
end
