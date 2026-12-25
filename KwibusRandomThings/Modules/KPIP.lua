-- =========================================================
-- Kwibus Basegame HUD Movers (KPIP)
-- =========================================================
-- Makes base-game ESO HUD overlays repositionable, scalable,
-- and optionally hidden, cleanly restoring vanilla parents,
-- anchors, scales, and fragment visibility on disable.

KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

local HIDE_REASON = "KRT_KPIP"

local ELEMENT_SPECS = {
    {
        id = "prompt",
        name = "Player Interaction Prompt",
        description = "Targets |c00FFFFZO_PlayerToPlayerAreaPromptContainer|r (Hold to Interact, Resurrect, Group Invite, Trade, Duel).",
        defaultEnabled = true,
        defaultX = 0,
        defaultY = 220,
        width = 340,
        height = 68,
        minWidth = 240,
        minHeight = 56,
        previewText = "Player Interaction Prompt\n(Drag to Reposition)",
        resolveControl = function() return ZO_PlayerToPlayerAreaPromptContainer end,
        extraShowControls = function() return { ZO_PlayerToPlayerArea } end,
        hookObject = function() return ZO_PlayerToPlayer end,
        hookMethods = { "ApplyPlatformStyle" },
    },
    {
        id = "interact",
        name = "Interact Text (Reticle)",
        description = "Targets |c00FFFFZO_ReticleContainerInteract|r (Talk, Harvest, Loot, and Door prompts under the crosshair).",
        defaultEnabled = false,
        defaultX = 0,
        defaultY = 80,
        width = 260,
        height = 56,
        minWidth = 200,
        minHeight = 48,
        previewText = "Interact Text (Reticle)\n(Drag to Reposition)",
        resolveControl = function() return ZO_ReticleContainerInteract end,
        extraShowControls = function() return { ZO_ReticleContainer } end,
        hookObject = function() return ZO_Reticle end,
        hookMethods = { "ApplyPlatformStyle" },
    },
    {
        id = "xpBar",
        name = "Experience / Champion Bar",
        description = "Targets |c00FFFFZO_PlayerProgress|r (XP, Champion Point, and skill-line progress bar).",
        defaultEnabled = false,
        defaultX = 0,
        defaultY = -400,
        width = 375,
        height = 56,
        minWidth = 260,
        minHeight = 48,
        previewText = "Experience / Champion Bar\n(Drag to Reposition)",
        resolveControl = function() return ZO_PlayerProgress end,
        -- PlayerProgressBar class is local in ZOS source
        hookObject = function() return PLAYER_PROGRESS_BAR end,
        hookMethods = { "RefreshTemplate", "Show" },
    },
    {
        id = "objectiveMeter",
        name = "Objective & Resurrection Meter",
        description = "Targets |c00FFFFZO_ObjectiveCaptureMeter|r (Cyrodiil/Battleground capture meter and Trial revive counter).",
        defaultEnabled = false,
        defaultX = 0,
        defaultY = 300,
        width = 280,
        height = 56,
        minWidth = 220,
        minHeight = 48,
        previewText = "Objective & Resurrection Meter\n(Drag to Reposition)",
        resolveControl = function() return ZO_ObjectiveCaptureMeter end,
        extraShowControls = function() return { ZO_ObjectiveCapture } end,
        -- ZO_ObjectiveCaptureMeter class is local in ZOS source
        hookObject = function() return OBJECTIVE_CAPTURE_METER end,
        hookMethods = { "ApplyPlatformStyle", "ServerUpdate" },
    },
    {
        id = "bgScore",
        name = "Battleground Score",
        description = "Targets |c00FFFFZO_BattlegroundHUDFragmentTopLevel|r (Battleground match score, teams, and timer HUD).",
        defaultEnabled = false,
        defaultX = 0,
        defaultY = -420,
        width = 360,
        height = 72,
        minWidth = 240,
        minHeight = 56,
        previewText = "Battleground Score\n(Drag to Reposition)",
        resolveControl = function() return ZO_BattlegroundHUDFragmentTopLevel end,
        -- BattlegroundHUDFragment class is local in ZOS source
        hookObject = function() return BATTLEGROUND_HUD_FRAGMENT end,
        hookMethods = { "ApplyPlatformStyle", "Show" },
    },
    {
        id = "ram",
        name = "Siege Ram",
        description = "Targets |c00FFFFZO_RamTopLevel|r (Alliance War siege ram escorts and health bar).",
        defaultEnabled = false,
        defaultX = 0,
        defaultY = 280,
        width = 260,
        height = 64,
        minWidth = 200,
        minHeight = 48,
        previewText = "Siege Ram\n(Drag to Reposition)",
        resolveControl = function() return ZO_RamTopLevel end,
        hookObject = function() return ZO_Ram end,
        hookMethods = { "UpdateVisibility", "UpdateRam" },
    },
    {
        id = "tutorial",
        name = "Tutorials",
        description = "Targets |c00FFFFZO_TutorialBriefHudTip|r (brief HUD tutorial notifications).",
        defaultEnabled = false,
        defaultX = 0,
        defaultY = -240,
        width = 380,
        height = 96,
        minWidth = 240,
        minHeight = 64,
        previewText = "Tutorials (Brief HUD)\n(Drag to Reposition)",
        resolveControl = function()
            local handler = TUTORIAL_SYSTEM and TUTORIAL_SYSTEM.tutorialHandlers
                and TUTORIAL_SYSTEM.tutorialHandlers[TUTORIAL_TYPE_HUD_BRIEF]
            return ZO_TutorialBriefHudTip or (handler and handler.tutorial)
        end,
        extraShowControls = function() return { ZO_Tutorial } end,
        hookObject = function() return ZO_BriefHudTutorial end,
        hookMethods = { "DisplayTutorial", "OnDisplayTutorial" },
    },
    {
        id = "synergy",
        name = "Synergy Prompt",
        description = "Targets |c00FFFFZO_SynergyTopLevelContainer|r (combat synergy activation prompt).",
        defaultEnabled = false,
        defaultX = 0,
        defaultY = 140,
        width = 260,
        height = 56,
        minWidth = 200,
        minHeight = 48,
        previewText = "Synergy Prompt\n(Drag to Reposition)",
        resolveControl = function() return ZO_SynergyTopLevelContainer end,
        extraShowControls = function() return { ZO_SynergyTopLevel } end,
        hookObject = function() return ZO_Synergy end,
        hookMethods = { "OnSynergyAbilityChanged", "ApplyTextStyle" },
    },
    {
        id = "combatTips",
        name = "Active Combat Tips",
        description = "Targets |c00FFFFZO_ActiveCombatTipsTip|r (dodge, block, interrupt, and combat tips).",
        defaultEnabled = false,
        defaultX = 0,
        defaultY = 260,
        width = 320,
        height = 68,
        minWidth = 220,
        minHeight = 52,
        previewText = "Active Combat Tips\n(Drag to Reposition)",
        resolveControl = function() return ZO_ActiveCombatTipsTip end,
        extraShowControls = function() return { ZO_ActiveCombatTips } end,
        hookObject = function() return ZO_ActiveCombatTip end,
        hookMethods = { "ApplyStyle", "RefreshTip", "OnGamepadPreferredModeChanged", "OnDisplayActiveCombatTip" },
    },
    {
        id = "questTracker",
        name = "Quest Tracker",
        description = "Targets |c00FFFFZO_FocusedQuestTrackerPanel|r (tracked quest header and objectives). Also available in Edit HUD via Trackers -> Separated Trackers.",
        defaultEnabled = false,
        defaultX = 620,
        defaultY = -200,
        width = 360,
        height = 140,
        minWidth = 240,
        minHeight = 72,
        previewText = "Quest Tracker\n(Drag to Reposition)",
        resolveControl = function() return ZO_FocusedQuestTrackerPanel end,
        detachParent = function() return ZO_HUDTrackers end,
        onRestore = function() HUD_TRACKER_MANAGER:RefreshLayout() end,
        hookObject = function() return ZO_Tracker end,
        hookMethods = { "ApplyPlatformStyle", "Update", "InitialTrackingUpdate" },
    },
    {
        id = "goldenPursuits",
        name = "Golden Pursuits / Timed Activities",
        description = "Targets |c00FFFFZO_TimedActivityTracker_TL|r (Golden Pursuits / Promotional Events & Tamriel Tomes HUD tracker). Separate from the Quest Tracker.",
        defaultEnabled = false,
        supportsHide = true,
        getFragment = function() return TIMED_ACTIVITY_TRACKER_FRAGMENT end,
        defaultX = 620,
        defaultY = -60,
        width = 360,
        height = 110,
        minWidth = 240,
        minHeight = 64,
        previewText = "Golden Pursuits\n(Drag to Reposition)",
        resolveControl = function() return ZO_TimedActivityTracker_TL end,
        detachParent = function() return ZO_HUDTrackers end,
        onRestore = function() HUD_TRACKER_MANAGER:RefreshLayout() end,
        hookObject = function() return ZO_TimedActivityTracker end,
        hookMethods = { "ApplyPlatformStyle", "Update", "RefreshAnchors" },
    },
}

local ELEMENT_BY_ID = {}
local ELEMENT_DEFAULTS = {}
for i = 1, #ELEMENT_SPECS do
    local spec = ELEMENT_SPECS[i]
    ELEMENT_BY_ID[spec.id] = spec
    ELEMENT_DEFAULTS[spec.id] = {
        enabled = spec.defaultEnabled == true,
        hidden = false,
        offsetX = nil,
        offsetY = nil,
        enableReposition = false,
        scale = 1.0,
    }
end

local DEFAULTS = {
    kpip = {
        enabled = false,
        elements = ELEMENT_DEFAULTS,
    },
}

KRT.KPIP = {
    id = "kpip",
    tabName = "Basegame HUD",
    defaults = DEFAULTS.kpip,
    ELEMENT_SPECS = ELEMENT_SPECS,

    overlays = {},
    overlay = nil,

    _originals = {},
    _hookedControls = {},
    _hookedMethods = {},
}

KRT.DefineModule(KRT.KPIP)

-- =========================================================
-- Helpers & SavedVariables
-- =========================================================

local function ClampScale(val)
    return zo_clamp(tonumber(val) or 1.0, 0.5, 2.0)
end

function KRT.KPIP:GetElementSpec(elementId)
    return ELEMENT_BY_ID[elementId or "prompt"]
end

function KRT.KPIP:GetElementSV(elementId)
    elementId = elementId or "prompt"
    local sv = self:SV()
    if not sv then return nil end
    if type(sv.elements) ~= "table" then
        sv.elements = KRT.DeepCopy(ELEMENT_DEFAULTS)
    end
    local elemSV = sv.elements[elementId]
    if type(elemSV) ~= "table" then
        elemSV = KRT.DeepCopy(ELEMENT_DEFAULTS[elementId] or {
            enabled = false,
            hidden = false,
            offsetX = nil,
            offsetY = nil,
            enableReposition = false,
            scale = 1.0,
        })
        sv.elements[elementId] = elemSV
    elseif elemSV.hidden == nil then
        elemSV.hidden = false
    end
    return elemSV
end

function KRT.KPIP:MigrateLegacyPromptSV(sv)
    if type(sv) ~= "table" then return end
    local promptSV = self:GetElementSV("prompt")
    if not promptSV then return end

    if sv.offsetX ~= nil and promptSV.offsetX == nil then
        promptSV.offsetX = sv.offsetX
    end
    if sv.offsetY ~= nil and promptSV.offsetY == nil then
        promptSV.offsetY = sv.offsetY
    end
    if sv.scale ~= nil and (promptSV.scale == nil or promptSV.scale == 1.0) then
        promptSV.scale = sv.scale
    end
    if sv.enableReposition ~= nil then
        promptSV.enableReposition = (sv.enableReposition == true)
    end

    sv.offsetX = nil
    sv.offsetY = nil
    sv.scale = nil
    sv.enableReposition = nil
end

function KRT.KPIP:IsElementActive(elementId)
    if not self:IsActive() then return false end
    local elemSV = self:GetElementSV(elementId)
    return (elemSV and elemSV.enabled == true) == true
end

function KRT.KPIP:IsElementHidden(elementId)
    if not self:IsActive() then return false end
    local spec = self:GetElementSpec(elementId)
    if not (spec and spec.supportsHide) then return false end
    local elemSV = self:GetElementSV(elementId)
    return (elemSV and elemSV.hidden == true) == true
end

local function IsValidControl(control)
    return control ~= nil
        and (type(control) == "userdata" or type(control) == "table")
        and type(control.SetAnchor) == "function"
        and type(control.GetAnchor) == "function"
        and type(control.SetHandler) == "function"
        and type(control.GetHandler) == "function"
end

function KRT.KPIP:GetTargetControl(elementId)
    local spec = self:GetElementSpec(elementId)
    if not (spec and spec.resolveControl) then return nil end
    local ctrl = spec.resolveControl()
    if not IsValidControl(ctrl) then return nil end
    return ctrl
end

-- =========================================================
-- Original Anchor & Scale Capture / Restore
-- =========================================================

function KRT.KPIP:CaptureOriginalLayout(elementId, target)
    elementId = elementId or "prompt"
    if self._originals[elementId] or not target then return end

    local anchors = {}
    for idx = 0, 1 do
        local isValid, point, relativeTo, relativePoint, offsetX, offsetY, constraints = target:GetAnchor(idx)
        if isValid then
            table.insert(anchors, {
                point = point,
                relativeTo = relativeTo,
                relativePoint = relativePoint,
                offsetX = offsetX or 0,
                offsetY = offsetY or 0,
                constraints = constraints,
            })
        end
    end

    self._originals[elementId] = {
        anchors = anchors,
        scale = target:GetScale(),
        parent = target:GetParent(),
    }
end

function KRT.KPIP:EnsureSeededPosition(elementId)
    elementId = elementId or "prompt"
    local spec = self:GetElementSpec(elementId)
    local elemSV = self:GetElementSV(elementId)
    if not (spec and elemSV) then return end
    if elemSV.offsetX ~= nil and elemSV.offsetY ~= nil then return end

    local target = self:GetTargetControl(elementId)
    local dx, dy = spec.defaultX or 0, spec.defaultY or 0

    if target then
        local cx, cy = target:GetCenter()
        local rcx, rcy = GuiRoot:GetCenter()
        if cx ~= 0 or cy ~= 0 then
            dx = zo_round(cx - rcx)
            dy = zo_round(cy - rcy)
        end
    end

    if elemSV.offsetX == nil then elemSV.offsetX = dx end
    if elemSV.offsetY == nil then elemSV.offsetY = dy end

    local overlay = self.overlays[elementId]
    if overlay then
        overlay:ApplyAnchor()
    end
end

function KRT.KPIP:ApplyElementLayout(elementId)
    elementId = elementId or "prompt"
    if not self:IsElementActive(elementId) then return end

    local spec = self:GetElementSpec(elementId)
    local target = self:GetTargetControl(elementId)
    if not target then return end

    self:CaptureOriginalLayout(elementId, target)

    if spec and spec.detachParent then
        local detachedParent = spec.detachParent()
        if detachedParent and target:GetParent() ~= detachedParent then
            target:SetParent(detachedParent)
        end
    end

    local elemSV = self:GetElementSV(elementId)
    target:SetScale(ClampScale(elemSV and elemSV.scale))

    if elemSV and elemSV.offsetX ~= nil and elemSV.offsetY ~= nil then
        target:ClearAnchors()
        target:SetAnchor(CENTER, GuiRoot, CENTER, elemSV.offsetX, elemSV.offsetY)
    end

    local overlay = self.overlays[elementId]
    if overlay and overlay:IsRepositioning() then
        overlay:ApplyStyle()
    end
end

local function RestoreParentAnchorsScale(orig, target)
    if orig.parent and target:GetParent() ~= orig.parent then
        target:SetParent(orig.parent)
    end

    if #orig.anchors > 0 then
        target:ClearAnchors()
        for i = 1, #orig.anchors do
            local a = orig.anchors[i]
            if a.constraints ~= nil then
                target:SetAnchor(a.point, a.relativeTo, a.relativePoint, a.offsetX, a.offsetY, a.constraints)
            else
                target:SetAnchor(a.point, a.relativeTo, a.relativePoint, a.offsetX, a.offsetY)
            end
        end
    end

    if orig.scale ~= nil then
        target:SetScale(orig.scale)
    end
end

function KRT.KPIP:RestoreElementLayout(elementId)
    elementId = elementId or "prompt"
    local orig = self._originals[elementId]
    if not orig then return end

    local spec = self:GetElementSpec(elementId)
    local target = self:GetTargetControl(elementId)
    if not target then return end

    RestoreParentAnchorsScale(orig, target)

    if spec and spec.onRestore then
        spec.onRestore(target)
    end

    if self:IsElementHidden(elementId) then
        self:ApplyElementVisibility(elementId)
    end
end

function KRT.KPIP:ApplyElementVisibility(elementId)
    elementId = elementId or "prompt"
    if not self:IsElementHidden(elementId) then return end

    local spec = self:GetElementSpec(elementId)
    local frag = spec and spec.getFragment and spec.getFragment() or nil
    if frag then
        frag:SetHiddenForReason(HIDE_REASON, true)
    end
end

function KRT.KPIP:RestoreElementVisibility(elementId)
    elementId = elementId or "prompt"
    local spec = self:GetElementSpec(elementId)
    local frag = spec and spec.getFragment and spec.getFragment() or nil
    if frag then
        frag:SetHiddenForReason(HIDE_REASON, false)
    end

    if spec and spec.onRestore then
        local target = self:GetTargetControl(elementId)
        if target then
            spec.onRestore(target)
        end
    end

    if self:IsElementActive(elementId) then
        self:ApplyElementLayout(elementId)
    end
end

function KRT.KPIP:ApplyAllActiveLayouts()
    for i = 1, #ELEMENT_SPECS do
        local id = ELEMENT_SPECS[i].id
        if self:IsElementActive(id) then
            self:EnsureSeededPosition(id)
            self:ApplyElementLayout(id)
        end
        if self:IsElementHidden(id) then
            self:ApplyElementVisibility(id)
        end
    end
end

function KRT.KPIP:RestoreAllLayouts()
    for i = 1, #ELEMENT_SPECS do
        local spec = ELEMENT_SPECS[i]
        local id = spec.id
        local orig = self._originals[id]
        if orig then
            local target = self:GetTargetControl(id)
            if target then
                RestoreParentAnchorsScale(orig, target)
                if spec.onRestore then
                    spec.onRestore(target)
                end
            end
        end
        if spec.supportsHide and spec.getFragment then
            local frag = spec.getFragment()
            if frag then
                frag:SetHiddenForReason(HIDE_REASON, false)
            end
        end
    end
end

-- Backwards-compatible single-prompt aliases
function KRT.KPIP:ApplyPromptLayout()
    self:ApplyElementLayout("prompt")
end

function KRT.KPIP:RestoreOriginalLayout()
    self:RestoreElementLayout("prompt")
end

-- =========================================================
-- Preview / Drag Overlays (Lazy)
-- =========================================================

function KRT.KPIP:EnsureOverlay(elementId)
    elementId = elementId or "prompt"
    if self.overlays[elementId] then
        return self.overlays[elementId]
    end

    local spec = self:GetElementSpec(elementId)
    if not spec then return nil end

    local moduleRef = self
    local baseName = (elementId == "prompt") and "KwibusPlayerPrompt_UI" or ("KwibusHudMover_" .. elementId .. "_UI")

    local overlay = KRT.CreateTextOverlay({
        mod = self,
        name = baseName,
        labelName = baseName .. "_Label",
        getSV = function() return moduleRef:GetElementSV(elementId) end,
        svKeys = {
            x = "offsetX",
            y = "offsetY",
            reposition = "enableReposition",
            scale = "scale",
        },
        font = "ZoFontWinH3",
        anchorMode = "CENTER",
        defaultX = spec.defaultX or 0,
        defaultY = spec.defaultY or 0,
        width = spec.width or 280,
        height = spec.height or 60,
        minWidth = spec.minWidth or 200,
        minHeight = spec.minHeight or 48,
        minScale = 0.5,
        maxScale = 2.0,
        defaultScale = 1.0,
        drawLevel = 999,
        dragBackdrop = {
            name = baseName .. "_DragBG",
            centerColor = { 0, 0.4, 0.8, 0.35 },
            edgeColor = { 0.2, 0.7, 1.0, 0.9 },
            edgeSize = 1,
        },
        repositionPlaceholder = {
            text = spec.previewText or (spec.name .. "\n(Drag to Reposition)"),
            color = { 0.35, 0.9, 1.0, 1.0 },
        },
        sceneFragment = {
            type = "hudFade",
            scenes = { "hud", "hudui" },
        },
        onDragStop = function()
            moduleRef:ApplyElementLayout(elementId)
        end,
        onRepositionChanged = function(isRepositioning)
            if isRepositioning then
                moduleRef:EnsureSeededPosition(elementId)
                moduleRef:ApplyElementLayout(elementId)
            else
                local ov = moduleRef.overlays[elementId]
                if ov then
                    ov:Hide(true)
                end
            end
        end,
        enabled = self:IsElementActive(elementId),
    })

    overlay:SyncSceneFragments({ show = false })
    self.overlays[elementId] = overlay
    if elementId == "prompt" then
        self.overlay = overlay
    end
    return overlay
end

function KRT.KPIP:SetElementEnabled(elementId, enabled)
    local elemSV = self:GetElementSV(elementId)
    if elemSV then
        elemSV.enabled = (enabled == true)
    end

    if not self:IsActive() then
        local overlay = self.overlays[elementId]
        if overlay then
            overlay:SetEnabled(false)
        end
        return
    end

    if elemSV and elemSV.enabled then
        self:EnsureSeededPosition(elementId)
        if elemSV.enableReposition then
            local overlay = self:EnsureOverlay(elementId)
            overlay:ApplyAnchor()
            overlay:SetEnabled(true)
        elseif self.overlays[elementId] then
            self.overlays[elementId]:ApplyAnchor()
            self.overlays[elementId]:SetEnabled(true)
            self.overlays[elementId]:Hide(true)
        end
        self:ApplyElementLayout(elementId)
    else
        self:RestoreElementLayout(elementId)
        local overlay = self.overlays[elementId]
        if overlay then
            overlay:SetEnabled(false)
        end
    end
end

function KRT.KPIP:SetElementHidden(elementId, hidden)
    local elemSV = self:GetElementSV(elementId)
    if elemSV then
        elemSV.hidden = (hidden == true)
    end

    if not self:IsActive() then return end

    if elemSV and elemSV.hidden then
        self:ApplyElementVisibility(elementId)
    else
        self:RestoreElementVisibility(elementId)
    end
end

function KRT.KPIP:SetAllActiveRepositioning(reposition)
    local flag = (reposition == true)
    for i = 1, #ELEMENT_SPECS do
        local id = ELEMENT_SPECS[i].id
        local elemSV = self:GetElementSV(id)
        if elemSV and elemSV.enabled then
            if flag then
                local overlay = self:EnsureOverlay(id)
                overlay:SetEnabled(true)
                overlay:SetRepositioning(true)
            elseif self.overlays[id] then
                self.overlays[id]:SetRepositioning(false)
            elseif elemSV.enableReposition then
                elemSV.enableReposition = false
            end
        end
    end
end

-- =========================================================
-- Base-Game Class & Control Hooks
-- =========================================================

local function InstallShowHook(hookedMap, control, callback)
    if not IsValidControl(control) or hookedMap[control] then return end
    hookedMap[control] = true
    ZO_PostHookHandler(control, "OnShow", callback)
end

local function InstallMethodHooks(hookedMethods, id, obj, methods, callback)
    if not obj or not methods then return end
    for j = 1, #methods do
        local methodName = methods[j]
        local hookKey = id .. "::" .. methodName
        if not hookedMethods[hookKey] and type(obj[methodName]) == "function" then
            hookedMethods[hookKey] = true
            SecurePostHook(obj, methodName, callback)
        end
    end
end

function KRT.KPIP:InstallHooks()
    for i = 1, #ELEMENT_SPECS do
        local spec = ELEMENT_SPECS[i]
        local id = spec.id

        local function OnElementTrigger()
            if self:IsElementActive(id) then
                self:ApplyElementLayout(id)
            end
            if self:IsElementHidden(id) then
                self:ApplyElementVisibility(id)
            end
        end

        local target = self:GetTargetControl(id)
        InstallShowHook(self._hookedControls, target, OnElementTrigger)

        if spec.extraShowControls then
            local extras = spec.extraShowControls()
            if type(extras) == "table" then
                for j = 1, #extras do
                    InstallShowHook(self._hookedControls, extras[j], OnElementTrigger)
                end
            end
        end

        if spec.hookObject and spec.hookMethods then
            InstallMethodHooks(self._hookedMethods, id, spec.hookObject(), spec.hookMethods, OnElementTrigger)
        end
    end

    -- Hook ZO_HUDTracker_Manager once for both Quest Tracker and Golden Pursuits
    InstallMethodHooks(
        self._hookedMethods,
        "hudTrackerManager",
        ZO_HUDTracker_Manager,
        { "RefreshLayout", "OnAnchorStateChanged" },
        function()
            if not self:IsActive() then return end
            for _, id in ipairs({ "questTracker", "goldenPursuits" }) do
                if self:IsElementActive(id) then
                    self:ApplyElementLayout(id)
                end
                if self:IsElementHidden(id) then
                    self:ApplyElementVisibility(id)
                end
            end
        end
    )
end

-- =========================================================
-- Lifecycle
-- =========================================================

function KRT.KPIP:OnInitialize(sv)
    self:MigrateLegacyPromptSV(sv)

    for i = 1, #ELEMENT_SPECS do
        local id = ELEMENT_SPECS[i].id
        local target = self:GetTargetControl(id)
        if target then
            self:CaptureOriginalLayout(id, target)
        end
    end
end

function KRT.KPIP:OnActivate()
    self:InstallHooks()

    for i = 1, #ELEMENT_SPECS do
        local id = ELEMENT_SPECS[i].id
        local elemSV = self:GetElementSV(id)
        if elemSV and elemSV.enabled then
            self:EnsureSeededPosition(id)
            if elemSV.enableReposition then
                local overlay = self:EnsureOverlay(id)
                overlay:ApplyAnchor()
                overlay:SetEnabled(true)
            elseif self.overlays[id] then
                self.overlays[id]:ApplyAnchor()
                self.overlays[id]:SetEnabled(true)
                self.overlays[id]:Hide(true)
            end
            self:ApplyElementLayout(id)
        elseif self.overlays[id] then
            self.overlays[id]:SetEnabled(false)
        end
        if elemSV and elemSV.hidden then
            self:ApplyElementVisibility(id)
        end
    end

    self:RegisterEvent(EVENT_PLAYER_ACTIVATED, function()
        self:ApplyAllActiveLayouts()
    end)

    self:RegisterEvent(EVENT_GAMEPAD_PREFERRED_MODE_CHANGED, function()
        KRT.DebounceNextFrame("KPIP_ApplyLayout", function()
            if self:IsActive() then
                self:ApplyAllActiveLayouts()
            end
        end)
    end)

    local onPropagate = function()
        if self:IsActive() then
            self:ApplyAllActiveLayouts()
        end
    end
    HUD_MANAGER:RegisterCallback("PropagateSettings", onPropagate)
    self:TrackUnsubscriber("hudPropagate", function()
        HUD_MANAGER:UnregisterCallback("PropagateSettings", onPropagate)
    end)
end

function KRT.KPIP:OnDeactivate()
    KRT.CancelDebounce("KPIP_ApplyLayout")
    self:RestoreAllLayouts()

    for i = 1, #ELEMENT_SPECS do
        local overlay = self.overlays[ELEMENT_SPECS[i].id]
        if overlay then
            overlay:SetEnabled(false)
        end
    end
end

-- =========================================================
-- Settings Menu (LibAddonMenu)
-- =========================================================

function KRT.KPIP:GetLAMSubmenu()
    local controls = {
        {
            type = "checkbox",
            name = "Enable Module",
            tooltip = "Enables repositioning, scaling, and hiding for base-game HUD overlays. Disabling restores all original positions, scales, and visibility.",
            getFunc = function() return self:IsEnabled() end,
            setFunc = function(v) self:SetEnabled(v) end,
            default = DEFAULTS.kpip.enabled,
            width = "full",
        },
        {
            type = "description",
            text = "Enable individual HUD elements below to customize position and scale (use |c00FFFFEnable Repositioning (Drag)|r or Unlock All Enabled to drag them).",
        },
        {
            type = "button",
            name = "Unlock All Enabled",
            tooltip = "Shows the drag preview boxes for all enabled HUD elements so you can position them together.",
            func = function() self:SetAllActiveRepositioning(true) end,
            width = "half",
            disabled = function() return not self:IsEnabled() end,
        },
        {
            type = "button",
            name = "Lock All",
            tooltip = "Hides all drag preview boxes.",
            func = function() self:SetAllActiveRepositioning(false) end,
            width = "half",
            disabled = function() return not self:IsEnabled() end,
        },
    }

    for i = 1, #ELEMENT_SPECS do
        local spec = ELEMENT_SPECS[i]
        local id = spec.id
        local subControls = {
            {
                type = "checkbox",
                name = "Enable Custom Position",
                tooltip = "Overrides the base-game position and scale for " .. spec.name .. ". Turn off to restore its default ESO position.",
                getFunc = function()
                    local elemSV = self:GetElementSV(id)
                    return (elemSV and elemSV.enabled) == true
                end,
                setFunc = function(v)
                    self:SetElementEnabled(id, v)
                end,
                default = spec.defaultEnabled == true,
                width = "full",
                disabled = function() return not self:IsEnabled() end,
            },
        }

        if spec.supportsHide then
            subControls[#subControls + 1] = {
                type = "checkbox",
                name = "Hide UI Element",
                tooltip = "Completely hides " .. spec.name .. " on screen (works independently of Custom Position). Turn off to restore.",
                getFunc = function()
                    local elemSV = self:GetElementSV(id)
                    return (elemSV and elemSV.hidden) == true
                end,
                setFunc = function(v)
                    self:SetElementHidden(id, v)
                end,
                default = false,
                width = "full",
                disabled = function() return not self:IsEnabled() end,
            }
        end

        subControls[#subControls + 1] = {
            type = "description",
            text = spec.description,
        }

        local isElementDisabled = function()
            if not self:IsEnabled() then return true end
            local elemSV = self:GetElementSV(id)
            return not (elemSV and elemSV.enabled)
        end

        KRT.Overlay.AppendPositionLAMControls(subControls, {
            getSV = function() return self:GetElementSV(id) end,
            getOverlay = function()
                local ov = self:EnsureOverlay(id)
                ov:SetEnabled(self:IsElementActive(id))
                return ov
            end,
            repositionName = "Enable Repositioning (Drag)",
            repositionTooltip = "Shows a movable preview box for " .. spec.name .. " on screen.",
            disabled = isElementDisabled,
            onReset = function()
                self:EnsureSeededPosition(id)
                self:ApplyElementLayout(id)
            end,
        })

        subControls[#subControls + 1] = {
            type = "slider",
            name = "Scale (%)",
            tooltip = "Adjusts the scale of " .. spec.name .. ".",
            min = 50,
            max = 200,
            step = 5,
            getFunc = function()
                local elemSV = self:GetElementSV(id)
                return math.floor(ClampScale(elemSV and elemSV.scale) * 100 + 0.5)
            end,
            setFunc = function(v)
                local elemSV = self:GetElementSV(id)
                if elemSV then
                    elemSV.scale = ClampScale((tonumber(v) or 100) / 100.0)
                    self:ApplyElementLayout(id)
                end
            end,
            default = 100,
            width = "full",
            disabled = isElementDisabled,
        }

        controls[#controls + 1] = {
            type = "submenu",
            name = spec.name,
            controls = subControls,
        }
    end

    return {
        type = "submenu",
        name = "Basegame HUD",
        controls = controls,
    }
end
