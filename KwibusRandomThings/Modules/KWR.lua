KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

local DEFAULTS = {
    enabled = true,
    showCSA = true,
    showChat = true,
    color = { r = 0.043, g = 1.0, b = 1.0 },
    posX = 0,
    posY = 200,
    lifespanMs = 5000,
    keepVisible = false,
    textScale = 1.0,
}

local DEFAULT_PREVIEW_TEXT = "Reset notification will appear here"

local KWR = KRT.DefineModule({
    id = "kwr",
    defaults = DEFAULTS,
    DIFF_NORMAL = 1,
    DIFF_VETERAN = 2,
    COOLDOWN_MS = 2000,
    overlay = nil,
    lastMessage = nil,
})
KRT.KWR = KWR

local function ClampScale(val)
    return zo_clamp(tonumber(val) or 1.0, 0.5, 2.0)
end

function KWR:DiffToColored(diff)
    local vetDiff = (KRT.InstanceMonitor and KRT.InstanceMonitor.DIFF_VETERAN) or self.DIFF_VETERAN
    return (diff == vetDiff) and "|c00FF00Veteran|r" or "|cFF0000Normal|r"
end

function KWR:BuildMessageText(diffText)
    return zo_strformat("Instance reset. Difficulty: <<1>> – charge ult", tostring(diffText or ""))
end

function KWR:ShouldOverlayBeEnabled()
    local sv = self:SV()
    return (sv and sv.enabled and sv.showCSA) == true
end

function KWR:EnsureOverlay()
    if self.overlay then return self.overlay end

    self.overlay = KRT.CreateTextOverlay({
        name = "KwibusWipeReset_UI",
        labelName = "KwibusWipeReset_UI_Label",
        mod = self,
        getSV = function() return self:SV() end,
        svKeys = {
            x = "posX",
            y = "posY",
            reposition = "keepVisible",
            scale = "textScale",
            color = "color",
        },
        font = "ZoFontAnnounceLarge",
        anchorMode = "CENTER",
        defaultX = DEFAULTS.posX,
        defaultY = DEFAULTS.posY,
        width = 120,
        height = 40,
        minWidth = 120,
        minHeight = 40,
        minScale = 0.5,
        maxScale = 2.0,
        defaultScale = DEFAULTS.textScale,
        drawLevel = 999,
        repositionPlaceholder = function()
            local sv = self:SV()
            return self.lastMessage or DEFAULT_PREVIEW_TEXT, (sv and sv.color) or DEFAULTS.color
        end,
        sceneFragment = {
            type = "hudFade",
            scenes = { "hud", "hudui" },
        },
        enabled = self:ShouldOverlayBeEnabled(),
    })

    self.overlay:SyncSceneFragments({ show = false })
    return self.overlay
end

function KWR:ShowNotification(textNoOuterColor)
    local sv = self:SV()
    if not (sv and sv.enabled and KRT.IsNonEmptyString(textNoOuterColor)) then return end

    self.lastMessage = textNoOuterColor

    local c = sv.color or DEFAULTS.color
    if sv.showCSA then
        local overlay = self:EnsureOverlay()
        if not overlay:IsEnabled() then
            overlay:SetEnabled(true)
        end
        overlay:Show({
            text = textNoOuterColor,
            color = c,
            durationMs = sv.lifespanMs or DEFAULTS.lifespanMs,
        })
    elseif self.overlay then
        self.overlay:Hide(true)
    end

    if sv.showChat then
        CHAT_ROUTER:AddSystemMessage(KRT.RGBToHex(c.r, c.g, c.b) .. textNoOuterColor .. "|r")
    end
end

function KWR:OnDifficultyReset(newDiff)
    local sv = self:SV()
    if not (sv and sv.enabled) then return end
    self:ShowNotification(self:BuildMessageText(self:DiffToColored(newDiff)))
end

function KWR:OnInitialize()
    if self.overlay then
        self.overlay:SetEnabled(false)
        self.overlay = nil
    end
    self.lastMessage = nil
end

function KWR:OnActivate()
    if self:ShouldOverlayBeEnabled() then
        local overlay = self:EnsureOverlay()
        overlay:ApplyAnchor()
        overlay:ApplyStyle()
        overlay:SetEnabled(true)
    end

    if KRT.InstanceMonitor and KRT.InstanceMonitor.SubscribeDifficultyReset then
        self:TrackUnsubscriber("diffReset", KRT.InstanceMonitor.SubscribeDifficultyReset(
            "kwr",
            function(newDiff, prevDiff)
                self:OnDifficultyReset(newDiff, prevDiff)
            end,
            { debounceMs = self.COOLDOWN_MS }
        ))
    end
end

function KWR:OnDeactivate()
    if self.overlay then
        self.overlay:SetEnabled(false)
    end
end

function KWR:GetLAMSubmenu()
    local controls = {
        {
            type = "checkbox",
            name = "Enable Module",
            getFunc = function() return self:SV().enabled end,
            setFunc = function(v) self:SetEnabled(v) end,
            default = DEFAULTS.enabled,
            width = "full",
        },
        {
            type = "checkbox",
            name = "Enable On-Screen Notification",
            getFunc = function() return self:SV().showCSA end,
            setFunc = function(v)
                self:SV().showCSA = v
                if self.overlay then
                    self.overlay:SetEnabled(self:ShouldOverlayBeEnabled())
                elseif v and self:IsActive() then
                    self:EnsureOverlay():SetEnabled(true)
                end
            end,
            default = DEFAULTS.showCSA,
            width = "full",
            disabled = function() return not self:SV().enabled end,
        },
        {
            type = "checkbox",
            name = "Enable Chat Notifications",
            getFunc = function() return self:SV().showChat end,
            setFunc = function(v) self:SV().showChat = v end,
            default = DEFAULTS.showChat,
            width = "full",
            disabled = function() return not self:SV().enabled end,
        },
    }

    KRT.Overlay.AppendPositionLAMControls(controls, {
        getSV = function() return self:SV() end,
        getOverlay = function() return self:EnsureOverlay() end,
        svKeys = { reposition = "keepVisible" },
        repositionName = "Enable Repositioning (Drag)",
        repositionTooltip = "Keeps the notification on screen so it can be dragged to a new position.",
        repositionDefault = DEFAULTS.keepVisible,
        resetHorizontalName = "Reset Horizontal Position",
        resetVerticalName = "Reset Vertical Position",
    })

    controls[#controls + 1] = {
        type = "colorpicker",
        name = "Notification Color",
        getFunc = function()
            local c = self:SV().color or DEFAULTS.color
            return c.r, c.g, c.b
        end,
        setFunc = function(r, g, b)
            local sv = self:SV()
            sv.color = sv.color or {}
            sv.color.r, sv.color.g, sv.color.b = r, g, b
            if self.overlay then
                self.overlay:ApplyStyle()
            end
        end,
        default = DEFAULTS.color,
        width = "full",
        disabled = function() return not self:SV().enabled end,
    }
    controls[#controls + 1] = {
        type = "slider",
        name = "Text Scale (%)",
        min = 50,
        max = 200,
        step = 5,
        getFunc = function() return math.floor((self:SV().textScale or 1.0) * 100 + 0.5) end,
        setFunc = function(v)
            self:SV().textScale = ClampScale((tonumber(v) or 100) / 100)
            if self.overlay then
                self.overlay:ApplyStyle()
            end
        end,
        default = math.floor(DEFAULTS.textScale * 100 + 0.5),
        width = "full",
        disabled = function() return not self:SV().enabled end,
    }
    controls[#controls + 1] = {
        type = "slider",
        name = "Duration (Seconds)",
        min = 1,
        max = 10,
        step = 1,
        getFunc = function() return math.floor((self:SV().lifespanMs or 5000) / 1000) end,
        setFunc = function(v) self:SV().lifespanMs = v * 1000 end,
        default = math.floor(DEFAULTS.lifespanMs / 1000),
        width = "full",
        disabled = function() return not self:SV().enabled end,
    }

    return {
        type = "submenu",
        name = "Kwibus Reset",
        controls = controls,
    }
end
