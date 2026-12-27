-- Loads the addon in TOC order against strict fake WoW frames (tools/fakeui.lua), runs the slash
-- commands and drives the tour window and settings page through their named controls.
-- Catches load-order errors, runtime errors and calls to methods Forever lacks; says nothing
-- about real layout.
local project = assert(os.getenv("SIGHTSEER_DIR"))
local client = dofile("emulator/client.lua")
local metadata = dofile("emulator/metadata.lua")
client.install({})
metadata.load("./QuestieDB.toc", "QuestieDB")
metadata.loadAddon("./QuestieDB.toc", "QuestieDB", ".", "forever")

local FakeUI = dofile(project .. "/tools/fakeui.lua")
FakeUI.Install()
local State = FakeUI.State

local chat = {}
local printed = print
print = function(...) chat[#chat + 1] = table.concat({ ... }, " ") end

UnitName = function() return "Shaamon" end
-- Forever has been seen returning an empty realm from GetRealmName.
GetRealmName = function() return "" end
GetNormalizedRealmName = function() return "Mortivaine" end
UnitFullName = function() return "Shaamon", nil end
UnitClass = function() return "Warrior", "WARRIOR" end
UnitRace = function() return "Tauren", "Tauren", 6 end
UnitFactionGroup = function() return os.getenv("FACTION") or "Horde" end
UnitLevel = function() return tonumber(os.getenv("LEVEL") or 12) end
UnitXP = function() return 0 end
InCombatLockdown = function() return false end
C_Map = { GetBestMapForUnit = function() return 1412 end, GetAreaInfo = function(id) return "Area" .. id end,
    -- The size of the game's zone maps: 1002 by 668 in 256-pixel tiles, 4 by 3.
    GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end,
    GetMapArtLayerTextures = function() return { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } end }
date, debugstack = os.date, function() return "stack" end
C_QuestLog = { GetAllCompletedQuestIDs = function() return {} end, IsOnQuest = function() return false end,
    IsQuestFlaggedCompleted = function() return false end }
-- Short timers (debounces) run at once; long ones (the toast's fade) wait for runLongTimers().
local longTimers = {}
C_Timer = { After = function(delay, fn) if delay >= 5 then longTimers[#longTimers + 1] = fn else fn() end end }
local function runLongTimers()
    local due = longTimers
    longTimers = {}
    for _, fn in ipairs(due) do fn() end
end
SlashCmdList = {}
-- An entry saved by the old key format, before the realm fix.
SightseerDB = { tours = { ["Shaamon-"] = { transitions = { "1>2" } } } }

local failures, checks = 0, 0
local function check(ok, what)
    checks = checks + 1
    if not ok then
        failures = failures + 1
        printed("FAIL: " .. what)
    end
end
local function said(pattern)
    for _, line in ipairs(chat) do if line:find(pattern) then return true end end
    return false
end

local ns = {}
for line in io.lines(project .. "/Sightseer.toc") do
    if line:match("%.lua$") then
        assert(loadfile(project .. "/" .. line:gsub("\\", "/")))("Sightseer", ns)
    end
end
FakeUI.FireEvent("PLAYER_LOGIN")
local slash = SlashCmdList.SIGHTSEER

-- Slash commands.
slash("help")
check(said("/sights options"), "help lists the options command")
check(said("/sights next"), "help lists the next command")
check(not said("visits"), "help no longer mentions visits per zone")
slash("dungeons")
check(said("Scarlet Monastery: Cathedral"), "dungeon list includes the SM wings")
slash("dungeon scarlet farm")
check(said("Scarlet Monastery: %a+: farm"), "flagging a dungeon answers")
slash("dungeon ragefire once")
check(said("Ragefire Chasm: once"), "a once flag answers")
slash("dungeon nosuchplace farm")
check(said("No dungeon matches"), "unknown dungeon is reported")

-- The window: the pick on its map, then what's left where you stand.
slash("")
local panel = ns.Panel.controls
local hero = panel.hero
check(State(panel.frame).shown and State(panel.views.journey).shown, "window opens on the journey")
check(State(panel.frame).strata == "DIALOG" and State(panel.frame).toplevel and State(panel.frame).raised,
    "window opens above the rest of the UI")
check(State(panel.frame.title).text == "Sightseer", "window has its title")
local back = State(State(panel.frame).children[1]).color
check((back[1] > back[3]) == (UnitFactionGroup() == "Horde"), "maroon for Horde, blue for Alliance")
check(ns.Panel.ListText():find("Here in Area215"), "window shows what's left where you stand")
check(State(hero.eyebrow).text == "WHERE TO NEXT?", "before any pick, the banner says how to get one")
FakeUI.Click(panel.next)
check(State(hero.eyebrow).text == "NEXT STOP" and State(hero.name).text:find("^Area%d+$"), "Where to next? names a zone")
check(#hero.tiles == 12 and State(hero.tiles[12]).shown, "the banner shows the zone's map")
local listText = ns.Panel.ListText()
check(listText:find("Head for") or listText:find("Breadcrumb:") or listText:find("takes you there"), "the pick says how to get in")
check(SightseerCharDB.next and SightseerCharDB.next ~= 215, "the pick is saved, and isn't where you stand")
local firstPick = SightseerCharDB.next
FakeUI.Click(panel.next)
check(SightseerCharDB.rejected[firstPick] and SightseerCharDB.next ~= firstPick, "clicking again passes over the last pick")
local picks = {}
for _ = 1, 6 do
    FakeUI.Click(panel.next)
    picks[SightseerCharDB.next or 0] = true
end
local distinct = 0
for _ in pairs(picks) do distinct = distinct + 1 end
check(distinct >= 3, "clicking again gives other zones (" .. distinct .. " in 6 clicks)")
slash("next")
check(said("^.-Next: "), "/sights next answers in chat")
check(SightseerDB.tours["Shaamon-Mortivaine"] and #SightseerDB.tours["Shaamon-Mortivaine"].transitions > 0,
    "picks are remembered so other characters lean away from them")
check(not SightseerDB.tours["Shaamon-"], "old realmless entry moved to the full key")

-- Settings: a view of the same window, never a second one on top.
local c = ns.Options.controls
check(Settings == nil, "Blizzard's settings panel is never touched")
FakeUI.Click(panel.settingsButton)
check(State(panel.views.settings).shown and not State(panel.views.journey).shown, "settings replace the journey")
check(State(panel.frame.title).text == "Settings", "the title follows the view")
check(State(c.who).text:find("Shaamon%-Mortivaine"), "character key has the realm even when GetRealmName is empty")

local settings = SightseerCharDB.settings
FakeUI.MoveSlider(c.variety, 0.8)
check(settings.variety == 0.8, "variety slider saves")
ns.Options.Refresh()
check(settings.variety == 0.8, "refresh leaves settings alone")

local dungeonCount, catalogCount = 0, 0
for _ in pairs(c.dungeons) do dungeonCount = dungeonCount + 1 end
for _ in pairs(ns.Game.Catalog().dungeons) do catalogCount = catalogCount + 1 end
check(dungeonCount == catalogCount and dungeonCount > 0, "one row per dungeon (" .. dungeonCount .. ")")
local kraul
for id, info in pairs(ns.Game.Catalog().dungeons) do
    if info.name == "Razorfen Kraul" then kraul = id end
end
local row = c.dungeons[kraul]
check(#row.modes.buttons == 3, "a dungeon offers Off, Once, Farm")
local before = SightseerCharDB.clicks
FakeUI.Click(row.modes.buttons[2])
check(settings.dungeons[kraul] == "once", "choosing Once saves")
check(row.modes.buttons[2].lit and not row.modes.buttons[1].lit, "and lights it")
check(said("Razorfen Kraul: once"), "choosing answers in chat")
check(SightseerCharDB.clicks == before + 1, "a flag change re-picks where to next")
check(not State(row.quests).shown, "a dungeon's quests start folded")
FakeUI.Click(row.name)
local quests = State(row.quests).text or ""
check(State(row.quests).shown and quests:find("level %d+%+") and quests:find("%(%d+, %d+%)"),
    "opening it lists each quest's giver, place, coordinates and level")
if os.getenv("PREVIEW") then dofile(project .. "/tools/preview.lua")(FakeUI, ns, panel, os.getenv("PREVIEW")) end
FakeUI.Click(row.name)
FakeUI.Click(row.modes.buttons[1])
check(settings.dungeons[kraul] == nil, "choosing Off clears the flag")

-- Skyborne Heroic Pack checkbox (a Tauren here, so it can be changed).
check(State(c.skybornePack).enabled, "pack checkbox enabled for non-Skyborne")
check(not c.skybornePack.on, "pack starts not owned")
check(not ns.Game.Catalog().byZone[16593], "no pack: no Zephras quests")
FakeUI.Click(c.skybornePack)
check(SightseerDB.skybornePack == true, "ticking the box saves the pack account-wide")
check(ns.Game.Catalog().byZone[16593], "pack: Zephras quests return")
slash("skyborne off")
check(SightseerDB.skybornePack == false and not c.skybornePack.on, "slash command clears it and the box follows")
check(not ns.Game.Catalog().byZone[16593], "slash off: Zephras left out again")

-- Move-on toast: turning in the last quest left here picks the next zone and pops up.
check(c.toast.on, "toast is on by default")
local _, here = ns.Game.Here()
check(#here > 0, "there are quests left here to finish (" .. #here .. ")")
-- Everything in the zone, follow-ups included.
local finished = {}
for _, q in ipairs(ns.Game.Catalog().byZone[215]) do finished[#finished + 1] = q.id end
C_QuestLog.GetAllCompletedQuestIDs = function() return finished end
local clicks = SightseerCharDB.clicks
FakeUI.FireEvent("QUEST_TURNED_IN", finished[1])
local toast = _G.SightseerToast
check(toast and State(toast).shown, "toast shows when the zone is done")
check(SightseerCharDB.clicks == clicks + 1, "finishing the zone makes a new pick")
check(FakeUI.lastSound == SOUNDKIT.IG_QUEST_LIST_COMPLETE, "toast plays the quest-complete sound")
check(said("is done%. Next: "), "toast names the finished zone and the pick")
runLongTimers()
check(not State(toast).shown, "toast hides itself after a while")
FakeUI.FireEvent("QUEST_TURNED_IN", finished[1])
check(not State(toast).shown, "no second toast while there's still nothing here")
FakeUI.Click(c.toastPreview)
State(panel.frame).shown = false
FakeUI.Click(toast)
check(not State(toast).shown and State(panel.frame).shown, "clicking the toast opens the window")
FakeUI.Click(c.toast)
check(SightseerCharDB.settings.toast == false, "unticking turns the toast off")
FakeUI.Click(c.toastPreview)
check(State(toast).shown, "Preview shows the toast even when it's off")

-- Minimap button and addon compartment: left-click picks, right-click opens settings.
local mini = _G.SightseerMinimapButton
check(mini and State(mini).shown, "minimap button shown by default")
clicks = SightseerCharDB.clicks
State(panel.frame).shown = false
State(mini).scripts.OnClick(mini, "LeftButton")
check(SightseerCharDB.clicks == clicks + 1 and State(panel.frame).shown, "left-click picks where to next and shows it")
FakeUI.Click(panel.close)
State(mini).scripts.OnClick(mini, "RightButton")
check(ns.Panel.IsShowing("settings"), "right-click opens the settings")
State(mini).scripts.OnEnter(mini)
check(FakeUI.tooltip and FakeUI.tooltip[1] == "Sightseer", "minimap tooltip")
State(mini).scripts.OnDragStart(mini)
State(mini).scripts.OnUpdate(mini)
check(SightseerDB.minimap.angle ~= 200, "dragging moves the button")
State(mini).scripts.OnDragStop(mini)
FakeUI.Click(c.minimap)
check(SightseerDB.minimap.hide == true and not State(mini).shown, "unticking hides the minimap button")
slash("minimap on")
check(State(mini).shown and c.minimap.on, "slash brings it back and the box follows")
clicks = SightseerCharDB.clicks
Sightseer_OnCompartmentClick("Sightseer", "LeftButton")
check(SightseerCharDB.clicks == clicks + 1, "addon compartment left-click picks where to next")
FakeUI.Click(panel.close)
Sightseer_OnCompartmentClick("Sightseer", "RightButton")
check(ns.Panel.IsShowing("settings"), "addon compartment right-click opens settings")

-- Actions the game blocks in Sightseer's name are kept for debugging; other addons' aren't.
FakeUI.FireEvent("ADDON_ACTION_BLOCKED", "Sightseer", "SomeFunction()")
FakeUI.FireEvent("ADDON_ACTION_BLOCKED", "OtherAddon", "SomeFunction()")
check(#SightseerDB.blocked == 1 and SightseerDB.blocked[1].action == "SomeFunction()", "only Sightseer's blocked actions are recorded")

printed(string.format("%d smoke checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
