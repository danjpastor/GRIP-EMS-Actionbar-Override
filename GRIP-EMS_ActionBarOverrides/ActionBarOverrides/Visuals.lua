local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local D = GRIPEMS and GRIPEMS.Defaults or {}
local L = LibStub("AceLocale-3.0"):GetLocale("GRIP-EMS", true)
local ABO = NS.ActionBarOverrides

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

function ABO._isSpecialBarReleaseMode(mode)
    return mode == "bar-enter"
        or mode == "suspended"
        or mode == "bar-enter-final"
        or mode == "bar-enter-release"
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

function ABO._scheduleButtonOverrideVisualRelease(btn, mode)
    if not (btn and btn.GetName) then
        return
    end

    -- Actionbar transition events can fire in a burst while entering skyriding.
    -- Queue only one native visual release per button for that burst. Releasing
    -- and repainting multiple times is what made the skyriding icon flicker.
    if btn._gripABOReleasePending then
        return
    end

    btn._gripABOReleasePending = true
    btn._gripABOReleaseToken = (btn._gripABOReleaseToken or 0) + 1
    local token = btn._gripABOReleaseToken

    local function releaseAndRefresh()
        if btn._gripABOReleaseToken ~= token then
            return
        end
        btn._gripABOReleasePending = nil
        if ABO:IsRestricted() then
            return
        end
        if btn._gripABOVisualActive then
            ABO._clearButtonOverrideVisual(btn, mode or "bar-enter-release")
        end
    end

    if C_Timer and C_Timer.After then
        -- Hide the click overlay immediately, but delay native texture release
        -- until Blizzard has likely painted the skyriding action. The release
        -- itself is non-destructive if Blizzard already replaced our texture.
        C_Timer.After(0.22, releaseAndRefresh)
    else
        releaseAndRefresh()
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

function ABO._copyTextureCoords(tex)
    if not (tex and tex.GetTexCoord) then
        return nil
    end
    local coords = { tex:GetTexCoord() }
    if #coords == 0 then
        return nil
    end
    return coords
end

function ABO._applyTextureCoords(tex, coords)
    if not (tex and tex.SetTexCoord and type(coords) == "table") then
        return
    end
    if #coords >= 8 then
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4], coords[5], coords[6], coords[7], coords[8])
    elseif #coords >= 4 then
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    end
end

function ABO._clearButtonOverrideVisual(btn, refreshMode)
    if not (btn and btn._gripABOVisualActive) then
        return false
    end

    local specialRelease = ABO._isSpecialBarReleaseMode(refreshMode)
    local touchedNativeTexture = false
    local icon = ABO._getButtonIcon(btn)

    if icon then
        local currentTexture = icon.GetTexture and icon:GetTexture() or nil
        local appliedTexture = btn._gripABOAppliedTexture
        local nativeAlreadyRepainted = specialRelease
            and appliedTexture ~= nil
            and currentTexture ~= nil
            and not ABO._textureValueEquals(currentTexture, appliedTexture)

        if not nativeAlreadyRepainted then
            -- Normal cleanup restores the texture that existed before ABO drew
            -- its sequence icon. On special-bar entry, this is only safe while
            -- the icon is still the ABO texture; otherwise we would overwrite
            -- Blizzard's freshly-painted skyriding icon and cause flicker.
            if btn._gripABOOldTexture ~= nil then
                icon:SetTexture(btn._gripABOOldTexture)
            else
                icon:SetTexture(nil)
            end
            if btn._gripABOOldAlpha ~= nil and icon.SetAlpha then
                icon:SetAlpha(btn._gripABOOldAlpha)
            end
            if btn._gripABOOldVertexColor and icon.SetVertexColor then
                icon:SetVertexColor(btn._gripABOOldVertexColor[1], btn._gripABOOldVertexColor[2], btn._gripABOOldVertexColor[3], btn._gripABOOldVertexColor[4])
            end
            ABO._applyTextureCoords(icon, btn._gripABOOldTexCoord)
            if btn._gripABOOldShown then
                icon:Show()
            else
                icon:Hide()
            end
            touchedNativeTexture = true
        end
    end

    btn._gripABOVisualActive = nil
    btn._gripABOOldTexture = nil
    btn._gripABOOldAlpha = nil
    btn._gripABOOldVertexColor = nil
    btn._gripABOOldTexCoord = nil
    btn._gripABOOldShown = nil
    btn._gripABOAppliedTexture = nil

    -- Do not repaint on special-bar entry if Blizzard has already replaced our
    -- texture. That is the path that was producing repeated skyriding flashes.
    if refreshMode ~= false and (not specialRelease or touchedNativeTexture) then
        ABO._scheduleNativeButtonRefresh(btn, refreshMode)
    end

    return touchedNativeTexture
end

function ABO._applyButtonOverrideVisual(btn, seqName)
    local icon = ABO._getButtonIcon(btn)
    if not icon then
        return false
    end
    -- Cancel any delayed skyriding/override-bar cleanup that was queued while
    -- the button was suspended. Otherwise a late cleanup can clear the restored
    -- GRIP icon after returning to the normal action bar.
    btn._gripABOReleasePending = nil
    btn._gripABOReleaseToken = (btn._gripABOReleaseToken or 0) + 1
    if not btn._gripABOVisualActive then
        btn._gripABOOldTexture = icon.GetTexture and icon:GetTexture() or nil
        btn._gripABOOldAlpha = icon.GetAlpha and icon:GetAlpha() or nil
        if icon.GetVertexColor then
            btn._gripABOOldVertexColor = { icon:GetVertexColor() }
        end
        btn._gripABOOldTexCoord = ABO._copyTextureCoords(icon)
        btn._gripABOOldShown = icon.IsShown and icon:IsShown() or false
        btn._gripABOVisualActive = true
    end
    local overrideTexture = ABO._resolveSequenceIcon(seqName, nil)
    btn._gripABOAppliedTexture = overrideTexture
    icon:SetTexture(overrideTexture)
    if icon.SetTexCoord then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    if icon.SetAlpha then
        icon:SetAlpha(1)
    end
    if icon.SetVertexColor then
        icon:SetVertexColor(1, 1, 1, 1)
    end
    icon:Show()
    return true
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

function ABO._getPreferredCooldownDurationCompat(spellName, includeGlobalCooldown)
    -- Loss-of-control shading is the highest-priority visual. Charge recharge is
    -- more useful than a normal/GCD swipe while a charge is actively rebuilding.
    -- Each API returns an opaque LuaDurationObject only while that timer is active,
    -- so priority can be selected without inspecting protected numeric values.
    local durationObject = ABO._getLossOfControlCooldownDurationCompat(spellName)
    if durationObject then
        return durationObject, "lossOfControl"
    end

    durationObject = ABO._getChargeDurationCompat(spellName)
    if durationObject then
        return durationObject, "charge"
    end

    durationObject = ABO._getCooldownDurationCompat(spellName, not includeGlobalCooldown)
    if durationObject then
        return durationObject, "normal"
    end

    return nil, nil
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

function ABO._clearOverlayCooldown(cooldown)
    if not cooldown then
        return
    end
    if cooldown.Clear then
        pcall(cooldown.Clear, cooldown)
    end
    cooldown:Hide()
end

function ABO._updateOverlayCooldown(overlay, seqName, variantIdx)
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
    if overlay._gripLastCooldownRefresh and now > 0 and (now - overlay._gripLastCooldownRefresh) < 0.05 then
        return
    end
    overlay._gripLastCooldownRefresh = now

    local targetIcon = ABO._getOverlayIconTarget(overlay)
    if targetIcon and overlay._gripCooldown.ClearAllPoints then
        overlay._gripCooldown:ClearAllPoints()
        overlay._gripCooldown:SetPoint("TOPLEFT", targetIcon, "TOPLEFT", 0, 0)
        overlay._gripCooldown:SetPoint("BOTTOMRIGHT", targetIcon, "BOTTOMRIGHT", 0, 0)
    end

    local spellName = ABO._getCurrentStepSpell(seqName, variantIdx)

    -- WoW 12.1 exposes opaque DurationObjects for normal cooldowns, charge
    -- recharges, and loss-of-control cooldowns. Select the most informative
    -- active timer without reading any protected start/duration fields in Lua.
    local durationObject, durationKind = ABO._getPreferredCooldownDurationCompat(
        spellName,
        sv.showGlobalCooldown == true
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
    local start, duration, enabled = ABO._getCooldownCompat(spellName)
    if type(start) == "number" and type(duration) == "number" then
        local ok = false
        if CooldownFrame_Set then
            ok = pcall(CooldownFrame_Set, overlay._gripCooldown, start, duration, enabled)
        end
        if not ok and overlay._gripCooldown.SetCooldown then
            ok = pcall(overlay._gripCooldown.SetCooldown, overlay._gripCooldown, start, duration)
        end
        if ok then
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

function ABO._ensureButtonVisualIcon(overlay, btn)
    if not (overlay and btn and btn.CreateTexture) then
        return nil
    end

    -- 1.0.2 drew the icon on the secure click overlay. That kept the native
    -- empty-slot texture untouched, but the overlay frame sits above the action
    -- button border on some button skins/spec bars. Keep the secure overlay for
    -- input only and draw the custom icon as a normal texture on the action
    -- button itself, below border/normal textures.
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
        if icon then
            overlay._gripCooldown:ClearAllPoints()
            overlay._gripCooldown:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
            overlay._gripCooldown:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
        end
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

ABO._SPECIAL_BAR_VISIBILITY_DRIVER = "[vehicleui][possessbar][overridebar][petbattle] hide; [bonusbar:5,mounted] hide; [bonusbar:5,form:3] hide; show"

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

function ABO:RestorePreparedOverlayVisualsCombatSafe(reason)
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and sv.enabled and overrides) then
        return false
    end
    if self:IsActionBarSuspended() then
        return false
    end

    local restored = false
    for _, info in ipairs(self:GetActionButtons()) do
        local btn = info and info.frame
        local btnName = info and (info.name or ABO._getButtonName(btn))
        local assignment = btn and ABO._getAssignmentForButton(overrides, btn, info.slot) or nil
        local overlay = btnName and self._overlays[btnName] or nil
        if overlay and assignment and assignment.seqName and ABO._isButtonEmpty(btn) then
            overlay._gripSeqName = assignment.seqName
            overlay._gripVariantIdx = assignment.variantIdx
            overlay._gripVisualActive = true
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
            restored = true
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
    local assignment = ABO._getAssignmentForButton(overrides, parent, slot)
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

function ABO._updateOverlayIconAndLabel(overlay, seqName, variantIdx)
    if not overlay then
        return
    end
    if not overlay._gripVisualActive or (ABO.IsActionBarSuspended and ABO:IsActionBarSuspended()) then
        ABO._hideOverlayVisualRegions(overlay)
        return
    end
    local visualCacheKey = ABO._makeOverlayVisualCacheKey(seqName, variantIdx)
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
    ABO._updateOverlayCooldown(overlay, seqName, variantIdx)
    ABO._updateOverlayUsability(overlay, seqName, variantIdx)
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
        or CreateFrame("Button", overlayName, btn, "SecureActionButtonTemplate")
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
        cd:Hide()
        overlay._gripCooldown = cd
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

function ABO:HideOverlay(btnOrName, nativeRefreshMode)
    local btnName = type(btnOrName) == "string" and btnOrName or ABO._getButtonName(btnOrName)
    local overlay = btnName and self._overlays[btnName]
    local parentButton = type(btnOrName) == "string" and overlay and overlay._gripActionButton or btnOrName
    if overlay then
        ABO._removeOverlayVisibilityDriver(overlay)
        overlay._gripVisualActive = nil
        overlay:SetAttribute("type", nil)
        overlay:SetAttribute("type1", nil)
        overlay:SetAttribute("clickbutton", nil)
        overlay:SetAttribute("clickbutton1", nil)
        if overlay._gripIcon then
            overlay._gripIcon:Hide()
        end
        overlay._gripLastIconValue = nil
        overlay._gripLastResolvedIconValue = nil
        overlay._gripLastVisualCacheKey = nil
        if overlay._gripCooldown then
            overlay._gripCooldown:Hide()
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
    if nativeRefreshMode == "bar-enter" or nativeRefreshMode == "suspended" then
        ABO._scheduleButtonOverrideVisualRelease(parentButton, nativeRefreshMode)
    else
        ABO._clearButtonOverrideVisual(parentButton, nativeRefreshMode)
    end
end

function ABO:UpdateOverlay(btn, assignment)
    local btnName = ABO._getButtonName(btn)
    if not (btnName and assignment and assignment.seqName) then
        self:HideOverlay(btn)
        return
    end
    if not ABO._isButtonEmpty(btn) and not ABO._isVisualGraceActive(btnName) then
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
    overlay:SetAttribute("type1", "click")
    overlay:SetAttribute("clickbutton", target)
    overlay:SetAttribute("clickbutton1", target)
    overlay._gripSeqName = assignment.seqName
    overlay._gripVariantIdx = assignment.variantIdx
    overlay._gripVisualActive = true
    ABO._ensureOverlayVisibilityDriver(overlay)
    ABO._syncOverlayVisualLayer(overlay, btn)

    -- Keep the GRIP visual on its own addon texture instead of writing it onto
    -- Blizzard's native action button icon. The texture is parented to the real
    -- action button below border art, while the secure overlay remains a click
    -- layer only. This prevents empty-slot repaint flicker and avoids drawing
    -- the custom icon over button borders.
    if btn._gripABOVisualActive then
        ABO._clearButtonOverrideVisual(btn, false)
    end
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
        local assignment = ABO._getAssignmentForButton(overrides, btn or btnName, btn and ABO._getButtonSlot(btn) or nil)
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

function ABO:OnStepAdvanced(_, seqName)
    self:RefreshAssignedSequenceVisuals(seqName, true)
end
