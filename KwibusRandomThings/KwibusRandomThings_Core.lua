-- =========================================================
-- KwibusRandomThings Core
-- =========================================================

local ADDON_NAME = "KwibusRandomThings"
local ADDON_VERSION = "1.8.5"

-- Global umbrella table (modules attach to this)
KwibusRandomThings = KwibusRandomThings or {}
local KRT = KwibusRandomThings

KRT.name = ADDON_NAME
KRT.version = ADDON_VERSION
KRT.sv = nil
KRT.modules = {}
KRT.modulesById = {}
KRT._preLoadSV = {}

-- =========================================================
-- Shared Helpers
-- =========================================================

function KRT.DeepCopy(val)
    if type(val) ~= "table" then return val end
    return ZO_DeepTableCopy(val)
end

function KRT.DeepMergeDefaults(target, source)
    if type(target) ~= "table" or type(source) ~= "table" then return target end
    for k, v in pairs(source) do
        if type(v) == "table" then
            if type(target[k]) == "table" then
                KRT.DeepMergeDefaults(target[k], v)
            elseif target[k] == nil then
                target[k] = ZO_DeepTableCopy(v)
            end
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end

function KRT.ClearTable(t)
    if type(t) ~= "table" then return end
    ZO_ClearTable(t)
end

local function Clamp01(x)
    return zo_clamp(tonumber(x) or 0, 0, 1)
end

function KRT.RGBToHex(r, g, b)
    local R = math.floor(Clamp01(r) * 255 + 0.5)
    local G = math.floor(Clamp01(g) * 255 + 0.5)
    local B = math.floor(Clamp01(b) * 255 + 0.5)
    return string.format("|c%02X%02X%02X", R, G, B)
end

function KRT.IsNonEmptyString(s)
    return type(s) == "string" and s ~= ""
end

-- =========================================================
-- Next-Frame Debounce Batcher
-- =========================================================

-- Static dual-queue executor prevents inline closure/table allocations and batches debounces
local _debounceQueue = {}
local _processingQueue = {}
local _isDebounceScheduled = false
local _debounceTimerHandle = nil

local function CancelDebounceTimerIfEmpty()
    if _isDebounceScheduled and next(_debounceQueue) == nil then
        _isDebounceScheduled = false
        local handle = _debounceTimerHandle
        _debounceTimerHandle = nil
        if handle ~= nil then
            zo_removeCallLater(handle)
        end
    end
end

local function ProcessDebounceQueue()
    _isDebounceScheduled = false
    _debounceTimerHandle = nil
    _debounceQueue, _processingQueue = _processingQueue, _debounceQueue
    for key, fn in pairs(_processingQueue) do
        _processingQueue[key] = nil
        if type(fn) == "function" then
            fn()
        end
    end
    ZO_ClearTable(_processingQueue)
end

function KRT.DebounceNextFrame(key, fn)
    if key == nil then return end
    if type(fn) ~= "function" then
        _debounceQueue[key] = nil
        CancelDebounceTimerIfEmpty()
        return
    end
    _debounceQueue[key] = fn
    if not _isDebounceScheduled then
        _isDebounceScheduled = true
        local handle = zo_callLater(ProcessDebounceQueue, 0)
        if _isDebounceScheduled then
            _debounceTimerHandle = handle
        end
    end
end

function KRT.CancelDebounce(key)
    if key == nil then return end
    _debounceQueue[key] = nil
    CancelDebounceTimerIfEmpty()
end

-- =========================================================
-- Shared SavedVariables Accessor (Copy-Safe)
-- =========================================================

function KRT.GetModuleSV(id, defaults)
    if not id then
        return KRT.DeepCopy(defaults or {})
    end
    if KRT.sv then
        if type(KRT.sv[id]) ~= "table" then
            KRT.sv[id] = KRT.DeepCopy(defaults or {})
        end
        return KRT.sv[id]
    end
    if type(KRT._preLoadSV[id]) ~= "table" then
        KRT._preLoadSV[id] = KRT.DeepCopy(defaults or {})
    end
    return KRT._preLoadSV[id]
end

-- =========================================================
-- Managed Module Lifecycle & Registry
-- =========================================================

local ModuleMixin = ZO_Object:Subclass()

function ModuleMixin:SV()
    if KRT.sv then
        if self._svCache == nil then
            self._svCache = KRT.GetModuleSV(self.id, self.defaults)
        end
        return self._svCache
    end
    return KRT.GetModuleSV(self.id, self.defaults)
end

function ModuleMixin:IsEnabled()
    local sv = self:SV()
    if sv and sv.enabled ~= nil then
        return sv.enabled == true
    end
    if self.defaults and self.defaults.enabled ~= nil then
        return self.defaults.enabled == true
    end
    return true
end

function ModuleMixin:IsActive()
    return self._active == true
end

function ModuleMixin:RegisterEvent(event, filtersOrFn, maybeFn)
    local filters, fn
    if type(filtersOrFn) == "function" then
        fn = filtersOrFn
    else
        filters = filtersOrFn
        fn = maybeFn
    end
    return self:RegisterEventNamed(tostring(event), event, filters, fn)
end

function ModuleMixin:RegisterEventNamed(key, event, filters, fn)
    if key == nil or event == nil or type(fn) ~= "function" then return end
    self:UnregisterEvent(key)
    local ns = "KRT_" .. tostring(self.id) .. "_ev_" .. tostring(key)
    self._events[key] = { ns = ns, event = event }
    EVENT_MANAGER:RegisterForEvent(ns, event, fn)
    if type(filters) == "table" then
        for _, f in ipairs(filters) do
            if type(f) == "table" and f[1] ~= nil then
                EVENT_MANAGER:AddFilterForEvent(ns, event, f[1], f[2])
            end
        end
    end
end

function ModuleMixin:UnregisterEvent(eventOrKey)
    if eventOrKey == nil then return end
    local rec = self._events[eventOrKey]
    local lookupKey = eventOrKey
    if not rec then
        local strKey = tostring(eventOrKey)
        rec = self._events[strKey]
        lookupKey = strKey
    end
    if rec then
        self._events[lookupKey] = nil
        EVENT_MANAGER:UnregisterForEvent(rec.ns, rec.event)
    end
end

function ModuleMixin:UnregisterAllEvents()
    for key, rec in pairs(self._events) do
        self._events[key] = nil
        if rec then
            EVENT_MANAGER:UnregisterForEvent(rec.ns, rec.event)
        end
    end
end

function ModuleMixin:RegisterUpdate(key, intervalMs, fn)
    if key == nil or type(fn) ~= "function" then return end
    self:UnregisterUpdate(key)
    local ns = "KRT_" .. tostring(self.id) .. "_upd_" .. tostring(key)
    self._updates[key] = ns
    EVENT_MANAGER:RegisterForUpdate(ns, intervalMs, fn)
end

function ModuleMixin:UnregisterUpdate(key)
    if key == nil then return end
    local ns = self._updates[key]
    if ns then
        self._updates[key] = nil
        EVENT_MANAGER:UnregisterForUpdate(ns)
    end
end

function ModuleMixin:UnregisterAllUpdates()
    for key, ns in pairs(self._updates) do
        self._updates[key] = nil
        if ns then
            EVENT_MANAGER:UnregisterForUpdate(ns)
        end
    end
end

function ModuleMixin:HasUpdate(key)
    if key == nil then return false end
    return self._updates[key] ~= nil
end

function ModuleMixin:SetTimer(key, delayMs, fn)
    if key == nil or type(fn) ~= "function" then return nil end
    self:CancelTimer(key)
    local myHandle
    local fired = false
    local function wrapper()
        fired = true
        if myHandle ~= nil and self._timers[key] == myHandle then
            self._timers[key] = nil
        end
        fn()
    end
    myHandle = zo_callLater(wrapper, delayMs)
    if not fired and myHandle ~= nil then
        self._timers[key] = myHandle
    end
    return myHandle
end

function ModuleMixin:CancelTimer(key)
    if key == nil then return end
    local handle = self._timers[key]
    if handle ~= nil then
        self._timers[key] = nil
        zo_removeCallLater(handle)
    end
end

function ModuleMixin:CancelAllTimers()
    for key, handle in pairs(self._timers) do
        self._timers[key] = nil
        if handle ~= nil then
            zo_removeCallLater(handle)
        end
    end
end

function ModuleMixin:HasTimer(key)
    if key == nil then return false end
    return self._timers[key] ~= nil
end

function ModuleMixin:TrackUnsubscriber(key, unsubFn)
    if key == nil then return end
    local prev = self._cleanups[key]
    if type(prev) == "function" then
        self._cleanups[key] = nil
        prev()
    end
    if type(unsubFn) == "function" then
        self._cleanups[key] = unsubFn
    end
end

function ModuleMixin:RemoveCleanup(key)
    if key == nil then return end
    local fn = self._cleanups[key]
    if fn ~= nil then
        self._cleanups[key] = nil
        if type(fn) == "function" then
            fn()
        end
    end
end

function ModuleMixin:RunAllCleanups()
    for key, fn in pairs(self._cleanups) do
        self._cleanups[key] = nil
        if type(fn) == "function" then
            fn()
        end
    end
end

function ModuleMixin:Activate()
    if self._active then return end
    self._active = true
    if type(self.OnActivate) == "function" then
        self:OnActivate(self:SV())
    end
end

function ModuleMixin:Deactivate()
    self:CancelAllTimers()
    self:UnregisterAllUpdates()
    self:UnregisterAllEvents()
    self:RunAllCleanups()
    if self._active then
        self._active = false
        if type(self.OnDeactivate) == "function" then
            self:OnDeactivate(self:SV())
        end
    end
end

function ModuleMixin:SetEnabled(bool)
    local enabled = (bool == true)
    local sv = self:SV()
    if sv then
        sv.enabled = enabled
    end
    if enabled then
        self:Activate()
    else
        self:Deactivate()
    end
end

local function AttachLifecycle(mod)
    mod._events = mod._events or {}
    mod._updates = mod._updates or {}
    mod._timers = mod._timers or {}
    mod._cleanups = mod._cleanups or {}
    mod._active = mod._active or false
    mod._svCache = nil
    setmetatable(mod, { __index = ModuleMixin })
end

function KRT.RegisterModule(mod)
    if type(mod) ~= "table" then return nil end
    if not KRT.IsNonEmptyString(mod.id) then return nil end

    AttachLifecycle(mod)

    local existing = KRT.modulesById[mod.id]
    if existing == mod then
        return mod
    elseif existing then
        for i, m in ipairs(KRT.modules) do
            if m.id == mod.id then
                KRT.modules[i] = mod
                break
            end
        end
    else
        table.insert(KRT.modules, mod)
    end

    KRT.modulesById[mod.id] = mod
    return mod
end

function KRT.DefineModule(spec)
    if type(spec) ~= "table" then return nil end
    return KRT.RegisterModule(spec)
end

-- =========================================================
-- Unified LAM-2.0 Tabbed Settings Panel
-- =========================================================

function KRT._ComputeTabGrid(count, totalWidth, opts)
    count = math.floor(tonumber(count) or 0)
    totalWidth = tonumber(totalWidth) or 0
    opts = opts or {}

    local maxPerRow = opts.maxPerRow or 4
    if maxPerRow < 1 then maxPerRow = 1 end
    local spacingX = opts.spacingX or 4
    local spacingY = opts.spacingY or 4
    local btnHeight = opts.btnHeight or 22

    if count <= 0 then
        return {
            numRows = 0,
            itemsPerRow = 0,
            totalHeight = 0,
            cells = {},
        }
    end

    local numRows = math.ceil(count / maxPerRow)
    if numRows < 1 then numRows = 1 end
    local itemsPerRow = math.ceil(count / numRows)
    local totalHeight = numRows * btnHeight + (numRows - 1) * spacingY

    local cells = {}
    for i = 1, count do
        local row = math.floor((i - 1) / itemsPerRow)
        local col = (i - 1) % itemsPerRow

        local startIdx = row * itemsPerRow + 1
        local endIdx = math.min((row + 1) * itemsPerRow, count)
        local rowCount = endIdx - startIdx + 1
        local w = math.floor((totalWidth - (rowCount - 1) * spacingX) / rowCount)
        if w < 0 then w = 0 end

        cells[i] = {
            x = col * (w + spacingX),
            y = row * (btnHeight + spacingY),
            w = w,
            h = btnHeight,
        }
    end

    return {
        numRows = numRows,
        itemsPerRow = itemsPerRow,
        totalHeight = totalHeight,
        cells = cells,
    }
end

local function BuildUnifiedSettings()
    local LAM = LibAddonMenu2

    local panelData = {
        type = "panel",
        name = "kwibus random things",
        displayName = "kwibus random things |caaaaaav" .. ADDON_VERSION .. "|r",
        author = "|ce6202dKwiebe-Kwibus|r",
        version = ADDON_VERSION,
        registerForRefresh = true,
        registerForDefaults = true,
    }

    local moduleList = {}
    local moduleMap = {}
    local options = {}

    local function StripColorCodes(str)
        if type(str) ~= "string" then return "" end
        return str:gsub("|c%x%x%x%x%x%x", ""):gsub("|r", "")
    end

    for _, mod in ipairs(KRT.modules) do
        if mod.id and mod.GetLAMSubmenu then
            local sub = mod:GetLAMSubmenu()
            if sub and sub.controls then
                local clean = StripColorCodes(sub.name or mod.id)
                if clean == "" then clean = mod.id:upper() end
                local tabLabel = mod.tabName or mod.shortName or clean

                local item = {
                    id = mod.id,
                    mod = mod,
                    cleanName = clean,
                    tabName = tabLabel,
                    displayName = sub.name or ("|cFFD700" .. clean .. "|r"),
                    submenuData = sub,
                }
                table.insert(moduleList, item)
                moduleMap[mod.id] = item

                sub.reference = "KRT_Submenu_" .. mod.id
                table.insert(options, sub)
            end
        end
    end

    if #moduleList == 0 then return end

    local activeModuleId = moduleList[1].id
    if KRT.sv and KRT.sv.lastActiveModule and moduleMap[KRT.sv.lastActiveModule] then
        activeModuleId = KRT.sv.lastActiveModule
    end

    local panelControl = nil
    local tabBar = nil
    local loadingLabel = nil
    local tabButtons = {}
    local submenus = {}
    local isInitialized = false
    local isLayingOut = false
    local lastLayoutWidth = nil
    local controlsReady = false

    local function GetHeaderBottomY(panel)
        local bottom = 54
        if panel and panel.info and panel.info.GetBottom and panel.GetTop then
            local b = panel.info:GetBottom() - panel:GetTop()
            if b and b > 20 then
                bottom = b
            end
        end
        return bottom + 8
    end

    local function LayoutTabs(force)
        if isLayingOut or not tabBar or not panelControl then return end
        local panelWidth = math.floor((panelControl:GetWidth() or 0) + 0.5)
        if not force and lastLayoutWidth == panelWidth then return end

        isLayingOut = true
        lastLayoutWidth = panelWidth

        local totalWidth = tabBar:GetWidth()
        if totalWidth <= 0 then
            totalWidth = panelControl:GetWidth() - 24
        end
        if totalWidth <= 0 then
            totalWidth = 750
        end

        local topOffsetY = GetHeaderBottomY(panelControl)
        tabBar:ClearAnchors()
        tabBar:SetAnchor(TOPLEFT, panelControl, TOPLEFT, 0, topOffsetY)
        tabBar:SetAnchor(TOPRIGHT, panelControl, TOPRIGHT, -14, topOffsetY)

        local grid = KRT._ComputeTabGrid(#moduleList, totalWidth)
        tabBar:SetHeight(grid.totalHeight)

        for i, btn in ipairs(tabButtons) do
            local cell = grid.cells[i]
            if cell then
                btn:ClearAnchors()
                btn:SetAnchor(TOPLEFT, tabBar, TOPLEFT, cell.x, cell.y)
                btn:SetDimensions(cell.w, cell.h)
            end
        end

        if panelControl.container then
            panelControl.container:ClearAnchors()
            panelControl.container:SetAnchor(TOPLEFT, tabBar, BOTTOMLEFT, 0, 8)
            panelControl.container:SetAnchor(BOTTOMRIGHT, panelControl, BOTTOMRIGHT, -3, -3)
        end

        isLayingOut = false
    end

    local function SwitchToModule(targetId)
        if not targetId or not moduleMap[targetId] then return end
        activeModuleId = targetId
        if KRT.sv then
            KRT.sv.lastActiveModule = targetId
        end

        for i, item in ipairs(moduleList) do
            local btn = tabButtons[i]
            if btn then
                if item.id == activeModuleId then
                    btn:SetText("|cFFD700[ " .. item.tabName .. " ]|r")
                else
                    btn:SetText("|cCCCCCC" .. item.tabName .. "|r")
                end
            end
        end

        for _, item in ipairs(moduleList) do
            local subCtrl = submenus[item.id]
            if subCtrl then
                if item.id == activeModuleId then
                    subCtrl:SetHidden(false)
                    subCtrl.open = true
                    if subCtrl.scroll then
                        subCtrl.scroll:SetResizeToFitDescendents(true)
                        subCtrl.scroll:SetResizeToFitConstrains(ANCHOR_CONSTRAINS_XY)
                        subCtrl.scroll:SetResizeToFitPadding(5, 20)
                    end
                    subCtrl:ClearAnchors()
                    subCtrl:SetAnchor(TOPLEFT, panelControl.scroll, TOPLEFT, 0, 0)
                    subCtrl:SetAnchor(TOPRIGHT, panelControl.scroll, TOPRIGHT, 0, 0)
                else
                    subCtrl:SetHidden(true)
                    subCtrl.open = false
                    if subCtrl.scroll then
                        subCtrl.scroll:SetResizeToFitDescendents(false)
                        subCtrl.scroll:SetHeight(0)
                    end
                end
            end
        end

        if panelControl and panelControl.container then
            ZO_Scroll_ResetToTop(panelControl.container)
        end
    end

    local function InitializeTabBar(panel)
        if isInitialized or not panel then return end
        isInitialized = true

        local wm = WINDOW_MANAGER

        tabBar = wm:CreateControl("KRT_SettingsTabBar", panel, CT_CONTROL)
        local topOffsetY = GetHeaderBottomY(panel)
        tabBar:SetAnchor(TOPLEFT, panel, TOPLEFT, 0, topOffsetY)
        tabBar:SetAnchor(TOPRIGHT, panel, TOPRIGHT, -14, topOffsetY)
        tabBar:SetHeight(74)

        if panel.container then
            panel.container:ClearAnchors()
            panel.container:SetAnchor(TOPLEFT, tabBar, BOTTOMLEFT, 0, 8)
            panel.container:SetAnchor(BOTTOMRIGHT, panel, BOTTOMRIGHT, -3, -3)
            panel.container:SetHidden(true)
        end

        loadingLabel = wm:CreateControl("KRT_SettingsLoadingLabel", panel, CT_LABEL)
        loadingLabel:SetFont("ZoFontWinH3")
        loadingLabel:SetColor(0.8, 0.8, 0.8, 1)
        loadingLabel:SetHorizontalAlignment(TEXT_ALIGN_CENTER)
        loadingLabel:SetVerticalAlignment(TEXT_ALIGN_CENTER)
        loadingLabel:SetText("Loading...")
        loadingLabel:SetAnchor(TOPLEFT, tabBar, BOTTOMLEFT, 0, 8)
        loadingLabel:SetAnchor(BOTTOMRIGHT, panel, BOTTOMRIGHT, -3, -3)
        loadingLabel:SetHidden(false)

        tabButtons = {}
        for _, item in ipairs(moduleList) do
            local btn = wm:CreateControlFromVirtual("KRT_TabBtn_" .. item.id, tabBar, "ZO_DefaultButton")
            btn:SetFont("ZoFontGameSmall")
            local isCurrent = (item.id == activeModuleId)
            btn:SetText(isCurrent and ("|cFFD700[ " .. item.tabName .. " ]|r") or ("|cCCCCCC" .. item.tabName .. "|r"))
            btn.data = { tooltipText = "Switch to " .. item.cleanName .. " settings" }
            btn:SetHandler("OnMouseEnter", ZO_Options_OnMouseEnter)
            btn:SetHandler("OnMouseExit", ZO_Options_OnMouseExit)
            btn:SetHandler("OnClicked", function()
                PlaySound(SOUNDS.MENU_BAR_CLICK)
                SwitchToModule(item.id)
            end)
            table.insert(tabButtons, btn)
        end

        tabBar:SetHandler("OnRectChanged", function() LayoutTabs(false) end)
        ZO_PostHookHandler(panel, "OnRectChanged", function() LayoutTabs(false) end)
        LayoutTabs(true)
    end

    panelControl = LAM:RegisterAddonPanel(ADDON_NAME .. "_Panel", panelData)
    InitializeTabBar(panelControl)
    LAM:RegisterOptionControls(ADDON_NAME .. "_Panel", options)
    if not panelControl then return end

    CALLBACK_MANAGER:RegisterCallback("LAM-BeforePanelControlsCreated", function(targetPanel)
        if targetPanel == panelControl then
            LayoutTabs(true)
            if panelControl.container then
                panelControl.container:SetHidden(true)
            end
            if loadingLabel then
                loadingLabel:SetHidden(false)
            end
        end
    end)

    CALLBACK_MANAGER:RegisterCallback("LAM-PanelControlsCreated", function(createdPanel)
        if createdPanel ~= panelControl then return end
        for _, item in ipairs(moduleList) do
            local subCtrl = WINDOW_MANAGER:GetControlByName("KRT_Submenu_" .. item.id)
            if subCtrl then
                submenus[item.id] = subCtrl
                if subCtrl.arrow then subCtrl.arrow:SetHidden(true) end
                if subCtrl.btmToggle then subCtrl.btmToggle:SetHidden(true) end
                if subCtrl.label then subCtrl.label:SetHandler("OnMouseUp", nil) end
                if subCtrl.icon then subCtrl.icon:SetHandler("OnMouseUp", nil) end
            end
        end
        LayoutTabs(true)
        SwitchToModule(activeModuleId)
        controlsReady = true
        if loadingLabel then
            loadingLabel:SetHidden(true)
        end
        if panelControl.container then
            panelControl.container:SetHidden(false)
        end
    end)

    CALLBACK_MANAGER:RegisterCallback("LAM-PanelOpened", function(openedPanel)
        if openedPanel == panelControl then
            LayoutTabs(true)
            SwitchToModule(activeModuleId)
            if loadingLabel then
                loadingLabel:SetHidden(controlsReady)
            end
            if controlsReady and panelControl.container then
                panelControl.container:SetHidden(false)
            end
        end
    end)
end

-- =========================================================
-- Bootstrap & AddOn Loaded
-- =========================================================

function KRT._Bootstrap(svTable)
    KRT.sv = svTable or {}
    ZO_ClearTable(KRT._preLoadSV)

    for _, mod in ipairs(KRT.modules) do
        mod._svCache = nil
        mod._active = false
    end

    for _, mod in ipairs(KRT.modules) do
        local id = mod.id
        local defaults = mod.defaults
        if id then
            if type(defaults) == "table" then
                if type(KRT.sv[id]) ~= "table" then
                    KRT.sv[id] = KRT.DeepCopy(defaults)
                else
                    KRT.DeepMergeDefaults(KRT.sv[id], defaults)
                end
            elseif type(KRT.sv[id]) ~= "table" then
                KRT.sv[id] = {}
            end
        end

        if type(mod.OnInitialize) == "function" then
            mod:OnInitialize(mod:SV())
        end

        if mod:IsEnabled() and type(mod.OnActivate) == "function" then
            mod:Activate()
        end
    end

    BuildUnifiedSettings()
end

local function OnAddOnLoaded(_, addonName)
    if addonName ~= ADDON_NAME then return end
    EVENT_MANAGER:UnregisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED)

    -- Pass empty defaults so ZO_SavedVars doesn't overwrite module-level nested defaults
    local sv = ZO_SavedVars:NewAccountWide("KwibusRandomThingsSV", 1, nil, {}, GetWorldName())
    KRT._Bootstrap(sv)
end

EVENT_MANAGER:RegisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED, OnAddOnLoaded)
