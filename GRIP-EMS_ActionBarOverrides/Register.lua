local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local ABO = NS.ActionBarOverrides

local function EMS()
    GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
    return GRIPEMS
end

local function ParseSlashInput(input)
    input = tostring(input or "")
    local cmd, rest = input:match("^(%S*)%s*(.-)$")
    return (cmd or ""):lower(), rest or ""
end

local function NotifyOptions()
    local registry = LibStub and LibStub("AceConfigRegistry-3.0", true)
    if registry then
        registry:NotifyChange("GRIP-EMS_ActionBarOverrides")
        registry:NotifyChange("GRIP-EMS")
    end
end

local function SafeStep(label, fn)
    local ok, err = pcall(fn)
    if not ok then
        NS:Print(label .. " failed: " .. tostring(err))
    end
    return ok
end

function ABO:_SubscribeAPIEvents()
    local ems = EMS()
    if self._apiEventTokens or not (ems and ems.API and ems.API.On) then
        return
    end
    self._apiEventTokens = {}
    local function on(event, handler)
        local token = ems.API:On(event, handler)
        if token and token ~= false then
            self._apiEventTokens[#self._apiEventTokens + 1] = token
        end
    end
    on("SEQUENCE_CREATED", function(seqName)
        if self.InvalidateSequenceCaches then self:InvalidateSequenceCaches(seqName) end
        self:ScheduleRefresh("sequence-created")
    end)
    on("SEQUENCE_DELETED", function(seqName)
        if self.InvalidateSequenceCaches then self:InvalidateSequenceCaches(seqName) end
        self:ScheduleRefresh("sequence-deleted")
    end)
    on("SEQUENCE_UPDATED", function(seqName)
        if self.InvalidateSequenceCaches then self:InvalidateSequenceCaches(seqName) end
        self:RefreshAssignedSequenceVisuals(seqName, false)
        self:ScheduleRefresh("sequence-updated")
    end)
    on("SEQUENCE_STEP_ADVANCED", function(seqName, step, numSteps)
        -- GRIP-EMS Public API v3 guarantees that both values use the expanded runtime
        -- domain returned by GetSequenceSteps. Cache that public cursor before
        -- resolving current/next icons so Priority and Reverse Priority sequences
        -- cannot drift back to authored-step indexing.
        if self.RecordSequenceRuntimeCursor then
            self:RecordSequenceRuntimeCursor(seqName, step, numSteps)
        end
        self:RefreshAssignedSequenceVisuals(seqName, true)
    end)
    on("KEYBIND_CHANGED", function() self:ScheduleRefresh("keybind-changed") end)
    on("SETTING_CHANGED", function(key, value)
        if self.ApplyPluginSettingChange and self:ApplyPluginSettingChange(key, value) then
            return
        end
    end)
    on("LOADOUT_CHANGED", function()
        if self.InvalidateSequenceCaches then self:InvalidateSequenceCaches() end
        -- Do not rely solely on a coalesced scheduled refresh here. A talent
        -- transition can already have queued a refresh while the previous config
        -- was active, causing this later loadout notification to be discarded.
        -- Reconcile the profile immediately when secure state permits it.
        if self.IsRestricted and self:IsRestricted() then
            self.pendingRefresh = true
        else
            if self.UpdateActiveProfileContext then
                self:UpdateActiveProfileContext("loadout-changed", true)
            end
            if self.Refresh then
                self:Refresh("loadout-changed")
            else
                self:ScheduleRefresh("loadout-changed", 0)
            end
        end
        NotifyOptions()
    end)
    on("CONTEXT_CHANGED", function()
        if self.InvalidateSequenceCaches then self:InvalidateSequenceCaches() end
        self:ScheduleRefresh("context-changed")
    end)

    local function refreshUIIntegrations()
        self:InstallSequenceListHooks()
        self:AddSequenceListHint()
        if self.InstallGEMSPluginSettingsLayout then
            self:InstallGEMSPluginSettingsLayout()
        end
        if self.InstallKeybindTabIntegration then
            self:InstallKeybindTabIntegration()
        end
    end
    on("GEMS_UI_READY", refreshUIIntegrations)
    on("GEMS_UI_LAYOUT_APPLY", refreshUIIntegrations)
end

function ABO:_UnsubscribeAPIEvents()
    local ems = EMS()
    if not (ems and ems.API and ems.API.Off and self._apiEventTokens) then
        self._apiEventTokens = nil
        return
    end
    for _, token in ipairs(self._apiEventTokens) do
        ems.API:Off(token)
    end
    self._apiEventTokens = nil
end

function ABO:InstallStandaloneSlashCommands()
    if self._standaloneSlashHooked then
        return true
    end
    self._standaloneSlashHooked = true

    SLASH_GRIPEMSABO1 = "/gemsabo"
    SLASH_GRIPEMSABO2 = "/gripabo"
    SlashCmdList["GRIPEMSABO"] = function(input)
        local cmd = ParseSlashInput(input)
        if cmd == "options" or cmd == "config" then
            ABO:OpenOptions()
        else
            ABO:HandleSlashCommand(input)
        end
    end
    return true
end

function ABO:RegisterPluginSlashCommands(handle)
    if self._pluginSlashRegistered then
        return true
    end
    if not (handle and handle.RegisterSlashCommand) then
        return false
    end

    local specs = {
        { sub = "abo", help = "Actionbar Overrides: status/options/edit/repair/clearall" },
        { sub = "aboverride", help = "Actionbar Overrides: status/options/edit/repair/clearall" },
        { sub = "actionbar", help = "Actionbar Overrides: status/options/edit/repair/clearall" },
    }
    local registered = 0
    for _, spec in ipairs(specs) do
        local ok, result = pcall(handle.RegisterSlashCommand, handle, spec.sub, function(input)
            ABO:HandleSlashCommand(input)
        end, spec.help)
        if ok and result ~= false then
            registered = registered + 1
        end
    end

    if registered == #specs then
        self._pluginSlashRegistered = true
        self._usesPluginSlashCommands = true
        return true
    end
    return false
end

function ABO:InstallSlashHook()
    self:InstallStandaloneSlashCommands()

    -- Prefer GRIP-EMS API v3 owned slash commands. They are journaled by the
    -- Plugin API and removed on plugin disable, so the plugin no longer needs to
    -- replace the core /gems dispatcher on modern GRIP-EMS builds.
    if self._usesPluginSlashCommands then
        return true
    end

    if self._slashHooked then
        return true
    end
    self._slashHooked = true

    self._oldGemsSlash = SlashCmdList and SlashCmdList["GRIPEMS"]
    if SlashCmdList then
        SlashCmdList["GRIPEMS"] = function(input)
            local cmd, rest = ParseSlashInput(input)
            if cmd == "aboverride" or cmd == "abo" or cmd == "actionbar" then
                ABO:HandleSlashCommand(rest)
                return
            end
            if ABO._oldGemsSlash then
                return ABO._oldGemsSlash(input)
            end
        end
    end
    return true
end

function ABO:InstallKeybindHooks()
    local ems = EMS()
    local KM = ems and ems.KeybindManager
    if self._keybindHooksInstalled or not KM then
        return
    end
    local originalGetKeybind = KM.GetKeybind
    local originalClearKeybind = KM.ClearKeybind
    local hookState = { active = true }
    self._keybindHookState = hookState
    self._origGetKeybind = originalGetKeybind
    self._origClearKeybind = originalClearKeybind
    self._getKeybindWrapper = function(kmSelf, seqName)
        local key = nil
        if originalGetKeybind then
            key = originalGetKeybind(kmSelf, seqName)
        end
        if key or not (hookState.active and ABO.pluginEnabled) then
            return key
        end
        return ABO:GetSequenceOverrideKey(seqName)
    end
    self._clearKeybindWrapper = function(kmSelf, seqName)
        local realKey = nil
        if originalGetKeybind then
            realKey = originalGetKeybind(kmSelf, seqName)
        end
        if hookState.active and ABO.pluginEnabled and not realKey and ABO:GetSequenceOverrideKey(seqName) then
            ABO:ClearOverridesForSequence(seqName)
            return
        end
        if originalClearKeybind then
            return originalClearKeybind(kmSelf, seqName)
        end
    end
    KM.GetKeybind = self._getKeybindWrapper
    KM.ClearKeybind = self._clearKeybindWrapper
    self._keybindHooksInstalled = true
end

function ABO:UninstallKeybindHooks()
    if self._keybindHookState then
        self._keybindHookState.active = false
    end
    local ems = EMS()
    local KM = ems and ems.KeybindManager
    if KM then
        if self._getKeybindWrapper and KM.GetKeybind == self._getKeybindWrapper then
            KM.GetKeybind = self._origGetKeybind
        end
        if self._clearKeybindWrapper and KM.ClearKeybind == self._clearKeybindWrapper then
            KM.ClearKeybind = self._origClearKeybind
        end
    end
    self._keybindHooksInstalled = nil
    self._keybindHookState = nil
    self._getKeybindWrapper = nil
    self._clearKeybindWrapper = nil
end

function ABO:InstallSequenceListHooks()
    local ems = EMS()
    local SL = ems and ems.SequenceList
    if self._sequenceListHooksInstalled or not SL then
        return
    end
    self._sequenceListHooksInstalled = true
    if hooksecurefunc and SL.InitRow then
        hooksecurefunc(SL, "InitRow", function(_, row, data)
            if ABO and ABO.pluginEnabled and ABO.SetupSequenceListRowDrag then
                ABO:SetupSequenceListRowDrag(row, data)
            end
        end)
    else
        local orig = SL.InitRow
        if orig then
            SL.InitRow = function(slSelf, row, data)
                orig(slSelf, row, data)
                if ABO and ABO.pluginEnabled and ABO.SetupSequenceListRowDrag then
                    ABO:SetupSequenceListRowDrag(row, data)
                end
            end
        end
    end
    if SL.scrollBox then
        self:AddSequenceListHint()
    end
end

function ABO:AddSequenceListHint()
    local ems = EMS()
    local SL = ems and ems.SequenceList
    local UI = ems and ems.UI
    if not (SL and SL.root and SL.scrollBox and UI) then
        return
    end
    local anchor = SL.otherCharsCheck or SL.classFilterCheck or SL.searchBox
    if not anchor then
        return
    end
    local C = UI.Colors or {}
    local hint = SL.overrideHint or SL.root:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    if UI.SetFont then
        UI:SetFont(hint, 10)
    end
    hint:ClearAllPoints()
    hint:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 2, -4)
    hint:SetWidth(math.max(1, SL.root:GetWidth() - 16))
    hint:SetWordWrap(true)
    hint:SetJustifyH("LEFT")
    hint:SetText("Drag a sequence to an action slot, or right-click a slot to assign one.")
    hint:SetHeight(0)
    hint:SetHeight(math.max(12, hint:GetStringHeight()))
    hint:Show()
    if C.textMuted and C.textMuted.GetRGBA then
        hint:SetTextColor(C.textMuted:GetRGBA())
    else
        hint:SetTextColor(0.6, 0.6, 0.6)
    end
    SL.overrideHint = hint

    if SL.root.HookScript and not SL.root._aboHintLayoutHooked then
        local function refreshHint()
            if ABO.pluginEnabled then
                ABO:AddSequenceListHint()
            end
        end
        SL.root:HookScript("OnSizeChanged", refreshHint)
        SL.root:HookScript("OnShow", refreshHint)
        SL.root._aboHintLayoutHooked = true
    end

    if SL.scrollBox.ClearAllPoints then
        SL.scrollBox:ClearAllPoints()
        SL.scrollBox:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", -2, -4)
        if SL.buttonBar then
            SL.scrollBox:SetPoint("BOTTOMRIGHT", SL.buttonBar, "TOPRIGHT", -18, 4)
        else
            SL.scrollBox:SetPoint("BOTTOMRIGHT", SL.root, "BOTTOMRIGHT", -22, 34)
        end
    end
    if SL.scrollBar and SL.scrollBar.ClearAllPoints then
        SL.scrollBar:ClearAllPoints()
        SL.scrollBar:SetPoint("TOPLEFT", SL.scrollBox, "TOPRIGHT", 2, 0)
        SL.scrollBar:SetPoint("BOTTOMLEFT", SL.scrollBox, "BOTTOMRIGHT", 2, 0)
    end
end

function ABO:OnPluginEnable(handle)
    self.handle = handle
    self.pluginEnabled = true
    SafeStep("Slash command setup", function()
        self:InstallStandaloneSlashCommands()
        if not self:RegisterPluginSlashCommands(handle) then
            self:InstallSlashHook()
        end
    end)
    SafeStep("SavedVariables setup", function() self:_ensureSV() end)
    SafeStep("Options setup", function()
        self:RegisterOptions()
        self:RegisterPluginSettings(handle)
        if self.InstallGEMSPluginSettingsLayout then
            self:InstallGEMSPluginSettingsLayout()
        end
    end)
    SafeStep("Driver setup", function() self:EnsureDriver() end)
    SafeStep("Compatibility bridge", function() self:InstallCompatibilityBridge() end)
    SafeStep("API event subscriptions", function() self:_SubscribeAPIEvents() end)
    SafeStep("Keybind tab integration", function()
        if self.InstallKeybindTabIntegration then
            self:InstallKeybindTabIntegration()
        end
    end)
    SafeStep("Runtime startup", function() self:Init() end)
    if not self._loadMessagePrinted then
        self._loadMessagePrinted = true
        NS:Print("Actionbar Overrides loaded. Use /gems abo status or /gemsabo status.")
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.5, function()
            if ABO.pluginEnabled then
                SafeStep("Delayed sequence list integration", function()
                    ABO:InstallSequenceListHooks()
                    ABO:AddSequenceListHint()
                    if ABO.InstallGEMSPluginSettingsLayout then
                        ABO:InstallGEMSPluginSettingsLayout()
                    end
                    if ABO.InstallKeybindTabIntegration then
                        ABO:InstallKeybindTabIntegration()
                    end
                    ABO:ScheduleRefresh("plugin-enable")
                end)
            end
        end)
    else
        self:ScheduleRefresh("plugin-enable")
    end
end

function ABO:OnPluginDisable()
    self.pluginEnabled = false
    self._pluginSlashRegistered = nil
    self._usesPluginSlashCommands = nil
    self:_UnsubscribeAPIEvents()
    if self._keybindTabPopup then
        self._keybindTabPopup:Hide()
    end
    local ems = EMS()
    local KT = ems and ems.KeybindTab
    if KT and KT.aboOverrideFrame then
        KT.aboOverrideFrame:Hide()
    end
    if KT and KT.aboFormSection then
        KT.aboFormSection:Hide()
        KT.aboFormSection:SetHeight(0)
    end
    local SL = ems and ems.SequenceList
    if SL and SL.overrideHint and SL.overrideHint.Hide then
        SL.overrideHint:Hide()
    end
    if self.UninstallKeybindHooks then
        self:UninstallKeybindHooks()
    end
    if self.ClearSkyridingAssignmentsRuntime then
        self:ClearSkyridingAssignmentsRuntime()
    end
    if self.UninstallSkyridingSequenceCompatibility then
        self:UninstallSkyridingSequenceCompatibility()
    end
    if self.UninstallMacrotextGuards then
        self:UninstallMacrotextGuards()
    end
    if ems and ems.ActionBarOverrides == self then
        ems.ActionBarOverrides = nil
    end
    self:ClearLiveBindings()
    for btnName in pairs(self._overlays or {}) do
        self:HideOverlay(btnName)
    end
end

function NS:TryRegisterPlugin(reason, quiet)
    GRIPEMS = _G.GRIPEMS
    NS.GRIPEMS = GRIPEMS
    if not GRIPEMS then
        if not quiet then
            NS:Print("GRIP-EMS is not loaded; Actionbar Overrides disabled.")
        end
        return false, "missing GRIP-EMS"
    end
    if NS.handle then
        ABO:InstallSlashHook()
        if ABO.pluginEnabled and ABO.InstallCompatibilityBridge then
            ABO:InstallCompatibilityBridge()
        end
        return true
    end
    if not (GRIPEMS.API and GRIPEMS.API.RequireVersion and GRIPEMS.API.RegisterPlugin) then
        if not quiet then
            NS:Print("GRIP-EMS Plugin API is not available yet; retrying.")
        end
        ABO:InstallSlashHook()
        return false, "api unavailable"
    end
    local ok, versionReason = GRIPEMS.API:RequireVersion(3)
    if not ok then
        NS:Print(versionReason or "GRIP-EMS Plugin API v3 is required.")
        ABO:InstallSlashHook()
        return false, versionReason
    end
    local handle, err = GRIPEMS.API:RegisterPlugin(NS.PLUGIN_ID, {
        name = NS.PLUGIN_NAME,
        version = NS.version,
        OnEnable = function(pluginHandle)
            ABO:OnPluginEnable(pluginHandle)
        end,
        OnDisable = function()
            ABO:OnPluginDisable()
        end,
    })
    if not handle then
        NS:Print("Plugin registration failed: " .. tostring(err))
        ABO:InstallSlashHook()
        return false, err
    end
    NS.handle = handle
    ABO:InstallSlashHook()
    if ABO.InstallCompatibilityBridge then ABO:InstallCompatibilityBridge() end
    return true
end

local ACTION_BAR_PROVIDER_ADDONS = {
    ElvUI = true,
    EllesmereUI = true,
    EllesmereUIActionBars = true,
    Bartender4 = true,
    Dominos = true,
}

local function ScheduleActionBarProviderRefresh(addonName)
    if ABO.InstallBartenderRefreshHooks and (addonName == "Bartender4" or addonName == "PLAYER_LOGIN") then
        ABO:InstallBartenderRefreshHooks()
    end
    if not (C_Timer and C_Timer.After) then
        if ABO.pluginEnabled and ABO.ScheduleRefresh then
            ABO:ScheduleRefresh("actionbar-provider-loaded:" .. tostring(addonName), 0)
        end
        return
    end
    -- Some replacement bars construct their secure buttons during the final
    -- addon-loaded callback or shortly after PLAYER_LOGIN. Scan once immediately
    -- and once after initialization settles so overlays/hooks attach to the real
    -- provider frames without requiring /reload.
    C_Timer.After(0, function()
        if ABO.pluginEnabled and ABO.ScheduleRefresh then
            ABO:ScheduleRefresh("actionbar-provider-loaded:" .. tostring(addonName), 0)
        end
    end)
    C_Timer.After(1, function()
        if ABO.pluginEnabled and ABO.ScheduleRefresh then
            ABO:ScheduleRefresh("actionbar-provider-settled:" .. tostring(addonName), 0)
        end
    end)
end

local retryFrame = CreateFrame("Frame")
retryFrame:RegisterEvent("ADDON_LOADED")
retryFrame:RegisterEvent("PLAYER_LOGIN")
retryFrame:SetScript("OnEvent", function(_, event, addonName)
    if event == "ADDON_LOADED" then
        if addonName == "GRIP-EMS" or addonName == ADDON_NAME then
            NS:TryRegisterPlugin(event, true)
            return
        end
        if ACTION_BAR_PROVIDER_ADDONS[addonName] then
            NS:TryRegisterPlugin(event, true)
            ScheduleActionBarProviderRefresh(addonName)
        end
        return
    end
    NS:TryRegisterPlugin(event, true)
    ScheduleActionBarProviderRefresh("PLAYER_LOGIN")
end)

NS:TryRegisterPlugin("file-load", true)
if C_Timer and C_Timer.After then
    C_Timer.After(0, function() NS:TryRegisterPlugin("timer-0", true) end)
    C_Timer.After(1, function() NS:TryRegisterPlugin("timer-1", false) end)
end
