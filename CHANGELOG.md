# ReputationGuide

## [2.1.0-release](https://github.com/tvlfrosty/Reputation_Guide/tree/2.1.0-release) (2026-11-29)

### New
- Reputation sources for the Midnight renown factions (Silvermoon Court, Amani Tribe, Hara'ti, The Singularity): zone event weekly quests, rares, lore objects, high points, the weekly dungeon quest in Silvermoon City, Contracts and the Aqir Research Token; the Silvermoon Court sub-factions (Fortify the Runestones, Saltheril's Favor quests) and Zul'jarra's Forces.
- Translated reputation source texts (descriptions, events, mobs, world quests) for all languages, using Blizzard's names where known; tabard, emissary and Ethereum prisoner texts now use the faction name of the game.
- Minimap button and data broker (Titan Panel, ElvUI, ...) with the watched faction: left-click opens the reputation frame, right-click the options. Uses LibDBIcon when another addon loads it, "Show minimap button" in the General settings and /rep minimap to hide or show it. Factions with "Show on minimap button" (details panel, next to Show as Experience Bar, per character) are shown on the button instead of the watched faction; they are ordered by standing when Order by Standing is on (by name otherwise), and the standing and values use the colors of the details panel (also the Paragon Reputation bar color). The tooltip also shows the overall completion of all discovered factions, also those in collapsed headers and Inactive (Hated to Exalted, renown level 1 to the maximum, friendship first to last rank, Paragon counts as complete) and how many factions are at their maximum ("Show overall completion" under "Show minimap button" in the settings).
- Reputation on tooltips, each with its own setting (General): quests in the quest log and quest links, mobs (amount per kill and up to which standing) and items (turn-ins and quest items, with the amount per turn-in; one-time quests like A Donation of Wool only until the character has done them).
- Details panel: Sources and Rewards tabs in place of the "Ways to gain reputation" title (Sources is open by default); "Show the Sources and Rewards tabs" in the Details Frame settings switches back to only the sources under the title. Two Rewards filters below it: only items the character can use (no red line in the item tooltip apart from reputation and level), and hide what the character already has (bags, bank, collected appearances, mounts, pets, toys, titles, known recipes). Rewards shows the renown rewards of the game per renown level on retail, and for other factions the items of their quartermaster per standing (unlocked in color, locked in grey), with the item tooltip, Shift-click to link and Ctrl-click to try on. The quartermaster items are saved when a vendor with reputation items is opened.
- Addon API for other addons (all versions): the global `ReputationGuideAPI` (version 1) with the sources of a faction, quest, NPC or item, faction progress and overall completion, rewards, favourites and minimap factions, opening a faction, and the events SourcesUpdated, FavouritesChanged and QuestRewardLearned. See the README.
- Faction search: the magnifier next to Order by Standing opens a search box; while typing, the reputation list shows the factions whose name matches (collapsed headers are opened for it and closed again afterwards). On the Classic versions the results are grouped by standing.
- Classic versions: the settings button, Order by Standing and the search are next to each other on the left of the reputation frame header; the Faction and Standing column labels are gone. Forever: the same order on the left of the header (it overlapped the details button on the right).
- Favourite factions (per character): "Favourite" in the details panel puts the faction in a Favourites group at the top of the reputation list. With favourites or a search the list of the addon is used, in the default order with the default headers when Order by Standing is off.
- QuestieDB as optional dependency (Classic versions and WoW Forever): when the QuestieDB addon is installed, the reputation quests, their localized names and the items they ask for are read from it at login (spread over a few frames), so QuestieDB updates are used without a ReputationGuide update; the own data stays on top. Without QuestieDB the built-in quest data is used. With QuestieDB the NPC tooltips also show the reputation quests of quest givers that the character hasn't done. /rep questiedb shows the status, /rep questiedb compare lists the differences with the built-in data. The built-in quest data is generated from QuestieDB 1.1.7.
- BtWQuests as optional dependency (retail): when BtWQuests is installed, its expansion modules are loaded a few seconds after login and the reputation rewards of its quests (Burning Crusade up to The War Within, about 7000) are added to the sources; the own data stays on top. /rep btwquests shows the status.
- Learned quest rewards (retail): the reputation rewards the game shows are saved account wide and added to the sources: world quests of the opened world map and its zones, quests in the quest log and quests offered or turned in. Quests that give reputation without a known amount show "?" until the amount is known; world quests without a known amount only show on tooltips, not in the sources list. With /rep record on, a turn-in fills in the amount, corrects a wrong BtWQuests amount and adds quests that weren't known yet; a one-time quest turned in again becomes repeatable. /rep learned shows the count, /rep learned debug lists them, /rep learned clear forgets them.

### Changed
- /rep help lists the commands alphabetically, the newer commands (btwquests, learned, minimap, questiedb, record, sync) after the original ones.
- The War Within renown factions: world quests, rares, sub-faction ranks and the Reduce, Reuse, Resell weekly now show up to the maximum renown (stopped at renown 8).
- Removed unused code, templates and texts of options that no longer exist.

## [2.0.0-release](https://github.com/tvlfrosty/Reputation_Guide/tree/2.0.0-release) (2026-11-22)

### New
- Support for World of Warcraft: Forever (Interface 16001).
- New reputation details panel next to the reputation frame on Forever and Retail, replacing the default faction details:
  - Standing bar, reputation stats, At War / Move to Inactive / Show as Experience Bar options.
  - Filter and options dropdowns for the reputation sources list.
  - Closes and reopens together with the default details, and keeps the selected faction.
- Faction tooltip on the watched reputation bar.
- Missing texts in other languages now fall back to English.
- Reputation sources for the new World of Warcraft: Forever factions (High Order, Windshapers, Nightclaw Druids, Kirin Tor, Earthen Ring, Guardians of Hyjal, Barkskin Burrow, Theramore Expeditionary Force, Darkspear Raiders).
- Recording of unknown reputation sources: reputation gains from quests, kills (also in instances), items and other sources that aren't in the data are saved account wide with the reputation and standing (/rep record to switch it off or on).
- Recording also saves quests of the data that gave a different reputation (with the amount in the data) and one-time quests that were turned in again by the same character; /rep record status counts them.
- /rep record debug: a window with all recorded lines (tab separated) to copy.
- /rep record clear: remove all recorded lines.
- Recording skips kills in dungeons and raids while wearing a tabard (championing reputation for every mob).
- Classic clients: the default details frame is replaced by the details panel of Forever/retail (header, standing bar, statistics, filter and options dropdowns), next to the character frame and as high as it.
- New settings page "Details frame" (Options > ReputationGuide): "Show extended reputation detail frame" (addon details frame or the default one) moved there, plus options for the reputation bar, description, statistics, resizing, expanded lists, list font size and background opacity.
- Order by Standing on Forever and retail: the reputation list can be ordered Paragon > Renown > Exalted > ... > Hated.
  - Friendships: only the first level counts as Neutral, then two levels per standing, the highest level is Exalted.
  - Renown factions at maximum renown with a paragon track are listed under Paragon.
  - Collapsed faction headers are opened when the option is switched on (the inactive factions stay hidden) and closed again when it is switched off.
  - Paragon rewards icon next to the bar (glows with a check mark while a reward waits), hovering a bar shows its values.
  - Saved per character.
- Manual lines: add your own reputation sources to the selected faction (Options > Add manual line in the details frame); they are shown in the sources list and can be removed again.
- View Renown button on the details panel for factions opened from the ordered list (opens the Journeys tab of the Adventure Guide on Midnight).
- ElvUI skins for the details panel, the ordered list, the manual line popup and the settings pages.
- Paragon Reputation integration: the paragon bars and the paragon standing text use the bar color chosen in Paragon Reputation, the ordered list also uses its text format.
- Reputation sources for The K'aresh Trust, the Gallagio Loyalty Rewards Club and the Winterpelt Furbolg.
- Quest data fixes (checked against QuestieDB):
  - Hellfire Fortifications: the dailies (10106 / 10110) instead of the Alliance one-time quest for both factions, plus the one-time quests from Wrath on.
  - Wrath: Alliance Vanguard and Horde Expedition quests give their reputation to the right sub-faction, with 50% to the Vanguard / Expedition (was 62.5 to every sub-faction).
  - Mists: Dominance Offensive and Sunreaver Onslaught used the Alliance quest IDs; now the Horde quests.
  - One-time quests that were listed as repeatable now point to their repeatable version (Free Knot!, Mortal Champions, Identify Plant Parts, More Shadow Dust, More Spore Sacs, More Resource Crates, Troll Necklace Bounty) or are marked as one-time.
  - Nat Pagle's fishing quests from Warlords of Draenor on, A Donation of Runecloth (High Order) with the Alliance quest.
- Separate filters for one-time quests (Show Quests) and repeatable quests (Show Repeatable Quests); existing settings keep working. `/rep enable|disable|toggle repeatable` for the repeatable quests.
- Quests from QuestieDB that were missing, repeatable and one-time, on the Classic versions and WoW Forever: Classic Era 2436, The Burning Crusade 3303, Wrath of the Lich King 4994, Cataclysm 8420, Mists of Pandaria 8950 and WoW Forever 4580.
- One-time quests the character has already done are hidden from the list. Quests for some races or classes only show for those races and classes.
- Localized names for all quests of the guide on the Classic versions and WoW Forever (from QuestieDB), shown before the game has loaded the quest.
- /rep sync: looks up all factions again (for factions that seem to be missing).
- Setting "Show faction sync messages" (General).

### Changed
- Updated for Retail 11.2.7 and 12.x (Midnight); Blizzard functions are no longer replaced on modern clients, which prevents taint and "secret value" errors.
- Faster loading: initialization and the faction scan wait until the loading screen is gone; the scan is spread over several frames (a few milliseconds per frame) and pauses during combat.
- The full faction scan (first login after a game update) shows a message in the chat when it starts and when it is done.
- The faction scan (faction IDs 1 - 5000) now only runs on the first login of a character on a new game build; known faction IDs are cached per character, and newly discovered factions are picked up during play.
- The old reputation list code is only loaded on the Classic clients.
- Internal variables moved from the global namespace to the addon table.
- More texts moved to the locale files.
- New data format: the reputation sources are stored once per faction in one file per expansion (data/factions/), with conditions instead of code; reputation bonuses are applied when the list is shown (buff changes don't reload all data anymore).
- Content phases are handled per Classic version (Classic Era, Season of Mastery, Season of Discovery).
- Reputation sources use NPC IDs (localized mob names) and quest IDs where possible; all other texts of the sources moved to the locale files.
- Each client only loads the reputation data of its own expansions.
- New commands: /rep verify (checks the NPC and quest IDs against the game) and /rep nosources (lists factions without reputation sources).
- /rep verify asks the server for the quests in small batches and waits for its answers; quests that don't exist on the client are listed separately.
- Quests that no longer exist on the retail client are hidden there (they stay on the Classic clients).
- The details panel can't be made smaller than its content, the list keeps at least 3 rows.
- The default details frame is hidden behind the details panel on retail.
- Reputation buffs (Wickerman, Pilgrim's Bounty, Darkmoon Faire) are switched off again when the buff is gone, unless the setting was switched on manually; switching a buff off manually while it's active is respected until the buff is gone.
- Reputation values are reloaded right away when a reputation buff setting changes.
- Aura and bag updates are checked once per burst, and only auras of the player are checked (less CPU usage in groups and raids).

### Fixed
- Error when selecting a faction at maximum renown without a paragon track (e.g. Keg Leg's Crew).
- Paragon values on the details panel are shown per paragon cycle.
- Factions with a paragon track below Exalted were shown as Paragon with paragon values; they now show their normal standing.
- Sources of factions at maximum renown or Exalted with a paragon track showed "0x"; they now count towards the next paragon reward.
- Retail: the View Renown button showing the renown of the previously selected faction.
- "Show as Experience Bar" checkbox flickering when clicked.
- Faction tooltip staying open after leaving a faction.
- Bonus reputation (commendations) and Draenor trading post bonuses not being applied, the trading post bonus now also works on non-English clients.
- Non-repeatable quests showing an empty tooltip.
- Season of Discovery: Ahn'Qiraj sources and Commendation Signet quests now follow the Season of Discovery phases (phase 6).
- Tillers farming reputation showing "1" as name at Stranger.
- Several Lua errors on login and when opening the reputation frame.

## [9.2.5-release](https://github.com/tvlfrosty/Reputation_Guide/tree/9.2.5-release) (2022-08-09)
## [3.4.0-release](https://github.com/tvlfrosty/Reputation_Guide/tree/3.4.0-release) (2022-08-09)
## [2.5.4-release](https://github.com/tvlfrosty/Reputation_Guide/tree/2.5.4-release) (2022-08-09)
## [1.14.03-release](https://github.com/tvlfrosty/Reputation_Guide/tree/1.14.03-release) (2022-08-09)

- Initial release for 9.2.5
- Initial release for 3.4.0
- Initial release for 2.5.4
- Initial release for 1.14.03
