-- ============================================================================
-- KwibusRandomThings - Core/InstanceMonitor.lua
-- Shared module for ESO location classification, encounter-log policy
-- evaluation, and ref-counted zone / difficulty-reset event monitoring.
-- ============================================================================

KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

KRT.InstanceMonitor = KRT.InstanceMonitor or {}
local IM = KRT.InstanceMonitor

-- ============================================================================
-- Constants
-- ============================================================================

IM.DIFF_NORMAL = 1
IM.DIFF_VETERAN = 2

IM.LOC_NONE = "NONE"
IM.LOC_TRIAL = "TRIAL"
IM.LOC_DUNGEON = "DUNGEON"
IM.LOC_ARENA = "ARENA"
IM.LOC_HOUSE = "HOUSE"
IM.LOC_PVP = "PVP"

IM.TRIAL_ZONES = {
    [636] = true,  -- Hel Ra Citadel
    [638] = true,  -- Aetherian Archive
    [639] = true,  -- Sanctum Ophidia
    [725] = true,  -- Maw of Lorkhaj
    [975] = true,  -- Halls of Fabrication
    [1000] = true, -- Asylum Sanctorium
    [1051] = true, -- Cloudrest
    [1121] = true, -- Sunspire
    [1196] = true, -- Kyne's Aegis
    [1263] = true, -- Rockgrove
    [1344] = true, -- Dreadsail Reef
    [1420] = true, -- Sanity's Edge
    [1478] = true, -- Lucent Citadel
    [1548] = true, -- Ossein Cage
}

IM.ARENA_ZONES = {
    [635] = true,  -- Dragonstar Arena
    [677] = true,  -- Maelstrom Arena
    [1082] = true, -- Blackrose Prison
    [1227] = true, -- Vateshran Hollows
}

KRT.TRIAL_ZONES = IM.TRIAL_ZONES
KRT.ARENA_ZONES = IM.ARENA_ZONES

-- ============================================================================
-- Location Classification & Policy
-- ============================================================================

function IM.ClassifyLocation(snapshot)
    if type(snapshot) ~= "table" then
        return IM.LOC_NONE, false
    end

    -- 1. Housing
    if (snapshot.houseOwner and snapshot.houseOwner ~= "")
        or (snapshot.zoneHouseId and snapshot.zoneHouseId > 0) then
        return IM.LOC_HOUSE, false
    end

    -- 2. PvP
    if snapshot.isBattleground
        or snapshot.isImperialCity
        or snapshot.isCyrodiil
        or snapshot.isAvAWorld then
        return IM.LOC_PVP, false
    end

    local zoneId = snapshot.zoneId
    local zoneDifficulty = snapshot.zoneDifficulty
    local diffNone = (snapshot.difficultyNone ~= nil) and snapshot.difficultyNone or 0
    local diffVet = (snapshot.difficultyVeteran ~= nil) and snapshot.difficultyVeteran or IM.DIFF_VETERAN

    -- 3. Instance with difficulty
    if zoneDifficulty ~= nil and zoneDifficulty ~= diffNone then
        local isVet = (zoneDifficulty == diffVet)

        if zoneId and IM.TRIAL_ZONES[zoneId] then
            return IM.LOC_TRIAL, isVet
        end
        if zoneId and IM.ARENA_ZONES[zoneId] then
            return IM.LOC_ARENA, isVet
        end
        if snapshot.isEndlessDungeon then
            return IM.LOC_ARENA, isVet
        end
        if snapshot.isReviveCounterRaid
            or (snapshot.reviveCounter and snapshot.reviveCounter > 0)
            or (snapshot.raidId and snapshot.raidId > 0) then
            return IM.LOC_TRIAL, isVet
        end

        return IM.LOC_DUNGEON, isVet
    end

    -- 4. Fallback (zone tables & endless dungeon failsafe when difficulty is NONE/nil)
    if zoneId and IM.TRIAL_ZONES[zoneId] then
        return IM.LOC_TRIAL, false
    end
    if zoneId and IM.ARENA_ZONES[zoneId] then
        return IM.LOC_ARENA, false
    end
    if snapshot.isEndlessDungeon then
        return IM.LOC_ARENA, false
    end

    return IM.LOC_NONE, false
end

function IM.ShouldLogEncounter(locType, isVet, policy)
    if not (policy and policy.enabled) then
        return false
    end

    if locType == IM.LOC_HOUSE then
        return policy.logHouses == true
    end
    if locType == IM.LOC_PVP then
        return policy.logPvP == true
    end
    if locType == IM.LOC_NONE then
        return false
    end

    if (not isVet) and (not policy.logNormal) then
        return false
    end

    if locType == IM.LOC_TRIAL then
        return policy.logTrials == true
    end
    if locType == IM.LOC_DUNGEON then
        return policy.logDungeons == true
    end
    if locType == IM.LOC_ARENA then
        return policy.logArenas == true
    end

    return false
end

-- ============================================================================
-- ESO Snapshot & Difficulty Readers
-- ============================================================================

local function ReadLocationSnapshot()
    local reviveCounter = GetCurrentRaidStartingReviveCounters() or 0
    if reviveCounter <= 0 then
        reviveCounter = GetRaidReviveCountersRemaining() or 0
    end

    return {
        houseOwner = GetCurrentHouseOwner(),
        zoneHouseId = GetCurrentZoneHouseId(),
        isBattleground = IsActiveWorldBattleground(),
        isImperialCity = IsInImperialCity(),
        isCyrodiil = IsInCyrodiil(),
        isAvAWorld = IsPlayerInAvAWorld(),
        zoneDifficulty = GetCurrentZoneDungeonDifficulty(),
        difficultyNone = DUNGEON_DIFFICULTY_NONE,
        difficultyVeteran = DUNGEON_DIFFICULTY_VETERAN,
        zoneId = GetZoneId(GetUnitZoneIndex("player")),
        isReviveCounterRaid = IsPlayerInReviveCounterRaid(),
        reviveCounter = reviveCounter,
        raidId = GetCurrentParticipatingRaidId(),
        isEndlessDungeon = IsInstanceEndlessDungeon(),
    }
end

local function ReadEffectiveDifficulty()
    if IsUnitGrouped("player") then
        return IsGroupUsingVeteranDifficulty() and IM.DIFF_VETERAN or IM.DIFF_NORMAL
    end
    return IsUnitUsingVeteranDifficulty("player") and IM.DIFF_VETERAN or IM.DIFF_NORMAL
end

-- ============================================================================
-- Internal State & Helpers
-- ============================================================================

local _locationSubs = {}
local _diffSubs = {}
local _subCount = 0
local _eventsRegistered = false

local _isZoning = false
local _lastActivatedMs = nil
local _currentDiff = nil

local function CancelSubTimer(sub)
    sub.timerNonce = (sub.timerNonce or 0) + 1
    if sub.timerHandle ~= nil then
        local handle = sub.timerHandle
        sub.timerHandle = nil
        zo_removeCallLater(handle)
    end
end

local function CancelAllDiffTimers()
    for _, sub in pairs(_diffSubs) do
        CancelSubTimer(sub)
    end
end

local function NotifyLocationSubs(reason)
    if not next(_locationSubs) then
        return
    end

    local locType, isVet = IM.GetCurrentLocation()
    local snapshot = {}
    for _, sub in pairs(_locationSubs) do
        snapshot[#snapshot + 1] = sub
    end

    for i = 1, #snapshot do
        local sub = snapshot[i]
        if sub.active then
            sub.fn(locType, isVet, reason)
        end
    end
end

local function IsLocalGroupMemberEvent(memberName, isLocalPlayer)
    if isLocalPlayer == true then
        return true
    end
    if type(memberName) == "string" and memberName ~= "" then
        local playerName = GetUnitName("player")
        if playerName ~= "" and memberName == playerName then
            return true
        end
    end
    return false
end

-- ============================================================================
-- ESO Event Handlers
-- ============================================================================

local function OnPlayerDeactivated()
    _isZoning = true
    CancelAllDiffTimers()
end

local function OnPlayerActivated()
    _isZoning = false
    _lastActivatedMs = GetGameTimeMilliseconds()
    _currentDiff = ReadEffectiveDifficulty()
    CancelAllDiffTimers()
    NotifyLocationSubs("activated")
end

local function OnZoneChanged()
    NotifyLocationSubs("zone_changed")
end

local function OnGroupMemberChanged(_, memberName, _, isLocalPlayer)
    if IsLocalGroupMemberEvent(memberName, isLocalPlayer) then
        _currentDiff = ReadEffectiveDifficulty()
    end
end

local function HandleDifficultyChanged(isVetFlag)
    local newDiff
    if type(isVetFlag) == "boolean" then
        newDiff = isVetFlag and IM.DIFF_VETERAN or IM.DIFF_NORMAL
    else
        newDiff = ReadEffectiveDifficulty()
    end

    NotifyLocationSubs("difficulty_changed")

    if _isZoning then
        return
    end
    if _currentDiff == nil then
        _currentDiff = ReadEffectiveDifficulty()
    end
    if newDiff == _currentDiff then
        return
    end

    local prevDiff = _currentDiff
    _currentDiff = newDiff

    if not next(_diffSubs) then
        return
    end

    local now = GetGameTimeMilliseconds()
    local snapshot = {}
    for _, sub in pairs(_diffSubs) do
        snapshot[#snapshot + 1] = sub
    end

    for i = 1, #snapshot do
        local sub = snapshot[i]
        if sub.active then
            local inGrace = sub.activationGraceMs > 0
                and _lastActivatedMs ~= nil
                and (now - _lastActivatedMs) < sub.activationGraceMs

            if not inGrace then
                if sub.debounceMs > 0 then
                    CancelSubTimer(sub)
                    local myNonce = sub.timerNonce
                    local fired = false
                    local handle = zo_callLater(function()
                        fired = true
                        if not sub.active or sub.timerNonce ~= myNonce then
                            return
                        end
                        sub.timerHandle = nil
                        sub.fn(newDiff, prevDiff)
                    end, sub.debounceMs)
                    if (not fired) and sub.active and sub.timerNonce == myNonce then
                        sub.timerHandle = handle
                    end
                else
                    sub.fn(newDiff, prevDiff)
                end
            end
        end
    end
end

local function OnVetDifficultyChanged(_, unitTagOrIsVet, isDifficult)
    local isVetFlag
    if type(isDifficult) == "boolean" then
        isVetFlag = isDifficult
    elseif type(unitTagOrIsVet) == "boolean" then
        isVetFlag = unitTagOrIsVet
    end
    HandleDifficultyChanged(isVetFlag)
end

local function OnGroupVetDifficultyChanged(_, isVeteranDifficulty)
    local isVetFlag
    if type(isVeteranDifficulty) == "boolean" then
        isVetFlag = isVeteranDifficulty
    end
    HandleDifficultyChanged(isVetFlag)
end

-- ============================================================================
-- Ref-Counted Event Lifecycle (0 -> 1 register, 1 -> 0 unregister)
-- ============================================================================

local EVENT_SPECS = {
    { event = EVENT_PLAYER_ACTIVATED,                 ns = "KRT_InstanceMonitor_Activated",    handler = OnPlayerActivated },
    { event = EVENT_PLAYER_DEACTIVATED,               ns = "KRT_InstanceMonitor_Deactivated",  handler = OnPlayerDeactivated },
    { event = EVENT_ZONE_CHANGED,                     ns = "KRT_InstanceMonitor_ZoneChanged",  handler = OnZoneChanged },
    { event = EVENT_VETERAN_DIFFICULTY_CHANGED,       ns = "KRT_InstanceMonitor_VetDiff",      handler = OnVetDifficultyChanged },
    { event = EVENT_GROUP_VETERAN_DIFFICULTY_CHANGED, ns = "KRT_InstanceMonitor_GroupVetDiff", handler = OnGroupVetDifficultyChanged },
    { event = EVENT_GROUP_MEMBER_JOINED,              ns = "KRT_InstanceMonitor_GroupJoined",  handler = OnGroupMemberChanged },
    { event = EVENT_GROUP_MEMBER_LEFT,                ns = "KRT_InstanceMonitor_GroupLeft",    handler = OnGroupMemberChanged },
}

local function RegisterEvents()
    if _eventsRegistered then return end
    _eventsRegistered = true
    _currentDiff = ReadEffectiveDifficulty()

    for i = 1, #EVENT_SPECS do
        local spec = EVENT_SPECS[i]
        EVENT_MANAGER:RegisterForEvent(spec.ns, spec.event, spec.handler)
    end
end

local function UnregisterEvents()
    CancelAllDiffTimers()
    if not _eventsRegistered then return end
    _eventsRegistered = false

    for i = 1, #EVENT_SPECS do
        local spec = EVENT_SPECS[i]
        EVENT_MANAGER:UnregisterForEvent(spec.ns, spec.event)
    end
end

local function IncrementSubscribers()
    local prev = _subCount
    _subCount = prev + 1
    if prev == 0 then
        RegisterEvents()
    end
end

local function DecrementSubscribers()
    if _subCount <= 0 then return end
    _subCount = _subCount - 1
    if _subCount == 0 then
        UnregisterEvents()
    end
end

-- ============================================================================
-- Public Subscriptions & Queries
-- ============================================================================

local function NoOp() end

function IM.SubscribeLocation(id, fn)
    if id == nil or type(fn) ~= "function" then
        return NoOp
    end

    local existing = _locationSubs[id]
    if existing then
        existing.active = false
    else
        IncrementSubscribers()
    end

    local entry = {
        id = id,
        fn = fn,
        active = true,
    }
    _locationSubs[id] = entry

    return function()
        if not entry.active then return end
        entry.active = false
        if _locationSubs[id] == entry then
            _locationSubs[id] = nil
            DecrementSubscribers()
        end
    end
end

function IM.SubscribeDifficultyReset(id, fn, opts)
    if id == nil or type(fn) ~= "function" then
        return NoOp
    end

    local options = (type(opts) == "table") and opts or {}
    local existing = _diffSubs[id]
    if existing then
        CancelSubTimer(existing)
        existing.active = false
    else
        IncrementSubscribers()
    end

    local entry = {
        id = id,
        fn = fn,
        debounceMs = tonumber(options.debounceMs) or 0,
        activationGraceMs = tonumber(options.activationGraceMs) or 0,
        timerHandle = nil,
        timerNonce = 0,
        active = true,
    }
    _diffSubs[id] = entry

    return function()
        if not entry.active then return end
        entry.active = false
        CancelSubTimer(entry)
        if _diffSubs[id] == entry then
            _diffSubs[id] = nil
            DecrementSubscribers()
        end
    end
end

function IM.GetCurrentLocation()
    return IM.ClassifyLocation(ReadLocationSnapshot())
end

function IM.IsTrial()
    local locType = IM.GetCurrentLocation()
    return locType == IM.LOC_TRIAL
end

function IM.GetEffectiveDifficulty()
    return ReadEffectiveDifficulty()
end

function IM.IsZoning()
    return _isZoning == true
end

function IM.Reset()
    CancelAllDiffTimers()

    for _, sub in pairs(_locationSubs) do
        sub.active = false
    end
    for _, sub in pairs(_diffSubs) do
        sub.active = false
    end

    _locationSubs = {}
    _diffSubs = {}
    _subCount = 0

    UnregisterEvents()

    _isZoning = false
    _lastActivatedMs = nil
    _currentDiff = nil
end
