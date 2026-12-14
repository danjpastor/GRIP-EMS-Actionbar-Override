local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local ABO = NS.ActionBarOverrides

local function EMS()
    GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
    return GRIPEMS
end

local function UIRef()
    local ems = EMS()
    return ems and ems.UI or nil
end

local function Colors()
    local UI = UIRef()
    return UI and UI.Colors or nil
end

local GAMEPAD_DISPLAY_NAMES = {
    PAD1 = "A / Cross",
    PAD2 = "B / Circle",
    PAD3 = "X / Square",
    PAD4 = "Y / Triangle",
    PAD5 = "LB Extra",
    PAD6 = "RB Extra",
    PADDUP = "D-Pad Up",
    PADDDOWN = "D-Pad Down",
    PADDLEFT = "D-Pad Left",
    PADDRIGHT = "D-Pad Right",
    PADLSHOULDER = "Left Bumper",
    PADRSHOULDER = "Right Bumper",
    PADLTRIGGER = "Left Trigger",
    PADRTRIGGER = "Right Trigger",
    PADLSTICK = "Left Stick Click",
    PADRSTICK = "Right Stick Click",
    PADLSTICKUP = "Left Stick Up",
    PADLSTICKDOWN = "Left Stick Down",
    PADLSTICKLEFT = "Left Stick Left",
    PADLSTICKRIGHT = "Left Stick Right",
    PADRSTICKUP = "Right Stick Up",
    PADRSTICKDOWN = "Right Stick Down",
    PADRSTICKLEFT = "Left Stick Left",
    PADRSTICKRIGHT = "Right Stick Right",
    PADPADDLE1 = "Paddle 1",
    PADPADDLE2 = "Paddle 2",
    PADPADDLE3 = "Paddle 3",
    PADPADDLE4 = "Paddle 4",
    PADFORWARD = "Start / Options",
    PADBACK = "Back / Share",
    PADSYSTEM = "System",
    PADSOCIAL = "Social / Share",
}

local MOUSE_DISPLAY_NAMES = {
    BUTTON1 = "Mouse Left",
    BUTTON2 = "Mouse Right",
    BUTTON3 = "Mouse Middle",
    BUTTON4 = "Mouse 4",
    BUTTON5 = "Mouse 5",
    MOUSEWHEELUP = "Wheel Up",
    MOUSEWHEELDOWN = "Wheel Down",
}

local function IsFormContextKey(contextKey)
    return tostring(contextKey or ""):match("^form:") ~= nil
end

local function CollapseFormKeybindsForFreshLoad()
    if ABO._formKeybindsDefaultCollapsedApplied then
        return
    end
    ABO._formKeybindsDefaultCollapsedApplied = true
    if not (ABO and ABO._ensureSV) then
        return
    end
    local ok, sv = pcall(ABO._ensureSV)
    if ok and type(sv) == "table" then
        sv.formKeybindsExpanded = false
    end
end

-- Reset this during addon load, before the GRIP-EMS Keybind tab is first shown.
-- Closing it later during control creation caused one-frame layout popping after
-- /reload when the saved state was expanded.
CollapseFormKeybindsForFreshLoad()

local function ForceFormKeybindsCollapsed(reason)
    if ABO and ABO._ensureSV then
        local ok, sv = pcall(ABO._ensureSV)
        if ok and type(sv) == "table" then
            sv.formKeybindsExpanded = false
        end
    end

    local ems = EMS()
    local KT = ems and ems.KeybindTab
    local section = KT and KT.aboFormSection
    if section then
        if section.content then
            section.content:Hide()
        end
        if section.collapseIndicator then
            section.collapseIndicator:SetText("[+]")
        end
        section:SetHeight(20)
    end
end

local function IsNormalContextKey(contextKey)
    contextKey = tostring(contextKey or "normal")
    return contextKey == "" or contextKey == "normal"
end

local FORM_ID_DISPLAY_NAMES = {
    [1] = "Cat Form",
    [2] = "Tree of Life",
    [3] = "Travel Form",
    [4] = "Aquatic Form",
    [5] = "Bear Form",
    [16] = "Ghost Wolf",
    [27] = "Swift Flight Form",
    [29] = "Flight Form",
    [31] = "Moonkin Form",
    [36] = "Treant Form",
}

local function DecodeContextComponent(value)
    value = tostring(value or "")
    value = value:gsub("_", " ")
    value = value:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16) or 32)
    end)
    return value
end

local function IsBadContextLabel(label)
    if label == nil then
        return true
    end
    if type(label) == "boolean" then
        return true
    end
    local text = tostring(label)
    return text == "" or text == "true" or text == "false" or text == "tru" or text == "fal"
end

local function GetSpellDisplayName(spellID)
    spellID = tonumber(spellID)
    if not spellID then
        return nil
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" and info.name and info.name ~= "" then
            return tostring(info.name)
        end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok and name and name ~= "" then
            return tostring(name)
        end
    end
    return nil
end

local function GetContextLabelFromKey(contextKey)
    contextKey = tostring(contextKey or "")
    if IsNormalContextKey(contextKey) then
        return nil
    end

    local spellID = contextKey:match("^form:spell:(%d+)$")
    local spellName = GetSpellDisplayName(spellID)
    if spellName then
        return spellName
    end

    local formID = tonumber(contextKey:match("^form:id:(%d+)$"))
    if formID then
        return FORM_ID_DISPLAY_NAMES[formID] or ("Form " .. tostring(formID))
    end

    local name = contextKey:match("^form:name:(.+)$")
    if name and name ~= "" and name ~= "true" and name ~= "false" then
        return DecodeContextComponent(name)
    end

    local index = contextKey:match("^form:index:(%d+)$")
    if index then
        return "Form " .. tostring(index)
    end

    return nil
end

local function PlayerHasNativeFormContexts()
    -- Form Keybinds is intentionally Druid-only for now.  Other classes may have
    -- stance/shapeshift APIs, but ABO should not expose or manage those contexts
    -- until they are tested class-by-class.
    if ABO and ABO.IsDruidFormSupportEnabled then
        return ABO:IsDruidFormSupportEnabled() and true or false
    end
    if UnitClass then
        local ok, _name, class = pcall(UnitClass, "player")
        return ok and class == "DRUID"
    end
    return false
end

local function IsFormKeybindContext(rowOrContextKey)
    if not PlayerHasNativeFormContexts() then
        return false
    end
    local contextKey = type(rowOrContextKey) == "table" and rowOrContextKey.contextKey or rowOrContextKey
    if IsFormContextKey(contextKey) then
        return true
    end
    -- Druid caster/no-form is effectively the Human form bar from the user's
    -- perspective.  SavedVariables correctly store it as the normal context so
    -- it does not bleed into Cat/Bear/Moonkin, but the management dropdown
    -- should still show it with the other form contexts.
    return IsNormalContextKey(contextKey)
end

local function GetFormKeybindContextLabel(row)
    if type(row) == "table" then
        if IsNormalContextKey(row.contextKey) and PlayerHasNativeFormContexts() then
            if UnitClass then
                local ok, _name, class = pcall(UnitClass, "player")
                if ok and class == "DRUID" then
                    return "Human"
                end
            end
            return "Normal/Caster"
        end

        local fromKey = GetContextLabelFromKey(row.contextKey)
        if fromKey then
            return fromKey
        end

        if not IsBadContextLabel(row.contextLabel) then
            return tostring(row.contextLabel)
        end

        return "Form"
    end

    local fromKey = GetContextLabelFromKey(row)
    return fromKey or "Form"
end

local function IsFormKeybindStorageContext(contextKey, assignment)
    if not PlayerHasNativeFormContexts() then
        return false
    end
    if IsFormContextKey(contextKey) then
        return true
    end
    if type(assignment) == "table" and IsFormContextKey(assignment.contextKey) then
        return true
    end
    return IsNormalContextKey(contextKey) or (type(assignment) == "table" and IsNormalContextKey(assignment.contextKey))
end

local function CreateButton(parent, text, width, height)
    local UI = UIRef()
    if UI and UI.CreateButton then
        return UI:CreateButton(parent, text, width, height)
    end
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width or 90, height or 22)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.label:SetPoint("CENTER")
    button.label:SetText(text or "Button")
    return button
end

local function SetFont(fontString, size)
    local UI = UIRef()
    if UI and UI.SetFont then
        UI:SetFont(fontString, size or 10)
    end
end

local function SetButtonText(button, text)
    if not button then
        return
    end
    if button.label and button.label.SetText then
        button.label:SetText(text or "")
    elseif button.SetText then
        button:SetText(text or "")
    end
end

function ABO:FormatKeyDisplay(keyStr)
    if not keyStr then
        return nil
    end
    keyStr = tostring(keyStr)
    local parts = { strsplit("-", keyStr) }
    local baseKey = parts[#parts]
    local friendly = GAMEPAD_DISPLAY_NAMES[baseKey] or MOUSE_DISPLAY_NAMES[baseKey]
    if not friendly and baseKey and baseKey:match("^BUTTON(%d+)$") then
        local n = tonumber(baseKey:match("^BUTTON(%d+)$"))
        if n and n >= 6 and n <= 31 then
            friendly = "Mouse " .. n
        end
    end
    if friendly then
        return keyStr .. " (" .. friendly .. ")"
    end
    return keyStr
end

function ABO:GetSequenceOverrideRows(seqName, formOnly)
    local rows = {}
    if type(seqName) ~= "string" or seqName == "" then
        return rows
    end
    for _, row in ipairs(self:GetAssignmentRows()) do
        if row.seqName == seqName then
            local isForm = IsFormKeybindContext(row)
            if not formOnly or isForm then
                rows[#rows + 1] = row
            end
        end
    end
    table.sort(rows, function(a, b)
        local af = tostring(a.contextKey or "") ~= "normal"
        local bf = tostring(b.contextKey or "") ~= "normal"
        if af ~= bf then
            return af
        end
        local ac = tostring(a.contextLabel or "")
        local bc = tostring(b.contextLabel or "")
        if ac ~= bc then
            return ac < bc
        end
        return tostring(a.buttonName or "") < tostring(b.buttonName or "")
    end)
    return rows
end

function ABO:GetFormOverrideRows(seqName)
    local rows = {}
    for _, row in ipairs(self:GetAssignmentRows()) do
        if IsFormKeybindContext(row) then
            if not seqName or seqName == "" or row.seqName == seqName then
                rows[#rows + 1] = row
            end
        end
    end
    table.sort(rows, function(a, b)
        local an = IsNormalContextKey(a.contextKey) and 0 or 1
        local bn = IsNormalContextKey(b.contextKey) and 0 or 1
        if an ~= bn then
            return an < bn
        end
        local ac = GetFormKeybindContextLabel(a)
        local bc = GetFormKeybindContextLabel(b)
        if ac ~= bc then
            return ac < bc
        end
        local as = tostring(a.seqName or "")
        local bs = tostring(b.seqName or "")
        if as ~= bs then
            return as < bs
        end
        return tostring(a.buttonName or "") < tostring(b.buttonName or "")
    end)
    return rows
end

function ABO:GetSequenceOverrideSummary(seqName, maxItems)
    local rows = self:GetSequenceOverrideRows(seqName, false)
    local count = #rows
    if count == 0 then
        return "No actionbar override bindings for this sequence.", 0
    end

    maxItems = tonumber(maxItems) or 3
    local parts = {}
    for i = 1, math.min(count, maxItems) do
        local row = rows[i]
        local key = row.keybind and (" [" .. tostring(row.keybind) .. "]") or ""
        local label = IsFormKeybindContext(row) and GetFormKeybindContextLabel(row) or tostring(row.contextLabel or "Normal/Caster")
        parts[#parts + 1] = tostring(label) .. key
    end
    if count > maxItems then
        parts[#parts + 1] = "+" .. tostring(count - maxItems) .. " more"
    end
    return "ABO: " .. table.concat(parts, ", "), count
end

local function GetSpecIDForIndex(specIndex)
    specIndex = tonumber(specIndex)
    if not specIndex then
        return nil
    end
    if C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo then
        local ok, specID = pcall(C_SpecializationInfo.GetSpecializationInfo, specIndex)
        if ok and specID then
            return tonumber(specID)
        end
    end
    if GetSpecializationInfo then
        local ok, specID = pcall(GetSpecializationInfo, specIndex)
        if ok and specID then
            return tonumber(specID)
        end
    end
    return nil
end

local function GetSpecIndexForID(specID)
    specID = tonumber(specID)
    if not specID then
        return nil
    end
    local count = 0
    if GetNumSpecializations then
        local ok, n = pcall(GetNumSpecializations)
        if ok then
            count = tonumber(n) or 0
        end
    end
    for i = 1, count do
        if GetSpecIDForIndex(i) == specID then
            return i
        end
    end
    return nil
end

local function ExtractSpecIDFromProfileKey(profileKey)
    profileKey = tostring(profileKey or "global")
    local specID = profileKey:match("^spec:(%d+)$")
    if specID then
        return tonumber(specID)
    end
    specID = profileKey:match("^loadout:(%d+):%d+$")
    if specID then
        return tonumber(specID)
    end
    return nil
end

local function IsProfileKeyRelevantForMode(profileKey, mode)
    profileKey = tostring(profileKey or "global")
    mode = mode or "global"
    if mode == "spec" then
        return profileKey:match("^spec:%d+$") ~= nil
    end
    if mode == "loadout" then
        -- Loadout mode primarily uses loadout:<specID>:<loadoutID>.  Include
        -- spec:<specID> rows too because loadout mode falls back to a spec profile
        -- when Blizzard has not resolved a saved loadout yet.
        return profileKey:match("^loadout:%d+:%d+$") ~= nil or profileKey:match("^spec:%d+$") ~= nil
    end
    return profileKey == "global"
end

local function GetNativeSpecKeyForSequence(specIndex, seqName)
    if not (specIndex and seqName and _G.GRIP_EMS_CHAR and GRIP_EMS_CHAR.keybinds) then
        return nil
    end
    local specBinds = GRIP_EMS_CHAR.keybinds[specIndex]
    if type(specBinds) ~= "table" then
        return nil
    end
    for key, boundSeq in pairs(specBinds) do
        if key ~= "_byLoadout" and boundSeq == seqName then
            return key
        end
    end
    return nil
end

local function GetDisplayTextForOverrideRow(row, includePrefix, includeFormLabel)
    if type(row) ~= "table" then
        return nil
    end
    local key = row.keybind and ABO:FormatKeyDisplay(row.keybind) or nil
    local text = key or tostring(row.buttonName or "Action Button")
    local formLabel = nil
    if includeFormLabel ~= false and IsFormKeybindContext(row) then
        formLabel = GetFormKeybindContextLabel(row)
    end
    if formLabel and formLabel ~= "" then
        text = text .. " (" .. tostring(formLabel) .. ")"
    end
    if includePrefix then
        text = "ABO: " .. text
    end
    return text
end

function ABO:GetModeProfileOverrideRows(seqName)
    local rows = {}
    if type(seqName) ~= "string" or seqName == "" then
        return rows
    end

    local sv = ABO._ensureSV()
    if not sv then
        return rows
    end

    local mode = sv.profileMode or "global"

    local function addFromOverrides(profileKey, overrides)
        if type(overrides) ~= "table" then
            return
        end
        local profileSpecID = ExtractSpecIDFromProfileKey(profileKey)
        for storageKey, assignment in pairs(overrides) do
            if type(assignment) == "table" and assignment.seqName == seqName then
                local contextKey, btnName = ABO._splitAssignmentStorageKey(storageKey)
                btnName = assignment.buttonName or btnName or storageKey
                local key = assignment.keybind
                if not key and btnName and _G[btnName] then
                    key = ABO._getPrimaryRawKeyForButton(_G[btnName])
                end
                rows[#rows + 1] = {
                    storageKey = storageKey,
                    buttonName = btnName,
                    contextKey = contextKey or assignment.contextKey or "normal",
                    contextLabel = ABO._getContextLabelForAssignment(storageKey, assignment),
                    seqName = assignment.seqName,
                    variantIdx = assignment.variantIdx,
                    keybind = key,
                    profileKey = profileKey or "global",
                    profileSpecID = profileSpecID,
                    profileSpecIndex = profileSpecID and GetSpecIndexForID(profileSpecID) or nil,
                }
            end
        end
    end

    if mode == "global" then
        addFromOverrides("global", sv.slotOverrides)
    elseif type(sv.profiles) == "table" then
        for profileKey, profileData in pairs(sv.profiles) do
            if IsProfileKeyRelevantForMode(profileKey, mode) and type(profileData) == "table" then
                addFromOverrides(profileKey, profileData.slotOverrides)
            end
        end
    end

    table.sort(rows, function(a, b)
        local as = tonumber(a.profileSpecIndex or 0) or 0
        local bs = tonumber(b.profileSpecIndex or 0) or 0
        if as ~= bs then
            return as < bs
        end
        local ac = GetFormKeybindContextLabel(a)
        local bc = GetFormKeybindContextLabel(b)
        if ac ~= bc then
            return ac < bc
        end
        return tostring(a.buttonName or "") < tostring(b.buttonName or "")
    end)
    return rows
end

function ABO:GetSpecOverviewOverrideSummaries(seqName)
    local summaries = {}
    if type(seqName) ~= "string" or seqName == "" then
        return summaries
    end

    local numSpecs = 0
    if GetNumSpecializations then
        local ok, n = pcall(GetNumSpecializations)
        if ok then
            numSpecs = tonumber(n) or 0
        end
    end
    if numSpecs <= 0 then
        return summaries
    end

    local bySpec = {}
    for _, row in ipairs(self:GetModeProfileOverrideRows(seqName)) do
        if row.profileSpecIndex then
            bySpec[row.profileSpecIndex] = bySpec[row.profileSpecIndex] or {}
            bySpec[row.profileSpecIndex][#bySpec[row.profileSpecIndex] + 1] = row
        else
            -- Global-profile ABO bindings apply to every spec, so mirror them into
            -- every Keybinds-by-Spec row instead of assigning them to an arbitrary
            -- current spec.
            for i = 1, numSpecs do
                bySpec[i] = bySpec[i] or {}
                bySpec[i][#bySpec[i] + 1] = row
            end
        end
    end

    for specIndex, rowsForSpec in pairs(bySpec) do
        table.sort(rowsForSpec, function(a, b)
            local af = IsFormKeybindContext(a) and 1 or 0
            local bf = IsFormKeybindContext(b) and 1 or 0
            if af ~= bf then
                return af > bf
            end
            local ac = GetFormKeybindContextLabel(a)
            local bc = GetFormKeybindContextLabel(b)
            if ac ~= bc then
                return ac < bc
            end
            return tostring(a.buttonName or "") < tostring(b.buttonName or "")
        end)
        local first = rowsForSpec[1]
        -- Keybinds by Spec should stay visually native: show only the key/button
        -- value for ABO-created bindings.  Form names belong in the main Current
        -- Keybind display, not in each spec overview row.
        local text = GetDisplayTextForOverrideRow(first, false, false)
        summaries[specIndex] = {
            text = text,
            count = #rowsForSpec,
            rows = rowsForSpec,
        }
    end

    return summaries
end

function ABO:GetActiveOverrideKeyDisplay(seqName)
    if type(seqName) ~= "string" or seqName == "" then
        return nil
    end
    local rows = self:GetSequenceOverrideRows(seqName, false)
    for _, row in ipairs(rows) do
        if row.currentContext and row.keybind then
            return GetDisplayTextForOverrideRow(row, false)
        end
    end
    return nil
end

function ABO:PatchKeybindClearButton()
    if not self.pluginEnabled then
        return false
    end
    local ems = EMS()
    local KT = ems and ems.KeybindTab
    local KM = ems and ems.KeybindManager
    local seqName = KT and KT.currentSeqName
    if not (KT and KT.clearBtn and KM and seqName and seqName ~= "" and self._origGetKeybind) then
        return false
    end

    local ok, nativeKey = pcall(self._origGetKeybind, KM, seqName)
    if not ok or nativeKey or not self:GetSequenceOverrideKey(seqName) or self:IsRestricted() then
        return false
    end

    -- GRIP-EMS 2.4.22's multi-key list correctly disables Clear when its native
    -- key array is empty. Re-enable the existing Clear button only for an ABO
    -- assignment; its unchanged callback reaches our KeybindManager bridge.
    local C = Colors()
    KT.clearBtn:Enable()
    if KT.clearBtn.label and C and C.textPrimary and C.textPrimary.GetRGBA then
        KT.clearBtn.label:SetTextColor(C.textPrimary:GetRGBA())
    end
    if KT.clearBtn.SetBackdropColor and C and C.bgButton and C.bgButton.GetRGBA then
        KT.clearBtn:SetBackdropColor(C.bgButton:GetRGBA())
    end
    return true
end

function ABO:PatchKeybindCurrentDisplay()
    if not self.pluginEnabled then
        return
    end
    local ems = EMS()
    local KT = ems and ems.KeybindTab
    local KM = ems and ems.KeybindManager
    if not (KT and KT.kbDisplay and KT.currentSeqName) then
        return
    end

    -- Only decorate the main display when the displayed key came from ABO.  Real
    -- GRIP-EMS keybinds should keep their native text.
    local realKey = nil
    if self._origGetKeybind and KM then
        local ok, key = pcall(self._origGetKeybind, KM, KT.currentSeqName)
        if ok then
            realKey = key
        end
    end
    if realKey then
        return
    end

    local display = self:GetActiveOverrideKeyDisplay(KT.currentSeqName)
    if display then
        KT.kbDisplay:SetText(display)
        local C = Colors()
        if C and C.keybindGold and C.keybindGold.GetRGBA then
            KT.kbDisplay:SetTextColor(C.keybindGold:GetRGBA())
        end
    end
end

function ABO:PatchKeybindSpecOverview()
    if not self.pluginEnabled then
        return
    end
    local ems = EMS()
    local KT = ems and ems.KeybindTab
    if not (KT and KT.specRows and KT.currentSeqName) then
        return
    end

    local C = Colors()
    local summaries = self:GetSpecOverviewOverrideSummaries(KT.currentSeqName)
    for specIndex, summary in pairs(summaries) do
        local row = KT.specRows[specIndex]
        if row and row.keyText and summary and summary.text then
            local nativeKey = GetNativeSpecKeyForSequence(specIndex, KT.currentSeqName)
            if nativeKey then
                -- Preserve native GRIP-EMS keybind text, but surface ABO below it.
                if row.overrideHint then
                    row.overrideHint:SetText("ABO: " .. tostring(summary.text))
                    if C and C.textMuted and C.textMuted.GetRGBA then
                        row.overrideHint:SetTextColor(C.textMuted:GetRGBA())
                    end
                    row.overrideHint:Show()
                end
            else
                row.keyText:SetText(summary.text)
                if C and C.keybindGold and C.keybindGold.GetRGBA then
                    row.keyText:SetTextColor(C.keybindGold:GetRGBA())
                end
                if row.overrideHint then
                    if summary.count and summary.count > 1 then
                        row.overrideHint:SetText(tostring(summary.count) .. " ABO form/actionbar overrides")
                        if C and C.textMuted and C.textMuted.GetRGBA then
                            row.overrideHint:SetTextColor(C.textMuted:GetRGBA())
                        end
                        row.overrideHint:Show()
                    else
                        row.overrideHint:SetText("")
                        row.overrideHint:Hide()
                    end
                end
            end
        end
    end
end


function ABO:ClearFormOverridesForSequence(seqName)
    if type(seqName) ~= "string" or seqName == "" then
        return 0
    end
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and overrides) then
        return 0
    end
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Overrides can only be edited out of combat.")
        return 0
    end

    local cleared = 0
    for storageKey, assignment in pairs(overrides) do
        local contextKey, btnName = ABO._splitAssignmentStorageKey(storageKey)
        if IsFormKeybindStorageContext(contextKey, assignment) and type(assignment) == "table" and assignment.seqName == seqName then
            overrides[storageKey] = nil
            if self._visualGraceByButton then
                self._visualGraceByButton[btnName or storageKey] = nil
            end
            self:HideOverlay(btnName or storageKey)
            cleared = cleared + 1
        end
    end

    if cleared > 0 then
        self:Refresh("form-overrides-cleared")
        self:NotifyEMSKeybindChanged(seqName, self:GetSequenceOverrideKey(seqName))
        ABO:PrintMessage("Form Actionbar Override bindings cleared for " .. tostring(seqName) .. " (" .. tostring(cleared) .. " slot(s))")
    end
    return cleared
end

function ABO:ClearAllFormOverrides()
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and overrides) then
        return 0
    end
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Overrides can only be edited out of combat.")
        return 0
    end

    local affectedSeq = {}
    local cleared = 0
    for storageKey, assignment in pairs(overrides) do
        local contextKey, btnName = ABO._splitAssignmentStorageKey(storageKey)
        if IsFormKeybindStorageContext(contextKey, assignment) then
            if type(assignment) == "table" and assignment.seqName then
                affectedSeq[assignment.seqName] = true
            end
            overrides[storageKey] = nil
            if self._visualGraceByButton then
                self._visualGraceByButton[btnName or storageKey] = nil
            end
            self:HideOverlay(btnName or storageKey)
            cleared = cleared + 1
        end
    end

    if cleared > 0 then
        self:Refresh("all-form-overrides-cleared")
        for seqName in pairs(affectedSeq) do
            self:NotifyEMSKeybindChanged(seqName, self:GetSequenceOverrideKey(seqName))
        end
        ABO:PrintMessage("All form Actionbar Override bindings cleared in the active ABO profile (" .. tostring(cleared) .. " slot(s))")
    end
    return cleared
end

function ABO:EnsureKeybindTabControls()
    local ems = EMS()
    local KT = ems and ems.KeybindTab
    if not (KT and KT.frame and KT.captureRow) then
        return false
    end

    local C = Colors()
    if not KT.aboOverrideFrame then
        local holder = CreateFrame("Frame", nil, KT.captureRow)
        holder:SetSize(330, 24)
        holder:SetPoint("RIGHT", KT.captureRow, "RIGHT", 0, 0)
        holder:Hide()
        KT.aboOverrideFrame = holder

        local summary = holder:CreateFontString(nil, "OVERLAY")
        SetFont(summary, 9)
        summary:SetPoint("LEFT", holder, "LEFT", 0, 0)
        summary:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
        summary:SetJustifyH("RIGHT")
        if C and C.textMuted and C.textMuted.GetRGBA then
            summary:SetTextColor(C.textMuted:GetRGBA())
        else
            summary:SetTextColor(0.7, 0.7, 0.7, 1)
        end
        holder.summaryText = summary
    end

    self:EnsureFormKeybindSection()
    return true
end

function ABO:EnsureFormKeybindSection()
    if not PlayerHasNativeFormContexts() then
        local ems = EMS()
        local KT = ems and ems.KeybindTab
        if KT and KT.aboFormSection then
            KT.aboFormSection:Hide()
            KT.aboFormSection:SetHeight(0)
        end
        return false
    end

    local ems = EMS()
    local KT = ems and ems.KeybindTab
    if not (KT and KT.frame and KT.petBattleSection) then
        return false
    end

    -- The fresh-load collapse is applied at file load time, before this UI can
    -- be created.  Keep this as a defensive no-op call for unusual load orders.
    CollapseFormKeybindsForFreshLoad()
    if KT.aboFormSection then
        return true
    end

    local C = Colors()
    local parent = KT.frame
    local section = CreateFrame("Frame", nil, parent)
    section:SetPoint("TOPLEFT", KT.petBattleSection, "BOTTOMLEFT", 0, -8)
    section:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
    KT.aboFormSection = section

    if KT.frame and KT.frame.HookScript and not KT._aboFormLifecycleHooks then
        KT._aboFormLifecycleHooks = true
        KT.frame:HookScript("OnHide", function()
            -- Do not preserve an expanded injected plugin section across GRIP-EMS
            -- window closes/tab hides.  Reopening with the old expanded height can
            -- briefly paint over GRIP-EMS core content before anchors settle.
            ForceFormKeybindsCollapsed("keybind-frame-hide")
        end)
        KT.frame:HookScript("OnShow", function()
            -- Collapse before the first visible refresh/reflow pass on reopen.
            ForceFormKeybindsCollapsed("keybind-frame-show")
            if ABO and ABO.pluginEnabled and ABO.RefreshKeybindTabIntegration then
                pcall(ABO.RefreshKeybindTabIntegration, ABO)
            elseif ABO and ABO.pluginEnabled and ABO.ScheduleKeybindTabReflow then
                ABO:ScheduleKeybindTabReflow("keybind-frame-show")
            end
        end)

        -- Some GRIP-EMS skins hide/show the parent window while the tab frame
        -- itself remains logically shown.  Hook the immediate parent too so a
        -- full window close also clears the expanded state before the next open.
        local parentFrame = KT.frame.GetParent and KT.frame:GetParent() or nil
        if parentFrame and parentFrame ~= KT.frame and parentFrame.HookScript and not parentFrame._aboFormLifecycleHooks then
            parentFrame._aboFormLifecycleHooks = true
            parentFrame:HookScript("OnHide", function()
                ForceFormKeybindsCollapsed("keybind-parent-hide")
            end)
            parentFrame:HookScript("OnShow", function()
                ForceFormKeybindsCollapsed("keybind-parent-show")
                if ABO and ABO.pluginEnabled and ABO.ScheduleKeybindTabReflow then
                    ABO:ScheduleKeybindTabReflow("keybind-parent-show")
                end
            end)
        end
    end

    local header = CreateFrame("Button", nil, section)
    header:SetHeight(20)
    header:SetPoint("TOPLEFT", section, "TOPLEFT", 0, 0)
    header:SetPoint("RIGHT", section, "RIGHT", 0, 0)
    section.header = header

    local headerText = header:CreateFontString(nil, "OVERLAY")
    SetFont(headerText, 10)
    headerText:SetPoint("LEFT", header, "LEFT", 0, 0)
    headerText:SetText("Form Keybinds")
    if C and C.textSecondary and C.textSecondary.GetRGBA then
        headerText:SetTextColor(C.textSecondary:GetRGBA())
    end
    section.headerText = headerText

    local indicator = header:CreateFontString(nil, "OVERLAY")
    SetFont(indicator, 10)
    indicator:SetPoint("RIGHT", header, "RIGHT", 0, 0)
    if C and C.textMuted and C.textMuted.GetRGBA then
        indicator:SetTextColor(C.textMuted:GetRGBA())
    end
    section.collapseIndicator = indicator

    local countText = header:CreateFontString(nil, "OVERLAY")
    SetFont(countText, 9)
    countText:SetPoint("RIGHT", indicator, "LEFT", -8, 0)
    countText:SetJustifyH("RIGHT")
    if C and C.textMuted and C.textMuted.GetRGBA then
        countText:SetTextColor(C.textMuted:GetRGBA())
    end
    section.countText = countText

    local content = CreateFrame("Frame", nil, section)
    content:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    content:SetPoint("RIGHT", section, "RIGHT", 0, 0)
    section.content = content

    local note = content:CreateFontString(nil, "OVERLAY")
    SetFont(note, 9)
    note:SetPoint("TOPLEFT", content, "TOPLEFT", 4, 0)
    note:SetPoint("RIGHT", content, "RIGHT", -4, 0)
    note:SetJustifyH("LEFT")
    if C and C.textMuted and C.textMuted.GetRGBA then
        note:SetTextColor(C.textMuted:GetRGBA())
    end
    content.noteText = note

    local scroll, scrollChild
    local UI = UIRef()
    if UI and UI.CreateScrollPanel then
        scroll, scrollChild = UI:CreateScrollPanel(content)
    else
        scroll = CreateFrame("ScrollFrame", nil, content, "UIPanelScrollFrameTemplate")
        scrollChild = CreateFrame("Frame", nil, scroll)
        scroll:SetScrollChild(scrollChild)
    end
    scroll:SetPoint("TOPLEFT", note, "BOTTOMLEFT", -4, -6)
    scroll:SetPoint("RIGHT", content, "RIGHT", -4, 0)
    content.scroll = scroll
    content.scrollChild = scrollChild
    content.rows = {}

    local clearSelectedBtn = CreateButton(content, "Clear Selected Sequence", 162, 22)
    clearSelectedBtn:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 4, 0)
    clearSelectedBtn:SetScript("OnClick", function()
        local seqName = KT.currentSeqName
        if seqName and seqName ~= "" then
            ABO:ClearFormOverridesForSequence(seqName)
            ABO:RefreshKeybindTabIntegration()
        end
    end)
    content.clearSelectedBtn = clearSelectedBtn

    local clearAllBtn = CreateButton(content, "Clear All Forms", 112, 22)
    clearAllBtn:SetPoint("LEFT", clearSelectedBtn, "RIGHT", 8, 0)
    clearAllBtn:SetScript("OnClick", function()
        ABO:ClearAllFormOverrides()
        ABO:RefreshKeybindTabIntegration()
    end)
    content.clearAllBtn = clearAllBtn

    header:SetScript("OnClick", function()
        local sv = ABO._ensureSV()
        sv.formKeybindsExpanded = not sv.formKeybindsExpanded
        ABO:RefreshFormKeybindSection()
    end)

    self:RefreshFormKeybindSection()
    return true
end

function ABO:UpdateFormKeybindSectionAnchor()
    if not self.pluginEnabled then
        return
    end
    local ems = EMS()
    local KT = ems and ems.KeybindTab
    if not (KT and KT.aboFormSection and KT.petBattleSection and KT.frame) then
        return
    end
    KT.aboFormSection:ClearAllPoints()
    KT.aboFormSection:SetPoint("TOPLEFT", KT.petBattleSection, "BOTTOMLEFT", 0, -8)
    KT.aboFormSection:SetPoint("RIGHT", KT.frame, "RIGHT", -8, 0)
end

function ABO:ReflowKeybindTabLayout()
    if not self.pluginEnabled then
        return
    end
    local ems = EMS()
    local KT = ems and ems.KeybindTab
    if not (KT and KT.frame) then
        return
    end

    self:UpdateFormKeybindSectionAnchor()

    -- GRIP-EMS places its helper text at the bottom of the Keybind tab.  Once
    -- the plugin injects another collapsible section, that bottom-anchored
    -- text can visually overlap expanded form rows.  Treat the injected section
    -- as the new layout anchor and move any lower helper text beneath it so
    -- expansion pushes following content down instead of drawing on top of it.
    local anchor = (PlayerHasNativeFormContexts() and KT.aboFormSection) or KT.petBattleSection or KT.vehicleSection
    if not anchor then
        return
    end

    local function ReanchorText(fs, relativeTo, yOffset)
        if not (fs and fs.ClearAllPoints and relativeTo) then
            return nil
        end
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", relativeTo, "BOTTOMLEFT", 0, yOffset or -8)
        fs:SetPoint("RIGHT", KT.frame, "RIGHT", -8, 0)
        fs:SetJustifyH("LEFT")
        return fs
    end

    local lowerAnchor = anchor
    local nativeLoadoutHintLayout = type(KT._AnchorVehicleSection) == "function"
        or type(KT._AnchorCopyRow) == "function"
    if KT.loadoutHint and KT.loadoutHint.ClearAllPoints and not nativeLoadoutHintLayout then
        -- This is the "Per-talent-loadout keybinds: coming soon" text.
        -- It is top-anchored near the spec rows in GRIP-EMS core, so without
        -- moving it, the injected Form Keybinds content can cover it.
        KT.loadoutHint:ClearAllPoints()
        KT.loadoutHint:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
        KT.loadoutHint:SetPoint("RIGHT", KT.frame, "RIGHT", -8, 0)
        KT.loadoutHint:SetJustifyH("LEFT")
        lowerAnchor = KT.loadoutHint
    end

    if KT.gpHint and KT.gpHint:IsShown() then
        ReanchorText(KT.gpHint, lowerAnchor, -8)
        ReanchorText(KT.hintText, KT.gpHint, -4)
    else
        ReanchorText(KT.hintText, lowerAnchor, -8)
        if KT.gpHint and KT.gpHint.ClearAllPoints then
            KT.gpHint:ClearAllPoints()
            KT.gpHint:SetPoint("TOPLEFT", lowerAnchor, "BOTTOMLEFT", 0, -8)
            KT.gpHint:SetPoint("RIGHT", KT.frame, "RIGHT", -8, 0)
        end
    end
end

function ABO:ScheduleKeybindTabReflow(reason)
    if not self.pluginEnabled then
        return
    end
    self:ReflowKeybindTabLayout()

    if not (C_Timer and C_Timer.After) then
        return
    end

    local delays = { 0, 0.05, 0.15 }
    for _, delay in ipairs(delays) do
        C_Timer.After(delay, function()
            if ABO and ABO.pluginEnabled and ABO.ReflowKeybindTabLayout then
                local ems = EMS()
                local KT = ems and ems.KeybindTab
                if KT and KT.frame and KT.frame.IsShown and KT.frame:IsShown() then
                    ABO:ReflowKeybindTabLayout()
                end
            end
        end)
    end
end

function ABO:RefreshFormKeybindSection()
    if not self.pluginEnabled then
        return
    end
    local ems = EMS()
    local KT = ems and ems.KeybindTab
    if not (KT and KT.aboFormSection) then
        return
    end
    if not PlayerHasNativeFormContexts() then
        KT.aboFormSection:Hide()
        KT.aboFormSection:SetHeight(0)
        self:ScheduleKeybindTabReflow("form-section-druid-only-hidden")
        return
    end

    local section = KT.aboFormSection
    section:Show()
    local content = section.content
    local C = Colors()
    local sv = ABO._ensureSV()
    local expanded = sv and sv.formKeybindsExpanded == true
    local seqName = KT.currentSeqName
    local selectedRows = self:GetFormOverrideRows(seqName)
    local allRows = self:GetFormOverrideRows(nil)
    -- The Form Keybinds section is a form-context manager, not only a
    -- selected-sequence detail panel.  Always show every saved Human/form
    -- override in the active ABO profile so users can see and clear inactive
    -- sequence bindings without switching sequences or shapeshifting.
    local rows = allRows

    section.collapseIndicator:SetText(expanded and "[-]" or "[+]")
    if #allRows > 0 then
        if seqName and seqName ~= "" and #selectedRows > 0 and #selectedRows ~= #allRows then
            section.countText:SetText(tostring(#selectedRows) .. " selected / " .. tostring(#allRows) .. " saved")
        else
            section.countText:SetText(tostring(#allRows) .. " saved")
        end
    else
        section.countText:SetText("")
    end

    if expanded then
        content:Show()
    else
        content:Hide()
    end

    if seqName and seqName ~= "" then
        content.noteText:SetText("All Human/form overrides in active ABO profile: " .. tostring(self:GetActiveProfileLabel()) .. " | selected: " .. tostring(seqName))
        table.sort(rows, function(a, b)
            local as = a and a.seqName == seqName
            local bs = b and b.seqName == seqName
            if as ~= bs then
                return as
            end
            local ac = GetFormKeybindContextLabel(a)
            local bc = GetFormKeybindContextLabel(b)
            if ac ~= bc then
                return ac < bc
            end
            local an = tostring(a and a.seqName or "")
            local bn = tostring(b and b.seqName or "")
            if an ~= bn then
                return an < bn
            end
            return tostring(a and a.buttonName or "") < tostring(b and b.buttonName or "")
        end)
    else
        content.noteText:SetText("Human/form overrides in the active ABO profile: " .. tostring(self:GetActiveProfileLabel()))
    end

    local rowHeight = 28
    local maxVisibleRows = 5
    local visibleRowCount = math.max(1, math.min(#rows, maxVisibleRows))
    local scrollHeight = visibleRowCount * rowHeight

    content.scroll:SetHeight(scrollHeight)
    content.scroll:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -4, 28)
    content.scrollChild:SetHeight(math.max(#rows, 1) * rowHeight)

    if content.clearSelectedBtn then
        if seqName and seqName ~= "" and #selectedRows > 0 then
            content.clearSelectedBtn:Show()
        else
            content.clearSelectedBtn:Hide()
        end
    end
    if content.clearAllBtn then
        if #allRows > 0 then
            content.clearAllBtn:Show()
            content.clearAllBtn:ClearAllPoints()
            if content.clearSelectedBtn and content.clearSelectedBtn:IsShown() then
                content.clearAllBtn:SetPoint("LEFT", content.clearSelectedBtn, "RIGHT", 8, 0)
            else
                content.clearAllBtn:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 4, 0)
            end
        else
            content.clearAllBtn:Hide()
        end
    end

    for _, row in ipairs(content.rows or {}) do
        row:Hide()
    end
    content.rows = content.rows or {}

    if #rows == 0 then
        local row = content.rows[1]
        if not row or not row.emptyText then
            row = CreateFrame("Frame", nil, content.scrollChild)
            row:SetHeight(rowHeight)
            row.emptyText = row:CreateFontString(nil, "OVERLAY")
            SetFont(row.emptyText, 10)
            row.emptyText:SetPoint("LEFT", row, "LEFT", 4, 0)
            row.emptyText:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            row.emptyText:SetJustifyH("LEFT")
            content.rows[1] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content.scrollChild, "TOPLEFT", 0, 0)
        row:SetPoint("RIGHT", content.scrollChild, "RIGHT", 0, 0)
        row.emptyText:SetText("No Human/form keybind overrides saved in the active ABO profile.")
        if C and C.textMuted and C.textMuted.GetRGBA then
            row.emptyText:SetTextColor(C.textMuted:GetRGBA())
        end
        row:Show()
    else
        for i, data in ipairs(rows) do
            local row = content.rows[i]
            if not row or not row.contextText then
                row = CreateFrame("Frame", nil, content.scrollChild, "BackdropTemplate")
                row:SetHeight(rowHeight)
                if not row.SetBackdrop then
                    Mixin(row, BackdropTemplateMixin)
                end
                local UI = UIRef()
                if UI and UI.Backdrops and UI.Backdrops.panelNoBorder then
                    row:SetBackdrop(UI.Backdrops.panelNoBorder)
                end

                row.contextText = row:CreateFontString(nil, "OVERLAY")
                SetFont(row.contextText, 10)
                row.contextText:SetPoint("LEFT", row, "LEFT", 4, 0)
                row.contextText:SetWidth(115)
                row.contextText:SetJustifyH("LEFT")

                row.detailText = row:CreateFontString(nil, "OVERLAY")
                SetFont(row.detailText, 10)
                row.detailText:SetPoint("LEFT", row.contextText, "RIGHT", 8, 0)
                row.detailText:SetPoint("RIGHT", row, "RIGHT", -62, 0)
                row.detailText:SetJustifyH("LEFT")

                row.clearBtn = CreateButton(row, "Clear", 54, 20)
                row.clearBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
                content.rows[i] = row
            end

            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content.scrollChild, "TOPLEFT", 0, -((i - 1) * rowHeight))
            row:SetPoint("RIGHT", content.scrollChild, "RIGHT", 0, 0)
            if row.SetBackdropColor then
                if data.currentContext and C and C.bgRowHover and C.bgRowHover.GetRGBA then
                    row:SetBackdropColor(C.bgRowHover:GetRGBA())
                else
                    row:SetBackdropColor(0, 0, 0, 0)
                end
            end
            if C and C.textPrimary and C.textPrimary.GetRGBA then
                row.contextText:SetTextColor(C.textPrimary:GetRGBA())
            end
            if C and C.textSecondary and C.textSecondary.GetRGBA then
                row.detailText:SetTextColor(C.textSecondary:GetRGBA())
            end

            row.contextText:SetText(GetFormKeybindContextLabel(data))
            local key = data.keybind and self:FormatKeyDisplay(data.keybind) or "Not bound"
            local state = data.currentContext and "active now" or "inactive"
            local selectedMark = (seqName and seqName ~= "" and data.seqName == seqName) and " | selected" or ""
            row.detailText:SetText(string.format("%s -> %s | %s | %s%s", tostring(data.buttonName or "Button"), tostring(data.seqName or "Sequence"), tostring(key), state, selectedMark))
            local storageKey = data.storageKey
            row.clearBtn:SetScript("OnClick", function()
                ABO:ClearOverrideForButton(storageKey)
                ABO:RefreshKeybindTabIntegration()
            end)
            row:Show()
        end
    end

    local contentHeight = 18 + 6 + scrollHeight + 28
    content:SetHeight(contentHeight)
    section:SetHeight(expanded and (20 + 4 + contentHeight) or 20)
    self:ScheduleKeybindTabReflow("form-section-refresh")
end

function ABO:RefreshKeybindTabIntegration()
    if not self.pluginEnabled then
        return
    end
    local ems = EMS()
    local KT = ems and ems.KeybindTab
    if not (KT and KT.frame and KT.frame.IsShown and KT.frame:IsShown()) then
        return
    end
    if not self:EnsureKeybindTabControls() then
        return
    end

    local frame = KT.aboOverrideFrame
    local seqName = KT.currentSeqName
    local summary, count = self:GetSequenceOverrideSummary(seqName, 2)
    if frame and seqName and count and count > 0 then
        frame.summaryText:SetText(summary)
        frame:Show()
    elseif frame then
        frame.summaryText:SetText("")
        frame:Hide()
    end

    self:RefreshFormKeybindSection()
    self:PatchKeybindCurrentDisplay()
    self:PatchKeybindClearButton()
    self:PatchKeybindSpecOverview()
end

function ABO:InstallKeybindTabIntegration()
    local ems = EMS()
    local KT = ems and ems.KeybindTab
    if not KT then
        return false
    end

    if not KT._aboOrigRefreshDisplay and KT.RefreshDisplay then
        KT._aboOrigRefreshDisplay = KT.RefreshDisplay
        KT.RefreshDisplay = function(ktSelf, ...)
            KT._aboOrigRefreshDisplay(ktSelf, ...)
            if ABO and ABO.pluginEnabled and ABO.RefreshKeybindTabIntegration then
                local ok, err = pcall(ABO.RefreshKeybindTabIntegration, ABO)
                if not ok and NS and NS.Debug then
                    NS:Debug("Keybind tab integration refresh failed: " .. tostring(err))
                end
            end
        end
    end

    if not KT._aboOrigRefreshSpecOverview and KT.RefreshSpecOverview then
        KT._aboOrigRefreshSpecOverview = KT.RefreshSpecOverview
        KT.RefreshSpecOverview = function(ktSelf, ...)
            KT._aboOrigRefreshSpecOverview(ktSelf, ...)
            if ABO and ABO.pluginEnabled and ABO.PatchKeybindSpecOverview then
                local ok, err = pcall(ABO.PatchKeybindSpecOverview, ABO)
                if not ok and NS and NS.Debug then
                    NS:Debug("ABO Keybinds-by-Spec patch failed: " .. tostring(err))
                end
            end
        end
    end

    if not KT._aboOrigShow and KT.Show then
        KT._aboOrigShow = KT.Show
        KT.Show = function(ktSelf, ...)
            -- Reset before GRIP-EMS lays out the keybind tab so the injected
            -- Form Keybinds section starts collapsed on every tab/window open.
            ForceFormKeybindsCollapsed("keybind-tab-show-pre")
            KT._aboOrigShow(ktSelf, ...)
            if ABO and ABO.pluginEnabled and ABO.RefreshKeybindTabIntegration then
                local ok, err = pcall(ABO.RefreshKeybindTabIntegration, ABO)
                if not ok and NS and NS.Debug then
                    NS:Debug("Keybind tab integration show failed: " .. tostring(err))
                end
            end
        end
    end

    if not KT._aboOrigUpdatePetBattleSectionHeight and KT.UpdatePetBattleSectionHeight then
        KT._aboOrigUpdatePetBattleSectionHeight = KT.UpdatePetBattleSectionHeight
        KT.UpdatePetBattleSectionHeight = function(ktSelf, ...)
            KT._aboOrigUpdatePetBattleSectionHeight(ktSelf, ...)
            if ABO and ABO.pluginEnabled and ABO.RefreshFormKeybindSection then
                local ok, err = pcall(function()
                    ABO:RefreshFormKeybindSection()
                end)
                if not ok and NS and NS.Debug then
                    NS:Debug("Form keybind section layout failed: " .. tostring(err))
                end
            end
        end
    end

    if not KT._aboOrigUpdatePetBattleSectionAnchor and KT.UpdatePetBattleSectionAnchor then
        KT._aboOrigUpdatePetBattleSectionAnchor = KT.UpdatePetBattleSectionAnchor
        KT.UpdatePetBattleSectionAnchor = function(ktSelf, ...)
            KT._aboOrigUpdatePetBattleSectionAnchor(ktSelf, ...)
            if ABO and ABO.pluginEnabled and ABO.ReflowKeybindTabLayout then
                local ok, err = pcall(ABO.ReflowKeybindTabLayout, ABO)
                if not ok and NS and NS.Debug then
                    NS:Debug("Form keybind section anchor failed: " .. tostring(err))
                end
            end
        end
    end

    self:EnsureKeybindTabControls()
    return true
end
