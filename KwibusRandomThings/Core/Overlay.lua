-- =========================================================
-- KwibusRandomThings Core: Overlay / MovableFrame Module
-- =========================================================
-- Reusable abstraction for movable ESO top-level frames,
-- scene-fragment management, lazy LAM position controls, and
-- auto-sized text overlays.
-- =========================================================

KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings
KRT.Overlay = KRT.Overlay or {}

-- =========================================================
-- Internal Helpers
-- =========================================================

local function UnpackColor(c, defR, defG, defB, defA)
    defR = defR or 1
    defG = defG or 1
    defB = defB or 1
    defA = defA or 1
    if type(c) ~= "table" then
        return defR, defG, defB, defA
    end
    local r = (c.r ~= nil) and c.r or ((c[1] ~= nil) and c[1] or defR)
    local g = (c.g ~= nil) and c.g or ((c[2] ~= nil) and c[2] or defG)
    local b = (c.b ~= nil) and c.b or ((c[3] ~= nil) and c[3] or defB)
    local a = (c.a ~= nil) and c.a or ((c[4] ~= nil) and c[4] or defA)
    return r, g, b, a
end

local function GetSceneByName(name)
    if name == "hud" then
        return HUD_SCENE
    elseif name == "hudui" then
        return HUD_UI_SCENE
    end
    return SCENE_MANAGER:GetScene(name)
end

local function AddFragmentIdempotent(scene, fragment)
    if not (scene and fragment) then return end
    if not scene:HasFragment(fragment) then
        scene:AddFragment(fragment)
    end
end

local function RemoveFragmentIdempotent(scene, fragment)
    if not (scene and fragment) then return end
    if scene:HasFragment(fragment) then
        scene:RemoveFragment(fragment)
    end
end

local function ResolveWrapMode(wrapMode)
    if wrapMode == nil then return nil end
    if type(wrapMode) == "number" then
        return wrapMode
    end
    if type(wrapMode) == "string" then
        local lower = string.lower(wrapMode)
        if lower == "ellipsis" then
            return TEXT_WRAP_MODE_ELLIPSIS
        elseif lower == "truncate" then
            return TEXT_WRAP_MODE_TRUNCATE
        end
    end
    return nil
end

local function ResolveAlignment(side)
    if type(side) == "number" then
        return side
    end
    local lower = type(side) == "string" and string.lower(side) or "center"
    if lower == "left" then
        return TEXT_ALIGN_LEFT
    elseif lower == "right" then
        return TEXT_ALIGN_RIGHT
    end
    return TEXT_ALIGN_CENTER
end

-- =========================================================
-- Lazy LAM Position Controls Helper
-- =========================================================

-- Builds reposition checkbox + horizontal/vertical reset buttons without
-- instantiating the underlying TopLevelWindow until the user interacts.
function KRT.Overlay.AppendPositionLAMControls(controls, opts)
    controls = controls or {}
    opts = opts or {}

    local rawKeys = opts.svKeys or {}
    local repositionKey = (rawKeys.reposition == nil) and "enableReposition" or rawKeys.reposition
    local alwaysMovable = (opts.alwaysMovable == true)
    local includeReposition = (opts.includeReposition ~= false)

    local function GetSV()
        if type(opts.getSV) == "function" then
            return opts.getSV()
        end
        return nil
    end

    local function GetOverlay()
        if type(opts.getOverlay) == "function" then
            return opts.getOverlay()
        end
        return opts.overlay
    end

    local function BaseDisabled()
        if type(opts.disabled) == "function" then
            return opts.disabled() == true
        elseif type(opts.disabled) == "boolean" then
            return opts.disabled
        end
        local sv = GetSV()
        if sv and sv.enabled ~= nil then
            return not sv.enabled
        end
        return false
    end

    local repositionDisabled
    if opts.repositionDisabled ~= nil then
        repositionDisabled = opts.repositionDisabled
    elseif opts.disabled ~= nil then
        repositionDisabled = opts.disabled
    else
        repositionDisabled = BaseDisabled
    end

    local requireRepositionForReset
    if opts.requireRepositionForReset ~= nil then
        requireRepositionForReset = (opts.requireRepositionForReset == true)
    else
        requireRepositionForReset = (includeReposition and not alwaysMovable)
    end

    local resetDisabled
    if opts.resetDisabled ~= nil then
        resetDisabled = opts.resetDisabled
    else
        resetDisabled = function()
            if BaseDisabled() then return true end
            if requireRepositionForReset then
                local sv = GetSV()
                if sv and repositionKey then
                    return not sv[repositionKey]
                end
                local ov = opts.overlay
                return not (ov and ov:IsRepositioning())
            end
            return false
        end
    end

    if includeReposition then
        controls[#controls + 1] = {
            type = "checkbox",
            name = opts.repositionName or opts.name or "Enable Repositioning (Drag)",
            tooltip = opts.repositionTooltip or opts.tooltip or "Allows you to drag and reposition the overlay.",
            getFunc = function()
                local sv = GetSV()
                if sv and repositionKey then
                    return sv[repositionKey] == true
                end
                local ov = opts.overlay
                return (ov and ov:IsRepositioning()) == true
            end,
            setFunc = function(val)
                local flag = (val == true)
                local sv = GetSV()
                if sv and repositionKey then
                    sv[repositionKey] = flag
                end
                if type(opts.onRepositionSet) == "function" then
                    opts.onRepositionSet(flag)
                else
                    local ov = GetOverlay()
                    if ov then
                        ov:SetRepositioning(flag)
                    end
                end
            end,
            default = (opts.repositionDefault ~= nil) and opts.repositionDefault or ((opts.default ~= nil) and opts.default or false),
            width = "full",
            disabled = repositionDisabled,
        }
    end

    controls[#controls + 1] = {
        type = "button",
        name = opts.resetHorizontalName or "Reset Horizontal Position",
        tooltip = opts.resetHorizontalTooltip,
        func = function()
            local ov = GetOverlay()
            if ov then
                ov:ResetHorizontal()
            end
            if type(opts.onReset) == "function" then
                opts.onReset("horizontal")
            end
        end,
        width = "half",
        disabled = resetDisabled,
    }

    controls[#controls + 1] = {
        type = "button",
        name = opts.resetVerticalName or "Reset Vertical Position",
        tooltip = opts.resetVerticalTooltip,
        func = function()
            local ov = GetOverlay()
            if ov then
                ov:ResetVertical()
            end
            if type(opts.onReset) == "function" then
                opts.onReset("vertical")
            end
        end,
        width = "half",
        disabled = resetDisabled,
    }

    return controls
end

-- =========================================================
-- MovableFrame (ZO_Object subclass)
-- =========================================================

local MovableFrame = ZO_Object:Subclass()

function MovableFrame:New(spec)
    local obj = ZO_Object.New(self)
    obj:Initialize(spec)
    return obj
end

function MovableFrame:Initialize(spec)
    spec = spec or {}
    self._spec = spec

    local rawKeys = spec.svKeys or {}
    self.svKeys = {
        x = (rawKeys.x == nil) and "offsetX" or rawKeys.x,
        y = (rawKeys.y == nil) and "offsetY" or rawKeys.y,
        reposition = (rawKeys.reposition == nil) and "enableReposition" or rawKeys.reposition,
        scale = rawKeys.scale,
    }

    self.anchorMode = spec.anchorMode or "CENTER"
    self._defaultX = spec.defaultX
    self._defaultY = spec.defaultY
    if self.anchorMode == "CENTER" then
        if self._defaultX == nil then self._defaultX = 0 end
        if self._defaultY == nil then self._defaultY = 0 end
    end

    self._alwaysMovable = (spec.alwaysMovable == true)
    self._dragTarget = spec.dragTarget or "tlw"
    self._clampedToScreen = (spec.clampedToScreen ~= false)

    local fragCfg = spec.sceneFragment
    self._fragCfg = fragCfg
    self._fragType = fragCfg and (fragCfg.type or "hudFade") or nil
    self._fragScenes = fragCfg and (fragCfg.scenes or { "hud", "hudui" }) or nil
    self._fragMenuScenes = fragCfg and fragCfg.menuScenes or nil

    if spec.detachFragmentOnReposition ~= nil then
        self._detachFragmentOnReposition = (spec.detachFragmentOnReposition == true)
    else
        self._detachFragmentOnReposition = (self._fragType == "hudFade")
    end

    local reused = false
    local control = spec.name and WINDOW_MANAGER:GetControlByName(spec.name) or nil
    if control then
        reused = true
    else
        control = WINDOW_MANAGER:CreateTopLevelWindow(spec.name)
    end

    if spec.width ~= nil or spec.height ~= nil then
        control:SetDimensions(spec.width or 120, spec.height or 40)
    elseif not reused then
        control:SetDimensions(120, 40)
    end

    control:SetClampedToScreen(self._clampedToScreen)
    if spec.drawTier ~= nil then control:SetDrawTier(spec.drawTier) end
    if spec.drawLayer ~= nil then control:SetDrawLayer(spec.drawLayer) end
    if spec.drawLevel ~= nil then control:SetDrawLevel(spec.drawLevel) end
    control:SetHidden(true)

    local dragBG = nil
    if spec.dragBackdrop then
        local bgCfg = (type(spec.dragBackdrop) == "table") and spec.dragBackdrop or {}
        local bgName = bgCfg.name or (spec.name and (spec.name .. "_DragBG") or nil)
        local bgReused = false
        local existingBG = bgName and WINDOW_MANAGER:GetControlByName(bgName) or nil
        if existingBG then
            dragBG = existingBG
            bgReused = true
        else
            dragBG = WINDOW_MANAGER:CreateControl(bgName, control, CT_BACKDROP)
        end
        if not bgReused then
            dragBG:SetAnchorFill(control)
        end
        dragBG:SetMouseEnabled(false)
        if bgCfg.centerColor ~= nil or not bgReused then
            dragBG:SetCenterColor(UnpackColor(bgCfg.centerColor, 0, 0, 0, 0.4))
        end
        if bgCfg.edgeColor ~= nil or not bgReused then
            dragBG:SetEdgeColor(UnpackColor(bgCfg.edgeColor, 1, 1, 1, 0.7))
        end
        if bgCfg.edgeSize ~= nil or not bgReused then
            dragBG:SetEdgeTexture("", 1, 1, bgCfg.edgeSize or 1)
        end
        dragBG:SetHidden(true)
    end

    self.name = spec.name
    self.control = control
    self.dragBG = dragBG
    self.fragment = nil
    self._dragControl = spec.dragControl
    self._hiddenReasons = {}
    self._lastFragmentShow = true
    self._lastFragmentIncludeMenus = false
    self._hasSyncedFragments = false
    self._repositioning = false
    self._savedDuringStop = false

    local initSV = self:_GetSV()
    if spec.enabled ~= nil then
        self._enabled = (spec.enabled == true)
    elseif initSV and initSV.enabled ~= nil then
        self._enabled = (initSV.enabled == true)
    else
        self._enabled = true
    end

    self._onMoveStop = function()
        self._savedDuringStop = true
        self:_SavePosition()
    end

    self._onChildMouseDown = function(_, button)
        if button ~= nil and button ~= MOUSE_BUTTON_INDEX_LEFT then return end
        self.control:StartMoving()
    end

    self._onChildMouseUp = function(_, button)
        if button ~= nil and button ~= MOUSE_BUTTON_INDEX_LEFT then return end
        self._savedDuringStop = false
        self.control:StopMovingOrResizing()
        if not self._savedDuringStop then
            self:_SavePosition()
        end
    end

    if self._alwaysMovable and self._enabled then
        control:SetMovable(true)
        control:SetMouseEnabled(true)
        control:SetHandler("OnMoveStop", self._onMoveStop)
    else
        control:SetMovable(false)
        control:SetMouseEnabled(false)
    end
    self:ApplyAnchor()
end

function MovableFrame:_GetSV()
    if type(self._spec.getSV) == "function" then
        return self._spec.getSV()
    end
    return nil
end

function MovableFrame:_EnsureFragment()
    if self.fragment ~= nil then
        return self.fragment
    end
    if not (self._fragCfg and self.control) then
        return nil
    end

    local frag
    if self._fragType == "simple" then
        frag = ZO_SimpleSceneFragment:New(self.control)
    else
        frag = ZO_HUDFadeSceneFragment:New(self.control)
    end
    self.fragment = frag
    if type(self._fragCfg.onStateChange) == "function" then
        frag:RegisterCallback("StateChange", self._fragCfg.onStateChange)
    end
    return frag
end

function MovableFrame:_RemoveFragmentFromAllScenes()
    if not (self._fragCfg and self.fragment) then return end

    if self._fragScenes then
        for i = 1, #self._fragScenes do
            RemoveFragmentIdempotent(GetSceneByName(self._fragScenes[i]), self.fragment)
        end
    end
    if self._fragMenuScenes then
        for i = 1, #self._fragMenuScenes do
            RemoveFragmentIdempotent(GetSceneByName(self._fragMenuScenes[i]), self.fragment)
        end
    end
end

function MovableFrame:_SavePosition()
    local ctrl = self.control
    if not ctrl then return end
    local sv = self:_GetSV()
    if sv then
        if self.anchorMode == "CENTER" then
            local cx, cy = ctrl:GetCenter()
            local rootCX, rootCY = GuiRoot:GetCenter()
            if self.svKeys.x then sv[self.svKeys.x] = zo_round(cx - rootCX) end
            if self.svKeys.y then sv[self.svKeys.y] = zo_round(cy - rootCY) end
            self:ApplyAnchor()
        else
            if self.svKeys.x then sv[self.svKeys.x] = ctrl:GetLeft() end
            if self.svKeys.y then sv[self.svKeys.y] = ctrl:GetTop() end
        end
    end
    if type(self._spec.onDragStop) == "function" then
        self._spec.onDragStop(self)
    end
end

function MovableFrame:_DisableDragging()
    local ctrl = self.control
    if ctrl then
        ctrl:SetMovable(false)
        ctrl:SetMouseEnabled(false)
        if not self._alwaysMovable then
            ctrl:SetHandler("OnMoveStop", nil)
        end
    end
    local dc = self._dragControl
    if dc then
        dc:SetMouseEnabled(false)
        if not self._alwaysMovable then
            dc:SetHandler("OnMouseDown", nil)
            dc:SetHandler("OnMouseUp", nil)
        end
    end
end

function MovableFrame:GetControl()
    return self.control
end

function MovableFrame:GetFragment()
    return self:_EnsureFragment()
end

function MovableFrame:IsEnabled()
    return self._enabled == true
end

function MovableFrame:IsRepositioning()
    return self._repositioning == true
end

function MovableFrame:IsHidden()
    return self.control:IsHidden()
end

function MovableFrame:SetHidden(hidden)
    if not self._enabled then
        self.control:SetHidden(true)
        return
    end
    self.control:SetHidden(hidden == true)
end

function MovableFrame:SetHiddenForReason(reason, hidden)
    if reason == nil then return end
    local isHidden = (hidden == true)
    self._hiddenReasons[reason] = isHidden or nil

    local frag = self:_EnsureFragment()
    if frag then
        frag:SetHiddenForReason(reason, isHidden)
    else
        self:SetHidden(next(self._hiddenReasons) ~= nil)
    end
end

function MovableFrame:SetDimensions(w, h)
    self.control:SetDimensions(w, h)
end

function MovableFrame:SetScale(scale)
    if type(scale) == "number" then
        self.control:SetScale(scale)
    end
end

function MovableFrame:ApplyAnchor()
    local ctrl = self.control
    local sv = self:_GetSV()

    if self.svKeys.scale and sv and type(sv[self.svKeys.scale]) == "number" then
        ctrl:SetScale(sv[self.svKeys.scale])
    end

    ctrl:ClearAnchors()

    if self.anchorMode == "CENTER" then
        local ox = (sv and self.svKeys.x and sv[self.svKeys.x] ~= nil) and sv[self.svKeys.x] or self._defaultX
        local oy = (sv and self.svKeys.y and sv[self.svKeys.y] ~= nil) and sv[self.svKeys.y] or self._defaultY
        ctrl:SetAnchor(CENTER, GuiRoot, CENTER, ox or 0, oy or 0)
    else
        local sx = (sv and self.svKeys.x and sv[self.svKeys.x] ~= nil) and sv[self.svKeys.x] or self._defaultX
        local sy = (sv and self.svKeys.y and sv[self.svKeys.y] ~= nil) and sv[self.svKeys.y] or self._defaultY
        if sx ~= nil and sy ~= nil then
            ctrl:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, sx, sy)
        else
            ctrl:SetAnchor(CENTER, GuiRoot, CENTER, 0, 0)
        end
    end
end

function MovableFrame:ResetHorizontal()
    local sv = self:_GetSV()
    if not sv then return end

    if self.anchorMode == "CENTER" then
        if self.svKeys.x then sv[self.svKeys.x] = self._defaultX or 0 end
    else
        local rootW, rootH = GuiRoot:GetWidth(), GuiRoot:GetHeight()
        local w = self.control:GetWidth()
        local h = self.control:GetHeight()
        local scale = (self.svKeys.scale and type(sv[self.svKeys.scale]) == "number") and sv[self.svKeys.scale] or 1.0

        if self.svKeys.x then
            sv[self.svKeys.x] = (rootW - w * scale) / 2
        end
        if self.svKeys.y and sv[self.svKeys.y] == nil then
            local currentTop = self.control:GetTop()
            if currentTop ~= nil then
                sv[self.svKeys.y] = currentTop
            elseif self._defaultY ~= nil then
                sv[self.svKeys.y] = self._defaultY
            else
                sv[self.svKeys.y] = (rootH - h * scale) / 2
            end
        end
    end

    self:ApplyAnchor()
end

function MovableFrame:ResetVertical()
    local sv = self:_GetSV()
    if not sv then return end

    if self.anchorMode == "CENTER" then
        if self.svKeys.y then sv[self.svKeys.y] = self._defaultY or 0 end
    else
        local rootW, rootH = GuiRoot:GetWidth(), GuiRoot:GetHeight()
        local w = self.control:GetWidth()
        local h = self.control:GetHeight()
        local scale = (self.svKeys.scale and type(sv[self.svKeys.scale]) == "number") and sv[self.svKeys.scale] or 1.0

        if self.svKeys.y then
            sv[self.svKeys.y] = (rootH - h * scale) / 2
        end
        if self.svKeys.x and sv[self.svKeys.x] == nil then
            local currentLeft = self.control:GetLeft()
            if currentLeft ~= nil then
                sv[self.svKeys.x] = currentLeft
            elseif self._defaultX ~= nil then
                sv[self.svKeys.x] = self._defaultX
            else
                sv[self.svKeys.x] = (rootW - w * scale) / 2
            end
        end
    end

    self:ApplyAnchor()
end

function MovableFrame:SyncSceneFragments(opts)
    if not self._fragCfg then return end

    if type(opts) == "table" then
        if opts.show ~= nil then
            self._lastFragmentShow = (opts.show == true)
        end
        if opts.includeMenus ~= nil then
            self._lastFragmentIncludeMenus = (opts.includeMenus == true)
        end
    end
    self._hasSyncedFragments = true

    local show = self._lastFragmentShow
    local includeMenus = self._lastFragmentIncludeMenus

    if not self._enabled or show == false then
        self:_RemoveFragmentFromAllScenes()
        self.control:SetHidden(true)
        return
    end

    if self._repositioning and self._detachFragmentOnReposition then
        self:_RemoveFragmentFromAllScenes()
        self.control:SetHidden(false)
        return
    end

    local frag = self:_EnsureFragment()
    local attachedScenes = {}

    if self._fragScenes then
        for i = 1, #self._fragScenes do
            local sName = self._fragScenes[i]
            AddFragmentIdempotent(GetSceneByName(sName), frag)
            attachedScenes[#attachedScenes + 1] = sName
        end
    end

    if self._fragMenuScenes then
        for i = 1, #self._fragMenuScenes do
            local sName = self._fragMenuScenes[i]
            local scene = GetSceneByName(sName)
            if includeMenus then
                AddFragmentIdempotent(scene, frag)
                attachedScenes[#attachedScenes + 1] = sName
            else
                RemoveFragmentIdempotent(scene, frag)
            end
        end
    end

    local anyShowing = false
    for i = 1, #attachedScenes do
        if SCENE_MANAGER:IsShowing(attachedScenes[i]) then
            anyShowing = true
            break
        end
    end
    if not anyShowing then
        self.control:SetHidden(true)
    elseif next(self._hiddenReasons) == nil then
        self.control:SetHidden(false)
    end
end

function MovableFrame:SetEnabled(enabled)
    self._enabled = (enabled == true)

    if not self._enabled then
        self._repositioning = false
        self:_DisableDragging()
        if self.dragBG then
            self.dragBG:SetHidden(true)
        end
        self:_RemoveFragmentFromAllScenes()
        self.control:SetHidden(true)
        return
    end

    if self._alwaysMovable then
        self.control:SetMovable(true)
        self.control:SetMouseEnabled(true)
        self.control:SetHandler("OnMoveStop", self._onMoveStop)
    end
end

function MovableFrame:SetRepositioning(enabled, dragControl)
    if dragControl ~= nil then
        self._dragControl = dragControl
    end

    local want = (enabled == true)

    if not self._enabled then
        self._repositioning = false
        self:_DisableDragging()
        if self.dragBG then
            self.dragBG:SetHidden(true)
        end
        self.control:SetHidden(true)
        return
    end

    self._repositioning = want

    local ctrl = self.control
    local dc = self._dragControl

    if self._dragTarget == "child" and dc then
        if want then
            ctrl:SetMovable(true)
            ctrl:SetMouseEnabled(true)
            ctrl:SetHandler("OnMoveStop", self._onMoveStop)
            dc:SetMouseEnabled(true)
            dc:SetHandler("OnMouseDown", self._onChildMouseDown)
            dc:SetHandler("OnMouseUp", self._onChildMouseUp)
        else
            if not self._alwaysMovable then
                ctrl:SetMovable(false)
                ctrl:SetMouseEnabled(false)
                ctrl:SetHandler("OnMoveStop", nil)
            end
            dc:SetMouseEnabled(false)
            dc:SetHandler("OnMouseDown", nil)
            dc:SetHandler("OnMouseUp", nil)
        end
    else
        if want then
            ctrl:SetMovable(true)
            ctrl:SetMouseEnabled(true)
            ctrl:SetHandler("OnMoveStop", self._onMoveStop)
        elseif not self._alwaysMovable then
            ctrl:SetMovable(false)
            ctrl:SetMouseEnabled(false)
            ctrl:SetHandler("OnMoveStop", nil)
        end
    end

    if self.dragBG then
        self.dragBG:SetHidden(not want)
    end

    if self._fragCfg and self._detachFragmentOnReposition then
        if want then
            self:_RemoveFragmentFromAllScenes()
        else
            self:SyncSceneFragments()
        end
    end

    if want then
        ctrl:SetHidden(false)
    end

    if type(self._spec.onRepositionChanged) == "function" then
        self._spec.onRepositionChanged(want)
    end
end

function MovableFrame:AppendPositionLAMControls(controls, opts)
    local forwarded = {}
    if type(opts) == "table" then
        for k, v in pairs(opts) do
            forwarded[k] = v
        end
    end
    forwarded.overlay = self
    forwarded.svKeys = forwarded.svKeys or self.svKeys
    forwarded.alwaysMovable = (forwarded.alwaysMovable == nil) and self._alwaysMovable or forwarded.alwaysMovable
    if forwarded.getSV == nil then
        forwarded.getSV = self._spec.getSV
    end
    return KRT.Overlay.AppendPositionLAMControls(controls, forwarded)
end

function KRT.CreateMovableFrame(spec)
    return MovableFrame:New(spec)
end

-- =========================================================
-- TextOverlay (ZO_Object subclass)
-- =========================================================

local TextOverlay = ZO_Object:Subclass()

function TextOverlay:New(spec)
    local obj = ZO_Object.New(self)
    obj:Initialize(spec)
    return obj
end

function TextOverlay:Initialize(spec)
    spec = spec or {}
    self._spec = spec

    local rawKeys = spec.svKeys or {}
    self._scaleKey = (rawKeys.scale == nil) and "fontScale" or rawKeys.scale
    self._repositionKey = (rawKeys.reposition == nil) and "enableReposition" or rawKeys.reposition
    self._textKey = (rawKeys.text == nil) and "text" or rawKeys.text
    self._colorKey = (rawKeys.color == nil) and "color" or rawKeys.color
    self._alignKey = (rawKeys.alignment == nil) and "textSide" or rawKeys.alignment

    self._minScale = spec.minScale or 0.5
    self._maxScale = spec.maxScale or 3.0
    self._defaultScale = spec.defaultScale or 1.0
    self._minW = spec.minWidth or spec.minW or 60
    self._minH = spec.minHeight or spec.minH or 30
    self._autoResize = (spec.autoResize ~= false)
    self._resizeKey = "KRT_OverlayResize_" .. tostring(spec.name or "unnamed")

    -- Omit svKeys.scale on underlying MovableFrame so TLW is never double-scaled
    local frameSpec = {
        name = spec.name,
        getSV = spec.getSV,
        svKeys = {
            x = rawKeys.x,
            y = rawKeys.y,
            reposition = rawKeys.reposition,
            scale = nil,
        },
        anchorMode = spec.anchorMode,
        defaultX = spec.defaultX,
        defaultY = spec.defaultY,
        width = spec.width,
        height = spec.height,
        drawTier = (spec.drawTier == nil) and DT_HIGH or (spec.drawTier ~= false and spec.drawTier or nil),
        drawLayer = (spec.drawLayer == nil) and DL_OVERLAY or (spec.drawLayer ~= false and spec.drawLayer or nil),
        drawLevel = spec.drawLevel,
        clampedToScreen = spec.clampedToScreen,
        alwaysMovable = spec.alwaysMovable,
        dragTarget = spec.dragTarget or "child",
        dragBackdrop = spec.dragBackdrop,
        sceneFragment = spec.sceneFragment,
        detachFragmentOnReposition = spec.detachFragmentOnReposition,
        onDragStop = spec.onDragStop,
        onRepositionChanged = spec.onRepositionChanged,
        enabled = spec.enabled,
    }

    local frame = MovableFrame:New(frameSpec)
    local control = frame.control

    local labelName = spec.labelName or (spec.name and (spec.name .. "_Lbl") or nil)
    local label = labelName and WINDOW_MANAGER:GetControlByName(labelName) or nil
    if not label then
        label = WINDOW_MANAGER:CreateControl(labelName, control, CT_LABEL)
    end

    label:SetFont(spec.font or "ZoFontWinH1")
    label:SetVerticalAlignment(TEXT_ALIGN_CENTER)
    local initSV = self:_GetSV()
    local side = (initSV and self._alignKey and initSV[self._alignKey]) or spec.alignment or "center"
    label:SetHorizontalAlignment(ResolveAlignment(side))
    if spec.color ~= nil then
        label:SetColor(UnpackColor(spec.color, 1, 1, 1, 1))
    end
    if spec.wrapMode ~= nil then
        local wm = ResolveWrapMode(spec.wrapMode)
        if wm ~= nil then
            label:SetWrapMode(wm)
        end
    end
    label:ClearAnchors()
    if spec.fillLabel == true then
        label:SetAnchorFill(control)
    else
        label:SetAnchor(CENTER, control, CENTER, 0, 0)
    end
    label:SetScale(self:_GetClampedScale())

    if frameSpec.dragTarget == "child" then
        frame._dragControl = label
    end

    self.name = spec.name
    self.frame = frame
    self.control = control
    self.label = label
    self.dragBG = frame.dragBG
    self._enabled = frame._enabled
    self._fallbackTimerId = nil
    self._resizeGeneration = 0

    local initText = nil
    if initSV and self._textKey and type(initSV[self._textKey]) == "string" and initSV[self._textKey] ~= "" then
        initText = initSV[self._textKey]
    elseif spec.defaultText ~= nil then
        initText = spec.defaultText
    end
    local initColor = (initSV and self._colorKey and type(initSV[self._colorKey]) == "table") and initSV[self._colorKey] or spec.color
    if initColor ~= nil then
        label:SetColor(UnpackColor(initColor, 1, 1, 1, 1))
    end
    if initText ~= nil then
        label:SetText(initText)
    end
end

function TextOverlay:_GetSV()
    if type(self._spec.getSV) == "function" then
        return self._spec.getSV()
    end
    return nil
end

function TextOverlay:_GetClampedScale()
    local sv = self:_GetSV()
    local raw = (sv and self._scaleKey and sv[self._scaleKey]) or self._defaultScale
    return zo_clamp(tonumber(raw) or self._defaultScale, self._minScale, self._maxScale)
end

function TextOverlay:_CancelAutoHideTimer()
    local mod = self._spec.mod
    if mod and mod.CancelTimer then
        mod:CancelTimer("overlay_autohide")
    end
    if self._fallbackTimerId ~= nil then
        zo_removeCallLater(self._fallbackTimerId)
        self._fallbackTimerId = nil
    end
end

function TextOverlay:_ScheduleAutoHideTimer(durationMs)
    self:_CancelAutoHideTimer()
    local function OnAutoHide()
        self._fallbackTimerId = nil
        if not self:IsRepositioning() then
            self:Hide()
        end
    end
    local mod = self._spec.mod
    if mod and mod.SetTimer then
        mod:SetTimer("overlay_autohide", durationMs, OnAutoHide)
    else
        self._fallbackTimerId = zo_callLater(OnAutoHide, durationMs)
    end
end

function TextOverlay:_ScheduleAutoResize()
    if not self._autoResize then return end
    self._resizeGeneration = self._resizeGeneration + 1
    local myGen = self._resizeGeneration
    local tries = 0

    local function AttemptResize()
        if myGen ~= self._resizeGeneration then return end
        tries = tries + 1

        local curScale = self:_GetClampedScale()
        local tw = self.label:GetTextWidth()
        local th = self.label:GetTextHeight()

        if (tw <= 0 or th <= 0) and tries < 6 then
            KRT.DebounceNextFrame(self._resizeKey, AttemptResize)
            return
        end

        local targetW = math.max(self._minW, tw * curScale + 16)
        local targetH = math.max(self._minH, th * curScale + 10)
        -- Only resize TLW hitbox so un-filled CT_LABEL text is never clipped on future SetText calls
        self.control:SetDimensions(targetW, targetH)
    end

    KRT.DebounceNextFrame(self._resizeKey, AttemptResize)
end

function TextOverlay:_ResolveRepositionPlaceholder()
    local ph = self._spec.repositionPlaceholder
    if ph == nil then return nil, nil end
    if type(ph) == "function" then
        local a, b = ph(self)
        if type(a) == "table" then
            return a.text or a[1], a.color or a[2]
        end
        return a, b
    elseif type(ph) == "table" then
        return ph.text or ph[1], ph.color or ph[2]
    elseif type(ph) == "string" then
        return ph, nil
    end
    return nil, nil
end

function TextOverlay:SetText(text, color)
    self.label:SetText(text or "")
    if color ~= nil then
        self.label:SetColor(UnpackColor(color, 1, 1, 1, 1))
    end
    self.label:SetScale(self:_GetClampedScale())
    if self._autoResize then
        self:_ScheduleAutoResize()
    end
end

function TextOverlay:SetAlignment(side)
    self.label:SetHorizontalAlignment(ResolveAlignment(side))
end

function TextOverlay:ApplyStyle()
    local sv = self:_GetSV()
    local side = (sv and self._alignKey and sv[self._alignKey]) or self._spec.alignment or "center"
    self:SetAlignment(side)

    local color = (sv and self._colorKey and type(sv[self._colorKey]) == "table") and sv[self._colorKey] or self._spec.color
    local text = nil
    if sv and self._textKey and type(sv[self._textKey]) == "string" and sv[self._textKey] ~= "" then
        text = sv[self._textKey]
    elseif self._spec.defaultText ~= nil then
        text = self._spec.defaultText
    end

    if text ~= nil then
        self:SetText(text, color)
    else
        if color ~= nil then
            self.label:SetColor(UnpackColor(color, 1, 1, 1, 1))
        end
        self.label:SetScale(self:_GetClampedScale())
        if self._autoResize then
            self:_ScheduleAutoResize()
        end
    end
end

function TextOverlay:CancelAutoHide()
    self:_CancelAutoHideTimer()
end

function TextOverlay:Show(opts)
    if not self._enabled then return end
    opts = opts or {}

    self:_CancelAutoHideTimer()

    if opts.text ~= nil then
        self:SetText(opts.text, opts.color)
    elseif opts.color ~= nil then
        self.label:SetColor(UnpackColor(opts.color, 1, 1, 1, 1))
        self.label:SetScale(self:_GetClampedScale())
        if self._autoResize then
            self:_ScheduleAutoResize()
        end
    else
        self:ApplyStyle()
    end

    if self.frame._fragCfg and not self:IsRepositioning() then
        self.frame:SyncSceneFragments({ show = true })
    else
        self.frame:SetHidden(false)
    end

    if opts.durationMs and opts.durationMs > 0 and not self:IsRepositioning() then
        self:_ScheduleAutoHideTimer(opts.durationMs)
    end
end

function TextOverlay:Hide(force)
    self:_CancelAutoHideTimer()
    if force or not self:IsRepositioning() then
        if self.frame._fragCfg then
            self.frame:SyncSceneFragments({ show = false })
        else
            self.frame:SetHidden(true)
        end
    end
end

function TextOverlay:SetEnabled(enabled)
    self._enabled = (enabled == true)
    self:_CancelAutoHideTimer()
    if not self._enabled then
        self._resizeGeneration = self._resizeGeneration + 1
        KRT.CancelDebounce(self._resizeKey)
    end

    self.frame:SetEnabled(self._enabled)

    if self._enabled then
        local sv = self:_GetSV()
        if sv and self._repositionKey and sv[self._repositionKey] == true then
            self:SetRepositioning(true)
        end
    end
end

function TextOverlay:SetRepositioning(enabled)
    local flag = (enabled == true)
    local sv = self:_GetSV()
    if sv and self._repositionKey then
        sv[self._repositionKey] = flag
    end

    self:_CancelAutoHideTimer()
    self.frame:SetRepositioning(flag, self.label)

    if self:IsRepositioning() and self._spec.repositionPlaceholder ~= nil then
        local phText, phColor = self:_ResolveRepositionPlaceholder()
        if phText ~= nil or phColor ~= nil then
            self:SetText(phText, phColor)
        end
    end
end

function TextOverlay:GetControl()
    return self.control
end

function TextOverlay:GetLabel()
    return self.label
end

function TextOverlay:GetFragment()
    return self.frame:GetFragment()
end

function TextOverlay:IsEnabled()
    return self._enabled == true
end

function TextOverlay:ApplyAnchor()
    return self.frame:ApplyAnchor()
end

function TextOverlay:ResetHorizontal()
    return self.frame:ResetHorizontal()
end

function TextOverlay:ResetVertical()
    return self.frame:ResetVertical()
end

function TextOverlay:IsRepositioning()
    return self.frame:IsRepositioning()
end

function TextOverlay:IsHidden()
    return self.frame:IsHidden()
end

function TextOverlay:SyncSceneFragments(opts)
    return self.frame:SyncSceneFragments(opts)
end

function TextOverlay:SetHiddenForReason(reason, hidden)
    return self.frame:SetHiddenForReason(reason, hidden)
end

function TextOverlay:SetDimensions(w, h)
    return self.frame:SetDimensions(w, h)
end

function TextOverlay:AppendPositionLAMControls(controls, opts)
    local forwarded = {}
    if type(opts) == "table" then
        for k, v in pairs(opts) do
            forwarded[k] = v
        end
    end
    local userCallback = forwarded.onRepositionSet
    forwarded.onRepositionSet = function(val)
        self:SetRepositioning(val)
        if type(userCallback) == "function" then
            userCallback(val)
        end
    end
    forwarded.overlay = self
    forwarded.svKeys = forwarded.svKeys or { reposition = self._repositionKey }
    if forwarded.getSV == nil then
        forwarded.getSV = self._spec.getSV
    end
    return KRT.Overlay.AppendPositionLAMControls(controls, forwarded)
end

function KRT.CreateTextOverlay(spec)
    return TextOverlay:New(spec)
end
