KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

-- =========================================================
-- Helpers
-- =========================================================

local function Lower(str)
    if type(str) ~= "string" then return "" end
    return string.lower(str)
end

local function NormalizeAccountName(name)
    if type(name) ~= "string" then return "" end
    local cleaned = zo_strtrim(name)
    if cleaned == "" then return "" end
    local lower = Lower(cleaned)
    if lower == "none" or lower == "select" then
        return ""
    end
    return cleaned
end

local function SortCaseInsensitive(a, b)
    local la = Lower(a)
    local lb = Lower(b)
    if la ~= lb then
        return la < lb
    end
    return tostring(a) < tostring(b)
end

-- =========================================================
-- KWS_RosterStore (ZO_Object subclass)
-- =========================================================

local KWS_RosterStore = ZO_Object:Subclass()
KRT.KWS_RosterStore = KWS_RosterStore

function KWS_RosterStore:New(getSV)
    local obj = ZO_Object.New(self)
    obj._getSV = getSV
    return obj
end

function KWS_RosterStore:_GetSV()
    local sv = type(self._getSV) == "function" and self._getSV() or self._getSV
    if type(sv) ~= "table" then
        return nil
    end
    return sv
end

function KWS_RosterStore:MigrateFromLegacyKAL(rootSV)
    local sv = self:_GetSV()
    if not sv then return nil end

    if type(sv.profiles) ~= "table" then
        sv.profiles = {}
    end
    if type(sv.knownAccounts) ~= "table" then
        sv.knownAccounts = {}
    end

    if type(rootSV) == "table" and type(rootSV.kal) == "table" and rootSV.kal ~= sv then
        local old = rootSV.kal

        if (sv.kickingPerson == nil or NormalizeAccountName(sv.kickingPerson) == "") and old.kickingPerson ~= nil then
            local migratedKicker = NormalizeAccountName(old.kickingPerson)
            if migratedKicker ~= "" then
                sv.kickingPerson = migratedKicker
            end
        end

        if (sv.actualLead == nil or NormalizeAccountName(sv.actualLead) == "") and old.actualLead ~= nil then
            local migratedLead = NormalizeAccountName(old.actualLead)
            if migratedLead ~= "" then
                sv.actualLead = migratedLead
            end
        end

        if sv.kickDelay == nil and old.kickDelay ~= nil then
            sv.kickDelay = old.kickDelay
        end

        if sv.returnDelay == nil and old.returnDelay ~= nil then
            sv.returnDelay = old.returnDelay
        end

        if sv.enableChat == nil and old.enableChat ~= nil then
            sv.enableChat = old.enableChat
        end

        if sv.enableAutoLead == nil and old.enabled ~= nil then
            sv.enableAutoLead = old.enabled
        end

        if sv.debug == nil and old.debug ~= nil then
            sv.debug = old.debug
        end

        if type(old.knownAccounts) == "table" then
            for acc, val in pairs(old.knownAccounts) do
                if val then
                    local cleaned = NormalizeAccountName(acc)
                    if cleaned ~= "" and sv.knownAccounts[cleaned] == nil then
                        sv.knownAccounts[cleaned] = val
                    end
                end
            end
        end

        if next(sv.profiles) == nil and type(old.profiles) == "table" then
            sv.profiles = KRT.DeepCopy(old.profiles)
        end

        if (sv.lastProfile == nil or zo_strtrim(sv.lastProfile) == "") and type(old.lastProfile) == "string" then
            local migratedProfile = zo_strtrim(old.lastProfile)
            if migratedProfile ~= "" then
                sv.lastProfile = migratedProfile
            end
        end
    end

    if sv.useCCAGroupAutoInvite == nil then
        sv.useCCAGroupAutoInvite = true
    end
    if sv.reinviteDelay == nil then
        sv.reinviteDelay = 1
    end

    self:RememberAccount(sv.kickingPerson)
    self:RememberAccount(sv.actualLead)

    -- Clear legacy table after migration so ESO doesn't serialize a duplicate copy
    if type(rootSV) == "table" then
        rootSV.kal = nil
    end

    return sv
end

function KWS_RosterStore:RememberAccount(name)
    local sv = self:_GetSV()
    if not sv then return false end

    local cleaned = NormalizeAccountName(name)
    if cleaned == "" then return false end

    if type(sv.knownAccounts) ~= "table" then
        sv.knownAccounts = {}
    end
    sv.knownAccounts[cleaned] = true
    return true
end

function KWS_RosterStore:GetKicker()
    local sv = self:_GetSV()
    if not sv then return "" end
    return NormalizeAccountName(sv.kickingPerson)
end

function KWS_RosterStore:SetKicker(name)
    local sv = self:_GetSV()
    if not sv then return "" end

    local cleaned = NormalizeAccountName(name)
    sv.kickingPerson = cleaned
    if cleaned ~= "" then
        self:RememberAccount(cleaned)
    end
    return cleaned
end

function KWS_RosterStore:GetActualLead()
    local sv = self:_GetSV()
    if not sv then return "" end
    return NormalizeAccountName(sv.actualLead)
end

function KWS_RosterStore:SetActualLead(name)
    local sv = self:_GetSV()
    if not sv then return "" end

    local cleaned = NormalizeAccountName(name)
    sv.actualLead = cleaned
    if cleaned ~= "" then
        self:RememberAccount(cleaned)
    end
    return cleaned
end

function KWS_RosterStore:GetLastProfile()
    local sv = self:_GetSV()
    if not sv then return "" end
    return (type(sv.lastProfile) == "string") and zo_strtrim(sv.lastProfile) or ""
end

function KWS_RosterStore:SetLastProfile(name)
    local sv = self:_GetSV()
    if not sv then return "" end

    local cleaned = (type(name) == "string") and zo_strtrim(name) or ""
    sv.lastProfile = cleaned
    return cleaned
end

function KWS_RosterStore:BuildChoices(groupMembers, opts)
    opts = type(opts) == "table" and opts or {}
    local emptyLabel = opts.emptyLabel or "Select"

    local choices = { emptyLabel }
    local values = { "" }
    local addedLower = {}

    if type(groupMembers) == "table" then
        for i = 1, #groupMembers do
            local m = groupMembers[i]
            local name = ""
            if type(m) == "table" then
                name = NormalizeAccountName(m.displayName)
                if name == "" and type(m.charName) == "string" then
                    name = NormalizeAccountName(zo_strformat("<<1>>", m.charName))
                end
            elseif type(m) == "string" then
                name = NormalizeAccountName(m)
            end

            if name ~= "" then
                local key = Lower(name)
                if not addedLower[key] then
                    addedLower[key] = true
                    choices[#choices + 1] = name
                    values[#values + 1] = name
                    self:RememberAccount(name)
                end
            end
        end
    end

    local sv = self:_GetSV()
    if sv and type(sv.knownAccounts) == "table" then
        local savedNames = {}
        for acc, flag in pairs(sv.knownAccounts) do
            if flag then
                local cleaned = NormalizeAccountName(acc)
                if cleaned ~= "" and not addedLower[Lower(cleaned)] then
                    savedNames[#savedNames + 1] = cleaned
                end
            end
        end

        table.sort(savedNames, SortCaseInsensitive)

        for i = 1, #savedNames do
            local acc = savedNames[i]
            local key = Lower(acc)
            if not addedLower[key] then
                addedLower[key] = true
                choices[#choices + 1] = acc .. " (Saved)"
                values[#values + 1] = acc
            end
        end
    end

    local kicker = self:GetKicker()
    if kicker ~= "" and not addedLower[Lower(kicker)] then
        addedLower[Lower(kicker)] = true
        choices[#choices + 1] = kicker .. " (Saved)"
        values[#values + 1] = kicker
    end

    local actualLead = self:GetActualLead()
    if actualLead ~= "" and not addedLower[Lower(actualLead)] then
        addedLower[Lower(actualLead)] = true
        choices[#choices + 1] = actualLead .. " (Saved)"
        values[#values + 1] = actualLead
    end

    return choices, values
end

function KWS_RosterStore:ListProfileNames()
    local sv = self:_GetSV()
    local names = {}
    if sv and type(sv.profiles) == "table" then
        for pName, _ in pairs(sv.profiles) do
            if type(pName) == "string" and pName ~= "" then
                names[#names + 1] = pName
            end
        end
    end
    table.sort(names, SortCaseInsensitive)
    return names
end

function KWS_RosterStore:FindProfile(name)
    local sv = self:_GetSV()
    if not (sv and type(sv.profiles) == "table") then return nil, nil end
    if type(name) ~= "string" then return nil, nil end

    if name ~= "" and sv.profiles[name] ~= nil then
        return name, sv.profiles[name]
    end

    local trimmed = zo_strtrim(name)
    if trimmed == "" then return nil, nil end

    if sv.profiles[trimmed] ~= nil then
        return trimmed, sv.profiles[trimmed]
    end

    local targetLower = Lower(trimmed)
    local sortedNames = self:ListProfileNames()
    for i = 1, #sortedNames do
        local k = sortedNames[i]
        if Lower(zo_strtrim(k)) == targetLower then
            return k, sv.profiles[k]
        end
    end

    return nil, nil
end

function KWS_RosterStore:HasProfile(name)
    local canonical = self:FindProfile(name)
    return canonical ~= nil
end

function KWS_RosterStore:SaveProfile(name, selectedPlayers)
    local sv = self:_GetSV()
    if not sv or type(name) ~= "string" then return nil end

    local cleaned = zo_strtrim(name)
    if cleaned == "" then return nil end

    if type(sv.profiles) ~= "table" then
        sv.profiles = {}
    end

    sv.profiles[cleaned] = {
        selectedPlayers = KRT.DeepCopy(type(selectedPlayers) == "table" and selectedPlayers or {}),
        kicker = self:GetKicker(),
        lead = self:GetActualLead(),
    }
    sv.lastProfile = cleaned
    return cleaned
end

function KWS_RosterStore:LoadProfile(name)
    local sv = self:_GetSV()
    if not sv then return nil end

    local canonical, profData = self:FindProfile(name)
    if not canonical or type(profData) ~= "table" then
        return nil
    end

    sv.lastProfile = canonical

    local selected
    if type(profData.selectedPlayers) == "table" then
        selected = KRT.DeepCopy(profData.selectedPlayers)
    else
        -- Legacy flat map format: { ["@Account"] = true, ... }
        selected = KRT.DeepCopy(profData)
    end

    if type(profData.kicker) == "string" then
        local profKicker = NormalizeAccountName(profData.kicker)
        if profKicker ~= "" then
            self:SetKicker(profKicker)
        end
    end

    if type(profData.lead) == "string" then
        local profLead = NormalizeAccountName(profData.lead)
        if profLead ~= "" then
            self:SetActualLead(profLead)
        end
    end

    return canonical, selected, self:GetKicker(), self:GetActualLead()
end

function KWS_RosterStore:DeleteProfile(name)
    local sv = self:_GetSV()
    if not (sv and type(sv.profiles) == "table") then return nil end

    local canonical = self:FindProfile(name)
    if not canonical then return nil end

    sv.profiles[canonical] = nil

    if Lower(self:GetLastProfile()) == Lower(zo_strtrim(canonical)) then
        sv.lastProfile = ""
    end

    return canonical
end

function KWS_RosterStore:ResolveSelectedProfile(preferredName)
    local names = self:ListProfileNames()
    if #names == 0 then
        return ""
    end

    if type(preferredName) == "string" and zo_strtrim(preferredName) ~= "" then
        local preferredMatch = self:FindProfile(preferredName)
        if preferredMatch then
            return preferredMatch
        end
    end

    local lastProfile = self:GetLastProfile()
    if lastProfile ~= "" then
        local lastMatch = self:FindProfile(lastProfile)
        if lastMatch then
            return lastMatch
        end
    end

    return names[1]
end

-- =========================================================
-- KWS_Automation (ZO_Object subclass, event-driven)
-- =========================================================

local INVITE_TIMEOUT_MS = 5000
local AUTO_INVITE_ALLOWANCE_MS = 15000
local MIN_REINVITE_DELAY_SEC = 0.2
local RAID_GROUP_THRESHOLD = 6

local KWS_Automation = ZO_Object:Subclass()
KRT.KWS_Automation = KWS_Automation

KWS_Automation.INVITE_TIMEOUT_MS = INVITE_TIMEOUT_MS
KWS_Automation.AUTO_INVITE_ALLOWANCE_MS = AUTO_INVITE_ALLOWANCE_MS

function KWS_Automation:New(deps)
    local obj = ZO_Object.New(self)
    obj:Initialize(deps)
    return obj
end

function KWS_Automation:Initialize(deps)
    deps = type(deps) == "table" and deps or {}

    self._getSV = deps.getSV
    self._store = deps.store or KWS_RosterStore:New(deps.getSV)
    self._runtime = deps.runtime or {}
    self._onStateChanged = deps.onStateChanged

    self._state = {
        phase = 0, -- 0 idle, 1 waiting for drop, 2 waiting for rebuild/return
        preKickGroupSize = 0,
        lowestObservedGroupSize = 0,
        lastObservedGroupSize = -1,
        leadPassInProgress = false,
        kickDone = false,
        returnDone = false,
        waitingForDrop = false,
        waitingForRebuild = false,

        isProcessing = false,
        pendingInvites = {},
        pendingKickSet = {},
        pendingKicksCount = 0,

        autoAcceptActive = false,
        autoAcceptUntilMs = 0,
        autoAcceptLeader = "",
    }
end

function KWS_Automation:_GetSV()
    local sv = type(self._getSV) == "function" and self._getSV() or self._getSV
    if type(sv) ~= "table" then
        return nil
    end
    return sv
end

function KWS_Automation:_NowMs()
    if type(self._runtime.nowMs) == "function" then
        return tonumber(self._runtime.nowMs()) or 0
    end
    return 0
end

function KWS_Automation:_NotifyStateChanged()
    if type(self._onStateChanged) == "function" then
        self._onStateChanged(self:GetState())
    end
end

function KWS_Automation:_Notice(msg)
    local sv = self:_GetSV()
    if sv and sv.enabled and sv.enableChat and type(self._runtime.notice) == "function" then
        self._runtime.notice(msg)
    end
end

function KWS_Automation:_Warn(msg)
    if type(self._runtime.warn) == "function" then
        self._runtime.warn(msg)
    elseif type(self._runtime.notice) == "function" then
        self._runtime.notice(msg)
    end
end

function KWS_Automation:_SetTimer(key, delayMs, fn)
    if type(self._runtime.setTimer) == "function" then
        self._runtime.setTimer(key, delayMs, fn)
    end
end

function KWS_Automation:_CancelTimer(key)
    if type(self._runtime.cancelTimer) == "function" then
        self._runtime.cancelTimer(key)
    end
end

function KWS_Automation:_HasTimer(key)
    if type(self._runtime.hasTimer) == "function" then
        return self._runtime.hasTimer(key) and true or false
    end
    return false
end

function KWS_Automation:_IsGrouped()
    return type(self._runtime.isGrouped) == "function" and self._runtime.isGrouped() == true
end

function KWS_Automation:_IsGroupLeader()
    return type(self._runtime.isGroupLeader) == "function" and self._runtime.isGroupLeader() == true
end

function KWS_Automation:_GetGroupSize()
    if type(self._runtime.getGroupSize) == "function" then
        return tonumber(self._runtime.getGroupSize()) or 0
    end
    return 0
end

function KWS_Automation:_GetGroupMembers()
    if type(self._runtime.getGroupMembers) == "function" then
        local members = self._runtime.getGroupMembers()
        if type(members) == "table" then
            return members
        end
    end
    return {}
end

function KWS_Automation:_GetMyDisplayName()
    if type(self._runtime.getMyDisplayName) == "function" then
        local name = self._runtime.getMyDisplayName()
        return (type(name) == "string") and zo_strtrim(name) or ""
    end
    return ""
end

function KWS_Automation:_SetPhase(phase)
    self._state.phase = phase
    self._state.waitingForDrop = (phase == 1)
    self._state.waitingForRebuild = (phase == 2)
    local sv = self:_GetSV()
    if sv then
        sv.kalPhase = phase
    end
end

function KWS_Automation:_FindGroupUnitTagByName(targetName)
    local cleaned = (type(targetName) == "string") and zo_strtrim(targetName) or ""
    if cleaned == "" then return nil end
    local targetLower = Lower(cleaned)

    local members = self:_GetGroupMembers()
    for i = 1, #members do
        local m = members[i]
        if type(m) == "table" and m.unitTag then
            local accLower = (type(m.displayName) == "string") and Lower(zo_strtrim(m.displayName)) or ""
            if accLower ~= "" and accLower == targetLower then
                return m.unitTag
            end

            if type(m.charName) == "string" then
                local charLower = Lower(zo_strtrim(zo_strformat("<<1>>", m.charName)))
                if charLower ~= "" and charLower == targetLower then
                    return m.unitTag
                end
            end
        end
    end
    return nil
end

function KWS_Automation:_PassLeadTo(targetName)
    if not self:_IsGroupLeader() then
        return false, "I am not the group leader"
    end

    if self:_GetGroupSize() <= RAID_GROUP_THRESHOLD then
        return false, "Group size is 6 or less"
    end

    local cleaned = (type(targetName) == "string") and zo_strtrim(targetName) or ""
    if cleaned == "" then
        return false, "Target name is empty"
    end

    local unitTag = self:_FindGroupUnitTagByName(cleaned)
    if not unitTag then
        return false, "Target not found in current group"
    end

    if type(self._runtime.groupPromote) == "function" then
        self._runtime.groupPromote(unitTag)
    end
    return true, nil
end

function KWS_Automation:_ResetWorkflowState()
    self:_CancelTimer("kickPass")
    self:_CancelTimer("returnPass")

    self:_SetPhase(0)
    self._state.preKickGroupSize = 0
    self._state.lowestObservedGroupSize = 0
    self._state.lastObservedGroupSize = -1
    self._state.leadPassInProgress = false
    self._state.kickDone = false
    self._state.returnDone = false
    self._state.waitingForDrop = false
    self._state.waitingForRebuild = false
end

function KWS_Automation:_ArmPhase(phase, targetSize, observedSize)
    self:_CancelTimer("kickPass")
    self:_CancelTimer("returnPass")

    self:_SetPhase(phase)
    self._state.preKickGroupSize = targetSize
    self._state.lowestObservedGroupSize = observedSize
    self._state.lastObservedGroupSize = observedSize
    self._state.leadPassInProgress = true
end

function KWS_Automation:_ScheduleKickPass(delayMs, kicker)
    if self:_GetGroupSize() <= RAID_GROUP_THRESHOLD then return false end
    if self:_HasTimer("kickPass") then return false end

    self._state.leadPassInProgress = true
    self._state.kickDone = false

    self:_SetTimer("kickPass", math.max(0, tonumber(delayMs) or 0), function()
        local sv = self:_GetSV()
        if not (sv and sv.enabled and sv.enableAutoLead) then
            self._state.leadPassInProgress = false
            self:_NotifyStateChanged()
            return
        end
        if self:_GetGroupSize() <= RAID_GROUP_THRESHOLD then
            self._state.leadPassInProgress = false
            self:_NotifyStateChanged()
            return
        end

        local ok = self:_PassLeadTo(kicker)
        if ok then
            self._state.kickDone = true
            self:_Notice("Passed lead to Kicking Person: " .. tostring(kicker))
        else
            self:_Notice("Could not pass lead to Kicking Person (" .. tostring(kicker) .. ").")
        end
        self._state.leadPassInProgress = false
        self:_NotifyStateChanged()
    end)

    self:_NotifyStateChanged()
    return true
end

function KWS_Automation:_ScheduleReturnPass(delayMs)
    if self:_GetGroupSize() <= RAID_GROUP_THRESHOLD then return false end
    if self:_HasTimer("returnPass") then return false end

    self._state.leadPassInProgress = true
    self._state.returnDone = false

    self:_SetTimer("returnPass", math.max(0, tonumber(delayMs) or 0), function()
        local sv = self:_GetSV()
        if not (sv and sv.enabled and sv.enableAutoLead) then return end

        local nowSize = self:_GetGroupSize()
        local requiredSize = self._state.preKickGroupSize or 0
        if self._state.phase ~= 2 then return end
        if nowSize <= RAID_GROUP_THRESHOLD or requiredSize <= RAID_GROUP_THRESHOLD or nowSize < requiredSize then
            return
        end

        local actualLead = self._store:GetActualLead()
        if actualLead == "" then return end

        if Lower(actualLead) == Lower(self:_GetMyDisplayName()) then
            self:ResetWorkflow()
            return
        end

        local ok = self:_PassLeadTo(actualLead)
        if ok then
            self._state.returnDone = true
            self:_Notice("Passed lead back to Actual Lead: " .. tostring(actualLead))
        else
            self:_Notice("Could not pass lead back to Actual Lead (" .. tostring(actualLead) .. ").")
        end
        self:ResetWorkflow()
    end)

    self:_NotifyStateChanged()
    return true
end

function KWS_Automation:IsLocalPlayerConfiguredKicker()
    local kicker = self._store:GetKicker()
    if kicker == "" then return false end
    local myName = self:_GetMyDisplayName()
    if myName == "" then return false end
    return Lower(kicker) == Lower(myName)
end

function KWS_Automation:ResetWorkflow()
    self:_ResetWorkflowState()
    self:_NotifyStateChanged()
end

function KWS_Automation:ResetAll()
    self:_ResetWorkflowState()

    self:_CancelTimer("inviteTimeout")
    self:_CancelTimer("reinviteDelay")
    self:_CancelTimer("autoAccept")

    self._state.isProcessing = false
    self._state.pendingInvites = {}
    self._state.pendingKickSet = {}
    self._state.pendingKicksCount = 0
    self._state.autoAcceptActive = false
    self._state.autoAcceptUntilMs = 0
    self._state.autoAcceptLeader = ""

    self:_NotifyStateChanged()
end

function KWS_Automation:EnsureLocalKickerWorkflow()
    local sv = self:_GetSV()
    if not (sv and sv.enabled and sv.enableAutoLead) then return false end
    if self._state.phase ~= 0 then return false end
    if not self:_IsGroupLeader() then return false end
    if not self:IsLocalPlayerConfiguredKicker() then return false end

    local actualLead = self._store:GetActualLead()
    if actualLead == "" then return false end

    local currentSize = self:_GetGroupSize()
    if currentSize <= RAID_GROUP_THRESHOLD then return false end

    self:_ArmPhase(1, currentSize, currentSize)
    self:_NotifyStateChanged()
    return true
end

function KWS_Automation:EvaluateWorkflow()
    local sv = self:_GetSV()
    if not (sv and sv.enabled and sv.enableAutoLead) then
        return
    end

    self:EnsureLocalKickerWorkflow()

    if self._state.phase == 0 then
        return
    end

    local currentSize = self:_GetGroupSize()
    self._state.lastObservedGroupSize = currentSize

    if (self._state.preKickGroupSize or 0) <= RAID_GROUP_THRESHOLD or not self:_IsGrouped() then
        self:ResetWorkflow()
        return
    end

    if self._state.phase == 1 then
        if self._state.preKickGroupSize > RAID_GROUP_THRESHOLD and currentSize < self._state.preKickGroupSize then
            self._state.lowestObservedGroupSize = currentSize
            self:_SetPhase(2)
            self:_NotifyStateChanged()
        end
        return
    end

    if self._state.phase == 2 then
        if self._state.lowestObservedGroupSize == 0 or currentSize < self._state.lowestObservedGroupSize then
            self._state.lowestObservedGroupSize = currentSize
        end

        if self._state.preKickGroupSize > RAID_GROUP_THRESHOLD and currentSize >= self._state.preKickGroupSize then
            local returnDelayMs = (tonumber(sv.returnDelay) or 2) * 1000
            self:_ScheduleReturnPass(returnDelayMs)
        elseif self:_HasTimer("returnPass") then
            self:_CancelTimer("returnPass")
        end
    end
end

function KWS_Automation:CheckGroupState()
    local sv = self:_GetSV()
    if not (sv and sv.enabled and sv.enableAutoLead) then return end

    local currentSize = self:_GetGroupSize()
    if not self:_IsGrouped() or currentSize <= 1 then
        if self._state.phase ~= 0 or self._state.leadPassInProgress or self:_HasTimer("kickPass") or self:_HasTimer("returnPass") then
            self:ResetWorkflow()
        end
        return
    end

    if self._state.phase == 0 and currentSize <= RAID_GROUP_THRESHOLD then
        return
    end

    self._state.lastObservedGroupSize = currentSize
    self:EvaluateWorkflow()
end

function KWS_Automation:OnDifficultyReset()
    local sv = self:_GetSV()
    if not (sv and sv.enabled and sv.enableAutoLead) then return false end

    local currentSize = self:_GetGroupSize()
    if currentSize <= RAID_GROUP_THRESHOLD then return false end

    self._state.lastObservedGroupSize = currentSize
    self._state.preKickGroupSize = currentSize

    if self:IsLocalPlayerConfiguredKicker() then
        self:_ArmPhase(1, currentSize, currentSize)
        self:EvaluateWorkflow()
        self:_NotifyStateChanged()
        return true
    end

    local kicker = self._store:GetKicker()
    if kicker == "" then return false end
    if not self:_IsGroupLeader() then return false end

    local kickDelayMs = (tonumber(sv.kickDelay) or 2) * 1000
    return self:_ScheduleKickPass(kickDelayMs, kicker)
end

function KWS_Automation:ExecuteInvites()
    self:_CancelTimer("inviteTimeout")
    self:_CancelTimer("reinviteDelay")

    local invites = self._state.pendingInvites
    self._state.pendingInvites = {}
    self._state.pendingKickSet = {}
    self._state.pendingKicksCount = 0
    self._state.isProcessing = false

    local sentCount = 0
    if invites and #invites > 0 then
        for i = 1, #invites do
            local name = invites[i]
            if type(name) == "string" and name ~= "" then
                if type(self._runtime.groupInviteByName) == "function" then
                    self._runtime.groupInviteByName(name)
                end
                sentCount = sentCount + 1
            end
        end
        if sentCount > 0 then
            self:_Notice("Re-invited " .. tostring(sentCount) .. " players.")
        end
    end

    self:_NotifyStateChanged()
    return sentCount
end

function KWS_Automation:KickAndReinvite(selectedPlayers)
    if self._state.isProcessing then
        return false, "already_processing"
    end

    if not (self:_IsGrouped() and self:_IsGroupLeader()) then
        self:_Warn("You must be the group leader to kick players!")
        return false, "not_leader"
    end

    if type(selectedPlayers) ~= "table" then
        return false, "no_targets"
    end

    local selectedLookup = {}
    for name, isSelected in pairs(selectedPlayers) do
        if isSelected and type(name) == "string" then
            local key = Lower(zo_strtrim(name))
            if key ~= "" then
                selectedLookup[key] = true
            end
        end
    end

    local myLower = Lower(self:_GetMyDisplayName())
    local members = self:_GetGroupMembers()
    local targets = {}
    for i = 1, #members do
        local m = members[i]
        if type(m) == "table" and m.unitTag then
            local displayName = (type(m.displayName) == "string") and zo_strtrim(m.displayName) or ""
            local displayLower = Lower(displayName)
            local isSelf = (m.isPlayer == true) or (myLower ~= "" and displayLower == myLower)
            if not isSelf and displayName ~= "" and selectedLookup[displayLower] then
                targets[#targets + 1] = {
                    unitTag = m.unitTag,
                    displayName = displayName,
                }
            end
        end
    end

    if #targets == 0 then
        return false, "no_targets"
    end

    local sv = self:_GetSV()
    local groupSize = self:_GetGroupSize()
    if groupSize == 0 then
        groupSize = #members
    end

    if sv and sv.enabled and sv.enableAutoLead and self:IsLocalPlayerConfiguredKicker() then
        if groupSize > RAID_GROUP_THRESHOLD then
            if (self._state.preKickGroupSize or 0) <= RAID_GROUP_THRESHOLD then
                self._state.preKickGroupSize = groupSize
            end
            self:_ArmPhase(1, self._state.preKickGroupSize, groupSize)
        end
    end

    self._state.isProcessing = true
    self._state.pendingInvites = {}
    self._state.pendingKickSet = {}
    self._state.pendingKicksCount = 0

    for i = 1, #targets do
        local target = targets[i]
        self._state.pendingInvites[#self._state.pendingInvites + 1] = target.displayName
        self._state.pendingKickSet[Lower(target.displayName)] = true
        self._state.pendingKicksCount = self._state.pendingKicksCount + 1
        if type(self._runtime.groupKick) == "function" then
            self._runtime.groupKick(target.unitTag)
        end
    end

    self:_CancelTimer("inviteTimeout")
    self:_SetTimer("inviteTimeout", INVITE_TIMEOUT_MS, function()
        if self._state.isProcessing and self._state.pendingKicksCount > 0 then
            self:_Warn("Kick confirmation timeout reached. Forcing invites.")
            self:ExecuteInvites()
        end
    end)

    self:_NotifyStateChanged()
    return true, self._state.pendingKicksCount
end

function KWS_Automation:_ComputeAutoInviteAllowanceMs(sv)
    local reinviteDelay = tonumber(sv and sv.reinviteDelay) or 1
    local kickDelay = tonumber(sv and sv.kickDelay) or 2
    local configuredDelay = math.max(reinviteDelay, kickDelay)
    return math.max(AUTO_INVITE_ALLOWANCE_MS, (configuredDelay + 10) * 1000)
end

function KWS_Automation:_ArmAutoAccept(sv, leaderName)
    local allowanceMs = self:_ComputeAutoInviteAllowanceMs(sv)
    self._state.autoAcceptActive = true
    self._state.autoAcceptUntilMs = self:_NowMs() + allowanceMs
    self._state.autoAcceptLeader = (type(leaderName) == "string") and zo_strtrim(leaderName) or ""

    self:_CancelTimer("autoAccept")
    self:_SetTimer("autoAccept", allowanceMs, function()
        self._state.autoAcceptActive = false
        self._state.autoAcceptUntilMs = 0
        self._state.autoAcceptLeader = ""
        self:_NotifyStateChanged()
    end)
    self:_NotifyStateChanged()
end

function KWS_Automation:OnGroupMemberLeft(reason, isLocalPlayer, isLeader, memberDisplayName)
    local sv = self:_GetSV()
    if not (sv and sv.enabled) then return end

    if sv.useCCAGroupAutoInvite ~= false then
        local isKicked = (reason == GROUP_LEAVE_REASON_KICKED)
        local isDisbanded = (reason == GROUP_LEAVE_REASON_DISBAND)
        if isLocalPlayer and (isKicked or isDisbanded) then
            self:_ArmAutoAccept(sv, "")
        elseif (not isLocalPlayer) and isLeader and isDisbanded then
            self:_ArmAutoAccept(sv, memberDisplayName or "")
        end
    end

    if self._state.isProcessing and (not isLocalPlayer) and self._state.pendingKicksCount > 0 then
        local memberKey = (type(memberDisplayName) == "string") and Lower(zo_strtrim(memberDisplayName)) or ""
        if memberKey ~= "" and self._state.pendingKickSet[memberKey] then
            self._state.pendingKickSet[memberKey] = nil
            self._state.pendingKicksCount = math.max(0, self._state.pendingKicksCount - 1)

            if self._state.pendingKicksCount <= 0 then
                self:_CancelTimer("inviteTimeout")
                local delaySec = math.max(MIN_REINVITE_DELAY_SEC, tonumber(sv.reinviteDelay) or 1)
                local reinviteDelayMs = math.floor(delaySec * 1000 + 0.5)
                self:_SetTimer("reinviteDelay", reinviteDelayMs, function()
                    self:ExecuteInvites()
                end)
            end

            self:_NotifyStateChanged()
        end
    end

    if sv.enableAutoLead then
        self:CheckGroupState()
    end
end

function KWS_Automation:OnGroupInviteReceived(inviterCharacterName, inviterDisplayName)
    local sv = self:_GetSV()
    if not (sv and sv.enabled and (sv.useCCAGroupAutoInvite ~= false)) then
        return false
    end
    if not self._state.autoAcceptActive then
        return false
    end

    if self:_NowMs() > self._state.autoAcceptUntilMs then
        self._state.autoAcceptActive = false
        self._state.autoAcceptUntilMs = 0
        self._state.autoAcceptLeader = ""
        self:_CancelTimer("autoAccept")
        self:_NotifyStateChanged()
        return false
    end

    if self._state.autoAcceptLeader ~= "" then
        local inviterLower = (type(inviterDisplayName) == "string") and Lower(zo_strtrim(inviterDisplayName)) or ""
        if inviterLower == "" or inviterLower ~= Lower(self._state.autoAcceptLeader) then
            return false
        end
    end

    self._state.autoAcceptActive = false
    self._state.autoAcceptUntilMs = 0
    self._state.autoAcceptLeader = ""
    self:_CancelTimer("autoAccept")

    if type(self._runtime.acceptGroupInvite) == "function" then
        self._runtime.acceptGroupInvite()
    end

    local sender = (type(inviterDisplayName) == "string") and zo_strtrim(inviterDisplayName) or ""
    if sender == "" and type(inviterCharacterName) == "string" then
        sender = zo_strtrim(inviterCharacterName)
    end
    if sender == "" then
        sender = "leader"
    end
    self:_Notice("Auto-accepted group invite from " .. tostring(sender) .. ".")
    self:_NotifyStateChanged()
    return true
end

function KWS_Automation:GetState()
    return {
        phase = self._state.phase,
        isProcessing = self._state.isProcessing,
        pendingKicksCount = self._state.pendingKicksCount,
        pendingInvitesCount = #self._state.pendingInvites,
        autoAcceptActive = self._state.autoAcceptActive,
    }
end
