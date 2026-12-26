----------------------------------------------------------
-- Reputation Guide | Default reputation list (old reputation UI) --
-- Only loaded by the clients without the modern (ScrollBox) reputation UI.
----------------------------------------------------------
local addonName, vars = ...
local REP = vars

-----------------------------------
-- Faction search (header: settings, Order by Standing, search)
-----------------------------------
local searchText = ""
local searchOpenedHeaders

local function IsSearching()
  return searchText ~= ""
end

---------------------------
-- Favourites (per character: REP_Data.ProfileKeys[guid].FavouriteFactions[factionID] = true), a group at the top
-- of the list of the addon (Order by Standing and search results).
---------------------------
function REP:IsFavouriteFaction(factionID)
  local profile = factionID and REP:GetCharacterProfile()
  return profile and profile.FavouriteFactions and profile.FavouriteFactions[factionID] and true or false
end

function REP:SetFavouriteFaction(factionID, favourite)
  local profile = factionID and REP:GetCharacterProfile()
  if not profile then return end
  profile.FavouriteFactions = profile.FavouriteFactions or {}
  profile.FavouriteFactions[factionID] = favourite and true or nil
  if REP.FireAPIEvent then REP:FireAPIEvent("FavouritesChanged", factionID, favourite and true or false) end
  if ReputationFrame and ReputationFrame:IsVisible() and ReputationFrame_Update then ReputationFrame_Update() end
end

local function HasFavourites()
  local profile = REP:GetCharacterProfile()
  return profile and profile.FavouriteFactions and next(profile.FavouriteFactions) ~= nil
end

-- The list of the addon is used with Order by Standing, while searching (both grouped by standing) and when the
-- character has favourites (then in the default order with the default headers, the Favourites group on top).
function REP:ClassicListUsesEntries()
  return REP:GetSortByStanding() or IsSearching() or HasFavourites()
end

local FAVOURITES_HEADER = -10 -- index of the Favourites header row in the default order (clear of the list indexes)

-- Default order: the Favourites group, then every row of the default list (headers too) except the favourites.
-- Only factions under open headers can be listed (the game doesn't list the others).
local function BuildDefaultOrderEntries()
  local entries, favourites = {}, {}
  local numFactions = REP.Orig_GetNumFactions()
  for index = 1, numFactions do
    local data = REP:GetFactionDataByIndex(index)
    if data and (not data.isHeader or data.isHeaderWithRep) and REP:IsFavouriteFaction(data.factionID) then
      favourites[#favourites + 1] = index
    end
  end

  REP.Collapsed = REP.Collapsed or {}
  if #favourites > 0 then
    table.insert(entries, { header = true, i = 10, size = #favourites })
    if not REP.Collapsed[10] then
      for _, index in ipairs(favourites) do table.insert(entries, { header = false, i = index, size = 0 }) end
    end
  end

  local isFavourite = {}
  for _, index in ipairs(favourites) do isFavourite[index] = true end
  for index = 1, numFactions do
    if not isFavourite[index] then table.insert(entries, { default = true, i = index }) end
  end

  REP.Entries = entries
  REP.OBS_numFactions = #entries
end

function REP:ClassicSearchMatches(name)
  if not IsSearching() then return true end
  return type(name) == "string" and name:lower():find(searchText, 1, true) ~= nil
end

-- Opens the collapsed headers while searching (the factions inside them aren't listed otherwise), closes them after.
local function OpenAllHeadersInner()
  searchOpenedHeaders = {}
  for _ = 1, 10 do
    local changed = false
    for index = REP.Orig_GetNumFactions(), 1, -1 do
      local data = REP:GetFactionDataByIndex(index)
      if data and data.isHeader and data.isCollapsed and data.name then
        searchOpenedHeaders[data.name] = true
        REP.Orig_ExpandFactionHeader(index)
        changed = true
      end
    end
    if not changed then break end
  end
end

local function OpenAllHeaders()
  if searchOpenedHeaders or not REP.Orig_ExpandFactionHeader then return end
  REP:RunWithSuppressedFactionUpdates(OpenAllHeadersInner)
end

local function CloseOpenedHeadersInner(opened)
  for index = REP.Orig_GetNumFactions(), 1, -1 do
    local data = REP:GetFactionDataByIndex(index)
    if data and data.isHeader and not data.isCollapsed and data.name and opened[data.name] then
      REP.Orig_CollapseFactionHeader(index)
    end
  end
end

local function CloseOpenedHeaders()
  local opened = searchOpenedHeaders
  searchOpenedHeaders = nil
  if not opened or not REP.Orig_CollapseFactionHeader then return end
  REP:RunWithSuppressedFactionUpdates(CloseOpenedHeadersInner, opened)
end

local searchButton, searchBox

local function SetSearchText(text)
  text = (text or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
  if text == searchText then return end
  local was = IsSearching()
  searchText = text
  if not was and IsSearching() then OpenAllHeaders()
  elseif was and not IsSearching() then CloseOpenedHeaders() end
  if ReputationListScrollFrameScrollBar then ReputationListScrollFrameScrollBar:SetValue(0) end
  if ReputationFrame and ReputationFrame:IsVisible() and ReputationFrame_Update then ReputationFrame_Update() end
end

local function SetSearchOpen(open)
  if not searchBox then return end
  searchBox:SetShown(open)
  searchButton:SetShown(not open)
  if REP_OptionsButton then REP_OptionsButton:SetShown(not open) end
  if REP_OrderByStandingCheckBox then REP_OrderByStandingCheckBox:SetShown(not open) end
  if open then searchBox:SetFocus() end
end

local function EndSearch()
  if not searchBox then return end
  if (searchBox:GetText() or "") ~= "" then searchBox:SetText("") end
  searchBox:ClearFocus()
  SetSearchText("")
  SetSearchOpen(false)
end

local function CreateSearch()
  if searchButton or not ReputationFrame then return end

  searchButton = CreateFrame("Button", "REP_FactionSearchButton", ReputationFrame)
  searchButton:SetSize(20, 20)
  local icon = searchButton:CreateTexture(nil, "ARTWORK")
  icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  icon:SetSize(14, 14)
  icon:SetPoint("CENTER")
  icon:SetVertexColor(0.9, 0.9, 0.9)
  local highlight = searchButton:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 1, 1, 0.12)
  searchButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(REP_TXT.searchFactions or SEARCH or "Search", 1, 1, 1)
    GameTooltip:Show()
  end)
  searchButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
  searchButton:SetScript("OnClick", function() SetSearchOpen(true) end)

  local ok, box = pcall(CreateFrame, "EditBox", "REP_FactionSearchBox", ReputationFrame, "SearchBoxTemplate")
  if not ok or not box then box = CreateFrame("EditBox", "REP_FactionSearchBox", ReputationFrame, "InputBoxTemplate") end
  searchBox = box
  box:SetHeight(20)
  box:SetAutoFocus(false)
  box:SetMaxLetters(40)
  if box.Instructions then box.Instructions:SetText(REP_TXT.searchFactions or SEARCH or "") end
  box:HookScript("OnTextChanged", function(self) SetSearchText(self:GetText()) end)
  box:HookScript("OnEscapePressed", EndSearch)
  box:HookScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:HookScript("OnEditFocusLost", function(self)
    if (self:GetText() or "") == "" then EndSearch() end
  end)
  if box.clearButton then box.clearButton:HookScript("OnClick", EndSearch) end
  box:Hide()
  REP:ElvSkin("editBox", box)

  local level = ReputationFrame:GetFrameLevel() + 20
  searchButton:SetFrameLevel(level)
  box:SetFrameLevel(level)
  ReputationFrame:HookScript("OnHide", EndSearch)
end

-- Settings, Order by Standing and search next to each other on the left of the header; the column labels
-- (Faction, Standing) are hidden.
function REP:LayoutClassicHeader()
  local gear, check = REP_OptionsButton, REP_OrderByStandingCheckBox
  if not gear or not check or not ReputationFrame then return end

  if ReputationFrameFactionLabel then ReputationFrameFactionLabel:Hide() end
  if ReputationFrameStandingLabel then ReputationFrameStandingLabel:Hide() end

  gear:ClearAllPoints()
  if REP.AfterWotlk then
    gear:SetPoint("TOPLEFT", ReputationFrame, "TOPLEFT", 54, -21)
  else
    gear:SetPoint("TOPLEFT", ReputationFrame, "TOPLEFT", 72, -36)
  end
  gear:SetFrameLevel(ReputationFrame:GetFrameLevel() + 20)

  check:ClearAllPoints()
  check:SetPoint("LEFT", gear, "RIGHT", 2, 0)
  local text = REP_OrderByStandingCheckBoxText
  local textWidth = text and math.ceil(text:GetStringWidth() or 0) or 0
  if textWidth <= 0 then textWidth = 110 end
  check:SetHitRectInsets(0, -(textWidth + 4), 0, 0)

  CreateSearch()
  searchButton:ClearAllPoints()
  if text then
    searchButton:SetPoint("LEFT", text, "RIGHT", 6, 0)
  else
    searchButton:SetPoint("LEFT", check, "RIGHT", textWidth + 6, 0)
  end
  searchBox:ClearAllPoints()
  searchBox:SetPoint("LEFT", gear, "LEFT", 6, 0)
  searchBox:SetPoint("RIGHT", searchButton, "RIGHT", 0, 0)

  if not REP.ClassicHeaderHooked then
    REP.ClassicHeaderHooked = true
    ReputationFrame:HookScript("OnShow", function() REP:LayoutClassicHeader() end)
  end
end

-----------------------------------
-- 12 REP_RepFrame_Up Start --
-----------------------------------
function REP_ReputationFrame_Update()
  local numFactionsDisplayed = NUM_FACTIONS_DISPLAYED or 14

  if (REP.OnLoadingScreen == false) then
    local numFactions
    if REP:ClassicListUsesEntries() then
      REP:StandingSort()
      numFactions = REP.OBS_numFactions
    else
      numFactions = REP.Orig_GetNumFactions()
    end

    -- Update scroll frame
    if (not FauxScrollFrame_Update(ReputationListScrollFrame, numFactions, numFactionsDisplayed, REPUTATIONFRAME_FACTIONHEIGHT)) then
      ReputationListScrollFrameScrollBar:SetValue(0)
    end

    if ReputationFrameStandingLabel then
      if (REP_Data.Global.ShowMissing) then
        if string.find(REP.Orig_StandingText, REP_TXT.missing) then
          ReputationFrameStandingLabel:SetText(REP.Orig_StandingText)
        else
          ReputationFrameStandingLabel:SetText(REP.Orig_StandingText.." "..REP_TXT.missing)
        end
      else
        if string.find(REP.Orig_StandingText, REP_TXT.missing) then
          ReputationFrameStandingLabel:SetText(string.gsub(REP.Orig_StandingText, REP_TXT.missing, ""))
        else
          ReputationFrameStandingLabel:SetText(REP.Orig_StandingText)
        end
      end
    end

    local guid = UnitGUID("player")
    local factionOffset = FauxScrollFrame_GetOffset(ReputationListScrollFrame)

    if REP.AfterWoD and ReputationFrame.paragonFramesPool then
      ReputationFrame.paragonFramesPool:ReleaseAll()
    end

    for i = 1, numFactionsDisplayed, 1 do
      local factionBar
      local factionStanding
      local factionHeader
      local factionCheck
      local factionTitle
      local factionButton
      local factionBackground
      local factionBarPreview
      local factionAtWarIndicator
      local factionRightBarTexture
      local factionIndex

      factionIndex = factionOffset + i
      local name, factionID, inactive
      local factionData = REP:GetFactionDataByIndex(factionIndex)

      if factionData then
        name = factionData.name
        factionID = factionData.factionID
      end

      inactive = REP:IsFactionInactiveByIndex(factionIndex)

      if (guid) then
        REP:InitOrCheckSavedVariables()
        if (inactive and not REP_Data.ProfileKeys[guid].inactiveFactions[factionID]) then
          REP_Data.ProfileKeys[guid].inactiveFactions[factionID] = true
        end
      end

      local factionRow = _G["ReputationBar"..i]
      factionHeader = _G["ReputationHeader"..i]
      factionCheck = _G["ReputationBar"..i.."Check"]
      factionTitle = _G["ReputationBar"..i.."FactionName"]
      factionButton = _G["ReputationBar"..i.."ExpandOrCollapseButton"]
      factionBackground = _G["ReputationBar"..i.."Background"]
      factionBarPreview = _G["REP_StatusBar"..i]
      factionAtWarIndicator = _G["ReputationBar"..i.."AtWarCheck"]
      factionRightBarTexture = _G["ReputationBar"..i.."ReputationBarRight"]

      if REP.AfterTBC then
        factionBar = _G["ReputationBar"..i.."ReputationBar"]
        factionStanding = _G["ReputationBar"..i.."ReputationBarFactionStanding"]
      else
        factionBar = _G["ReputationBar"..i]
        factionStanding = _G["ReputationBar"..i.."FactionStanding"]
      end

      if factionRow and not factionRow._repTooltipHooked then
        factionRow:HookScript("OnEnter", function(self)
          local factionData = REP:GetFactionDataByIndex(self.index)

          if factionData and factionTitle and not string.find(factionTitle:GetText(), "->", 1, true) then
            REP:ShowReputationTooltip(self, factionData.factionID)
          end
        end)
        factionRow:HookScript("OnLeave", function() GameTooltip:Hide() end)
        factionRow._repTooltipHooked = true
      end

      if (factionIndex <= numFactions) then
        local entry = REP:ClassicListUsesEntries() and REP.Entries and REP.Entries[factionIndex]
        if entry and entry.default then
          -- A row of the default list (default order with favourites).
          if REP.AfterTBC then
            REP:OriginalRepOrderWithoutFactionHeader(i, entry.i, factionRow, factionBar, factionBarPreview, factionTitle, factionButton, factionStanding, factionAtWarIndicator, factionBackground)
          else
            if factionHeader then factionHeader:Hide() end
            REP:OriginalRepOrderWithFactionHeader(i, entry.i, factionBar, factionHeader, factionCheck, factionTitle, factionStanding, factionAtWarIndicator, factionRightBarTexture)
          end
        elseif entry then
          if REP.AfterTBC then
            REP:SortByStandingWithoutFactionHeader(i, factionIndex, factionRow, factionBar, factionBarPreview, factionTitle, factionButton, factionStanding, factionAtWarIndicator, factionBackground)
          else
            REP:SortByStandingWithFactionHeader(i, factionIndex, factionBar, factionHeader, factionCheck, factionTitle, factionStanding, factionAtWarIndicator, factionRightBarTexture)
          end
          -- The Favourites header in the default order: its own index, the other rows keep the list indexes.
          if REP.EntriesDefaultMode and entry.header then
            if factionRow then factionRow.index = FAVOURITES_HEADER end
            if factionHeader then factionHeader.index = FAVOURITES_HEADER end
          end
        else
          if REP.AfterTBC then
            REP:OriginalRepOrderWithoutFactionHeader(i, factionIndex, factionRow, factionBar, factionBarPreview, factionTitle, factionButton, factionStanding, factionAtWarIndicator, factionBackground)
          else
            REP:OriginalRepOrderWithFactionHeader(i, factionIndex, factionBar, factionHeader, factionCheck, factionTitle, factionStanding, factionAtWarIndicator, factionRightBarTexture)
          end
        end
      else
        if factionRow then factionRow:Hide() end
        if factionHeader then factionHeader:Hide() end
      end
    end
  end
end

function REP_ExpandFactionHeader(index) -- replaces ExpandFactionHeader
  if not index then return end

  if REP:ClassicListUsesEntries() and REP.EntriesDefaultMode then
    REP.Collapsed = REP.Collapsed or {}
    if index == FAVOURITES_HEADER then REP.Collapsed[10] = nil else REP.Orig_ExpandFactionHeader(index) end
    ReputationFrame_Update()
  elseif REP:ClassicListUsesEntries() then
    if not REP.Entries then return end
    if not REP.Entries[index] then return end
    REP.Collapsed[REP.Entries[index].i] = nil
    ReputationFrame_Update()
  else
    REP.Orig_ExpandFactionHeader(index)
  end
end

function REP_ReputationFrame_SetRowType(factionRow, isChild, isHeader, hasRep)
  -- rowType is a binary table of type isHeader, isChild

  do
    local factionRowName = factionRow:GetName()
    local factionBar = _G[factionRowName.."ReputationBar"]
    local factionTitle = _G[factionRowName.."FactionName"]
    local factionStanding = _G[factionRowName.."ReputationBarFactionStanding"]
    local factionBackground = _G[factionRowName.."Background"]
    local factionLeftTexture = _G[factionRowName.."ReputationBarLeftTexture"]
    local factionRightTexture = _G[factionRowName.."ReputationBarRightTexture"]
    local factionButton

    if not REP.AfterTBC then
      factionButton = _G[factionRowName.."ReputationHeader"]
    else
      factionButton = _G[factionRowName.."ExpandOrCollapseButton"]
    end

    if (factionLeftTexture) then factionLeftTexture:SetWidth(62) end
    if (factionRightTexture) then factionRightTexture:SetWidth(42) end
    if (factionBar) then factionBar:SetPoint("RIGHT", factionRow, "RIGHT", 0, 0) end

    if (isHeader) then
      -- show indent on child rows (isChild)
      if (false) then
        factionRow:SetPoint("LEFT", ReputationFrame, "LEFT", 35, 0)
      else
        factionRow:SetPoint("LEFT", ReputationFrame, "LEFT", 23, 0)
      end

      if (factionButton) then
        factionButton:SetPoint("LEFT", factionRow, "LEFT", 3, 0)
        factionButton:Show()
      end

      factionTitle:SetWidth(145)
      factionTitle:SetPoint("LEFT",factionButton,"RIGHT",10, 0)
      factionTitle:SetFontObject(GameFontNormalLeft)


      if (factionBackground) then factionBackground:Hide() end

      if (factionLeftTexture) then
        factionLeftTexture:SetHeight(15)
        factionLeftTexture:SetWidth(60)
        factionLeftTexture:SetTexCoord(0.765625, 1.0, 0.046875, 0.28125)
      end

      if (factionRightTexture) then
        factionRightTexture:SetHeight(15)
        factionRightTexture:SetWidth(39)
        factionRightTexture:SetTexCoord(0.0, 0.15234375, 0.390625, 0.625)
      end

      if (factionBar) then factionBar:SetWidth(99) end
    else
      -- show indent on child rows (no way of saying when it's a child row of an other child row)
      if(false) then
        factionRow:SetPoint("LEFT", ReputationFrame, "LEFT", 41, 0)
      else
        factionRow:SetPoint("LEFT", ReputationFrame, "LEFT", 29, 0)
      end

      factionTitle:SetWidth(160)
      factionButton:Hide()
      factionTitle:SetPoint("LEFT", factionRow, "LEFT", 10, 0)
      factionTitle:SetFontObject(GameFontHighlightSmall)
      factionBackground:Show()
      factionLeftTexture:SetHeight(21)
      factionRightTexture:SetHeight(21)
      factionLeftTexture:SetTexCoord(0.7578125, 1.0, 0.0, 0.328125)
      factionRightTexture:SetTexCoord(0.0, 0.1640625, 0.34375, 0.671875)
      factionBar:SetWidth(101)
    end

    if ((hasRep) or (not isHeader)) then
      factionStanding:Show()
      factionBar:Show()
      factionBar:GetParent().hasRep = true
    else
      if (factionStanding) then factionStanding:Hide() end
      if (factionBar) then
        factionBar:Hide()
        factionBar:GetParent().hasRep = false
      end
    end
  end
end

function REP_CollapseFactionHeader(index) -- replaces CollapseFactionHeader
  if not index then return end

  if REP:ClassicListUsesEntries() and REP.EntriesDefaultMode then
    REP.Collapsed = REP.Collapsed or {}
    if index == FAVOURITES_HEADER then REP.Collapsed[10] = true else REP.Orig_CollapseFactionHeader(index) end
    ReputationFrame_Update()
  elseif REP:ClassicListUsesEntries() then
    if not REP.Entries then return end
    if not REP.Entries[index] then return end
    REP.Collapsed[REP.Entries[index].i] = true
    ReputationFrame_Update()
  else
    REP.Orig_CollapseFactionHeader(index)
  end
end

function REP_ReputationBar_OnClick(self)
  -- redo from the main Reputation file
  if ((ReputationDetailFrame:IsVisible() or (REP.Orig_ReputationDetailFrame and REP.Orig_ReputationDetailFrame:IsVisible())) and (REP.Orig_GetSelectedFaction() == self.index)) then
    REP:PlayCheckBoxSound(false)
    REP.Orig_ReputationDetailFrame:Hide()
  else
    if (self.hasRep and REP.Orig_ReputationDetailFrame) then
      SetSelectedFaction(self.index)

      REP:PlayCheckBoxSound(true)
      REP.Orig_ReputationDetailFrame:Show()
      REP:FillReputationDetailFrameWithData()

      if (REP_Data.Global.ExtendDetails) then
        REP_BuildUpdateList()
        REP_UpdateList_Update()
      end

      ReputationFrame_Update()
    end
  end
end

function REP:StandingSort()
  REP.EntriesDefaultMode = not REP:GetSortByStanding() and not IsSearching()
  if REP.EntriesDefaultMode then
    BuildDefaultOrderEntries()
    return
  end

  local standings = {}
  local guid = UnitGUID("player")

  for i = 1, REP.Orig_GetNumFactions() do
    local reputationInfo = REP:GetFactionDataByIndex(i)

    if not reputationInfo then return end

    local name = reputationInfo.name
    local description = reputationInfo.description
    local standingID = reputationInfo.reaction
    local barMax = reputationInfo.nextReactionThreshold
    local barValue = reputationInfo.currentStanding
    local isHeader = reputationInfo.isHeader
    local hasRep = reputationInfo.isHeaderWithRep
    local isWatched = reputationInfo.isWatched
    local isChild = reputationInfo.isChild
    local factionID = reputationInfo.factionID
    local hasBonusRepGain = reputationInfo.hasBonusRepGain
    
    local friendReputationInfo = REP:GetFriendFactionDataByID(factionID)
    local isFrend = (friendReputationInfo and friendReputationInfo.isFriend) or false

    if isFrend then
      standingID = standingID + 2
    end

    REP:InitOrCheckSavedVariables()

    -- Inactive factions are left out, favourites are always shown.
    if (guid and (not REP_Data.ProfileKeys[guid].inactiveFactions[factionID] or REP:IsFavouriteFaction(factionID))) then
      if (REP.AfterWoD and REP_Data.Global.ShowParagonBar and REP:IsAtParagon(factionID, standingID)) then
        local currentValue, threshold, _, _ = REP.Orig_GetFactionParagonInfo(factionID)
        barMax, barValue, standingID = threshold, mod(currentValue, threshold), 9
      end

      -- Favourites: their own group at the top.
      if REP:IsFavouriteFaction(factionID) then standingID = 10 end

      if ((not isHeader or hasRep) and REP:ClassicSearchMatches(name)) then
        if not standings[standingID] then
          standings[standingID] = {}
        end

        local size = REP:TableSize(standings[standingID])
        local entry = {}
        local inserted = false
        entry.missing = barMax - barValue
        entry.i = i

        if (size) then
          for j = 1, size do
            if (not inserted) then
              if (standings[standingID][j].missing > entry.missing) then
                table.insert(standings[standingID], j, entry)
                inserted = true
              end
            end
          end

          if (not inserted) then
            table.insert(standings[standingID], entry)
          end
        else
          table.insert(standings[standingID], entry)
        end
      end
    end
  end

  -- find Number of elements to display
  local numFactions = 0
  REP.Entries = {}

  if (not REP.Collapsed) then
    REP.Collapsed = {}
  end

  for i = 10, 1, -1 do
    if REP:TableSize(standings[i]) then
      if (standings[i]) then
        numFactions = numFactions + 1 -- count standing as header
        REP.Entries[numFactions] = {}
        REP.Entries[numFactions].header = true
        REP.Entries[numFactions].i = i	-- this is the standingID
        REP.Entries[numFactions].size = REP:TableSize(standings[i]) -- this is the number of factions with this standing

        if (not REP.Collapsed[i] or IsSearching()) then
          for j in pairs(standings[i]) do
            numFactions = numFactions + 1 -- count each faction in the current standing
            REP.Entries[numFactions] = {}
            REP.Entries[numFactions].header = false
            REP.Entries[numFactions].i = standings[i][j].i -- this is the index into the faction table
            REP.Entries[numFactions].size = 0
          end
        end
      end
    end
  end

  REP.OBS_numFactions = numFactions
end

function REP_ReputationDetailFrame_IsShown(flag, flag2, i)
  local name, description, atWarWith, canToggleAtWar, isWatched

  local reputationInfo = REP:GetFactionDataByIndex(REP.Orig_GetSelectedFaction())
  name = reputationInfo.name
  description = reputationInfo.description
  atWarWith = reputationInfo.atWarWith
  canToggleAtWar = reputationInfo.canToggleAtWar
  isWatched = reputationInfo.isWatched

  ReputationDetailFactionName:SetText(name)
  ReputationDetailFactionDescription:SetText(description)

  if (atWarWith) then
    REP.Orig_DetailAtWarCheckBox:SetChecked(true)
  else
    REP.Orig_DetailAtWarCheckBox:SetChecked(false)
  end

  if flag then
    REP.Orig_DetailAtWarCheckBox:Enable()
    REP.Orig_DetailAtWarCheckBoxText:SetTextColor(RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b)
  else
    REP.Orig_DetailAtWarCheckBox:Disable()
    REP.Orig_DetailAtWarCheckBoxText:SetTextColor(GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b)
  end  

  if flag2 == 2 then
    if (not isHeader) then
      REP.Orig_DetailInactiveCheckBox:Enable()
      REP.Orig_DetailInactiveCheckBoxText:SetTextColor(REP.Orig_DetailInactiveCheckBoxText:GetFontObject():GetTextColor())
    else
      REP.Orig_DetailInactiveCheckBox:Disable()
      REP.Orig_DetailInactiveCheckBoxText:SetTextColor(GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b)
    end

    if i then
      _G["ReputationBar"..i.."ReputationBarHighlight1"]:Show()
      _G["ReputationBar"..i.."ReputationBarHighlight2"]:Show()
    end
  end

  if (REP:IsFactionInactiveByIndex(REP.Orig_GetSelectedFaction())) then
    REP.Orig_DetailInactiveCheckBox:SetChecked(true)
  else
    REP.Orig_DetailInactiveCheckBox:SetChecked(false)
  end

  if (isWatched) then
    REP.Orig_DetailMainScreenCheckBox:SetChecked(true)
  else
    REP.Orig_DetailMainScreenCheckBox:SetChecked(false)
  end
end

--------------------------
-- 21 rep Main window
--------------------------
function REP:SortByStandingWithoutFactionHeader(i, factionIndex, factionRow, factionBar, factionBarPreview, factionTitle, factionButton, factionStanding, factionAtWarIndicator, factionBackground)
  local OBS_fi = REP.Entries[factionIndex]
  local OBS_fi_i = OBS_fi.i

  if (OBS_fi.header) then
    REP_ReputationFrame_SetRowType(factionRow, isChild, OBS_fi.header, hasRep)

    -- display the standingID as Header
    if (OBS_fi_i == 10) then
      factionTitle:SetText((REP_TXT.favourites or "Favourites").." ("..tostring(OBS_fi.size)..")")
    elseif (OBS_fi_i == 9) then
      factionTitle:SetText("Paragon".." ("..tostring(OBS_fi.size)..")")
    elseif (OBS_fi_i == 8) then
      factionTitle:SetText(GetText("FACTION_STANDING_LABEL"..OBS_fi_i, gender).." ("..tostring(OBS_fi.size)..")")
    else
      factionTitle:SetText(GetText("FACTION_STANDING_LABEL"..OBS_fi_i, gender).." -> "..GetText("FACTION_STANDING_LABEL"..OBS_fi_i + 1, gender).." ("..tostring(OBS_fi.size)..")")
    end

    if (REP.Collapsed[OBS_fi_i]) then
      factionButton:SetNormalTexture("Interface\\Buttons\\UI-PlusButton-Up")
    else
      factionButton:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up")
    end

    factionRow.index = factionIndex
    factionRow.isCollapsed = REP.Collapsed[OBS_fi_i]
  else
    -- get the info for this Faction
    local isParagon
    local isCapped
    local name, description, standingID, barMin, barMax, barValue, atWarWith, canToggleAtWar, isHeader, isCollapsed, hasRep, isWatched, isChild, factionID, hasBonusRepGain = REP.Orig_GetFactionDataByIndex(OBS_fi_i)
    
    local friendReputationInfo = REP_Friend_Detail(factionID, standingID, factionRow)
    local colorIndex = friendReputationInfo.colorIndex
    local isCappedFriendship = friendReputationInfo.isCappedFriendship
    local factionStandingtext = friendReputationInfo.factionStandingtext
    local isFriend = friendReputationInfo.isFriend

    -- Normalize Values
    local origBarValue = barValue

    if (standingID == MAX_REPUTATION_REACTION) then
      isCapped = true
    end

    if(REP.AfterCata and (isCappedFriendship or standingID == 8)) then
      -- If exalted show a full green bar
      barMin, barMax, barValue = 0, 1, 1
    end

    barMax = barMax - barMin
    barValue = barValue - barMin
    barMin = 0

    if REP.AfterWoD then
      if (factionID and REP:IsAtParagon(factionID, standingID)) then
        isParagon = true
  
        local paragonFrame = ReputationFrame.paragonFramesPool:Acquire()
        local currentValue, threshold, rewardQuestID, hasRewardPending = REP.Orig_GetFactionParagonInfo(factionID)
  
        origBarValue = mod(currentValue, threshold)
        C_Reputation.RequestFactionParagonPreloadRewardData(factionID)
  
        paragonFrame.factionID = factionID
        paragonFrame:SetPoint("RIGHT", factionRow, 11, 0)
        paragonFrame.Glow:SetShown(hasRewardPending)
        paragonFrame.Check:SetShown(hasRewardPending)
        paragonFrame:Show()
  
        colorIndex = 9
  
        -- Set reputation bar to paragon values if user option is activated and faction is at paragon rep
        if REP_Data.Global.ShowParagonBar then
          local currentValue, threshold, rewardQuestID, hasRewardPending = REP.Orig_GetFactionParagonInfo(factionID)
          barMin, barMax, barValue = 0, threshold, mod(currentValue, threshold)
        end
      end
    end

    if(isParagon and REP_Data.Global.ShowParagonBar and REP_Data.Global.ShowMissing ~= true) then
      factionRow.rolloverText = HIGHLIGHT_FONT_COLOR_CODE.." "..format(REPUTATION_PROGRESS_FORMAT, barValue, barMax)..FONT_COLOR_CODE_CLOSE
    elseif(isCapped or isCappedFriendship) then
      factionRow.rolloverText = nil
    elseif(REP_Data.Global.ShowMissing ~= true) then
      factionRow.rolloverText = HIGHLIGHT_FONT_COLOR_CODE.." "..format(tostring(REPUTATION_PROGRESS_FORMAT), barValue, barMax)..FONT_COLOR_CODE_CLOSE
    else
      factionRow.rolloverText = nil
    end

    local toExalted = 0
    if (standingID < 8) then
      toExalted = REP.ToExalted[standingID] + barMax - barValue
    end

    local toBFF = 0
    if (isCappedFriendship ~= true and isFriend) then
      toBFF = REP_GetFriendFactionRemaining(factionID, factionStandingtext, barMax, barValue)
    end

    factionRow.index = OBS_fi_i

    if (REP_Data.Global.ShowMissing) then
      if ((barMax - barValue) ~= 0 and isParagon and REP_Data.Global.ShowParagonBar) then
        factionRow.standingText = tostring(REP_TXT.STAND_LV[9]).." ("..barMax - barValue..")"
      elseif ((barMax - barValue) ~= 0) then
        if(factionStandingtext) then
          factionRow.standingText = factionStandingtext.." ("..barMax - barValue..")"
        else
          factionRow.standingText = "("..barMax - barValue..")"
        end
      else
        factionRow.standingText = factionStandingtext
      end
    else
      if(isParagon and REP_Data.Global.ShowParagonBar) then
        factionRow.standingText = tostring(REP_TXT.STAND_LV[9])
      else
        factionRow.standingText = factionStandingtext
      end
    end

    factionTitle:SetText(name)
    factionStanding:SetText(factionRow.standingText)

    if (isCappedFriendship) then
      factionRow.tooltip = nil
    else
      factionRow.tooltip = HIGHLIGHT_FONT_COLOR_CODE.." "..barValue.." / "..barMax..FONT_COLOR_CODE_CLOSE
    end

    factionBar:SetMinMaxValues(0, barMax)
    factionBar:SetValue(barValue)

    local color
    if colorIndex then
      color = REP.FACTION_BAR_COLORS[colorIndex]
    else
      color = REP.FACTION_BAR_COLORS[standingID]
    end

    factionBar:SetStatusBarColor(color.r, color.g, color.b)

    if(REP.AfterMoP) then
      factionBar.BonusIcon:SetShown(hasBonusRepGain)
    end

    local previewValue = 0
    if (REP_Data.Global.ShowPreviewRep) then
      previewValue = REP:GetReadyReputation(OBS_fi_i)
    end

    if ((previewValue > 0) and not ((standingID == 8) and (barMax - barValue == 1))) then
      factionBarPreview:Show()
      factionBarPreview:SetMinMaxValues(0, barMax)
      previewValue = previewValue + barValue

      if (previewValue > barMax) then previewValue = barMax end

      factionBarPreview:SetValue(previewValue)
      factionBarPreview:SetID(factionIndex)
      factionBarPreview:SetStatusBarColor(0.8, 0.8, 0.8, 0.5)
    else
      if factionBarPreview then
        factionBarPreview:Hide()
      end
    end

    REP_ReputationFrame_SetRowType(factionRow, isChild, OBS_fi.header, hasRep)
    factionRow:Show()

    -- Update details if this is the selected Faction
    if (atWarWith) then
      _G["ReputationBar"..i.."ReputationBarAtWarHighlight1"]:Show()
      _G["ReputationBar"..i.."ReputationBarAtWarHighlight2"]:Show()
      if factionAtWarIndicator then
        factionAtWarIndicator:Show()
      end
    else
      _G["ReputationBar"..i.."ReputationBarAtWarHighlight1"]:Hide()
      _G["ReputationBar"..i.."ReputationBarAtWarHighlight2"]:Hide()
      if factionAtWarIndicator then
        factionAtWarIndicator:Hide()
      end
    end

    if (OBS_fi_i == REP.Orig_GetSelectedFaction()) then
      if (REP.Orig_ReputationDetailFrame and REP.Orig_ReputationDetailFrame:IsVisible()) then
        local flag = canToggleAtWar and 1 or nil
        REP_ReputationDetailFrame_IsShown(flag, 1)

        REP:FillReputationDetailFrameWithData()

        _G["ReputationBar"..i.."ReputationBarHighlight1"]:Show()
        _G["ReputationBar"..i.."ReputationBarHighlight2"]:Show()
      end
    else
      _G["ReputationBar"..i.."ReputationBarHighlight1"]:Hide()
      _G["ReputationBar"..i.."ReputationBarHighlight2"]:Hide()
    end
  end
end

----------------------------------------------
-- REP:OriginalRepOrderWithoutFactionHeader
----------------------------------------------
function REP:OriginalRepOrderWithoutFactionHeader(i, factionIndex, factionRow, factionBar, factionBarPreview, factionTitle, factionButton, factionStanding, factionAtWarIndicator, factionBackground)
  -- get the info for this Faction
  local name, description, standingID, barMin, barMax, barValue, atWarWith, canToggleAtWar, isHeader, isCollapsed, hasRep, isWatched, isChild, factionID, hasBonusRepGain, isAccountWide
  local isParagon

  name, description, standingID, barMin, barMax, barValue, atWarWith, canToggleAtWar, isHeader, isCollapsed, hasRep, isWatched, isChild, factionID, hasBonusRepGain = REP.Orig_GetFactionDataByIndex(factionIndex)

  factionTitle:SetText(name)

  if (isCollapsed) then
    factionButton:SetNormalTexture("Interface\\Buttons\\UI-PlusButton-Up")
  else
    factionButton:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up")
  end

  factionRow.index = factionIndex
  factionRow.isCollapsed = isCollapsed

  local friendReputationInfo = REP_Friend_Detail(factionID, standingID, factionRow)
  local colorIndex = friendReputationInfo.colorIndex
  local isCappedFriendship = friendReputationInfo.isCappedFriendship
  local factionStandingtext = friendReputationInfo.factionStandingtext
  local isFriend = friendReputationInfo.isFriend

  local origBarValue = barValue

  if REP.AfterWoD then
    if (factionID and REP.Orig_IsFactionParagon(factionID)) then
      isParagon = true

      local currentValue, threshold, rewardQuestID, hasRewardPending = REP.Orig_GetFactionParagonInfo(factionID)
      local paragonFrame = ReputationFrame.paragonFramesPool:Acquire()

      paragonFrame.factionID = factionID
      paragonFrame:SetPoint("RIGHT", factionRow, 11, 0)

      origBarValue = mod(currentValue, threshold)
      C_Reputation.RequestFactionParagonPreloadRewardData(factionID)
      paragonFrame.Glow:SetShown(hasRewardPending)
      paragonFrame.Check:SetShown(hasRewardPending)
      paragonFrame:Show()

      colorIndex = 9
    end
  end

  local isCapped
  if (standingID == MAX_REPUTATION_REACTION) then
    isCapped = true
  end

  if(REP.AfterCata and (isCappedFriendship or standingID == 8)) then
    -- If exalted show a full green bar
    barMin, barMax, barValue = 0, 1, 1
  end

  -- Set reputation bar to paragon values if user option is activated and faction is at paragon rep
  if(isParagon and REP_Data.Global.ShowParagonBar) then
    local currentValue, threshold, rewardQuestID, hasRewardPending = REP.Orig_GetFactionParagonInfo(factionID)
    barMin, barMax, barValue = 0, threshold, mod(currentValue, threshold)
  end

  -- Normalize Values
  barMax = barMax - barMin
  barValue = barValue - barMin
  barMin = 0

  if(isParagon and REP_Data.Global.ShowParagonBar and REP_Data.Global.ShowMissing ~= true) then
    factionRow.rolloverText = HIGHLIGHT_FONT_COLOR_CODE.." "..format(REPUTATION_PROGRESS_FORMAT, barValue, barMax)..FONT_COLOR_CODE_CLOSE
  elseif(isCapped or isCappedFriendship) then
    factionRow.rolloverText = nil
  elseif(REP_Data.Global.ShowMissing ~= true) then
    factionRow.rolloverText = HIGHLIGHT_FONT_COLOR_CODE.." "..format(tostring(REPUTATION_PROGRESS_FORMAT), barValue, barMax)..FONT_COLOR_CODE_CLOSE
  else
    factionRow.rolloverText = nil
  end

  local toExalted = 0
  if (standingID < 8) then
    toExalted = REP.ToExalted[standingID] + barMax - barValue
  end

  local toBFF = 0
  if (isCappedFriendship ~= true and isFriend) then
    toBFF = REP_GetFriendFactionRemaining(factionID, factionStandingtext, barMax, barValue)
  end

  if (REP_Data.Global.ShowMissing) then
    if ((barMax - barValue) ~= 0 and isParagon and REP_Data.Global.ShowParagonBar) then
      factionRow.standingText = "Paragon".." ("..barMax - barValue..")"
    elseif ((barMax - barValue) ~= 0) then
      if factionStandingtext then
        factionRow.standingText = factionStandingtext.." ("..barMax - barValue..")"
      else
       factionRow.standingText = "("..barMax - barValue..")"
      end
    else
      factionRow.standingText = factionStandingtext
    end
  else
    if(isParagon and REP_Data.Global.ShowParagonBar) then
      factionRow.standingText = "Paragon"
    else
      factionRow.standingText = factionStandingtext
    end
  end

  factionStanding:SetText(factionRow.standingText)

  if (isCappedFriendship) then
    factionRow.tooltip = nil
  else
    factionRow.tooltip = HIGHLIGHT_FONT_COLOR_CODE.." "..barValue.." / "..barMax..FONT_COLOR_CODE_CLOSE
  end

  REP_ReputationFrame_SetRowType(factionRow, isChild, isHeader, hasRep)
  factionRow:Show()

  factionBar:SetMinMaxValues(0, barMax)
  factionBar:SetValue(barValue)

  local color
  if colorIndex then
    color = REP.FACTION_BAR_COLORS[colorIndex]
  else
    color = REP.FACTION_BAR_COLORS[standingID]
  end

  factionBar:SetStatusBarColor(color.r, color.g, color.b)

  if(REP.AfterMoP) then
    factionBar.BonusIcon:SetShown(hasBonusRepGain)
  end

  local previewValue = 0
  if (REP_Data.Global.ShowPreviewRep) then
    previewValue = REP:GetReadyReputation(factionIndex)
  end

  if ((previewValue > 0) and not ((standingID == 8) and (barMax - barValue == 1))) then
    factionBarPreview:Show()
    factionBarPreview:SetMinMaxValues(0, barMax)
    previewValue = previewValue + barValue

    if (previewValue > barMax) then previewValue = barMax end

    factionBarPreview:SetValue(previewValue)
    factionBarPreview:SetID(factionIndex)
    factionBarPreview:SetStatusBarColor(0.8, 0.8, 0.8, 0.5)
  else
    -- factionBarPreview:Hide()
  end

  -- Update details if this is the selected Faction
  if (atWarWith) then
    _G["ReputationBar"..i.."ReputationBarAtWarHighlight1"]:Show()
    _G["ReputationBar"..i.."ReputationBarAtWarHighlight2"]:Show()
    if factionAtWarIndicator then
      factionAtWarIndicator:Show()
    end
  else
    _G["ReputationBar"..i.."ReputationBarAtWarHighlight1"]:Hide()
    _G["ReputationBar"..i.."ReputationBarAtWarHighlight2"]:Hide()
    if factionAtWarIndicator then
      factionAtWarIndicator:Hide()
    end
  end

  if (factionIndex == REP.Orig_GetSelectedFaction()) then
    if (ReputationDetailFrame:IsShown()) then
      if (canToggleAtWar and (not isHeader)) then local flag = 1 end
      REP_ReputationDetailFrame_IsShown(flag, 2)
    end

    if (REP.Orig_ReputationDetailFrame and REP.Orig_ReputationDetailFrame:IsVisible()) then
      REP:FillReputationDetailFrameWithData()
      _G["ReputationBar"..i.."ReputationBarHighlight1"]:Show()
      _G["ReputationBar"..i.."ReputationBarHighlight2"]:Show()
    end
  else
    _G["ReputationBar"..i.."ReputationBarHighlight1"]:Hide()
    _G["ReputationBar"..i.."ReputationBarHighlight2"]:Hide()
  end
end
----------------------------------------------
-- REP:SortByStandingWithFactionHeader
----------------------------------------------
function REP:SortByStandingWithFactionHeader(i, factionIndex, factionBar, factionHeader, factionCheck, factionTitle, factionStanding, factionAtWarIndicator, factionRightBarTexture)
  local OBS_fi = REP.Entries[factionIndex]
  local OBS_fi_i = OBS_fi.i

  local name, description, standingID, barMin, barMax, barValue, atWarWith, canToggleAtWar, isHeader, isCollapsed, hasRep, isWatched, isChild, factionID, hasBonusRepGain, canBeLFGBonus = REP.Orig_GetFactionDataByIndex(OBS_fi_i)
  local origBarValue = barValue
  local toExalted

  if (OBS_fi.header) then
    if (OBS_fi_i == 10) then
      factionHeader.Text:SetText((REP_TXT.favourites or "Favourites").." ("..tostring(OBS_fi.size)..")")
    elseif (OBS_fi_i == 8) then
      factionHeader.Text:SetText(GetText("FACTION_STANDING_LABEL"..OBS_fi_i, gender).." ("..tostring(OBS_fi.size)..")")
    else
      factionHeader.Text:SetText(GetText("FACTION_STANDING_LABEL"..OBS_fi_i, gender).." -> "..GetText("FACTION_STANDING_LABEL"..OBS_fi_i + 1, gender).." ("..tostring(OBS_fi.size)..")")
    end

    if (REP.Collapsed[OBS_fi_i]) then
      factionHeader:SetNormalTexture("Interface\\Buttons\\UI-PlusButton-Up")
    else
      factionHeader:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up")
    end

    factionHeader.index = factionIndex
    factionHeader.isCollapsed = REP.Collapsed[OBS_fi_i]

    factionBar:Hide()
    factionHeader:Show()
    factionCheck:Hide()
  else
    factionStandingText = GetText("FACTION_STANDING_LABEL"..standingID, gender)
    factionStanding:SetText(factionStandingText)
    factionTitle:SetText(name)

    if (atWarWith) then
      if factionAtWarIndicator then
        factionAtWarIndicator:Show()
      end
    else
      if factionAtWarIndicator then
        factionAtWarIndicator:Hide()
      end
    end

    barMax = barMax - barMin
    barValue = barValue - barMin
    barMin = 0

    if (standingID < 8) then
      toExalted = REP.ToExalted[standingID] + barMax - barValue
    end

    factionBar.index = OBS_fi_i
    factionBar.standingText = factionStandingText
    factionBar.tooltip  = HIGHLIGHT_FONT_COLOR_CODE.." "..barValue.." / "..barMax..FONT_COLOR_CODE_CLOSE
    factionBar:SetMinMaxValues(0, barMax)
    factionBar:SetValue(barValue)
    color = REP.FACTION_BAR_COLORS[standingID]
    factionBar:SetStatusBarColor(color.r, color.g, color.b)
    factionBar:SetID(factionIndex)
    factionBar:Show()
    factionHeader:Hide()

    if (REP_Data.Global.ShowMissing) then
      if (barMax - barValue ~= 0) then
        factionStanding:SetText(factionStandingText .. " ("..barMax - barValue..")")
        factionBar.standingText = factionStandingText .. " ("..barMax - barValue..")"
        factionBar.tooltip = nil
      end
    end

    if (hasRep) or (not isHeader) then
      factionBar.hasRep = true
    else
      factionBar.hasRep = false
    end

    if (isWatched) then
      factionCheck:Show()
      factionTitle:SetWidth(100)
      factionCheck:SetPoint("LEFT", factionTitle, "LEFT", factionTitle:GetStringWidth(), 0)
    else
      factionCheck:Hide()
      factionTitle:SetWidth(110)
    end

    if (OBS_fi_i == REP.Orig_GetSelectedFaction()) then
      if (REP.Orig_ReputationDetailFrame and REP.Orig_ReputationDetailFrame:IsVisible()) then
        local flag = canToggleAtWar and 1 or nil
        REP_ReputationDetailFrame_IsShown(flag, 1)

        REP:FillReputationDetailFrameWithData()

        _G["ReputationBar"..i.."Highlight1"]:Show()
        _G["ReputationBar"..i.."Highlight2"]:Show()
      end
    else
      _G["ReputationBar"..i.."Highlight1"]:Hide()
      _G["ReputationBar"..i.."Highlight2"]:Hide()
    end
  end
end

----------------------------------------------
-- REP:OriginalRepOrderWithFactionHeader
----------------------------------------------
function REP:OriginalRepOrderWithFactionHeader(i, factionIndex, factionBar, factionHeader, factionCheck, factionTitle, factionStanding, factionAtWarIndicator, factionRightBarTexture)
  -- get the info for this Faction
  local name, description, standingID, barMin, barMax, barValue, atWarWith, canToggleAtWar, isHeader, isCollapsed, hasRep, isWatched, isChild, factionID, hasBonusRepGain, canBeLFGBonus = REP.Orig_GetFactionDataByIndex(factionIndex)
  local origBarValue = barValue
  local toExalted

  if (isHeader) then
    factionHeader.Text:SetText(name)

    if (isCollapsed) then
      factionHeader:SetNormalTexture("Interface\\Buttons\\UI-PlusButton-Up")
    else
      factionHeader:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up")
    end

    factionHeader.index = factionIndex
    factionHeader.isCollapsed = isCollapsed

    factionBar:Hide()
    factionHeader:Show()
    factionCheck:Hide()
  else
    factionStandingText = GetText("FACTION_STANDING_LABEL"..standingID, gender)
    factionStanding:SetText(factionStandingText)
    factionTitle:SetText(name)

    if (atWarWith) then
      if factionAtWarIndicator then
        factionAtWarIndicator:Show()
      end
    else
      if factionAtWarIndicator then
        factionAtWarIndicator:Hide()
      end
    end

    barMax = barMax - barMin
    barValue = barValue - barMin
    barMin = 0

    if (standingID < 8) then
      toExalted = REP.ToExalted[standingID] + barMax - barValue
    end

    factionBar.index = factionIndex
    factionBar.standingText = factionStandingText
    factionBar.tooltip  = HIGHLIGHT_FONT_COLOR_CODE.." "..barValue.." / "..barMax..FONT_COLOR_CODE_CLOSE
    factionBar:SetMinMaxValues(0, barMax)
    factionBar:SetValue(barValue)
    color = REP.FACTION_BAR_COLORS[standingID]
    factionBar:SetStatusBarColor(color.r, color.g, color.b)
    factionBar:SetID(factionIndex)
    factionBar:Show()
    factionHeader:Hide()

    if (REP_Data.Global.ShowMissing) then
      if (barMax - barValue ~= 0) then
        factionStanding:SetText(factionStandingText .. " ("..barMax - barValue..")")
        factionBar.standingText = factionStandingText .. " ("..barMax - barValue..")"
        factionBar.tooltip = nil
      end
    end

    if (hasRep) or (not isHeader) then
      factionBar.hasRep = true
    else
      factionBar.hasRep = false
    end

    if (isWatched) then
      factionCheck:Show()
      factionTitle:SetWidth(100)
      factionCheck:SetPoint("LEFT", factionTitle, "LEFT", factionTitle:GetStringWidth(), 0)
    else
      factionCheck:Hide()
      factionTitle:SetWidth(110)
    end

    if (factionIndex == REP.Orig_GetSelectedFaction()) then
      if (REP.Orig_ReputationDetailFrame and REP.Orig_ReputationDetailFrame:IsVisible()) then
        REP_ReputationDetailFrame_IsShown(1, 2)

        REP:FillReputationDetailFrameWithData()

        _G["ReputationBar"..i.."Highlight1"]:Show()
        _G["ReputationBar"..i.."Highlight2"]:Show()
      end
    else
      _G["ReputationBar"..i.."Highlight1"]:Hide()
      _G["ReputationBar"..i.."Highlight2"]:Hide()
    end
  end
end
