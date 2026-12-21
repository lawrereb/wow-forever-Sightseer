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
UnitLevel = function() return tonumber(os.getenv("LEVEL") or 1) end
UnitXP = function() return 0 end
InCombatLockdown = function() return false end
C_Map = { GetBestMapForUnit = function() return 1412 end, GetAreaInfo = function(id) return "Area" .. id end }
C_QuestLog = { GetAllCompletedQuestIDs = function() return {} end, IsOnQuest = function() return false end,
    IsQuestFlaggedCompleted = function() return false end }
C_Timer = { After = function(_, fn) fn() end }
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

-- Slash commands and the tour window.
slash("help")
check(said("/sights options"), "help lists the options command")
slash("dungeons")
check(said("Scarlet Monastery: Cathedral"), "dungeon list includes the SM wings")
slash("dungeon scarlet farm")
check(said("Scarlet Monastery: Cathedral: farm, %d+ runs planned") or said("Scarlet Monastery: %a+: farm, %d+ runs planned"),
    "flagging a dungeon says where its runs landed")
slash("dungeon ragefire once")
check(said("Ragefire Chasm: once, but it's grey for you"), "a grey dungeon says no runs are planned")
slash("dungeon nosuchplace farm")
check(said("No dungeon matches"), "unknown dungeon is reported")
slash("visits 2")
slash("")
local panel = ns.Panel.controls
check(State(panel.frame).shown, "tour window opens")
check(State(panel.frame.TitleText).text == "Sightseer", "tour window has its title")
local panelText = State(panel.text).text or ""
check(panelText:find("Now:"), "tour window shows the current stop")
printed(panelText:sub(1, 400))
slash("fresh")
slash("reroll")
slash("reroll")
check(State(panel.text).text ~= panelText, "fresh and reroll change the tour")

-- Settings window, opened from the tour window's button. Blizzard's panel only gets an info page.
local c = ns.Options.controls
check(FakeUI.categories[1] and FakeUI.categories[1].registered, "info page registered with Blizzard's panel")
check(FakeUI.categories[1].frame == c.infoPage and c.infoPage ~= c.page, "Blizzard's panel holds the info page, not the settings")
check(not State(c.page).shown, "settings window starts hidden")
FakeUI.Click(panel.settingsButton)
check(State(c.page).shown, "Settings button opens Sightseer's own settings window")
check(FakeUI.opened == nil, "Blizzard's settings panel is never opened by the addon")
check(State(c.page.TitleText).text == "Sightseer settings", "settings window has its title")
check(State(c.seed).text:find("Shaamon%-Mortivaine"), "character key has the realm even when GetRealmName is empty")
check(SightseerDB.tours["Shaamon-Mortivaine"] and not SightseerDB.tours["Shaamon-"], "old realmless entry moved to the full key")

local settings = SightseerCharDB.settings
check(State(c.visits).value == settings.visitsPerZone, "visits slider shows the saved value")
FakeUI.MoveSlider(c.visits, 3)
check(settings.visitsPerZone == 3, "visits slider saves")
FakeUI.MoveSlider(c.variety, 0.8)
check(settings.variety == 0.8, "variety slider saves")
local variety = settings.variety
ns.Options.Refresh()   -- re-initialising the sliders must not write back stale values
check(settings.variety == variety and settings.visitsPerZone == 3, "refresh leaves settings alone")

local dungeonCount, catalogCount = 0, 0
for _ in pairs(c.dungeons) do dungeonCount = dungeonCount + 1 end
for _ in pairs(ns.Game.Catalog().dungeons) do catalogCount = catalogCount + 1 end
check(dungeonCount == catalogCount and dungeonCount > 0, "one dropdown per dungeon (" .. dungeonCount .. ")")
local cathedral
for id, info in pairs(ns.Game.Catalog().dungeons) do
    if info.name == "Scarlet Monastery: Cathedral" then cathedral = id end
end
local radios = State(c.dungeons[cathedral]).radios
check(#radios == 3 and radios[1].text == "Off" and radios[2].text == "Once" and radios[3].text == "Farm",
    "dungeon dropdown offers Off, Once, Farm")
check(radios[3].isSelected(), "Cathedral shows Farm, set earlier by slash command")
radios[1].setSelected()
check(settings.dungeons[cathedral] == nil, "choosing Off clears the flag")
radios = State(c.dungeons[cathedral]).radios
radios[2].setSelected()
check(settings.dungeons[cathedral] == "once", "choosing Once saves")
check(said("Scarlet Monastery: Cathedral: once, planned"), "choosing from the menu says where the run landed")

check((State(c.route).text or ""):find("Ends at level"), "route review lists the tour")
-- Draw buttons plan fresh (from the capital), so compare draws with draws.
FakeUI.Click(c.nextDraw)
local route = State(c.route).text
local draw = SightseerCharDB.reroll or 0
check(State(c.seed).text:find("draw " .. draw), "seed line shows the current draw")
FakeUI.Click(c.nextDraw)
check((SightseerCharDB.reroll or 0) == draw + 1, "Next draw advances the draw")
check(State(c.route).text ~= route, "Next draw changes the route review")
check(State(c.previousDraw).enabled, "Previous draw is enabled after a draw")
FakeUI.Click(c.previousDraw)
check(State(c.route).text == route, "Previous draw brings the earlier route back")
while (SightseerCharDB.reroll or 0) > 0 do FakeUI.Click(c.previousDraw) end
check(not State(c.previousDraw).enabled, "Previous draw is disabled at draw 0")
FakeUI.Click(c.fresh)
FakeUI.Click(c.fromHere)
check(State(c.route).text:find("Ends at level"), "fresh and from-here plans fill the route review")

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

printed(string.format("%d smoke checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
