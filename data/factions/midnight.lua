----------------------------------------------------------
-- Reputation Guide | Reputation sources: Midnight --
-- Factions (and sources) added in Midnight. Conditions decide on which clients a source applies.
-- Amounts from Wowhead (World and Zone Events guide), Blizzard Watch and Icy Veins (patch 12.x); renown levels go up to 20.
----------------------------------------------------------
local addonName, vars = ...
local REP = vars
local Quest, Mob, Item, Instance, General = REP:SourceTypes()

local AQIR_TOKEN = 286563 -- Aqir Research Token (Aqir Invasion, first two Aqir Monstrosity kills per week), turned in at Matildeux Osril in Silvermoon City

-- Sources shared by the four main renown factions.
local function RenownSources(zone, contract)
  return {
    Mob{ from = 1, to = 20, text = "allRareMobs", rep = 50, zone = zone, renown = true, since = "midnight" }, -- once per rare per week
    General{ from = 1, to = 20, text = "loreObjects", rep = 250, headText = "loreObjects", tipText = "loreObjectsTip", renown = true, since = "midnight" }, -- once per warband
    General{ from = 1, to = 20, text = "highPoints", rep = 100, headText = "highPoints", tipText = "highPointsTip", renown = true, since = "midnight" }, -- once per warband
    General{ from = 1, to = 20, text = "weeklyDungeonQuestSilvermoon", rep = 1500, headText = "weeklyQuest", tipText = "weeklyDungeonQuestSilvermoonTip", renown = true, since = "midnight" }, -- Halduron Brightwing, one faction per week
    General{ from = 1, to = 20, text = "contractWorldQuests", rep = 10, headText = "worldQuests", tipText = "contractWorldQuestsTip", renown = true, since = "midnight" }, -- Contract: <faction>, per world quest
    Item{ from = 1, to = 20, rep = 2500, items = {[AQIR_TOKEN] = 1}, renown = true, since = "midnight" },
  }
end

local function Register(factionID, zone, extra)
  local sources = RenownSources(zone)
  for _, source in ipairs(extra) do table.insert(sources, source) end
  REP:RegisterFaction(factionID, sources)
end

Register(2710, "Eversong_Woods_Midnight", { -- Silvermoon Court (Eversong Woods, Saltheril's Soiree)
  Quest{ from = 1, to = 20, id = 90574, rep = 2000, renown = true, alsoIDs = { 90573, 90575, 90576 }, since = "midnight" }, -- Fortify the Runestones (weekly, one per chosen sub-faction)
})

Register(2696, "Zul_Aman", { -- Amani Tribe (Zul'Aman, Abundance)
  Quest{ from = 1, to = 20, id = 89507, rep = 1000, renown = true, since = "midnight" }, -- Abundant Offerings (weekly)
})

Register(2704, "Harandar", { -- Hara'ti (Harandar, Legends of the Haranir)
  Quest{ from = 1, to = 20, id = 89268, rep = 1000, renown = true, since = "midnight" }, -- Lost Legends (weekly)
})

Register(2699, "Voidstorm", { -- The Singularity (Voidstorm, Stormarion Assault)
  Quest{ from = 1, to = 20, id = 94581, rep = 1000, renown = true, since = "midnight" }, -- Stand Your Ground (weekly)
})

-- Silvermoon Court sub-factions (6 ranks of 500 reputation: Interloper ... Luminary).
local SUBFACTIONS = {
  { 2712, 90574 }, -- Blood Knights
  { 2711, 90573 }, -- Magisters
  { 2713, 90575 }, -- Farstriders
  { 2714, 90576 }, -- Shades of the Row
}
for _, sub in ipairs(SUBFACTIONS) do
  REP:RegisterFaction(sub[1], {
    Quest{ from = 1, to = 6, id = sub[2], rep = 300, since = "midnight" }, -- Fortify the Runestones for this sub-faction (weekly)
    General{ from = 1, to = 6, text = "favorOfTheCourt", rep = 100, headText = "weeklyQuest", tipText = "favorOfTheCourtTip", since = "midnight" },
  })
end

REP:RegisterFaction(2772, { -- Zul'jarra's Forces
  Item{ from = 1, to = 20, rep = 1250, items = {[AQIR_TOKEN] = 1}, renown = true, since = "midnight" },
})

-- No known sources yet: 2773 Captain Tokka, 2770 Slayer's Duellum, 2792 Ritual Sites, 2744 Valeera Sanguinar, 2764 Prey: Season 1,
-- 2808 Preyhunter's Journey, 2742 / 2796 / 2839 Delves: Season 1-3, 2836 The Labyrinth of Kindo'jan, 2838 Aqir Research Enclave.
