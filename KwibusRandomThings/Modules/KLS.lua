-- =========================================================
-- Kwibus Language Swap (KLS)
-- =========================================================
-- Prompts to switch ESO's language to English inside Trials,
-- Group Dungeons, and Arenas (incl. Infinite Archive), and
-- prompts to restore the original language after leaving.
-- Defers prompts during Tribute, Scrying, menus, combat,
-- death, interactions, and open dialogs.

KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

local DIALOG_EN = "KRT_LANG_SWAP_EN"
local DIALOG_BACK = "KRT_LANG_SWAP_BACK"
local ENTRY_DELAY_MS = 500
local DEBOUNCE_KEY = "KLS_TryPrompt"

local DEFAULTS = { kls = {
    enabled = false,
    promptToEnglish = true,
    promptBack = true,
    promptTrials = true,
    promptDungeons = true,
    promptArenas = true,
    swapBackDelayMs = 300000, -- 5 minutes
    englishCode = "en",
    returnLang = nil,
    swappedByKLS = false,
    swapBackDeadline = nil,
    dismissedZoneId = nil,
    debug = false,
} }

local INSTANCE_LABELS = {
    TRIAL = "Trial",
    DUNGEON = "Dungeon",
    ARENA = "Arena",
}

KRT.KLS = {
    id = "kls",
    defaults = DEFAULTS.kls,
    _dialogsRegistered = false,
    _pendingPrompt = nil,
    _releasingDialog = false,
}

local function SV()
    return KRT.KLS:SV()
end

local function NormalizeLang(code)
    if type(code) ~= "string" then return "" end
    return string.lower(zo_strtrim(code))
end

local function GetCurrentLang()
    return NormalizeLang(GetCVar("language.2"))
end

local function ApplyLanguage(langCode)
    local target = NormalizeLang(langCode)
    if target == "" or GetCurrentLang() == target then return false end
    SetCVar("language.2", target)
    return true
end

function KRT.KLS:Dbg(msg)
    local sv = self:SV()
    if sv and sv.debug then
        d("[KLS] " .. tostring(msg))
    end
end

function KRT.KLS:GetEnglishCode()
    local sv = self:SV()
    local code = NormalizeLang(sv and sv.englishCode)
    return (code ~= "") and code or "en"
end

function KRT.KLS:GetReturnLang()
    local sv = self:SV()
    if not sv then return "" end
    local code = NormalizeLang(sv.returnLang)
    if code == "" then
        code = NormalizeLang(sv.russianCode)
    end
    return code
end

function KRT.KLS:IsManagedLocation(locType)
    local sv = self:SV()
    local IM = KRT.InstanceMonitor
    if not (sv and IM) then return false end

    if locType == IM.LOC_TRIAL then
        return sv.promptTrials == true
    end
    if locType == IM.LOC_DUNGEON then
        return sv.promptDungeons == true
    end
    if locType == IM.LOC_ARENA then
        return sv.promptArenas == true
    end
    return false
end

function KRT.KLS:IsSafeToPrompt(kind)
    local sv = self:SV()
    if not (self:IsActive() and sv and sv.enabled) then return false end
    if KRT.InstanceMonitor.IsZoning() then return false end
    -- Blocks Tales of Tribute, Scrying, Antiquities, Crown Store, menus, crafting, bank, map, settings
    if not SCENE_MANAGER:IsShowingBaseScene() then return false end
    if GetInteractionType() ~= INTERACTION_NONE then return false end
    if IsUnitInCombat("player") then return false end
    if IsUnitDeadOrReincarnating("player") then return false end
    if ZO_Dialogs_IsShowingDialog() then return false end
    if kind == "BACK" and IsActiveWorldBattleground() then return false end
    return true
end

function KRT.KLS:ReleaseOpenDialogs(preservePending)
    local prevPending = preservePending and self._pendingPrompt or nil
    self._releasingDialog = true
    if ZO_Dialogs_IsShowing(DIALOG_EN) then
        ZO_Dialogs_ReleaseDialog(DIALOG_EN)
    end
    if ZO_Dialogs_IsShowing(DIALOG_BACK) then
        ZO_Dialogs_ReleaseDialog(DIALOG_BACK)
    end
    self._releasingDialog = false
    if preservePending then
        self._pendingPrompt = prevPending
    else
        self._pendingPrompt = nil
    end
end

function KRT.KLS:ScheduleTryShowPending()
    if not self._pendingPrompt then return end
    KRT.DebounceNextFrame(DEBOUNCE_KEY, function()
        self:TryShowPendingPrompt()
    end)
end

function KRT.KLS:TryShowPendingPrompt()
    local kind = self._pendingPrompt
    if not kind then return end

    local sv = self:SV()
    if not (self:IsActive() and sv and sv.enabled) then
        self._pendingPrompt = nil
        return
    end

    if not self:IsSafeToPrompt(kind) then
        return
    end

    local IM = KRT.InstanceMonitor
    local locType = IM.GetCurrentLocation()
    local zoneId = GetZoneId(GetUnitZoneIndex("player"))
    local curLang = GetCurrentLang()
    local enCode = self:GetEnglishCode()

    if kind == "EN" then
        if not sv.promptToEnglish or not self:IsManagedLocation(locType) or curLang == enCode or sv.dismissedZoneId == zoneId then
            self._pendingPrompt = nil
            return
        end
        local label = INSTANCE_LABELS[locType] or "Instance"
        self._pendingPrompt = nil
        self:Dbg("Showing EN prompt for " .. label)
        ZO_Dialogs_ShowDialog(DIALOG_EN, nil, { mainTextParams = { label, string.upper(enCode) } })
    elseif kind == "BACK" then
        local targetLang = self:GetReturnLang()
        if not sv.promptBack or not sv.swappedByKLS or self:IsManagedLocation(locType) or curLang ~= enCode or targetLang == "" or targetLang == enCode then
            self._pendingPrompt = nil
            return
        end
        self._pendingPrompt = nil
        self:Dbg("Showing restore prompt for " .. targetLang)
        ZO_Dialogs_ShowDialog(DIALOG_BACK, nil, { mainTextParams = { string.upper(targetLang) } })
    end
end

function KRT.KLS:ScheduleSwapBackTimer()
    self:CancelTimer("swapBack")
    local sv = self:SV()
    if not (self:IsActive() and sv and sv.enabled and sv.promptBack and sv.swappedByKLS) then return end

    local enCode = self:GetEnglishCode()
    local targetLang = self:GetReturnLang()
    if GetCurrentLang() ~= enCode or targetLang == "" or targetLang == enCode then return end

    local delaySec = math.max(0, math.floor((tonumber(sv.swapBackDelayMs) or DEFAULTS.kls.swapBackDelayMs) / 1000))
    if sv.swapBackDeadline == nil then
        sv.swapBackDeadline = GetTimeStamp() + delaySec
    end

    local remainingSec = sv.swapBackDeadline - GetTimeStamp()
    if remainingSec <= 0 then
        self._pendingPrompt = "BACK"
        self:TryShowPendingPrompt()
    else
        self:Dbg("Swap-back prompt scheduled in " .. tostring(remainingSec) .. "s")
        self:SetTimer("swapBack", remainingSec * 1000, function()
            self._pendingPrompt = "BACK"
            self:TryShowPendingPrompt()
        end)
    end
end

function KRT.KLS:EvaluateLocation(locType)
    local sv = self:SV()
    if not (self:IsActive() and sv and sv.enabled) then return end

    local IM = KRT.InstanceMonitor
    if locType == nil then
        locType = IM.GetCurrentLocation()
    end

    local zoneId = GetZoneId(GetUnitZoneIndex("player"))
    local curLang = GetCurrentLang()
    local enCode = self:GetEnglishCode()

    -- Clear state if the user manually changed language away from English
    if sv.swappedByKLS and curLang ~= enCode then
        sv.swappedByKLS = false
        sv.swapBackDeadline = nil
        self:CancelTimer("swapBack")
        if self._pendingPrompt == "BACK" then
            self._pendingPrompt = nil
        end
    end

    if sv.dismissedZoneId ~= nil and sv.dismissedZoneId ~= zoneId then
        sv.dismissedZoneId = nil
    end

    if self:IsManagedLocation(locType) then
        self:CancelTimer("swapBack")
        sv.swapBackDeadline = nil
        if self._pendingPrompt == "BACK" then
            self._pendingPrompt = nil
        end
        if ZO_Dialogs_IsShowing(DIALOG_BACK) then
            self:ReleaseOpenDialogs(false)
        end

        if sv.promptToEnglish and curLang ~= enCode and sv.dismissedZoneId ~= zoneId then
            self._pendingPrompt = "EN"
            self:CancelTimer("entryDelay")
            self:SetTimer("entryDelay", ENTRY_DELAY_MS, function()
                self:TryShowPendingPrompt()
            end)
        end
    else
        self:CancelTimer("entryDelay")
        if self._pendingPrompt == "EN" then
            self._pendingPrompt = nil
        end
        if ZO_Dialogs_IsShowing(DIALOG_EN) then
            self:ReleaseOpenDialogs(false)
        end

        if sv.swappedByKLS and sv.promptBack and curLang == enCode then
            local targetLang = self:GetReturnLang()
            if targetLang ~= "" and targetLang ~= enCode then
                self:ScheduleSwapBackTimer()
            end
        end
    end
end

function KRT.KLS:OnInitialize(sv)
    sv = sv or self:SV()
    if sv then
        -- Migrate legacy v1.4/v1.8 setting names
        if sv.promptToEnglishOnTrial ~= nil then
            sv.promptToEnglish = sv.promptToEnglishOnTrial
            sv.promptToEnglishOnTrial = nil
        end
        if sv.promptBackToRussian ~= nil then
            sv.promptBack = sv.promptBackToRussian
            sv.promptBackToRussian = nil
        end
    end

    if self._dialogsRegistered then return end
    self._dialogsRegistered = true

    local function OnEnDeclined()
        if self._releasingDialog then return end
        local curSV = self:SV()
        if curSV then
            curSV.dismissedZoneId = GetZoneId(GetUnitZoneIndex("player"))
        end
        self._pendingPrompt = nil
    end

    local function OnBackDeclined()
        if self._releasingDialog then return end
        local curSV = self:SV()
        if curSV then
            curSV.swappedByKLS = false
            curSV.swapBackDeadline = nil
        end
        self._pendingPrompt = nil
    end

    ZO_Dialogs_RegisterCustomDialog(DIALOG_EN, {
        title = { text = "Swap Language" },
        mainText = { text = "You entered a <<1>>. Switch game language to <<2>>?\n(This reloads the UI.)" },
        noChoiceCallback = OnEnDeclined,
        buttons = {
            [1] = {
                text = SI_DIALOG_YES,
                callback = function()
                    local curSV = self:SV()
                    if not curSV then return end
                    local curLang = GetCurrentLang()
                    local enCode = self:GetEnglishCode()
                    if curLang ~= enCode then
                        curSV.returnLang = curLang
                        curSV.swappedByKLS = true
                        curSV.swapBackDeadline = nil
                        curSV.dismissedZoneId = nil
                        self._pendingPrompt = nil
                        ApplyLanguage(enCode)
                    end
                end,
            },
            [2] = {
                text = SI_DIALOG_NO,
                callback = OnEnDeclined,
            },
        },
    })

    ZO_Dialogs_RegisterCustomDialog(DIALOG_BACK, {
        title = { text = "Restore Language" },
        mainText = { text = "Switch game language back to <<1>>?\n(This reloads the UI.)" },
        noChoiceCallback = OnBackDeclined,
        buttons = {
            [1] = {
                text = SI_DIALOG_YES,
                callback = function()
                    local curSV = self:SV()
                    if not curSV then return end
                    local targetLang = self:GetReturnLang()
                    curSV.swappedByKLS = false
                    curSV.swapBackDeadline = nil
                    self._pendingPrompt = nil
                    ApplyLanguage(targetLang)
                end,
            },
            [2] = {
                text = SI_DIALOG_NO,
                callback = OnBackDeclined,
            },
        },
    })
end

function KRT.KLS:OnActivate()
    local IM = KRT.InstanceMonitor
    if IM and IM.SubscribeLocation then
        self:TrackUnsubscriber("location", IM.SubscribeLocation("kls", function(locType, _, reason)
            if reason == "activated" then
                self:EvaluateLocation(locType)
            end
        end))
    end

    self:RegisterEvent(EVENT_PLAYER_DEACTIVATED, function()
        self:CancelTimer("entryDelay")
        self:CancelTimer("swapBack")
        self:ReleaseOpenDialogs(false)
    end)

    self:RegisterEvent(EVENT_PLAYER_COMBAT_STATE, function(_, inCombat)
        if inCombat then
            self:ReleaseOpenDialogs(true)
        else
            self:ScheduleTryShowPending()
        end
    end)

    self:RegisterEvent(EVENT_PLAYER_ALIVE, function()
        self:ScheduleTryShowPending()
    end)

    self:RegisterEvent(EVENT_CHATTER_END, function()
        self:ScheduleTryShowPending()
    end)

    local onSceneChanged = function(_, _, newState)
        if newState ~= SCENE_SHOWN then return end
        if SCENE_MANAGER:IsShowingBaseScene() then
            self:ScheduleTryShowPending()
        else
            self:ReleaseOpenDialogs(true)
        end
    end
    SCENE_MANAGER:RegisterCallback("SceneStateChanged", onSceneChanged)
    self:TrackUnsubscriber("sceneState", function()
        SCENE_MANAGER:UnregisterCallback("SceneStateChanged", onSceneChanged)
    end)

    local onDialogsHidden = function()
        self:ScheduleTryShowPending()
    end
    CALLBACK_MANAGER:RegisterCallback("AllDialogsHidden", onDialogsHidden)
    self:TrackUnsubscriber("allDialogsHidden", function()
        CALLBACK_MANAGER:UnregisterCallback("AllDialogsHidden", onDialogsHidden)
    end)

    self:EvaluateLocation()
end

function KRT.KLS:OnDeactivate()
    KRT.CancelDebounce(DEBOUNCE_KEY)
    self:ReleaseOpenDialogs(false)
end

function KRT.KLS:GetLAMSubmenu()
    return {
        type = "submenu",
        name = "Kwibus Language Swap",
        controls = {
            {
                type = "checkbox",
                name = "Enable Module",
                getFunc = function() return SV().enabled end,
                setFunc = function(v) self:SetEnabled(v) end,
                default = DEFAULTS.kls.enabled,
                width = "full",
            },
            {
                type = "checkbox",
                name = "Prompt to Swap to English on Instance Entry",
                getFunc = function() return SV().promptToEnglish end,
                setFunc = function(v)
                    SV().promptToEnglish = v
                    if not v and self._pendingPrompt == "EN" then
                        self._pendingPrompt = nil
                    end
                end,
                default = DEFAULTS.kls.promptToEnglish,
                width = "full",
                disabled = function() return not SV().enabled end,
            },
            {
                type = "checkbox",
                name = "Trials",
                getFunc = function() return SV().promptTrials end,
                setFunc = function(v) SV().promptTrials = v end,
                default = DEFAULTS.kls.promptTrials,
                width = "full",
                disabled = function() return not SV().enabled or not SV().promptToEnglish end,
            },
            {
                type = "checkbox",
                name = "Group Dungeons",
                getFunc = function() return SV().promptDungeons end,
                setFunc = function(v) SV().promptDungeons = v end,
                default = DEFAULTS.kls.promptDungeons,
                width = "full",
                disabled = function() return not SV().enabled or not SV().promptToEnglish end,
            },
            {
                type = "checkbox",
                name = "Arenas (incl. Infinite Archive)",
                getFunc = function() return SV().promptArenas end,
                setFunc = function(v) SV().promptArenas = v end,
                default = DEFAULTS.kls.promptArenas,
                width = "full",
                disabled = function() return not SV().enabled or not SV().promptToEnglish end,
            },
            {
                type = "checkbox",
                name = "Prompt to Restore Original Language After Leaving",
                tooltip = "Only prompts when KLS performed the switch to English.",
                getFunc = function() return SV().promptBack end,
                setFunc = function(v)
                    SV().promptBack = v
                    if not v then
                        self:CancelTimer("swapBack")
                        if self._pendingPrompt == "BACK" then
                            self._pendingPrompt = nil
                        end
                    end
                end,
                default = DEFAULTS.kls.promptBack,
                width = "full",
                disabled = function() return not SV().enabled end,
            },
            {
                type = "slider",
                name = "Swap-Back Delay (Seconds)",
                min = 5,
                max = 900,
                step = 5,
                getFunc = function() return math.floor((SV().swapBackDelayMs or DEFAULTS.kls.swapBackDelayMs) / 1000) end,
                setFunc = function(v)
                    local sv = SV()
                    sv.swapBackDelayMs = v * 1000
                    if sv.swapBackDeadline ~= nil then
                        local maxDeadline = GetTimeStamp() + v
                        if sv.swapBackDeadline > maxDeadline then
                            sv.swapBackDeadline = maxDeadline
                        end
                        self:ScheduleSwapBackTimer()
                    end
                end,
                default = math.floor(DEFAULTS.kls.swapBackDelayMs / 1000),
                width = "full",
                disabled = function() return not SV().enabled or not SV().promptBack end,
            },
            {
                type = "checkbox",
                name = "Enable Debug Logging",
                getFunc = function() return SV().debug end,
                setFunc = function(v) SV().debug = v end,
                default = DEFAULTS.kls.debug,
                width = "full",
                disabled = function() return not SV().enabled end,
            },
        },
    }
end

KRT.DefineModule(KRT.KLS)
