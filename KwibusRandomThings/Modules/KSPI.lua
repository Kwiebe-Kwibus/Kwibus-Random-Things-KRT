KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

-- Omit skipIntro from defaults so first install preserves UserSettings.txt
local DEFAULTS = { kspi = {} }

KRT.KSPI = {
    id = "kspi",
    tabName = "Other Settings",
    defaults = DEFAULTS.kspi,
}

local function ApplyCVar(skip)
    SetCVar("SkipPregameVideos", skip and "1" or "0")
end

function KRT.KSPI:SyncCVar()
    local sv = self:SV()
    if sv and sv.skipIntro ~= nil then
        ApplyCVar(sv.skipIntro)
    end
end

function KRT.KSPI:GetCVarStatus()
    local val = GetCVar("SkipPregameVideos")
    if val == "1" or val == 1 then
        return "1"
    end
    return "0"
end

function KRT.KSPI:IsIntroSkipped()
    return self:GetCVarStatus() == "1"
end

function KRT.KSPI:OnInitialize(sv)
    sv = sv or self:SV()
    if not sv then return end

    if sv.skipIntro == nil then
        sv.skipIntro = self:IsIntroSkipped()
    else
        self:SyncCVar()
    end
end

function KRT.KSPI:GetLAMSubmenu()
    return {
        type = "submenu",
        name = "Other Settings",
        controls = {
            {
                type = "checkbox",
                name = "Skip Pregame Intro",
                tooltip = "When ON, skips startup logo videos directly to the login screen. When OFF, restores standard intro videos.",
                getFunc = function()
                    local sv = self:SV()
                    if sv and sv.skipIntro ~= nil then
                        return sv.skipIntro
                    end
                    return self:IsIntroSkipped()
                end,
                setFunc = function(val)
                    local sv = self:SV()
                    if sv then
                        sv.skipIntro = val
                    end
                    self:SyncCVar()
                end,
                default = false,
                width = "full",
            },
            {
                type = "description",
                text = "Controls whether the game skips the opening Bethesda and ZeniMax logo videos when launching ESO. This directly modifies the |c00FFFFSkipPregameVideos|r setting in your |c00FFFFUserSettings.txt|r.",
                width = "full",
            },
            {
                type = "description",
                title = "Current UserSettings.txt Status",
                text = function()
                    if self:IsIntroSkipped() then
                        return "Active CVar: |c00FF00SET SkipPregameVideos \"1\" (Skipping Intro)|r"
                    end
                    return "Active CVar: |cFF3344SET SkipPregameVideos \"0\" (Playing Intro)|r"
                end,
                width = "full",
            },
        },
    }
end

KRT.DefineModule(KRT.KSPI)
