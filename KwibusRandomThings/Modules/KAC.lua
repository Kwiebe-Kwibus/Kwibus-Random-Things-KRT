KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

local DEFAULTS = { kac = {
    enabled = true,
} }

KRT.KAC = {
    id = "kac",
    defaults = DEFAULTS.kac,
    autoConfirmHooked = false,
}

local function IsConfirmationWord(val)
    -- zo_strupper/zo_strlower handle Cyrillic; length >= 4 avoids acronyms like "CP", "NA", "EU", "ESO", "PVP"
    return type(val) == "string"
        and zo_strlen(val) >= 4
        and val == zo_strupper(val)
        and val ~= zo_strlower(val)
        and not string.find(val, "%s")
end

function KRT.KAC:OnInitialize(sv)
    sv = sv or self:SV()
    if not sv or self.autoConfirmHooked then return end
    self.autoConfirmHooked = true

    SecurePostHook("ZO_Dialogs_ShowDialog", function()
        if not self:IsEnabled() then return end
        if ZO_Dialog1EditBox:IsHidden() then return end
        if ZO_Dialog1EditBox:GetText() ~= "" then return end

        local info = ZO_Dialog1.info
        local verifyInfo = info and ZO_Eval(info.verifyConfirmationInfo, ZO_Dialog1) or nil
        local rawMatching = (verifyInfo and verifyInfo.matchingString)
            or (info and info.editBox and info.editBox.matchingString)
        local matchingString = rawMatching and ZO_Eval(rawMatching, ZO_Dialog1) or nil
        if type(matchingString) == "string" and matchingString ~= "" then
            ZO_Dialog1EditBox:SetText(matchingString)
            ZO_Dialog1EditBox:LoseFocus()
            return
        end

        local mainTextParams = ZO_Dialog1.textParams and ZO_Dialog1.textParams.mainTextParams
        if not mainTextParams then return end

        for _, v in pairs(mainTextParams) do
            if IsConfirmationWord(v) then
                ZO_Dialog1EditBox:SetText(v)
                ZO_Dialog1EditBox:LoseFocus()
                break
            end
        end
    end)
end

function KRT.KAC:GetLAMSubmenu()
    return {
        type = "submenu",
        name = "Kwibus Confirm",
        controls = {
            {
                type = "checkbox",
                name = "Enable Module",
                tooltip = "Automatically fills in 'CONFIRM' or similar text when destructive dialogs appear.",
                getFunc = function() return self:IsEnabled() end,
                setFunc = function(v) self:SetEnabled(v) end,
                default = DEFAULTS.kac.enabled,
                width = "full",
            },
        },
    }
end

KRT.DefineModule(KRT.KAC)
