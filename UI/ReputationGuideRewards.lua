-------------------------------------------------------------------------------
-- Rewards tab of the details panel.
--  * Renown factions (retail): the renown rewards of the game (C_MajorFactions), per renown level.
--  * Other factions: the items of the faction's quartermaster, per standing. They are saved when the
--    player opens a vendor that sells items with a reputation requirement ("Requires <faction> - <standing>"),
--    account wide per game version (REP_Data.Global.RewardCache), plus REP.FactionRewards from the data.
-------------------------------------------------------------------------------
local addonName, REP = ...

local MAX_STANDING = 8
local ROW_HEIGHT = 18

local function IsSecret(value)
  return issecretvalue and issecretvalue(value) or false
end

local function GetItemInfoCompat(itemID)
  if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(itemID) end
  if GetItemInfo then return GetItemInfo(itemID) end
end

local function GetItemIconCompat(itemID)
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(itemID) end
  if GetItemIcon then return GetItemIcon(itemID) end
end

local function RewardCache()
  REP_Data.Global.RewardCache = REP_Data.Global.RewardCache or {}
  return REP_Data.Global.RewardCache
end

---------------------------
-- Vendor scan
---------------------------
local requirementPattern
local function RequirementPattern()
  if requirementPattern ~= nil then return requirementPattern end
  local text = ITEM_REQ_REPUTATION
  if type(text) ~= "string" then requirementPattern = false return false end
  text = text:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
  text = text:gsub("%%%d%$s", "(.+)"):gsub("%%s", "(.+)")
  requirementPattern = "^"..text.."$"
  return requirementPattern
end

local standingByLabel
local function StandingFromLabel(label)
  if not standingByLabel then
    standingByLabel = {}
    for i = 1, MAX_STANDING do
      for _, key in ipairs({ "FACTION_STANDING_LABEL"..i, "FACTION_STANDING_LABEL"..i.."_FEMALE" }) do
        local text = _G[key]
        if type(text) == "string" then standingByLabel[text] = i end
      end
    end
  end
  return standingByLabel[label]
end

local factionIDByName
local function FactionIDFromName(name)
  if factionIDByName and factionIDByName[name] then return factionIDByName[name] end
  factionIDByName = factionIDByName or {}

  for factionID in pairs(REP.Sources or {}) do
    local data = REP:GetFactionDataByID(factionID)
    if data and type(data.name) == "string" and not IsSecret(data.name) then factionIDByName[data.name] = factionID end
  end
  if REP.Orig_GetNumFactions then
    for i = 1, REP.Orig_GetNumFactions() do
      local data = REP:GetFactionDataByIndex(i)
      if data and data.factionID and type(data.name) == "string" and not IsSecret(data.name) then factionIDByName[data.name] = data.factionID end
    end
  end
  return factionIDByName[name]
end

local scanTooltip
local function MerchantItemLines(index)
  local lines = {}
  if C_TooltipInfo and C_TooltipInfo.GetMerchantItem then
    local data = C_TooltipInfo.GetMerchantItem(index)
    for _, line in ipairs(data and data.lines or {}) do
      if type(line.leftText) == "string" and not IsSecret(line.leftText) then lines[#lines + 1] = line.leftText end
    end
    return lines
  end

  if not scanTooltip then
    scanTooltip = CreateFrame("GameTooltip", "REP_RewardScanTooltip", nil, "GameTooltipTemplate")
  end
  scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
  scanTooltip:SetMerchantItem(index)
  for i = 1, scanTooltip:NumLines() do
    local region = _G["REP_RewardScanTooltipTextLeft"..i]
    local text = region and region:GetText()
    if type(text) == "string" and not IsSecret(text) then lines[#lines + 1] = text end
  end
  scanTooltip:Hide()
  return lines
end

function REP:ScanMerchantRewards()
  local pattern = RequirementPattern()
  if not pattern or not GetMerchantNumItems then return end

  local cache, found = RewardCache(), 0
  for index = 1, GetMerchantNumItems() do
    local link = GetMerchantItemLink(index)
    local itemID = link and not IsSecret(link) and tonumber(link:match("item:(%d+)"))
    if itemID then
      for _, text in ipairs(MerchantItemLines(index)) do
        local factionName, standingLabel = text:match(pattern)
        if factionName then
          local factionID, standing = FactionIDFromName(factionName), StandingFromLabel(standingLabel)
          if factionID and standing then
            cache[factionID] = cache[factionID] or {}
            if cache[factionID][itemID] ~= standing then found = found + 1 end
            cache[factionID][itemID] = standing
          end
          break
        end
      end
    end
  end

  if found > 0 and REP_DetailPanel and REP_DetailPanel:IsShown() and REP_DetailPanel.RefreshRewards then
    REP_DetailPanel:RefreshRewards()
  end
end

---------------------------
-- Rewards of a faction
---------------------------
-- Returns a list of groups: { label, unlocked, rewards = { { itemID, icon, name, note, description } } }
function REP:GetFactionRewards(factionID)
  if not factionID then return {} end
  local groups = {}

  -- Renown factions: the rewards of the game.
  if REP.Orig_IsMajorFaction and REP.Orig_IsMajorFaction(factionID) and C_MajorFactions and C_MajorFactions.GetRenownLevels then
    local major = REP.Orig_GetMajorFactionData and REP.Orig_GetMajorFactionData(factionID)
    local current = major and tonumber(major.renownLevel) or 0
    for _, levelInfo in ipairs(C_MajorFactions.GetRenownLevels(factionID) or {}) do
      local level = levelInfo.level
      local rewards = {}
      for _, reward in ipairs(C_MajorFactions.GetRenownRewardsForLevel(factionID, level) or {}) do
        rewards[#rewards + 1] = {
          itemID = reward.itemID,
          mountID = reward.mountID,
          titleMaskID = reward.titleMaskID,
          spellID = reward.spellID,
          transmogSetID = reward.transmogSetID,
          transmogID = reward.transmogID,
          icon = reward.icon,
          name = reward.name,
          description = reward.description or reward.toastDescription,
          order = reward.uiOrder or 0,
        }
      end
      table.sort(rewards, function(a, b) return (a.order or 0) < (b.order or 0) end)
      if #rewards > 0 then
        groups[#groups + 1] = { label = (REP_TXT.renown or "Renown").." "..level, unlocked = level <= current, rewards = rewards }
      end
    end
    return groups
  end

  -- Other factions: data and the vendor scans, per standing.
  local byStanding = {}
  local function AddItem(itemID, standing)
    standing = tonumber(standing)
    if not itemID or not standing then return end
    byStanding[standing] = byStanding[standing] or {}
    byStanding[standing][itemID] = true
  end
  for itemID, standing in pairs((REP.FactionRewards and REP.FactionRewards[factionID]) or {}) do AddItem(itemID, standing) end
  for itemID, standing in pairs(RewardCache()[factionID] or {}) do AddItem(itemID, standing) end

  local current = REP:GetSourceStanding(factionID) or 0
  for standing = 1, MAX_STANDING do
    if byStanding[standing] then
      local rewards = {}
      for itemID in pairs(byStanding[standing]) do
        local name, _, quality = GetItemInfoCompat(itemID)
        rewards[#rewards + 1] = { itemID = itemID, name = name, quality = quality, icon = GetItemIconCompat(itemID) }
      end
      table.sort(rewards, function(a, b) return (a.name or "") < (b.name or "") end)
      groups[#groups + 1] = { label = REP_TXT.STAND_LV and REP_TXT.STAND_LV[standing] or tostring(standing), unlocked = standing <= current, rewards = rewards }
    end
  end
  return groups
end

---------------------------
-- Filters (Details Frame settings): only usable rewards, hide rewards the character already has
---------------------------
local filterTooltip
local function ItemTooltipLines(itemID)
  local lines = {}
  if C_TooltipInfo and C_TooltipInfo.GetItemByID then
    local data = C_TooltipInfo.GetItemByID(itemID)
    for _, line in ipairs(data and data.lines or {}) do
      lines[#lines + 1] = { line.leftText, line.leftColor, line.rightText, line.rightColor }
    end
    return lines
  end

  if not filterTooltip then
    filterTooltip = CreateFrame("GameTooltip", "REP_RewardFilterTooltip", nil, "GameTooltipTemplate")
  end
  filterTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
  filterTooltip:SetHyperlink("item:"..itemID)
  for i = 1, filterTooltip:NumLines() do
    local left, right = _G["REP_RewardFilterTooltipTextLeft"..i], _G["REP_RewardFilterTooltipTextRight"..i]
    local lr, lg, lb = left:GetTextColor()
    local rr, rg, rb = right:GetTextColor()
    lines[#lines + 1] = { left:GetText(), { r = lr, g = lg, b = lb }, right:IsShown() and right:GetText() or nil, { r = rr, g = rg, b = rb } }
  end
  filterTooltip:Hide()
  return lines
end

local function IsRed(color)
  return type(color) == "table" and color.r and color.r > 0.9 and color.g < 0.2 and color.b < 0.2
end

local function ToPattern(text)
  if type(text) ~= "string" then return end
  text = text:gsub("%%%d%$[sd]", "\001"):gsub("%%[sd]", "\001")
  text = text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("\001", ".+")
  return "^"..text.."$"
end

-- Red lines that are about unlocking the item (reputation, level), not about whether the character can use it.
local ignoredRed
local function IsIgnoredRed(text)
  if not ignoredRed then
    ignoredRed = {}
    for _, global in ipairs({ ITEM_REQ_REPUTATION, ITEM_MIN_LEVEL, ITEM_SPELL_KNOWN }) do
      local pattern = ToPattern(global)
      if pattern then ignoredRed[#ignoredRed + 1] = pattern end
    end
  end
  for _, pattern in ipairs(ignoredRed) do
    if text:find(pattern) then return true end
  end
  return false
end

local missingData

-- Usable: no red line in the item tooltip (class, armor or weapon type, profession) apart from reputation and level.
local function IsItemUsable(itemID)
  if not GetItemInfoCompat(itemID) then
    missingData = true
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
    return true
  end
  for _, line in ipairs(ItemTooltipLines(itemID)) do
    local left, leftColor, right, rightColor = line[1], line[2], line[3], line[4]
    if type(left) == "string" and not IsSecret(left) and IsRed(leftColor) and not IsIgnoredRed(left) then return false end
    if type(right) == "string" and not IsSecret(right) and IsRed(rightColor) then return false end
  end
  return true
end

local function IsMountCollected(mountID)
  if not mountID or not C_MountJournal or not C_MountJournal.GetMountInfoByID then return false end
  return select(11, C_MountJournal.GetMountInfoByID(mountID)) and true or false
end

local function IsItemOwned(itemID)
  local count = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID, true)) or (GetItemCount and GetItemCount(itemID, true))
  if tonumber(count) and count > 0 then return true end
  if PlayerHasToy and PlayerHasToy(itemID) then return true end
  if C_MountJournal and C_MountJournal.GetMountFromItem and IsMountCollected(C_MountJournal.GetMountFromItem(itemID)) then return true end
  if C_PetJournal and C_PetJournal.GetPetInfoByItemID and C_PetJournal.GetNumCollectedInfo then
    local speciesID = select(13, C_PetJournal.GetPetInfoByItemID(itemID))
    if speciesID and (C_PetJournal.GetNumCollectedInfo(speciesID) or 0) > 0 then return true end
  end
  if C_TransmogCollection and C_TransmogCollection.PlayerHasTransmog and C_TransmogCollection.PlayerHasTransmog(itemID) then return true end
  local known = ITEM_SPELL_KNOWN
  if known and GetItemInfoCompat(itemID) then
    for _, line in ipairs(ItemTooltipLines(itemID)) do
      if line[1] == known then return true end
    end
  end
  return false
end

-- Renown rewards: what the reward unlocks (mount, title, spell, appearance) or its item.
local function IsRewardOwned(reward)
  if reward.mountID and IsMountCollected(reward.mountID) then return true end
  if reward.titleMaskID and IsTitleKnown and IsTitleKnown(reward.titleMaskID) then return true end
  if reward.spellID then
    local isKnown = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsSpellKnown
    if isKnown and isKnown(reward.spellID) then return true end
  end
  if reward.transmogSetID and C_TransmogSets and C_TransmogSets.GetSetInfo then
    local info = C_TransmogSets.GetSetInfo(reward.transmogSetID)
    if info and info.collected then return true end
  end
  if reward.transmogID and C_TransmogCollection and C_TransmogCollection.GetSourceInfo then
    local info = C_TransmogCollection.GetSourceInfo(reward.transmogID)
    if info and info.isCollected then return true end
  end
  if reward.itemID then return IsItemOwned(reward.itemID) end
  return false
end

local function ShowReward(reward, usableOnly, hideOwned)
  local ok, result = pcall(function()
    if usableOnly and reward.itemID and not IsItemUsable(reward.itemID) then return false end
    if hideOwned and IsRewardOwned(reward) then return false end
    return true
  end)
  return not ok or result
end

local refreshPending
local function RefreshWhenItemsLoaded(frame)
  if refreshPending then return end
  refreshPending = true
  C_Timer.After(1, function()
    refreshPending = nil
    if frame.detailTab == "rewards" and frame:IsVisible() and frame.RefreshRewards then frame:RefreshRewards() end
  end)
end

---------------------------
-- List in the details panel
---------------------------
function REP:CreateRewardsList(frame, sourcesList)
  local list = CreateFrame("ScrollFrame", "REP_DetailRewardsScrollFrame", frame, "FauxScrollFrameTemplate")
  list:SetPoint("TOPLEFT", sourcesList, "TOPLEFT", 0, 0)
  list:SetPoint("BOTTOMRIGHT", sourcesList, "BOTTOMRIGHT", 0, 0)
  list:Hide()
  REP:ElvSkin("scrollBar", list.ScrollBar or _G["REP_DetailRewardsScrollFrameScrollBar"])

  local emptyText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  emptyText:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6)
  emptyText:SetPoint("RIGHT", list, "RIGHT", 0, 0)
  emptyText:SetJustifyH("LEFT")
  emptyText:SetWordWrap(true)
  emptyText:Hide()

  frame.rewardRows = {}
  frame.rewardLines = {}

  local function OnEnter(row)
    local line = row.line
    if not line or line.header then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if line.itemID then
      GameTooltip:SetItemByID(line.itemID)
    else
      GameTooltip:SetText(line.name or "", 1, 1, 1)
      if line.description and line.description ~= "" then GameTooltip:AddLine(line.description, nil, nil, nil, true) end
    end
    GameTooltip:Show()
  end

  local function OnClick(row)
    local line = row.line
    if not line or not line.itemID then return end
    local _, link = GetItemInfoCompat(line.itemID)
    if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
  end

  local function GetRow(i)
    local row = frame.rewardRows[i]
    if row then return row end

    row = CreateFrame("Button", nil, list:GetParent())
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    row:SetPoint("RIGHT", list, "RIGHT", 0, 0)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_HEIGHT - 3, ROW_HEIGHT - 3)
    row.icon:SetPoint("LEFT", row, "LEFT", 20, 0)

    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)

    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnEnter", OnEnter)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", OnClick)

    frame.rewardRows[i] = row
    return row
  end

  local function VisibleRows()
    local top, bottom = list:GetTop(), list:GetBottom()
    if not top or not bottom then return 0 end
    return math.max(0, math.floor((top - bottom) / ROW_HEIGHT))
  end

  frame.UpdateRewardsList = function(self)
    if self.detailTab ~= "rewards" then return end
    local lines = self.rewardLines
    local numRows = VisibleRows()
    FauxScrollFrame_Update(list, #lines, numRows, ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(list)

    for i = 1, numRows do
      local row, line = GetRow(i), lines[offset + i]
      row.line = line
      if line then
        if line.header then
          row.icon:Hide()
          row.text:ClearAllPoints()
          row.text:SetPoint("LEFT", row, "LEFT", 4, 0)
          row.text:SetPoint("RIGHT", row, "RIGHT", -4, 0)
          row.text:SetFontObject(GameFontNormalSmall)
          row.text:SetText(line.name)
          if line.unlocked then row.text:SetTextColor(0.25, 1, 0.25) else row.text:SetTextColor(0.6, 0.6, 0.6) end
        else
          row.icon:SetTexture(line.icon or 134400)
          row.icon:SetDesaturated(not line.unlocked)
          row.icon:Show()
          row.text:ClearAllPoints()
          row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
          row.text:SetPoint("RIGHT", row, "RIGHT", -4, 0)
          row.text:SetFontObject(GameFontHighlightSmall)

          local name = line.name
          if not name and line.itemID then name = GetItemInfoCompat(line.itemID) end
          row.text:SetText(name or (line.itemID and ("item:"..line.itemID)) or "")

          local quality = line.itemID and select(3, GetItemInfoCompat(line.itemID))
          local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
          if not line.unlocked then row.text:SetTextColor(0.6, 0.6, 0.6)
          elseif color then row.text:SetTextColor(color.r, color.g, color.b)
          else row.text:SetTextColor(1, 1, 1) end
        end
        row:Show()
      else
        row:Hide()
      end
    end
    for i = numRows + 1, #self.rewardRows do self.rewardRows[i]:Hide() end
  end

  frame.RefreshRewards = function(self)
    local global = REP_Data and REP_Data.Global or {}
    local usableOnly, hideOwned = global.RewardsUsableOnly and true or false, global.RewardsHideOwned and true or false
    local lines, total = {}, 0
    missingData = false
    for _, group in ipairs(REP:GetFactionRewards(self.factionID)) do
      local shown = {}
      for _, reward in ipairs(group.rewards) do
        total = total + 1
        reward.unlocked = group.unlocked
        if ShowReward(reward, usableOnly, hideOwned) then shown[#shown + 1] = reward end
      end
      if #shown > 0 then
        lines[#lines + 1] = { header = true, name = group.label, unlocked = group.unlocked }
        for _, reward in ipairs(shown) do lines[#lines + 1] = reward end
      end
    end
    self.rewardLines = lines
    if missingData then RefreshWhenItemsLoaded(self) end

    emptyText:SetText(total > 0 and REP_TXT.rewardsFiltered or REP_TXT.rewardsNone)
    emptyText:SetShown(self.detailTab == "rewards" and #lines == 0)
    self:UpdateRewardsList()
  end

  list:SetScript("OnVerticalScroll", function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, function() frame:UpdateRewardsList() end)
  end)
  list:SetScript("OnSizeChanged", function() if frame:IsVisible() then frame:UpdateRewardsList() end end)

  frame.RewardsScrollFrame = list
  frame.RewardsEmptyText = emptyText
end

-- Shows the sources (default) or the rewards in the lower part of the details panel.
function REP:SetDetailTab(frame, tab)
  frame = frame or REP_DetailPanel
  if not frame or not frame.RewardsScrollFrame then return end
  tab = tab == "rewards" and "rewards" or "sources"
  frame.detailTab = tab

  local rewards = tab == "rewards"
  if frame.SourcesTab then frame.SourcesTab:SetSelected(not rewards) end
  if frame.RewardsTab then frame.RewardsTab:SetSelected(rewards) end

  frame.FilterDropdown:SetShown(not rewards)
  frame.OptionsDropdown:SetShown(not rewards)
  frame.RewardsScrollFrame:SetShown(rewards)

  if rewards then
    REP:HideSourcesList(frame)
    frame:RefreshRewards()
  else
    frame.RewardsEmptyText:Hide()
    for _, row in ipairs(frame.rewardRows or {}) do row:Hide() end
    if REP_UpdateList_Update then REP_UpdateList_Update() end
  end
end

function REP:HideSourcesList(frame)
  if REP_DetailListScrollFrame then REP_DetailListScrollFrame:Hide() end
  if REP_DetailNoInformationText then REP_DetailNoInformationText:Hide() end
  for _, row in ipairs(frame.listRows or {}) do row:Hide() end
end

---------------------------
-- Events
---------------------------
local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
  if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
    if REP_Data and REP_Data.Global then REP:ScanMerchantRewards() end
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    local frame = REP_DetailPanel
    if frame and frame.detailTab == "rewards" and frame:IsVisible() and frame.UpdateRewardsList then frame:UpdateRewardsList() end
  end
end)
REP:RegisterEventSafe(events, "MERCHANT_SHOW")
REP:RegisterEventSafe(events, "MERCHANT_UPDATE")
REP:RegisterEventSafe(events, "GET_ITEM_INFO_RECEIVED")

-- The sources list fills itself (REP_UpdateList_Update); on the rewards tab it stays hidden.
if REP_UpdateList_Update then
  hooksecurefunc("REP_UpdateList_Update", function()
    local frame = REP_DetailPanel
    if frame and frame.detailTab == "rewards" then REP:HideSourcesList(frame) end
  end)
end
