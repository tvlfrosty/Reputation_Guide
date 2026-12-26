----------------------------------------------------------
-- Reputation Guide | Retail quests: BtWQuests and learned rewards --
-- Retail only. Two extra sources of quests with a reputation reward, the own data (data/factions) stays on top:
--   learned   rewards the game showed: world quests on the opened world map (and its zones), the quest log and
--             quest offers; turn-ins seen by /rep record. Saved account wide in
--             REP_Data.Global.LearnedQuests[questID] = { name = "...", repeatable = true, rewards = { [factionID] = amount } }
--             amount 0: the quest gives reputation, the amount isn't known yet (shown as "?"); repeatable ones
--             (world quests) only on tooltips until the amount is known.
--   BtWQuests the quest database of the BtWQuests addon (optional), its expansion modules are loaded after login.
-- A learned amount replaces the BtWQuests amount of the same quest.
----------------------------------------------------------
local addonName, vars = ...
local REP = vars

local BATCH = 500
local LOAD_INTERVAL = 0.5 -- seconds between two modules
local SIDE_RESTRICTIONS = { [923] = "Horde", [924] = "Alliance" }
local SKIPPED_FACTIONS = { [1168] = true } -- guild

REP.BtWQuests = { active = false }
REP.LearnedQuestsStatus = { quests = 0 }

local btwRecords = {}
local learnedRecords = {}

local function IsSecret(value)
  return issecretvalue and issecretvalue(value) or false
end

local function Clean(value)
  if value == nil or IsSecret(value) then return nil end
  return value
end

local AddOns = C_AddOns or {}
local GetNumAddOns = AddOns.GetNumAddOns or GetNumAddOns
local GetAddOnMetadata = AddOns.GetAddOnMetadata or GetAddOnMetadata
local GetAddOnInfo = AddOns.GetAddOnInfo or GetAddOnInfo
local IsAddOnLoaded = AddOns.IsAddOnLoaded or IsAddOnLoaded
local IsAddOnLoadOnDemand = AddOns.IsAddOnLoadOnDemand or IsAddOnLoadOnDemand
local LoadAddOn = AddOns.LoadAddOn or LoadAddOn
local GetAddOnEnableState = AddOns.GetAddOnEnableState or GetAddOnEnableState

---------------------------
-- Ranges
---------------------------
-- Renown factions and friendships count in their own levels (up to 40 covers all of them), the others 1 - 8.
local function Range(factionID, maxRank)
  local isMajor = REP.Orig_IsMajorFaction and REP.Orig_IsMajorFaction(factionID)
  if isMajor then return 1, (REP.MaxFactionLevel and REP.MaxFactionLevel[factionID]) or 40, true end
  local friend = REP.GetFriendFactionDataByID and REP:GetFriendFactionDataByID(factionID)
  if friend then return 1, 40, true end
  local to = 8
  if tonumber(maxRank) and maxRank >= 1 and maxRank < 8 then to = maxRank end
  return 1, to, nil
end

---------------------------
-- Own quests (they stay on top)
---------------------------
local function OwnQuests()
  local own = {}
  for _, source in ipairs(REP.SourceRecords) do
    if source.kind == "quest" and source.id and not source.btwQuests and not source.learned and REP:IsSourceAvailable(source) then
      own[source.factionID] = own[source.factionID] or {}
      own[source.factionID][source.id] = true
      for _, id in ipairs(source.alsoIDs or {}) do own[source.factionID][id] = true end
    end
  end
  return own
end

local function IsOwn(own, factionID, questID)
  return own[factionID] and own[factionID][questID]
end

---------------------------
-- Learned rewards
---------------------------
local function LearnedStore()
  if not REP_Data or not REP_Data.Global then return end
  REP_Data.Global.LearnedQuests = REP_Data.Global.LearnedQuests or {}
  return REP_Data.Global.LearnedQuests
end

local function BuildLearned(own)
  local Quest = REP:SourceTypes()
  local list, known = {}, {}
  local store = LearnedStore() or {}
  local count = 0

  for questID, quest in pairs(store) do
    questID = tonumber(questID)
    if questID and type(quest) == "table" and type(quest.rewards) == "table" then
      for factionID, amount in pairs(quest.rewards) do
        factionID = tonumber(factionID)
        amount = tonumber(amount) or 0
        if factionID and not SKIPPED_FACTIONS[factionID] and not IsOwn(own, factionID, questID) then
          local from, to, renown = Range(factionID)
          local source = Quest{ from = from, to = to, renown = renown, id = questID, name = quest.name, rep = amount,
            repeatable = quest.repeatable and true or false, unknownRep = amount <= 0 or nil, learned = true }
          -- World quests (repeatable) without an amount: tooltips and record mode only, not in the sources list.
          if amount <= 0 and quest.repeatable then source.tooltipOnly = true end
          source.factionID = factionID
          list[#list + 1] = source
          if amount > 0 then
            known[factionID] = known[factionID] or {}
            known[factionID][questID] = true
          end
          count = count + 1
        end
      end
    end
  end

  REP.LearnedQuestsStatus.quests = count
  return list, known
end

-- Puts the learned and BtWQuests quests in the sources (the own data stays as it is).
function REP:RebuildRetailQuests()
  if not REP.IsRetail then return end

  local records = {}
  for _, source in ipairs(REP.SourceRecords) do
    if not source.btwQuests and not source.learned then records[#records + 1] = source end
  end
  REP.SourceRecords = records

  local own = OwnQuests()
  local learned, known = BuildLearned(own)
  local learnedPairs = {}
  for _, source in ipairs(learned) do
    learnedPairs[source.factionID] = learnedPairs[source.factionID] or {}
    learnedPairs[source.factionID][source.id] = true
    table.insert(REP.SourceRecords, source)
  end
  learnedRecords = learned

  local btwCount = 0
  for _, source in ipairs(btwRecords) do
    local f, id = source.factionID, source.id
    if not IsOwn(own, f, id) and not (known[f] and known[f][id]) then
      -- A learned quest without amount: the BtWQuests amount is used (the learned line goes).
      if learnedPairs[f] and learnedPairs[f][id] then
        for i = #REP.SourceRecords, 1, -1 do
          local other = REP.SourceRecords[i]
          if other.learned and other.factionID == f and other.id == id then
            source.repeatable = other.repeatable
            table.remove(REP.SourceRecords, i)
          end
        end
      end
      table.insert(REP.SourceRecords, source)
      btwCount = btwCount + 1
    end
  end
  REP.BtWQuests.used = btwCount

  REP:ReindexSources()
end

local rebuildPending
local function ScheduleRebuild()
  if rebuildPending then return end
  rebuildPending = true
  C_Timer.After(1, function()
    rebuildPending = nil
    REP:RebuildRetailQuests()
  end)
end

-- amount: the reward (without bonuses), 0 when only known that the quest gives reputation.
-- Returns true when something changed.
function REP:LearnQuestReward(questID, factionID, amount, name, repeatable)
  if not REP.IsRetail then return end
  questID, factionID, amount = tonumber(Clean(questID)), tonumber(Clean(factionID)), tonumber(Clean(amount)) or 0
  if not questID or questID <= 0 or not factionID or factionID <= 0 or SKIPPED_FACTIONS[factionID] then return end
  local store = LearnedStore()
  if not store then return end

  local quest = store[questID]
  if not quest then
    quest = { rewards = {} }
    store[questID] = quest
  end
  quest.rewards = quest.rewards or {}

  local changed = false
  name = Clean(name)
  if type(name) == "string" and name ~= "" and quest.name ~= name then quest.name = name end
  if repeatable and not quest.repeatable then quest.repeatable = true changed = true end

  local old = quest.rewards[factionID]
  amount = math.floor(amount * 100 + 0.5) / 100
  if old == nil or (amount > 0 and old ~= amount) then
    quest.rewards[factionID] = amount
    changed = true
  end

  if changed then
    ScheduleRebuild()
    if REP.FireAPIEvent then REP:FireAPIEvent("QuestRewardLearned", questID, factionID, quest.rewards[factionID]) end
  end
  return changed
end

function REP:MarkLearnedQuestRepeatable(questID)
  local store = LearnedStore()
  local quest = store and store[questID]
  if quest and not quest.repeatable then
    quest.repeatable = true
    ScheduleRebuild()
  end
end

---------------------------
-- Reading the rewards from the game
---------------------------
local pendingData = {}

local function QuestTitle(questID)
  local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and Clean(C_QuestLog.GetTitleForQuestID(questID))
  if not title and C_TaskQuest and C_TaskQuest.GetQuestInfoByQuestID then
    title = Clean((C_TaskQuest.GetQuestInfoByQuestID(questID)))
  end
  return title
end

local function IsWorldQuest(questID)
  if C_QuestLog and C_QuestLog.IsWorldQuest then return Clean(C_QuestLog.IsWorldQuest(questID)) and true or false end
  if QuestUtils_IsQuestWorldQuest then return Clean(QuestUtils_IsQuestWorldQuest(questID)) and true or false end
  return false
end

local function IsRepeatable(questID, frequency)
  if IsWorldQuest(questID) then return true end
  frequency = tonumber(Clean(frequency))
  if frequency and frequency > 0 then return true end
  if C_QuestLog and C_QuestLog.IsRepeatableQuest and Clean(C_QuestLog.IsRepeatableQuest(questID)) then return true end
  return false
end

local function LearnRewardList(questID, rewards, name, repeatable)
  if type(rewards) ~= "table" or IsSecret(rewards) then return false end
  local found = false
  for _, reward in ipairs(rewards) do
    local factionID = type(reward) == "table" and tonumber(Clean(reward.factionID))
    local amount = type(reward) == "table" and tonumber(Clean(reward.rewardAmount))
    if factionID and amount and amount > 0 then
      REP:LearnQuestReward(questID, factionID, amount, name, repeatable)
      found = true
    end
  end
  return found
end

-- One quest of the map or the quest log.
local function LearnQuest(questID, frequency, isTask)
  questID = tonumber(Clean(questID))
  if not questID or questID <= 0 then return end

  if HaveQuestRewardData and not HaveQuestRewardData(questID) then
    if not pendingData[questID] and C_TaskQuest and C_TaskQuest.RequestPreloadRewardData then
      pendingData[questID] = { frequency = frequency, isTask = isTask }
      C_TaskQuest.RequestPreloadRewardData(questID)
    end
    return
  end
  pendingData[questID] = nil

  local name = QuestTitle(questID)
  local repeatable = IsRepeatable(questID, frequency)
  local rewards = C_QuestLog and C_QuestLog.GetQuestLogMajorFactionReputationRewards
    and C_QuestLog.GetQuestLogMajorFactionReputationRewards(questID)
  local found = LearnRewardList(questID, rewards, name, repeatable)

  -- World quests of other factions: only known that they give reputation.
  if isTask and C_TaskQuest and C_TaskQuest.GetQuestInfoByQuestID then
    local _, factionID = C_TaskQuest.GetQuestInfoByQuestID(questID)
    factionID = tonumber(Clean(factionID))
    local gives = factionID and factionID > 0 and C_QuestLog.DoesQuestAwardReputationWithFaction
      and Clean(C_QuestLog.DoesQuestAwardReputationWithFaction(questID, factionID))
    if gives then
      local store = LearnedStore()
      local known = store and store[questID] and store[questID].rewards and store[questID].rewards[factionID]
      if not known then REP:LearnQuestReward(questID, factionID, 0, name, repeatable) end
    end
  end
  return found
end

local MAP_TYPE_ZONE = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
local GetQuestsOnMap = C_TaskQuest and (C_TaskQuest.GetQuestsOnMap or C_TaskQuest.GetQuestsForPlayerByMapID)
local scannedMaps = {}

local function ScanMap(mapID)
  if not mapID or not GetQuestsOnMap then return end
  local now = GetTime()
  if scannedMaps[mapID] and now - scannedMaps[mapID] < 30 then return end
  scannedMaps[mapID] = now

  local maps = { mapID }
  if C_Map and C_Map.GetMapChildrenInfo then
    local children = C_Map.GetMapChildrenInfo(mapID, MAP_TYPE_ZONE, false)
    for _, child in ipairs(type(children) == "table" and children or {}) do
      if child.mapID then maps[#maps + 1] = child.mapID end
    end
  end

  for _, id in ipairs(maps) do
    local ok, quests = pcall(GetQuestsOnMap, id)
    if ok and type(quests) == "table" then
      for _, info in ipairs(quests) do
        local questID = type(info) == "table" and (info.questID or info.questId)
        if questID then pcall(LearnQuest, questID, nil, true) end
      end
    end
  end
end

local function ScanQuestLog()
  if not C_QuestLog or not C_QuestLog.GetNumQuestLogEntries or not C_QuestLog.GetInfo then return end
  for i = 1, C_QuestLog.GetNumQuestLogEntries() do
    local info = C_QuestLog.GetInfo(i)
    if type(info) == "table" and not Clean(info.isHeader) and Clean(info.questID) then
      pcall(LearnQuest, info.questID, info.frequency, Clean(info.isTask))
    end
  end
end

-- The quest frame (offer or turn-in): the rewards it shows.
local function ScanQuestFrame()
  local questID = GetQuestID and tonumber(Clean(GetQuestID()))
  if not questID or questID <= 0 then return end

  local repeatable = (QuestIsDaily and Clean(QuestIsDaily())) or (QuestIsWeekly and Clean(QuestIsWeekly())) or IsRepeatable(questID)
  local name = GetTitleText and Clean(GetTitleText()) or QuestTitle(questID)
  local offer = C_QuestOffer
  local rewards
  if offer then
    local fn = offer.GetQuestOfferMajorFactionReputationRewards or offer.GetQuestRewardMajorFactionReputationRewards
    if fn then
      local ok, result = pcall(fn)
      if ok then rewards = result end
    end
  end
  if not rewards and C_QuestLog and C_QuestLog.GetQuestLogMajorFactionReputationRewards then
    rewards = C_QuestLog.GetQuestLogMajorFactionReputationRewards(questID)
  end
  LearnRewardList(questID, rewards, name, repeatable and true or false)
end

local logPending
local function ScheduleQuestLogScan()
  if logPending then return end
  logPending = true
  C_Timer.After(2, function()
    logPending = nil
    pcall(ScanQuestLog)
  end)
end

local function HookWorldMap()
  if REP.LearnHookedMap or not WorldMapFrame then return end
  REP.LearnHookedMap = true

  local function OnMap()
    C_Timer.After(0.3, function()
      if WorldMapFrame:IsShown() then pcall(ScanMap, WorldMapFrame:GetMapID()) end
    end)
  end
  WorldMapFrame:HookScript("OnShow", OnMap)
  if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", OnMap) end
end

local function InitLearning()
  local frame = CreateFrame("Frame")
  REP:RegisterEventSafe(frame, "QUEST_LOG_UPDATE")
  REP:RegisterEventSafe(frame, "QUEST_ACCEPTED")
  REP:RegisterEventSafe(frame, "QUEST_DETAIL")
  REP:RegisterEventSafe(frame, "QUEST_COMPLETE")
  REP:RegisterEventSafe(frame, "QUEST_DATA_LOAD_RESULT")
  REP:RegisterEventSafe(frame, "ADDON_LOADED")

  frame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" then
      ScheduleQuestLogScan()
    elseif event == "QUEST_DETAIL" or event == "QUEST_COMPLETE" then
      pcall(ScanQuestFrame)
    elseif event == "QUEST_DATA_LOAD_RESULT" then
      local questID = tonumber(Clean(arg1))
      local pending = questID and pendingData[questID]
      if pending then
        pendingData[questID] = nil
        if Clean(arg2) and (not HaveQuestRewardData or HaveQuestRewardData(questID)) then
          pcall(LearnQuest, questID, pending.frequency, pending.isTask)
        end
      end
    elseif event == "ADDON_LOADED" and arg1 == "Blizzard_WorldMap" then
      HookWorldMap()
    end
  end)

  HookWorldMap()
  ScheduleQuestLogScan()
end

---------------------------
-- BtWQuests
---------------------------
local function BtWAvailable()
  if type(BtWQuestsDatabase) ~= "table" or type(BtWQuestsDatabase.questList) ~= "table" then return false end
  return true
end

-- The expansion modules of BtWQuests (load on demand) that are enabled for this character.
local function BtWModules()
  local modules = {}
  if not GetNumAddOns or not GetAddOnMetadata then return modules end
  local character = UnitName("player")
  for i = 1, GetNumAddOns() do
    local name = GetAddOnInfo(i)
    if name and GetAddOnMetadata(i, "X-BtWQuests") and IsAddOnLoadOnDemand(i) then
      if not GetAddOnEnableState or GetAddOnEnableState(name, character) ~= 0 then modules[#modules + 1] = name end
    end
  end
  return modules
end

local function ReadBtWQuest(questID, quest, byKey, list)
  if type(quest) ~= "table" or type(quest.rewards) ~= "table" then return end
  local Quest = REP:SourceTypes()
  for _, reward in ipairs(quest.rewards) do
    if type(reward) == "table" and reward.type == "reputation" then
      local factionID, amount = tonumber(reward.id), tonumber(reward.amount)
      local side = reward.restrictions and SIDE_RESTRICTIONS[reward.restrictions]
      local wrongSide = side and ((side == "Alliance") ~= (REP.IsAlliance and true or false))
      if factionID and amount and amount > 0 and not SKIPPED_FACTIONS[factionID] and not wrongSide then
        local key = factionID..":"..questID
        if not byKey[key] then
          local from, to, renown = Range(factionID, reward.maxRank)
          local source = Quest{ from = from, to = to, renown = renown, id = questID, name = quest.name, rep = amount,
            repeatable = false, side = side, btwQuests = true }
          source.factionID = factionID
          if type(quest.name) == "string" and REP.QuestFallbackNames and not REP.QuestFallbackNames[questID] then
            REP.QuestFallbackNames[questID] = quest.name
          end
          byKey[key] = source
          list[#list + 1] = source
        end
      end
    end
  end
end

local function ReadBtWQuests()
  local tables = {}
  for _, tbl in ipairs(BtWQuestsDatabase.questList) do
    if type(tbl) == "table" then tables[#tables + 1] = tbl end
  end

  local byKey, list = {}, {}
  local tableIndex, key = 1, nil
  local worker = CreateFrame("Frame")
  worker:SetScript("OnUpdate", function(self)
    local done = 0
    while tableIndex <= #tables and done < BATCH do
      local quest
      key, quest = next(tables[tableIndex], key)
      if key == nil then
        tableIndex = tableIndex + 1
      else
        local questID = tonumber(key)
        if questID then
          local ok, err = pcall(ReadBtWQuest, questID, quest, byKey, list)
          if not ok then REP.BtWQuests.lastError = err end
        end
        done = done + 1
      end
    end
    if tableIndex > #tables then
      self:SetScript("OnUpdate", nil)
      btwRecords = list
      REP.BtWQuests.active = true
      REP.BtWQuests.loading = nil
      REP.BtWQuests.quests = #list
      REP.BtWQuests.version = GetAddOnMetadata and GetAddOnMetadata("BtWQuests", "Version")
      local ok, err = pcall(REP.RebuildRetailQuests, REP)
      if not ok then REP.BtWQuests.lastError = err end
    end
  end)
end

local btwLoadStarted

local function LoadBtWModules()
  local modules = BtWModules()
  REP.BtWQuests.modules = #modules
  local index = 1

  local function Next()
    if InCombatLockdown and InCombatLockdown() then
      C_Timer.After(2, Next)
      return
    end
    while modules[index] and IsAddOnLoaded and IsAddOnLoaded(modules[index]) do
      index = index + 1
    end
    local name = modules[index]
    if not name then
      ReadBtWQuests()
      return
    end
    index = index + 1
    pcall(LoadAddOn, name)
    C_Timer.After(LOAD_INTERVAL, Next)
  end
  Next()
end

-- Lazily loads BtWQuests expansion modules on first need (reputation UI open, quest tooltip/lookup,
-- API query, or /rep btwquests) instead of force-loading all expansion databases right after login.
function REP:EnsureBtWQuestsLoaded()
  if not REP.IsRetail or btwLoadStarted then return end
  if not BtWAvailable() then
    REP.BtWQuests.reason = "missing"
    return
  end

  btwLoadStarted = true
  REP.BtWQuests.loading = true
  LoadBtWModules()
end

---------------------------
-- Start
---------------------------
function REP:InitRetailQuests()
  if not REP.IsRetail or REP.RetailQuestsStarted then return end
  REP.RetailQuestsStarted = true

  pcall(InitLearning)
  pcall(REP.RebuildRetailQuests, REP)

  if BtWAvailable() then
    if ReputationFrame and ReputationFrame.HookScript then
      ReputationFrame:HookScript("OnShow", function() REP:EnsureBtWQuestsLoaded() end)
      if ReputationFrame:IsVisible() then REP:EnsureBtWQuestsLoaded() end
    end
  else
    REP.BtWQuests.reason = "missing"
  end
end

---------------------------
-- /rep btwquests, /rep learned
---------------------------
function REP:PrintBtWQuestsStatus()
  local status = REP.BtWQuests
  if not REP.IsRetail then
    REP:Print(REP_TXT.btwQuests_retail)
  elseif status.active then
    REP:Print(string.format(REP_TXT.btwQuestsActive, tostring(status.version or "?"), status.quests or 0, status.used or 0, status.modules or 0))
  else
    if not status.loading and BtWAvailable() then REP:EnsureBtWQuestsLoaded() end
    if status.loading then
      REP:Print(REP_TXT.btwQuestsLoading)
    else
      REP:Print(REP_TXT.btwQuests_missing)
    end
  end
  if status.lastError then REP:Print("BtWQuests: "..tostring(status.lastError)) end
end

local function LearnedLines()
  local store = LearnedStore() or {}
  local lines = { "questID\tname\tfactionID\tfactionName\trep\trepeatable" }
  local ids = {}
  for questID in pairs(store) do ids[#ids + 1] = tonumber(questID) end
  table.sort(ids)
  local known, unknown = 0, 0
  for _, questID in ipairs(ids) do
    local quest = store[questID]
    local factions = {}
    for factionID in pairs(quest.rewards or {}) do factions[#factions + 1] = tonumber(factionID) end
    table.sort(factions)
    for _, factionID in ipairs(factions) do
      local amount = quest.rewards[factionID]
      local data = REP.GetFactionDataByID and REP:GetFactionDataByID(factionID)
      local factionName = type(data) == "table" and Clean(data.name) or ""
      lines[#lines + 1] = string.format("%d\t%s\t%d\t%s\t%s\t%s", questID, tostring(quest.name or ""):gsub("[\t\n]", " "),
        factionID, tostring(factionName), amount and amount > 0 and tostring(amount) or "?", quest.repeatable and "yes" or "no")
      if amount and amount > 0 then known = known + 1 else unknown = unknown + 1 end
    end
  end
  return lines, known, unknown
end

function REP:PrintLearnedQuests()
  local _, known, unknown = LearnedLines()
  REP:Print(string.format(REP_TXT.learnedStatus, known, unknown))
end

function REP:ShowLearnedQuests()
  local lines, known, unknown = LearnedLines()
  REP:ShowRecordedSourcesExport(table.concat(lines, "\n"), string.format(REP_TXT.learnedExport, known + unknown))
end

function REP:ClearLearnedQuests()
  if not REP_Data or not REP_Data.Global then return end
  REP_Data.Global.LearnedQuests = {}
  REP:RebuildRetailQuests()
  REP:Print(REP_TXT.learnedCleared)
end
