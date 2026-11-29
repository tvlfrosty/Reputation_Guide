----------------------------------------------------------
-- Reputation Guide | QuestieDB (optional dependency) --
-- When the QuestieDB addon is installed (Classic versions and WoW Forever), the quests with a reputation reward
-- are read from it at login instead of the generated files in data/quests, so its updates are used right away.
-- The same rules as tools/questie/generate.lua; the own data (data/factions) stays on top.
-- Without QuestieDB (or with an incompatible version) the generated files are used.
-- Also from QuestieDB: localized quest names and the quest givers (NPC tooltips).
----------------------------------------------------------
local addonName, vars = ...
local REP = vars

local CONTRACT = 4
local BATCH = 400

local REWARD_INDEX = { 10,25,75,150,250,350,500,1000,5,1400,2000,300,60,1500,400,275,1800,2600,3000,3300,7000,900,540,700,999,6000,20,50,2850,130,200,450,100,3750,5000,750,1050 }
local PVP_FACTIONS = { [509] = true, [510] = true, [729] = true, [730] = true, [889] = true, [890] = true }
local ALLIANCE_BITS = { 1, 4, 8, 64, 1024, 2097152, 16777216 }
local HORDE_BITS = { 2, 16, 32, 128, 256, 512, 33554432 }
local RACE_SINCE = { [1] = 0, [2] = 0, [4] = 0, [8] = 0, [16] = 0, [32] = 0, [64] = 0, [128] = 0,
  [512] = 1, [1024] = 1, [256] = 3, [2097152] = 3, [8388608] = 4, [16777216] = 4, [33554432] = 4 }
local THRESHOLDS = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }
local FIELDS = { "name", "questFlags", "specialFlags", "requiredClasses", "requiredRaces", "requiredMinRep",
  "requiredMaxRep", "objectives", "exclusiveTo", "questLevel" }

REP.QuestieDB = { active = false }
REP.QuestStarters = {}

local function has(v, b) v = tonumber(v) or 0 return math.floor(v / b) % 2 == 1 end

local function Standing(value)
  local standing = 1
  for i, t in ipairs(THRESHOLDS) do if value >= t then standing = i end end
  return standing
end

-- Masks and conditions like the generator, for the expansion of this client.
local function Rules(expansion)
  local function FullMask(bits)
    local m = 0
    for _, b in ipairs(bits) do if RACE_SINCE[b] <= expansion then m = m + b end end
    return m
  end
  local fullAlliance, fullHorde = FullMask(ALLIANCE_BITS), FullMask(HORDE_BITS)
  local fullAll = fullAlliance + fullHorde + (expansion >= 4 and 8388608 or 0)
  local allClasses = 1 + 2 + 4 + 8 + 16 + 64 + 128 + 256 + 1024 + (expansion >= 2 and 32 or 0) + (expansion >= 4 and 512 or 0)

  local rules = {}
  function rules.Races(mask)
    if not mask or mask == 0 or mask == fullAlliance or mask == fullHorde or mask >= fullAll then return end
    for b, since in pairs(RACE_SINCE) do
      if since <= expansion and not has(mask, b) then return mask end
    end
  end
  function rules.Classes(mask)
    if not mask or mask == 0 then return end
    for _, b in ipairs({ 1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024 }) do
      if has(allClasses, b) and not has(mask, b) then return mask end
    end
  end
  function rules.Side(races)
    if not races or races == 0 then return end
    local alliance, horde = false, false
    for _, b in ipairs(ALLIANCE_BITS) do if has(races, b) then alliance = true end end
    for _, b in ipairs(HORDE_BITS) do if has(races, b) then horde = true end end
    if alliance and not horde then return "Alliance" end
    if horde and not alliance then return "Horde" end
  end
  return rules
end

local function IsRemoved(name)
  if type(name) ~= "string" then return true end
  local lower = name:lower()
  return name:find("^%s*[%[<]") ~= nil or lower:find("^zz") ~= nil
    or lower:find("deprecated", 1, true) ~= nil or lower:find("depricated", 1, true) ~= nil or lower:find("unused", 1, true) ~= nil
end

local function Available()
  if REP.IsRetail then return false, "retail" end
  if type(LibQuestieDB) ~= "table" or type(QuestDB) ~= "table" then return false, "missing" end
  local ok, result = pcall(LibQuestieDB.RequireContract, CONTRACT)
  if not ok or not result then return false, "contract" end
  return true
end

---------------------------
-- Building the quests
---------------------------
-- Quests of the own data on this client, per faction (the generator skips those as well).
-- Only the version conditions count (not the side, race or class of this character), like the generator.
local CHARACTER_CONDITIONS = { side = true, class = true, notClass = true, race = true, notRace = true, races = true, classes = true, phase = true, untilPhase = true }
local function AppliesToClient(source)
  local copy = {}
  for key, value in pairs(source) do
    if not CHARACTER_CONDITIONS[key] then copy[key] = value end
  end
  return REP:IsSourceAvailable(copy)
end

local function OwnQuests()
  local own = {}
  for _, source in ipairs(REP.SourceRecords) do
    if source.kind == "quest" and source.id and not source.generated and not source.questieDB and AppliesToClient(source) then
      own[source.factionID] = own[source.factionID] or {}
      own[source.factionID][source.id] = true
    end
  end
  return own
end

-- One quest: entries per faction for the reputation rewards it gives.
local function ReadQuest(id, rules, own, byFaction, convert)
  local rewards = QuestDB.reputationReward(id)
  if type(rewards) ~= "table" then return end

  local values = QuestDB.GetAll(id, FIELDS)
  if not values then return end
  local name, questFlags, specialFlags, classes, races, minRep, maxRep, objectives, exclusiveTo, level = unpack(values, 1, values.n)
  if IsRemoved(name) then return end

  local daily, weekly, repeatable = has(questFlags, 4096), has(questFlags, 32768), has(specialFlags, 1)
  local once = not (repeatable or daily or weekly)
  classes = tonumber(classes) or 0

  for _, pair in ipairs(rewards) do
    local faction, value = pair[1], pair[2]
    if convert and value and value ~= 0 then
      local v = REWARD_INDEX[math.abs(value)]
      if v then value = value > 0 and v or -v end
    end
    if faction and value and value > 0 and not (not once and classes ~= 0) and not (own[faction] and own[faction][id]) then
      local from, to = 1, 8
      if type(minRep) == "table" and minRep[1] == faction and minRep[2] then from = Standing(minRep[2]) end
      if type(maxRep) == "table" and maxRep[1] == faction and maxRep[2] then to = math.max(from, Standing(maxRep[2] - 1)) end

      local turnInItems
      if type(objectives) == "table" and type(objectives[3]) == "table" then
        for _, row in ipairs(objectives[3]) do
          if type(row) == "table" and tonumber(row[1]) then
            turnInItems = turnInItems or {}
            turnInItems[#turnInItems + 1] = tonumber(row[1])
          end
        end
      end

      byFaction[faction] = byFaction[faction] or {}
      table.insert(byFaction[faction], {
        id = id, name = name, rep = value, from = from, to = to, side = rules.Side(races), pvp = PVP_FACTIONS[faction],
        once = once, races = rules.Races(races), classes = once and rules.Classes(classes) or nil,
        exclusiveTo = type(exclusiveTo) == "table" and exclusiveTo or nil, turnInItems = turnInItems,
      })
    end
  end
end

-- The sources (Quest{}) per faction, the same quest under several IDs merged into one line.
local function BuildSources(byFaction)
  local Quest = REP:SourceTypes()
  local result, count = {}, 0
  for faction, list in pairs(byFaction) do
    table.sort(list, function(a, b) return a.id < b.id end)
    local unique, byKey = {}, {}
    for _, q in ipairs(list) do
      local key = table.concat({ q.name or "", q.rep, q.from, q.to, q.side or "", tostring(q.once), q.races or "", q.classes or "" }, "|")
      if byKey[key] then
        byKey[key].alsoIDs = byKey[key].alsoIDs or {}
        table.insert(byKey[key].alsoIDs, q.id)
      else
        byKey[key] = q
        table.insert(unique, q)
      end
    end

    local sources = {}
    for _, q in ipairs(unique) do
      local source = Quest{ from = q.from, to = q.to, id = q.id, rep = q.rep, repeatable = not q.once, pvp = q.pvp, side = q.side,
        races = q.races, classes = q.classes, turnInItems = q.turnInItems, questieDB = true }
      if q.once then
        local done, seen = {}, { [q.id] = true }
        for _, other in ipairs(q.alsoIDs or {}) do if not seen[other] then seen[other] = true done[#done + 1] = other end end
        for _, other in ipairs(q.exclusiveTo or {}) do if not seen[other] then seen[other] = true done[#done + 1] = other end end
        if #done > 0 then source.alsoIDs = done end
      end
      sources[#sources + 1] = source
      count = count + 1
    end
    result[faction] = sources
  end
  return result, count
end

-- Localized names and the quest givers of all quests of this client, a few hundred per frame.
local function LoadNamesAndStarters()
  local list = {}
  for _, source in ipairs(REP.SourceRecords) do
    if source.kind == "quest" and source.id and REP:IsSourceAvailable(source) then list[#list + 1] = source end
  end

  local starters, names, index = {}, 0, 1
  local worker = CreateFrame("Frame")
  worker:SetScript("OnUpdate", function(self)
    local last = math.min(#list, index + BATCH - 1)
    for i = index, last do
      local source = list[i]
      pcall(function()
        local ids = { source.id }
        for _, other in ipairs(source.alsoIDs or {}) do ids[#ids + 1] = other end
        for _, id in ipairs(ids) do
          local name = QuestDB.name(id)
          if type(name) == "string" and name ~= "" then REP.QuestNames[id] = name names = names + 1 end
        end

        local startedBy = QuestDB.startedBy(source.id)
        local npcs = type(startedBy) == "table" and startedBy[1]
        if type(npcs) == "table" then
          for _, npcID in ipairs(npcs) do
            starters[npcID] = starters[npcID] or {}
            table.insert(starters[npcID], source)
          end
        end
      end)
    end
    index = last + 1
    if index > #list then
      self:SetScript("OnUpdate", nil)
      REP.QuestStarters = starters
      REP.QuestieDB.names = names
      if REP.RefreshSourcesList then REP:RefreshSourcesList() end
    end
  end)
end

local function Apply(byFaction)
  local sources, count = BuildSources(byFaction)

  -- The generated quests out (kept for /rep questiedb compare), the QuestieDB quests in.
  local records, generated = {}, {}
  for _, source in ipairs(REP.SourceRecords) do
    if source.generated then generated[#generated + 1] = source
    elseif not source.questieDB then records[#records + 1] = source end
  end
  REP.SourceRecords = records
  REP.QuestieDB.generatedRecords = generated

  local factions = 0
  for faction, list in pairs(sources) do
    factions = factions + 1
    REP:RegisterFaction(faction, list)
  end

  REP.QuestieDB.active = true
  REP.QuestieDB.quests = count
  REP.QuestieDB.factions = factions
  REP.QuestieDB.version = REP.GetAddOnMetadata and REP:GetAddOnMetadata("QuestieDB", "Version")

  REP:ReindexSources()
  LoadNamesAndStarters()
end

function REP:InitQuestieDB()
  if REP.QuestieDB.started then return end
  REP.QuestieDB.started = true

  local ok, reason = Available()
  if not ok then REP.QuestieDB.reason = reason return end

  local ids = QuestDB.GetAllIds()
  if type(ids) ~= "table" then REP.QuestieDB.reason = "missing" return end

  local rules = Rules(REP.IsForever and 0 or (REP.ExpansionIndex or 0))
  local convert = not REP.IsForever and (REP.ExpansionIndex or 0) >= 3
  local own = OwnQuests()
  local byFaction = {}
  local index = 1

  -- A few hundred quests per frame, so the login doesn't stall.
  local worker = CreateFrame("Frame")
  worker:SetScript("OnUpdate", function(self)
    local last = math.min(#ids, index + BATCH - 1)
    for i = index, last do
      local okRead, err = pcall(ReadQuest, ids[i], rules, own, byFaction, convert)
      if not okRead then REP.QuestieDB.lastError = err end
    end
    index = last + 1
    if index > #ids then
      self:SetScript("OnUpdate", nil)
      local okApply, err = pcall(Apply, byFaction)
      if not okApply then
        REP.QuestieDB.active = false
        REP.QuestieDB.reason = "error"
        REP.QuestieDB.lastError = err
      end
    end
  end)
end

---------------------------
-- /rep questiedb [compare]
---------------------------
function REP:PrintQuestieDBStatus()
  local status = REP.QuestieDB
  if status.active then
    REP:Print(string.format(REP_TXT.questieDBActive, tostring(status.version or "?"), status.quests or 0, status.factions or 0))
  elseif status.started and not status.reason then
    REP:Print(REP_TXT.questieDBLoading)
  else
    REP:Print(REP_TXT["questieDB_"..tostring(status.reason or "missing")] or REP_TXT.questieDB_missing)
  end
  if status.lastError then REP:Print("QuestieDB: "..tostring(status.lastError)) end
end

local function Key(source)
  return source.factionID..":"..source.id
end

function REP:CompareQuestieDB()
  local status = REP.QuestieDB
  if not status.active then REP:PrintQuestieDBStatus() return end

  local generated, runtime = {}, {}
  -- Every quest of this client, not only those of this character (side, race and class are part of the comparison).
  -- QuestieDB leaves out the rewards of the other side's general faction (Horde 67 / Alliance 469) for this character.
  local otherSide = REP.IsAlliance and 67 or 469
  for _, source in ipairs(status.generatedRecords or {}) do
    if source.factionID ~= otherSide and AppliesToClient(source) then generated[Key(source)] = source end
  end
  for _, source in ipairs(REP.SourceRecords) do
    if source.questieDB and source.factionID ~= otherSide and AppliesToClient(source) then runtime[Key(source)] = source end
  end

  local lines = { "change\tfactionID\tquestID\tname\tfile\tQuestieDB" }
  local function Name(id) return REP.QuestNames[id] or REP.QuestNamesEnglish[id] or "" end
  local function Describe(s)
    return string.format("%s %d-%d%s%s%s%s", tostring(s.rep), s.from or 0, s.to or 0, s.repeatable == false and " once" or "",
      s.side and (" "..s.side) or "", s.races and (" races "..s.races) or "", s.classes and (" classes "..s.classes) or "")
  end

  for key, source in pairs(runtime) do
    local old = generated[key]
    if not old then
      lines[#lines + 1] = string.format("new\t%d\t%d\t%s\t\t%s", source.factionID, source.id, Name(source.id), Describe(source))
    elseif Describe(old) ~= Describe(source) then
      lines[#lines + 1] = string.format("changed\t%d\t%d\t%s\t%s\t%s", source.factionID, source.id, Name(source.id), Describe(old), Describe(source))
    end
  end
  for key, source in pairs(generated) do
    if not runtime[key] then
      lines[#lines + 1] = string.format("removed\t%d\t%d\t%s\t%s\t", source.factionID, source.id, Name(source.id), Describe(source))
    end
  end

  local header = table.remove(lines, 1)
  table.sort(lines)
  table.insert(lines, 1, header)
  REP:ShowRecordedSourcesExport(table.concat(lines, "\n"), string.format(REP_TXT.questieDBCompare, #lines - 1))
end
