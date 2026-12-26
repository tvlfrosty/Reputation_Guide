----------------------------------------------------------
-- Reputation Guide | Addon API --
-- Public, versioned API for other addons: ReputationGuideAPI (global).
--
--   if ReputationGuideAPI and ReputationGuideAPI.RequireVersion(1) then ... end
--
-- Every function returns copies: changing a returned table doesn't change ReputationGuide.
-- Functions of version 1:
--   GetVersion()                                 -> API version (number), addon version (string)
--   RequireVersion(version)                      -> true when this API supports that version
--   IsReady()                                    -> true once the reputation data is loaded (after login)
--   GetFactionSources(factionID [, standing])    -> { source, ... } (only the sources for that standing when given)
--   GetQuestReputation(questID)                  -> { source, ... } of every faction the quest gives reputation to
--   GetNpcReputation(npcID)                      -> { source, ... } for killing that NPC
--   GetItemReputation(itemID)                    -> { source, ... } that use or turn in that item
--   GetFactionProgress(factionID)                -> progress table (see below) or nil
--   GetOverallCompletion()                       -> percent, factionsAtMaximum, factionsCounted
--   GetFactionRewards(factionID)                 -> { { label, unlocked, rewards = { { itemID, name, icon, ... } } } }
--   GetFavouriteFactions()                       -> { factionID, ... } (current character)
--   IsFavouriteFaction(factionID)                -> boolean
--   GetMinimapFactions()                         -> { factionID, ... } marked for the minimap button (current character)
--   OpenFaction(factionID)                       -> opens the reputation frame and shows the faction in the details panel
--   RegisterCallback(owner, event, func)         -> func(event, ...) is called for the event
--   UnregisterCallback(owner, event)
--   UnregisterAllCallbacks(owner)
-- Events: "SourcesUpdated" (the sources changed: data loaded, QuestieDB/BtWQuests read, rewards learned),
--         "FavouritesChanged" (factionID, isFavourite), "QuestRewardLearned" (questID, factionID, amount; retail).
--
-- source = { type = "quest" | "mob" | "item" | "instance" | "general", factionID, name, amount, baseAmount,
--            unknownAmount, repeatable, minStanding, maxStanding, renown, questID, npcID, items = { [itemID] = count },
--            origin = "data" | "generated" | "questieDB" | "btwQuests" | "learned" | "manual" }
--   amount includes the reputation bonuses of the character (racial, buffs), baseAmount doesn't; both nil when
--   unknownAmount. Standings: 1 Hated - 8 Exalted, renown and friendship factions use their own levels.
-- progress = { factionID, name, label, current, max, completion (0 - 1), standing, isRenown, isFriendship, isParagon }
----------------------------------------------------------
local addonName, vars = ...
local REP = vars

local API_VERSION = 1

local API = {}
ReputationGuideAPI = API

---------------------------
-- Callbacks
---------------------------
local callbacks = {}

function REP:FireAPIEvent(event, ...)
  local handlers = callbacks[event]
  if not handlers then return end
  for owner, func in pairs(handlers) do
    local ok, err = pcall(func, event, ...)
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
end

function API.RegisterCallback(owner, event, func)
  assert(owner ~= nil, "ReputationGuideAPI.RegisterCallback: owner is required")
  assert(type(event) == "string", "ReputationGuideAPI.RegisterCallback: event must be a string")
  assert(type(func) == "function", "ReputationGuideAPI.RegisterCallback: func must be a function")
  callbacks[event] = callbacks[event] or {}
  callbacks[event][owner] = func
end

function API.UnregisterCallback(owner, event)
  if callbacks[event] then callbacks[event][owner] = nil end
end

function API.UnregisterAllCallbacks(owner)
  for _, handlers in pairs(callbacks) do handlers[owner] = nil end
end

---------------------------
-- Helpers
---------------------------
local function DeepCopy(value, seen)
  if type(value) ~= "table" then return value end
  seen = seen or {}
  if seen[value] then return seen[value] end
  local copy = {}
  seen[value] = copy
  for key, item in pairs(value) do
    if type(item) ~= "function" then copy[DeepCopy(key, seen)] = DeepCopy(item, seen) end
  end
  return copy
end

local function Origin(source)
  if source.manual then return "manual" end
  if source.learned then return "learned" end
  if source.btwQuests then return "btwQuests" end
  if source.questieDB then return "questieDB" end
  if source.generated then return "generated" end
  return "data"
end

local function SourceName(source)
  local kind = source.kind
  if kind == "quest" and source.id then
    return (REP.GetQuestTitleByID and REP:GetQuestTitleByID(source.id)) or (REP.QuestNames and REP.QuestNames[source.id])
      or (REP.QuestFallbackNames and REP.QuestFallbackNames[source.id]) or source.name
  end
  if kind == "mob" and source.npc then
    return (REP.GetNpcName and REP:GetNpcName(source.npc)) or source.name
  end
  if kind == "instance" and source.instance and REP.zone then
    return REP.zone[source.instance] or source.name
  end
  return source.name or (source.text and REP.GetSourceText and REP:GetSourceText(source.text)) or nil
end

local function Describe(source)
  local factor = 1
  if REP.GetReputationFactor then
    local ok, value = pcall(REP.GetReputationFactor, REP, REP.IsHuman, source.factionID)
    if ok and tonumber(value) then factor = value end
  end
  if source.kind == "general" and source.factor then factor = factor + source.factor end

  local unknown = source.unknownRep and true or false
  local repeatable = source.repeatable
  if source.kind == "quest" and repeatable == nil then repeatable = true end

  local ok, name = pcall(SourceName, source)
  return {
    type = source.kind,
    factionID = source.factionID,
    name = ok and name or nil,
    amount = (not unknown and tonumber(source.rep)) and source.rep * factor or nil,
    baseAmount = (not unknown and tonumber(source.rep)) and source.rep or nil,
    unknownAmount = unknown,
    repeatable = repeatable and true or false,
    minStanding = source.from,
    maxStanding = source.to,
    renown = source.renown and true or false,
    questID = source.kind == "quest" and source.id or nil,
    alsoQuestIDs = DeepCopy(source.alsoIDs),
    npcID = source.npc,
    items = DeepCopy(source.items),
    turnInItems = DeepCopy(source.turnInItems),
    limit = source.limit,
    tooltipOnly = source.tooltipOnly and true or false,
    origin = Origin(source),
  }
end

local function DescribeList(sources, filter)
  local list = {}
  for _, source in ipairs(sources or {}) do
    if not filter or filter(source) then list[#list + 1] = Describe(source) end
  end
  return list
end

---------------------------
-- Version
---------------------------
function API.GetVersion()
  local metadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  return API_VERSION, metadata and metadata(addonName, "Version") or nil
end

function API.RequireVersion(version)
  return type(version) == "number" and version >= 1 and version <= API_VERSION
end

function API.IsReady()
  return type(REP.Sources) == "table" and next(REP.Sources) ~= nil
end

---------------------------
-- Sources
---------------------------
function API.GetFactionSources(factionID, standing)
  if REP.EnsureBtWQuestsLoaded then REP:EnsureBtWQuestsLoaded() end
  factionID, standing = tonumber(factionID), tonumber(standing)
  local sources = factionID and REP.Sources and REP.Sources[factionID]
  if not sources then return {} end
  return DescribeList(sources, standing and function(source)
    return source.from and source.to and source.from <= standing and standing <= source.to
  end or nil)
end

local function Indexed(kind, id)
  if not REP.GetIndexedSources then return {} end
  return DescribeList(REP:GetIndexedSources(kind, id))
end

function API.GetQuestReputation(questID) return Indexed("quest", questID) end
function API.GetNpcReputation(npcID) return Indexed("npc", npcID) end
function API.GetItemReputation(itemID) return Indexed("item", itemID) end

---------------------------
-- Progress
---------------------------
function API.GetFactionProgress(factionID)
  factionID = tonumber(factionID)
  if not factionID or not REP.GetFactionDataByID then return end
  local data = REP:GetFactionDataByID(factionID)
  if type(data) ~= "table" or not data.name then return end

  local name, label, current, max
  if REP.GetFactionProgress then name, label, current, max = REP:GetFactionProgress(factionID, data) end

  local isRenown = REP.Orig_IsMajorFaction and REP.Orig_IsMajorFaction(factionID) and true or false
  local friendship = REP.GetFriendFactionDataByID and REP:GetFriendFactionDataByID(factionID)
  local isFriendship = type(friendship) == "table" and (friendship.isFriend or (friendship.friendshipFactionID or 0) > 0) and true or false
  local isParagon = REP.IsAtParagon and REP:IsAtParagon(factionID, data.reaction) and true or false

  local standing = data.reaction
  if isRenown and REP.Orig_GetMajorFactionData then
    local major = REP.Orig_GetMajorFactionData(factionID)
    standing = major and major.renownLevel or standing
  end

  return {
    factionID = factionID,
    name = name or data.name,
    label = label,
    current = current,
    max = max,
    completion = REP.GetFactionCompletion and REP:GetFactionCompletion(factionID, data) or nil,
    standing = standing,
    isRenown = isRenown,
    isFriendship = isFriendship,
    isParagon = isParagon,
  }
end

function API.GetOverallCompletion()
  if not REP.GetOverallCompletion then return end
  return REP:GetOverallCompletion()
end

---------------------------
-- Rewards
---------------------------
function API.GetFactionRewards(factionID)
  factionID = tonumber(factionID)
  if not factionID or not REP.GetFactionRewards then return {} end
  local ok, groups = pcall(REP.GetFactionRewards, REP, factionID)
  return ok and DeepCopy(groups) or {}
end

---------------------------
-- Favourites and minimap factions (current character)
---------------------------
function API.GetFavouriteFactions()
  local profile = REP.GetCharacterProfile and REP:GetCharacterProfile()
  local list = {}
  for factionID in pairs(profile and profile.FavouriteFactions or {}) do list[#list + 1] = factionID end
  table.sort(list)
  return list
end

function API.IsFavouriteFaction(factionID)
  return REP.IsFavouriteFaction and REP:IsFavouriteFaction(tonumber(factionID)) or false
end

function API.GetMinimapFactions()
  return REP.GetMinimapFactionIDs and REP:GetMinimapFactionIDs() or {}
end

---------------------------
-- Open a faction
---------------------------
local function ShowFaction(factionID)
  local index = REP.GetFactionIndexByID and REP:GetFactionIndexByID(factionID)

  -- Modern clients: the list of the addon when it is used, otherwise the selection of the default list.
  if REP.SelectSortedFaction and REP.IsSortedReputationListActive and REP:IsSortedReputationListActive() then
    if not (REP.SortedSelectionOpen and REP.SelectedFactionID == factionID) then REP:SelectSortedFaction(factionID) end
    return
  end

  if not index or index <= 0 then return end
  REP.SelectedFactionID = factionID
  if REP.Orig_SetSelectedFaction then REP.Orig_SetSelectedFaction(index) end

  -- Classic list: the details of the selected faction.
  if REP.UseClassicPanel or not REP.UseScrollBoxReputationUI then
    if REP.Orig_ReputationDetailFrame then REP.Orig_ReputationDetailFrame:Show() end
    if ReputationFrame_Update then ReputationFrame_Update() end
  end
  if REP.UpdateDetailPanelVisibility then REP:UpdateDetailPanelVisibility() end
  if REP.FillReputationDetailFrameWithData then REP:FillReputationDetailFrameWithData() end
end

function API.OpenFaction(factionID)
  factionID = tonumber(factionID)
  if not factionID or not ReputationFrame then return false end
  if not ReputationFrame:IsVisible() and ToggleCharacter then
    if InCombatLockdown and InCombatLockdown() then return false end
    ToggleCharacter("ReputationFrame")
  end
  C_Timer.After(0, function() pcall(ShowFaction, factionID) end)
  return true
end
