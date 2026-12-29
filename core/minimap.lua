----------------------------------------------------------
-- Reputation Guide | Minimap button and data broker --
-- A LibDataBroker data object with the watched faction (when LibDataBroker is loaded by any addon), shown on the minimap
-- through LibDBIcon when available, otherwise with an own minimap button.
----------------------------------------------------------
local addonName, vars = ...
local REP = vars

local ICON = "Interface\\AddOns\\ReputationGuide\\assets\\factions_logo_256x256"
local DEFAULT_ANGLE = 220

local button, dataObject, usesLibDBIcon

local function Settings()
  REP_Data.Global.Minimap = REP_Data.Global.Minimap or { hide = false, minimapPos = DEFAULT_ANGLE }
  return REP_Data.Global.Minimap
end

local function Lib(name)
  return LibStub and LibStub(name, true)
end

---------------------------
-- Factions --
---------------------------
local function IsSecret(value)
  return issecretvalue and issecretvalue(value) or false
end

local function IsUsable(...)
  for i = 1, select("#", ...) do
    local value = select(i, ...)
    if type(value) ~= "number" or (issecretvalue and issecretvalue(value)) then return false end
  end
  return true
end

-- Factions marked "Show on minimap button" in the details panel, per character (REP_Data.ProfileKeys[guid].MinimapFactions).
local function MarkedFactions(create)
  local guid = UnitGUID and UnitGUID("player")
  if not guid or not REP_Data then return end
  REP_Data.ProfileKeys = REP_Data.ProfileKeys or {}
  local profile = REP_Data.ProfileKeys[guid]
  if not profile then
    if not create then return end
    profile = {}
    REP_Data.ProfileKeys[guid] = profile
  end
  if create and not profile.MinimapFactions then profile.MinimapFactions = {} end
  return profile.MinimapFactions
end

function REP:IsMinimapFaction(factionID)
  local marked = factionID and MarkedFactions()
  return marked and marked[factionID] and true or false
end

function REP:SetMinimapFaction(factionID, shown)
  if not factionID then return end
  MarkedFactions(true)[factionID] = shown and true or nil
  REP:UpdateMinimapButton()
end

-- name, standing label, current, max of a faction (nil values when the client doesn't give them)
function REP:GetFactionProgress(factionID, data)
  data = data or (factionID and REP.GetFactionDataByID and REP:GetFactionDataByID(factionID))
  if type(data) ~= "table" or not data.name then return end
  factionID = factionID or data.factionID

  local name, reaction = data.name, data.reaction
  local label = REP_TXT.STAND_LV and REP_TXT.STAND_LV[reaction] or _G["FACTION_STANDING_LABEL"..tostring(reaction)]
  local current, max
  local barMin, barMax, value = data.currentReactionThreshold, data.nextReactionThreshold, data.currentStanding
  if IsUsable(barMin, barMax, value) then current, max = value - barMin, barMax - barMin end

  if factionID and REP.Orig_IsMajorFaction and REP.Orig_IsMajorFaction(factionID) then
    local major = REP.Orig_GetMajorFactionData and REP.Orig_GetMajorFactionData(factionID)
    if major then
      label = (REP_TXT.renown or "Renown").." "..tostring(major.renownLevel)
      if IsUsable(major.renownReputationEarned, major.renownLevelThreshold) then
        current, max = major.renownReputationEarned, major.renownLevelThreshold
      end
    end
  elseif factionID and REP.GetFriendFactionDataByID then
    local friend = REP:GetFriendFactionDataByID(factionID)
    if friend then
      label = friend.reaction or label
      if IsUsable(friend.barValue, friend.barMax) then current, max = friend.barValue, friend.barMax end
    end
  end

  if factionID and REP.IsAtParagon and REP.Orig_GetFactionParagonInfo and REP:IsAtParagon(factionID, reaction) then
    local paragonValue, threshold = REP.Orig_GetFactionParagonInfo(factionID)
    if IsUsable(paragonValue, threshold) and threshold > 0 then
      current, max = paragonValue % threshold, threshold
      label = REP_TXT.STAND_LV and REP_TXT.STAND_LV[9] or "Paragon"
    end
  end

  return name, label, current, max
end

function REP:GetWatchedFactionProgress()
  if C_Reputation and C_Reputation.GetWatchedFactionData then
    local data = C_Reputation.GetWatchedFactionData()
    if not data or not data.factionID or data.factionID == 0 then return end
    return REP:GetFactionProgress(data.factionID, data)
  elseif GetWatchedFactionInfo then
    local name, reaction, barMin, barMax, value, factionID = GetWatchedFactionInfo()
    if not name then return end
    return REP:GetFactionProgress(factionID, { name = name, reaction = reaction, currentReactionThreshold = barMin,
      nextReactionThreshold = barMax, currentStanding = value, factionID = factionID })
  end
end

-- Color of the standing like the details panel: renown blue, Paragon (or the bar color of the Paragon Reputation addon),
-- friendships green, otherwise the standing color.
function REP:GetFactionStandingColor(factionID, reaction)
  local colors = REP.FACTION_BAR_COLORS
  if not factionID then return colors[4] end
  local paragon = REP.IsAtParagon and REP:IsAtParagon(factionID, reaction)
  if paragon then
    if REP.hasParagonReputationLoaded and REP.GetParagonReputationColor then
      local r, g, b = REP:GetParagonReputationColor()
      if r then return { r = r, g = g, b = b } end
    end
    return colors[9]
  end
  if REP.Orig_IsMajorFaction and REP.Orig_IsMajorFaction(factionID) then return BLUE_FONT_COLOR or colors[9] end
  if REP.GetFriendFactionDataByID and REP:GetFriendFactionDataByID(factionID) then return colors[5] end
  return colors[reaction or 4] or colors[4]
end

-- Order by Standing (same order as the sorted reputation list when it is loaded): group high to low, then order, then name.
local function StandingKey(factionID, data, current, max)
  if REP.GetFactionStandingSortKey then
    local group, order = REP:GetFactionStandingSortKey(data)
    if group then return group, order end
  end
  local group = data.reaction or 4
  if REP.IsAtParagon and REP:IsAtParagon(factionID, data.reaction) then group = 10
  elseif REP.Orig_IsMajorFaction and REP.Orig_IsMajorFaction(factionID) then group = 9 end
  return group, -((current and max and max > 0) and current / max or 0)
end

local function NewEntry(factionID, data)
  local name, label, current, max = REP:GetFactionProgress(factionID, data)
  if not name then return end
  data = data or REP:GetFactionDataByID(factionID) or {}
  local entry = { name, label, current, max, color = REP:GetFactionStandingColor(factionID, data.reaction) }
  entry.group, entry.order = StandingKey(factionID, data, current, max)
  return entry
end

-- The factions of the button: the marked ones (by name, or by standing when Order by Standing is on), or else the
-- watched faction. Each entry: { name, label, current, max, color = }
local function ButtonFactions()
  local list = {}
  for factionID in pairs(MarkedFactions() or {}) do
    local ok, entry = pcall(NewEntry, factionID)
    if ok and entry then table.insert(list, entry) end
  end
  if #list > 0 then
    local byStanding = REP.GetSortByStanding and REP:GetSortByStanding()
    table.sort(list, function(a, b)
      if byStanding then
        if a.group ~= b.group then return a.group > b.group end
        if a.order ~= b.order then return a.order < b.order end
      end
      return a[1] < b[1]
    end)
    return list, true
  end

  local factionID
  if C_Reputation and C_Reputation.GetWatchedFactionData then
    local data = C_Reputation.GetWatchedFactionData()
    factionID = data and data.factionID ~= 0 and data.factionID
  elseif GetWatchedFactionInfo then
    factionID = select(6, GetWatchedFactionInfo())
  end
  local name, label, current, max = REP:GetWatchedFactionProgress()
  if name then
    local data = factionID and REP:GetFactionDataByID(factionID)
    list[1] = { name, label, current, max, color = REP:GetFactionStandingColor(factionID, data and data.reaction) }
  end
  return list, false
end

local function ColorText(color, text)
  if not color then return text end
  return string.format("|cff%02x%02x%02x%s|r", math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5), text)
end

local function FactionText(entry)
  local name, label, current, max = entry[1], entry[2], entry[3], entry[4]
  if current and max and max > 0 then
    return name..": "..ColorText(entry.color, string.format("%s %d%%", tostring(label or ""), math.floor(current / max * 100)))
  end
  return name..": "..ColorText(entry.color, tostring(label or ""))
end

local function BrokerText()
  local list = ButtonFactions()
  if #list == 0 then return addonName end
  local text = FactionText(list[1])
  if #list > 1 then text = text.." (+"..(#list - 1)..")" end
  return text
end

---------------------------
-- Overall completion --
---------------------------
local MIN_STANDING, EXALTED = -42000, 42000

-- 0 - 1: Hated to Exalted, renown level 1 to the maximum level, friendship first to last rank (Paragon counts as 1).
local function FactionCompletion(data)
  local factionID = data.factionID
  if REP.Orig_IsMajorFaction and REP.Orig_IsMajorFaction(factionID) then
    if REP.Orig_HasMaximumRenown and REP.Orig_HasMaximumRenown(factionID) then return 1 end
    local major = REP.Orig_GetMajorFactionData and REP.Orig_GetMajorFactionData(factionID)
    if not major or not IsUsable(major.renownLevel, major.renownReputationEarned, major.renownLevelThreshold) then return end
    local maxLevel = REP.MaxFactionLevel and REP.MaxFactionLevel[factionID]
    if not maxLevel and C_MajorFactions and C_MajorFactions.GetRenownLevels then
      local levels = C_MajorFactions.GetRenownLevels(factionID)
      maxLevel = type(levels) == "table" and #levels or nil
    end
    if not maxLevel or maxLevel <= 1 or major.renownLevelThreshold <= 0 then return end
    local progress = (major.renownLevel - 1) + major.renownReputationEarned / major.renownLevelThreshold
    return math.min(1, progress / (maxLevel - 1))
  end

  local friendship = C_GossipInfo and C_GossipInfo.GetFriendshipReputation and C_GossipInfo.GetFriendshipReputation(factionID)
  if friendship and friendship.friendshipFactionID and friendship.friendshipFactionID > 0 then
    local ranks = C_GossipInfo.GetFriendshipReputationRanks and C_GossipInfo.GetFriendshipReputationRanks(factionID)
    local level, maxLevel = ranks and ranks.currentLevel, ranks and ranks.maxLevel
    if not IsUsable(level, maxLevel) or maxLevel <= 1 then return end
    if level >= maxLevel then return 1 end
    local part = 0
    local low, high, value = friendship.reactionThreshold, friendship.nextThreshold, friendship.standing
    if IsUsable(low, high, value) and high > low then part = (value - low) / (high - low) end
    return math.min(1, ((level - 1) + part) / (maxLevel - 1))
  end

  if (data.reaction or 0) >= 8 then return 1 end
  if not IsUsable(data.currentStanding) then return end
  return math.max(0, math.min(1, (data.currentStanding - MIN_STANDING) / (EXALTED - MIN_STANDING)))
end

local function HeaderName(data)
  local name = data and data.name
  if name == nil or IsSecret(name) then return end
  return tostring(name)..":"..tostring(data.factionID or 0)
end

-- Opens every collapsed header (Inactive too), calls read() and closes the opened headers again, so the factions
-- inside collapsed headers count as well. Plain API calls on the reputation list, no Blizzard frames are touched.
local function WithAllHeadersOpenInner(read)
  local expand, collapse = REP.Orig_ExpandFactionHeader, REP.Orig_CollapseFactionHeader
  local opened = {}
  if expand and collapse then
    for _ = 1, 10 do
      local changed = false
      for index = REP.Orig_GetNumFactions(), 1, -1 do
        local data = REP:GetFactionDataByIndex(index)
        if data and data.isHeader and data.isCollapsed then
          local key = HeaderName(data)
          if key then opened[key] = true end
          expand(index)
          changed = true
        end
      end
      if not changed then break end
    end
  end

  local ok, a, b, c = pcall(read)

  if next(opened) then
    for index = REP.Orig_GetNumFactions(), 1, -1 do
      local data = REP:GetFactionDataByIndex(index)
      if data and data.isHeader and not data.isCollapsed and opened[HeaderName(data)] then collapse(index) end
    end
  end
  if ok then return a, b, c end
end

local function WithAllHeadersOpen(read)
  return REP:RunWithSuppressedFactionUpdates(WithAllHeadersOpenInner, read)
end

-- Average completion of every discovered faction (also the ones in collapsed headers and Inactive), and how many
-- are at the maximum. Kept for 10 seconds; while the reputation frame is open the last result is used (opening
-- and closing its headers would be visible there).
local completionCache, completionTime, completionBusy

local function ReadCompletion()
  local total, count, done, seen = 0, 0, 0, {}
  for index = 1, REP.Orig_GetNumFactions() do
    local data = REP:GetFactionDataByIndex(index)
    local factionID = data and data.factionID
    if factionID and IsUsable(factionID) and factionID > 0 and not seen[factionID] and (not data.isHeader or data.isHeaderWithRep) then
      seen[factionID] = true
      local ok, value = pcall(FactionCompletion, data)
      if ok and value then
        total, count = total + value, count + 1
        if value >= 1 then done = done + 1 end
      end
    end
  end
  if count == 0 then return end
  return math.floor(total / count * 100), done, count
end

local function OverallCompletion()
  if not REP.Orig_GetNumFactions or not REP.GetFactionDataByIndex or completionBusy then
    if completionCache then return unpack(completionCache) end
    return
  end
  local now = GetTime()
  if completionCache and completionTime and now - completionTime < 10 then return unpack(completionCache) end

  local frameOpen = ReputationFrame and ReputationFrame:IsVisible()
  if frameOpen and completionCache then return unpack(completionCache) end

  completionBusy = true
  local ok, percent, done, count = pcall(frameOpen and ReadCompletion or WithAllHeadersOpen, ReadCompletion)
  completionBusy = false
  if not ok then percent, done, count = nil, nil, nil end

  if percent then
    completionCache, completionTime = { percent, done, count }, now
    -- Only a full count (all headers open) is kept.
    if frameOpen then completionTime = nil end
  end
  return percent, done, count
end

-- For the addon API (core/api.lua).
function REP:GetFactionCompletion(factionID, data)
  data = data or (REP.GetFactionDataByID and REP:GetFactionDataByID(factionID))
  if type(data) ~= "table" then return end
  data.factionID = data.factionID or factionID
  local ok, value = pcall(FactionCompletion, data)
  if ok then return value end
end

function REP:GetOverallCompletion()
  local ok, percent, done, count = pcall(OverallCompletion)
  if ok then return percent, done, count end
end

function REP:GetMinimapFactionIDs()
  local list = {}
  for factionID in pairs(MarkedFactions() or {}) do list[#list + 1] = factionID end
  table.sort(list)
  return list
end

---------------------------
-- Click and tooltip --
---------------------------
local function OnClick(_, mouseButton)
  if mouseButton == "RightButton" then
    if REP_OpenSettings then REP_OpenSettings() end
  elseif ToggleCharacter then
    ToggleCharacter("ReputationFrame")
  end
end

local function OnTooltipShow(tooltip)
  if not tooltip or not tooltip.AddLine then return end
  tooltip:AddLine(addonName)

  local list = ButtonFactions()
  for _, entry in ipairs(list) do
    local name, label, current, max = entry[1], entry[2], entry[3], entry[4]
    local c = entry.color or { r = 0, g = 1, b = 0 }
    if current and max and max > 0 then
      tooltip:AddDoubleLine(name, string.format("%s (%d/%d)", tostring(label or ""), current, max), 1, 1, 1, c.r, c.g, c.b)
    else
      tooltip:AddDoubleLine(name, tostring(label or ""), 1, 1, 1, c.r, c.g, c.b)
    end
  end
  if #list == 0 then tooltip:AddLine(REP_TXT.minimapNoWatched, 0.7, 0.7, 0.7) end

  local showCompletion = not (REP_Data and REP_Data.Global and REP_Data.Global.MinimapShowCompletion == false)
  local ok, percent, done, count = false
  if showCompletion then ok, percent, done, count = pcall(OverallCompletion) end
  if ok and percent then
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine(REP_TXT.minimapCompletion, percent.."%", 0.7, 0.7, 0.7, 1, 0.82, 0)
    tooltip:AddDoubleLine(REP_TXT.minimapAtMaximum, string.format(REP_TXT.minimapFactionsOf, done, count), 0.7, 0.7, 0.7, 1, 1, 1)
  end

  tooltip:AddLine(" ")
  tooltip:AddLine(REP_TXT.minimapLeftClick, 0.6, 0.8, 1)
  tooltip:AddLine(REP_TXT.minimapRightClick, 0.6, 0.8, 1)
  if not usesLibDBIcon then tooltip:AddLine(REP_TXT.minimapDrag, 0.6, 0.8, 1) end
end

---------------------------
-- Own minimap button --
---------------------------
local function UpdateButtonPosition()
  if not button then return end
  local angle = math.rad(Settings().minimapPos or DEFAULT_ANGLE)
  local radius = (Minimap:GetWidth() / 2) + 5
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function OnDragUpdate()
  local centerX, centerY = Minimap:GetCenter()
  local cursorX, cursorY = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale()
  local angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX))
  Settings().minimapPos = angle % 360
  UpdateButtonPosition()
end

local function CreateOwnButton()
  button = CreateFrame("Button", "REP_MinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local background = button:CreateTexture(nil, "BACKGROUND")
  background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  background:SetSize(20, 20)
  background:SetPoint("TOPLEFT", 7, -5)

  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ICON)
  icon:SetSize(20, 20)
  icon:SetPoint("TOPLEFT", 6, -5)
  button.icon = icon

  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")

  button:SetScript("OnClick", OnClick)
  button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", OnDragUpdate) end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    OnTooltipShow(GameTooltip)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)

  UpdateButtonPosition()
end

---------------------------
-- Public --
---------------------------
function REP:UpdateMinimapButton()
  if dataObject then dataObject.text = BrokerText() end
end

function REP:SetMinimapButtonShown(shown)
  local settings = Settings()
  settings.hide = not shown

  if usesLibDBIcon then
    local icon = Lib("LibDBIcon-1.0")
    if shown then icon:Show(addonName) else icon:Hide(addonName) end
  elseif button then
    button:SetShown(shown)
  end
end

function REP:IsMinimapButtonShown()
  return not Settings().hide
end

function REP:InitMinimapButton()
  if REP.MinimapButtonReady then return end
  REP.MinimapButtonReady = true

  local settings = Settings()
  local broker = Lib("LibDataBroker-1.1")

  if broker then
    dataObject = broker:NewDataObject(addonName, {
      type = "data source",
      label = addonName,
      text = BrokerText(),
      icon = ICON,
      OnClick = OnClick,
      OnTooltipShow = OnTooltipShow,
    })
  end

  local dbIcon = Lib("LibDBIcon-1.0")
  if dataObject and dbIcon then
    usesLibDBIcon = true
    dbIcon:Register(addonName, dataObject, settings)
  else
    CreateOwnButton()
    button:SetShown(not settings.hide)
  end

  local events = CreateFrame("Frame")
  events:SetScript("OnEvent", function()
    if (REP._suppressFactionUpdates or 0) > 0 then return end
    REP:UpdateMinimapButton()
  end)
  REP:RegisterEventSafe(events, "UPDATE_FACTION")
  if REP.UseScrollBoxReputationUI then REP:RegisterEventSafe(events, "MAJOR_FACTION_RENOWN_LEVEL_CHANGED") end
end
