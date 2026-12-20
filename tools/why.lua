local ns = dofile(os.getenv("SIGHTSEER_DIR") .. "/tools/offline.lua")
local c = ns.Catalog.Build(ns.LibQuestieDB, { raceId = 6, classToken = "WARRIOR", faction = "Horde" })
local r = {} for _, why in pairs(c.excluded) do r[why] = (r[why] or 0) + 1 end
for k, v in pairs(r) do print(k, v) end
local Q = ns.LibQuestieDB.Quest
print("sample 747:", Q.requiredSkill(747), Q.requiredMinRep(747), Q.requiredSpell(747), Q.requiredSpecialization(747), Q.requiredRanks(747), Q.parentQuest(747), Q.availableStartingWith(747), Q.specialFlags(747), Q.breadcrumbForQuestId(747))
