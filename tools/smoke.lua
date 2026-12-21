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
UnitFactionGroup = function() return "Horde" end
UnitLevel = function() return tonumber(os.getenv("LEVEL") or 12) end
UnitXP = function() return 0 end
InCombatLockdown = function() return false end
C_Map = { GetBestMapForUnit = function() return 1412 end, GetAreaInfo = function(id) return "Area" .. id end }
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

-- The window: what's left here, then "where to next?".
slash("")
local panel = ns.Panel.controls
check(State(panel.frame).shown, "window opens")
check(State(panel.frame.TitleText).text == "Sightseer", "window has its title")
local panelText = State(panel.text).text or ""
check(panelText:find("Here:"), "window shows what's left where you stand")
check(panelText:find("Click the button above"), "before any pick, the window says how to get one")
FakeUI.Click(panel.next)
panelText = State(panel.text).text or ""
printed(panelText:sub(1, 600))
check(panelText:find("Next:"), "Where to next? names a zone")
check(panelText:find("Head for") or panelText:find("Breadcrumb:") or panelText:find("takes you there"), "the pick says how to get in")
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

-- Settings window, opened from the window's button. Blizzard's panel only gets an info page.
local c = ns.Options.controls
check(FakeUI.categories[1] and FakeUI.categories[1].registered, "info page registered with Blizzard's panel")
check(FakeUI.categories[1].frame == c.infoPage and c.infoPage ~= c.page, "Blizzard's panel holds the info page, not the settings")
check(not State(c.page).shown, "settings window starts hidden")
FakeUI.Click(panel.settingsButton)
check(State(c.page).shown, "Settings button opens Sightseer's own settings window")
check(FakeUI.opened == nil, "Blizzard's settings panel is never opened by the addon")
check(State(c.page.TitleText).text == "Sightseer settings", "settings window has its title")
check(State(c.page.who).text:find("Shaamon%-Mortivaine"), "character key has the realm even when GetRealmName is empty")
check(c.visits == nil and c.newPlan == nil and c.seed == nil, "no visits slider, New plan or draw line")

local settings = SightseerCharDB.settings
FakeUI.MoveSlider(c.variety, 0.8)
check(settings.variety == 0.8, "variety slider saves")
ns.Options.Refresh()
check(settings.variety == 0.8, "refresh leaves settings alone")

local dungeonCount, catalogCount = 0, 0
for _ in pairs(c.dungeons) do dungeonCount = dungeonCount + 1 end
for _ in pairs(ns.Game.Catalog().dungeons) do catalogCount = catalogCount + 1 end
check(dungeonCount == catalogCount and dungeonCount > 0, "one dropdown per dungeon (" .. dungeonCount .. ")")
local kraul
for id, info in pairs(ns.Game.Catalog().dungeons) do
    if info.name == "Razorfen Kraul" then kraul = id end
end
local radios = State(c.dungeons[kraul]).radios
check(#radios == 3 and radios[1].text == "Off" and radios[2].text == "Once" and radios[3].text == "Farm",
    "dungeon dropdown offers Off, Once, Farm")
local before = SightseerCharDB.clicks
radios[2].setSelected()
check(settings.dungeons[kraul] == "once", "choosing Once saves")
check(said("Razorfen Kraul: once"), "choosing from the menu answers in chat")
check(SightseerCharDB.clicks == before + 1, "a flag change re-picks where to next")
local quests = State(c.route).text or ""
check(quests:find("Razorfen Kraul quests"), "settings list the flagged dungeon's quests")
check(quests:find("level %d+%+") and quests:find("%(%d+, %d+%)"), "each with its giver's place, coordinates and level")
radios = State(c.dungeons[kraul]).radios
radios[1].setSelected()
check(settings.dungeons[kraul] == nil, "choosing Off clears the flag")

-- Skyborne Heroic Pack checkbox (a Tauren here, so it can be changed).
check(State(c.skybornePack).enabled, "pack checkbox enabled for non-Skyborne")
check(not State(c.skybornePack).checked, "pack starts not owned")
check(not ns.Game.Catalog().byZone[16593], "no pack: no Zephras quests")
FakeUI.Click(c.skybornePack)
check(SightseerDB.skybornePack == true, "ticking the box saves the pack account-wide")
check(ns.Game.Catalog().byZone[16593], "pack: Zephras quests return")
slash("skyborne off")
check(SightseerDB.skybornePack == false and not State(c.skybornePack).checked, "slash command clears it and the box follows")
check(not ns.Game.Catalog().byZone[16593], "slash off: Zephras left out again")

-- Move-on toast: turning in the last quest left here picks the next zone and pops up.
check(State(c.toast).checked, "toast is on by default")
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
State(c.page).shown = false
State(mini).scripts.OnClick(mini, "RightButton")
check(State(c.page).shown, "right-click opens the settings window")
State(mini).scripts.OnEnter(mini)
check(FakeUI.tooltip and FakeUI.tooltip[1] == "Sightseer", "minimap tooltip")
State(mini).scripts.OnDragStart(mini)
State(mini).scripts.OnUpdate(mini)
check(SightseerDB.minimap.angle ~= 200, "dragging moves the button")
State(mini).scripts.OnDragStop(mini)
FakeUI.Click(c.minimap)
check(SightseerDB.minimap.hide == true and not State(mini).shown, "unticking hides the minimap button")
slash("minimap on")
check(State(mini).shown and State(c.minimap).checked, "slash brings it back and the box follows")
clicks = SightseerCharDB.clicks
Sightseer_OnCompartmentClick("Sightseer", "LeftButton")
check(SightseerCharDB.clicks == clicks + 1, "addon compartment left-click picks where to next")
State(c.page).shown = false
Sightseer_OnCompartmentClick("Sightseer", "RightButton")
check(State(c.page).shown, "addon compartment right-click opens settings")

printed(string.format("%d smoke checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
