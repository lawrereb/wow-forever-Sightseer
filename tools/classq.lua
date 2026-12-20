local ns = dofile(os.getenv("SIGHTSEER_DIR") .. "/tools/offline.lua")
local c = ns.Catalog.Build(ns.LibQuestieDB, { raceId = tonumber(arg[1] or 6), classToken = arg[2] or "WARRIOR", faction = arg[3] or "Horde" })
local list = {} for _, q in pairs(c.quests) do if q.kind == "class" then list[#list+1] = q end end
table.sort(list, function(a,b) return a.req < b.req or (a.req==b.req and a.id<b.id) end)
for _, q in ipairs(list) do print(string.format("%5d req%2d lvl%2d %-40s work=%-22s start=%s", q.id, q.req, q.level, ns.LibQuestieDB.Quest.name(q.id), ns.ZoneName(q.zone), ns.ZoneName(q.startZone or 0))) end
