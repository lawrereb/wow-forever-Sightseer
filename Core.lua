local addonName, ns = ...

-- Asks QuestieDB for its library. Contract 6 is what current Questie for Forever declares, so
-- any QuestieDB that runs Questie also runs Sightseer.
if not GetLibQuestieDB then
    print(addonName .. " needs a newer QuestieDB. Update QuestieDB.")
    return
end
ns.LibQuestieDB = GetLibQuestieDB(6, addonName)
