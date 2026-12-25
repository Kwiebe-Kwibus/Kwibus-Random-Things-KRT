-- =============================================================================
-- Kwibus Random Things — ISI Equipment Analysis
-- =============================================================================
-- Equipment analysis module for ISI:
--   - Unified armor & jewelry trait color coding, localization, and formatting
--   - Multi-language set name cleaning (EN / RU / DE / FR)
--   - Armor weight aggregation, 6-tier set categorization & sorting,
--     location tags, viability coloring, missing gear & invalid ability warnings
-- =============================================================================

KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

KRT.ISI_Analyzer = KRT.ISI_Analyzer or {}
local A = KRT.ISI_Analyzer

-- =========================================================
-- Constants
-- =========================================================

-- Sets with special viable piece thresholds where wearing fewer than max pieces is valid.
A.SPECIAL_SET_MIN_PIECES = {
    [163] = 1, -- Armor of the Trainee (1pc Max Health bonus)
    [548] = 1, -- Druid's Braid (1pc Max Health bonus)
    [153] = 2, -- Blessing of the Potentates (2pc Ultimate Cost Reduction)
    [181] = 2, -- Willpower (2pc Max Magicka)
    [216] = 2, -- Eyes of Mara (2pc Max Magicka)
}

-- Unified trait hex colors (all 11 armor traits + all 11 jewelry traits).
A.TRAIT_HEX_COLORS = {
    -- Armor: Core Meta Traits
    [ITEM_TRAIT_TYPE_ARMOR_DIVINES]      = "FFD700", -- Radiant Gold
    [ITEM_TRAIT_TYPE_ARMOR_INFUSED]      = "00E5FF", -- Arcane Cyan
    [ITEM_TRAIT_TYPE_ARMOR_STURDY]       = "FF9900", -- Amber Orange
    [ITEM_TRAIT_TYPE_ARMOR_REINFORCED]   = "80C8FF", -- Steel Ice Blue
    [ITEM_TRAIT_TYPE_ARMOR_WELL_FITTED]  = "00FF66", -- Neon Green

    -- Armor: Niche Combat
    [ITEM_TRAIT_TYPE_ARMOR_IMPENETRABLE] = "FF3344", -- Crimson Red
    [ITEM_TRAIT_TYPE_ARMOR_PROSPEROUS]   = "C678DD", -- Soft Orchid Purple (Invigorating)
    [ITEM_TRAIT_TYPE_ARMOR_NIRNHONED]    = "C85A32", -- Copper Maroon

    -- Armor: Progression / Economy
    [ITEM_TRAIT_TYPE_ARMOR_TRAINING]     = "98C379", -- Muted Olive
    [ITEM_TRAIT_TYPE_ARMOR_INTRICATE]    = "828997", -- Slate Gray
    [ITEM_TRAIT_TYPE_ARMOR_ORNATE]       = "A07A48", -- Muted Bronze

    -- Jewelry: Core Meta / Combat
    [ITEM_TRAIT_TYPE_JEWELRY_BLOODTHIRSTY] = "FF3344", -- Crimson Red
    [ITEM_TRAIT_TYPE_JEWELRY_INFUSED]      = "00E5FF", -- Arcane Cyan
    [ITEM_TRAIT_TYPE_JEWELRY_HARMONY]      = "C678DD", -- Soft Orchid Purple
    [ITEM_TRAIT_TYPE_JEWELRY_TRIUNE]       = "FFD700", -- Radiant Gold
    [ITEM_TRAIT_TYPE_JEWELRY_SWIFT]        = "00FF66", -- Neon Green

    -- Jewelry: Resources
    [ITEM_TRAIT_TYPE_JEWELRY_ARCANE]       = "4FC3F7", -- Magicka Blue
    [ITEM_TRAIT_TYPE_JEWELRY_ROBUST]       = "FF9900", -- Stamina Amber
    [ITEM_TRAIT_TYPE_JEWELRY_HEALTHY]      = "98C379", -- Health Green

    -- Jewelry: Progression / Economy
    [ITEM_TRAIT_TYPE_JEWELRY_PROTECTIVE]   = "828997", -- Slate Gray
    [ITEM_TRAIT_TYPE_JEWELRY_INTRICATE]    = "828997", -- Slate Gray
    [ITEM_TRAIT_TYPE_JEWELRY_ORNATE]       = "A07A48", -- Muted Bronze
}

-- Multi-language cleaning patterns for "Perfected" prefix/suffix (EN / RU / DE / FR).
A.PERFECTED_PATTERNS = {
    -- English
    "^Perfected%s+",
    "%s+Perfected$",
    -- Russian
    "^Совершенный%s+",
    "^Совершенная%s+",
    "^Совершенное%s+",
    "^Совершенные%s+",
    "%s+Совершенный$",
    "%s+Совершенная$",
    "%s+Совершенное$",
    "%s+Совершенные$",
    -- German
    "^Perfektioniertes%s+",
    "^Perfektionierte%s+",
    "^Perfektionierter%s+",
    -- French
    "^Parfait%s+",
    "^Parfaite%s+",
    "%s+parfait$",
    "%s+parfaite$",
}

-- =========================================================
-- Internal Array/Pool Helpers
-- =========================================================

local function clearArray(arr)
    for i = #arr, 1, -1 do
        arr[i] = nil
    end
end

local function drainArrayToPool(arr, pool)
    for i = #arr, 1, -1 do
        local item = arr[i]
        arr[i] = nil
        if type(item) == "table" then
            pool[#pool + 1] = item
        end
    end
end

-- =========================================================
-- Caches
-- =========================================================

local _cleanedSetNameCache = {}
local _traitFullCache = {}
local _traitShortCache = {}

function A.ClearCaches()
    ZO_ClearTable(_cleanedSetNameCache)
    ZO_ClearTable(_traitFullCache)
    ZO_ClearTable(_traitShortCache)
end

-- =========================================================
-- Localization & String Formatting Helpers
-- =========================================================

function A.FormatLocalizedString(rawName)
    if not rawName or rawName == "" then return "" end
    return zo_strformat("<<1>>", rawName)
end

function A.CapitalizeFirstLetter(str)
    if not str or str == "" then return "" end
    return zo_strformat("<<C:1>>", str)
end

function A.CleanSetName(rawName)
    if not rawName or rawName == "" then return "" end

    local cached = _cleanedSetNameCache[rawName]
    if cached ~= nil then return cached end

    local clean = A.FormatLocalizedString(rawName)
    clean = clean:gsub("%[%s*.-%s*%]", "")
    clean = zo_strtrim(clean)

    local patterns = A.PERFECTED_PATTERNS
    for i = 1, #patterns do
        clean = clean:gsub(patterns[i], "")
    end

    local result = A.CapitalizeFirstLetter(zo_strtrim(clean))
    _cleanedSetNameCache[rawName] = result
    return result
end

-- =========================================================
-- Unified Trait Naming, Colorization & Summary Formatting
-- =========================================================

function A.GetTraitNameFull(traitType)
    if not traitType or traitType == 0 or traitType == ITEM_TRAIT_TYPE_NONE then
        return ""
    end

    local cached = _traitFullCache[traitType]
    if cached ~= nil then return cached end

    local rawName = GetString("SI_ITEMTRAITTYPE", traitType)
    local result = (rawName ~= "") and A.FormatLocalizedString(rawName) or ""
    _traitFullCache[traitType] = result
    return result
end

function A.GetTraitShort(traitType)
    if not traitType or traitType == 0 or traitType == ITEM_TRAIT_TYPE_NONE then
        return ""
    end

    local cached = _traitShortCache[traitType]
    if cached ~= nil then return cached end

    local full = A.GetTraitNameFull(traitType)
    if full == "" then
        _traitShortCache[traitType] = ""
        return ""
    end

    local firstWord = full:match("^(%S+)") or full
    local result = (zo_strlen(firstWord) > 5) and zo_strsub(firstWord, 1, 4) or firstWord
    _traitShortCache[traitType] = result
    return result
end

function A.ColorizeTrait(traitType, text)
    if not traitType or not text or text == "" then
        return text or ""
    end
    local hex = A.TRAIT_HEX_COLORS[traitType]
    if hex then
        return string.format("|c%s%s|r", hex, text)
    end
    return text
end

local _scratchFormatParts = {}

function A.FormatTraitSummary(traitsList, opts)
    if not traitsList or #traitsList == 0 then
        return ""
    end

    local distinct = 0
    for i = 1, #traitsList do
        local t = traitsList[i]
        if t and t.count and t.count > 0 then
            distinct = distinct + 1
        end
    end
    if distinct == 0 then
        return ""
    end

    local colorCoded = (not opts) or (opts.colorCoded ~= false)
    local maxShownWhenMany = opts and opts.maxShownWhenMany or nil
    local useShort = (distinct > 2)

    clearArray(_scratchFormatParts)

    local shown = 0
    for i = 1, #traitsList do
        local t = traitsList[i]
        if t and t.count and t.count > 0 then
            local label = useShort and A.GetTraitShort(t.traitType) or A.GetTraitNameFull(t.traitType)
            if colorCoded then
                label = A.ColorizeTrait(t.traitType, label)
            end
            shown = shown + 1
            _scratchFormatParts[shown] = string.format("%dx %s", t.count, label)
            if useShort and maxShownWhenMany and shown >= maxShownWhenMany then
                break
            end
        end
    end

    local text = table.concat(_scratchFormatParts, ", ")
    clearArray(_scratchFormatParts)
    return text
end

-- =========================================================
-- Core Equipment Analysis Engine
-- =========================================================

local _scratchArmorTraitsMap = {}
local _scratchJewelryTraitsMap = {}
local _scratchSetsById = {}
local _recycleArmorTraits = {}
local _recycleJewelryTraits = {}
local _recycleSets = {}
local _scratchFormatOpts = {}

local function sortTraitsComparator(a, b)
    if a.count ~= b.count then
        return a.count > b.count
    end
    local an = A.GetTraitShort(a.traitType)
    local bn = A.GetTraitShort(b.traitType)
    if an ~= bn then
        return an < bn
    end
    return (a.traitType or 0) < (b.traitType or 0)
end

local function sortTraitList(list)
    if #list <= 1 then return end
    table.sort(list, sortTraitsComparator)
end

local function sortSetsComparator(a, b)
    local catA = a.sortCategory or 99
    local catB = b.sortCategory or 99
    if catA ~= catB then
        return catA < catB
    end
    if catA == 1 then
        local subA = a.sortSub or 9
        local subB = b.sortSub or 9
        if subA ~= subB then
            return subA < subB
        end
    end
    local nameA = a.name or ""
    local nameB = b.name or ""
    if nameA ~= nameB then
        return nameA < nameB
    end
    return (a.id or 0) < (b.id or 0)
end

local function getOrCreateSetEntry(setId, rawSetName, setMax)
    local entry = _scratchSetsById[setId]
    if not entry then
        entry = table.remove(_recycleSets) or {}
        entry.id = setId
        entry.name = A.CleanSetName(rawSetName)
        entry.max = setMax or 0
        entry.num = 0
        entry.bodyNum = 0
        entry.frontWeaponNum = 0
        entry.backWeaponNum = 0
        entry.frontBarNum = 0
        entry.backBarNum = 0
        entry.hasHead = false
        entry.hasShoulder = false
        entry.hasFrontWeapon = false
        entry.hasBackWeapon = false
        entry.sortCategory = 99
        entry.sortSub = 9
        entry.locationTag = ""
        entry.formattedTag = ""
        entry.isGreen = false
        entry.countText = "0/0"
        _scratchSetsById[setId] = entry
    else
        if entry.name == "" and rawSetName and rawSetName ~= "" then
            entry.name = A.CleanSetName(rawSetName)
        end
        if (entry.max or 0) == 0 and setMax and setMax > 0 then
            entry.max = setMax
        end
    end
    return entry
end

local function processWeaponSlot(slot, isBack)
    if not slot or not slot.hasItem then return end
    local setId = slot.setId
    if not setId or setId == 0 then return end

    local entry = getOrCreateSetEntry(setId, slot.setName, slot.setMax)
    local pieces = slot.isTwoHanded and 2 or 1
    if isBack then
        entry.backWeaponNum = entry.backWeaponNum + pieces
    else
        entry.frontWeaponNum = entry.frontWeaponNum + pieces
    end
end

function A.AnalyzeEquipment(snapshot, options, resultOut)
    snapshot = snapshot or {}
    options = options or {}

    local showArmorTraits         = (options.showArmorTraits ~= false)
    local colorCodedTraits        = (options.colorCodedTraits ~= false)
    local showJewelryTraits       = (options.showJewelryTraits ~= false)
    local colorCodedJewelryTraits = (options.colorCodedJewelryTraits ~= false)
    local showLocationTags        = (options.showLocationTags ~= false)
    local showMissingGearWarning  = (options.showMissingGearWarning ~= false)
    local showAbilityWarning      = (options.showAbilityWarning ~= false)

    ZO_ClearTable(_scratchArmorTraitsMap)
    ZO_ClearTable(_scratchJewelryTraitsMap)
    ZO_ClearTable(_scratchSetsById)
    clearArray(_recycleArmorTraits)
    clearArray(_recycleJewelryTraits)
    clearArray(_recycleSets)

    local reuse = (type(resultOut) == "table")
    local res = reuse and resultOut or {}

    local weights = (reuse and type(res.weights) == "table") and res.weights or {}
    weights.light = 0
    weights.medium = 0
    weights.heavy = 0
    res.weights = weights

    local armorTraits
    if reuse and type(res.armorTraits) == "table" then
        armorTraits = res.armorTraits
        drainArrayToPool(armorTraits, _recycleArmorTraits)
    else
        armorTraits = {}
        res.armorTraits = armorTraits
    end

    local jewelryTraits
    if reuse and type(res.jewelryTraits) == "table" then
        jewelryTraits = res.jewelryTraits
        drainArrayToPool(jewelryTraits, _recycleJewelryTraits)
    else
        jewelryTraits = {}
        res.jewelryTraits = jewelryTraits
    end

    local sets
    if reuse and type(res.sets) == "table" then
        sets = res.sets
        drainArrayToPool(sets, _recycleSets)
    else
        sets = {}
        res.sets = sets
    end

    local missingSlots
    if reuse and type(res.missingSlots) == "table" then
        missingSlots = res.missingSlots
        clearArray(missingSlots)
    else
        missingSlots = {}
        res.missingSlots = missingSlots
    end

    local warnings
    if reuse and type(res.warnings) == "table" then
        warnings = res.warnings
        clearArray(warnings)
    else
        warnings = {}
        res.warnings = warnings
    end

    -- 1. Armor slots
    local armor = snapshot.armor
    if armor then
        for i = 1, #armor do
            local slot = armor[i]
            if slot then
                if slot.hasItem then
                    local at = slot.armorType
                    if at == "light" then
                        weights.light = weights.light + 1
                    elseif at == "medium" then
                        weights.medium = weights.medium + 1
                    elseif at == "heavy" then
                        weights.heavy = weights.heavy + 1
                    end

                    local traitType = slot.traitType
                    if traitType and traitType ~= 0 and traitType ~= ITEM_TRAIT_TYPE_NONE then
                        _scratchArmorTraitsMap[traitType] = (_scratchArmorTraitsMap[traitType] or 0) + 1
                    end

                    local setId = slot.setId
                    if setId and setId ~= 0 then
                        local entry = getOrCreateSetEntry(setId, slot.setName, slot.setMax)
                        entry.bodyNum = entry.bodyNum + 1
                        if slot.isHead then entry.hasHead = true end
                        if slot.isShoulder then entry.hasShoulder = true end
                    end
                else
                    missingSlots[#missingSlots + 1] = slot.slotLabel or "Armor"
                end
            end
        end
    end

    -- 2. Jewelry slots
    local jewelry = snapshot.jewelry
    if jewelry then
        for i = 1, #jewelry do
            local slot = jewelry[i]
            if slot then
                if slot.hasItem then
                    local traitType = slot.traitType
                    if traitType and traitType ~= 0 and traitType ~= ITEM_TRAIT_TYPE_NONE then
                        _scratchJewelryTraitsMap[traitType] = (_scratchJewelryTraitsMap[traitType] or 0) + 1
                    end

                    local setId = slot.setId
                    if setId and setId ~= 0 then
                        local entry = getOrCreateSetEntry(setId, slot.setName, slot.setMax)
                        entry.bodyNum = entry.bodyNum + 1
                    end
                else
                    missingSlots[#missingSlots + 1] = slot.slotLabel or "Jewelry"
                end
            end
        end
    end

    -- 3. Weapon slots
    local weapons   = snapshot.weapons
    local frontMain = weapons and weapons.frontMain
    local frontOff  = weapons and weapons.frontOff
    local backMain  = weapons and weapons.backMain
    local backOff   = weapons and weapons.backOff

    processWeaponSlot(frontMain, false)
    processWeaponSlot(frontOff, false)
    processWeaponSlot(backMain, true)
    processWeaponSlot(backOff, true)

    local fbMainHas = frontMain and frontMain.hasItem
    local fbMain2H  = fbMainHas and frontMain.isTwoHanded
    local fbOffHas  = frontOff and frontOff.hasItem
    if not fbMainHas or (not fbMain2H and not fbOffHas) then
        missingSlots[#missingSlots + 1] = "FB weapon"
    end

    local bbMainHas = backMain and backMain.hasItem
    local bbMain2H  = bbMainHas and backMain.isTwoHanded
    local bbOffHas  = backOff and backOff.hasItem
    if not bbMainHas or (not bbMain2H and not bbOffHas) then
        missingSlots[#missingSlots + 1] = "BB weapon"
    end

    -- 4. Aggregate, sort & format traits
    for traitType, count in pairs(_scratchArmorTraitsMap) do
        local entry = table.remove(_recycleArmorTraits) or {}
        entry.traitType = traitType
        entry.count = count
        armorTraits[#armorTraits + 1] = entry
    end
    sortTraitList(armorTraits)

    for traitType, count in pairs(_scratchJewelryTraitsMap) do
        local entry = table.remove(_recycleJewelryTraits) or {}
        entry.traitType = traitType
        entry.count = count
        jewelryTraits[#jewelryTraits + 1] = entry
    end
    sortTraitList(jewelryTraits)

    if showArmorTraits then
        _scratchFormatOpts.colorCoded = colorCodedTraits
        _scratchFormatOpts.maxShownWhenMany = 4
        res.armorTraitsText = A.FormatTraitSummary(armorTraits, _scratchFormatOpts)
    else
        res.armorTraitsText = ""
    end

    if showJewelryTraits then
        _scratchFormatOpts.colorCoded = colorCodedJewelryTraits
        _scratchFormatOpts.maxShownWhenMany = nil
        res.jewelryTraitsText = A.FormatTraitSummary(jewelryTraits, _scratchFormatOpts)
    else
        res.jewelryTraitsText = ""
    end

    -- 5. Categorize, tag, color-check & sort sets
    local specialMin = A.SPECIAL_SET_MIN_PIECES
    for _, entry in pairs(_scratchSetsById) do
        local bodyNum        = entry.bodyNum
        local frontWeaponNum = entry.frontWeaponNum
        local backWeaponNum  = entry.backWeaponNum

        local frontBarNum    = bodyNum + frontWeaponNum
        local backBarNum     = bodyNum + backWeaponNum
        local num            = (frontBarNum >= backBarNum) and frontBarNum or backBarNum
        local max            = entry.max or 0

        local hasFrontWeapon = (frontWeaponNum > 0)
        local hasBackWeapon  = (backWeaponNum > 0)

        entry.frontBarNum    = frontBarNum
        entry.backBarNum     = backBarNum
        entry.num            = num
        entry.hasFrontWeapon = hasFrontWeapon
        entry.hasBackWeapon  = hasBackWeapon

        if max == 2 and (entry.hasHead or entry.hasShoulder) then
            entry.sortCategory = 1 -- Monster Set
            entry.sortSub      = entry.hasHead and 1 or 2
        elseif max == 1 then
            entry.sortCategory = 2 -- Mythic
            entry.sortSub      = 9
        elseif hasFrontWeapon and hasBackWeapon then
            entry.sortCategory = 6 -- Both Weapon Bars Set
            entry.sortSub      = 9
        elseif hasFrontWeapon then
            entry.sortCategory = 4 -- Front Bar Set
            entry.sortSub      = 9
        elseif hasBackWeapon then
            entry.sortCategory = 5 -- Back Bar Set
            entry.sortSub      = 9
        else
            entry.sortCategory = 3 -- Body Set
            entry.sortSub      = 9
        end

        local locationTag
        if hasFrontWeapon and hasBackWeapon then
            locationTag = "(wp)"
        elseif hasFrontWeapon then
            locationTag = "(fb)"
        elseif hasBackWeapon then
            locationTag = "(bb)"
        elseif bodyNum > 0 then
            locationTag = "(b)"
        else
            locationTag = ""
        end
        entry.locationTag  = locationTag
        entry.formattedTag = (showLocationTags and locationTag ~= "")
            and ("|c00FFFF" .. locationTag .. "|r")
            or ""

        local minPieces         = specialMin[entry.id]
        local isComplete        = (max > 0 and num >= max)
        local isSpecialGreen    = (minPieces ~= nil and num >= minPieces)
        local isMonsterOneOfTwo = (max == 2 and num == 1 and (entry.hasHead or entry.hasShoulder))
        entry.isGreen           = isComplete or isSpecialGreen or isMonsterOneOfTwo

        entry.countText = string.format("%d/%d", num, max)
        sets[#sets + 1] = entry
    end

    table.sort(sets, sortSetsComparator)

    -- 6. Warnings
    if showAbilityWarning and (snapshot.invalidFrontAbility or snapshot.invalidBackAbility) then
        if snapshot.invalidFrontAbility and snapshot.invalidBackAbility then
            warnings[#warnings + 1] = "Invalid ability! (FB, BB)"
        elseif snapshot.invalidFrontAbility then
            warnings[#warnings + 1] = "Invalid ability! (FB)"
        else
            warnings[#warnings + 1] = "Invalid ability! (BB)"
        end
    end

    if showMissingGearWarning and #missingSlots > 0 then
        if #missingSlots > 3 then
            warnings[#warnings + 1] = string.format(
                "Missing: %s, %s, %s (+%d)",
                missingSlots[1], missingSlots[2], missingSlots[3], #missingSlots - 3
            )
        else
            warnings[#warnings + 1] = "Missing: " .. table.concat(missingSlots, ", ")
        end
    end

    res.warningText = (#warnings > 0) and table.concat(warnings, "\n") or ""

    ZO_ClearTable(_scratchArmorTraitsMap)
    ZO_ClearTable(_scratchJewelryTraitsMap)
    ZO_ClearTable(_scratchSetsById)
    clearArray(_recycleArmorTraits)
    clearArray(_recycleJewelryTraits)
    clearArray(_recycleSets)

    return res
end
