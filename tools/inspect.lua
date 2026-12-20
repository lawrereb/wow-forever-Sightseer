local ns = dofile(os.getenv("SIGHTSEER_DIR") .. "/tools/offline.lua")
local L = ns.LibQuestieDB
local c = ns.Catalog.Build(L, { raceId = 6, classToken = "WARRIOR", faction = "Horde" })
for _, id in ipairs({1838, 1842, 1846, 1824, 1819}) do
  local q = c.quests[id]
  print(id, L.Quest.name(id), "optional=", q and tostring(q.optional), "pre=", table.concat(L.Quest.preQuestSingle(id) or {}, ","), "/", table.concat(L.Quest.preQuestGroup(id) or {}, ","), "races=", L.Quest.requiredRaces(id))
end
for _, zone in ipairs({40, 10}) do
  for _, q in ipairs(c.byZone[zone]) do
    local by = L.Quest.startedBy(q.id) or {}
    local npc = by[1] and by[1][1]
    print(ns.ZoneName(zone), q.id, L.Quest.name(q.id), "npc", npc, npc and L.Npc.name(npc), npc and tostring(L.Npc.friendlyToFaction(npc)), "obj", by[2] and by[2][1], "item", by[3] and by[3][1])
  end
end
