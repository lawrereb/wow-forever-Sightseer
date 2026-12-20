local addonName, ns = ...

-- Published level ranges for Forever-only dungeons. QuestieDB has spawn entries for their
-- creatures but almost no levels (its player-collected traces record levels outdoors only), so
-- these ranges stand in for mob levels. Typical level, used for the dungeon's colour, is the
-- middle of the range. Source: Warcraft Wiki, read 2026-12-20.
ns.PublishedLevels = {
    [16919] = { 13, 18, "https://warcraft.wiki.gg/wiki/Hall_of_Thanes_(instance)" },
    [16611] = { 15, 22, "https://warcraft.wiki.gg/wiki/Ruins_of_Lordaeron_(instance)" },
    [16732] = { 26, 32, "https://warcraft.wiki.gg/wiki/Excavation_Site:_Wetlands" },
    [16544] = { 28, 34, "https://warcraft.wiki.gg/wiki/City_of_Dalaran" },
    [16550] = { 35, 42, "https://warcraft.wiki.gg/wiki/Drowned_City" },
    [16842] = { 40, 45, "https://warcraft.wiki.gg/wiki/Krol%27dok_Stronghold" },
    [16620] = { 48, 55, "https://warcraft.wiki.gg/wiki/Alcaz_Prison" },
    [16554] = { 55, 60, "https://warcraft.wiki.gg/wiki/Blackmaw_Hold_(instance)" },
    -- The page's info box says 55-60; its text says "intended for level 58-60". Info box used.
    [16667] = { 55, 60, "https://warcraft.wiki.gg/wiki/Shaper%27s_Terrace_(instance)" },
}
