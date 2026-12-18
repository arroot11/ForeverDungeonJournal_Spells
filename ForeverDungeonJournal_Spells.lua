local _, addon = ...
addon = addon or {}

local LOOT_LIST_TOP_WITH_TABS = -124
local LOOT_LIST_TOP_WITH_NOTICE_AND_TABS = -146
local TABS_LEFT = 86
local TABS_TOP = -98
local NOTICE_ROW_HEIGHT = 22
local ROW_GAP = 7

local journalFrame
local lootScroll
local lootContent
local spellContent
local emptyLabel
local itemsTab
local spellsTab
local compactButton
local nativeLootCompactButton
local nativeLootCompactWasShown
local spellRows = {}
local activeTab = "items"
local integrationReady = false
local lastObservedSelectionKey
local watcherElapsed = 0
local reservedScrollY
local originalScrollY
local tabsTop
local gamePadCatcher
local spellAddonDB = _G.ForeverDungeonJournal_SpellsDB
if type(spellAddonDB) ~= "table" then
    spellAddonDB = {}
    _G.ForeverDungeonJournal_SpellsDB = spellAddonDB
end
if type(spellAddonDB.compactPages) ~= "table" then
    spellAddonDB.compactPages = {}
end

local DEFAULT_ROW_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 8,
    edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

local function GetSelectedBoss()
    local namespace = _G.ForeverDungeonJournal_NS
    if not namespace or type(namespace.GetSelectedDungeon) ~= "function" then
        return nil
    end

    local dungeonName, bossIndex = namespace.GetSelectedDungeon()
    local dungeon = namespace.DB and namespace.DB[dungeonName]
    local boss = dungeon and dungeon.bosses and dungeon.bosses[bossIndex]
    return namespace, dungeonName, boss, dungeon
end

local function IsBossPageView()
    if not journalFrame or journalFrame.currentView == "home" then
        return false
    end
    if journalFrame.homePanel and journalFrame.homePanel:IsVisible() then
        return false
    end
    if journalFrame.dungeonMapPanel and journalFrame.dungeonMapPanel:IsVisible() then
        return false
    end
    if journalFrame.questListScroll and journalFrame.questListScroll:IsVisible() then
        return false
    end
    return true
end

local function GetSpellCompactKey()
    local _, dungeonName, boss = GetSelectedBoss()
    if not dungeonName or not boss then
        return nil
    end
    return tostring(dungeonName) .. "\001" .. tostring(boss.name or "")
end

local function IsSpellCompact()
    local key = GetSpellCompactKey()
    return key ~= nil and spellAddonDB.compactPages[key] == true
end

local function CurrentSelectionKey()
    local _, dungeonName, boss, dungeon = GetSelectedBoss()
    return tostring(dungeonName or "")
        .. "\31" .. tostring(boss and boss.name or "")
        .. "\31" .. tostring(dungeon and dungeon.lootFilterPage and "loot-filter" or "")
        .. "\31" .. tostring(dungeon and dungeon.recipeSearch and "recipe-search" or "")
        .. "\31" .. tostring(boss and boss.trash and "trash-row" or "")
        .. "\31" .. tostring(boss and boss.recipeTab and "recipe-row" or "")
        .. "\31" .. tostring(IsBossPageView() and "bosses-view" or "other-view")
end

local function SetRowBackdrop(row)
    row:SetBackdrop(DEFAULT_ROW_BACKDROP)
    row:SetBackdropColor(0.25, 0.16, 0.07, 0.93)
    row:SetBackdropBorderColor(0.46, 0.30, 0.12, 1)
end

local function CopyTable(value)
    if type(value) ~= "table" then
        return value
    end

    local copy = {}
    for key, nestedValue in pairs(value) do
        copy[key] = CopyTable(nestedValue)
    end
    return copy
end

local function ApplyRowStyle(row, style)
    if not style then
        return
    end

    if style.backdrop then
        row:SetBackdrop(CopyTable(style.backdrop))
    end
    if style.backgroundColor then
        row:SetBackdropColor(
            style.backgroundColor[1],
            style.backgroundColor[2],
            style.backgroundColor[3],
            style.backgroundColor[4]
        )
    end
    if style.borderColor then
        row:SetBackdropBorderColor(
            style.borderColor[1],
            style.borderColor[2],
            style.borderColor[3],
            style.borderColor[4]
        )
    end
end

local function GetJournalRowStyle()
    local namespace, dungeonName = GetSelectedBoss()
    local themes = namespace and namespace.THEMES
    local theme = themes and dungeonName and themes[dungeonName]
    theme = theme or (themes and themes["Hall of Thanes"])
    if not theme then
        return nil
    end

    return {
        backdrop = CopyTable(DEFAULT_ROW_BACKDROP),
        backgroundColor = CopyTable(theme.lootRow or { 0.17, 0.11, 0.06, 0.94 }),
        borderColor = CopyTable(theme.border or { 0.52, 0.36, 0.16, 1 }),
    }
end

local function ApplyJournalRowTheme()
    local style = GetJournalRowStyle()
    if not style then
        for _, row in ipairs(spellRows) do
            SetRowBackdrop(row)
        end
        return
    end

    for _, row in ipairs(spellRows) do
        ApplyRowStyle(row, style)
    end
    return style
end

local function GetTabsTop()
    local notice = journalFrame and journalFrame.stockadeLootTBD
    return notice and notice:IsShown() and (TABS_TOP - NOTICE_ROW_HEIGHT) or TABS_TOP
end

local function PositionCompactButton()
    if not compactButton or not lootScroll then
        return false
    end

    local parent = lootScroll:GetParent()
    if not parent then
        return false
    end

    compactButton:ClearAllPoints()
    compactButton:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -30, GetTabsTop())
    return true
end

local function ScrollSpellRowIntoView(row)
    if not (row and lootScroll) then
        return
    end

    local top, bottom = row:GetTop(), row:GetBottom()
    local scrollTop, scrollBottom = lootScroll:GetTop(), lootScroll:GetBottom()
    if not (top and bottom and scrollTop and scrollBottom) then
        return
    end

    local current = lootScroll:GetVerticalScroll() or 0
    local maximum = lootScroll:GetVerticalScrollRange() or 0
    local delta = 0
    if top > scrollTop then
        delta = -(top - scrollTop) - 6
    elseif bottom < scrollBottom then
        delta = (scrollBottom - bottom) + 6
    end

    if delta ~= 0 then
        lootScroll:SetVerticalScroll(math.max(0, math.min(maximum, current + delta)))
    end
end

local function UpdateCompactButton(detailedHeight, rowTheme)
    if not compactButton then
        return
    end

    local viewportHeight = lootScroll and (lootScroll:GetHeight() or 0) or 0
    local shouldShow = activeTab == "spells" and detailedHeight > viewportHeight + 4
    compactButton:SetShown(shouldShow)
    if not shouldShow then
        return
    end

    PositionCompactButton()
    compactButton.text:SetText(IsSpellCompact() and "Detailed" or "Compact")
    if compactButton.text.SetWidth then
        compactButton.text:SetWidth(math.max(70, compactButton.text:GetStringWidth() or 70))
    end
    if rowTheme then
        ApplyRowStyle(compactButton, rowTheme)
    else
        SetRowBackdrop(compactButton)
    end
end

local function CreateSpellRow()
    local row = CreateFrame("Button", nil, spellContent, "BackdropTemplate")
    row:SetHeight(60)
    row:RegisterForClicks("LeftButtonUp")
    SetRowBackdrop(row)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(38, 38)
    row.icon:SetPoint("LEFT", row, "LEFT", 10, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")

    row.name = row:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontNormal")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, -4)
    row.name:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.name:SetTextColor(0.08, 0.67, 1.00)

    row.summary = row:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontHighlightSmall")
    row.summary:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
    row.summary:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.summary:SetJustifyH("LEFT")
    row.summary:SetJustifyV("TOP")
    row.summary:SetWordWrap(true)
    row.summary:SetTextColor(0.78, 0.69, 0.53)

    row:SetScript("OnEnter", function(self)
        if self.spellID and GameTooltip and GameTooltip.SetHyperlink then
            GameTooltip:SetOwner(self, "ANCHOR_NONE")
            local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, "spell:" .. tostring(self.spellID))
            if not ok then
                GameTooltip:Hide()
                return
            end
            if GameTooltip.SetClampedToScreen then
                GameTooltip:SetClampedToScreen(true)
            end
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint("BOTTOMLEFT", self.icon or self, "TOPRIGHT", 4, 4)
        end
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    -- The journal's gamepad navigator scans direct children of its main frame.
    -- This invisible target follows the row while keeping the row inside its scroll child.
    row.controllerTarget = CreateFrame("Button", nil, journalFrame)
    row.controllerTarget:SetSize(10, 10)
    row.controllerTarget:SetFrameStrata(journalFrame:GetFrameStrata())
    row.controllerTarget:SetFrameLevel((journalFrame:GetFrameLevel() or 1) + 5)
    row.controllerTarget:EnableMouse(false)
    row.controllerTarget:Hide()
    row.controllerTarget:SetScript("OnEnter", function(self)
        local targetRow = self.spellRow
        if not targetRow then
            return
        end
        ScrollSpellRowIntoView(targetRow)
        local onEnter = targetRow:GetScript("OnEnter")
        if onEnter then
            pcall(onEnter, targetRow)
        end
    end)
    row.controllerTarget:SetScript("OnLeave", function(self)
        local targetRow = self.spellRow
        local onLeave = targetRow and targetRow:GetScript("OnLeave")
        if onLeave then
            pcall(onLeave, targetRow)
        end
    end)
    row.controllerTarget.spellRow = row

    return row
end

local function GetSpellRow(index)
    if not spellRows[index] then
        spellRows[index] = CreateSpellRow()
    end
    return spellRows[index]
end

local function HideUnusedRows(firstUnused)
    for index = firstUnused, #spellRows do
        spellRows[index]:Hide()
        if spellRows[index].controllerTarget then
            spellRows[index].controllerTarget:Hide()
        end
    end
end

local function RefreshSpellRows()
    if not spellContent or not lootScroll then
        return
    end

    local contentWidth = math.max(180, (lootScroll:GetWidth() or 0) - 28)
    spellContent:SetWidth(contentWidth)
    lootScroll:SetVerticalScroll(0)

    local _, dungeonName, boss = GetSelectedBoss()
    local rowTheme = ApplyJournalRowTheme()
    local bossData = boss and addon.Bosses
        and addon.Bosses[dungeonName]
        and addon.Bosses[dungeonName][boss.name]
    local abilities = bossData and bossData.spells

    if type(abilities) ~= "table" or #abilities == 0 then
        spellContent:SetHeight(72)
        emptyLabel:SetText(boss and "No spell information is available for this boss yet." or "No boss is selected.")
        emptyLabel:SetWidth(math.max(150, contentWidth - 16))
        emptyLabel:Show()
        UpdateCompactButton(0, rowTheme)
        HideUnusedRows(1)
        return
    end

    emptyLabel:Hide()
    local compact = IsSpellCompact()
    local yOffset = 0
    local detailedYOffset = 0

    for index, ability in ipairs(abilities) do
        local row = GetSpellRow(index)
        ApplyRowStyle(row, rowTheme)
        local spellID = tonumber(ability.id or ability.spellID)
        local clientName, _, clientIcon
        if spellID and type(GetSpellInfo) == "function" then
            clientName, _, clientIcon = GetSpellInfo(spellID)
        end

        row.spellID = spellID
        row.icon:SetTexture(clientIcon or ability.iconFileDataID or ability.icon or "Interface\\Icons\\INV_Misc_Book_09")
        row.icon:SetSize(compact and 22 or 38, compact and 22 or 38)
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", row, "LEFT", compact and 5 or 10, 0)
        row.name:SetText(ability.name or clientName or (spellID and ("Spell " .. spellID)) or "Unknown spell")
        row.name:SetFontObject(compact and "ForeverDJ_GameFontNormalSmall" or "ForeverDJ_GameFontNormal")
        row.name:ClearAllPoints()
        if compact then
            row.name:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
        else
            row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, -4)
        end

        local details = {}
        if ability.phase and ability.phase ~= "" then
            details[#details + 1] = ability.phase
        end
        if ability.role and ability.role ~= "" then
            details[#details + 1] = ability.role
        end
        local summary = ability.summary or ability.description or ability.note or ""
        if summary ~= "" then
            details[#details + 1] = summary
        end
        row.summary:SetText(table.concat(details, "  |  "))
        row.summary:SetWidth(math.max(100, contentWidth - 66))
        local summaryHeight = row.summary:GetStringHeight() or 20
        local detailedRowHeight = math.max(60, summaryHeight + 36)
        local rowHeight = compact and 28 or detailedRowHeight
        row.summary:SetShown(not compact and #details > 0)
        row:SetSize(contentWidth, rowHeight)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", spellContent, "TOPLEFT", 0, -yOffset)
        row:Show()
        local controllerTarget = row.controllerTarget
        if controllerTarget then
            controllerTarget:ClearAllPoints()
            controllerTarget:SetPoint("TOPLEFT", row, "TOPLEFT")
            controllerTarget:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT")
            controllerTarget:SetShown(activeTab == "spells")
        end

        yOffset = yOffset + rowHeight + (compact and 3 or ROW_GAP)
        detailedYOffset = detailedYOffset + detailedRowHeight + ROW_GAP
    end

    spellContent:SetHeight(math.max(1, yOffset - (compact and 3 or ROW_GAP)))
    UpdateCompactButton(math.max(1, detailedYOffset - ROW_GAP), rowTheme)
    HideUnusedRows(#abilities + 1)
end

local function ReserveTabRow(reserve, titleShown)
    local point, relativeTo, relativePoint, x, y
    for index = 1, lootScroll:GetNumPoints() do
        point, relativeTo, relativePoint, x, y = lootScroll:GetPoint(index)
        if point == "TOPLEFT" then
            break
        end
    end
    if point ~= "TOPLEFT" or type(y) ~= "number" then
        return
    end

    if reserve then
        -- Match the journal's item-count layout even if the scroll was already moved.
        local notice = journalFrame.stockadeLootTBD
        local targetY = notice and notice:IsShown()
            and LOOT_LIST_TOP_WITH_NOTICE_AND_TABS or LOOT_LIST_TOP_WITH_TABS
        if y ~= targetY then
            if y ~= reservedScrollY then
                originalScrollY = y
            end
            reservedScrollY = targetY
            lootScroll:SetPoint(point, relativeTo or lootScroll:GetParent(), relativePoint or point, x, targetY)
        end
    elseif not reserve then
        if not titleShown and originalScrollY and y == reservedScrollY then
            lootScroll:SetPoint(point, relativeTo or lootScroll:GetParent(), relativePoint or point, x, originalScrollY)
        end
        reservedScrollY = nil
        originalScrollY = nil
    end
end

local function PositionTabs()
    if not lootScroll or not itemsTab or not spellsTab then
        return
    end

    local lootTitle = journalFrame and journalFrame.lootTitle
    local besideTitle = lootTitle ~= nil and lootTitle:IsShown()
    ReserveTabRow(not besideTitle, besideTitle)
    local top = GetTabsTop()
    if tabsTop == top then
        return
    end
    tabsTop = top

    itemsTab:ClearAllPoints()
    itemsTab:SetPoint("TOPLEFT", lootScroll:GetParent(), "TOPLEFT", TABS_LEFT, top)
    spellsTab:ClearAllPoints()
    spellsTab:SetPoint("LEFT", itemsTab, "RIGHT", 5, 0)
end

local function IsSpecialBossPage(boss)
    if not boss then
        return false
    end

    if boss.trash or boss.recipeTab then
        return true
    end

    local name = type(boss.name) == "string" and string.lower(boss.name) or ""
    return name == "trash drops" or name == "recipes & patterns"
end

local function IsSpecialJournalPage(dungeon, boss)
    if dungeon and (dungeon.lootFilterPage or dungeon.recipeSearch) then
        return true
    end

    return IsSpecialBossPage(boss)
end

local function UpdateTabVisibility()
    if not itemsTab or not spellsTab then
        return false
    end

    local _, _, boss, dungeon = GetSelectedBoss()
    local shouldShow = IsBossPageView() and boss ~= nil and not IsSpecialJournalPage(dungeon, boss)
    lastObservedSelectionKey = CurrentSelectionKey()

    if not shouldShow then
        activeTab = "items"
        itemsTab:Hide()
        spellsTab:Hide()
        if compactButton then compactButton:Hide() end
        local lootTitle = journalFrame.lootTitle
        local titleShown = IsBossPageView() and lootTitle and lootTitle:IsShown()
        ReserveTabRow(false, titleShown)
        return false
    end

    PositionTabs()
    itemsTab:Show()
    spellsTab:Show()
    return true
end

local function HideNativeLootCompactButton()
    local button = journalFrame and journalFrame.lootCompactButton
    if not button then
        return
    end

    if nativeLootCompactButton ~= button then
        if nativeLootCompactButton then
            if nativeLootCompactWasShown then
                nativeLootCompactButton:Show()
            else
                nativeLootCompactButton:Hide()
            end
        end
        nativeLootCompactButton = button
        nativeLootCompactWasShown = button:IsShown()
    end

    button:Hide()
end

local function RestoreNativeLootCompactButton()
    if not nativeLootCompactButton then
        return
    end

    if nativeLootCompactButton == (journalFrame and journalFrame.lootCompactButton) then
        nativeLootCompactButton:SetShown(nativeLootCompactWasShown == true)
    end
    nativeLootCompactButton = nil
    nativeLootCompactWasShown = nil
end

local function ApplyActiveTab()
    if not lootScroll or not lootContent or not spellContent then
        return
    end

    if itemsTab and spellsTab then
        itemsTab:SetEnabled(activeTab ~= "items")
        spellsTab:SetEnabled(activeTab ~= "spells")
    end

    if activeTab == "spells" then
        HideNativeLootCompactButton()
        lootContent:Hide()
        spellContent:Show()
        lootScroll:SetScrollChild(spellContent)
        RefreshSpellRows()
    else
        RestoreNativeLootCompactButton()
        if compactButton then compactButton:Hide() end
        spellContent:Hide()
        for _, row in ipairs(spellRows) do
            if row.controllerTarget then
                row.controllerTarget:Hide()
            end
        end
        lootContent:Show()
        lootScroll:SetScrollChild(lootContent)
        lootScroll:SetVerticalScroll(0)
    end
end

local function SelectTab(tab)
    activeTab = tab == "spells" and "spells" or "items"
    ApplyActiveTab()

    -- The journal's gamepad navigator exposes this callback for moving its
    -- focus cursor to a control. Keep focus on a visible row after swapping
    -- scroll children so LT/RT and the A button continue working.
    local target
    if activeTab == "spells" then
        for _, row in ipairs(spellRows) do
            if row.controllerTarget and row.controllerTarget:IsShown() then
                target = row.controllerTarget
                break
            end
        end
    elseif lootContent and lootContent.GetChildren then
        for _, child in ipairs({ lootContent:GetChildren() }) do
            if child.item and child.IsVisible and child:IsVisible()
                and child.IsEnabled and child:IsEnabled() ~= false
            then
                target = child
                break
            end
        end
    end

    if not target then
        target = activeTab == "spells" and itemsTab or spellsTab
    end
    if target and journalFrame and type(journalFrame.SmartNavigationOnSelect) == "function" then
        pcall(journalFrame.SmartNavigationOnSelect, journalFrame, target)
    end
end

local function ToggleSpellTabFromGamePad()
    if not (IsBossPageView() and itemsTab and itemsTab:IsShown() and spellsTab and spellsTab:IsShown()) then
        return false
    end
    SelectTab(activeTab == "items" and "spells" or "items")
    return true
end

local function InstallGamePadToggle()
    if gamePadCatcher or not journalFrame or not journalFrame.GetChildren then
        return gamePadCatcher ~= nil
    end

    for _, child in ipairs({ journalFrame:GetChildren() }) do
        if child.GetScript and child.HookScript
            and child:GetScript("OnGamePadButtonDown")
            and child:GetScript("OnKeyDown")
            and child:GetScript("OnUpdate")
        then
            child:HookScript("OnGamePadButtonDown", function(_, button)
                if button == "PAD3" then
                    ToggleSpellTabFromGamePad()
                end
            end)
            child:HookScript("OnKeyDown", function(self, key)
                local namespace = _G.ForeverDungeonJournal_NS
                if key == "X" and namespace and namespace.fakePad then
                    if self.SetPropagateKeyboardInput then
                        pcall(self.SetPropagateKeyboardInput, self, false)
                    end
                    ToggleSpellTabFromGamePad()
                end
            end)
            gamePadCatcher = child
            return true
        end
    end

    return false
end

local function OnLootRefreshed()
    if activeTab == "spells" and nativeLootCompactButton
        and nativeLootCompactButton == (journalFrame and journalFrame.lootCompactButton)
    then
        nativeLootCompactWasShown = nativeLootCompactButton:IsShown()
    end
    UpdateTabVisibility()
    ApplyActiveTab()
end

local function OnModeChanged(mode)
    if mode == "quests" then
        activeTab = "items"
    end
    UpdateTabVisibility()
    ApplyActiveTab()
end

local function ResetForDungeonChange()
    activeTab = "items"
    UpdateTabVisibility()
    ApplyActiveTab()
end

local function OnBossSelected()
    UpdateTabVisibility()
    ApplyActiveTab()
    -- After A selects an NPC, put the controller cursor on the available
    -- Spells button so the user can open the spell list with the next A press.
    if spellsTab and spellsTab:IsShown() and journalFrame
        and type(journalFrame.SmartNavigationOnSelect) == "function"
    then
        pcall(journalFrame.SmartNavigationOnSelect, journalFrame, spellsTab)
    end
end

local function OnHomePageShown()
    activeTab = "items"
    UpdateTabVisibility()
    ApplyActiveTab()
end

local function CreateIntegration()
    journalFrame = _G.ForeverDungeonJournalFrame
    lootScroll = journalFrame and journalFrame.lootScroll
    lootContent = journalFrame and journalFrame.lootContent
    if not lootScroll or not lootContent then
        return false
    end

    local rightPanel = lootScroll:GetParent()

    spellContent = CreateFrame("Frame", nil, lootScroll)
    spellContent:SetSize(math.max(180, (lootScroll:GetWidth() or 0) - 28), 1)
    spellContent:Hide()

    emptyLabel = spellContent:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontHighlight")
    emptyLabel:SetPoint("TOPLEFT", spellContent, "TOPLEFT", 8, -10)
    emptyLabel:SetJustifyH("LEFT")
    emptyLabel:SetJustifyV("TOP")
    emptyLabel:SetWordWrap(true)
    emptyLabel:SetText("No spell information is available for this boss yet.")

    -- Keep companion controls as main-frame children so FDJ's gamepad focus
    -- scanner includes them without adding hooks to the original addon.
    itemsTab = CreateFrame("Button", nil, journalFrame, "UIPanelButtonTemplate")
    itemsTab:SetSize(72, 22)
    itemsTab:SetFrameStrata(rightPanel:GetFrameStrata())
    itemsTab:SetFrameLevel((rightPanel:GetFrameLevel() or 1) + 5)
    itemsTab:SetText("Items")
    itemsTab:SetScript("OnClick", function()
        SelectTab("items")
    end)

    spellsTab = CreateFrame("Button", nil, journalFrame, "UIPanelButtonTemplate")
    spellsTab:SetSize(72, 22)
    spellsTab:SetFrameStrata(rightPanel:GetFrameStrata())
    spellsTab:SetFrameLevel((rightPanel:GetFrameLevel() or 1) + 5)
    spellsTab:SetText("Spells")
    spellsTab:SetScript("OnClick", function()
        SelectTab("spells")
    end)

    compactButton = CreateFrame("Button", nil, journalFrame, "BackdropTemplate")
    compactButton:SetSize(104, 20)
    compactButton:SetFrameStrata(rightPanel:GetFrameStrata())
    compactButton:SetFrameLevel((rightPanel:GetFrameLevel() or 1) + 5)
    PositionCompactButton()
    SetRowBackdrop(compactButton)
    compactButton.text = compactButton:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontNormalSmall")
    compactButton.text:SetPoint("CENTER")
    compactButton:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    compactButton:SetScript("OnClick", function()
        local key = GetSpellCompactKey()
        if not key then
            return
        end
        if spellAddonDB.compactPages[key] then
            spellAddonDB.compactPages[key] = nil
        else
            spellAddonDB.compactPages[key] = true
        end
        RefreshSpellRows()
    end)
    compactButton:Hide()

    UpdateTabVisibility()
    ApplyActiveTab()

    if lootScroll.HookScript then
        lootScroll:HookScript("OnSizeChanged", function()
            if activeTab == "spells" then
                RefreshSpellRows()
            end
        end)
    end

    return true
end

local function InstallHooks()
    if type(hooksecurefunc) ~= "function" then
        return
    end

    if type(_G.RefreshLoot) == "function" and not addon.refreshLootHooked then
        hooksecurefunc("RefreshLoot", OnLootRefreshed)
        addon.refreshLootHooked = true
    end
    if type(_G.SetMode) == "function" and not addon.setModeHooked then
        hooksecurefunc("SetMode", OnModeChanged)
        addon.setModeHooked = true
    end
    if type(_G.SelectDungeon) == "function" and not addon.selectDungeonHooked then
        hooksecurefunc("SelectDungeon", ResetForDungeonChange)
        addon.selectDungeonHooked = true
    end
    if type(_G.SelectBoss) == "function" and not addon.selectBossHooked then
        hooksecurefunc("SelectBoss", OnBossSelected)
        addon.selectBossHooked = true
    end
    if type(_G.ShowHomePage) == "function" and not addon.showHomePageHooked then
        hooksecurefunc("ShowHomePage", OnHomePageShown)
        addon.showHomePageHooked = true
    end
end

local function Initialize()
    if integrationReady then
        return
    end
    if not CreateIntegration() then
        return
    end

    integrationReady = true
    InstallHooks()
    InstallGamePadToggle()
end

local selectionWatcher = CreateFrame("Frame")
selectionWatcher:SetScript("OnUpdate", function(_, elapsed)
    if not journalFrame or not journalFrame:IsShown() then
        watcherElapsed = 0
        lastObservedSelectionKey = nil
        return
    end

    watcherElapsed = watcherElapsed + elapsed
    if watcherElapsed < 0.15 then
        return
    end
    watcherElapsed = 0
    InstallGamePadToggle()

    local key = CurrentSelectionKey()
    if key ~= lastObservedSelectionKey then
        lastObservedSelectionKey = key
        UpdateTabVisibility()
        ApplyActiveTab()
    elseif itemsTab and itemsTab:IsShown() then
        PositionTabs()
        if compactButton and compactButton:IsShown() then
            PositionCompactButton()
        end
    end
end)

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function(_, event, loadedAddon)
    if event == "PLAYER_LOGIN"
        or loadedAddon == "ForeverDungeonJournal"
        or loadedAddon == addonName
    then
        Initialize()
    end
end)
