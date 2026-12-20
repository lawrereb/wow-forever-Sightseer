local addonName, ns = ...

-- Dungeons that are really several separate instances. QuestieDB files every Scarlet Monastery
-- spawn and quest under one area (796), so each wing is defined by members known to be in it.
-- Wing levels come from these members; quests are placed by the members they target.
--
-- Sources: QuestieDB's Cata Classic corrections place Loksey, Doan, Herod, Mograine, Whitemane,
-- Fairbanks, four Armory trash mobs and the Compendium of the Fallen book in their wings. The
-- Graveyard bosses and the two other Library books are added from general game knowledge.
ns.Wings = {
    [796] = {
        { id = 796, name = "Scarlet Monastery: Graveyard",
          npcs = { 3983, 4543, 6488, 6489, 6490 } },          -- Vishas, Thalnos, Fallen Champion, Ironspine, Azshir
        { id = 10008, name = "Scarlet Monastery: Library",
          npcs = { 3974, 6487 },                               -- Houndmaster Loksey, Arcanist Doan
          objects = { 19283, 19284, 20726 } },                 -- Compendium, Mythology of the Titans, Beginnings of the Undead Threat
        { id = 10009, name = "Scarlet Monastery: Armory",
          npcs = { 3975, 4289, 4290, 4292, 4295 } },           -- Herod, Evoker, Guardsman, Protector, Myrmidon
        { id = 10010, name = "Scarlet Monastery: Cathedral",
          npcs = { 4542, 3976, 3977 } },                       -- Fairbanks, Mograine, Whitemane
    },
}
