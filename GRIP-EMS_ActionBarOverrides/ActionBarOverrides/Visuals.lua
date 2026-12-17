local _, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local ABO = NS.ActionBarOverrides
local unpackValues = unpack or (table and table.unpack)

function ABO._safeGlobalSuffix(s)
    return tostring(s or "unknown"):gsub("[^%w_]", "_")
end

function ABO._normalizeIconValue(icon)
    if type(icon) == "number" then
        return icon
    end
    if type(icon) == "string" and icon ~= "" then
        if icon:find("^Interface\\") then
            return icon
        end
        return "Interface\\Icons\\" .. icon
    end
    return nil
end


function ABO._getSequenceButtonStepNumber(seqName, variantIdx)
    -- GRIP-EMS Public API v3 exposes currentStep in the same expanded execution domain as
    -- GetSequenceSteps and SEQUENCE_STEP_ADVANCED. Prefer that public cursor for
    -- the default button; variant buttons remain on the compatibility path because
    -- the public API does not expose per-variant cursors yet.
    if not variantIdx and ABO.GetSequenceRuntimeCursorSnapshot then
        local publicStep = ABO:GetSequenceRuntimeCursorSnapshot(seqName)
        if publicStep and publicStep > 0 then
            return publicStep
        end
    end
    local entry = ABO._getSequenceEntry(seqName)
    local target = ABO._resolveSequenceButton(seqName, variantIdx) or (entry and entry.button)
    local step = target and target.GetAttribute and tonumber(target:GetAttribute("step")) or 1
    if not step or step < 1 then
        step = 1
    end
    return step
end

function ABO._makeStepDetailsCacheKey(seqName, variantIdx, stepOffset)
    if type(seqName) ~= "string" or seqName == "" then
        return nil
    end
    local step = ABO._getSequenceButtonStepNumber(seqName, variantIdx)
    return tostring(seqName)
        .. "|" .. tostring(variantIdx or "default")
        .. "|" .. tostring(step)
        .. "|" .. tostring(tonumber(stepOffset) or 0)
end

function ABO._makeOverlayVisualCacheKey(seqName, variantIdx)
    local sv = ABO._ensureSV()
    local iconMode = sv and sv.iconMode or "current"
    return tostring(iconMode) .. "|" .. tostring(ABO._makeStepDetailsCacheKey(seqName, variantIdx, iconMode == "next" and 1 or 0) or "")
end

function ABO._getVariantSteps(seqData, variantIdx)
    local Engine = ABO:GetEMS() and ABO:GetEMS().Engine
    if not (Engine and seqData) then
        return nil
    end
    local ver = Engine.GetActiveVersion and Engine:GetActiveVersion(seqData) or nil
    if not ver then
        return nil
    end
    variantIdx = tonumber(variantIdx)
    if variantIdx and variantIdx >= 2 then
        local override = ver.variantOverrides and ver.variantOverrides[variantIdx - 1]
        if override and override.steps and #override.steps > 0 then
            return override.steps
        end
    end
    return ver.steps
end


function ABO._resolvePublicStepDetails(seqName, variantIdx, stepOffset)
    -- Public API v3 exposes execution-order step data for the active version. Use it
    -- for the default sequence button so icons/tooltips track step functions without
    -- reaching into Engine/SpellCache internals. Variant overrides still use the
    -- compatibility path because the current public stepdata API is per sequence.
    if variantIdx then
        return nil
    end
    local steps = ABO.GetSequenceStepsSnapshot and ABO:GetSequenceStepsSnapshot(seqName) or nil
    if type(steps) ~= "table" or #steps == 0 then
        return nil
    end

    local step = ABO._getSequenceButtonStepNumber(seqName, nil)
    step = step + (tonumber(stepOffset) or 0)

    local stepCount = #steps
    while step > stepCount do
        step = step - stepCount
    end
    while step < 1 do
        step = step + stepCount
    end

    local info = steps[step] or steps[1]
    if type(info) ~= "table" then
        return nil
    end
    return {
        stepIndex = tonumber(info.index) or step,
        stepCount = stepCount,
        spellID = info.spellID,
        spellName = info.spellName,
        icon = info.icon or info.iconID,
    }
end

function ABO._resolveStepIcon(seqName, variantIdx, stepOffset)
    local details = ABO._resolveStepDetails(seqName, variantIdx, stepOffset)
    return details and details.icon or nil
end

function ABO._resolveStepDetails(seqName, variantIdx, stepOffset)
    local cacheKey = ABO._makeStepDetailsCacheKey(seqName, variantIdx, stepOffset)
    ABO._stepDetailsCache = ABO._stepDetailsCache or {}
    if cacheKey and ABO._stepDetailsCache[cacheKey] then
        return ABO._stepDetailsCache[cacheKey]
    end

    local publicDetails = ABO._resolvePublicStepDetails(seqName, variantIdx, stepOffset)
    if publicDetails then
        if cacheKey then
            ABO._stepDetailsCache[cacheKey] = publicDetails
        end
        return publicDetails
    end

    local entry = ABO._getSequenceEntry(seqName)
    local seqData = entry and entry.data
    if not seqData then
        return nil
    end

    local target = ABO._resolveSequenceButton(seqName, variantIdx) or entry.button
    local step = target and target.GetAttribute and tonumber(target:GetAttribute("step")) or 1
    if not step or step < 1 then
        step = 1
    end
    step = step + (tonumber(stepOffset) or 0)

    local steps = ABO._getVariantSteps(seqData, variantIdx)
    local stepCount = steps and #steps or 0
    if steps and stepCount > 0 then
        while step > stepCount do
            step = step - stepCount
        end
        while step < 1 do
            step = step + stepCount
        end
    end

    local stepText = steps and (steps[step] or steps[1]) or nil
    if not stepText then
        return nil
    end

    local ems = ABO:GetEMS()
    local SC = ems and ems.SpellCache
    local stepStr = (SC and SC.StepToString) and SC:StepToString(stepText) or tostring(stepText)
    if ems and ems.Engine and ems.Engine.SubstituteVariables then
        local ok, substituted = pcall(ems.Engine.SubstituteVariables, ems.Engine, stepStr)
        if ok and substituted then
            stepStr = substituted
        end
    end

    local spellName = SC and SC.ParseSpellFromMacrotext and SC:ParseSpellFromMacrotext(stepStr) or nil
    local iconID = spellName and SC and SC.GetIcon and SC:GetIcon(spellName) or nil
    if not iconID and spellName then
        local SV = ems and ems.SpellValidator
        if SV and SV.ValidateSpell then
            local ok, valResult = pcall(SV.ValidateSpell, SV, spellName, "cast")
            if ok and valResult and valResult.icon then
                iconID = valResult.icon
            end
        end
    end

    local details = {
        stepIndex = step,
        stepCount = stepCount,
        raw = stepText,
        text = stepStr,
        spellName = spellName,
        icon = iconID,
    }
    if cacheKey then
        ABO._stepDetailsCache[cacheKey] = details
        local cacheCount = 0
        for _ in pairs(ABO._stepDetailsCache) do
            cacheCount = cacheCount + 1
        end
        if cacheCount > 300 then
            ABO._stepDetailsCache = {}
            ABO._stepDetailsCache[cacheKey] = details
        end
    end
    return details
end

function ABO._resolveSequenceIcon(seqName, variantIdx)
    local sv = ABO._ensureSV()
    local iconMode = sv and sv.iconMode or "current"
    local entry = ABO._getSequenceEntry(seqName)
    local seqData = entry and entry.data
    if not seqData then
        return "Interface\\Icons\\INV_Misc_QuestionMark"
    end

    local fixed = ABO._normalizeIconValue(seqData.icon)
    if iconMode == "fixed" or seqData.autoIcon == false then
        if fixed then
            return fixed
        end
    end

    local stepIcon = ABO._resolveStepIcon(seqName, variantIdx, iconMode == "next" and 1 or 0)
    if stepIcon then
        return stepIcon
    end

    -- GRIP-EMS Public API v3 exposes GetAuthoredSteps. Use its first resolvable authored
    -- icon as the stable public fallback before reaching into the editor internals.
    local authoredIcon = ABO.GetFirstAuthoredIconSnapshot and ABO:GetFirstAuthoredIconSnapshot(seqName) or nil
    if authoredIcon then
        return authoredIcon
    end

    local ems = ABO:GetEMS()
    if ems and ems.SequenceEditor and ems.SequenceEditor.AutoDetectIcon then
        ABO._autoIconCache = ABO._autoIconCache or {}
        local cacheKey = tostring(seqName or "") .. "|" .. tostring(variantIdx or "default")
        local cached = ABO._autoIconCache[cacheKey]
        if cached ~= nil then
            if cached ~= false then
                return cached
            end
        else
            local ok, detected = pcall(ems.SequenceEditor.AutoDetectIcon, ems.SequenceEditor, seqData)
            if ok and detected then
                ABO._autoIconCache[cacheKey] = detected
                return detected
            end
            ABO._autoIconCache[cacheKey] = false
        end
    end

    return ABO._normalizeIconValue(seqData.icon) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function ABO._getButtonIcon(btn)
    if not btn then
        return nil
    end
    local name = ABO._getButtonName(btn)
    return btn.icon
        or btn.Icon
        or btn.iconTexture
        or btn.IconTexture
        or (name and (_G[name .. "Icon"] or _G[name .. "IconTexture"] or _G[name .. "icon"]))
end

function ABO._getButtonHotKey(btn)
    if not btn then
        return nil
    end
    local name = ABO._getButtonName(btn)
    return btn.HotKey
        or btn.hotkey
        or btn.Hotkey
        or btn.HotKeyText
        or (name and (_G[name .. "HotKey"] or _G[name .. "Hotkey"] or _G[name .. "HotKeyText"]))
end

function ABO._now()
    if GetTime then
        local ok, value = pcall(GetTime)
        if ok and type(value) == "number" then
            return value
        end
    end
    return time and time() or 0
end

function ABO._isVisualGraceActive(btnName)
    local untilTime = btnName and ABO._visualGraceByButton and ABO._visualGraceByButton[btnName]
    return type(untilTime) == "number" and ABO._now() < untilTime
end

function ABO._setVisualGrace(btnName, seconds)
    if not btnName then
        return
    end
    ABO._visualGraceByButton = ABO._visualGraceByButton or {}
    ABO._visualGraceByButton[btnName] = ABO._now() + (tonumber(seconds) or 0.8)
end

function ABO._textureValueEquals(a, b)
    if a == b then
        return true
    end
    if a == nil or b == nil then
        return false
    end
    return tostring(a) == tostring(b)
end

function ABO._forceNativeButtonRefresh(btn)
    if not (btn and btn.GetName) then
        return
    end

    -- Native action-button repaint helpers can emit ACTIONBAR_SLOT_CHANGED even
    -- when the actual action slot contents did not change. Mark a tiny quiet
    -- window so the event handler can ignore that self-induced noise.
    local now = ABO._now and ABO._now() or (GetTime and GetTime()) or 0
    if now > 0 then
        ABO._suppressSlotChangedUntil = now + 0.12
    end

    if btn.UpdateAction then
        pcall(btn.UpdateAction, btn)
    end
    if btn.Update then
        pcall(btn.Update, btn)
    end
    if btn.UpdateIcon then
        pcall(btn.UpdateIcon, btn)
    end
    if btn.UpdateCooldown then
        pcall(btn.UpdateCooldown, btn)
    end
    if btn.UpdateUsable then
        pcall(btn.UpdateUsable, btn)
    end
    if btn.UpdateState then
        pcall(btn.UpdateState, btn)
    end
    if btn.UpdateHotkeys then
        pcall(btn.UpdateHotkeys, btn)
    end
    if btn.UpdateRangeIndicator then
        pcall(btn.UpdateRangeIndicator, btn)
    end
    if ActionButton_Update then
        pcall(ActionButton_Update, btn)
    end
    if ActionButton_UpdateIcon then
        pcall(ActionButton_UpdateIcon, btn)
    end
    if ActionButton_UpdateCooldown then
        pcall(ActionButton_UpdateCooldown, btn)
    end
    if ActionButton_UpdateUsable then
        pcall(ActionButton_UpdateUsable, btn)
    end
    if ActionButton_UpdateState then
        pcall(ActionButton_UpdateState, btn)
    end
    if ActionButton_UpdateRangeIndicator then
        pcall(ActionButton_UpdateRangeIndicator, btn)
    end
end

function ABO._scheduleNativeButtonRefresh(btn, mode)
    if not (btn and btn.GetName) then
        return
    end

    local delays
    if mode == "bar-enter" or mode == "suspended" or mode == "bar-enter-release" or mode == "bar-enter-final" then
        -- Entering skyriding/override bars is especially sensitive: repeated
        -- explicit repaints can fight Blizzard's own actionbar paging and make
        -- the skyriding icon flash. Use one small follow-up only when the
        -- release step actually had to touch the native texture.
        delays = { 0.02 }
    else
        delays = { 0, 0.05, 0.20 }
    end

    local function refresh()
        if ABO:IsRestricted() then
            return
        end
        ABO._forceNativeButtonRefresh(btn)
    end

    if not (C_Timer and C_Timer.After) then
        refresh()
        return
    end

    for _, delay in ipairs(delays) do
        C_Timer.After(delay, refresh)
    end
end

function ABO:ForceNativeActionButtonRefreshes(reason, mode)
    if ABO:IsRestricted() then
        return
    end

    for _, info in ipairs(self:GetActionButtons()) do
        local btn = info and info.frame
        if btn then
            ABO._scheduleNativeButtonRefresh(btn, mode or reason)
        end
    end
end

function ABO._normalizeMacroLabel(seqName)
    local label = tostring(seqName or "")
    label = label:gsub("\r", " "):gsub("\n", " ")
    if #label > 32 then
        label = label:sub(1, 29) .. "..."
    end
    return label
end

function ABO._buttonHasVisibleHotKey(btn)
    local hotkey = ABO._getButtonHotKey(btn)
    if not hotkey then
        return false
    end
    local text = hotkey.GetText and hotkey:GetText() or nil
    return hotkey.IsShown and hotkey:IsShown() and type(text) == "string" and text ~= ""
end

function ABO._getPrimaryKeyTextForButton(btn)
    local keys = ABO._getKeysForButton(btn)
    local key = keys and keys[1]
    if not key then
        return ""
    end
    if GetBindingText then
        local ok, text = pcall(GetBindingText, key, "KEY_")
        if ok and type(text) == "string" and text ~= "" then
            return text
        end
    end
    return tostring(key)
end

function ABO._getPrimaryRawKeyForButton(btn)
    local keys = ABO._getKeysForButton(btn)
    return keys and keys[1] or nil
end

function ABO._pulseOverlayGlow(overlay)
    if not (overlay and overlay._gripPressGlow) then
        return
    end
    overlay._gripPressGlow:Show()
    if C_Timer and C_Timer.After then
        C_Timer.After(0.13, function()
            if overlay and overlay._gripPressGlow then
                overlay._gripPressGlow:Hide()
            end
        end)
    end
end

function ABO._getCurrentStepSpell(seqName, variantIdx)
    local sv = ABO._ensureSV()
    local iconMode = sv and sv.iconMode or "current"
    local details = ABO._resolveStepDetails(seqName, variantIdx, iconMode == "next" and 1 or 0)
    return details and details.spellName or nil
end

function ABO._getCurrentStepSpellIdentifier(seqName, variantIdx)
    local sv = ABO._ensureSV()
    local iconMode = sv and sv.iconMode or "current"
    local details = ABO._resolveStepDetails(seqName, variantIdx, iconMode == "next" and 1 or 0)
    if not details then
        return nil
    end

    -- Public API v3 step snapshots can expose an ID even when no localized spell
    -- name was populated. C_Spell accepts either form, so prefer the stable ID and
    -- fall back to the parsed name used by older GRIP-EMS builds.
    local spellID = details.spellID
    if type(spellID) == "number" and not ABO._isSecretValue(spellID) then
        return spellID
    end
    return details.spellName
end

function ABO._isSecretValue(value)
    if type(value) == "nil" or not issecretvalue then
        return false
    end
    local ok, secret = pcall(issecretvalue, value)
    return ok and secret == true
end

function ABO._coerceSafeBoolean(value)
    local valueType = type(value)
    if valueType == "nil" or ABO._isSecretValue(value) then
        return nil
    end
    if valueType == "boolean" then
        return value
    elseif valueType == "number" then
        return value ~= 0
    end
    return nil
end

function ABO._getSpellDurationObjectCompat(apiName, spellName, ...)
    if not spellName or spellName == "" or not (C_Spell and type(C_Spell[apiName]) == "function") then
        return nil
    end
    local ok, durationObject = pcall(C_Spell[apiName], spellName, ...)
    if ok and durationObject ~= nil then
        return durationObject
    end
    return nil
end

function ABO._getCooldownDurationCompat(spellName, ignoreGCD)
    return ABO._getSpellDurationObjectCompat("GetSpellCooldownDuration", spellName, ignoreGCD and true or false)
end

function ABO._getChargeDurationCompat(spellName)
    return ABO._getSpellDurationObjectCompat("GetSpellChargeDuration", spellName)
end

function ABO._getLossOfControlCooldownDurationCompat(spellName)
    return ABO._getSpellDurationObjectCompat("GetSpellLossOfControlCooldownDuration", spellName)
end

function ABO._getSpellCooldownInfoCompat(spellIdentifier)
    if not spellIdentifier or spellIdentifier == "" or not (C_Spell and C_Spell.GetSpellCooldown) then
        return nil
    end
    local ok, info = pcall(C_Spell.GetSpellCooldown, spellIdentifier)
    return ok and type(info) == "table" and info or nil
end

function ABO._getSpellChargeInfoCompat(spellIdentifier)
    if not spellIdentifier or spellIdentifier == "" or not (C_Spell and C_Spell.GetSpellCharges) then
        return nil
    end
    local ok, info = pcall(C_Spell.GetSpellCharges, spellIdentifier)
    return ok and type(info) == "table" and info or nil
end

function ABO._getSpellLossOfControlInfoCompat(spellIdentifier)
    if not spellIdentifier or spellIdentifier == "" or not (C_Spell and C_Spell.GetSpellLossOfControlCooldownInfo) then
        return nil
    end
    local ok, info = pcall(C_Spell.GetSpellLossOfControlCooldownInfo, spellIdentifier)
    return ok and type(info) == "table" and info or nil
end

function ABO._getSpellCooldownActiveCompat(spellIdentifier, includeGlobalCooldown)
    if not (C_Spell and C_Spell.GetSpellCooldown) then
        return nil
    end
    local info = ABO._getSpellCooldownInfoCompat(spellIdentifier)
    if not info then
        return false
    end
    local active = ABO._coerceSafeBoolean(info.isActive)
    if active == true and not includeGlobalCooldown then
        local isOnGCD = ABO._coerceSafeBoolean(info.isOnGCD)
        if isOnGCD == true then
            return false
        end
    end
    return active
end

function ABO._getSpellChargeActiveCompat(spellIdentifier)
    if not (C_Spell and C_Spell.GetSpellCharges) then
        return nil
    end
    local info = ABO._getSpellChargeInfoCompat(spellIdentifier)
    if not info then
        return false
    end
    return ABO._coerceSafeBoolean(info.isActive)
end

function ABO._getSpellLossOfControlActiveCompat(spellIdentifier)
    if not (C_Spell and C_Spell.GetSpellLossOfControlCooldownInfo) then
        return nil
    end
    local info = ABO._getSpellLossOfControlInfoCompat(spellIdentifier)
    if not info then
        return false
    end

    local active = ABO._coerceSafeBoolean(info.isActive)
    if active ~= true then
        return active
    end

    -- Blizzard exposes this as a non-secret priority decision. Respect it when
    -- available so a shorter loss-of-control timer does not replace a longer
    -- ordinary spell cooldown.
    local shouldReplace = ABO._coerceSafeBoolean(info.shouldReplaceNormalCooldown)
    if shouldReplace ~= nil then
        return shouldReplace
    end
    return true
end

function ABO._getActiveLossOfControlDurationCompat(spellIdentifier)
    local active = ABO._getSpellLossOfControlActiveCompat(spellIdentifier)
    if active == false then
        return nil
    end
    return ABO._getLossOfControlCooldownDurationCompat(spellIdentifier)
end

function ABO._getActiveChargeDurationCompat(spellIdentifier)
    local active = ABO._getSpellChargeActiveCompat(spellIdentifier)
    if active == false then
        return nil
    end
    return ABO._getChargeDurationCompat(spellIdentifier)
end

function ABO._getActiveCooldownDurationCompat(spellIdentifier, includeGlobalCooldown)
    local active = ABO._getSpellCooldownActiveCompat(spellIdentifier, includeGlobalCooldown)
    if active == false then
        return nil
    end
    return ABO._getCooldownDurationCompat(spellIdentifier, not includeGlobalCooldown)
end

function ABO._getActiveGlobalCooldownDurationCompat(spellIdentifier)
    -- Keep the shared GCD separate from the current step's own cooldown. The
    -- current spell API identifies which timer it is exposing through isOnGCD,
    -- allowing a step advance to discard the previous spell's long cooldown and
    -- retain only the short action-bar-wide sweep on the newly displayed icon.
    local info = ABO._getSpellCooldownInfoCompat(spellIdentifier)
    if not info then
        return nil
    end
    if ABO._coerceSafeBoolean(info.isActive) ~= true
        or ABO._coerceSafeBoolean(info.isOnGCD) ~= true then
        return nil
    end
    return ABO._getCooldownDurationCompat(spellIdentifier, false)
end

function ABO._getPreferredCooldownDurationCompat(spellIdentifier, includeGlobalCooldown, globalCooldownProbeSpell)
    -- Current WoW clients return a zero-span DurationObject when a timer is
    -- inactive. A truthiness check alone therefore treats the inactive LoC object
    -- as the winner and clears every sequence swipe. Gate each duration object
    -- through its companion non-secret isActive field before selecting priority.
    local durationObject = ABO._getActiveLossOfControlDurationCompat(spellIdentifier)
    if durationObject then
        return durationObject, "lossOfControl"
    end

    durationObject = ABO._getActiveChargeDurationCompat(spellIdentifier)
    if durationObject then
        return durationObject, "charge"
    end

    -- Spell-specific cooldowns are always queried with the GCD ignored. This
    -- guarantees that the full cooldown belongs to the spell represented by the
    -- currently displayed sequence step rather than to the step that just fired.
    durationObject = ABO._getActiveCooldownDurationCompat(spellIdentifier, false)
    if durationObject then
        return durationObject, "normal"
    end

    -- Only after the current step has no own cooldown do we ask for the shared
    -- global cooldown. The API's non-secret isOnGCD flag prevents a previous
    -- step's longer spell cooldown from being carried over as though it were GCD.
    if includeGlobalCooldown then
        durationObject = ABO._getActiveGlobalCooldownDurationCompat(spellIdentifier)
        if durationObject then
            return durationObject, "global"
        end
    end

    -- A Druid form change starts the global cooldown before the newly selected
    -- sequence spell is always able to report it. The secure form context already
    -- contains the shapeshift spell that caused the transition, so use that spell
    -- as a strictly GCD-only fallback instead of accepting the form spell's own
    -- longer cooldown.
    if includeGlobalCooldown
        and globalCooldownProbeSpell
        and globalCooldownProbeSpell ~= spellIdentifier then
        durationObject = ABO._getActiveGlobalCooldownDurationCompat(globalCooldownProbeSpell)
        if durationObject then
            return durationObject, "global"
        end
    end

    return nil, nil
end

function ABO._getFormGlobalCooldownProbeSpell()
    local contextKey = ABO.GetSecureVisualContextKey and ABO:GetSecureVisualContextKey()
        or (ABO.GetActiveFormContextKey and ABO:GetActiveFormContextKey())
        or nil
    if type(contextKey) == "string" then
        local spellID = tonumber(contextKey:match("^form:spell:(%d+)$"))
        if spellID then
            return spellID
        end
    end

    -- Compatibility fallback for clients whose form context was keyed by name,
    -- form ID, or index rather than by the shapeshift spell ID.
    if ABO._getActiveFormContext then
        local _key, _label, isForm, _index, spellID = ABO._getActiveFormContext()
        if isForm and tonumber(spellID) then
            return tonumber(spellID)
        end
    end
    return nil
end

function ABO._getCooldownCompat(spellName)
    if not spellName or spellName == "" then
        return nil, nil, nil
    end
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, cd = pcall(C_Spell.GetSpellCooldown, spellName)
        if ok and type(cd) == "table" then
            local start = cd.startTime
            if type(start) ~= "number" then
                start = cd.start
            end
            local duration = cd.duration
            local enabled = cd.isEnabled
            if not ABO._isSecretValue(start) and not ABO._isSecretValue(duration) and not ABO._isSecretValue(enabled) then
                if type(start) == "number" and type(duration) == "number" then
                    if enabled == nil then
                        enabled = 1
                    end
                    return start, duration, enabled
                end
            end
            -- A successful modern call can contain secret numeric fields. Do not
            -- retry through the legacy global because it exposes the same data and
            -- can turn a safe visual miss into a forbidden secret-value comparison.
            return nil, nil, nil
        elseif ok and type(cd) == "number" and not ABO._isSecretValue(cd) then
            return cd, 0, 1
        elseif ok then
            return nil, nil, nil
        end
    end
    if GetSpellCooldown then
        local ok, start, duration, enabled = pcall(GetSpellCooldown, spellName)
        if ok
            and not ABO._isSecretValue(start)
            and not ABO._isSecretValue(duration)
            and not ABO._isSecretValue(enabled)
            and type(start) == "number"
            and type(duration) == "number"
        then
            return start, duration, enabled
        end
    end
    return nil, nil, nil
end

function ABO._styleOverlayCooldownLikeActionButton(cooldown)
    if not cooldown then
        return
    end

    -- Match Blizzard's normal action-button cooldown presentation: a dark
    -- circular swipe with no bright leading edge and no completion bling.
    if cooldown.SetDrawSwipe then
        pcall(cooldown.SetDrawSwipe, cooldown, true)
    end
    if cooldown.SetDrawEdge then
        pcall(cooldown.SetDrawEdge, cooldown, false)
    end
    if cooldown.SetDrawBling then
        pcall(cooldown.SetDrawBling, cooldown, false)
    end
    if cooldown.SetSwipeColor then
        pcall(cooldown.SetSwipeColor, cooldown, 0, 0, 0, 0.8)
    end
end

function ABO._anchorOverlayCooldown(overlay, targetIcon)
    if not (overlay and overlay._gripCooldown and targetIcon and overlay._gripCooldown.ClearAllPoints) then
        return
    end

    -- The custom override icon is already inset one pixel from the native icon.
    -- Two more pixels reproduces Blizzard's three-pixel action-button cooldown
    -- inset. Native-icon compatibility paths use the full three-pixel inset.
    local inset = targetIcon == overlay._gripIcon and 2 or 3
    overlay._gripCooldown:ClearAllPoints()
    overlay._gripCooldown:SetPoint("TOPLEFT", targetIcon, "TOPLEFT", inset, -inset)
    overlay._gripCooldown:SetPoint("BOTTOMRIGHT", targetIcon, "BOTTOMRIGHT", -inset, inset)
end

function ABO._clearOverlayCooldown(cooldown)
    if not cooldown then
        return
    end
    if cooldown.Clear then
        pcall(cooldown.Clear, cooldown)
    end
    cooldown:Hide()
end

function ABO._updateOverlayCooldown(overlay, seqName, variantIdx, forceRefresh)
    local sv = ABO._ensureSV()
    if not (overlay and overlay._gripCooldown and sv and sv.showCooldown and overlay._gripVisualActive) then
        if overlay and overlay._gripCooldown then
            overlay._gripCooldown:Hide()
        end
        return
    end
    if ABO.IsActionBarSuspended and ABO:IsActionBarSuspended() then
        overlay._gripCooldown:Hide()
        return
    end

    local now = ABO._now and ABO._now() or 0
    if not forceRefresh
        and overlay._gripLastCooldownRefresh
        and now > 0
        and (now - overlay._gripLastCooldownRefresh) < 0.05 then
        return
    end
    overlay._gripLastCooldownRefresh = now

    local targetIcon = ABO._getOverlayIconTarget(overlay)
    ABO._styleOverlayCooldownLikeActionButton(overlay._gripCooldown)
    ABO._anchorOverlayCooldown(overlay, targetIcon)

    local spellIdentifier = ABO._getCurrentStepSpellIdentifier(seqName, variantIdx)
    local globalCooldownProbeSpell = sv.showGlobalCooldown == true
        and ABO._getFormGlobalCooldownProbeSpell()
        or nil

    -- WoW 12.1 exposes opaque DurationObjects for normal cooldowns, charge
    -- recharges, and loss-of-control cooldowns. Select the most informative
    -- active timer without reading any protected start/duration fields in Lua.
    local durationObject, durationKind = ABO._getPreferredCooldownDurationCompat(
        spellIdentifier,
        sv.showGlobalCooldown == true,
        globalCooldownProbeSpell
    )
    if durationObject and overlay._gripCooldown.SetCooldownFromDurationObject then
        local ok = pcall(
            overlay._gripCooldown.SetCooldownFromDurationObject,
            overlay._gripCooldown,
            durationObject,
            true
        )
        if ok then
            overlay._gripCooldownKind = durationKind
            overlay._gripCooldown:Show()
            return
        end
    end

    -- Compatibility fallback for clients without DurationObject cooldowns. Raw
    -- values are accepted only after every field has been proven non-secret.
    local start, duration, enabled = ABO._getCooldownCompat(spellIdentifier)
    local legacyCooldownKind = "normal"
    if (type(start) ~= "number" or type(duration) ~= "number")
        and globalCooldownProbeSpell
        and globalCooldownProbeSpell ~= spellIdentifier then
        start, duration, enabled = ABO._getCooldownCompat(globalCooldownProbeSpell)
        legacyCooldownKind = "global"
    end
    if type(start) == "number" and type(duration) == "number" then
        local ok = false
        if CooldownFrame_Set then
            ok = pcall(CooldownFrame_Set, overlay._gripCooldown, start, duration, enabled)
        end
        if not ok and overlay._gripCooldown.SetCooldown then
            ok = pcall(overlay._gripCooldown.SetCooldown, overlay._gripCooldown, start, duration)
        end
        if ok then
            overlay._gripCooldownKind = legacyCooldownKind
            overlay._gripCooldown:Show()
            return
        end
    end
    overlay._gripCooldownKind = nil
    ABO._clearOverlayCooldown(overlay._gripCooldown)
end

function ABO._getSpellUsabilityCompat(spellName)
    if not spellName or spellName == "" then
        return nil, nil
    end
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, usableResult, noPowerResult = pcall(C_Spell.IsSpellUsable, spellName)
        if ok then
            -- Current C_Spell returns two booleans. Retain the older table-shaped
            -- compatibility path for transitional clients and test harnesses.
            if type(usableResult) == "table" and not ABO._isSecretValue(usableResult) then
                local info = usableResult
                local usable = ABO._coerceSafeBoolean(info.isUsable)
                local noPower = ABO._coerceSafeBoolean(info.insufficientPower)
                if noPower == nil then
                    noPower = ABO._coerceSafeBoolean(info.notEnoughMana)
                end
                if noPower == nil then
                    noPower = ABO._coerceSafeBoolean(info.noMana)
                end
                return usable, noPower
            end
            return ABO._coerceSafeBoolean(usableResult), ABO._coerceSafeBoolean(noPowerResult)
        end
    end
    if IsUsableSpell then
        local ok, oldUsable, oldNoPower = pcall(IsUsableSpell, spellName)
        if ok then
            return ABO._coerceSafeBoolean(oldUsable), ABO._coerceSafeBoolean(oldNoPower)
        end
    end
    return nil, nil
end

function ABO._getSpellRangeStateCompat(spellName)
    if not spellName or spellName == "" then
        return nil
    end
    if UnitExists and not UnitExists("target") then
        return nil
    end
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, result = pcall(C_Spell.IsSpellInRange, spellName, "target")
        if ok then
            return ABO._coerceSafeBoolean(result)
        end
    end
    if IsSpellInRange then
        local ok, result = pcall(IsSpellInRange, spellName, "target")
        if ok then
            return ABO._coerceSafeBoolean(result)
        end
    end
    return nil
end

function ABO._getNativeButtonIconMask(btn)
    if not btn then
        return nil
    end
    local name = ABO._getButtonName(btn)
    return btn.IconMask
        or btn.iconMask
        or btn.Mask
        or btn.mask
        or (name and (_G[name .. "IconMask"] or _G[name .. "Mask"]))
end

function ABO._applyActionButtonIconMask(icon, btn)
    if not (icon and icon.AddMaskTexture and btn) then
        return
    end

    local mask = ABO._getNativeButtonIconMask(btn)
    if mask and mask ~= icon and not icon._gripABOUsingNativeMask then
        local ok = pcall(icon.AddMaskTexture, icon, mask)
        if ok then
            icon._gripABOUsingNativeMask = true
            return
        end
    end

    -- Fallback: use a slight inset plus normal action-icon texcoords. This lets
    -- the stock button border hide square corners on clients/skins that do not
    -- expose a reusable native IconMask texture.
end

function ABO._anchorRegionToButtonIcon(region, btn, fallbackOwner, inset)
    if not (region and region.ClearAllPoints) then
        return
    end
    inset = tonumber(inset) or 1
    region:ClearAllPoints()
    local nativeIcon = ABO._getButtonIcon(btn)
    if nativeIcon and nativeIcon ~= region then
        region:SetPoint("TOPLEFT", nativeIcon, "TOPLEFT", inset, -inset)
        region:SetPoint("BOTTOMRIGHT", nativeIcon, "BOTTOMRIGHT", -inset, inset)
    elseif fallbackOwner then
        region:SetPoint("TOPLEFT", fallbackOwner, "TOPLEFT", 3 + inset, -3 - inset)
        region:SetPoint("BOTTOMRIGHT", fallbackOwner, "BOTTOMRIGHT", -3 - inset, 3 + inset)
    end
end

function ABO._hideOverlayVisualRegions(overlay)
    if not overlay then
        return
    end
    if overlay._gripIcon then
        overlay._gripIcon:Hide()
    end
    if overlay._gripCooldown then
        overlay._gripCooldown:Hide()
    end
    if overlay._gripName then
        overlay._gripName:Hide()
    end
    if overlay._gripHotKey then
        overlay._gripHotKey:Hide()
    end
    if overlay._gripPressGlow then
        overlay._gripPressGlow:Hide()
    end
end

-- Combat form changes cannot rewrite protected overlay attributes, but their
-- child textures and font strings are safe to update. When the secure Druid
-- matrix switches to a context with no assignment, clear only the visual state
-- so Blizzard's native icon is immediately visible while the preloaded secure
-- key route remains untouched.
function ABO._deactivateOverlayVisualsCombatSafe(overlay)
    if not overlay then
        return
    end

    ABO._hideOverlayVisualRegions(overlay)
    overlay._gripVisualActive = nil
    overlay._gripSeqName = nil
    overlay._gripVariantIdx = nil
    overlay._gripLastIconValue = nil
    overlay._gripLastResolvedIconValue = nil
    overlay._gripLastVisualCacheKey = nil
    overlay._gripLastCooldownRefresh = nil
    overlay._gripCooldownKind = nil
    overlay._gripUsabilityState = nil

    if overlay._gripIcon and overlay._gripIcon.SetDesaturated then
        overlay._gripIcon:SetDesaturated(false)
    end
    if overlay._gripIcon and overlay._gripIcon.SetVertexColor then
        overlay._gripIcon:SetVertexColor(1, 1, 1, 1)
    end
end

function ABO._ensureButtonVisualIcon(overlay, btn)
    if not (overlay and btn and btn.CreateTexture) then
        return nil
    end

    -- Draw the custom icon on the action button below its border art while the
    -- secure overlay remains an input layer only.
    if overlay._gripIcon and overlay._gripIcon.GetParent and overlay._gripIcon:GetParent() ~= btn then
        overlay._gripIcon:Hide()
        overlay._gripIcon = nil
        overlay._gripLastIconValue = nil
    end

    if not overlay._gripIcon then
        local icon = btn:CreateTexture(nil, "ARTWORK")
        if icon.SetDrawLayer then
            pcall(icon.SetDrawLayer, icon, "ARTWORK", -6)
        end
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetAlpha(1)
        icon:Hide()
        overlay._gripIcon = icon
    end

    ABO._applyActionButtonIconMask(overlay._gripIcon, btn)
    ABO._anchorRegionToButtonIcon(overlay._gripIcon, btn, overlay, 1)
    return overlay._gripIcon
end

function ABO._syncOverlayVisualLayer(overlay, btn)
    if not (overlay and btn) then
        return
    end

    local icon = ABO._ensureButtonVisualIcon(overlay, btn)

    if overlay._gripCooldown then
        if overlay._gripCooldown.SetParent and overlay._gripCooldown.GetParent and overlay._gripCooldown:GetParent() ~= btn then
            overlay._gripCooldown:SetParent(btn)
        end
        if overlay._gripCooldown.SetFrameLevel and btn.GetFrameLevel then
            overlay._gripCooldown:SetFrameLevel((btn:GetFrameLevel() or 1) + 2)
        end
        ABO._styleOverlayCooldownLikeActionButton(overlay._gripCooldown)
        ABO._anchorOverlayCooldown(overlay, icon)
    end

    local highlight = overlay.GetHighlightTexture and overlay:GetHighlightTexture() or nil
    if highlight then
        highlight:ClearAllPoints()
        highlight:SetPoint("TOPLEFT", overlay, "TOPLEFT", 3, -3)
        highlight:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -3, 3)
    end
    local pushed = overlay.GetPushedTexture and overlay:GetPushedTexture() or nil
    if pushed then
        pushed:ClearAllPoints()
        pushed:SetPoint("TOPLEFT", overlay, "TOPLEFT", 3, -3)
        pushed:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -3, 3)
    end
    if overlay._gripPressGlow then
        overlay._gripPressGlow:ClearAllPoints()
        overlay._gripPressGlow:SetPoint("TOPLEFT", overlay, "TOPLEFT", 3, -3)
        overlay._gripPressGlow:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -3, 3)
    end
end

ABO._SPECIAL_BAR_VISIBILITY_DRIVER = "[vehicleui][possessbar][overridebar][petbattle] hide; show"

function ABO._ensureOverlayVisibilityDriver(overlay)
    if not overlay or overlay._gripBarVisibilityDriverRegistered then
        return
    end
    if RegisterStateDriver then
        RegisterStateDriver(overlay, "visibility", ABO._SPECIAL_BAR_VISIBILITY_DRIVER)
        overlay._gripBarVisibilityDriverRegistered = true
    end
end

function ABO._removeOverlayVisibilityDriver(overlay)
    if not (overlay and overlay._gripBarVisibilityDriverRegistered) then
        return
    end
    if UnregisterStateDriver then
        pcall(UnregisterStateDriver, overlay, "visibility")
    end
    overlay._gripBarVisibilityDriverRegistered = nil
end

function ABO._getVisualAssignmentForButton(overrides, btnOrName, slot)
    local contextKey = ABO.GetSecureVisualContextKey and ABO:GetSecureVisualContextKey()
        or (ABO.GetActiveFormContextKey and ABO:GetActiveFormContextKey())
        or "normal"
    if ABO._getAssignmentForButtonInContext then
        return ABO._getAssignmentForButtonInContext(overrides, btnOrName, slot, contextKey)
    end
    return ABO._getAssignmentForButton(overrides, btnOrName, slot)
end

function ABO:RestorePreparedOverlayVisualsCombatSafe(reason)
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and sv.enabled and overrides) then
        return false
    end

    -- During combat, trust the secure form/skyriding drivers rather than the
    -- readable action-bar APIs. Once the secure matrix resolves an assignment,
    -- that assignment is authoritative even if Blizzard's action-slot contents
    -- are still transitioning or already populated by a native form ability.
    -- Unsupported special bars still have no prepared context and remain
    -- suspended normally.
    local secureContext = ABO.GetPreparedSecureVisualContextKey and ABO:GetPreparedSecureVisualContextKey() or nil
    if not secureContext and self:IsActionBarSuspended() then
        return false
    end

    local restored = false
    for _, info in ipairs(self:GetActionButtons()) do
        local btn = info and info.frame
        local btnName = info and (info.name or ABO._getButtonName(btn))
        local assignment
        if btn then
            assignment = ABO._getVisualAssignmentForButton(overrides, btn, info.slot)
        end
        local overlay = btnName and self._overlays[btnName] or nil
        local shouldShowAssignment = overlay and assignment and assignment.seqName
        if shouldShowAssignment then
            overlay._gripSeqName = assignment.seqName
            overlay._gripVariantIdx = assignment.variantIdx
            overlay._gripVisualActive = true
            ABO._updateOverlayIconAndLabel(overlay, assignment.seqName, assignment.variantIdx, true)
            if overlay._gripHotKey then
                local parentShowsHotKey = ABO._buttonHasVisibleHotKey(btn)
                local keyText = ABO._getPrimaryKeyTextForButton(btn)
                if parentShowsHotKey or keyText == "" then
                    overlay._gripHotKey:SetText("")
                    overlay._gripHotKey:Hide()
                else
                    overlay._gripHotKey:SetText(keyText)
                    overlay._gripHotKey:Show()
                end
            end
            restored = true
        elseif overlay then
            -- The secure binding matrix has already switched to a native action
            -- or another form context. Remove the previous form's artwork now
            -- instead of leaving it visible until PLAYER_REGEN_ENABLED.
            ABO._deactivateOverlayVisualsCombatSafe(overlay)
        end
    end
    return restored
end

function ABO._getOverlayIconTarget(overlay)
    if overlay and overlay._gripUsesNativeIcon and overlay._gripNativeIcon then
        return overlay._gripNativeIcon
    end
    return overlay and overlay._gripIcon or nil
end

function ABO._updateOverlayUsability(overlay, seqName, variantIdx)
    local icon = ABO._getOverlayIconTarget(overlay)
    if not icon then
        return
    end
    local sv = ABO._ensureSV()
    if not (sv and sv.showUsability) then
        if icon.SetDesaturated then
            icon:SetDesaturated(false)
        end
        if icon.SetVertexColor then
            icon:SetVertexColor(1, 1, 1, 1)
        end
        overlay._gripUsabilityState = nil
        return
    end

    local spellName = ABO._getCurrentStepSpell(seqName, variantIdx)
    local usable, noPower = ABO._getSpellUsabilityCompat(spellName)
    local inRange = ABO._getSpellRangeStateCompat(spellName)
    local dim = sv.dimUnusable and (usable == false or noPower == true)

    if icon.SetDesaturated then
        icon:SetDesaturated(dim and true or false)
    end
    if icon.SetVertexColor then
        if dim then
            icon:SetVertexColor(0.45, 0.45, 0.45, 1)
        elseif sv.showOutOfRangeTint and inRange == false then
            icon:SetVertexColor(1, 0.25, 0.25, 1)
        else
            icon:SetVertexColor(1, 1, 1, 1)
        end
    end

    overlay._gripUsabilityState = {
        spellName = spellName,
        usable = usable,
        noPower = noPower,
        inRange = inRange,
    }
end

function ABO._showOverrideTooltip(frame)
    local sv = ABO._ensureSV()
    if not (sv and sv.showTooltips and GameTooltip) then
        return
    end

    local parent = frame._gripActionButton or frame:GetParent()
    local btnName = parent and parent.GetName and parent:GetName() or nil
    local slot = parent and ABO._getButtonSlot(parent) or nil
    local overrides = ABO._getSlotOverrides(sv, true)
    local assignment = ABO._getVisualAssignmentForButton(overrides, parent, slot)
    if not (assignment and assignment.seqName) then
        return
    end

    local keyText = parent and ABO._getPrimaryKeyTextForButton(parent) or ""
    local current = ABO._resolveStepDetails(assignment.seqName, assignment.variantIdx, 0)
    local nextStep = ABO._resolveStepDetails(assignment.seqName, assignment.variantIdx, 1)

    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:SetText("Actionbar Override", 1, 1, 1)
    GameTooltip:AddLine("Sequence: " .. tostring(assignment.seqName), 0.3, 1, 0.6)
    GameTooltip:AddLine("Profile: " .. tostring(ABO:GetActiveProfileLabel()), 0.75, 0.75, 0.75)
    if ABO.GetActiveFormContextLabel then
        GameTooltip:AddLine("Bar context: " .. tostring(ABO:GetActiveFormContextLabel()), 0.75, 0.75, 0.75)
    end
    if btnName then
        local buttonLine = "Button: " .. tostring(btnName)
        if slot then
            buttonLine = buttonLine .. "  Slot: " .. tostring(slot)
        end
        if keyText and keyText ~= "" then
            buttonLine = buttonLine .. "  Key: " .. tostring(keyText)
        end
        GameTooltip:AddLine(buttonLine, 0.75, 0.75, 0.75)
    end
    if current then
        local line = "Current step: " .. tostring(current.stepIndex)
        if current.stepCount and current.stepCount > 0 then
            line = line .. "/" .. tostring(current.stepCount)
        end
        if current.spellName then
            line = line .. " - " .. tostring(current.spellName)
        end
        GameTooltip:AddLine(line, 1, 0.82, 0)
    end
    if nextStep and nextStep.spellName and (not current or nextStep.spellName ~= current.spellName or nextStep.stepIndex ~= current.stepIndex) then
        GameTooltip:AddLine("Next step: " .. tostring(nextStep.stepIndex) .. " - " .. tostring(nextStep.spellName), 0.8, 0.8, 0.8)
    end
    local status = frame._gripUsabilityState
    if status and status.spellName then
        if status.usable == false or status.noPower then
            GameTooltip:AddLine("Status: not currently usable", 1, 0.25, 0.25)
        elseif status.inRange == false then
            GameTooltip:AddLine("Status: out of range", 1, 0.25, 0.25)
        elseif status.usable == true then
            GameTooltip:AddLine("Status: usable", 0.3, 1, 0.6)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: run sequence", 0.8, 0.8, 0.8)
    if ABO:IsEditModeEnabled() then
        GameTooltip:AddLine("Right-click: change or clear", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Drop a sequence here to assign it.", 0.8, 0.8, 0.8)
    else
        GameTooltip:AddLine("Edit mode is locked.", 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

function ABO._updateOverlayIconAndLabel(overlay, seqName, variantIdx, forceCooldownRefresh)
    if not overlay then
        return
    end
    if not overlay._gripVisualActive or (ABO.IsActionBarSuspended and ABO:IsActionBarSuspended()) then
        ABO._hideOverlayVisualRegions(overlay)
        return
    end
    local visualCacheKey = ABO._makeOverlayVisualCacheKey(seqName, variantIdx)
    local previousVisualCacheKey = overlay._gripLastVisualCacheKey
    local displayedStepChanged = previousVisualCacheKey ~= nil
        and visualCacheKey ~= nil
        and previousVisualCacheKey ~= visualCacheKey
    if displayedStepChanged then
        -- A Cooldown frame keeps rendering its previous DurationObject until it is
        -- explicitly replaced or cleared. Clear it before resolving the new step so
        -- a long cooldown from the spell that just fired cannot remain over the
        -- next sequence icon. Also bypass the 50 ms event-throttle for this semantic
        -- step transition.
        overlay._gripLastCooldownRefresh = nil
        overlay._gripCooldownKind = nil
        if overlay._gripCooldown then
            ABO._clearOverlayCooldown(overlay._gripCooldown)
        end
        forceCooldownRefresh = true
    end
    local iconValue
    if visualCacheKey and overlay._gripLastVisualCacheKey == visualCacheKey and overlay._gripLastResolvedIconValue ~= nil then
        iconValue = overlay._gripLastResolvedIconValue
    else
        iconValue = ABO._resolveSequenceIcon(seqName, variantIdx)
        overlay._gripLastVisualCacheKey = visualCacheKey
        overlay._gripLastResolvedIconValue = iconValue
    end
    local icon = ABO._getOverlayIconTarget(overlay)
    if icon then
        if not ABO._textureValueEquals(overlay._gripLastIconValue, iconValue) then
            icon:SetTexture(iconValue)
            overlay._gripLastIconValue = iconValue
        end
        icon:Show()
    end
    if overlay._gripIcon then
        if overlay._gripUsesNativeIcon then
            overlay._gripIcon:Hide()
        else
            if overlay._gripIcon ~= icon and not ABO._textureValueEquals(overlay._gripLastIconValue, iconValue) then
                overlay._gripIcon:SetTexture(iconValue)
                overlay._gripLastIconValue = iconValue
            end
            overlay._gripIcon:Show()
        end
    end
    if overlay._gripName then
        overlay._gripName:SetText(ABO._normalizeMacroLabel(seqName))
        overlay._gripName:Show()
    end
    ABO._updateOverlayCooldown(overlay, seqName, variantIdx, forceCooldownRefresh)
    ABO._updateOverlayUsability(overlay, seqName, variantIdx)
end

-- Saved Druid form routes are preloaded securely before combat, but the visual
-- overlay for an inactive form may not exist yet after /reload. Prime one
-- dormant overlay per affected action button while out of combat so the secure
-- form switch can reveal its icon immediately during the very first combat.
-- This does not arm an insecure click target or change the currently visible
-- form. The secure form driver receives the per-context target afterward.
function ABO:PrimeDruidFormOverlayVisuals(overrides)
    if self:IsRestricted()
        or not (ABO.IsDruidFormSupportEnabled and ABO:IsDruidFormSupportEnabled())
        or type(overrides) ~= "table" then
        return 0
    end

    local buttons = self:GetActionButtons()
    local primed, count = {}, 0

    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName then
            local storedContext, storedButtonName = ABO._splitAssignmentStorageKey(storageKey)
            local contextKey = assignment.contextKey or storedContext or "normal"
            local buttonName = assignment.buttonName or storedButtonName
            local isDruidBarContext = contextKey == "normal"
                or (type(contextKey) == "string" and contextKey:match("^form:"))
            local isManagedMainButton = ABO._isPrimaryActionButtonName(buttonName)
                or (assignment.slot and ABO._isLikelyFormActionSlot(assignment.slot))

            if isDruidBarContext and isManagedMainButton then
                local info = ABO._findActionButtonInfoForAssignment
                    and ABO._findActionButtonInfoForAssignment(storageKey, assignment, buttons)
                    or nil
                local btn = info and info.frame or (buttonName and _G[buttonName] or nil)
                local btnName = btn and ABO._getButtonName(btn) or nil

                if btn and btnName and not primed[btnName] then
                    primed[btnName] = true
                    local overlay = self:GetOverlay(btn)
                    if overlay and not overlay._gripVisualActive then
                        -- GetOverlay creates the custom icon texture on the real
                        -- action button. Keep the protected click layer hidden but
                        -- mouse-capable so the secure form driver can reveal and arm
                        -- it immediately during combat without a later Lua refresh.
                        overlay:SetAttribute("type", nil)
                        overlay:SetAttribute("type1", nil)
                        overlay:SetAttribute("clickbutton", nil)
                        overlay:SetAttribute("clickbutton1", nil)
                        overlay:SetAttribute("aboMouseRoute", nil)
                        overlay:EnableMouse(true)
                        ABO._hideOverlayVisualRegions(overlay)
                        overlay:Hide()
                        count = count + 1
                    end
                end
            end
        end
    end

    return count
end

-- Secure state snippets receive restricted frame proxies from GetFrameRef().
-- Those proxies are safe for protected Show/Hide calls, but assigning one to a
-- SecureActionButton's clickbutton attribute can leak the proxy into Blizzard's
-- normal click handler. SecureTemplates expects a real Button there and calls
-- delegate:IsForbidden(), so the result is a FrameXML nil-method error. Keep each
-- normal/skyriding delegate on a fixed route button configured by ordinary Lua
-- before combat, and let the secure driver switch visibility only.
function ABO._isSafeSecureClickDelegate(target)
    if not target then
        return false
    end
    local getName = target.GetName
    local isForbidden = target.IsForbidden
    local click = target.Click
    if type(getName) ~= "function" or type(isForbidden) ~= "function" or type(click) ~= "function" then
        return false
    end
    local okName, name = pcall(getName, target)
    local okForbidden, forbidden = pcall(isForbidden, target)
    return okName and type(name) == "string" and name ~= ""
        and okForbidden and not forbidden
end

-- OnMouseUp can assign a sequence before the protected OnClick runs for
-- that same physical release. Mark the release before assignment clears drag state.
local function suppressDragReleaseClick(frame)
    if frame._aboMouseWrapped and frame:GetAttribute("aboMouseRoute")
        and not (InCombatLockdown and InCombatLockdown()) then
        frame:SetAttribute("aboMouseDropRelease", true)
    end
end

function ABO._installSkyridingRouteMouseScripts(route, overlay)
    if not (route and overlay) or route._gripRouteScriptsInstalled then
        return
    end

    route:SetScript("OnMouseDown", function(_, mouseButton)
        if mouseButton == "LeftButton" then
            ABO._pulseOverlayGlow(overlay)
        end
    end)
    route:SetScript("OnMouseUp", function(_, mouseButton)
        local manager = ABO
        local actionButton = route._gripActionButton or overlay._gripActionButton or overlay:GetParent()
        if mouseButton == "LeftButton" and manager and manager:IsDraggingSequence() then
            suppressDragReleaseClick(route)
            manager:DropSequenceOnButton(actionButton)
            return
        end
        if mouseButton == "RightButton" and manager and manager:IsEditModeEnabled() then
            manager:OpenPickerForButton(actionButton)
        elseif mouseButton == "LeftButton" then
            ABO._pulseOverlayGlow(overlay)
        end
    end)
    route:SetScript("OnEnter", function()
        local manager = ABO
        local actionButton = route._gripActionButton or overlay._gripActionButton or overlay:GetParent()
        if manager and manager:IsDraggingSequence() then
            manager:ShowDropTooltip(actionButton)
        else
            route._gripUsabilityState = overlay._gripUsabilityState
            ABO._showOverrideTooltip(route)
        end
    end)
    route:SetScript("OnLeave", function()
        local actionButton = route._gripActionButton or overlay._gripActionButton or overlay:GetParent()
        if ABO._setDropHighlight then
            ABO._setDropHighlight(actionButton, false)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    route._gripRouteScriptsInstalled = true
end


-- This is only the physical mouse route. GRIP remains the one owner of the
-- compiled steps, counter, modifiers, reset and channel logic.
local MOUSE_STEP = "_aboMousePrepareStep"
local MOUSE_PRE = [=[
    local key = self:GetAttribute("aboMouseRoute")
    if button == "LeftButton" then
        local dropRelease = self:GetAttribute("aboMouseDropRelease")
        if dropRelease then
            self:SetAttribute("aboMouseDropRelease", nil)
            -- If no OnClick followed the drop, a fresh press clears the mark
            -- instead of swallowing the next genuine click.
            if not down then return false end
        end
    end
    if not key then
        if not down then return false end
        return
    end
    if down or button ~= "LeftButton" then return false end
    self:SetAttribute("type1", nil)
    self:SetAttribute("macro1", nil)
    self:SetAttribute("macrotext1", nil)
    local target = self:GetFrameRef(key)
    -- GRIP clears type immediately when retiring a button, while our overlay
    -- may not yet have refreshed. Do not prepare or advance retired buttons.
    if not target or target:GetAttribute("type") ~= "macro" then return false end
    target:RunAttribute("_aboMousePrepareStep", button, down)
    if target:GetAttribute("type") ~= "macro" then return false end
    local id = target:GetAttribute("macro")
    local text = target:GetAttribute("macrotext")
    if not id and (not text or text == "") then return false end
    self:SetAttribute("macro1", id)
    self:SetAttribute("macrotext1", text)
    self:SetAttribute("useOnKeyDown", false)
    self:SetAttribute("type1", "macro")
    return nil, "clear"
]=]
local MOUSE_POST = [=[
    self:SetAttribute("type1", nil)
    self:SetAttribute("macro1", nil)
    self:SetAttribute("macrotext1", nil)
    self:SetAttribute("useOnKeyDown", nil)
]=]

function ABO._prepareRetailMouseStep(route, key, target)
    local _, _, _, interface = GetBuildInfo()
    -- This is a Retail click-transport workaround, not a GRIP version check.
    -- Use it only when GRIP exposes a live secure macro target and a click body.
    if not (interface and interface >= 120007 and interface < 130000
        and route and target and route.WrapScript and route.SetFrameRef and route.RegisterForClicks
        and target.SetAttribute and target.GetAttribute and target:GetAttribute("type") == "macro") then
        return false
    end
    local body = target._emsClickBody
    local record = ABO._skyridingClickBodyRecords and ABO._skyridingClickBodyRecords[target]
    if record and target._aboSkyridingBodyPatched then
        body = record.lastPatchedBody or body
    end
    if not body and target.seqName then
        local ems = ABO:GetEMS()
        local entry = ems and ems.Engine and ems.Engine.sequences and ems.Engine.sequences[target.seqName]
        body = entry and entry.button and entry.button._emsClickBody
    end
    if type(body) ~= "string" or not body:find("%S") then return false end
    local step = "local button, down = ...\n" .. body
    if target._aboMouseBody ~= step then
        if not pcall(target.SetAttribute, target, MOUSE_STEP, step) then return false end
        target._aboMouseBody = step
    end
    if not pcall(route.SetFrameRef, route, key, target) then return false end
    if not route._aboMouseWrapped then
        if not pcall(route.RegisterForClicks, route, "AnyDown", "LeftButtonUp") then return false end
        local ok = pcall(route.WrapScript, route, route, "OnClick", MOUSE_PRE, MOUSE_POST)
        if not ok then
            pcall(route.RegisterForClicks, route, "AnyDown")
            return false
        end
        route._aboMouseWrapped = true
    end
    return true
end

function ABO._armMouseRoute(route, target)
    route:SetAttribute("type", nil)
    route:SetAttribute("type1", nil)
    route:SetAttribute("clickbutton", nil)
    route:SetAttribute("clickbutton1", nil)
    route:SetAttribute("aboMouseRoute", nil)
    if ABO._prepareRetailMouseStep(route, "aboMouseDefault", target) then
        route:SetAttribute("aboMouseRoute", "aboMouseDefault")
    else
        route:SetAttribute("type1", "click")
        route:SetAttribute("clickbutton", target)
        route:SetAttribute("clickbutton1", target)
    end
end

function ABO._prepareSkyridingOverlayRouteButton(overlay, contextKey, target)
    if not (overlay and (contextKey == "normal" or contextKey == "skyriding")) then
        return nil
    end

    overlay._gripSkyridingRouteButtons = overlay._gripSkyridingRouteButtons or {}
    local route = overlay._gripSkyridingRouteButtons[contextKey]
    local actionButton = overlay._gripActionButton or (overlay.GetParent and overlay:GetParent())

    if not route and actionButton then
        local overlayName = overlay.GetName and overlay:GetName() or nil
        local routeName = "GRIPEMS_ABO_Route_"
            .. ABO._safeGlobalSuffix(overlayName or ABO._getButtonName(actionButton) or tostring(contextKey))
            .. (contextKey == "skyriding" and "_Skyriding" or "_Normal")
        route = _G[routeName]
            or CreateFrame("Button", routeName, overlay, "SecureActionButtonTemplate,SecureHandlerBaseTemplate")
        overlay._gripSkyridingRouteButtons[contextKey] = route
    end

    if not route then
        return nil
    end

    -- Parent the input route to the visual overlay rather than directly to
    -- the action button. The overlay's existing vehicle/possess/override/pet
    -- visibility driver then suppresses the click route automatically on every
    -- unsupported special bar.
    if route.SetParent then
        route:SetParent(overlay)
    end
    if route.ClearAllPoints and route.SetAllPoints then
        route:ClearAllPoints()
        route:SetAllPoints(overlay)
    end
    if route.SetFrameLevel then
        local overlayLevel = overlay.GetFrameLevel and overlay:GetFrameLevel() or 1
        route:SetFrameLevel((overlayLevel or 1) + 1)
    end
    if not route._aboMouseWrapped then route:RegisterForClicks("AnyDown") end
    route:EnableMouse(true)
    route._gripActionButton = actionButton
    route._gripVisualOverlay = overlay
    ABO._installSkyridingRouteMouseScripts(route, overlay)

    if route.SetHighlightTexture and not route._gripHighlightStyled then
        route:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        route:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
        route._gripHighlightStyled = true
    end

    route:SetAttribute("type", nil)
    route:SetAttribute("type1", nil)
    route:SetAttribute("clickbutton", nil)
    route:SetAttribute("clickbutton1", nil)
    route:SetAttribute("aboMouseRoute", nil)
    route._gripClickTarget = nil
    route:Hide()

    if not ABO._isSafeSecureClickDelegate(target) then
        return nil
    end

    -- This assignment intentionally happens only from ordinary out-of-combat
    -- Lua, so SecureTemplates receives the real GRIP-EMS Button object rather
    -- than a restricted GetFrameRef proxy when the route is clicked.
    ABO._armMouseRoute(route, target)
    route._gripClickTarget = target
    return route
end

function ABO._resetSkyridingOverlayRouteButtons()
    for _, overlay in pairs(ABO._overlays or {}) do
        for _, route in pairs(overlay._gripSkyridingRouteButtons or {}) do
            route:SetAttribute("type", nil)
            route:SetAttribute("type1", nil)
            route:SetAttribute("clickbutton", nil)
            route:SetAttribute("clickbutton1", nil)
            route:SetAttribute("aboMouseRoute", nil)
            route._gripClickTarget = nil
            route:Hide()
        end
    end
end

-- Non-Druid characters do not use the secure form driver, so a normal
-- action-button overlay that has never been shown before combat needs to be
-- created before the skyriding driver receives its frame reference. The driver
-- can then hide it while mounted and reveal it atomically when [mounted] clears.
function ABO:PrimeSkyridingTransitionOverlayVisuals(overrides)
    if self:IsRestricted() or type(overrides) ~= "table" then
        return 0
    end
    if ABO.IsDruidFormSupportEnabled and ABO:IsDruidFormSupportEnabled() then
        -- Druid main-bar overlays are already owned by the form combat driver.
        return 0
    end

    local buttons = self:GetActionButtons()
    local primed, count = {}, 0

    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName then
            local storedContext, storedButtonName = ABO._splitAssignmentStorageKey(storageKey)
            local contextKey = assignment.contextKey or storedContext or "normal"
            local buttonName = assignment.buttonName or storedButtonName
            local managedButton = ABO._isPrimaryActionButtonName(buttonName)
                or (assignment.slot and ABO._isLikelyFormActionSlot(assignment.slot))

            if managedButton and (contextKey == "normal" or contextKey == "skyriding") then
                local info = ABO._findActionButtonInfoForAssignment
                    and ABO._findActionButtonInfoForAssignment(storageKey, assignment, buttons)
                    or nil
                local btn = info and info.frame or (buttonName and _G[buttonName] or nil)
                local btnName = btn and ABO._getButtonName(btn) or nil

                if btn and btnName and not primed[btnName] then
                    primed[btnName] = true
                    local overlay = self:GetOverlay(btn)
                    if overlay then
                        if not overlay._gripVisualActive then
                            ABO._hideOverlayVisualRegions(overlay)
                            overlay:Hide()
                        end
                        count = count + 1
                    end
                end
            end
        end
    end

    return count
end

function ABO:GetOverlay(btn)
    local btnName = ABO._getButtonName(btn)
    if not btnName then
        return nil
    end
    local overlay = self._overlays[btnName]
    if overlay then
        return overlay
    end
    local overlayName = "GRIPEMS_ABO_Overlay_" .. ABO._safeGlobalSuffix(btnName)
    overlay = _G[overlayName]
        or CreateFrame("Button", overlayName, btn, "SecureActionButtonTemplate,SecureHandlerBaseTemplate")
    overlay:SetParent(btn)
    overlay:SetAllPoints(btn)
    overlay:SetFrameLevel((btn:GetFrameLevel() or 1) + 30)
    overlay:RegisterForClicks("AnyDown")
    overlay:EnableMouse(true)

    overlay._gripActionButton = btn

    if overlay.SetHighlightTexture and not overlay._gripHighlightStyled then
        overlay:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        overlay:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
        overlay._gripHighlightStyled = true
    end
    ABO._ensureButtonVisualIcon(overlay, btn)
    if not overlay._gripCooldown then
        local cd = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
        cd:SetFrameLevel((btn:GetFrameLevel() or 1) + 2)
        ABO._styleOverlayCooldownLikeActionButton(cd)
        cd:Hide()
        overlay._gripCooldown = cd
    else
        ABO._styleOverlayCooldownLikeActionButton(overlay._gripCooldown)
    end
    ABO._syncOverlayVisualLayer(overlay, btn)

    if not overlay._gripHotKey then
        local fs = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        fs:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -2, -2)
        fs:SetJustifyH("RIGHT")
        fs:SetText("")
        fs:Hide()
        overlay._gripHotKey = fs
    end
    if not overlay._gripName then
        local fs = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        fs:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", 2, 2)
        fs:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -2, 2)
        fs:SetJustifyH("CENTER")
        fs:SetWordWrap(false)
        fs:SetTextColor(1, 1, 1, 1)
        fs:SetShadowOffset(1, -1)
        fs:SetText("")
        fs:Hide()
        overlay._gripName = fs
    end
    if not overlay._gripPressGlow then
        local glow = overlay:CreateTexture(nil, "OVERLAY")
        glow:SetAllPoints(overlay)
        glow:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
        glow:SetBlendMode("ADD")
        glow:SetAlpha(0.9)
        glow:Hide()
        overlay._gripPressGlow = glow
        ABO._syncOverlayVisualLayer(overlay, btn)
    end
    if not overlay._gripHooked then
        overlay:SetScript("OnMouseDown", function(frame, mouseButton)
            if mouseButton == "LeftButton" then
                ABO._pulseOverlayGlow(frame)
            end
        end)
        overlay:SetScript("OnMouseUp", function(frame, mouseButton)
            local manager = ABO
            if mouseButton == "LeftButton" and manager and manager:IsDraggingSequence() then
                suppressDragReleaseClick(frame)
                manager:DropSequenceOnButton(frame._gripActionButton or frame:GetParent())
                return
            end
            if mouseButton == "RightButton" and manager and manager:IsEditModeEnabled() then
                manager:OpenPickerForButton(frame._gripActionButton or frame:GetParent())
            elseif mouseButton == "LeftButton" then
                ABO._pulseOverlayGlow(frame)
            end
        end)
        overlay:SetScript("OnEnter", function(frame)
            local manager = ABO
            if manager and manager:IsDraggingSequence() then
                manager:ShowDropTooltip(frame._gripActionButton or frame:GetParent())
            else
                ABO._showOverrideTooltip(frame)
            end
        end)
        overlay:SetScript("OnLeave", function(frame)
            if ABO._setDropHighlight then
                ABO._setDropHighlight(frame._gripActionButton or frame:GetParent(), false)
            end
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        overlay._gripHooked = true
    end
    self._overlays[btnName] = overlay
    return overlay
end

-- Capture only right-clicks while editing. Native left clicks pass through the
-- layer unchanged, preserving each action button's configured click timing.
function ABO:RefreshPickerClickLayers()
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    local inCombat = InCombatLockdown and InCombatLockdown()
    if ABO:IsRestricted() then
        if inCombat then
            self._pickerCombatRefreshPending = true
            return -- Secure combat state hides the layers without insecure edits.
        end
        self._pickerCombatRefreshPending = nil
        for _, layer in pairs(self._pickerClickLayers or {}) do
            pcall(layer.SetAttribute, layer, "pickerEnabled", false)
            layer:Hide()
        end
        return
    end
    if not inCombat then
        -- Refresh() reaches this method before the shared PLAYER_REGEN_ENABLED
        -- frame; clear the pending bit so that event does not repeat the scan.
        self._pickerCombatRefreshPending = nil
    end
    self._pickerClickLayers = self._pickerClickLayers or {}
    if not self._pickerCursorEventFrame then
        local events = CreateFrame("Frame", "GRIPEMS_ABO_PickerCursorEvents", UIParent)
        events:RegisterEvent("CURSOR_CHANGED")
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        events:SetScript("OnEvent", function(_, event)
            if not (ABO and ABO.RefreshPickerClickLayers) then
                return
            end
            if event == "PLAYER_REGEN_DISABLED" then
                ABO._pickerCombatRefreshPending = true
            elseif event == "PLAYER_REGEN_ENABLED" then
                -- A preceding full combat-deferred Refresh already refreshes
                -- these layers. Otherwise this shared event handles cases such
                -- as disabling the plugin in combat, where that Refresh is skipped.
                if ABO._pickerCombatRefreshPending then
                    ABO._pickerCombatRefreshPending = nil
                    ABO:RefreshPickerClickLayers()
                end
            elseif ABO.pluginEnabled ~= false then
                ABO:RefreshPickerClickLayers()
            end
        end)
        self._pickerCursorEventFrame = events
    end
    local editing = self.pluginEnabled ~= false and sv.editMode ~= false
    local pickerActive = editing and sv.enabled ~= false and sv.pickerOnRightClick and true or false
    local dragging = editing and sv.dragDropAssignment and self:IsDraggingSequence() and true or false
    local cursorOK, cursorType = true, nil
    if GetCursorInfo then
        cursorOK, cursorType = pcall(GetCursorInfo)
    end
    -- Ordinary spell/item drags must reach the native button's own receiver.
    local nativeDrag = not dragging and (not cursorOK or cursorType ~= nil)
    local enabled = (pickerActive and not nativeDrag) or dragging
    local contextSuspended = self.IsActionBarSuspended and self:IsActionBarSuspended() or false
    local active = {}
    for _, info in ipairs(self:GetActionButtons()) do
        local btn = info.frame
        local name = info.name or ABO._getButtonName(btn)
        if btn and name then
            active[name] = true
            local layer = self._pickerClickLayers[name]
            if not layer then
                local layerName = "GRIPEMS_ABO_PickerClick_" .. ABO._safeGlobalSuffix(name)
                layer = _G[layerName] or CreateFrame("Frame", layerName, UIParent, "SecureHandlerStateTemplate")
                layer:SetAllPoints(btn)
                layer:SetFrameStrata(btn.GetFrameStrata and btn:GetFrameStrata() or "MEDIUM")
                layer:SetFrameLevel((btn:GetFrameLevel() or 1) + 60)
                local mouseEnabledOK = pcall(layer.EnableMouse, layer, true)
                local mouseClickOK = true
                if layer.SetMouseClickEnabled then
                    mouseClickOK = pcall(layer.SetMouseClickEnabled, layer, true)
                end
                layer._gripPickerClickReady = mouseEnabledOK and mouseClickOK
                local mouseMotionOK = true
                if layer.SetMouseMotionEnabled then
                    mouseMotionOK = pcall(layer.SetMouseMotionEnabled, layer, true)
                end
                layer._gripPickerMotionReady = false
                if layer.SetPropagateMouseMotion then
                    layer._gripPickerMotionReady = mouseMotionOK
                        and pcall(layer.SetPropagateMouseMotion, layer, true) or false
                end
                local stateSet = pcall(layer.SetAttribute, layer, "_onstate-aboPicker", [[
                    local actionButton = self:GetFrameRef("actionButton")
                    if newstate == "restricted" or not self:GetAttribute("pickerEnabled")
                        or not actionButton or not actionButton:IsVisible() then
                        self:Hide()
                    else
                        self:Show()
                    end
                ]])
                local stateDriverOK = type(RegisterStateDriver) == "function"
                    and pcall(RegisterStateDriver, layer, "aboPicker",
                        "[combat][vehicleui][possessbar][petbattle] restricted; "
                            .. "[bonusbar:5,mounted] normal; [bonusbar:5,form:3] normal; "
                            .. "[overridebar] restricted; normal")
                layer._gripPickerStateDriverReady = stateSet and stateDriverOK and true or false
                layer:SetScript("OnMouseUp", function(frame, mouseButton)
                    local manager = ABO
                    local target = frame._gripActionButton
                    if not (manager and target) then
                        return
                    end
                    local settings = manager._ensureSV()
                    if mouseButton == "RightButton" and settings and settings.pickerOnRightClick and manager:IsEditModeEnabled() then
                        manager:OpenPickerForButton(target)
                    elseif mouseButton == "LeftButton" and manager:IsDraggingSequence() then
                        manager:DropSequenceOnButton(target)
                    end
                end)
                layer:SetScript("OnEnter", function(frame)
                    local manager = ABO
                    if manager and manager:IsDraggingSequence() then
                        manager:ShowDropTooltip(frame._gripActionButton)
                    end
                end)
                layer:SetScript("OnLeave", function(frame)
                    if ABO._setDropHighlight then
                        ABO._setDropHighlight(frame._gripActionButton, false)
                    end
                    if GameTooltip and ABO:IsDraggingSequence() then
                        GameTooltip:Hide()
                    end
                end)
                layer:SetScript("OnReceiveDrag", function(frame)
                    local manager = ABO
                    if manager and manager:IsDraggingSequence() then
                        manager:DropSequenceOnButton(frame._gripActionButton)
                    end
                end)
                layer._gripActionButton = btn
                layer._gripLayerHooked = true
                if layer.SetFrameRef then
                    layer._gripPickerFrameRefReady = pcall(layer.SetFrameRef, layer, "actionButton", btn)
                else
                    layer._gripPickerFrameRefReady = false
                end
                self._pickerClickLayers[name] = layer
            else
                layer:SetAllPoints(btn)
                layer:SetFrameStrata(btn.GetFrameStrata and btn:GetFrameStrata() or "MEDIUM")
                layer:SetFrameLevel((btn:GetFrameLevel() or 1) + 60)
                layer._gripActionButton = btn
                if layer.SetFrameRef then
                    layer._gripPickerFrameRefReady = pcall(layer.SetFrameRef, layer, "actionButton", btn)
                else
                    layer._gripPickerFrameRefReady = false
                end
            end
            self._pickerVisibilityHooks = self._pickerVisibilityHooks or {}
            if not self._pickerVisibilityHooks[name] and btn.HookScript then
                local function refreshVisibility()
                    if InCombatLockdown and InCombatLockdown() then
                        return
                    end
                    if ABO._pickerVisibilityRefreshQueued then
                        return
                    end
                    ABO._pickerVisibilityRefreshQueued = true
                    local function runVisibilityRefresh()
                        ABO._pickerVisibilityRefreshQueued = nil
                        if not (InCombatLockdown and InCombatLockdown())
                            and ABO and ABO.RefreshPickerClickLayers then
                            ABO:RefreshPickerClickLayers()
                        end
                    end
                    if C_Timer and C_Timer.After then
                        C_Timer.After(0, runVisibilityRefresh)
                    else
                        runVisibilityRefresh()
                    end
                end
                btn:HookScript("OnHide", refreshVisibility)
                btn:HookScript("OnShow", refreshVisibility)
                self._pickerVisibilityHooks[name] = true
            end

            local passThroughOK = false
            if layer.SetPassThroughButtons and layer._gripPickerClickReady
                and layer._gripPickerStateDriverReady and layer._gripPickerFrameRefReady
                and layer._gripPickerMotionReady then
                local passButtons = {}
                if not dragging then
                    passButtons[#passButtons + 1] = "LeftButton"
                end
                if not pickerActive and not dragging then
                    passButtons[#passButtons + 1] = "RightButton"
                end
                passButtons[#passButtons + 1] = "MiddleButton"
                passButtons[#passButtons + 1] = "Button4"
                passButtons[#passButtons + 1] = "Button5"
                local ok = pcall(layer.SetPassThroughButtons, layer, unpackValues(passButtons))
                passThroughOK = ok
            end
            local buttonVisible = not btn.IsVisible or btn:IsVisible()
            local layerEnabled = enabled and passThroughOK and not contextSuspended
            local pickerAttrOK = pcall(layer.SetAttribute, layer,
                "pickerEnabled", layerEnabled)
            local showLayer = layerEnabled and pickerAttrOK and buttonVisible
            if showLayer then
                layer:Show()
            else
                layer:Hide()
                if pickerActive and not dragging and buttonVisible and not contextSuspended
                    and not (passThroughOK and pickerAttrOK) and not self._pickerPassThroughWarning then
                    self._pickerPassThroughWarning = true
                    ABO:PrintMessage("Right-click assignment is unavailable on one or more action bars because this client cannot safely pass click and hover input through.")
                end
            end
        end
    end
    for name, layer in pairs(self._pickerClickLayers) do
        if not active[name] then
            pcall(layer.SetAttribute, layer, "pickerEnabled", false)
            layer:Hide()
        end
    end
    if not self._pickerDisableHooked and hooksecurefunc and type(self.OnPluginDisable) == "function" then
        hooksecurefunc(self, "OnPluginDisable", function()
            if ABO and ABO:IsRestricted() then
                -- The secure combat state already hides every layer. The
                -- shared event frame refreshes the registry after combat.
            elseif ABO and ABO.RefreshPickerClickLayers then
                ABO:RefreshPickerClickLayers()
            end
        end)
        self._pickerDisableHooked = true
    end
end

function ABO:SetPickerClickLayersDragging()
    if ABO:IsRestricted() then return end
    self:RefreshPickerClickLayers()
end

function ABO:HideOverlay(btnOrName)
    local btnName = type(btnOrName) == "string" and btnOrName or ABO._getButtonName(btnOrName)
    local overlay = btnName and self._overlays[btnName]
    if overlay then
        ABO._removeOverlayVisibilityDriver(overlay)
        overlay._gripVisualActive = nil
        overlay:SetAttribute("type", nil)
        overlay:SetAttribute("type1", nil)
        overlay:SetAttribute("clickbutton", nil)
        overlay:SetAttribute("clickbutton1", nil)
        overlay:SetAttribute("aboMouseRoute", nil)
        overlay:EnableMouse(true)
        if overlay._gripIcon then
            overlay._gripIcon:Hide()
        end
        overlay._gripLastIconValue = nil
        overlay._gripLastResolvedIconValue = nil
        overlay._gripLastVisualCacheKey = nil
        overlay._gripLastCooldownRefresh = nil
        overlay._gripCooldownKind = nil
        if overlay._gripCooldown then
            ABO._clearOverlayCooldown(overlay._gripCooldown)
        end
        if overlay._gripHotKey then
            overlay._gripHotKey:SetText("")
            overlay._gripHotKey:Hide()
        end
        if overlay._gripName then
            overlay._gripName:SetText("")
            overlay._gripName:Hide()
        end
        if overlay._gripPressGlow then
            overlay._gripPressGlow:Hide()
        end
        local icon = ABO._getOverlayIconTarget(overlay)
        if icon and icon.SetDesaturated then
            icon:SetDesaturated(false)
        end
        if icon and icon.SetVertexColor then
            icon:SetVertexColor(1, 1, 1, 1)
        end
        if overlay._gripIcon and overlay._gripIcon.SetDesaturated then
            overlay._gripIcon:SetDesaturated(false)
        end
        if overlay._gripIcon and overlay._gripIcon.SetVertexColor then
            overlay._gripIcon:SetVertexColor(1, 1, 1, 1)
        end
        overlay._gripUsesNativeIcon = nil
        overlay._gripNativeIcon = nil
        overlay._gripUsabilityState = nil
        overlay:Hide()
    end
end

function ABO:UpdateOverlay(btn, assignment)
    local btnName = ABO._getButtonName(btn)
    if not (btnName and assignment and assignment.seqName) then
        self:HideOverlay(btn)
        return
    end
    local assignmentContext = assignment.contextKey or "normal"
    if assignmentContext ~= "skyriding"
        and not ABO._isButtonEmpty(btn)
        and not ABO._isVisualGraceActive(btnName) then
        self:HideOverlay(btn)
        return
    end
    local target = ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx)
    if not target then
        self:HideOverlay(btn)
        return
    end

    local overlay = self:GetOverlay(btn)
    if not overlay then
        return
    end
    overlay:SetAttribute("type", nil)
    ABO._armMouseRoute(overlay, target)
    overlay:EnableMouse(true)
    ABO._ensureOverlayVisibilityDriver(overlay)
    overlay._gripSeqName = assignment.seqName
    overlay._gripVariantIdx = assignment.variantIdx
    overlay._gripVisualActive = true
    ABO._syncOverlayVisualLayer(overlay, btn)

    -- Keep the GRIP visual on its own addon texture below the native border;
    -- the secure overlay remains an input layer only.
    overlay._gripUsesNativeIcon = false
    overlay._gripNativeIcon = nil
    if overlay._gripIcon then
        overlay._gripIcon:Show()
    end
    ABO._updateOverlayIconAndLabel(overlay, assignment.seqName, assignment.variantIdx)
    if overlay._gripHotKey then
        local parentShowsHotKey = ABO._buttonHasVisibleHotKey(btn)
        local keyText = ABO._getPrimaryKeyTextForButton(btn)
        if parentShowsHotKey or keyText == "" then
            overlay._gripHotKey:SetText("")
            overlay._gripHotKey:Hide()
        else
            overlay._gripHotKey:SetText(keyText)
            overlay._gripHotKey:Show()
        end
    end
    overlay:SetFrameLevel((btn:GetFrameLevel() or 1) + 30)
    overlay:Show()
end

function ABO:RefreshAssignedSequenceVisuals(seqName, pulse)
    if ABO.IsActionBarSuspended and ABO:IsActionBarSuspended() then
        for _, overlay in pairs(self._overlays or {}) do
            ABO._hideOverlayVisualRegions(overlay)
        end
        return
    end
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not overrides then
        return
    end
    for btnName, overlay in pairs(self._overlays) do
        local btn = overlay and overlay._gripActionButton or _G[btnName]
        local assignment = ABO._getVisualAssignmentForButton(overrides, btn or btnName, btn and ABO._getButtonSlot(btn) or nil)
        if assignment and assignment.seqName and overlay._gripVisualActive and (not seqName or assignment.seqName == seqName) then
            if overlay._gripActionButton then
                ABO._syncOverlayVisualLayer(overlay, overlay._gripActionButton)
            end
            ABO._updateOverlayIconAndLabel(overlay, assignment.seqName, assignment.variantIdx)
            if pulse then
                ABO._pulseOverlayGlow(overlay)
            end
        end
    end
end

