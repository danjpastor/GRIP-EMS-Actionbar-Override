local _, NS = ...
local ABO = NS.ActionBarOverrides

function ABO._registerEventIfSupported(frame, event)
    if not (frame and frame.RegisterEvent) then
        return false
    end
    local ok, registered = pcall(frame.RegisterEvent, frame, event)
    return ok and registered ~= false
end

function ABO._registerUnitEventIfSupported(frame, event, unit)
    if not (frame and frame.RegisterUnitEvent) then
        return ABO._registerEventIfSupported(frame, event)
    end
    local ok, registered = pcall(frame.RegisterUnitEvent, frame, event, unit)
    if ok and registered ~= false then
        return true
    end
    return ABO._registerEventIfSupported(frame, event)
end

function ABO._detectActionBarProvider()
    if ABO._getActiveActionBarProviderLabel then
        return ABO._getActiveActionBarProviderLabel()
    end
    return "Blizzard"
end


function ABO:GetDiagnosticReport()
    local sv = ABO._ensureSV()
    if not sv then
        return "Actionbar Overrides unavailable: SavedVariables not ready."
    end
    local buttons = self:GetActionButtons()
    local overrides = ABO._getSlotOverrides(sv, true) or {}
    local matrix, stats = self:BuildMatrix()
    local assignments, missingButtons, missingSequences, noKeys = 0, 0, 0, 0
    local staleOverlays = 0
    local buttonsByName = {}
    for _, info in ipairs(buttons) do
        buttonsByName[info.name] = info
    end
    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName then
            assignments = assignments + 1
            local _context, btnName = ABO._splitAssignmentStorageKey(storageKey)
            btnName = assignment.buttonName or btnName or storageKey
            local info = buttonsByName[btnName]
                or (ABO._findActionButtonInfoForAssignment
                    and ABO._findActionButtonInfoForAssignment(storageKey, assignment, buttons))
            if not info then
                missingButtons = missingButtons + 1
            else
                local keys = ABO._getKeysForButton(info.frame)
                if #keys == 0 then
                    noKeys = noKeys + 1
                end
            end
            if not ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx) then
                missingSequences = missingSequences + 1
            end
        end
    end
    for name, overlay in pairs(self._overlays or {}) do
        local btn = overlay and overlay._gripActionButton or _G[name]
        local assignment = ABO._getAssignmentForButton(overrides, btn or name, btn and ABO._getButtonSlot(btn) or nil)
        if not assignment then
            staleOverlays = staleOverlays + 1
        end
    end
    local driver = ABO:EnsureDriver()
    local driverCount = driver:GetAttribute("bindcount") or 0
    local expectedCount = #matrix
    local lines = {
        "Actionbar Override Diagnostics",
        "  Enabled: " .. (sv.enabled and "YES" or "NO") .. ", editing: " .. (sv.editMode ~= false and "UNLOCKED" or "LOCKED"),
        "  Active profile: " .. tostring(self:GetActiveProfileLabel()) .. " (" .. tostring(sv.profileMode or "global") .. ")",
        "  Active bar context: " .. tostring(self.GetActiveFormContextLabel and self:GetActiveFormContextLabel() or "Normal/Caster"),
        "  Bar provider: " .. ABO._detectActionBarProvider(),
        "  Buttons detected: " .. tostring(#buttons),
        "  Assignments in active profile: " .. tostring(assignments),
        "  Key overrides expected/live: " .. tostring(expectedCount) .. "/" .. tostring(driverCount),
        "  Last refresh: " .. tostring((self._lastStats and self._lastStats.keys) or 0) .. " key(s), " .. tostring((self._lastStats and self._lastStats.assigned) or 0) .. " assigned slot(s)",
        "  Problems: missing buttons " .. tostring(missingButtons) .. ", missing sequences " .. tostring(missingSequences) .. ", no key " .. tostring(noKeys) .. ", stale overlays " .. tostring(staleOverlays),
    }
    if driverCount ~= expectedCount then
        lines[#lines + 1] = "  Repair suggested: live binding count does not match the current scan."
    elseif missingButtons > 0 or missingSequences > 0 or staleOverlays > 0 then
        lines[#lines + 1] = "  Repair suggested: stale or invalid override data was found."
    else
        lines[#lines + 1] = "  No obvious override problems found."
    end
    return table.concat(lines, "\n")
end

function ABO:PrintDiagnostics()
    local report = self:GetDiagnosticReport()
    for line in tostring(report):gmatch("[^\n]+") do
        ABO:PrintMessage(line)
    end
end

function ABO:ResetOverrideVisuals()
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Override visuals can only be reset out of combat.")
        return
    end
    for name in pairs(self._overlays or {}) do
        self:HideOverlay(name)
    end
    self:RefreshOverlays()
    ABO:PrintMessage("Actionbar Override visuals rebuilt.")
end

function ABO:ClearStaleBindings()
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Override bindings can only be repaired out of combat.")
        self.pendingRefresh = true
        return
    end
    self:ClearLiveBindings()
    self:Refresh("clear-stale-bindings")
    ABO:PrintMessage("Actionbar Override secure bindings rebuilt.")
end

function ABO:Repair()
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Overrides can only be repaired out of combat.")
        self.pendingRefresh = true
        return
    end
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true) or {}
    local activeButtons = self:GetActionButtons()
    local buttonsByName = {}
    for _, info in ipairs(activeButtons) do
        buttonsByName[info.name] = info
    end
    local removed = 0
    local affected = {}
    for storageKey, assignment in pairs(overrides) do
        local _context, btnName = ABO._splitAssignmentStorageKey(storageKey)
        btnName = type(assignment) == "table" and (assignment.buttonName or btnName) or btnName
        local activeButton = type(assignment) == "table" and (
            buttonsByName[btnName]
            or (ABO._findActionButtonInfoForAssignment
                and ABO._findActionButtonInfoForAssignment(storageKey, assignment, activeButtons))
        ) or nil
        if type(assignment) ~= "table" or not assignment.seqName or not activeButton or not ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx) then
            if type(assignment) == "table" and assignment.seqName then
                affected[assignment.seqName] = true
            end
            overrides[storageKey] = nil
            removed = removed + 1
        end
    end
    for name in pairs(self._overlays or {}) do
        self:HideOverlay(name)
    end
    self:ClearLiveBindings()
    self:Refresh("repair")
    for seqName in pairs(affected) do
        self:NotifyEMSKeybindChanged(seqName, self:GetSequenceOverrideKey(seqName))
    end
    ABO:PrintMessage("Actionbar Override repair complete. Removed " .. tostring(removed) .. " invalid assignment(s).")
end

function ABO:PrintAssignments()
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and overrides) then
        return
    end
    local count = 0
    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName then
            count = count + 1
            local _context, btnName = ABO._splitAssignmentStorageKey(storageKey)
            btnName = assignment.buttonName or btnName or storageKey
            local label = ABO._getContextLabelForAssignment(storageKey, assignment)
            ABO:PrintMessage("  " .. tostring(btnName) .. " [" .. tostring(label) .. "] -> " .. tostring(assignment.seqName))
        end
    end
    if count == 0 then
        ABO:PrintMessage("  No direct slot assignments.")
    end
end

function ABO:PrintStatus()
    local sv = ABO._ensureSV()
    if not sv then
        ABO:PrintMessage("Actionbar Overrides unavailable: SavedVariables not ready.")
        return
    end
    local stats = self._lastStats or {}
    ABO:PrintMessage("Actionbar Overrides: " .. (sv.enabled and "ON" or "OFF"))
    ABO:PrintMessage("  Right-click picker: " .. (sv.pickerOnRightClick and "ON" or "OFF"))
    ABO:PrintMessage("  Assigning to an occupied normal/form slot removes its native action; clearing the override leaves the slot empty.")
    ABO:PrintMessage("  Profile mode: " .. tostring(self:GetProfileMode()) .. " (" .. self:GetActiveProfileLabel() .. ")")
    ABO:PrintMessage("  Active bar context: " .. tostring(self.GetActiveFormContextLabel and self:GetActiveFormContextLabel() or "Normal/Caster"))
    ABO:PrintMessage("  Icon mode: " .. tostring(sv.iconMode or "current") .. ", cooldown swipe: " .. (sv.showCooldown and "ON" or "OFF") .. ", GCD: " .. (sv.showGlobalCooldown and "ON" or "OFF"))
    ABO:PrintMessage("  Usability visuals: " .. (sv.showUsability and "ON" or "OFF") .. ", out-of-range tint: " .. (sv.showOutOfRangeTint and "ON" or "OFF"))
    ABO:PrintMessage("  Tooltips: " .. (sv.showTooltips and "ON" or "OFF") .. ", drag-and-drop assignment: " .. (sv.dragDropAssignment and "ON" or "OFF") .. ", editing: " .. (sv.editMode ~= false and "UNLOCKED" or "LOCKED"))
    ABO:PrintMessage("  Variant modifier keys: " .. (sv.includeVariants and "ON" or "OFF"))
    ABO:PrintMessage("  Explicit EMS keybind conflicts: " .. (sv.respectExplicitKeybinds and "SKIPPED" or "ALLOWED"))
    ABO:PrintMessage(
        "  Last scan: "
            .. tostring(stats.slots or 0)
            .. " slot(s), "
            .. tostring(stats.keys or 0)
            .. " key override(s), "
            .. tostring(stats.assigned or 0)
            .. " direct assignment(s), "
            .. tostring(stats.macro or 0)
            .. " macro-stub slot(s)"
    )
    self:PrintAssignments()
end

function ABO:HandleSlashCommand(arg)
    local sub, rest = (arg or ""):match("^(%S*)%s*(.*)$")
    sub = (sub or ""):lower()
    rest = ABO._trim(rest or "")
    local restLower = rest:lower()

    if sub == "options" or sub == "config" then
        self:OpenOptions()
    elseif sub == "on" or sub == "enable" then
        self:SetEnabled(true)
    elseif sub == "off" or sub == "disable" then
        self:SetEnabled(false)
    elseif sub == "toggle" then
        self:SetEnabled(not self:IsEnabled())
    elseif sub == "refresh" or sub == "scan" then
        self:Refresh("slash")
        self:PrintStatus()
    elseif sub == "picker" then
        if restLower == "on" or restLower == "enable" then
            self:SetPickerEnabled(true)
        elseif restLower == "off" or restLower == "disable" then
            self:SetPickerEnabled(false)
        else
            local sv = ABO._ensureSV()
            self:SetPickerEnabled(not (sv and sv.pickerOnRightClick))
        end
    elseif sub == "variants" then
        if restLower == "on" or restLower == "enable" then
            self:SetIncludeVariants(true)
        elseif restLower == "off" or restLower == "disable" then
            self:SetIncludeVariants(false)
        else
            local sv = ABO._ensureSV()
            self:SetIncludeVariants(not (sv and sv.includeVariants))
        end
    elseif sub == "profile" or sub == "profiles" then
        if restLower == "spec" or restLower == "loadout" or restLower == "global" then
            self:SetProfileMode(restLower)
        else
            ABO:PrintMessage("Usage: /gems aboverride profile global|spec|loadout")
        end
    elseif sub == "icon" or sub == "icons" then
        if restLower == "current" or restLower == "next" or restLower == "fixed" then
            self:SetIconMode(restLower)
        else
            ABO:PrintMessage("Usage: /gems aboverride icon current|next|fixed")
        end
    elseif sub == "tooltip" or sub == "tooltips" then
        if restLower == "on" or restLower == "enable" then
            self:SetShowTooltips(true)
        elseif restLower == "off" or restLower == "disable" then
            self:SetShowTooltips(false)
        else
            local sv = ABO._ensureSV()
            self:SetShowTooltips(not (sv and sv.showTooltips))
        end
    elseif sub == "drag" or sub == "dragdrop" then
        if restLower == "on" or restLower == "enable" then
            self:SetDragDropEnabled(true)
        elseif restLower == "off" or restLower == "disable" then
            self:SetDragDropEnabled(false)
        else
            local sv = ABO._ensureSV()
            self:SetDragDropEnabled(not (sv and sv.dragDropAssignment))
        end
    elseif sub == "edit" or sub == "editing" then
        if restLower == "on" or restLower == "unlock" or restLower == "unlocked" or restLower == "enable" then
            self:SetEditMode(true)
        elseif restLower == "off" or restLower == "lock" or restLower == "locked" or restLower == "disable" then
            self:SetEditMode(false)
        else
            local sv = ABO._ensureSV()
            self:SetEditMode(not (sv and sv.editMode ~= false))
        end
    elseif sub == "lock" then
        self:SetEditMode(false)
    elseif sub == "unlock" then
        self:SetEditMode(true)
    elseif sub == "repair" then
        self:Repair()
        self:PrintDiagnostics()
    elseif sub == "resetvisuals" or sub == "visuals" then
        self:ResetOverrideVisuals()
    elseif sub == "unbindall" or sub == "stale" or sub == "bindings" then
        self:ClearStaleBindings()
    elseif sub == "debug" or sub == "diagnostics" or sub == "diag" then
        self:PrintDiagnostics()
    elseif sub == "keybinds" or sub == "conflicts" then
        if restLower == "skip" or restLower == "on" then
            self:SetRespectExplicitKeybinds(true)
        elseif restLower == "allow" or restLower == "off" then
            self:SetRespectExplicitKeybinds(false)
        else
            local sv = ABO._ensureSV()
            self:SetRespectExplicitKeybinds(not (sv and sv.respectExplicitKeybinds))
        end
    elseif sub == "clearall" or sub == "clear" then
        self:ClearAllAssignments()
    elseif sub == "list" or sub == "assignments" then
        self:PrintAssignments()
    elseif sub == "status" or sub == "" then
        self:PrintStatus()
    else
        ABO:PrintMessage("Usage: /gems abo on|off|status|refresh|options")
        ABO:PrintMessage("       /gems abo edit on|off")
        ABO:PrintMessage("       /gems abo repair|debug|clearall")
        ABO:PrintMessage("Basic toggles are also available under /gems options > Plugins.")
    end
end

function ABO:Init()
    if self.enabled then
        return
    end
    ABO._ensureSV()

    local frame = CreateFrame("Frame", "GRIPEMS_ABOEventFrame")
    local function register(event)
        return ABO._registerEventIfSupported(frame, event)
    end
    register("PLAYER_ENTERING_WORLD")
    register("PLAYER_MOUNT_DISPLAY_CHANGED")
    register("ACTIONBAR_SLOT_CHANGED")
    register("SPELL_UPDATE_COOLDOWN")
    register("ACTIONBAR_UPDATE_COOLDOWN")
    register("SPELL_UPDATE_USABLE")
    register("SPELL_UPDATE_CHARGES")
    ABO._registerUnitEventIfSupported(frame, "LOSS_OF_CONTROL_ADDED", "player")
    ABO._registerUnitEventIfSupported(frame, "LOSS_OF_CONTROL_UPDATE", "player")
    register("PLAYER_TARGET_CHANGED")
    register("UNIT_POWER_UPDATE")
    register("ACTIONBAR_PAGE_CHANGED")
    register("UPDATE_BINDINGS")
    register("PLAYER_REGEN_DISABLED")
    register("PLAYER_REGEN_ENABLED")
    register("PLAYER_SPECIALIZATION_CHANGED")
    register("ACTIVE_TALENT_GROUP_CHANGED")
    register("TRAIT_CONFIG_UPDATED")
    -- Modern saved talent-loadout transitions have dedicated events. These are
    -- the authoritative profile-switch notifications on current clients; generic
    -- TRAIT_CONFIG_UPDATED can fire for edits to the same config and is not
    -- sufficient to detect a selected saved-loadout change.
    register("SELECTED_LOADOUT_CHANGED")
    register("ACTIVE_COMBAT_CONFIG_CHANGED")
    register("UPDATE_BONUS_ACTIONBAR")
    register("UPDATE_VEHICLE_ACTIONBAR")
    register("UPDATE_OVERRIDE_ACTIONBAR")
    register("ACTIONBAR_UPDATE_STATE")
    register("UPDATE_SHAPESHIFT_USABLE")
    register("UPDATE_SHAPESHIFT_FORM")
    register("UPDATE_EXTRA_ACTIONBAR")
    register("UPDATE_POSSESS_BAR")
    register("PET_BATTLE_OPENING_DONE")
    register("PET_BATTLE_CLOSE")

    local profileContextEvents = {
        PLAYER_SPECIALIZATION_CHANGED = true,
        ACTIVE_TALENT_GROUP_CHANGED = true,
        TRAIT_CONFIG_UPDATED = true,
        SELECTED_LOADOUT_CHANGED = true,
        ACTIVE_COMBAT_CONFIG_CHANGED = true,
    }

    local actionBarTransitionEvents = {
        ACTIONBAR_PAGE_CHANGED = true,
        UPDATE_BONUS_ACTIONBAR = true,
        UPDATE_VEHICLE_ACTIONBAR = true,
        UPDATE_OVERRIDE_ACTIONBAR = true,
        UPDATE_POSSESS_BAR = true,
        UPDATE_EXTRA_ACTIONBAR = true,
        UPDATE_SHAPESHIFT_FORM = true,
        PET_BATTLE_OPENING_DONE = true,
        PET_BATTLE_CLOSE = true,
    }

    local function actionSlotSignature()
        if not GetActionInfo then
            return nil
        end

        local buttons = ABO:GetActionButtons()
        if not buttons or #buttons == 0 then
            return nil
        end

        local parts = {}
        for _, info in ipairs(buttons) do
            local slot = info and info.slot
            if slot then
                local ok, actionType, id, subType = pcall(GetActionInfo, slot)
                if ok then
                    parts[#parts + 1] = tostring(slot)
                        .. ":" .. tostring(actionType or "")
                        .. ":" .. tostring(id or "")
                        .. ":" .. tostring(subType or "")
                else
                    parts[#parts + 1] = tostring(slot) .. ":error"
                end
            end
        end

        return table.concat(parts, "|")
    end

    local function actionSlotStateChanged()
        local signature = actionSlotSignature()
        if not signature then
            return true
        end

        if ABO._lastActionBarSlotSignature == signature then
            return false
        end

        ABO._lastActionBarSlotSignature = signature
        return true
    end

    local function shouldIgnoreNativeSlotNoise()
        local untilTime = ABO._suppressSlotChangedUntil
        if type(untilTime) ~= "number" then
            return false
        end

        local now = ABO._now and ABO._now() or (GetTime and GetTime()) or 0
        return now > 0 and now < untilTime
    end

    local function queueAssignedVisualRefresh()
        if ABO._assignedVisualRefreshQueued then
            return
        end

        ABO._assignedVisualRefreshQueued = true
        local function run()
            ABO._assignedVisualRefreshQueued = nil
            if ABO and ABO.pluginEnabled and not ABO:IsActionBarSuspended() then
                ABO:RefreshAssignedSequenceVisuals(nil, false)
            end
        end

        if C_Timer and C_Timer.After then
            C_Timer.After(0.06, run)
        else
            run()
        end
    end

    frame:SetScript("OnEvent", function(_, event)
        if not ABO.pluginEnabled then
            return
        end

        if event == "PLAYER_REGEN_DISABLED" then
            return
        elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
            local function reconcileVisuals()
                if ABO and ABO.pluginEnabled and ABO.RestorePreparedOverlayVisualsCombatSafe then
                    ABO:RestorePreparedOverlayVisualsCombatSafe("PLAYER_MOUNT_DISPLAY_CHANGED")
                end
            end
            reconcileVisuals()
            if C_Timer and C_Timer.After then
                C_Timer.After(0.05, reconcileVisuals)
                C_Timer.After(0.15, reconcileVisuals)
                C_Timer.After(0.35, reconcileVisuals)
            end
            if ABO:IsRestricted() then
                ABO.pendingRefresh = true
                return
            end
            ABO:ScheduleRefresh("PLAYER_MOUNT_DISPLAY_CHANGED", 0)
            return
        elseif event == "PLAYER_REGEN_ENABLED" then
            if ABO.pendingRefresh then
                ABO:Refresh("combat-deferred")
            end
            return
        elseif event == "SPELL_UPDATE_COOLDOWN"
            or event == "ACTIONBAR_UPDATE_COOLDOWN"
            or event == "SPELL_UPDATE_USABLE"
            or event == "SPELL_UPDATE_CHARGES"
            or event == "LOSS_OF_CONTROL_ADDED"
            or event == "LOSS_OF_CONTROL_UPDATE"
            or event == "PLAYER_TARGET_CHANGED"
            or event == "UNIT_POWER_UPDATE"
            or event == "ACTIONBAR_UPDATE_STATE"
            or event == "UPDATE_SHAPESHIFT_USABLE" then
            if ABO:IsActionBarSuspended() then
                return
            end
            -- These events are often emitted by ordinary button presses, cooldown
            -- ticks, resource changes, and native pushed-state repainting. They
            -- should refresh only the existing override visuals. Running the full
            -- restore/mid/late/settled refresh cycle here causes noisy debug logs
            -- and unnecessary secure binding rebuilds on every hotkey press.
            queueAssignedVisualRefresh()
            return
        elseif event == "ACTIONBAR_SLOT_CHANGED" then
            if ABO:IsRestricted() then
                ABO.pendingRefresh = true
                return
            end

            local changed = actionSlotStateChanged()
            if shouldIgnoreNativeSlotNoise() and not changed then
                return
            end

            if not changed and not ABO:IsActionBarSuspended() then
                return
            end

            -- ACTIONBAR_SLOT_CHANGED is very noisy and can be caused by our own
            -- native button repaint calls. Treat it as a coalesced slot-content
            -- refresh instead of a full transition chain, otherwise one repaint
            -- can schedule restore/mid/late/settled refreshes repeatedly.
            ABO:ScheduleRefresh("ACTIONBAR_SLOT_CHANGED", 0.08)
            return
        elseif profileContextEvents[event] then
            if ABO:IsRestricted() then
                ABO.pendingRefresh = true
                return
            end
            ABO:UpdateActiveProfileContext(event, true)
            ABO:Refresh(event)
            if C_Timer and C_Timer.After then
                C_Timer.After(0.15, function()
                    if ABO and ABO.pluginEnabled and not ABO:IsRestricted() then
                        ABO:Refresh(event .. "-settled")
                    end
                end)
            end
            return
        elseif actionBarTransitionEvents[event] then
            local function transitionRefresh(reason)
                if not (ABO and ABO.pluginEnabled) then
                    return
                end
                if ABO:IsRestricted() then
                    ABO.pendingRefresh = true
                    if ABO.RestorePreparedOverlayVisualsCombatSafe then
                        ABO:RestorePreparedOverlayVisualsCombatSafe(reason)
                    end
                    return
                end

                if ABO:IsActionBarSuspended() then
                    -- Entering a special bar: hide ABO input layers once, then
                    -- let one small native repaint wave settle the skyriding icon.
                    -- Re-running this on every transition event causes flicker.
                    if not ABO._actionBarWasSuspended then
                        ABO._actionBarWasSuspended = true
                        ABO:Refresh(reason .. "-suspend")
                    end
                else
                    -- Leaving the special bar: restore ABO visuals immediately.
                    -- Normal non-suspended bar transitions still refresh normally.
                    ABO._actionBarWasSuspended = nil
                    ABO:Refresh(reason .. "-restore")
                    queueAssignedVisualRefresh()
                end
            end

            local now = ABO._now and ABO._now() or (GetTime and GetTime()) or 0
            local suspendedState = ABO:IsActionBarSuspended() and "suspended" or "normal"
            local transitionKey = event .. ":" .. suspendedState
            if ABO._lastActionBarTransitionKey == transitionKey
                and type(ABO._lastActionBarTransitionAt) == "number"
                and now > 0
                and (now - ABO._lastActionBarTransitionAt) < 0.10 then
                return
            end
            ABO._lastActionBarTransitionKey = transitionKey
            ABO._lastActionBarTransitionAt = now
            ABO._actionBarTransitionToken = (ABO._actionBarTransitionToken or 0) + 1
            local token = ABO._actionBarTransitionToken

            transitionRefresh(event)
            if C_Timer and C_Timer.After then
                C_Timer.After(0.12, function()
                    if ABO and ABO._actionBarTransitionToken == token then
                        transitionRefresh(event .. "-mid")
                    end
                end)
                C_Timer.After(0.35, function()
                    if ABO and ABO._actionBarTransitionToken == token then
                        transitionRefresh(event .. "-late")
                    end
                end)
                C_Timer.After(0.75, function()
                    if ABO and ABO._actionBarTransitionToken == token then
                        transitionRefresh(event .. "-settled")
                    end
                end)
            end
            return
        end
        ABO:ScheduleRefresh(event)
    end)
    self.eventFrame = frame

    -- Plugin API event subscriptions are owned by Bootstrap.lua.

    self.enabled = true
    self:ScheduleRefresh("init", 0.5)
end
