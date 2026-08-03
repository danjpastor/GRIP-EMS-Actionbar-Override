local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local D = GRIPEMS and GRIPEMS.Defaults or {}
local L = LibStub("AceLocale-3.0"):GetLocale("GRIP-EMS", true)
local ABO = NS.ActionBarOverrides

function ABO._detectActionBarProvider()
    if ABO._getActiveActionBarProviderLabel then
        return ABO._getActiveActionBarProviderLabel()
    end
    return "Blizzard"
end

function ABO._countTable(t)
    local n = 0
    if type(t) == "table" then
        for _ in pairs(t) do
            n = n + 1
        end
    end
    return n
end


-- Targeted Druid form-switch diagnostics. This is intentionally read-only: it
-- never rebuilds bindings or changes secure attributes. The goal is to compare
-- the form/context that ABO expects right now with the matrix that was last
-- prepared while out of combat.
ABO._formSwitchDebug = ABO._formSwitchDebug or {
    enabled = false,
    lines = {},
    maxLines = 500,
    sequence = 0,
}

local function ABOFormDebugNow()
    local now = (GetTimePreciseSec and GetTimePreciseSec()) or (GetTime and GetTime()) or 0
    return tonumber(now) or 0
end

local function ABOFormDebugBool(value)
    return value and "YES" or "NO"
end

local function ABOFormDebugTargetName(target)
    if not target then
        return "nil"
    end
    if type(target) == "string" then
        return target
    end
    if target.GetName then
        local ok, name = pcall(target.GetName, target)
        if ok and name and name ~= "" then
            return tostring(name)
        end
    end
    return tostring(target)
end

function ABO:_FormSwitchDebugEmit(text)
    local state = self._formSwitchDebug
    if not (state and state.enabled) then
        return
    end

    state.sequence = (state.sequence or 0) + 1
    local line = string.format("%04d %.3f | %s", state.sequence, ABOFormDebugNow(), tostring(text or ""))
    state.lines[#state.lines + 1] = line
    while #state.lines > (state.maxLines or 500) do
        table.remove(state.lines, 1)
    end

    local ems = NS.GRIPEMS or _G.GRIPEMS
    if ems and ems.Debug then
        pcall(ems.Debug, ems, "[ABO FormSwitch] %s", line)
    elseif NS and NS.Debug then
        NS:Debug("[ABO FormSwitch] " .. line)
    end
end

local function ABOFormDebugGetFormFacts()
    local activeIndex = 0
    local canonicalID = nil
    local contextKey, contextLabel, isForm, contextIndex, spellID, contextFormID = "normal", "Normal/Caster", false, 0, nil, nil

    if GetShapeshiftForm then
        local ok, value = pcall(GetShapeshiftForm)
        if ok then
            activeIndex = tonumber(value) or 0
        end
    end
    if GetShapeshiftFormID then
        local ok, value = pcall(GetShapeshiftFormID)
        if ok then
            canonicalID = tonumber(value)
        end
    end
    if ABO._getActiveFormContext then
        local ok, a, b, c, d, e, f = pcall(ABO._getActiveFormContext)
        if ok then
            contextKey = a or contextKey
            contextLabel = b or contextLabel
            isForm = c and true or false
            contextIndex = tonumber(d) or 0
            spellID = tonumber(e)
            contextFormID = tonumber(f)
        end
    end

    return {
        activeIndex = activeIndex,
        canonicalID = canonicalID,
        contextKey = contextKey,
        contextLabel = contextLabel,
        isForm = isForm,
        contextIndex = contextIndex,
        spellID = spellID,
        contextFormID = contextFormID,
    }
end

local function ABOFormDebugMatrixByKey(list)
    local byKey = {}
    for _, entry in ipairs(type(list) == "table" and list or {}) do
        if entry and entry.key then
            byKey[tostring(entry.key)] = entry
        end
    end
    return byKey
end

function ABO:CaptureFormSwitchDebugSnapshot(reason)
    local state = self._formSwitchDebug
    if not (state and state.enabled) then
        return
    end

    local facts = ABOFormDebugGetFormFacts()
    local driver = self.driver or self:EnsureDriver()
    local passDriver = self.skyridePassDriver or self:EnsureSkyridePassDriver()
    local formCombatDriver = self.formCombatDriver or (self.EnsureFormCombatDriver and self:EnsureFormCombatDriver())
    local bonusOffset = nil
    if C_ActionBar and C_ActionBar.GetBonusBarOffset then
        local ok, value = pcall(C_ActionBar.GetBonusBarOffset)
        if ok then
            bonusOffset = value
        end
    end
    local page = nil
    if GetActionBarPage then
        local ok, value = pcall(GetActionBarPage)
        if ok then
            page = value
        end
    end

    self:_FormSwitchDebugEmit(string.format(
        "SNAPSHOT %s | combat=%s pendingRefresh=%s suspended=%s hardSuspended=%s page=%s bonusOffset=%s",
        tostring(reason or "manual"),
        ABOFormDebugBool(InCombatLockdown and InCombatLockdown()),
        ABOFormDebugBool(self.pendingRefresh),
        ABOFormDebugBool(self:IsActionBarSuspended()),
        ABOFormDebugBool(self:IsHardActionBarSuspended()),
        tostring(page),
        tostring(bonusOffset)
    ))
    self:_FormSwitchDebugEmit(string.format(
        "FORM apiIndex=%s apiFormID=%s | context=%s label=%s contextIndex=%s spellID=%s contextFormID=%s",
        tostring(facts.activeIndex),
        tostring(facts.canonicalID),
        tostring(facts.contextKey),
        tostring(facts.contextLabel),
        tostring(facts.contextIndex),
        tostring(facts.spellID),
        tostring(facts.contextFormID)
    ))

    local formParts = {}
    if GetNumShapeshiftForms and GetShapeshiftFormInfo then
        local okCount, count = pcall(GetNumShapeshiftForms)
        count = okCount and (tonumber(count) or 0) or 0
        for i = 1, count do
            local ok, icon, active, castable, sid = pcall(GetShapeshiftFormInfo, i)
            if ok then
                local name = nil
                if sid and C_Spell and C_Spell.GetSpellName then
                    local okName, value = pcall(C_Spell.GetSpellName, sid)
                    if okName then
                        name = value
                    end
                end
                formParts[#formParts + 1] = string.format(
                    "%d:%s%s spell=%s castable=%s",
                    i,
                    tostring(name or "?"),
                    active and "*" or "",
                    tostring(sid),
                    ABOFormDebugBool(castable)
                )
            end
        end
    end
    if #formParts > 0 then
        self:_FormSwitchDebugEmit("FORMLIST " .. table.concat(formParts, " | "))
    end

    local formCombatState = formCombatDriver and formCombatDriver.GetAttribute
        and formCombatDriver:GetAttribute("aboCurrentCombatFormState") or nil
    local formCombatCount = formCombatDriver and formCombatDriver.GetAttribute and formCombatState
        and formCombatDriver:GetAttribute("formbindcount_" .. tostring(formCombatState)) or nil
    local formCombatGate = formCombatDriver and formCombatDriver.GetAttribute
        and formCombatDriver:GetAttribute("aboCombatState") or nil
    local formCombatForm = formCombatDriver and formCombatDriver.GetAttribute
        and formCombatDriver:GetAttribute("aboFormState") or nil
    local formCombatBlock = formCombatDriver and formCombatDriver.GetAttribute
        and formCombatDriver:GetAttribute("aboFormBlockState") or nil
    self:_FormSwitchDebugEmit(string.format(
        "DRIVER state=%s bindcount=%s | formCombat=%s count=%s gate=%s form=%s block=%s | skybar=%s mounted=%s skyform=%s passcount=%s",
        tostring(driver and driver.GetAttribute and driver:GetAttribute("aboCurrentState") or nil),
        tostring(driver and driver.GetAttribute and driver:GetAttribute("bindcount") or nil),
        tostring(formCombatState),
        tostring(formCombatCount),
        tostring(formCombatGate),
        tostring(formCombatForm),
        tostring(formCombatBlock),
        tostring(passDriver and passDriver.GetAttribute and passDriver:GetAttribute("aboskybarstate") or nil),
        tostring(passDriver and passDriver.GetAttribute and passDriver:GetAttribute("abomountedstate") or nil),
        tostring(passDriver and passDriver.GetAttribute and passDriver:GetAttribute("aboformstate") or nil),
        tostring(passDriver and passDriver.GetAttribute and passDriver:GetAttribute("passcount") or nil)
    ))

    local expected, expectedStats = {}, {}
    local okExpected, built, stats = pcall(self.BuildMatrix, self)
    if okExpected and type(built) == "table" then
        expected = built
        expectedStats = type(stats) == "table" and stats or {}
    else
        self:_FormSwitchDebugEmit("EXPECTED build failed: " .. tostring(built))
    end

    local prepared = type(self._lastMatrix) == "table" and self._lastMatrix or {}
    self:_FormSwitchDebugEmit(string.format(
        "MATRIX expected=%d prepared=%d expectedSlots=%s expectedAssigned=%s",
        #expected,
        #prepared,
        tostring(expectedStats.slots),
        tostring(expectedStats.assigned)
    ))

    local expectedByKey = ABOFormDebugMatrixByKey(expected)
    local preparedByKey = ABOFormDebugMatrixByKey(prepared)
    local keys, seen = {}, {}
    for key in pairs(expectedByKey) do
        seen[key] = true
        keys[#keys + 1] = key
    end
    for key in pairs(preparedByKey) do
        if not seen[key] then
            keys[#keys + 1] = key
        end
    end
    table.sort(keys)

    if #keys == 0 then
        self:_FormSwitchDebugEmit("ROUTES none")
    else
        for _, key in ipairs(keys) do
            local want = expectedByKey[key]
            local have = preparedByKey[key]
            local wantSeq = want and want.seqName or "nil"
            local haveSeq = have and have.seqName or "nil"
            local wantTarget = ABOFormDebugTargetName(want and want.target)
            local haveTarget = ABOFormDebugTargetName(have and have.target)
            local mismatch = (wantSeq ~= haveSeq or wantTarget ~= haveTarget) and " MISMATCH" or ""
            self:_FormSwitchDebugEmit(string.format(
                "ROUTE key=%s expected=%s target=%s slot=%s | prepared=%s target=%s slot=%s%s",
                tostring(key),
                tostring(wantSeq),
                tostring(wantTarget),
                tostring(want and want.slot or nil),
                tostring(haveSeq),
                tostring(haveTarget),
                tostring(have and have.slot or nil),
                mismatch
            ))
        end
    end

    local combatMatrices = type(self._lastFormCombatMatrices) == "table" and self._lastFormCombatMatrices or {}
    local activeCombatMatrix = formCombatState and combatMatrices[formCombatState] or nil
    if type(activeCombatMatrix) == "table" then
        local parts = {}
        for _, entry in ipairs(activeCombatMatrix) do
            if entry.mode == "click" then
                parts[#parts + 1] = tostring(entry.key) .. "->" .. tostring(entry.seqName or ABOFormDebugTargetName(entry.target))
            else
                parts[#parts + 1] = tostring(entry.key) .. "->native"
            end
        end
        self:_FormSwitchDebugEmit("COMBATROUTES state=" .. tostring(formCombatState) .. " " .. (#parts > 0 and table.concat(parts, " | ") or "none"))
    end

    local sv = ABO._ensureSV()
    local overrides = sv and ABO._getSlotOverrides(sv, true) or {}
    local activeRows = 0
    for storageKey, assignment in pairs(type(overrides) == "table" and overrides or {}) do
        local active, btnName, contextKey = ABO._storageKeyMatchesActiveContext(storageKey)
        if active and type(assignment) == "table" and assignment.seqName then
            activeRows = activeRows + 1
            self:_FormSwitchDebugEmit(string.format(
                "ASSIGN active button=%s context=%s seq=%s variant=%s",
                tostring(btnName),
                tostring(contextKey or "normal"),
                tostring(assignment.seqName),
                tostring(assignment.variantIdx)
            ))
        end
    end
    if activeRows == 0 then
        self:_FormSwitchDebugEmit("ASSIGN active none")
    end
end

function ABO:SetFormSwitchDebugEnabled(enabled)
    local state = self._formSwitchDebug
    state.enabled = enabled and true or false
    if state.enabled then
        state.lines = {}
        state.sequence = 0
        ABO:PrintMessage("Form-switch debug enabled. Reproduce the in-combat form switch, then run /gems abo switchdebug dump.")
        self:CaptureFormSwitchDebugSnapshot("debug-enabled")
    else
        ABO:PrintMessage("Form-switch debug disabled.")
    end
end

function ABO:GetFormSwitchDebugText()
    local state = self._formSwitchDebug
    if not state or #state.lines == 0 then
        return ""
    end

    local header = {
        "GRIP-EMS ActionBarOverrides Form Switch Debug",
        "Version: " .. tostring(NS and NS.version or "dev"),
        "Lines: " .. tostring(#state.lines),
        "",
    }
    for _, line in ipairs(state.lines) do
        header[#header + 1] = tostring(line)
    end
    return table.concat(header, "\n")
end

function ABO:EnsureFormSwitchDebugCopyWindow()
    if self._formSwitchDebugCopyWindow then
        return self._formSwitchDebugCopyWindow
    end

    local frame = CreateFrame("Frame", "GRIPEMS_ABOFormSwitchDebugCopyWindow", UIParent, "BackdropTemplate")
    frame:SetSize(780, 540)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0.04, 0.04, 0.04, 0.98)
    frame:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
    frame:Hide()

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -16)
    title:SetText("ABO Form Switch Debug Log")
    frame.title = title

    local help = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    help:SetText("The log is selected automatically. Press Ctrl+C to copy it.")
    help:SetTextColor(0.8, 0.8, 0.8, 1)
    frame.help = help

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 18, -66)
    scroll:SetPoint("BOTTOMRIGHT", -38, 54)
    frame.scroll = scroll

    local editBox = CreateFrame("EditBox", nil, scroll)
    editBox:SetMultiLine(true)
    editBox:SetAutoFocus(false)
    editBox:SetFontObject(ChatFontNormal)
    editBox:SetTextInsets(6, 6, 6, 6)
    editBox:SetWidth(710)
    editBox:SetHeight(420)
    editBox:SetJustifyH("LEFT")
    editBox:SetJustifyV("TOP")
    editBox:SetScript("OnEscapePressed", function()
        frame:Hide()
    end)
    editBox:SetScript("OnTextChanged", function(self)
        local textHeight = 0
        if self.GetStringHeight then
            textHeight = tonumber(self:GetStringHeight()) or 0
        end
        self:SetHeight(math.max(scroll:GetHeight(), textHeight + 24))
        if scroll.UpdateScrollChildRect then
            scroll:UpdateScrollChildRect()
        end
    end)
    scroll:SetScrollChild(editBox)
    frame.editBox = editBox

    local selectAll = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    selectAll:SetSize(110, 24)
    selectAll:SetPoint("BOTTOMLEFT", 18, 16)
    selectAll:SetText("Select All")
    selectAll:SetScript("OnClick", function()
        editBox:SetFocus()
        editBox:HighlightText()
    end)
    frame.selectAll = selectAll

    local clear = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    clear:SetSize(90, 24)
    clear:SetPoint("LEFT", selectAll, "RIGHT", 8, 0)
    clear:SetText("Clear")
    clear:SetScript("OnClick", function()
        ABO:ClearFormSwitchDebug()
        editBox:SetText("")
        frame:Hide()
    end)
    frame.clear = clear

    local close = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    close:SetSize(90, 24)
    close:SetPoint("BOTTOMRIGHT", -18, 16)
    close:SetText("Close")
    close:SetScript("OnClick", function()
        frame:Hide()
    end)
    frame.close = close

    if UISpecialFrames then
        local alreadyListed = false
        for _, name in ipairs(UISpecialFrames) do
            if name == "GRIPEMS_ABOFormSwitchDebugCopyWindow" then
                alreadyListed = true
                break
            end
        end
        if not alreadyListed then
            table.insert(UISpecialFrames, "GRIPEMS_ABOFormSwitchDebugCopyWindow")
        end
    end

    self._formSwitchDebugCopyWindow = frame
    return frame
end

function ABO:ShowFormSwitchDebugCopyWindow()
    local text = self:GetFormSwitchDebugText()
    if text == "" then
        ABO:PrintMessage("No form-switch debug lines captured.")
        return
    end

    local frame = self:EnsureFormSwitchDebugCopyWindow()
    frame.editBox:SetText(text)
    frame:Show()
    frame:Raise()
    frame.editBox:SetFocus()
    frame.editBox:SetCursorPosition(0)
    frame.editBox:HighlightText()
end

function ABO:DumpFormSwitchDebug()
    local state = self._formSwitchDebug
    if not state or #state.lines == 0 then
        ABO:PrintMessage("No form-switch debug lines captured.")
        return
    end

    self:ShowFormSwitchDebugCopyWindow()
    ABO:PrintMessage("Form-switch debug log opened in a copyable window (" .. tostring(#state.lines) .. " line(s)). Press Ctrl+C to copy.")
end

function ABO:ClearFormSwitchDebug()
    local state = self._formSwitchDebug
    state.lines = {}
    state.sequence = 0
    ABO:PrintMessage("Form-switch debug log cleared.")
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
    for _, info in ipairs(activeButtons) do
        ABO._clearButtonOverrideVisual(info.frame)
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
    for _, info in ipairs(self:GetActionButtons()) do
        ABO._clearButtonOverrideVisual(info.frame)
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
    ABO:PrintMessage("  Direct assignments require empty slots: " .. (sv.onlyEmptySlots and "YES" or "NO"))
    ABO:PrintMessage("  Profile mode: " .. tostring(sv.profileMode or "global") .. " (" .. self:GetActiveProfileLabel() .. ")")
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
    elseif sub == "switchdebug" or sub == "formdebug" or sub == "formswitchdebug" then
        if restLower == "on" or restLower == "enable" then
            self:SetFormSwitchDebugEnabled(true)
        elseif restLower == "off" or restLower == "disable" then
            self:SetFormSwitchDebugEnabled(false)
        elseif restLower == "dump" or restLower == "log" then
            self:DumpFormSwitchDebug()
        elseif restLower == "clear" then
            self:ClearFormSwitchDebug()
        elseif restLower == "snapshot" or restLower == "snap" then
            self:CaptureFormSwitchDebugSnapshot("manual-snapshot")
            ABO:PrintMessage("Form-switch debug snapshot captured.")
        else
            ABO:PrintMessage("Usage: /gems abo switchdebug on|off|dump|clear|snapshot")
        end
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
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    frame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    frame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    frame:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN")
    frame:RegisterEvent("SPELL_UPDATE_USABLE")
    frame:RegisterEvent("SPELL_UPDATE_CHARGES")
    if frame.RegisterUnitEvent then
        frame:RegisterUnitEvent("LOSS_OF_CONTROL_ADDED", "player")
        frame:RegisterUnitEvent("LOSS_OF_CONTROL_UPDATE", "player")
    else
        frame:RegisterEvent("LOSS_OF_CONTROL_ADDED")
        frame:RegisterEvent("LOSS_OF_CONTROL_UPDATE")
    end
    frame:RegisterEvent("PLAYER_TARGET_CHANGED")
    frame:RegisterEvent("UNIT_POWER_UPDATE")
    frame:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
    frame:RegisterEvent("UPDATE_BINDINGS")
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    frame:RegisterEvent("TRAIT_CONFIG_UPDATED")
    frame:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
    frame:RegisterEvent("UPDATE_VEHICLE_ACTIONBAR")
    frame:RegisterEvent("UPDATE_OVERRIDE_ACTIONBAR")
    frame:RegisterEvent("ACTIONBAR_UPDATE_STATE")
    frame:RegisterEvent("UPDATE_SHAPESHIFT_USABLE")
    frame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    frame:RegisterEvent("UPDATE_EXTRA_ACTIONBAR")
    frame:RegisterEvent("UPDATE_POSSESS_BAR")
    frame:RegisterEvent("PET_BATTLE_OPENING_DONE")
    frame:RegisterEvent("PET_BATTLE_CLOSE")

    local profileContextEvents = {
        PLAYER_SPECIALIZATION_CHANGED = true,
        ACTIVE_TALENT_GROUP_CHANGED = true,
        TRAIT_CONFIG_UPDATED = true,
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

        local formDebug = ABO._formSwitchDebug
        if formDebug and formDebug.enabled then
            local debugEvents = {
                PLAYER_REGEN_DISABLED = true,
                PLAYER_REGEN_ENABLED = true,
                UPDATE_SHAPESHIFT_FORM = true,
                UPDATE_BONUS_ACTIONBAR = true,
                ACTIONBAR_PAGE_CHANGED = true,
                ACTIONBAR_SLOT_CHANGED = true,
                UPDATE_BINDINGS = true,
            }
            if debugEvents[event] then
                local debugNow = ABOFormDebugNow()
                local shouldCapture = true
                if event == "UPDATE_SHAPESHIFT_FORM" then
                    ABO._formSwitchDebugLastFormEventAt = debugNow
                elseif event == "ACTIONBAR_SLOT_CHANGED" then
                    local lastFormAt = tonumber(ABO._formSwitchDebugLastFormEventAt) or 0
                    local lastSlotAt = tonumber(ABO._formSwitchDebugLastSlotSnapshotAt) or 0
                    shouldCapture = lastFormAt > 0 and (debugNow - lastFormAt) <= 1.0 and (debugNow - lastSlotAt) >= 0.05
                    if shouldCapture then
                        ABO._formSwitchDebugLastSlotSnapshotAt = debugNow
                    end
                end
                if shouldCapture then
                    ABO:CaptureFormSwitchDebugSnapshot(event .. "-immediate")
                end
                if event == "UPDATE_SHAPESHIFT_FORM" and C_Timer and C_Timer.After then
                    local debugToken = (ABO._formSwitchDebugToken or 0) + 1
                    ABO._formSwitchDebugToken = debugToken
                    C_Timer.After(0.05, function()
                        if ABO and ABO._formSwitchDebugToken == debugToken then
                            ABO:CaptureFormSwitchDebugSnapshot(event .. "-50ms")
                        end
                    end)
                    C_Timer.After(0.15, function()
                        if ABO and ABO._formSwitchDebugToken == debugToken then
                            ABO:CaptureFormSwitchDebugSnapshot(event .. "-150ms")
                        end
                    end)
                    C_Timer.After(0.35, function()
                        if ABO and ABO._formSwitchDebugToken == debugToken then
                            ABO:CaptureFormSwitchDebugSnapshot(event .. "-350ms")
                        end
                    end)
                end
            end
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
