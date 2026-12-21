local addonName, ns = ...

-- Everything that talks to the game: who the character is, what they've done, saved settings,
-- events and the slash command. The planner itself never touches the WoW API.
local Game = {}
ns.Game = Game

local Util, Tour = ns.Util, ns.Tour

local catalog, plan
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

local uiMapToArea
-- The top-level zone the player stands in, as an AreaTable ID.
function Game.CurrentZone()
    local map = C_Map.GetBestMapForUnit("player")
    if not map or not catalog then return nil end
    if not uiMapToArea then
        local source = ns.LibQuestieDB.Support.Get("ZoneDB").private.uiMapIdToAreaId
        uiMapToArea = loadstring(source)()
    end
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

-- Zone-to-zone steps other characters' tours took, so this one can avoid copying them.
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
    Game.Replan()
end

-- One line on what the plan does with a dungeon, so flagging one always gets an answer.
function Game.DescribeDungeon(id)
    local info, mode = catalog.dungeons[id], charDB().settings.dungeons[id]
    if not mode then return info.name .. ": off." end
    local runs, first = 0, nil
    for i, stop in ipairs(plan and plan.stops or {}) do
        if stop.kind == "dungeon" and stop.dungeon == id then
            runs = runs + 1
            first = first or { index = i, level = stop.arrive }
        end
    end
    if runs == 0 then
        return string.format("%s: %s, but it's grey for you, so no runs are planned.", info.name, mode)
    end
    local when = first.index == 1 and "now" or string.format("at about level %.0f (stop %d)", first.level, first.index)
    if mode == "farm" then
        return string.format("%s: farm, %d runs planned, the first %s.", info.name, runs, when)
    end
    return string.format("%s: once, planned %s.", info.name, when)
end

-- A new route: the next draw of this character's seed, planned fresh from the capital.
function Game.NewPlan()
    local db = charDB()
    db.reroll = (db.reroll or 0) + 1
    Game.Replan("fresh")
end

-- Changing a dungeon flag redraws the whole route around it, from where you stand.
function Game.SetDungeonMode(id, mode)
    charDB().settings.dungeons[id] = mode
    Game.Replan("rebuild")
end

-- How to get into a stop's zone, for the tour window and the move-on toast.
function Game.PointerText(stop)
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

-- Where to pick up a flagged dungeon's quests, and at what level.
function Game.PickupText(id)
    local q = catalog.quests[id]
    if not q then return nil end
    local where = Game.ZoneName(q.startZone or q.zone)
    if q.sx then where = string.format("%s (%.0f, %.0f)", where, q.sx, q.sy) end
    return string.format("%s from %s, %s, level %d+", ns.LibQuestieDB.Quest.name(id) or ("quest " .. id),
        catalog.GiverName(q.giver) or "?", where, q.req)
end

function Game.Plan()
    return plan
end

-- mode:
--   nil       normal: from where you stand, keeping the zone you're part-way through.
--   "rebuild" from where you stand, but the whole route is redrawn (e.g. after a dungeon flag).
--   "fresh"   from your level and finished quests only, setting out from the faction capital
--             (also accepts true), so alts in the same spot don't get pulled the same way.
-- reason "event" marks replans after turn-ins and level-ups, which can raise the move-on toast.
function Game.Replan(mode, reason)
    if not Game.Catalog() or InCombatLockdown() then return plan end
    local fresh = mode == true or mode == "fresh"
    local rebuild = fresh or mode == "rebuild"
    local db = charDB()
    local before = db.currentZone
    local settings = {}
    for k, v in pairs(db.settings) do settings[k] = v end
    settings.patternMemory = patternMemory()
    plan = Tour.Plan(catalog, {
        level = UnitLevel("player"),
        xp = UnitXP("player"),
        done = completedQuests(),
        -- Each reroll gives the character a new seed, so a fresh plan can be redrawn.
        seed = Util.HashString(charKey() .. "#" .. (db.reroll or 0)),
        position = fresh and ns.Geography.capital[catalog.character.faction] or Game.CurrentZone(),
        currentZone = not rebuild and db.currentZone or nil,
        settings = settings,
    })
    -- Keep the first zone as the current stop so the tour doesn't flip while you're in it.
    db.currentZone = nil
    for _, stop in ipairs(plan.stops) do
        if stop.kind == "zone" then
            db.currentZone = stop.zone
            break
        end
    end
    accountDB().tours[charKey()] = { transitions = plan.transitions }
    -- The zone you were in is done when the tour has moved its first stop elsewhere.
    if reason == "event" and before and plan.stops[1] and plan.stops[1].zone ~= before
        and db.settings.toast ~= false and ns.Toast then
        ns.Toast.MoveOn(before, plan.stops[1])
    end
    if ns.Panel then ns.Panel.Refresh() end
    if ns.Options then ns.Options.Refresh() end
    return plan
end

local function queueRefresh()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(1, function()
        refreshQueued = false
        -- Replan when the window is open, or in the background when the move-on toast is wanted.
        if (ns.Panel and ns.Panel.IsShown()) or charDB().settings.toast ~= false then
            Game.Replan(nil, "event")
        end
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
    "/sights - show or hide the tour",
    "/sights visits 1-3 - how many trips a zone may take",
    "/sights variety 0-1 - 0 sticks to the best zone, 1 wanders more",
    "/sights dungeons - list dungeons and their mob levels",
    "/sights dungeon <name> once - one run, timed for its quests",
    "/sights dungeon <name> farm - a run every stop until it's grey for you",
    "/sights dungeon <name> off - stop planning it (e.g. you got your drops)",
    "/sights options - open the settings window",
    "/sights skyborne on|off - whether you own the Skyborne Heroic Pack (lets other races tour Zephras Isle)",
    "/sights skip - move on from the current zone",
    "/sights new - a new route from your level and finished quests, setting out from your capital",
    "/sights toast on|off - a pop-up when it's time to move to the next zone",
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
    elseif command == "visits" then
        local n = tonumber(rest)
        if not n or n < 1 or n > 3 then return say("visits must be 1, 2 or 3") end
        settings.visitsPerZone = math.floor(n)
        say("Zones may take " .. settings.visitsPerZone .. " visit(s).")
        Game.Replan()
    elseif command == "variety" then
        local v = tonumber(rest)
        if not v or v < 0 or v > 1 then return say("variety must be between 0 and 1") end
        settings.variety = v
        say("Variety set to " .. v .. ".")
        Game.Replan()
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
        say("Skyborne Heroic Pack: " .. (rest == "on" and "owned. Zephras Isle can be a tour stop." or "not owned. Zephras Isle is left out."))
    elseif command == "options" or command == "config" or command == "settings" then
        ns.Options.Open()
    elseif command == "new" or command == "reroll" or command == "fresh" then
        Game.NewPlan()
        say("New plan (draw " .. charDB().reroll .. "), from your level and finished quests.")
        ns.Panel.Show()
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
    elseif command == "skip" then
        charDB().currentZone = nil
        say("Moving on; the next zone is picked fresh.")
        Game.Replan()
    else
        for _, line in ipairs(HELP) do say(line) end
    end
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(self, event, ...)
    if self[event] then self[event](self, ...) end
end)
frame:RegisterEvent("QUEST_TURNED_IN")
frame:RegisterEvent("PLAYER_LEVEL_UP")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")

function frame:QUEST_TURNED_IN(questId)
    turnedIn[questId] = true
    queueRefresh()
end

function frame:PLAYER_LEVEL_UP()
    queueRefresh()
end

function frame:ZONE_CHANGED_NEW_AREA()
    queueRefresh()
end
