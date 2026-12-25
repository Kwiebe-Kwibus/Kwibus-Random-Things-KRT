-- =============================================================================
-- Kwibus Isiibus Equipped (ISI)
-- =============================================================================
-- Lightweight on-screen display of currently equipped gear sets, armor weights,
-- armor traits, and jewelry traits, with alerts for missing items or invalid skills.
-- =============================================================================

KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

-- =========================================================
-- SavedVariables Defaults & Module Definition
-- =========================================================

local DEFAULTS = { isi = {
    enabled = true,
    offsetX = 300,
    offsetY = 300,
    uiScale = 1.0,
    enableReposition = false,
    showArmorWeights = true,
    showArmorTraits = true,
    colorCodedTraits = true,
    hasForcedTraitColoringOnce = false,
    showJewelryTraits = true,
    colorCodedJewelryTraits = true,
    hasForcedJewelryTraitColoringOnce = false,
    showAbilityWarning = true,
    showMissingGearWarning = true,
    showLocationTags = true,
    columnSpacing = 45,
    tagSpacing = 40,
    nameSpacing = 180,
    showInMenus = true,
    hideInCombat = false,
    bgOpacity = 25,
    colorMonster = { 1, 1, 1 },
    colorMythic = { 1, 1, 1 },
    colorRegular = { 1, 1, 1 },
} }

KRT.ISI = KRT.DefineModule({
    id = "isi",
    defaults = DEFAULTS.isi,
    frame = nil,
    ui = nil,
    bg = nil,
    fragment = nil,
    wWarning = nil,
    wLight = nil,
    wMedium = nil,
    wHeavy = nil,
    wTraitsShort = nil,
    wJewelryTraits = nil,
    labels = {},
})

local function SV()
    return KRT.ISI:SV()
end

-- =========================================================
-- Color, Font & Layout Constants
-- =========================================================

local CP_BLUE = { 0.36, 0.64, 1.00, 1 }
local CP_GREEN = { 0.36, 1.00, 0.36, 1 }
local CP_RED = { 1.00, 0.36, 0.36, 1 }

local ROW_FONT = "ZoFontGame"
local HEADER_FONT = "ZoFontGame"
local ROW_H = 21
local STAT_COLOR = { 0.925, 0.925, 1.000, 1 }
local GREEN = { 0.36, 1.00, 0.36, 1 }
local RED = { 1.00, 0.36, 0.36, 1 }
local DEFAULT_WHITE = { 1, 1, 1 }

local MENU_SCENES = {
    "inventory",
    "bank",
    "guildBank",
    "houseBank",
    "store",
    "tradinghouse",
    "craftingResults",
}

-- =========================================================
-- Single-Pass ESO Equipment Snapshot Reader (Zero-Alloc)
-- =========================================================

local _setInfoCache = {}

local _snapshot = {
    armor = {
        { hasItem = false, armorType = nil, traitType = nil, setId = nil, setName = nil, setMax = nil, isHead = true,  isShoulder = false, slotLabel = "Head" },
        { hasItem = false, armorType = nil, traitType = nil, setId = nil, setName = nil, setMax = nil, isHead = false, isShoulder = true,  slotLabel = "Shoulders" },
        { hasItem = false, armorType = nil, traitType = nil, setId = nil, setName = nil, setMax = nil, isHead = false, isShoulder = false, slotLabel = "Chest" },
        { hasItem = false, armorType = nil, traitType = nil, setId = nil, setName = nil, setMax = nil, isHead = false, isShoulder = false, slotLabel = "Hands" },
        { hasItem = false, armorType = nil, traitType = nil, setId = nil, setName = nil, setMax = nil, isHead = false, isShoulder = false, slotLabel = "Belt" },
        { hasItem = false, armorType = nil, traitType = nil, setId = nil, setName = nil, setMax = nil, isHead = false, isShoulder = false, slotLabel = "Legs" },
        { hasItem = false, armorType = nil, traitType = nil, setId = nil, setName = nil, setMax = nil, isHead = false, isShoulder = false, slotLabel = "Feet" },
    },
    jewelry = {
        { hasItem = false, traitType = nil, setId = nil, setName = nil, setMax = nil, slotLabel = "Neck" },
        { hasItem = false, traitType = nil, setId = nil, setName = nil, setMax = nil, slotLabel = "Ring 1" },
        { hasItem = false, traitType = nil, setId = nil, setName = nil, setMax = nil, slotLabel = "Ring 2" },
    },
    weapons = {
        frontMain = { hasItem = false, isTwoHanded = false, setId = nil, setName = nil, setMax = nil },
        frontOff  = { hasItem = false, isTwoHanded = false, setId = nil, setName = nil, setMax = nil },
        backMain  = { hasItem = false, isTwoHanded = false, setId = nil, setName = nil, setMax = nil },
        backOff   = { hasItem = false, isTwoHanded = false, setId = nil, setName = nil, setMax = nil },
    },
    invalidFrontAbility = false,
    invalidBackAbility = false,
}

local _analyzeOpts = {}
local _report = {}

local _armorSlotIds = {
    EQUIP_SLOT_HEAD,
    EQUIP_SLOT_SHOULDERS,
    EQUIP_SLOT_CHEST,
    EQUIP_SLOT_HAND,
    EQUIP_SLOT_WAIST,
    EQUIP_SLOT_LEGS,
    EQUIP_SLOT_FEET,
}

local _jewelrySlotIds = {
    EQUIP_SLOT_NECK,
    EQUIP_SLOT_RING1,
    EQUIP_SLOT_RING2,
}

local _twoHandedWeaponTypes = {
    [WEAPONTYPE_TWO_HANDED_AXE] = true,
    [WEAPONTYPE_TWO_HANDED_HAMMER] = true,
    [WEAPONTYPE_TWO_HANDED_SWORD] = true,
    [WEAPONTYPE_BOW] = true,
    [WEAPONTYPE_FIRE_STAFF] = true,
    [WEAPONTYPE_FROST_STAFF] = true,
    [WEAPONTYPE_LIGHTNING_STAFF] = true,
    [WEAPONTYPE_HEALING_STAFF] = true,
}

local _slotLabelsLang = nil

local function FormatEquipSlotLabel(slotId)
    return KRT.ISI_Analyzer.FormatLocalizedString(GetString("SI_EQUIPSLOT", slotId))
end

local function EnsureSlotLabels()
    local lang = GetCVar("language.2")
    if _slotLabelsLang == lang then return end
    _slotLabelsLang = lang

    local armor = _snapshot.armor
    for i = 1, 7 do
        armor[i].slotLabel = FormatEquipSlotLabel(_armorSlotIds[i])
    end

    local jewelry = _snapshot.jewelry
    for i = 1, 3 do
        jewelry[i].slotLabel = FormatEquipSlotLabel(_jewelrySlotIds[i])
    end
end

local function IsTwoHanded(itemLink)
    if itemLink == "" then return false end
    return _twoHandedWeaponTypes[GetItemLinkWeaponType(itemLink)] == true
end

local function ResolveSetInfo(link)
    if link == "" then
        return nil, nil, nil
    end
    local hasSet, setName, _, _, maxPieces, setId = GetItemLinkSetInfo(link, false)
    if not hasSet or not setId or setId == 0 then
        return nil, nil, nil
    end

    local info = _setInfoCache[setId]
    if not info then
        info = {
            name = setName or "",
            max = maxPieces or 0,
        }
        _setInfoCache[setId] = info
    end
    return setId, info.name, info.max
end

local function ReadWeaponSlot(entry, slotId)
    local link = GetItemLink(BAG_WORN, slotId)
    if link ~= "" then
        entry.hasItem = true
        entry.isTwoHanded = IsTwoHanded(link)
        entry.setId, entry.setName, entry.setMax = ResolveSetInfo(link)
    else
        entry.hasItem = false
        entry.isTwoHanded = false
        entry.setId = nil
        entry.setName = nil
        entry.setMax = nil
    end
end

local function HasInvalidAbilityOnBar(hotbarCategory)
    local hbManager = ACTION_BAR_ASSIGNMENT_MANAGER:GetHotbar(hotbarCategory)
    if not hbManager then return false end

    local firstNormal = ACTION_BAR_FIRST_NORMAL_SLOT_INDEX
    for i = 1, 6 do
        local slotData = hbManager:GetSlotData(firstNormal + i)
        local skillData = slotData and slotData:GetPlayerSkillData()
        if skillData then
            local progData = skillData:GetPointAllocatorProgressionData()
            if progData then
                local abilityId = progData:GetAbilityId()
                if abilityId and not CanAbilityBeUsedFromHotbar(abilityId, hotbarCategory) then
                    return true
                end
            end
        end
    end
    return false
end

function KRT.ISI:ReadEquipmentSnapshot(sv)
    EnsureSlotLabels()

    local armor = _snapshot.armor
    for i = 1, 7 do
        local entry = armor[i]
        local slotId = _armorSlotIds[i]
        local hasItem = HasItemInSlot(BAG_WORN, slotId)
        entry.hasItem = hasItem
        if hasItem then
            local at = GetItemArmorType(BAG_WORN, slotId)
            if at == ARMORTYPE_LIGHT then
                entry.armorType = "light"
            elseif at == ARMORTYPE_MEDIUM then
                entry.armorType = "medium"
            elseif at == ARMORTYPE_HEAVY then
                entry.armorType = "heavy"
            else
                entry.armorType = nil
            end

            entry.traitType = GetItemTrait(BAG_WORN, slotId)
            entry.setId, entry.setName, entry.setMax = ResolveSetInfo(GetItemLink(BAG_WORN, slotId))
        else
            entry.armorType = nil
            entry.traitType = nil
            entry.setId = nil
            entry.setName = nil
            entry.setMax = nil
        end
    end

    local jewelry = _snapshot.jewelry
    for i = 1, 3 do
        local entry = jewelry[i]
        local slotId = _jewelrySlotIds[i]
        local hasItem = HasItemInSlot(BAG_WORN, slotId)
        entry.hasItem = hasItem
        if hasItem then
            entry.traitType = GetItemTrait(BAG_WORN, slotId)
            entry.setId, entry.setName, entry.setMax = ResolveSetInfo(GetItemLink(BAG_WORN, slotId))
        else
            entry.traitType = nil
            entry.setId = nil
            entry.setName = nil
            entry.setMax = nil
        end
    end

    local weapons = _snapshot.weapons
    ReadWeaponSlot(weapons.frontMain, EQUIP_SLOT_MAIN_HAND)
    ReadWeaponSlot(weapons.frontOff, EQUIP_SLOT_OFF_HAND)
    ReadWeaponSlot(weapons.backMain, EQUIP_SLOT_BACKUP_MAIN)
    ReadWeaponSlot(weapons.backOff, EQUIP_SLOT_BACKUP_OFF)

    if not sv or sv.showAbilityWarning ~= false then
        _snapshot.invalidFrontAbility = HasInvalidAbilityOnBar(HOTBAR_CATEGORY_PRIMARY)
        _snapshot.invalidBackAbility = HasInvalidAbilityOnBar(HOTBAR_CATEGORY_BACKUP)
    else
        _snapshot.invalidFrontAbility = false
        _snapshot.invalidBackAbility = false
    end

    return _snapshot
end

-- =========================================================
-- UI Creation, Anchor & Scene Fragments
-- =========================================================

function KRT.ISI:ApplyAnchor()
    if self.frame then
        self.frame:ApplyAnchor()
    end
end

function KRT.ISI:EnableDragging(enable)
    if self.frame then
        self.frame:SetRepositioning(enable == true)
    end
end

function KRT.ISI:UpdateSceneFragments()
    if not self.frame then return end
    local sv = self:SV()
    self.frame:SyncSceneFragments({
        show = sv.enabled == true,
        includeMenus = sv.showInMenus == true,
    })
end

function KRT.ISI:EnsureOverlay()
    if self.frame then return end

    local sv = self:SV()
    self.frame = KRT.CreateMovableFrame({
        name = "KwibusIsiibusUI",
        getSV = function() return self:SV() end,
        svKeys = { x = "offsetX", y = "offsetY", reposition = "enableReposition", scale = "uiScale" },
        anchorMode = "TOPLEFT",
        defaultX = 300,
        defaultY = 300,
        width = 300,
        height = 200,
        drawLayer = DL_OVERLAY,
        drawTier = DT_HIGH,
        drawLevel = 1,
        sceneFragment = {
            type = "hudFade",
            scenes = { "hud", "hudui" },
            menuScenes = MENU_SCENES,
        },
        detachFragmentOnReposition = false,
        onRepositionChanged = function() self:UpdateOverlay() end,
        enabled = sv.enabled == true,
    })

    local win = self.frame:GetControl()
    self.ui = win
    self.fragment = self.frame:GetFragment()

    local wm = WINDOW_MANAGER

    local bg = wm:CreateControl(nil, win, CT_BACKDROP)
    bg:SetAnchorFill(win)
    bg:SetCenterColor(0, 0, 0, 0.25)
    bg:SetEdgeColor(0, 0, 0, 0)
    bg:SetEdgeTexture("", 1, 1, 1)
    self.bg = bg

    local wWarning = wm:CreateControl(nil, win, CT_LABEL)
    wWarning:SetFont(ROW_FONT)
    wWarning:SetColor(1, 0, 0, 1)
    wWarning:SetHorizontalAlignment(TEXT_ALIGN_LEFT)
    wWarning:SetAnchor(TOPLEFT, win, TOPLEFT, 0, 0)
    wWarning:SetHidden(true)
    self.wWarning = wWarning

    local wLight = wm:CreateControl(nil, win, CT_LABEL)
    local wMedium = wm:CreateControl(nil, win, CT_LABEL)
    local wHeavy = wm:CreateControl(nil, win, CT_LABEL)
    local wTraitsShort = wm:CreateControl(nil, win, CT_LABEL)

    for _, lbl in ipairs({ wLight, wMedium, wHeavy, wTraitsShort }) do
        lbl:SetFont(HEADER_FONT)
        lbl:SetHorizontalAlignment(TEXT_ALIGN_LEFT)
    end

    wLight:SetAnchor(TOPLEFT, win, TOPLEFT, 0, 0)
    wMedium:SetAnchor(LEFT, wLight, RIGHT, 10, 0)
    wHeavy:SetAnchor(LEFT, wMedium, RIGHT, 10, 0)
    wTraitsShort:SetAnchor(LEFT, wHeavy, RIGHT, 20, 0)

    self.wLight = wLight
    self.wMedium = wMedium
    self.wHeavy = wHeavy
    self.wTraitsShort = wTraitsShort

    local wJewelryTraits = wm:CreateControl(nil, win, CT_LABEL)
    wJewelryTraits:SetFont(ROW_FONT)
    wJewelryTraits:SetHeight(ROW_H)
    wJewelryTraits:SetHorizontalAlignment(TEXT_ALIGN_LEFT)
    wJewelryTraits:SetHidden(true)
    self.wJewelryTraits = wJewelryTraits

    for i = 1, 7 do
        local countLabel = wm:CreateControl(nil, win, CT_LABEL)
        local tagLabel = wm:CreateControl(nil, win, CT_LABEL)
        local nameLabel = wm:CreateControl(nil, win, CT_LABEL)

        countLabel:SetFont(ROW_FONT)
        countLabel:SetHeight(ROW_H)
        countLabel:SetHorizontalAlignment(TEXT_ALIGN_LEFT)
        countLabel:SetAnchor(TOPLEFT, win, TOPLEFT, 0, 0)

        tagLabel:SetFont(ROW_FONT)
        tagLabel:SetHeight(ROW_H)
        tagLabel:SetHorizontalAlignment(TEXT_ALIGN_LEFT)
        tagLabel:SetAnchor(LEFT, countLabel, RIGHT, 0, 0)

        nameLabel:SetFont(ROW_FONT)
        nameLabel:SetHeight(ROW_H)
        nameLabel:SetHorizontalAlignment(TEXT_ALIGN_LEFT)
        nameLabel:SetAnchor(LEFT, tagLabel, RIGHT, 0, 0)
        nameLabel:SetWrapMode(TEXT_WRAP_MODE_ELLIPSIS)

        self.labels[i] = {
            count = countLabel,
            tag = tagLabel,
            name = nameLabel,
        }
    end
end

-- =========================================================
-- Overlay Presenter
-- =========================================================

function KRT.ISI:UpdateOverlay()
    local sv = self:SV()
    if not sv.enabled then
        self:UpdateSceneFragments()
        if self.frame then
            self.frame:SetHidden(true)
        end
        return
    end

    self:EnsureOverlay()

    local inCombat = IsUnitInCombat("player")
    if sv.hideInCombat and inCombat and not sv.enableReposition then
        self.frame:SetHiddenForReason("combat", true)
        return
    else
        self.frame:SetHiddenForReason("combat", false)
        if sv.enableReposition then
            self.frame:SetHidden(false)
        end
    end

    local opacity = (sv.bgOpacity ~= nil) and sv.bgOpacity or 25
    local alpha = zo_clamp(opacity / 100, 0, 1)
    self.bg:SetCenterColor(0, 0, 0, alpha)
    if sv.enableReposition then
        self.bg:SetEdgeColor(0, 1, 0, 0.8)
    else
        self.bg:SetEdgeColor(0, 0, 0, 0)
    end

    local snapshot = self:ReadEquipmentSnapshot(sv)

    _analyzeOpts.showArmorTraits = (sv.showArmorTraits ~= false)
    _analyzeOpts.colorCodedTraits = (sv.colorCodedTraits ~= false)
    _analyzeOpts.showJewelryTraits = (sv.showJewelryTraits ~= false)
    _analyzeOpts.colorCodedJewelryTraits = (sv.colorCodedJewelryTraits ~= false)
    _analyzeOpts.showLocationTags = (sv.showLocationTags ~= false)
    _analyzeOpts.showMissingGearWarning = (sv.showMissingGearWarning ~= false)
    _analyzeOpts.showAbilityWarning = (sv.showAbilityWarning ~= false)

    local report = KRT.ISI_Analyzer.AnalyzeEquipment(snapshot, _analyzeOpts, _report)
    local y = 0

    local warningCount = report.warnings and #report.warnings or 0
    if warningCount > 0 and report.warningText ~= "" then
        self.wWarning:SetText(report.warningText)
        self.wWarning:SetHidden(false)
        y = 20 * warningCount + 5
    else
        self.wWarning:SetHidden(true)
    end

    if sv.showArmorWeights then
        local weights = report.weights
        self.wLight:ClearAnchors()
        self.wLight:SetAnchor(TOPLEFT, self.ui, TOPLEFT, 0, y)
        self.wLight:SetText(tostring(weights.light))
        self.wLight:SetColor(unpack(CP_BLUE))
        self.wLight:SetHidden(false)

        self.wMedium:SetText(tostring(weights.medium))
        self.wMedium:SetColor(unpack(CP_GREEN))
        self.wMedium:SetHidden(false)

        self.wHeavy:SetText(tostring(weights.heavy))
        self.wHeavy:SetColor(unpack(CP_RED))
        self.wHeavy:SetHidden(false)

        local armorTraitsTxt = (sv.showArmorTraits ~= false) and (report.armorTraitsText or "") or ""
        if armorTraitsTxt ~= "" then
            self.wTraitsShort:SetText(armorTraitsTxt)
            self.wTraitsShort:SetColor(unpack(STAT_COLOR))
            self.wTraitsShort:SetHidden(false)
        else
            self.wTraitsShort:SetHidden(true)
        end
        y = y + 25
    else
        self.wLight:SetHidden(true)
        self.wMedium:SetHidden(true)
        self.wHeavy:SetHidden(true)
        self.wTraitsShort:SetHidden(true)
    end

    local colWidth = sv.columnSpacing or 45
    local tagWidth = (sv.showLocationTags ~= false) and (sv.tagSpacing or 40) or 0
    local nameWidth = sv.nameSpacing or 180
    local colorMonster = sv.colorMonster or DEFAULT_WHITE
    local colorMythic = sv.colorMythic or DEFAULT_WHITE
    local colorRegular = sv.colorRegular or DEFAULT_WHITE

    local sets = report.sets
    for i = 1, 7 do
        local entry = sets and sets[i] or nil
        local row = self.labels[i]
        if entry then
            row.count:ClearAnchors()
            row.count:SetAnchor(TOPLEFT, self.ui, TOPLEFT, 0, y)
            row.count:SetText(entry.countText or "0/0")
            row.count:SetColor(unpack(entry.isGreen and GREEN or RED))
            row.count:SetWidth(colWidth)
            row.count:SetHidden(false)

            row.tag:SetText(entry.formattedTag or "")
            row.tag:SetWidth(tagWidth)
            row.tag:SetHidden(false)

            local nameColor = colorRegular
            if entry.sortCategory == 1 then
                nameColor = colorMonster
            elseif entry.sortCategory == 2 then
                nameColor = colorMythic
            end

            row.name:SetText(entry.name or "")
            row.name:SetColor(unpack(nameColor))
            row.name:SetWidth(nameWidth)
            row.name:SetHidden(false)

            y = y + ROW_H
        else
            row.count:SetHidden(true)
            row.tag:SetHidden(true)
            row.name:SetHidden(true)
        end
    end

    local jewelryTraitsTxt = (sv.showJewelryTraits ~= false) and (report.jewelryTraitsText or "") or ""
    if jewelryTraitsTxt ~= "" then
        self.wJewelryTraits:ClearAnchors()
        self.wJewelryTraits:SetAnchor(TOPLEFT, self.ui, TOPLEFT, 0, y)
        self.wJewelryTraits:SetText(jewelryTraitsTxt)
        self.wJewelryTraits:SetColor(unpack(STAT_COLOR))
        self.wJewelryTraits:SetHidden(false)
        y = y + ROW_H
    else
        self.wJewelryTraits:SetHidden(true)
    end

    local totalWidth = colWidth + tagWidth + nameWidth + 10
    local totalHeight = math.max(y, sv.enableReposition and 40 or 0)
    self.frame:SetDimensions(totalWidth, totalHeight)
    self.bg:SetDimensions(totalWidth, totalHeight)
end

-- =========================================================
-- Lifecycle Hooks & Event Handlers
-- =========================================================

local function TriggerDebouncedUpdate()
    if not KRT.ISI:IsEnabled() then return end
    KRT.ISI:UpdateOverlay()
end

local function OnInventoryUpdate()
    if not KRT.ISI:IsEnabled() then return end
    KRT.DebounceNextFrame("IsiibusUpdate", TriggerDebouncedUpdate)
end

local function OnCombatStateChanged(_, inCombat)
    local sv = KRT.ISI:SV()
    if not sv.enabled then return end
    if sv.hideInCombat and not sv.enableReposition then
        if inCombat then
            if KRT.ISI.frame then
                KRT.ISI.frame:SetHiddenForReason("combat", true)
            end
        else
            if KRT.ISI.frame then
                KRT.ISI.frame:SetHiddenForReason("combat", false)
            end
            KRT.ISI:UpdateOverlay()
        end
    end
end

function KRT.ISI:OnInitialize(sv)
    if not sv.hasForcedTraitColoringOnce then
        sv.colorCodedTraits = true
        sv.hasForcedTraitColoringOnce = true
    end
    if not sv.hasForcedJewelryTraitColoringOnce then
        sv.colorCodedJewelryTraits = true
        sv.hasForcedJewelryTraitColoringOnce = true
    end
end

function KRT.ISI:OnActivate(sv)
    self:EnsureOverlay()
    self.frame:SetEnabled(true)
    self.frame:ApplyAnchor()
    self:UpdateSceneFragments()

    self:RegisterEvent(EVENT_INVENTORY_SINGLE_SLOT_UPDATE, {
        { REGISTER_FILTER_BAG_ID, BAG_WORN },
        { REGISTER_FILTER_INVENTORY_UPDATE_REASON, INVENTORY_UPDATE_REASON_DEFAULT },
    }, OnInventoryUpdate)
    self:RegisterEvent(EVENT_INVENTORY_FULL_UPDATE, OnInventoryUpdate)
    self:RegisterEvent(EVENT_ACTION_SLOTS_FULL_UPDATE, OnInventoryUpdate)
    self:RegisterEvent(EVENT_ACTION_SLOT_UPDATED, OnInventoryUpdate)
    self:RegisterEvent(EVENT_PLAYER_COMBAT_STATE, OnCombatStateChanged)

    if sv.enableReposition then
        self.frame:SetRepositioning(true)
    else
        self:UpdateOverlay()
    end
end

function KRT.ISI:OnDeactivate()
    KRT.CancelDebounce("IsiibusUpdate")
    if self.frame then
        self.frame:SetEnabled(false)
    end
end

-- =========================================================
-- Settings Menu (LibAddonMenu)
-- =========================================================

function KRT.ISI:GetLAMSubmenu()
    return {
        type = "submenu",
        name = "Isiibus Equipped",
        controls = {
            {
                type = "checkbox",
                name = "Enable Module",
                tooltip = "Shows equipped sets and armor weights on the screen.",
                getFunc = function() return SV().enabled end,
                setFunc = function(value) self:SetEnabled(value) end,
                default = DEFAULTS.isi.enabled,
            },
            {
                type = "checkbox",
                name = "Enable Repositioning (Drag)",
                tooltip = "Shows a background box allowing you to move the overlay.",
                getFunc = function() return SV().enableReposition end,
                setFunc = function(value)
                    SV().enableReposition = value
                    if self.frame then
                        self.frame:SetRepositioning(value)
                    else
                        self:UpdateOverlay()
                    end
                end,
                default = DEFAULTS.isi.enableReposition,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "button",
                name = "Reset Horizontal Position",
                func = function()
                    if self.frame then
                        self.frame:ResetHorizontal()
                    end
                end,
                width = "half",
                disabled = function() return not SV().enabled or not SV().enableReposition end,
            },
            {
                type = "button",
                name = "Reset Vertical Position",
                func = function()
                    if self.frame then
                        self.frame:ResetVertical()
                    end
                end,
                width = "half",
                disabled = function() return not SV().enabled or not SV().enableReposition end,
            },
            {
                type = "slider",
                name = "UI Scale (%)",
                min = 10,
                max = 200,
                step = 1,
                decimals = 0,
                getFunc = function() return math.floor((SV().uiScale or 1.0) * 100 + 0.5) end,
                setFunc = function(value)
                    SV().uiScale = value / 100.0
                    self:ApplyAnchor()
                end,
                default = math.floor((DEFAULTS.isi.uiScale or 1.0) * 100 + 0.5),
                disabled = function() return not SV().enabled end,
            },
            {
                type = "slider",
                name = "Background Opacity (%)",
                tooltip = "Adjusts background opacity from 0 (fully transparent) to 100 (solid black).",
                min = 0,
                max = 100,
                step = 1,
                getFunc = function() return (SV().bgOpacity ~= nil) and SV().bgOpacity or 25 end,
                setFunc = function(value)
                    SV().bgOpacity = value
                    self:UpdateOverlay()
                end,
                default = DEFAULTS.isi.bgOpacity,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "slider",
                name = "Count Column Width",
                tooltip = "Adjusts the gap between the piece counts and the tags.",
                min = 20,
                max = 100,
                step = 1,
                getFunc = function() return SV().columnSpacing or 45 end,
                setFunc = function(value) SV().columnSpacing = value; self:UpdateOverlay() end,
                default = DEFAULTS.isi.columnSpacing,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "slider",
                name = "Tag Column Width",
                tooltip = "Adjusts the width of the location tags column.",
                min = 10,
                max = 50,
                step = 1,
                getFunc = function() return SV().tagSpacing or 40 end,
                setFunc = function(value) SV().tagSpacing = value; self:UpdateOverlay() end,
                default = DEFAULTS.isi.tagSpacing,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "slider",
                name = "Set Name Column Width",
                tooltip = "Adjusts the max width allowed for set names before truncation.",
                min = 100,
                max = 200,
                step = 1,
                getFunc = function() return SV().nameSpacing or 180 end,
                setFunc = function(value) SV().nameSpacing = value; self:UpdateOverlay() end,
                default = DEFAULTS.isi.nameSpacing,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "checkbox",
                name = "Show in Inventory/Bank",
                tooltip = "Displays the overlay while interacting with your inventory, bank, or storage chests.",
                getFunc = function() return SV().showInMenus end,
                setFunc = function(value) SV().showInMenus = value; self:UpdateSceneFragments() end,
                default = DEFAULTS.isi.showInMenus,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "checkbox",
                name = "Hide in Combat",
                tooltip = "Automatically hides the overlay when you enter combat.",
                getFunc = function() return SV().hideInCombat end,
                setFunc = function(value) SV().hideInCombat = value; self:UpdateOverlay() end,
                default = DEFAULTS.isi.hideInCombat,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "checkbox",
                name = "Show Armor Weights",
                getFunc = function() return SV().showArmorWeights end,
                setFunc = function(value) SV().showArmorWeights = value; self:UpdateOverlay() end,
                default = DEFAULTS.isi.showArmorWeights,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "checkbox",
                name = "Show Armor Traits",
                tooltip = "Displays armor traits alongside your armor weights.",
                getFunc = function() return SV().showArmorTraits end,
                setFunc = function(value) SV().showArmorTraits = value; self:UpdateOverlay() end,
                default = DEFAULTS.isi.showArmorTraits,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "checkbox",
                name = "Show Jewelry Traits",
                tooltip = "Displays jewelry traits at the bottom of the overlay.",
                getFunc = function() return SV().showJewelryTraits end,
                setFunc = function(value) SV().showJewelryTraits = value; self:UpdateOverlay() end,
                default = DEFAULTS.isi.showJewelryTraits,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "checkbox",
                name = "Show Missing Gear Warning",
                tooltip = "Displays a red warning if you are missing armor, jewelry, or weapons.",
                getFunc = function() return SV().showMissingGearWarning end,
                setFunc = function(value) SV().showMissingGearWarning = value; self:UpdateOverlay() end,
                default = DEFAULTS.isi.showMissingGearWarning,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "checkbox",
                name = "Show Invalid Ability Warning",
                tooltip = "Displays a red warning if you have a weapon ability slotted but are holding the wrong weapon.",
                getFunc = function() return SV().showAbilityWarning end,
                setFunc = function(value) SV().showAbilityWarning = value; self:UpdateOverlay() end,
                default = DEFAULTS.isi.showAbilityWarning,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "checkbox",
                name = "Show Set Location Tags",
                tooltip = "Shows (b), (fb), or (bb) to indicate where a set is equipped.",
                getFunc = function() return SV().showLocationTags end,
                setFunc = function(value) SV().showLocationTags = value; self:UpdateOverlay() end,
                default = DEFAULTS.isi.showLocationTags,
                disabled = function() return not SV().enabled end,
            },
            {
                type = "submenu",
                name = "Color Options",
                controls = {
                    {
                        type = "checkbox",
                        name = "Color-Coded Armor Traits",
                        tooltip = "Applies distinct thematic colors to equipped armor trait labels.",
                        getFunc = function() return SV().colorCodedTraits end,
                        setFunc = function(value)
                            SV().colorCodedTraits = value
                            self:UpdateOverlay()
                        end,
                        default = DEFAULTS.isi.colorCodedTraits,
                        disabled = function() return not SV().enabled or not SV().showArmorTraits end,
                    },
                    {
                        type = "checkbox",
                        name = "Color-Coded Jewelry Traits",
                        tooltip = "Applies distinct thematic colors to equipped jewelry trait labels.",
                        getFunc = function() return SV().colorCodedJewelryTraits end,
                        setFunc = function(value)
                            SV().colorCodedJewelryTraits = value
                            self:UpdateOverlay()
                        end,
                        default = DEFAULTS.isi.colorCodedJewelryTraits,
                        disabled = function() return not SV().enabled or not SV().showJewelryTraits end,
                    },
                    {
                        type = "colorpicker",
                        name = "Monster Set Color",
                        tooltip = "Color for Monster set names (Head / Shoulders).",
                        getFunc = function() return unpack(SV().colorMonster or DEFAULT_WHITE) end,
                        setFunc = function(r, g, b)
                            SV().colorMonster = { r, g, b }
                            self:UpdateOverlay()
                        end,
                        default = DEFAULTS.isi.colorMonster,
                        disabled = function() return not SV().enabled end,
                    },
                    {
                        type = "colorpicker",
                        name = "Mythic Item Color",
                        tooltip = "Color for Mythic item names.",
                        getFunc = function() return unpack(SV().colorMythic or DEFAULT_WHITE) end,
                        setFunc = function(r, g, b)
                            SV().colorMythic = { r, g, b }
                            self:UpdateOverlay()
                        end,
                        default = DEFAULTS.isi.colorMythic,
                        disabled = function() return not SV().enabled end,
                    },
                    {
                        type = "colorpicker",
                        name = "Regular Set Color",
                        tooltip = "Color for standard 3-piece and 5-piece set names.",
                        getFunc = function() return unpack(SV().colorRegular or DEFAULT_WHITE) end,
                        setFunc = function(r, g, b)
                            SV().colorRegular = { r, g, b }
                            self:UpdateOverlay()
                        end,
                        default = DEFAULTS.isi.colorRegular,
                        disabled = function() return not SV().enabled end,
                    },
                },
            },
        },
    }
end
