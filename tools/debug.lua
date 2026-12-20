local ns = dofile(os.getenv("SIGHTSEER_DIR") .. "/tools/offline.lua")
local c = ns.Catalog.Build(ns.LibQuestieDB, { raceId = tonumber(os.getenv("RACE") or 6), classToken = os.getenv("CLASS") or "WARRIOR", faction = os.getenv("FACTION") or "Horde" })
local n=0 for _,q in ipairs(c.byZone[17]) do if q.kind=="zone" then n=n+1 end end print("barrens zone quests", n)
ns.Tour.Plan(c, { level=1, seed=ns.Util.HashString(os.getenv("NAME") or "Shaamon"), onChoose=function(lvl, scores)
  local list={} for z,s in pairs(scores) do list[#list+1]={z,s} end table.sort(list,function(a,b) return a[2]>b[2] end)
  local out={} for i=1,math.min(6,#list) do out[#out+1]=string.format("%s=%.1f", ns.ZoneName(list[i][1]), list[i][2]) end
  print(string.format("%.1f  barrens=%s  | %s", lvl, scores[tonumber(os.getenv("WATCH") or 17)] and string.format("%.1f",scores[17]) or "nil", table.concat(out,", ")))
end })
