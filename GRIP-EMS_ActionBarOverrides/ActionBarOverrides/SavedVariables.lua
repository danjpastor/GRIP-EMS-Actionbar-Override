local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local D = GRIPEMS and GRIPEMS.Defaults or {}
local L = LibStub("AceLocale-3.0"):GetLocale("GRIP-EMS", true)
local ABO = NS.ActionBarOverrides

function ABO._trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function ABO._ensureSV()
    _G.GRIPEMS_ABO_CHAR = _G.GRIPEMS_ABO_CHAR or {}
    GRIPEMS_ABO_CHAR.actionBarOverrides = GRIPEMS_ABO_CHAR.actionBarOverrides or {}

    -- One-time migration from the earlier in-core prototype location, if present.
    if not GRIPEMS_ABO_CHAR.migratedFromCore and _G.GRIP_EMS_CHAR and type(GRIP_EMS_CHAR.actionBarOverrides) == "table" then
        for k, v in pairs(GRIP_EMS_CHAR.actionBarOverrides) do
            if GRIPEMS_ABO_CHAR.actionBarOverrides[k] == nil then
                GRIPEMS_ABO_CHAR.actionBarOverrides[k] = v
            end
        end
        GRIPEMS_ABO_CHAR.migratedFromCore = true
    end

    local sv = GRIPEMS_ABO_CHAR.actionBarOverrides
    ABO._migrateSavedVariables(sv)
    ABO._copyDefaults(sv, ABO.DEFAULTS)
    return sv
end

function ABO._getCurrentSpecID()
    local ems = ABO:GetEMS()
    local LM = ems and ems.LoadoutManager
    if LM and LM.GetCurrentSpecID then
        local ok, specID = pcall(LM.GetCurrentSpecID, LM)
        specID = ok and tonumber(specID) or nil
        if specID and specID > 0 then
            return specID
        end
    end
    if PlayerUtil and PlayerUtil.GetCurrentSpecID then
        local ok, specID = pcall(PlayerUtil.GetCurrentSpecID)
        specID = ok and tonumber(specID) or nil
        if specID and specID > 0 then
            return specID
        end
    end
    if C_SpecializationInfo and C_SpecializationInfo.GetSpecialization then
        local ok, index = pcall(C_SpecializationInfo.GetSpecialization)
        if ok and index and C_SpecializationInfo.GetSpecializationInfo then
            local infoOK, specID = pcall(C_SpecializationInfo.GetSpecializationInfo, index)
            specID = infoOK and tonumber(specID) or nil
            if specID and specID > 0 then
                return specID
            end
        end
    end
    if GetSpecialization and GetSpecializationInfo then
        local ok, index = pcall(GetSpecialization)
        if ok and index then
            local infoOK, specID = pcall(GetSpecializationInfo, index)
            specID = infoOK and tonumber(specID) or nil
            if specID and specID > 0 then
                return specID
            end
        end
    end
    return nil
end

function ABO:SupportsSpecializationProfiles()
    local specID = tonumber(self._getCurrentSpecID())
    return specID ~= nil and specID > 0
end

function ABO:SupportsLoadoutProfiles()
    if not self:SupportsSpecializationProfiles() then
        return false
    end
    local loadoutID = tonumber(self._getCurrentLoadoutID())
    return loadoutID ~= nil and loadoutID > 0
end

function ABO:GetProfileModeValues()
    local values = { global = "Global - same on this character" }
    if self:SupportsSpecializationProfiles() then
        values.spec = "Per specialization"
        if self:SupportsLoadoutProfiles() then
            values.loadout = "Per saved talent loadout"
        end
    end
    return values
end

local function IsSavedLoadoutForSpec(specID, configID)
    specID = tonumber(specID)
    configID = tonumber(configID)
    if not specID or not configID then
        return false
    end

    if C_ClassTalents and C_ClassTalents.GetConfigIDsBySpecID then
        local ok, configIDs = pcall(C_ClassTalents.GetConfigIDsBySpecID, specID)
        if ok and type(configIDs) == "table" then
            for _, savedConfigID in pairs(configIDs) do
                if tonumber(savedConfigID) == configID then
                    return true
                end
            end
            return false
        end
    end

    -- Older/compatibility clients may not expose the list API. In that case the
    -- caller's saved-loadout API is still a stronger identity than the active
    -- working config, which is shared by all loadouts in a specialization.
    return true
end

function ABO._getCurrentLoadoutID()
    local specID = ABO._getCurrentSpecID()

    -- GetActiveConfigID is the specialization's mutable working config, not the
    -- ID of the selected saved loadout. It therefore remains constant when the
    -- player switches loadouts inside the same spec and must never key ABO's
    -- per-loadout profiles.
    if specID and C_ClassTalents and C_ClassTalents.GetLastSelectedSavedConfigID then
        local ok, configID = pcall(C_ClassTalents.GetLastSelectedSavedConfigID, specID)
        configID = ok and tonumber(configID) or nil
        if configID and IsSavedLoadoutForSpec(specID, configID) then
            return configID
        end
    end

    -- GRIP-EMS exposes the selected saved loadout directly. Keep this as the
    -- compatibility fallback for clients where Blizzard's selector is not ready
    -- yet during the loadout transition burst.
    local ems = ABO:GetEMS()
    local LM = ems and ems.LoadoutManager
    if specID and LM and LM.GetCurrentSavedLoadoutConfigID then
        local ok, configID = pcall(LM.GetCurrentSavedLoadoutConfigID, LM)
        configID = ok and tonumber(configID) or nil
        if configID and (not specID or IsSavedLoadoutForSpec(specID, configID)) then
            return configID
        end
    end

    return nil
end

function ABO._getSpecName(specID)
    specID = tonumber(specID)
    if specID and GetSpecializationInfoByID then
        local ok, _id, name = pcall(GetSpecializationInfoByID, specID)
        if ok and name then
            return tostring(name)
        end
    end
    return specID and ("Spec " .. tostring(specID)) or "Unknown Spec"
end

function ABO._getLoadoutName(loadoutID)
    loadoutID = tonumber(loadoutID)
    if not loadoutID then
        return "Unknown Loadout"
    end
    local ems = ABO:GetEMS()
    local LM = ems and ems.LoadoutManager
    if LM and LM.GetLoadoutName then
        local ok, name = pcall(LM.GetLoadoutName, LM, loadoutID)
        if ok and name then
            return tostring(name)
        end
    end
    if C_Traits and C_Traits.GetConfigInfo then
        local ok, info = pcall(C_Traits.GetConfigInfo, loadoutID)
        if ok and info then
            return tostring(info.name or info.Name or info.configName or ("Loadout " .. tostring(loadoutID)))
        end
    end
    return "Loadout " .. tostring(loadoutID)
end

function ABO._getProfileKeyForMode(mode)
    mode = mode or "global"
    if mode == "loadout" then
        local specID = ABO._getCurrentSpecID()
        local loadoutID = ABO._getCurrentLoadoutID()
        if loadoutID then
            -- Include spec ID in the saved key. This prevents a stale/ambiguous
            -- loadout ID from bleeding assignments between specs during swaps.
            if specID then
                return "loadout:" .. tostring(specID) .. ":" .. tostring(loadoutID)
            end
            return "loadout:" .. tostring(loadoutID)
        end
        if specID then
            return "spec:" .. tostring(specID)
        end
    elseif mode == "spec" then
        local specID = ABO._getCurrentSpecID()
        if specID then
            return "spec:" .. tostring(specID)
        end
    end
    return "global"
end

function ABO._getLegacyProfileKeyForKey(key)
    key = tostring(key or "")
    local _specID, loadoutID = key:match("^loadout:(%d+):(%d+)$")
    if loadoutID then
        return "loadout:" .. tostring(loadoutID)
    end
    return nil
end

function ABO._getProfileLabelForKey(key)
    key = tostring(key or "global")
    local specID, loadoutID = key:match("^loadout:(%d+):(%d+)$")
    if specID and loadoutID then
        return ABO._getSpecName(tonumber(specID)) .. " / " .. ABO._getLoadoutName(tonumber(loadoutID))
    end
    local kind, id = key:match("^(%w+):(.+)$")
    if kind == "spec" then
        return ABO._getSpecName(tonumber(id))
    elseif kind == "loadout" then
        return ABO._getLoadoutName(tonumber(id))
    end
    return "Global"
end

function ABO._getSlotOverrides(sv, create)
    if not sv then
        return nil
    end
    if create == nil then
        create = true
    end
    local mode = sv.profileMode or "global"
    local key = ABO._getProfileKeyForMode(mode)
    if key == "global" then
        if create then
            sv.slotOverrides = sv.slotOverrides or {}
        end
        return sv.slotOverrides
    end
    local legacyKey = ABO._getLegacyProfileKeyForKey and ABO._getLegacyProfileKeyForKey(key) or nil
    if create then
        sv.profiles = sv.profiles or {}
        if legacyKey then
            sv.legacyLoadoutProfileKeyMap = sv.legacyLoadoutProfileKeyMap or {}
        end
        local mappedKey = legacyKey and sv.legacyLoadoutProfileKeyMap and sv.legacyLoadoutProfileKeyMap[legacyKey] or nil
        if not sv.profiles[key] and legacyKey and sv.profiles[legacyKey] and (not mappedKey or mappedKey == key) then
            -- One-time compatibility with 1.0.1 loadout:<id> keys. New keys are
            -- loadout:<specID>:<loadoutID>. Map each legacy key to the first spec
            -- that claims it so it cannot bleed into every spec that happens to
            -- report the same stale loadout ID later.
            sv.profiles[key] = sv.profiles[legacyKey]
            sv.legacyLoadoutProfileKeyMap[legacyKey] = key
        end
        sv.profiles[key] = sv.profiles[key] or { slotOverrides = {} }
        sv.profiles[key].slotOverrides = sv.profiles[key].slotOverrides or {}
        return sv.profiles[key].slotOverrides
    end
    local prof = sv.profiles and sv.profiles[key]
    if not prof and legacyKey and sv.profiles and sv.legacyLoadoutProfileKeyMap and sv.legacyLoadoutProfileKeyMap[legacyKey] == key then
        prof = sv.profiles[legacyKey]
    end
    return prof and prof.slotOverrides or nil
end


local function GetABOSpellDisplayName(spellID)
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

local function GetShapeShiftInfoSafe(index)
    if not GetShapeshiftFormInfo then
        return nil, nil, nil
    end

    local ok, v1, v2, v3, v4, v5 = pcall(GetShapeshiftFormInfo, index)
    if not ok then
        return nil, nil, nil
    end

    local values = { v1, v2, v3, v4, v5 }
    local name, active, spellID

    -- Different client/API paths can return either icon,name,active,castable,spellID
    -- or icon,active,castable,spellID.  Never trust a boolean as the form name.
    for _, value in ipairs(values) do
        if type(value) == "boolean" and active == nil then
            active = value
        elseif type(value) == "string" and value ~= "" and not value:match("^Interface") and value ~= "true" and value ~= "false" then
            name = value
        end
    end

    if type(v5) == "number" then
        spellID = v5
    elseif type(v4) == "number" and type(v2) == "boolean" then
        spellID = v4
    end

    if not name and spellID then
        name = GetABOSpellDisplayName(spellID)
    end

    return name, active, spellID
end



-- Returns the active native form/actionbar context. The normal caster bar stays
-- on the legacy flat assignment keys for backwards compatibility. Active class
-- forms/stances use a context-prefixed key so ActionButton1 in Cat Form, Bear
-- Form, Moonkin Form, etc. can each have independent GRIP-EMS assignments.
function ABO._getActiveFormContext()
    if ABO.IsSkyridingBarActive and ABO:IsSkyridingBarActive() then
        return "skyriding", "Skyriding", true, 0, nil, nil
    end

    -- Keep form-bar override contexts restricted to Druid for now.  Other
    -- shapeshift/stance/bonus bars continue to be treated as special bars and
    -- are suspended so ABO does not accidentally claim unsupported class bars.
    if not (ABO.IsDruidFormSupportEnabled and ABO:IsDruidFormSupportEnabled()) then
        return "normal", "Normal/Caster", false, 0, nil, nil
    end

    local activeIndex = 0
    if GetShapeshiftForm then
        local ok, value = pcall(GetShapeshiftForm)
        if ok and value then
            activeIndex = tonumber(value) or 0
        end
    end

    if activeIndex and activeIndex > 0 then
        local name, spellID, formID
        if GetShapeshiftFormInfo then
            local formName, active, sid = GetShapeShiftInfoSafe(activeIndex)
            name = formName
            spellID = tonumber(sid)
            if active == false and GetNumShapeshiftForms then
                -- Some clients can briefly report the old active index during
                -- the shapeshift update burst. Search for the actually active
                -- form so we key the assignment to the bar that is now visible.
                local count = 0
                local okCount, n = pcall(GetNumShapeshiftForms)
                if okCount then
                    count = tonumber(n) or 0
                end
                for i = 1, count do
                    local candidateName, candidateActive, candidateSpellID = GetShapeShiftInfoSafe(i)
                    if candidateActive then
                        activeIndex = i
                        name = candidateName
                        spellID = tonumber(candidateSpellID)
                        break
                    end
                end
            end
        end
        if GetShapeshiftFormID then
            local ok, value = pcall(GetShapeshiftFormID)
            if ok then
                formID = tonumber(value)
            end
        end

        local idPart
        if spellID then
            idPart = "spell:" .. tostring(spellID)
        elseif formID then
            idPart = "id:" .. tostring(formID)
        elseif name and name ~= "" then
            idPart = "name:" .. tostring(name):gsub("[%c:]", "_")
        else
            idPart = "index:" .. tostring(activeIndex)
        end
        return "form:" .. idPart, tostring(name or ("Form " .. tostring(activeIndex))), true, activeIndex, spellID, formID
    end

    return "normal", "Normal/Caster", false, 0, nil, nil
end

function ABO:GetActiveFormContextKey()
    local key = ABO._getActiveFormContext()
    return key or "normal"
end

function ABO:GetActiveFormContextLabel()
    local _key, label = ABO._getActiveFormContext()
    return label or "Normal/Caster"
end

function ABO:IsClassFormBarActive()
    local _key, _label, isForm = ABO._getActiveFormContext()
    return isForm and true or false
end

function ABO._isPrimaryActionButtonName(name)
    name = tostring(name or "")
    if name:match("^ActionButton%d+$") or name:match("^ElvUI_Bar1Button%d+$") then
        return true
    end
    local eabIndex = tonumber(name:match("^EABButton(%d+)$"))
    if eabIndex and eabIndex >= 1 and eabIndex <= 12 then
        return true
    end
    local btIndex = tonumber(name:match("^BT4Button(%d+)$"))
    if btIndex and btIndex >= 1 and btIndex <= 12 then
        return true
    end
    -- Provider adapters expose a canonical main:<button> identity. Keep this as
    -- the authoritative fallback so future supported action bars inherit the
    -- same Druid form-context behavior without more frame-name special cases.
    local canonicalID = ABO._getCanonicalButtonID and ABO._getCanonicalButtonID(name) or nil
    return type(canonicalID) == "string" and canonicalID:match("^main:%d+$") ~= nil
end

function ABO._isLikelyFormActionSlot(slot)
    slot = tonumber(slot)
    -- Blizzard bonus/form action slots have historically lived above the normal
    -- six 12-slot action pages. Keep this broad so Bartender/ElvUI buttons that
    -- expose the native action slot are still scoped per form.
    return slot ~= nil and slot >= 73 and slot <= 180
end

function ABO._usesFormContextForButton(btnName, slot)
    local _key, _label, isForm = ABO._getActiveFormContext()
    if not isForm then
        return false
    end
    return ABO._isPrimaryActionButtonName(btnName) or ABO._isLikelyFormActionSlot(slot)
end

function ABO._splitAssignmentStorageKey(storageKey)
    storageKey = tostring(storageKey or "")
    local contextKey, buttonName = storageKey:match("^(.-)::(.+)$")
    if contextKey and buttonName then
        return contextKey, buttonName
    end
    return nil, storageKey
end

function ABO._getAssignmentStorageKeyForButtonName(btnName, slot)
    if not btnName then
        return nil
    end
    if ABO._usesFormContextForButton(btnName, slot) then
        return ABO:GetActiveFormContextKey() .. "::" .. tostring(btnName)
    end
    return tostring(btnName)
end

function ABO._getAssignmentForButtonInContext(overrides, btnOrName, slot, contextKey)
    if not overrides then
        return nil, nil, nil
    end
    local btnName = type(btnOrName) == "string" and btnOrName or ABO._getButtonName(btnOrName)
    if not btnName then
        return nil, nil, nil
    end
    slot = slot or (type(btnOrName) ~= "string" and ABO._getButtonSlot(btnOrName) or nil)
    contextKey = contextKey or "normal"
    local usesContext = contextKey ~= "normal"
        and (ABO._isPrimaryActionButtonName(btnName) or ABO._isLikelyFormActionSlot(slot))
    local storageKey = usesContext and (tostring(contextKey) .. "::" .. tostring(btnName)) or tostring(btnName)
    local assignment = overrides[storageKey]
    if assignment then
        return assignment, storageKey, btnName
    end

    local canonicalID = ABO._getCanonicalButtonID and ABO._getCanonicalButtonID(btnName, slot) or nil
    if canonicalID then
        local expectedContext = usesContext and contextKey or nil
        for candidateKey, candidate in pairs(overrides) do
            if type(candidate) == "table" and candidate.seqName then
                local candidateContext = ABO._splitAssignmentStorageKey(candidateKey)
                local contextMatches = (expectedContext and candidateContext == expectedContext)
                    or (not expectedContext and candidateContext == nil)
                if contextMatches then
                    local candidateCanonical = ABO._getAssignmentCanonicalID
                        and ABO._getAssignmentCanonicalID(candidateKey, candidate)
                        or nil
                    if candidateCanonical == canonicalID then
                        return candidate, candidateKey, btnName
                    end
                end
            end
        end
    end
    return nil, storageKey, btnName
end

function ABO._getAssignmentForButton(overrides, btnOrName, slot)
    local contextKey = "normal"
    local btnName = type(btnOrName) == "string" and btnOrName or ABO._getButtonName(btnOrName)
    slot = slot or (type(btnOrName) ~= "string" and ABO._getButtonSlot(btnOrName) or nil)
    if btnName and ABO._usesFormContextForButton(btnName, slot) then
        contextKey = ABO:GetActiveFormContextKey()
    end
    return ABO._getAssignmentForButtonInContext(overrides, btnOrName, slot, contextKey)
end

function ABO._storageKeyMatchesActiveContext(storageKey)
    local contextKey, buttonName = ABO._splitAssignmentStorageKey(storageKey)
    if contextKey then
        return contextKey == ABO:GetActiveFormContextKey(), buttonName, contextKey
    end
    -- Legacy flat ActionButton assignments belong to the normal/caster bar and
    -- should not bleed into Cat/Bear/Moonkin form bars.
    if ABO:IsClassFormBarActive() and ABO._isPrimaryActionButtonName(buttonName) then
        return false, buttonName, nil
    end
    return true, buttonName, nil
end

function ABO._getContextLabelForAssignment(storageKey, assignment)
    if type(assignment) == "table" and assignment.contextLabel then
        local label = tostring(assignment.contextLabel)
        if label ~= "" and label ~= "true" and label ~= "false" then
            return label
        end
    end
    local contextKey = ABO._splitAssignmentStorageKey(storageKey)
    if contextKey then
        if contextKey == "skyriding" then
            return "Skyriding"
        end
        local spellID = contextKey:match("^form:spell:(%d+)$")
        local spellName = GetABOSpellDisplayName(spellID)
        if spellName then
            return spellName
        end
        local name = contextKey:match("^form:name:(.+)$")
        if name and name ~= "" and name ~= "true" and name ~= "false" then
            return tostring(name:gsub("_", " "))
        end
        local id = contextKey:match("^form:id:(%d+)$")
        if id then
            return "Form " .. tostring(id)
        end
        return tostring(contextKey:gsub("^form:", "Form "))
    end
    return "Normal/Caster"
end


function ABO:GetSettings()
    return ABO._ensureSV()
end

function ABO:IsEnabled()
    local sv = ABO._ensureSV()
    return sv and sv.enabled == true
end

function ABO:IsEditModeEnabled()
    local sv = ABO._ensureSV()
    return sv and sv.editMode ~= false
end

function ABO:GetProfileMode()
    local sv = ABO._ensureSV()
    local mode = sv and sv.profileMode or "global"
    if mode == "loadout" and not self:SupportsLoadoutProfiles() then
        return self:SupportsSpecializationProfiles() and "spec" or "global"
    elseif mode == "spec" and not self:SupportsSpecializationProfiles() then
        return "global"
    end
    return mode
end

function ABO:GetActiveProfileKey()
    return ABO._getProfileKeyForMode(self:GetProfileMode())
end

function ABO:GetActiveProfileLabel()
    return ABO._getProfileLabelForKey(self:GetActiveProfileKey())
end

function ABO:GetActiveSlotOverrides()
    return ABO._getSlotOverrides(ABO._ensureSV(), true) or {}
end


function ABO:UpdateActiveProfileContext(reason, silent)
    local sv = ABO._ensureSV()
    if not sv then
        return false
    end

    local mode = sv.profileMode or "global"
    local key = self:GetActiveProfileKey()
    if not self._activeProfileKey then
        self._activeProfileKey = key
        self._activeProfileMode = mode
        return false
    end

    if key == self._activeProfileKey and mode == self._activeProfileMode then
        return false
    end

    local oldKey = self._activeProfileKey
    self._activeProfileKey = key
    self._activeProfileMode = mode

    if self.EndSequenceDrag then
        self:EndSequenceDrag(false)
    end
    if self.HidePickerMenu then
        self:HidePickerMenu()
    end
    if self.ClearLiveBindings then
        self:ClearLiveBindings()
    end
    if self._overlays and self.HideOverlay then
        for name in pairs(self._overlays) do
            self:HideOverlay(name, false)
        end
    end

    self._optionsSelectedButton = "__none"
    self._optionsSelectedSequence = "__none"

    if self.NotifyEMSKeybindChanged and ABO._getSequenceNames then
        for _, seqName in ipairs(ABO._getSequenceNames()) do
            self:NotifyEMSKeybindChanged(seqName, self:GetSequenceOverrideKey(seqName))
        end
    end

    local ems = NS.GRIPEMS or _G.GRIPEMS
    if ems and ems.Debug then
        pcall(ems.Debug, ems, "ActionBarOverrides profile changed (" .. tostring(reason or "unknown") .. "): " .. tostring(oldKey) .. " -> " .. tostring(key))
    elseif not silent and self.PrintMessage then
        -- Keep normal gameplay quiet; this only prints when explicitly requested.
    end

    return true, oldKey, key
end
