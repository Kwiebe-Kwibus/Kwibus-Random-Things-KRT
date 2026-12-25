KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

local DEFAULTS = { guid = {
    enabled = true,
    stripAtSymbol = true,
} }

KRT.GUID = {
    id = "guid",
    defaults = DEFAULTS.guid,
    hooksInstalled = false,
}

local function StripAt(name)
    local sv = KRT.GUID:SV()
    if type(name) == "string" and sv and sv.stripAtSymbol then
        if name:byte(1) == 64 then
            return name:sub(2)
        end
    end
    return name
end

function KRT.GUID:OnInitialize(sv)
    if self.hooksInstalled then return end
    self.hooksInstalled = true

    local function groupEntryPostHook(selfControl, control, data)
        if not self:IsEnabled() or not ZO_ShouldPreferUserId() then return end
        if not (control and data and control.characterNameLabel and data.displayName) then return end

        control.characterNameLabel:SetText(zo_strformat(SI_GROUP_LIST_PANEL_CHARACTER_NAME, data.index, StripAt(data.displayName)))
    end

    local function leaderboardEntryPostHook(selfControl, control, data)
        if not self:IsEnabled() or not ZO_ShouldPreferUserId() then return end
        if not (control and data and control.nameLabel and data.displayName) then return end

        control.nameLabel:SetText(StripAt(data.displayName))
    end

    local function refreshEmperorPostHook(selfControl)
        if not self:IsEnabled() or not ZO_ShouldPreferUserId() then return end
        if not (selfControl and selfControl.emperorName) then return end

        if DoesCampaignHaveEmperor(selfControl.campaignId) then
            local _, _, displayName = GetCampaignEmperorInfo(selfControl.campaignId)
            if displayName then
                selfControl.emperorName:SetText(StripAt(displayName))
            end
        end
    end

    local function socialListOnMouseEnterPostHook(selfControl, control)
        if not self:IsEnabled() or not ZO_ShouldPreferUserId() or not control then return end

        local row = control:GetParent()
        local data = row and ZO_ScrollList_GetData(row)
        if not data then return end

        local charName = data.characterName or data.name
        if not charName then return end

        InitializeTooltip(InformationTooltip)
        local textwidth = control:GetTextDimensions()
        InformationTooltip:ClearAnchors()
        InformationTooltip:SetAnchor(BOTTOM, control, TOPLEFT, textwidth * 0.5, 0)
        SetTooltipText(InformationTooltip, zo_strformat(SI_UNIT_NAME, charName))
    end

    local function socialRowEntryPostHook(selfControl, control, data)
        if not self:IsEnabled() or not ZO_ShouldPreferUserId() then return end
        if not (control and data and data.displayName) then return end

        local nameLabel = control:GetNamedChild("DisplayName")
        if nameLabel then
            nameLabel:SetText(StripAt(data.displayName))
        end
    end

    -- GROUP_LIST, FRIENDS_LIST, and GUILD_ROSTER_KEYBOARD classes are local in ZOS source
    SecurePostHook(GROUP_LIST, "SetupGroupEntry", groupEntryPostHook)
    SecurePostHook(ZO_LeaderboardsManager_Shared, "SetupLeaderboardPlayerEntry", leaderboardEntryPostHook)
    SecurePostHook(CampaignEmperor_Shared, "SetupLeaderboardEntry", leaderboardEntryPostHook)
    SecurePostHook(CampaignEmperor_Shared, "RefreshEmperor", refreshEmperorPostHook)
    SecurePostHook(ZO_SocialListKeyboard, "CharacterName_OnMouseEnter", socialListOnMouseEnterPostHook)
    SecurePostHook(FRIENDS_LIST, "SetupRow", socialRowEntryPostHook)
    SecurePostHook(GUILD_ROSTER_KEYBOARD, "SetupRow", socialRowEntryPostHook)
end

function KRT.GUID:GetLAMSubmenu()
    return {
        type = "submenu",
        name = "Group User ID",
        controls = {
            {
                type = "checkbox",
                name = "Enable Module",
                tooltip = "When ESO's 'Prefer User IDs' setting is enabled, this ensures account names are shown consistently in the group list, leaderboards, Emperor display, and social panels.",
                getFunc = function() return self:IsEnabled() end,
                setFunc = function(v) self:SetEnabled(v) end,
                default = DEFAULTS.guid.enabled,
                width = "full",
            },
            {
                type = "checkbox",
                name = "Remove @ from User IDs",
                tooltip = "Strips the '@' symbol from the beginning of player display names in all managed lists.",
                getFunc = function() return self:SV().stripAtSymbol end,
                setFunc = function(v) self:SV().stripAtSymbol = v end,
                default = DEFAULTS.guid.stripAtSymbol,
                width = "full",
                disabled = function() return not self:IsEnabled() end,
            },
        },
    }
end

KRT.DefineModule(KRT.GUID)
