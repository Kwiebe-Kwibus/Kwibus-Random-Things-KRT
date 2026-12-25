-- =========================================================
-- Kromitor Moment (KM)
-- =========================================================
-- Monitors the Archdruid Devyric 2-piece monster set cooldown
-- in combat and optionally blocks configured skills via LibSkillBlocker
-- (skill blocking is intentionally independent of Archdruid state).

KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

local IsNonEmptyString = KRT.IsNonEmptyString

local DEFAULTS = {
    km = {
        enabled = true,
        blockFlare = true,
        timeout = 20,
        text = "ARCHDRUID READY",
        showStaticLabel = true,
        labelScale = 1.8,
        debugEnabled = false,
        blockedAbilityIds = { [61489] = true },
        offsetX = 0,
        offsetY = -200,
        enableReposition = false,
    },
}

KRT.KM = {
    id = "km",
    defaults = DEFAULTS.km,
    ARCHDRUID_SET_ID = 666,
    ARCHDRUID_ABILITY_ID = 176816,
    DEFAULT_FLARE_ID = 61489,
    MIN_PIECES = 2,
    SLOTS = { EQUIP_SLOT_HEAD, EQUIP_SLOT_SHOULDERS },
    HARD_COOLDOWN = 15,

    lastArchdruidTime = 0,
    _lastArchdruidCount = nil,
    _hasTwoPieces = false,
    _isShowing = nil,

    overlay = nil,
    registeredBlocks = {},
}

KRT.DefineModule(KRT.KM)

-- =========================================================
-- Internal Helpers
-- =========================================================

local function GetLSB()
    return LibSkillBlocker
end

function KRT.KM:Debug(msg, ...)
    local sv = self:SV()
    if not (sv and sv.debugEnabled) then return end
    if select("#", ...) > 0 then
        d(string.format("[KM] " .. msg, ...))
    else
        d("[KM] " .. tostring(msg))
    end
end

function KRT.KM:HasLibSkillBlocker()
    return GetLSB() ~= nil
end

-- =========================================================
-- Overlay
-- =========================================================

function KRT.KM:EnsureOverlay()
    if self.overlay then return self.overlay end

    self.overlay = KRT.CreateTextOverlay({
        mod = self,
        name = "KromitorMomentWarning",
        labelName = "KromitorMomentWarningLabel",
        font = "ZoFontWinH1",
        color = { 1, 0, 0, 1 },
        anchorMode = "CENTER",
        defaultX = DEFAULTS.km.offsetX,
        defaultY = DEFAULTS.km.offsetY,
        drawLevel = 999,
        getSV = function() return self:SV() end,
        svKeys = {
            x = "offsetX",
            y = "offsetY",
            reposition = "enableReposition",
            scale = "labelScale",
            text = "text",
        },
        defaultText = DEFAULTS.km.text,
        defaultScale = DEFAULTS.km.labelScale,
        minScale = 0.5,
        maxScale = 3.0,
        minWidth = 60,
        minHeight = 30,
        sceneFragment = { type = "hudFade", scenes = { "hud", "hudui" } },
        onRepositionChanged = function(isRep)
            self._isShowing = nil
            self:ScheduleMonitorTimer()
        end,
    })

    self.overlay:ApplyStyle()
    return self.overlay
end

-- =========================================================
-- Equipment & Cooldown State
-- =========================================================

function KRT.KM:_ComputeArchdruidPieceCount()
    local count = 0
    for _, slot in ipairs(self.SLOTS) do
        local link = GetItemLink(BAG_WORN, slot)
        if IsNonEmptyString(link) then
            local hasSet, _, _, _, _, setId = GetItemLinkSetInfo(link, false)
            if hasSet and setId == self.ARCHDRUID_SET_ID then
                count = count + 1
            end
        end
    end

    if count ~= self._lastArchdruidCount then
        self._lastArchdruidCount = count
        self:Debug("Archdruid pieces equipped: %d", count)
    end
    return count
end

function KRT.KM:UpdateEquippedPieces()
    self._hasTwoPieces = (self:_ComputeArchdruidPieceCount() >= self.MIN_PIECES)
    self:ScheduleMonitorTimer()
end

function KRT.KM:HasTwoPieces()
    return self._hasTwoPieces == true
end

function KRT.KM:GetCooldownRemaining()
    local elapsed = GetGameTimeSeconds() - (self.lastArchdruidTime or 0)
    local remaining = (self.HARD_COOLDOWN or 15) - elapsed
    return (remaining > 0) and remaining or 0
end

function KRT.KM:IsOnCooldown()
    return self:GetCooldownRemaining() > 0
end

-- =========================================================
-- Combat Tracking & One-Shot Monitor Timer
-- =========================================================

function KRT.KM:SetOverlayVisible(shouldShow)
    if not self.overlay then return end
    if self._isShowing == shouldShow then return end
    self._isShowing = shouldShow

    if shouldShow then
        self.overlay:Show()
    else
        self.overlay:Hide()
    end
end

function KRT.KM:ScheduleMonitorTimer()
    self:CancelTimer("ready")

    local sv = self:SV()
    if not (self:IsActive() and sv and sv.enabled) then
        self:SetOverlayVisible(false)
        return
    end

    if self.overlay and self.overlay:IsRepositioning() then
        return
    end

    if not (IsUnitInCombat("player") and self:HasTwoPieces() and sv.showStaticLabel == true) then
        self:SetOverlayVisible(false)
        return
    end

    local timeout = math.max(self.HARD_COOLDOWN, sv.timeout or DEFAULTS.km.timeout)
    local elapsed = GetGameTimeSeconds() - (self.lastArchdruidTime or 0)
    local remaining = timeout - elapsed

    if remaining <= 0 then
        self:SetOverlayVisible(true)
    else
        self:SetOverlayVisible(false)
        self:SetTimer("ready", math.max(50, math.ceil(remaining * 1000)), function()
            self:ScheduleMonitorTimer()
        end)
    end
end

function KRT.KM:OnCombatEvent()
    if self:IsOnCooldown() then
        self:Debug("Archdruid proc ignored: hard cooldown active (%.1fs remaining)", self:GetCooldownRemaining())
        return
    end

    self.lastArchdruidTime = GetGameTimeSeconds()
    self:Debug("Archdruid proc detected. 15s hard cooldown started.")
    self:ScheduleMonitorTimer()
end

-- =========================================================
-- LibSkillBlocker Integration (Intentionally Independent)
-- =========================================================

function KRT.KM:_EnsureSkillBlockRegistered(abilityId)
    if self.registeredBlocks[abilityId] then return end
    local lsb = GetLSB()
    if not (lsb and type(lsb.RegisterSkillBlock) == "function") then return end

    self.registeredBlocks[abilityId] = true
    local idForClosure = abilityId

    lsb.RegisterSkillBlock(KRT.name, idForClosure, function()
        local sv = self:SV()
        return self:IsActive() and sv and sv.enabled and sv.blockFlare
            and sv.blockedAbilityIds and sv.blockedAbilityIds[idForClosure] == true
    end, true)
end

function KRT.KM:SetupSkillBlocking()
    local sv = self:SV()
    if not sv then return end

    if not self:HasLibSkillBlocker() then
        if sv.blockFlare then
            sv.blockFlare = false
        end
        self:Debug("LibSkillBlocker not found - forcing blockFlare off")
        return
    end

    if type(sv.blockedAbilityIds) ~= "table" then
        sv.blockedAbilityIds = {}
    end
    if sv.blockedAbilityIds[self.DEFAULT_FLARE_ID] == nil then
        sv.blockedAbilityIds[self.DEFAULT_FLARE_ID] = true
    end

    for id in pairs(sv.blockedAbilityIds) do
        self:_EnsureSkillBlockRegistered(id)
    end
end

function KRT.KM:UnregisterAllBlocks()
    local lsb = GetLSB()
    for abilityId in pairs(self.registeredBlocks) do
        if lsb and type(lsb.UnregisterSkillBlock) == "function" then
            lsb.UnregisterSkillBlock(KRT.name, abilityId)
        end
        self.registeredBlocks[abilityId] = nil
    end
end

function KRT.KM:GetBlockedAbilityListText()
    local sv = self:SV()
    if not sv then return "None" end

    local lines = {}
    for abilityId, enabled in pairs(sv.blockedAbilityIds or {}) do
        if enabled then
            local name = GetAbilityName(abilityId)
            if IsNonEmptyString(name) then
                table.insert(lines, string.format("%d (%s)", abilityId, name))
            else
                table.insert(lines, tostring(abilityId))
            end
        end
    end

    if #lines == 0 then return "None" end
    table.sort(lines)
    return table.concat(lines, "\n")
end

function KRT.KM:AddBlockedAbilityIdFromString(str)
    local sv = self:SV()
    if not sv then return end

    local id = tonumber(str)
    if not id then return end

    if type(sv.blockedAbilityIds) ~= "table" then
        sv.blockedAbilityIds = {}
    end
    sv.blockedAbilityIds[id] = true
    if self:IsActive() then
        self:_EnsureSkillBlockRegistered(id)
    end
end

function KRT.KM:RemoveBlockedAbilityIdFromString(str)
    local sv = self:SV()
    if not sv then return end

    local id = tonumber(str)
    if not id then return end

    if type(sv.blockedAbilityIds) == "table" then
        sv.blockedAbilityIds[id] = nil
    end
    if self.registeredBlocks[id] then
        local lsb = GetLSB()
        if lsb and type(lsb.UnregisterSkillBlock) == "function" then
            lsb.UnregisterSkillBlock(KRT.name, id)
        end
        self.registeredBlocks[id] = nil
    end
end

function KRT.KM:RegisterSlashCommands()
    SLASH_COMMANDS["/kmtest"] = function()
        if not self:IsEnabled() then
            self:Debug("Cannot show /kmtest overlay while module is disabled.")
            return
        end
        local overlay = self:EnsureOverlay()
        self._isShowing = nil
        overlay:Show({ durationMs = 5000 })
    end
end

-- =========================================================
-- Managed Lifecycle
-- =========================================================

function KRT.KM:OnInitialize(sv)
    if not sv then return end

    if type(sv.blockedAbilityIds) ~= "table" then
        sv.blockedAbilityIds = {}
    end
    if sv.blockedAbilityIds[self.DEFAULT_FLARE_ID] == nil then
        sv.blockedAbilityIds[self.DEFAULT_FLARE_ID] = true
    end

    if not self:HasLibSkillBlocker() then
        sv.blockFlare = false
    end

    local timeout = math.max(self.HARD_COOLDOWN, sv.timeout or DEFAULTS.km.timeout)
    self.lastArchdruidTime = GetGameTimeSeconds() - timeout

    self:RegisterSlashCommands()
end

function KRT.KM:OnActivate(sv)
    self._isShowing = nil
    self:EnsureOverlay()
    self.overlay:SetEnabled(true)

    self:SetupSkillBlocking()

    self:RegisterEvent(EVENT_COMBAT_EVENT, {
        { REGISTER_FILTER_ABILITY_ID, self.ARCHDRUID_ABILITY_ID },
        { REGISTER_FILTER_SOURCE_COMBAT_UNIT_TYPE, COMBAT_UNIT_TYPE_PLAYER },
    }, function()
        self:OnCombatEvent()
    end)

    self:RegisterEvent(EVENT_INVENTORY_SINGLE_SLOT_UPDATE, {
        { REGISTER_FILTER_BAG_ID, BAG_WORN },
        { REGISTER_FILTER_INVENTORY_UPDATE_REASON, INVENTORY_UPDATE_REASON_DEFAULT },
    }, function(_, _, slotId)
        if slotId == EQUIP_SLOT_HEAD or slotId == EQUIP_SLOT_SHOULDERS then
            self:UpdateEquippedPieces()
        end
    end)

    self:RegisterEvent(EVENT_PLAYER_COMBAT_STATE, function()
        self:ScheduleMonitorTimer()
    end)

    self:RegisterEvent(EVENT_PLAYER_ACTIVATED, function()
        if self.overlay then
            self.overlay:ApplyAnchor()
        end
        self:UpdateEquippedPieces()
    end)

    self:UpdateEquippedPieces()
end

function KRT.KM:OnDeactivate()
    self._isShowing = nil
    self._hasTwoPieces = false
    self._lastArchdruidCount = nil
    self:UnregisterAllBlocks()
    if self.overlay then
        self.overlay:SetEnabled(false)
    end
end

-- =========================================================
-- Settings Menu
-- =========================================================

function KRT.KM:GetLAMSubmenu()
    local controls = {
        {
            type = "checkbox",
            name = "Enable Module",
            getFunc = function() return self:SV().enabled end,
            setFunc = function(v) self:SetEnabled(v) end,
            default = DEFAULTS.km.enabled,
            width = "full",
        },
    }

    KRT.Overlay.AppendPositionLAMControls(controls, {
        getSV = function() return self:SV() end,
        getOverlay = function() return self:EnsureOverlay() end,
        repositionDefault = DEFAULTS.km.enableReposition,
        repositionTooltip = "Allows you to drag and reposition the warning overlay.",
    })

    controls[#controls + 1] = {
        type = "editbox",
        name = "Warning Text",
        isMultiline = false,
        getFunc = function() return self:SV().text end,
        setFunc = function(v)
            self:SV().text = IsNonEmptyString(v) and v or DEFAULTS.km.text
            if self.overlay then
                self.overlay:ApplyStyle()
            end
        end,
        default = DEFAULTS.km.text,
        width = "full",
        disabled = function() return not self:SV().enabled end,
    }

    controls[#controls + 1] = {
        type = "slider",
        name = "Text Scale",
        min = 0.5,
        max = 3.0,
        step = 0.1,
        getFunc = function() return self:SV().labelScale end,
        setFunc = function(v)
            self:SV().labelScale = v
            if self.overlay then
                self.overlay:ApplyStyle()
            end
        end,
        default = DEFAULTS.km.labelScale,
        width = "full",
        disabled = function() return not self:SV().enabled end,
    }

    controls[#controls + 1] = {
        type = "checkbox",
        name = "Show Static Label When Missing Proc",
        getFunc = function() return self:SV().showStaticLabel end,
        setFunc = function(v)
            self:SV().showStaticLabel = v
            self:ScheduleMonitorTimer()
        end,
        default = DEFAULTS.km.showStaticLabel,
        width = "full",
        disabled = function() return not self:SV().enabled end,
    }

    controls[#controls + 1] = {
        type = "slider",
        name = "Archdruid Timeout (Seconds)",
        tooltip = "Seconds after a proc before warning you. Archdruid has a hard 15-second cooldown.",
        min = 15,
        max = 60,
        step = 1,
        getFunc = function()
            local val = self:SV().timeout or DEFAULTS.km.timeout
            return math.max(self.HARD_COOLDOWN, val)
        end,
        setFunc = function(v)
            self:SV().timeout = math.max(self.HARD_COOLDOWN, v)
            self:ScheduleMonitorTimer()
        end,
        default = DEFAULTS.km.timeout,
        width = "full",
        disabled = function() return not self:SV().enabled end,
    }

    controls[#controls + 1] = {
        type = "checkbox",
        name = "Block Configured Skills (LibSkillBlocker)",
        getFunc = function()
            if not self:HasLibSkillBlocker() then
                return false
            end
            return self:SV().blockFlare
        end,
        setFunc = function(v)
            if not self:HasLibSkillBlocker() then
                self:SV().blockFlare = false
                return
            end
            self:SV().blockFlare = v
            if v and self:IsActive() then
                self:SetupSkillBlocking()
            end
        end,
        default = DEFAULTS.km.blockFlare,
        width = "full",
        disabled = function()
            return not self:SV().enabled or not self:HasLibSkillBlocker()
        end,
        warning = function()
            if not self:HasLibSkillBlocker() then
                return "|cFF0000libskillblocker is missing or turned off|r"
            end
            return nil
        end,
    }

    controls[#controls + 1] = {
        type = "description",
        title = "Blocked Ability IDs",
        text = function() return self:GetBlockedAbilityListText() end,
        width = "full",
    }

    controls[#controls + 1] = {
        type = "editbox",
        name = "Add Ability ID to Block",
        isMultiline = false,
        getFunc = function() return "" end,
        setFunc = function(value)
            self:AddBlockedAbilityIdFromString(value)
            if self:IsActive() then
                self:SetupSkillBlocking()
            end
        end,
        width = "full",
        disabled = function() return not self:SV().enabled end,
    }

    controls[#controls + 1] = {
        type = "editbox",
        name = "Remove Ability ID from Block List",
        isMultiline = false,
        getFunc = function() return "" end,
        setFunc = function(value)
            self:RemoveBlockedAbilityIdFromString(value)
        end,
        width = "full",
        disabled = function() return not self:SV().enabled end,
    }

    controls[#controls + 1] = {
        type = "checkbox",
        name = "Enable Debug Logging",
        getFunc = function() return self:SV().debugEnabled end,
        setFunc = function(v) self:SV().debugEnabled = v end,
        default = DEFAULTS.km.debugEnabled,
        width = "full",
        disabled = function() return not self:SV().enabled end,
    }

    return {
        type = "submenu",
        name = "Kromitor Moment",
        controls = controls,
    }
end
