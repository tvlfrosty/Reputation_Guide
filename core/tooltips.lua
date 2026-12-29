----------------------------------------------------------
-- Reputation Guide | Tooltips --
-- Reputation lines on quest (links and quest log), mob and item tooltips, from the sources of this client.
-- Only hooks (TooltipDataProcessor, HookScript, hooksecurefunc) on Blizzard tooltips.
----------------------------------------------------------
local addonName, vars = ...
local REP = vars

local MAX_LINES = 6
local HEADER_COLOR = { 1, 0.82, 0 }
local ACTIVE_COLOR = { 0.4, 1, 0.4 }
local INACTIVE_COLOR = { 0.55, 0.55, 0.55 }

local function IsSecret(value)
  return issecretvalue and issecretvalue(value) or false
end

local function Setting(key)
  return REP_Data and REP_Data.Global and REP_Data.Global[key] ~= false
end

---------------------------
-- Index of the sources
---------------------------
local indexedFrom, byQuest, byNpc, byName, byItem
local useNames = GetLocale and (GetLocale() == "enUS" or GetLocale() == "enGB")

local function Add(index, key, source)
  if key == nil then return end
  index[key] = index[key] or {}
  table.insert(index[key], source)
end

local function BuildIndex()
  if indexedFrom == REP.Sources then return end
  indexedFrom = REP.Sources
  byQuest, byNpc, byName, byItem = {}, {}, {}, {}

  for _, sources in pairs(REP.Sources or {}) do
    for _, source in ipairs(sources) do
      if source.kind == "quest" then
        Add(byQuest, source.id, source)
        for _, id in ipairs(source.alsoIDs or {}) do Add(byQuest, id, source) end
      elseif source.kind == "mob" then
        if source.npc then Add(byNpc, source.npc, source)
        elseif source.name then Add(byName, source.name, source) end
      end
      if (source.kind == "item" or source.kind == "quest") and source.items then
        for itemID in pairs(source.items) do Add(byItem, itemID, source) end
      end
      -- Items asked for by the quests from QuestieDB (no counts), unless the quest already lists them.
      if source.kind == "quest" and source.turnInItems then
        for _, itemID in ipairs(source.turnInItems) do
          if not (source.items and source.items[itemID]) then Add(byItem, itemID, source) end
        end
      end
    end
  end
end

-- For the addon API (core/api.lua): the sources of a quest, NPC or item (the same ones the tooltips show).
function REP:GetIndexedSources(kind, id)
  if kind == "quest" and REP.EnsureBtWQuestsLoaded then REP:EnsureBtWQuestsLoaded() end
  BuildIndex()
  id = tonumber(id)
  local index = (kind == "quest" and byQuest) or (kind == "npc" and byNpc) or (kind == "item" and byItem)
  return index and id and index[id] or nil
end

---------------------------
-- Lines
---------------------------
local function FactionName(factionID)
  local data = REP.GetFactionDataByID and REP:GetFactionDataByID(factionID)
  local name = type(data) == "table" and data.name
  if type(name) == "string" and name ~= "" and not IsSecret(name) then return name end
end

-- "until <standing>": the standing where the source stops counting (the one after source.to).
local function UntilText(source, standingType)
  local to = source.to
  if not to then return end
  if standingType == "renown" then
    local max = REP.MaxFactionLevel and REP.MaxFactionLevel[source.factionID]
    if max and to < max then return string.format(REP_TXT.tooltipUntil, (REP_TXT.renown or "Renown").." "..(to + 1)) end
  elseif standingType == "reaction" or standingType == nil then
    local label = to < 8 and REP_TXT.STAND_LV and REP_TXT.STAND_LV[to + 1]
    if label then return string.format(REP_TXT.tooltipUntil, label) end
  end
end

local function FormatRep(value)
  if math.floor(value) == value then return tostring(value) end
  return string.format("%.1f", value)
end

local seenSources = {}
local unitSourcesScratch = {}

local function FormatItemExtra(source, itemID)
  local count = source.items and source.items[itemID]
  local text = count and count > 1 and string.format(REP_TXT.tooltipPerItems, count) or nil
  if source.kind == "quest" then text = (text and text.." " or "")..REP_TXT.tooltipQuest end
  return text
end

-- extra(source, extraArg) returns an optional text after the amount (e.g. the number of items).
local function AddSourceLines(tooltip, sources, extra, hideDone, extraArg)
  if not sources or #sources == 0 then return false end

  for k in pairs(seenSources) do seenSources[k] = nil end

  local shown = 0
  for i = 1, #sources do
    if shown >= MAX_LINES then break end
    local source = sources[i]
    local factionID = source.factionID
    local name = factionID and FactionName(factionID)

    if name then
      local key = tostring(factionID)..":"..tostring(source.rep)..":"..tostring(source.kind)
      if not seenSources[key] then
        local done = source.kind == "quest" and source.repeatable == false and REP.IsQuestDone and REP:IsQuestDone(source.id, source.alsoIDs) or false
        if not (hideDone and done) then
          seenSources[key] = true

          if shown == 0 then tooltip:AddLine(REP_TXT.tooltipReputation, HEADER_COLOR[1], HEADER_COLOR[2], HEADER_COLOR[3]) end
          shown = shown + 1

          local standing, standingType = REP:GetSourceStanding(factionID)
          local active = not standing or (source.from and source.to and standing >= source.from and standing <= source.to)

          local factor = REP.GetReputationFactor and REP:GetReputationFactor(REP.IsHuman, factionID) or 1
          local amount = source.unknownRep and "+?" or "+"..FormatRep((tonumber(source.rep) or 0) * factor)
          local more = extra and extra(source, extraArg)
          if more then amount = amount.." "..more end

          local note
          if done then note = REP_TXT.tooltipDone
          elseif not active then note = REP_TXT.tooltipNotNow
          else note = UntilText(source, standingType) end
          if note then amount = amount.." ("..note..")" end

          local color = (active and not done) and ACTIVE_COLOR or INACTIVE_COLOR
          tooltip:AddDoubleLine("  "..name, amount, 1, 1, 1, color[1], color[2], color[3])
        end
      end
    end
  end

  for k in pairs(seenSources) do seenSources[k] = nil end

  return shown > 0
end

local function AddQuestLines(tooltip, questID)
  if not Setting("ShowQuestTooltips") or not questID or IsSecret(questID) then return false end
  if REP.EnsureBtWQuestsLoaded then REP:EnsureBtWQuestsLoaded() end
  questID = tonumber(questID)
  if not questID then return false end
  BuildIndex()
  local list = byQuest[questID]
  if not list then return false end
  return AddSourceLines(tooltip, list)
end

local function AddUnitLines(tooltip, guid, name)
  local showMobs, showQuests = Setting("ShowMobTooltips"), Setting("ShowQuestTooltips")
  if not showMobs and not showQuests then return false end
  if type(guid) ~= "string" or IsSecret(guid) then return false end
  local unitType, _, _, _, _, npcID = strsplit("-", guid)
  if unitType ~= "Creature" and unitType ~= "Vehicle" then return false end
  npcID = tonumber(npcID)

  local mobs
  if showMobs then
    BuildIndex()
    mobs = npcID and byNpc[npcID] or nil
    if not mobs and useNames and type(name) == "string" and not IsSecret(name) then mobs = byName[name] end
  end
  -- Quest givers (QuestieDB): the reputation quests of this NPC the character hasn't done.
  local starters = showQuests and npcID and REP.QuestStarters and REP.QuestStarters[npcID] or nil

  if not mobs and not starters then return false end
  if mobs and not starters then
    return AddSourceLines(tooltip, mobs, nil, true)
  end
  if starters and not mobs then
    return AddSourceLines(tooltip, starters, nil, true)
  end

  local count = 0
  for i = 1, #mobs do
    count = count + 1
    unitSourcesScratch[count] = mobs[i]
  end
  for i = 1, #starters do
    count = count + 1
    unitSourcesScratch[count] = starters[i]
  end
  local result = AddSourceLines(tooltip, unitSourcesScratch, nil, true)
  for i = 1, count do
    unitSourcesScratch[i] = nil
  end
  return result
end

local function AddItemLines(tooltip, itemID)
  if not Setting("ShowItemTooltips") or not itemID or IsSecret(itemID) then return false end
  itemID = tonumber(itemID)
  if not itemID then return false end
  BuildIndex()
  local list = byItem[itemID]
  if not list then return false end
  return AddSourceLines(tooltip, list, FormatItemExtra, true, itemID)
end

---------------------------
-- Hooks
---------------------------
local function ItemIDFromLink(link)
  if type(link) ~= "string" or IsSecret(link) then return end
  return tonumber(link:match("item:(%d+)"))
end

local function QuestIDFromLink(link)
  if type(link) ~= "string" or IsSecret(link) then return end
  return tonumber(link:match("quest:(%d+)"))
end

local function OnUnitTooltip(tooltip)
  if not tooltip.GetUnit then return end
  local _, unit = tooltip:GetUnit()
  if not unit or IsSecret(unit) then return end
  if UnitIsPlayer(unit) then return end
  if AddUnitLines(tooltip, UnitGUID(unit), UnitName(unit)) then tooltip:Show() end
end

local function OnItemTooltip(tooltip)
  if not tooltip.GetItem then return end
  local _, link = tooltip:GetItem()
  if AddItemLines(tooltip, ItemIDFromLink(link)) then tooltip:Show() end
end

local function OnHyperlink(tooltip, link)
  if AddQuestLines(tooltip, QuestIDFromLink(link)) then tooltip:Show() end
end

local function HookTooltipData()
  local processor = TooltipDataProcessor
  local types = Enum and Enum.TooltipDataType
  if not (processor and processor.AddTooltipPostCall and types) then return false end

  processor.AddTooltipPostCall(types.Unit, function(tooltip, data)
    if tooltip ~= GameTooltip or not data then return end
    local guid = data.guid
    if guid == nil and tooltip.GetUnit then
      local _, unit = tooltip:GetUnit()
      if unit and not IsSecret(unit) then guid = UnitGUID(unit) end
    end
    local name
    if tooltip.GetUnit then name = tooltip:GetUnit() end
    AddUnitLines(tooltip, guid, name)
  end)

  processor.AddTooltipPostCall(types.Item, function(tooltip, data)
    if not data or IsSecret(data.id) then return end
    AddItemLines(tooltip, data.id)
  end)

  if types.Quest then
    processor.AddTooltipPostCall(types.Quest, function(tooltip, data)
      if not data or IsSecret(data.id) then return end
      AddQuestLines(tooltip, data.id)
    end)
    REP.QuestTooltipDataHooked = true
  end
  return true
end

local function HookTooltipScripts(tooltip)
  if not tooltip or not tooltip.HookScript then return end
  if tooltip:HasScript("OnTooltipSetUnit") then tooltip:HookScript("OnTooltipSetUnit", OnUnitTooltip) end
  if tooltip:HasScript("OnTooltipSetItem") then tooltip:HookScript("OnTooltipSetItem", OnItemTooltip) end
end

local function HookQuestLog()
  -- Retail quest log (world map side panel): the game shows its own tooltip, the lines are added below.
  if QuestMapLogTitleButton_OnEnter then
    hooksecurefunc("QuestMapLogTitleButton_OnEnter", function(button)
      local questID = button and button.questID
      if GameTooltip:IsOwned(button) and AddQuestLines(GameTooltip, questID) then GameTooltip:Show() end
    end)
  end

  -- Classic quest log: no tooltip of its own, a tooltip with only the reputation lines.
  if QuestLogTitleButton_OnEnter and GetQuestLogTitle then
    hooksecurefunc("QuestLogTitleButton_OnEnter", function(button)
      if not button or not button.GetID then return end
      local index = button:GetID() + (FauxScrollFrame_GetOffset and QuestLogListScrollFrame and FauxScrollFrame_GetOffset(QuestLogListScrollFrame) or 0)
      local title, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(index)
      if isHeader or not questID then return end

      GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
      GameTooltip:SetText(title or "", 1, 1, 1)
      if AddQuestLines(GameTooltip, questID) then GameTooltip:Show() else GameTooltip:Hide() end

      if not button.REP_LeaveHooked and button.HookScript then
        button.REP_LeaveHooked = true
        button:HookScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
      end
    end)
  end
end

function REP:InitTooltips()
  if REP.TooltipsReady then return end
  REP.TooltipsReady = true

  if not HookTooltipData() then
    HookTooltipScripts(GameTooltip)
    HookTooltipScripts(ItemRefTooltip)
  end

  -- Quest links in the chat (ItemRefTooltip) and quest links shown on mouseover (when the tooltip data doesn't cover them).
  if REP.QuestTooltipDataHooked then HookQuestLog() return end
  if ItemRefTooltip and ItemRefTooltip.SetHyperlink then hooksecurefunc(ItemRefTooltip, "SetHyperlink", OnHyperlink) end
  if GameTooltip and GameTooltip.SetHyperlink then hooksecurefunc(GameTooltip, "SetHyperlink", OnHyperlink) end

  HookQuestLog()
end
