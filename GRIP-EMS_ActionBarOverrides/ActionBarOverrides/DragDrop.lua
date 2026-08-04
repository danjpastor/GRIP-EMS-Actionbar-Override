local _, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local ABO = NS.ActionBarOverrides

function ABO:IsDraggingSequence()
    return type(self._dragSeqName) == "string" and self._dragSeqName ~= ""
end

function ABO:CreateDragFrame()
    if self.dragFrame then
        return self.dragFrame
    end
    local frame = CreateFrame("Frame", "GRIPEMS_ABODragFrame", UIParent, "BackdropTemplate")
    frame:SetSize(190, 34)
    frame:SetFrameStrata("TOOLTIP")
    frame:EnableMouse(false)
    ABO._setFrameBackdrop(frame)
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(24, 24)
    frame.icon:SetPoint("LEFT", frame, "LEFT", 6, 0)
    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.text:SetPoint("LEFT", frame.icon, "RIGHT", 6, 0)
    frame.text:SetPoint("RIGHT", frame, "RIGHT", -6, 0)
    frame.text:SetJustifyH("LEFT")
    frame.text:SetWordWrap(false)
    frame:Hide()
    frame:SetScript("OnUpdate", function(f)
        if not ABO or not ABO:IsDraggingSequence() then
            f:Hide()
            return
        end
        if GetCursorPosition and UIParent and UIParent.GetEffectiveScale then
            local x, y = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale() or 1
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (x / scale) + 16, (y / scale) - 8)
        end
    end)
    self.dragFrame = frame
    return frame
end

function ABO:BeginSequenceDrag(seqName, icon)
    local sv = ABO._ensureSV()
    if not (sv and sv.dragDropAssignment and sv.editMode ~= false and seqName and ABO._resolveSequenceButton(seqName)) then
        return
    end
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Overrides can only be edited out of combat.")
        return
    end

    self._dragSeqName = seqName
    self._dragCompleted = false
    local frame = self:CreateDragFrame()
    if frame.icon then
        frame.icon:SetTexture(icon or ABO._resolveSequenceIcon(seqName, nil))
    end
    if frame.text then
        frame.text:SetText("" .. tostring(seqName))
    end
    frame:Show()

    if not self._worldMouseUpHooked and WorldFrame and WorldFrame.HookScript then
        WorldFrame:HookScript("OnMouseUp", function()
            if ABO and ABO:IsDraggingSequence() then
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        local ABO2 = ABO
                        if ABO2 and ABO2:IsDraggingSequence() and not ABO2._dragCompleted then
                            ABO2:FinishSequenceDragOrDrop()
                        end
                    end)
                else
                    ABO:FinishSequenceDragOrDrop()
                end
            end
        end)
        self._worldMouseUpHooked = true
    end
end

function ABO:EndSequenceDrag(completed)
    if completed then
        self._dragCompleted = true
    end
    self._dragSeqName = nil
    for _, info in ipairs(self:GetActionButtons()) do
        ABO._setDropHighlight(info.frame, false)
    end
    if self.dragFrame then
        self.dragFrame:Hide()
    end
    if GameTooltip then
        GameTooltip:Hide()
    end
end

function ABO:CanDropSequenceOnButton(btn)
    local sv = ABO._ensureSV()
    local slot = ABO._getButtonSlot(btn)
    if not (sv and sv.dragDropAssignment and sv.editMode ~= false and self:IsDraggingSequence() and slot) then
        return false
    end
    if ABO:IsRestricted() then
        return false
    end
    local btnName = ABO._getButtonName(btn)
    local overrides = ABO._getSlotOverrides(sv, true)
    local current = ABO._getAssignmentForButton(overrides, btn, slot)
    if current then
        return true
    end
    local contextKey = ABO.GetActiveFormContextKey and ABO:GetActiveFormContextKey() or "normal"
    return contextKey == "skyriding" or (not sv.onlyEmptySlots) or ABO._isActionSlotEmpty(slot)
end

function ABO:DropSequenceOnButton(btn)
    if not self:IsDraggingSequence() then
        return false
    end
    local seqName = self._dragSeqName
    if not self:CanDropSequenceOnButton(btn) then
        ABO:PrintMessage("Drag assignment failed: drop the sequence on an empty actionbar override slot.")
        self:EndSequenceDrag(false)
        return true
    end
    self:AssignSequenceToButton(btn, seqName, nil)
    self:EndSequenceDrag(true)
    return true
end

function ABO:TryDropOnMouseFocus()
    if not self:IsDraggingSequence() then
        return false
    end
    if MouseIsOver then
        for _, info in ipairs(self:GetActionButtons()) do
            local btn = info.frame
            local overlay = info.name and self._overlays and self._overlays[info.name]
            if (btn and MouseIsOver(btn)) or (overlay and overlay:IsShown() and MouseIsOver(overlay)) then
                return self:DropSequenceOnButton(btn)
            end
        end
    end
    if GetMouseFoci then
        local ok, foci = pcall(GetMouseFoci)
        if ok and type(foci) == "table" then
            for _, focus in ipairs(foci) do
                local btn = focus
                while btn do
                    if btn.GetName then
                        local name = btn:GetName()
                        if name and (self._hookedButtons[name] or self._overlays[name]) then
                            return self:DropSequenceOnButton(btn)
                        end
                    end
                    btn = btn.GetParent and btn:GetParent() or nil
                end
            end
        end
    elseif GetMouseFocus then
        local focus = GetMouseFocus()
        local btn = focus
        while btn do
            if btn.GetName then
                local name = btn:GetName()
                if name and (self._hookedButtons[name] or self._overlays[name]) then
                    return self:DropSequenceOnButton(btn)
                end
            end
            btn = btn.GetParent and btn:GetParent() or nil
        end
    end
    return false
end

function ABO:FinishSequenceDragOrDrop()
    if not self:IsDraggingSequence() then
        return
    end
    if not self:TryDropOnMouseFocus() then
        self:EndSequenceDrag(false)
    end
end

function ABO:ShowDropTooltip(btn)
    if not (GameTooltip and self:IsDraggingSequence()) then
        return
    end
    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
    if self:CanDropSequenceOnButton(btn) then
        GameTooltip:SetText("Assign Actionbar Override", 1, 1, 1)
        GameTooltip:AddLine("Drop to assign: " .. tostring(self._dragSeqName), 0.3, 1, 0.6)
        GameTooltip:AddLine("Release the mouse button over this slot.", 0.8, 0.8, 0.8)
        ABO._setDropHighlight(btn, true)
    else
        GameTooltip:SetText("Cannot assign here", 1, 0.2, 0.2)
        local sv = ABO._ensureSV()
        if sv and sv.editMode == false then
            GameTooltip:AddLine("Override editing is locked.", 0.8, 0.8, 0.8)
        else
            GameTooltip:AddLine("Drop sequences on empty actionbar slots or existing override slots.", 0.8, 0.8, 0.8)
        end
        ABO._setDropHighlight(btn, false)
    end
    GameTooltip:Show()
end

function ABO:SetupSequenceListRowDrag(row, data)
    if not row then
        return
    end
    if not row._gripABODragHooked then
        row:RegisterForDrag("LeftButton")
        row:SetScript("OnDragStart", function(frame)
            local seqData = frame._seqData
            if seqData and seqData.name and ABO then
                ABO:BeginSequenceDrag(seqData.name, seqData.icon)
            end
        end)
        row:SetScript("OnDragStop", function()
            if ABO and ABO:IsDraggingSequence() then
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        local ABO2 = ABO
                        if ABO2 and ABO2:IsDraggingSequence() and not ABO2._dragCompleted then
                            ABO2:FinishSequenceDragOrDrop()
                        end
                    end)
                else
                    ABO:FinishSequenceDragOrDrop()
                end
            end
        end)
        row._gripABODragHooked = true
    end
end

function ABO:SetShowTooltips(enabled)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    sv.showTooltips = enabled and true or false
end

function ABO:SetDragDropEnabled(enabled)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    sv.dragDropAssignment = enabled and true or false
    if not sv.dragDropAssignment then
        self:EndSequenceDrag(false)
    end
    ABO:PrintMessage("Actionbar Override drag-and-drop assignment " .. (sv.dragDropAssignment and "ON" or "OFF"))
end

function ABO:SetEditMode(enabled)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    sv.editMode = enabled and true or false
    if not sv.editMode then
        self:EndSequenceDrag(false)
        self:HidePickerMenu()
    end
    self:RefreshButtonHooks()
    ABO:PrintMessage("Actionbar Override editing " .. (sv.editMode and "UNLOCKED" or "LOCKED"))
end

function ABO:RefreshButtonHooks()
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    for _, info in ipairs(self:GetActionButtons()) do
        local btn = info.frame
        local name = info.name or ABO._getButtonName(btn)
        if name and not self._hookedButtons[name] then
            btn:HookScript("OnMouseUp", function(frame, mouseButton)
                local manager = ABO
                if not manager then
                    return
                end
                if mouseButton == "LeftButton" and manager:IsDraggingSequence() then
                    manager:DropSequenceOnButton(frame)
                    return
                end
                if mouseButton == "RightButton" and manager:IsEditModeEnabled() then
                    manager:OpenPickerForButton(frame)
                end
            end)
            btn:HookScript("OnEnter", function(frame)
                local manager = ABO
                if manager and manager:IsDraggingSequence() then
                    manager:ShowDropTooltip(frame)
                end
            end)
            btn:HookScript("OnLeave", function(frame)
                ABO._setDropHighlight(frame, false)
                if ABO and ABO:IsDraggingSequence() and GameTooltip then
                    GameTooltip:Hide()
                end
            end)
            btn:HookScript("OnReceiveDrag", function(frame)
                local manager = ABO
                if manager and manager:IsDraggingSequence() then
                    manager:DropSequenceOnButton(frame)
                end
            end)
            self._hookedButtons[name] = true
        end
    end
end

function ABO:RefreshOverlays()
    local sv = ABO._ensureSV()
    local seen = {}
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and sv.enabled and overrides) then
        for name in pairs(self._overlays) do
            self:HideOverlay(name)
        end
        self:ForceNativeActionButtonRefreshes("disabled")
        return
    end

    -- Keep the prepared secure overlay intact while a special bar is active.
    -- Its secure visibility driver hides the click layer, while these addon-only
    -- visual regions are hidden non-destructively so Blizzard can paint the
    -- skyriding icon. Preserving the wiring lets an in-combat dismount restore
    -- immediately without rebuilding protected attributes.
    if self:IsActionBarSuspended() then
        for _, overlay in pairs(self._overlays) do
            if overlay and overlay._gripVisualActive then
                ABO._hideOverlayVisualRegions(overlay)
            end
        end
        return
    end

    for _, info in ipairs(self:GetActionButtons()) do
        local btnName = info.name or ABO._getButtonName(info.frame)
        local assignment = ABO._getAssignmentForButton(overrides, info.frame, info.slot)
        seen[btnName] = true
        if type(assignment) == "table" and assignment.seqName then
            self:UpdateOverlay(info.frame, assignment)
        else
            self:HideOverlay(btnName)
        end
    end
    for name in pairs(self._overlays) do
        if not seen[name] then
            self:HideOverlay(name)
        end
    end

    -- Pre-create the visual texture for saved inactive Druid contexts. Without
    -- this, the secure key route works after /reload but the first in-combat
    -- form switch has no icon object to reveal until combat ends.
    if self.PrimeDruidFormOverlayVisuals then
        self:PrimeDruidFormOverlayVisuals(overrides)
    end
end

function ABO:AssignSequenceToButton(btn, seqName, variantIdx)
    local sv = ABO._ensureSV()
    local btnName = ABO._getButtonName(btn)
    local slot = ABO._getButtonSlot(btn)
    if not (sv and btnName and slot) then
        ABO:PrintMessage("Actionbar Override assignment failed: button not recognized.")
        return
    end
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Overrides can only be edited out of combat.")
        return
    end
    local activeContextKey = ABO.GetActiveFormContextKey and ABO:GetActiveFormContextKey() or "normal"
    if sv.onlyEmptySlots and activeContextKey ~= "skyriding" and not ABO._isActionSlotEmpty(slot) then
        ABO:PrintMessage("Actionbar Overrides can only be assigned to empty action bar slots.")
        return
    end
    if not ABO._resolveSequenceButton(seqName, variantIdx) then
        ABO:PrintMessage("Actionbar Override assignment failed: sequence button is not available for " .. tostring(seqName) .. ".")
        return
    end
    if self.RecompileSequenceForMacrotextGuard then
        self:RecompileSequenceForMacrotextGuard(seqName)
    end

    self:UpdateActiveProfileContext("slot-assigned")
    local overrides = ABO._getSlotOverrides(sv, true)
    local storageKey = ABO._getAssignmentStorageKeyForButtonName(btnName, slot)
    local oldAssignment, oldStorageKey = ABO._getAssignmentForButton(overrides, btn, slot)
    local oldSeqName = type(oldAssignment) == "table" and oldAssignment.seqName or nil
    -- When an equivalent assignment came from another action-bar provider,
    -- replace its old frame-specific record with the current provider's frame.
    if oldStorageKey and oldStorageKey ~= storageKey then
        overrides[oldStorageKey] = nil
    end
    local keybind = ABO._getPrimaryRawKeyForButton(btn)
    local contextKey, contextLabel = ABO._getActiveFormContext()

    sv.enabled = true -- assigning a slot turns the system on automatically
    ABO._setVisualGrace(btnName, 1.0)
    overrides[storageKey] = {
        seqName = seqName,
        variantIdx = variantIdx,
        buttonName = btnName,
        storageKey = storageKey,
        contextKey = contextKey,
        contextLabel = contextLabel,
        slot = slot,
        canonicalID = ABO._getCanonicalButtonID and ABO._getCanonicalButtonID(btnName, slot) or nil,
        keybind = keybind,
        assignedAt = time and time() or nil,
    }
    self:ScheduleRefresh("slot-assigned", 0)
    if oldSeqName and oldSeqName ~= seqName then
        self:NotifyEMSKeybindChanged(oldSeqName, self:GetSequenceOverrideKey(oldSeqName))
    end
    self:NotifyEMSKeybindChanged(seqName, keybind)
    self:PrintMessage("Actionbar Override: " .. btnName .. " [" .. tostring(contextLabel or "Normal/Caster") .. "] -> " .. tostring(seqName))
end

function ABO:ClearOverrideForButton(btnOrName)
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and overrides) then
        return
    end
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Overrides can only be edited out of combat.")
        return
    end

    local storageKey, btnName, assignment
    if type(btnOrName) == "string" and overrides[btnOrName] then
        storageKey = btnOrName
        local _context, parsedName = ABO._splitAssignmentStorageKey(storageKey)
        btnName = parsedName or btnOrName
        assignment = overrides[storageKey]
    else
        local btn = type(btnOrName) == "string" and _G[btnOrName] or btnOrName
        btnName = type(btnOrName) == "string" and btnOrName or ABO._getButtonName(btn)
        local slot = btn and ABO._getButtonSlot(btn) or nil
        assignment, storageKey = ABO._getAssignmentForButton(overrides, btn or btnName, slot)
    end

    if storageKey and assignment then
        local seqName = type(assignment) == "table" and assignment.seqName or nil
        overrides[storageKey] = nil
        if self._visualGraceByButton then
            self._visualGraceByButton[btnName] = nil
        end
        self:HideOverlay(btnName)
        -- Clear live secure bindings immediately after slot removal.
        self:Refresh("slot-cleared")
        if seqName then
            self:NotifyEMSKeybindChanged(seqName, self:GetSequenceOverrideKey(seqName))
        end
        local label = ABO._getContextLabelForAssignment(storageKey, assignment)
        ABO:PrintMessage("Override cleared for " .. tostring(btnName) .. " [" .. tostring(label) .. "]")
    end
end

function ABO:ClearAllAssignments()
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and overrides) then
        return
    end
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Overrides can only be edited out of combat.")
        return
    end
    local affected = {}
    for storageKey, assignment in pairs(overrides) do
        local _context, btnName = ABO._splitAssignmentStorageKey(storageKey)
        if type(assignment) == "table" and assignment.seqName then
            affected[assignment.seqName] = true
        end
        overrides[storageKey] = nil
        if self._visualGraceByButton then
            self._visualGraceByButton[btnName or storageKey] = nil
        end
        self:HideOverlay(btnName or storageKey)
    end
    self:Refresh("clear-all")
    for seqName in pairs(affected) do
        self:NotifyEMSKeybindChanged(seqName, nil)
    end
    ABO:PrintMessage("All Actionbar Override slot assignments cleared.")
end

function ABO:SetProfileMode(mode)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    if mode ~= "spec" and mode ~= "loadout" then
        mode = "global"
    end
    sv.profileMode = mode
    sv.profileModeExplicit = true
    self:UpdateActiveProfileContext("profile-mode", true)
    self:ScheduleRefresh("profile-mode", 0)
    self:PrintMessage("Actionbar Override profile mode: " .. mode .. " (" .. self:GetActiveProfileLabel() .. ")")
end

function ABO:SetIconMode(mode)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    if mode ~= "next" and mode ~= "fixed" then
        mode = "current"
    end
    sv.iconMode = mode
    self:RefreshAssignedSequenceVisuals(nil, false)
    ABO:PrintMessage("Actionbar Override icon mode: " .. mode)
end

function ABO:SetShowCooldown(enabled)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    sv.showCooldown = enabled and true or false
    self:RefreshAssignedSequenceVisuals(nil, false)
end

function ABO:SetShowGlobalCooldown(enabled)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    sv.showGlobalCooldown = enabled and true or false
    self:RefreshAssignedSequenceVisuals(nil, false)
end

function ABO:SetShowUsability(enabled)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    sv.showUsability = enabled and true or false
    self:RefreshAssignedSequenceVisuals(nil, false)
end

function ABO:GetAssignmentRows()
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true) or {}
    local buttonsByName = {}
    for _, info in ipairs(self:GetActionButtons()) do
        buttonsByName[info.name] = info
    end
    local rows = {}
    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName then
            local activeContext, btnName, contextKey = ABO._storageKeyMatchesActiveContext(storageKey)
            btnName = assignment.buttonName or btnName or storageKey
            local info = buttonsByName[btnName]
            local key = assignment.keybind
            if not key and info and info.frame then
                key = ABO._getPrimaryRawKeyForButton(info.frame)
            end
            local sequenceAvailable = ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx) and true or false
            local assignmentContext = contextKey or assignment.contextKey or "normal"
            local emptyOK = assignmentContext == "skyriding"
                or (not info)
                or (not sv.onlyEmptySlots)
                or ABO._isActionSlotEmpty(info.slot)
            rows[#rows + 1] = {
                storageKey = storageKey,
                buttonName = btnName,
                contextKey = contextKey or assignment.contextKey or "normal",
                contextLabel = ABO._getContextLabelForAssignment(storageKey, assignment),
                slot = assignment.slot or (info and info.slot),
                seqName = assignment.seqName,
                variantIdx = assignment.variantIdx,
                keybind = key,
                active = activeContext and info and emptyOK and sequenceAvailable and true or false,
                currentContext = activeContext and true or false,
            }
        end
    end
    table.sort(rows, function(a, b)
        local ac = tostring(a.contextLabel or "")
        local bc = tostring(b.contextLabel or "")
        if ac ~= bc then
            return ac < bc
        end
        return tostring(a.buttonName) < tostring(b.buttonName)
    end)
    return rows
end

function ABO:GetAssignmentValues()
    local values = { ["__none"] = "Select an override..." }
    for _, row in ipairs(self:GetAssignmentRows()) do
        local key = row.keybind and (" [" .. tostring(row.keybind) .. "]") or ""
        values[row.storageKey or row.buttonName] = tostring(row.buttonName) .. key .. " [" .. tostring(row.contextLabel or "Normal/Caster") .. "] -> " .. tostring(row.seqName)
    end
    return values
end

function ABO:GetSequenceValues()
    local values = { ["__none"] = "Select a sequence..." }
    for _, name in ipairs(ABO._getSequenceNames()) do
        values[name] = name
    end
    return values
end

function ABO:GetAssignmentSummary()
    local rows = self:GetAssignmentRows()
    if #rows == 0 then
        return "No actionbar overrides in the active profile."
    end
    local lines = {}
    for _, row in ipairs(rows) do
        local state = row.active and "active" or (row.currentContext and "inactive" or "other form/context")
        local key = row.keybind and (" [" .. tostring(row.keybind) .. "]") or ""
        lines[#lines + 1] = string.format("%s%s [%s] -> %s (%s)", tostring(row.buttonName), key, tostring(row.contextLabel or "Normal/Caster"), tostring(row.seqName), state)
    end
    return table.concat(lines, "\n")
end

function ABO:AssignSequenceToButtonName(btnName, seqName)
    if seqName == "__none" or not seqName then
        return
    end
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and overrides) then
        return
    end
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Overrides can only be edited out of combat.")
        return
    end

    if overrides[btnName] then
        local storageKey = btnName
        local _context, realButtonName = ABO._splitAssignmentStorageKey(storageKey)
        local oldAssignment = overrides[storageKey]
        local oldSeqName = type(oldAssignment) == "table" and oldAssignment.seqName or nil
        local btn = realButtonName and _G[realButtonName]
        local slot = (oldAssignment and oldAssignment.slot) or (btn and ABO._getButtonSlot(btn))
        if not ABO._resolveSequenceButton(seqName, oldAssignment and oldAssignment.variantIdx or nil) then
            ABO:PrintMessage("Actionbar Override assignment failed: sequence button is not available for " .. tostring(seqName) .. ".")
            return
        end
        if self.RecompileSequenceForMacrotextGuard then
            self:RecompileSequenceForMacrotextGuard(seqName)
        end
        local keybind = (btn and ABO._getPrimaryRawKeyForButton(btn)) or (oldAssignment and oldAssignment.keybind)
        overrides[storageKey] = {
            seqName = seqName,
            variantIdx = oldAssignment and oldAssignment.variantIdx or nil,
            buttonName = realButtonName,
            storageKey = storageKey,
            contextKey = oldAssignment and oldAssignment.contextKey or _context or "normal",
            contextLabel = oldAssignment and oldAssignment.contextLabel or ABO._getContextLabelForAssignment(storageKey, oldAssignment),
            slot = slot,
            keybind = keybind,
            assignedAt = time and time() or nil,
        }
        self:ScheduleRefresh("slot-reassigned", 0)
        if oldSeqName and oldSeqName ~= seqName then
            self:NotifyEMSKeybindChanged(oldSeqName, self:GetSequenceOverrideKey(oldSeqName))
        end
        self:NotifyEMSKeybindChanged(seqName, keybind)
        ABO:PrintMessage("Actionbar Override: " .. tostring(realButtonName) .. " [" .. tostring(overrides[storageKey].contextLabel) .. "] -> " .. tostring(seqName))
        return
    end

    local btn = btnName and _G[btnName]
    if not btn then
        ABO:PrintMessage("Actionbar Override assignment failed: button not found: " .. tostring(btnName))
        return
    end
    self:AssignSequenceToButton(btn, seqName, nil)
end

function ABO:SetPickerEnabled(enabled)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    sv.pickerOnRightClick = enabled and true or false
    if sv.pickerOnRightClick then
        self:RefreshButtonHooks()
    end
    ABO:PrintMessage("Actionbar Override right-click picker " .. (sv.pickerOnRightClick and "ON" or "OFF"))
end

ABO.PICKER_ROWS = ABO.PICKER_ROWS or 16

function ABO._setFrameBackdrop(frame)
    if not frame then
        return
    end
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
    end
end
