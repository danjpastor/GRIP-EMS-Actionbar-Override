local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local ABO = NS.ActionBarOverrides

local function Notify()
    if ABO and ABO.SyncBasicSettingsToGEMS and not ABO._aboApplyingPluginSetting then
        ABO:SyncBasicSettingsToGEMS()
    end
    local registry = LibStub and LibStub("AceConfigRegistry-3.0", true)
    if registry then
        registry:NotifyChange("GRIP-EMS_ActionBarOverrides")
        registry:NotifyChange("GRIP-EMS")
    end
end

local function OptionsTable()
    return {
        type = "group",
        name = "|cFF00CC66GRIP|r-EMS Actionbar Overrides",
        childGroups = "tree",
        args = {
            general = {
                type = "group",
                name = "General",
                order = 1,
                args = {
                    intro = {
                        type = "description",
                        name = "Assign a sequence to an action slot to replace its current action. The action stays removed if you later clear the override. Skyriding assignments keep their existing secure routing. Enable Edit mode while changing assignments, then lock it when finished.",
                        order = 1,
                        fontSize = "medium",
                        width = "full",
                    },
                    enabled = {
                        type = "toggle",
                        name = "Enable overrides",
                        desc = "Turns the actionbar override binding layer on or off.",
                        order = 10,
                        get = function() return ABO and ABO:IsEnabled() or false end,
                        set = function(_, v) if ABO then ABO:SetEnabled(v); Notify() end end,
                        width = "full",
                    },
                    picker = {
                        type = "toggle",
                        name = "Right-click slots to assign",
                        desc = "Right-click a normal/form slot or visible skyriding slot to choose a sequence while Edit mode is enabled. The current normal/form action is removed only after you choose a sequence.",
                        order = 11,
                        get = function() local sv = ABO and ABO:GetSettings(); return sv and sv.pickerOnRightClick or false end,
                        set = function(_, v) if ABO then ABO:SetPickerEnabled(v); Notify() end end,
                        width = "full",
                    },
                    editMode = {
                        type = "toggle",
                        name = "Edit mode",
                        desc = "When unlocked, you can assign, change, drag, or clear actionbar overrides. Existing overrides still run when editing is locked.",
                        order = 12,
                        get = function() return ABO and ABO:IsEditModeEnabled() or false end,
                        set = function(_, v) if ABO then ABO:SetEditMode(v); Notify() end end,
                        width = "full",
                    },
                    profileMode = {
                        type = "select",
                        name = "Profile mode",
                        desc = "Choose whether assignments are shared, per specialization, or per saved talent loadout. Only options supported by this WoW client are shown.",
                        order = 20,
                        values = function() return ABO and ABO:GetProfileModeValues() or { global = "Global - same on this character" } end,
                        get = function() return ABO and ABO:GetProfileMode() or "global" end,
                        set = function(_, v) if ABO then ABO:SetProfileMode(v); Notify() end end,
                        width = "double",
                    },
                    profileStatus = {
                        type = "description",
                        name = function() return "Active profile: " .. tostring(ABO and ABO:GetActiveProfileLabel() or "Unavailable") end,
                        order = 21,
                        fontSize = "medium",
                        width = "full",
                    },
                },
            },
            visuals = {
                type = "group",
                name = "Button Visuals",
                order = 2,
                args = {
                    iconMode = {
                        type = "select",
                        name = "Icon behavior",
                        desc = "Choose how overridden actionbar buttons choose their icon.",
                        order = 10,
                        values = {
                            current = "Current sequence step",
                            next = "Next sequence step",
                            fixed = "Fixed sequence icon",
                        },
                        get = function() local sv = ABO and ABO:GetSettings(); return sv and sv.iconMode or "current" end,
                        set = function(_, v) if ABO then ABO:SetIconMode(v); Notify() end end,
                        width = "double",
                    },
                    showCooldown = {
                        type = "toggle",
                        name = "Show cooldown swipe",
                        desc = "Shows a cooldown swipe over the override icon when the current/next spell is on cooldown.",
                        order = 20,
                        get = function() local sv = ABO and ABO:GetSettings(); return sv and sv.showCooldown or false end,
                        set = function(_, v) if ABO then ABO:SetShowCooldown(v); Notify() end end,
                        width = "full",
                    },
                    showGlobalCooldown = {
                        type = "toggle",
                        name = "Include global cooldown swipe",
                        desc = "Also shows the short global cooldown sweep when the active step triggers it.",
                        order = 21,
                        get = function() local sv = ABO and ABO:GetSettings(); return sv and sv.showGlobalCooldown or false end,
                        set = function(_, v) if ABO then ABO:SetShowGlobalCooldown(v); Notify() end end,
                        width = "full",
                    },
                    showUsability = {
                        type = "toggle",
                        name = "Show usability visuals",
                        desc = "Dims override icons when the active spell is not usable and tints them red when the target is out of range.",
                        order = 22,
                        get = function() local sv = ABO and ABO:GetSettings(); return sv and sv.showUsability or false end,
                        set = function(_, v) if ABO then ABO:SetShowUsability(v); Notify() end end,
                        width = "full",
                    },
                    variants = {
                        type = "toggle",
                        name = "Generate modifier variant keybinds",
                        desc = "Also routes Shift/Ctrl/Alt versions of the actionbar key to sequence variant buttons when variants exist.",
                        order = 30,
                        get = function() local sv = ABO and ABO:GetSettings(); return sv and sv.includeVariants or false end,
                        set = function(_, v) if ABO then ABO:SetIncludeVariants(v); Notify() end end,
                        width = "full",
                    },
                    showTooltips = {
                        type = "toggle",
                        name = "Enhanced tooltips",
                        desc = "Shows sequence, profile, keybind, current step, next step, and usage hints when hovering an overridden actionbar button.",
                        order = 40,
                        get = function() local sv = ABO and ABO:GetSettings(); return sv and sv.showTooltips or false end,
                        set = function(_, v) if ABO then ABO:SetShowTooltips(v); Notify() end end,
                        width = "full",
                    },
                    dragDropAssignment = {
                        type = "toggle",
                        name = "Drag-and-drop assignment",
                        desc = "Drag a sequence row onto an action slot while Edit mode is enabled. Assigning replaces the current normal/form action.",
                        order = 50,
                        get = function() local sv = ABO and ABO:GetSettings(); return sv and sv.dragDropAssignment or false end,
                        set = function(_, v) if ABO then ABO:SetDragDropEnabled(v); Notify() end end,
                        width = "full",
                    },
                },
            },
            manager = {
                type = "group",
                name = "Override Manager",
                order = 3,
                args = {
                    assignmentSummary = {
                        type = "description",
                        name = function() return ABO and ABO:GetAssignmentSummary() or "Actionbar override manager unavailable." end,
                        order = 1,
                        fontSize = "medium",
                        width = "full",
                    },
                    selectedOverride = {
                        type = "select",
                        name = "Override slot",
                        desc = "Select an existing override to change or clear.",
                        order = 10,
                        values = function() return ABO and ABO:GetAssignmentValues() or { ["__none"] = "No overrides" } end,
                        get = function() return (ABO and ABO._optionsSelectedButton) or "__none" end,
                        set = function(_, v) if ABO then ABO._optionsSelectedButton = v end end,
                        width = "double",
                    },
                    selectedSequence = {
                        type = "select",
                        name = "Assign/change to sequence",
                        desc = "Choose the sequence to assign to the selected override slot.",
                        order = 11,
                        values = function() return ABO and ABO:GetSequenceValues() or { ["__none"] = "No sequences" } end,
                        get = function() return (ABO and ABO._optionsSelectedSequence) or "__none" end,
                        set = function(_, v) if ABO then ABO._optionsSelectedSequence = v end end,
                        width = "double",
                    },
                    changeSelected = {
                        type = "execute",
                        name = "Change Selected",
                        order = 20,
                        func = function()
                            if ABO and ABO._optionsSelectedButton and ABO._optionsSelectedButton ~= "__none" then
                                ABO:AssignSequenceToButtonName(ABO._optionsSelectedButton, ABO._optionsSelectedSequence)
                                Notify()
                            end
                        end,
                    },
                    clearSelected = {
                        type = "execute",
                        name = "Clear Selected",
                        order = 21,
                        func = function()
                            if ABO and ABO._optionsSelectedButton and ABO._optionsSelectedButton ~= "__none" then
                                ABO:ClearOverrideForButton(ABO._optionsSelectedButton)
                                ABO._optionsSelectedButton = "__none"
                                Notify()
                            end
                        end,
                    },
                    refresh = {
                        type = "execute",
                        name = "Refresh",
                        order = 22,
                        func = function() if ABO then ABO:Refresh("options"); Notify() end end,
                    },
                    clearAll = {
                        type = "execute",
                        name = "Clear All In Active Profile",
                        confirm = true,
                        order = 23,
                        func = function() if ABO then ABO:ClearAllAssignments(); Notify() end end,
                    },
                },
            },
            diagnostics = {
                type = "group",
                name = "Diagnostics",
                order = 4,
                args = {
                    diagnostics = {
                        type = "description",
                        name = function() return ABO and ABO:GetDiagnosticReport() or "Actionbar override diagnostics unavailable." end,
                        order = 1,
                        fontSize = "medium",
                        width = "full",
                    },
                    printDiagnostics = {
                        type = "execute",
                        name = "Print report",
                        order = 10,
                        func = function() if ABO then ABO:PrintDiagnostics() end end,
                    },
                    repairOverrides = {
                        type = "execute",
                        name = "Repair",
                        order = 11,
                        func = function() if ABO then ABO:Repair(); Notify() end end,
                    },
                    clearStaleBindings = {
                        type = "execute",
                        name = "Clear stale bindings",
                        order = 12,
                        func = function() if ABO then ABO:ClearStaleBindings(); Notify() end end,
                    },
                    resetVisuals = {
                        type = "execute",
                        name = "Reset visuals",
                        order = 13,
                        func = function() if ABO then ABO:ResetOverrideVisuals(); Notify() end end,
                    },
                },
            },
        },
    }
end

local BASIC_PLUGIN_SETTINGS = {
    {
        key = "actionBarOverrides.enabled",
        type = "toggle",
        name = "Enable Actionbar Overrides",
        desc = "Turns the actionbar override binding layer on or off.",
        getter = function() return ABO and ABO:IsEnabled() or false end,
        setter = function(value) if ABO then ABO:SetEnabled(value) end end,
    },
    {
        key = "actionBarOverrides.editMode",
        type = "toggle",
        name = "Edit Mode",
        desc = "Unlocks assignment editing. Existing overrides still run while editing is locked.",
        getter = function() return ABO and ABO:IsEditModeEnabled() or false end,
        setter = function(value) if ABO then ABO:SetEditMode(value) end end,
    },
    {
        key = "actionBarOverrides.pickerOnRightClick",
        type = "toggle",
        name = "Right-click Assignment",
        desc = "Right-click an action slot to choose a sequence while Edit Mode is enabled.",
        getter = function() local sv = ABO and ABO:GetSettings(); return sv and sv.pickerOnRightClick or false end,
        setter = function(value) if ABO then ABO:SetPickerEnabled(value) end end,
    },
    {
        key = "actionBarOverrides.dragDropAssignment",
        type = "toggle",
        name = "Drag-and-drop Assignment",
        desc = "Drag a sequence row onto an action slot while Edit Mode is enabled.",
        getter = function() local sv = ABO and ABO:GetSettings(); return sv and sv.dragDropAssignment or false end,
        setter = function(value) if ABO then ABO:SetDragDropEnabled(value) end end,
    },
    {
        key = "actionBarOverrides.showTooltips",
        type = "toggle",
        name = "Enhanced Tooltips",
        desc = "Shows sequence, profile, keybind, step, and usage information when hovering an override.",
        getter = function() local sv = ABO and ABO:GetSettings(); return sv and sv.showTooltips or false end,
        setter = function(value) if ABO then ABO:SetShowTooltips(value) end end,
    },
    {
        key = "actionBarOverrides.showCooldown",
        type = "toggle",
        name = "Cooldown Swipe",
        desc = "Shows cooldown swipe information over overridden actionbar buttons.",
        getter = function() local sv = ABO and ABO:GetSettings(); return sv and sv.showCooldown or false end,
        setter = function(value) if ABO then ABO:SetShowCooldown(value) end end,
    },
    {
        key = "actionBarOverrides.showGlobalCooldown",
        type = "toggle",
        name = "Global Cooldown Swipe",
        desc = "Includes the short global cooldown sweep when the active step triggers it.",
        getter = function() local sv = ABO and ABO:GetSettings(); return sv and sv.showGlobalCooldown or false end,
        setter = function(value) if ABO then ABO:SetShowGlobalCooldown(value) end end,
    },
    {
        key = "actionBarOverrides.showUsability",
        type = "toggle",
        name = "Usability Visuals",
        desc = "Dims unusable steps and shows range tinting when available.",
        getter = function() local sv = ABO and ABO:GetSettings(); return sv and sv.showUsability or false end,
        setter = function(value) if ABO then ABO:SetShowUsability(value) end end,
    },
    {
        key = "actionBarOverrides.includeVariants",
        type = "toggle",
        name = "Modifier Variant Keys",
        desc = "Routes Shift/Ctrl/Alt versions of the actionbar key to sequence variant buttons when variants exist.",
        getter = function() local sv = ABO and ABO:GetSettings(); return sv and sv.includeVariants or false end,
        setter = function(value) if ABO then ABO:SetIncludeVariants(value) end end,
    },
}

local PLUGIN_SETTING_KEYS = {}
local PLUGIN_SETTING_BY_KEY = {}
for _, def in ipairs(BASIC_PLUGIN_SETTINGS) do
    PLUGIN_SETTING_KEYS[#PLUGIN_SETTING_KEYS + 1] = def.key
    PLUGIN_SETTING_BY_KEY[def.key] = def
end



local BASIC_PLUGIN_LAYOUT = {
    {
        key = "actionBarOverrides.enabled",
        localKey = "enabled",
        order = 10,
        name = "Enable Actionbar Overrides",
        desc = "Turns all Actionbar Override routing and visuals on or off.",
    },
    {
        key = "actionBarOverrides.editMode",
        localKey = "editMode",
        order = 20,
        name = "Edit Mode",
        desc = "Unlocks assignment editing. Existing overrides still run while editing is locked.",
    },
    {
        key = "actionBarOverrides.pickerOnRightClick",
        localKey = "pickerOnRightClick",
        order = 30,
        name = "Right-click Assignment",
        desc = "Right-click an action slot to choose a sequence while Edit Mode is enabled.",
    },
    {
        key = "actionBarOverrides.dragDropAssignment",
        localKey = "dragDropAssignment",
        order = 40,
        name = "Drag-and-drop Assignment",
        desc = "Drag a sequence row onto an action slot while Edit Mode is enabled.",
    },
    {
        key = "actionBarOverrides.showTooltips",
        localKey = "showTooltips",
        order = 50,
        name = "Enhanced Tooltips",
        desc = "Shows sequence, profile, keybind, step, and usage information when hovering an override.",
    },
    {
        key = "actionBarOverrides.showCooldown",
        localKey = "showCooldown",
        order = 60,
        name = "Cooldown Swipe",
        desc = "Shows cooldown information over overridden actionbar buttons.",
    },
    {
        key = "actionBarOverrides.showGlobalCooldown",
        localKey = "showGlobalCooldown",
        order = 70,
        name = "Global Cooldown Swipe",
        desc = "Includes the short global cooldown sweep when the active step triggers it.",
    },
    {
        key = "actionBarOverrides.showUsability",
        localKey = "showUsability",
        order = 80,
        name = "Usability Visuals",
        desc = "Dims unusable steps and shows range tinting when available.",
    },
    {
        key = "actionBarOverrides.includeVariants",
        localKey = "includeVariants",
        order = 90,
        name = "Modifier Variant Keys",
        desc = "Routes Shift/Ctrl/Alt versions of the actionbar key to sequence variant buttons when variants exist.",
    },
}

function ABO:PolishGEMSPluginSettingsGroup()
    local ems = NS.GRIPEMS or _G.GRIPEMS
    local SP = ems and ems.SettingsPanel
    local pluginGroup = SP and SP._options and SP._options.args and SP._options.args.pluginSettings
    if not (pluginGroup and pluginGroup.args) then
        return false
    end

    local args = pluginGroup.args
    local collected = {}
    local found = false
    for _, layout in ipairs(BASIC_PLUGIN_LAYOUT) do
        local option = args[layout.key]
        if option then
            collected[layout.key] = option
            args[layout.key] = nil
            found = true
        end
    end

    if not found and args.actionBarOverrides and args.actionBarOverrides.args and args.actionBarOverrides.args.intro then
        return true
    elseif not found then
        return false
    end

    local function disabledWhenOff()
        return not (ABO and ABO:IsEnabled())
    end

    local group = {
        type = "group",
        name = "Actionbar Overrides",
        order = 20,
        inline = true,
        args = {
            intro = {
                type = "description",
                name = "These settings control the Actionbar Overrides plugin. Turn off Enable Actionbar Overrides to disable routing and grey out the remaining controls.",
                order = 1,
                fontSize = "medium",
                width = "full",
            },
        },
    }

    for _, layout in ipairs(BASIC_PLUGIN_LAYOUT) do
        local option = collected[layout.key]
        if option then
            option.order = layout.order
            option.name = layout.name
            option.desc = layout.desc
            option.width = "full"
            if layout.key ~= "actionBarOverrides.enabled" then
                option.disabled = disabledWhenOff
            else
                option.disabled = nil
            end
            group.args[layout.localKey] = option
        end
    end

    group.args.openFullOptions = {
        type = "execute",
        name = "Open Override Manager",
        desc = "Opens the full Actionbar Overrides options panel with manager, profiles, diagnostics, and repair tools.",
        order = 100,
        width = "full",
        func = function()
            if ABO and ABO.OpenOptions then
                ABO:OpenOptions()
            end
        end,
    }

    args.actionBarOverrides = group
    return true
end

function ABO:InstallGEMSPluginSettingsLayout()
    local ems = NS.GRIPEMS or _G.GRIPEMS
    local SP = ems and ems.SettingsPanel
    if not (SP and SP._RefreshPluginSettings) then
        return false
    end
    if self._gemsPluginSettingsLayoutHooked then
        self:PolishGEMSPluginSettingsGroup()
        return true
    end
    self._gemsPluginSettingsLayoutHooked = true

    -- The public RegisterSetting surface creates flat plugin settings. This hook only
    -- reshapes this plugin's own settings after GRIP-EMS rebuilds that public list.
    if hooksecurefunc then
        hooksecurefunc(SP, "_RefreshPluginSettings", function()
            if ABO and ABO.PolishGEMSPluginSettingsGroup then
                ABO:PolishGEMSPluginSettingsGroup()
            end
        end)
    else
        local orig = SP._RefreshPluginSettings
        SP._RefreshPluginSettings = function(spSelf, ...)
            local r1, r2, r3 = orig(spSelf, ...)
            if ABO and ABO.PolishGEMSPluginSettingsGroup then
                ABO:PolishGEMSPluginSettingsGroup()
            end
            return r1, r2, r3
        end
    end

    self:PolishGEMSPluginSettingsGroup()
    return true
end

function ABO:CleanupPluginSettingsRegistration()
    local api = self.GetPublicAPI and self:GetPublicAPI() or nil
    local root = api and api._root or _G.GRIPEMS
    local PA = root and root.PluginAPI
    if not (PA and PA.settingsDefs) then
        return
    end

    for _, key in ipairs(PLUGIN_SETTING_KEYS) do
        local entry = PA.settingsDefs[key]
        if entry and (entry.owner == "GRIP-EMS_ActionBarOverrides" or entry.owner == "ActionbarOverrides" or entry.owner == "grip_ems_actionbar_overrides") then
            PA.settingsDefs[key] = nil
        end
    end
end

function ABO:SyncBasicSettingsToGEMS()
    if not self.handle or not self.handle.OverrideSetting then
        return
    end
    self._aboSyncingPluginSettings = true
    for _, def in ipairs(BASIC_PLUGIN_SETTINGS) do
        local okValue, value = pcall(def.getter)
        if okValue then
            pcall(self.handle.OverrideSetting, self.handle, def.key, value and true or false)
        end
    end
    self._aboSyncingPluginSettings = false
end

function ABO:ApplyPluginSettingChange(key, value)
    local def = PLUGIN_SETTING_BY_KEY[key]
    if not def then
        return false
    end
    if self._aboSyncingPluginSettings then
        return true
    end
    self._aboApplyingPluginSetting = true
    pcall(def.setter, value and true or false)
    self._aboApplyingPluginSetting = false
    local registry = LibStub and LibStub("AceConfigRegistry-3.0", true)
    if registry then
        registry:NotifyChange("GRIP-EMS_ActionBarOverrides")
    end
    return true
end

function ABO:RegisterPluginSettings(handle)
    self:CleanupPluginSettingsRegistration()
    if not (handle and handle.RegisterSetting) then
        self._pluginSettingsRegistered = false
        return false
    end

    for _, def in ipairs(BASIC_PLUGIN_SETTINGS) do
        pcall(handle.RegisterSetting, handle, {
            key = def.key,
            type = def.type,
            name = def.name,
            desc = def.desc,
        })
    end
    self._pluginSettingsRegistered = true
    self:SyncBasicSettingsToGEMS()
    return true
end

local OPTIONS_KEY = "GRIP-EMS_ActionBarOverrides"
local OPTIONS_TITLE = "|cFF00CC66GRIP|r-EMS Actionbar Overrides"

local function ApplyGEMSOptionsTheme()
    local ems = NS.GRIPEMS or _G.GRIPEMS
    local SP = ems and ems.SettingsPanel
    local AceConfigDialog = LibStub and LibStub("AceConfigDialog-3.0", true)
    if not (SP and SP.RestyleAceFrameExternal and AceConfigDialog) then
        return false
    end

    local widget = AceConfigDialog.OpenFrames and AceConfigDialog.OpenFrames[OPTIONS_KEY]
    if widget then
        widget._gripRestyled = nil
        pcall(SP.RestyleAceFrameExternal, SP, widget)
        return true
    end
    return false
end

local function RegisterFrameWithGEMSTheme(frame)
    local ems = NS.GRIPEMS or _G.GRIPEMS
    if not frame then
        return
    end

    -- Prefer the public API v3 UI frame-registration hook. Fall back to the
    -- original internal theming bridge for older GRIP-EMS builds.
    local apiUI = ems and ems.API and ems.API.UI
    if apiUI and apiUI.RegisterPanelFrame then
        local ok = pcall(apiUI.RegisterPanelFrame, apiUI, frame, "panel", "panel.settings")
        if ok then
            return
        end
    end

    local UI = ems and ems.UI
    if UI and UI.RegisterPanelFrame then
        pcall(UI.RegisterPanelFrame, UI, frame, "panel", "panel.settings")
    end
end

local function IsAlreadyAddedError(err)
    return tostring(err or ""):find("already been added", 1, true) ~= nil
end

function ABO:RegisterOptions()
    local AceConfig = LibStub and LibStub("AceConfig-3.0", true)
    local AceConfigDialog = LibStub and LibStub("AceConfigDialog-3.0", true)
    if not (AceConfig and AceConfigDialog) then
        return false
    end

    if not self._aceOptionsRegistered then
        AceConfig:RegisterOptionsTable(OPTIONS_KEY, OptionsTable)
        self._aceOptionsRegistered = true
    end

    if not self._blizzardOptionsRegistered then
        self._blizzardOptionsRegistered = true

        local ok, optionsFrame = pcall(
            AceConfigDialog.AddToBlizOptions,
            AceConfigDialog,
            OPTIONS_KEY,
            OPTIONS_TITLE
        )

        if ok then
            self._optionsFrame = optionsFrame
            RegisterFrameWithGEMSTheme(optionsFrame)
            if optionsFrame and optionsFrame.HookScript then
                optionsFrame:HookScript("OnShow", function()
                    RegisterFrameWithGEMSTheme(optionsFrame)
                    if C_Timer and C_Timer.After then
                        C_Timer.After(0, function()
                            ApplyGEMSOptionsTheme()
                        end)
                    end
                end)
            end
        elseif IsAlreadyAddedError(optionsFrame) then
            self._optionsFrame = self._optionsFrame or true
        else
            self._blizzardOptionsRegistered = false
            self._lastOptionsError = tostring(optionsFrame)
            return false
        end
    end

    self._optionsRegistered = true
    return true
end

function ABO:OpenOptions()
    self:RegisterOptions()
    local AceConfigDialog = LibStub and LibStub("AceConfigDialog-3.0", true)
    if AceConfigDialog then
        AceConfigDialog:Open(OPTIONS_KEY)
        if not ApplyGEMSOptionsTheme() and C_Timer and C_Timer.After then
            C_Timer.After(0, ApplyGEMSOptionsTheme)
        end
        return
    end
    if self._lastOptionsError then
        NS:Print("Options could not be opened: " .. tostring(self._lastOptionsError))
    else
        NS:Print("Options are not available yet. Try again after /reload.")
    end
end
