local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local D = GRIPEMS and GRIPEMS.Defaults or {}
local L = LibStub("AceLocale-3.0"):GetLocale("GRIP-EMS", true)
local ABO = NS.ActionBarOverrides

function ABO._getNativeBindingActionForKey(key)
    if not (GetBindingAction and type(key) == "string" and key ~= "") then
        return nil
    end
    local ok, command = pcall(GetBindingAction, key, false)
    if ok and type(command) == "string" and command ~= "" then
        return command
    end
    return nil
end

function ABO._writeSkyridePassMatrix(list)
    local driver = ABO:EnsureSkyridePassDriver()
    driver:SetAttribute("passcount", #list)
    for i, entry in ipairs(list) do
        driver:SetAttribute("passkey" .. i, entry.key)
        driver:SetAttribute("passcommand" .. i, ABO._getNativeBindingActionForKey(entry.key))
    end
end

function ABO._writeMatrixToDriver(list)
    local driver = ABO:EnsureDriver()
    driver:SetAttribute("bindcount", #list)
    for i, entry in ipairs(list) do
        driver:SetAttribute("bindkey" .. i, entry.key)
        SecureHandlerSetFrameRef(driver, "bindtarget" .. i, entry.target)
    end
    ABO._writeSkyridePassMatrix(list)
end

ABO._FORM_COMBAT_TOKENS = { "normal", "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "f10" }

local function GetFormInfoForCombatRouting(index)
    if not GetShapeshiftFormInfo then
        return nil, nil
    end

    local ok, v1, v2, v3, v4, v5 = pcall(GetShapeshiftFormInfo, index)
    if not ok then
        return nil, nil
    end

    local values = { v1, v2, v3, v4, v5 }
    local name, spellID
    for _, value in ipairs(values) do
        if type(value) == "string" and value ~= "" and not value:match("^Interface") and value ~= "true" and value ~= "false" then
            name = value
        end
    end

    if type(v5) == "number" then
        spellID = v5
    elseif type(v4) == "number" and type(v2) == "boolean" then
        spellID = v4
    end

    return name, tonumber(spellID)
end

function ABO:BuildFormCombatMatrices()
    local matrices, seen = {}, {}
    for _, token in ipairs(ABO._FORM_COMBAT_TOKENS) do
        matrices[token] = {}
        seen[token] = {}
    end

    local sv = ABO._ensureSV()
    if not (sv and sv.enabled and ABO.IsDruidFormSupportEnabled and ABO:IsDruidFormSupportEnabled()) then
        return matrices
    end

    local overrides = ABO._getSlotOverrides(sv, true) or {}
    local explicit = sv.respectExplicitKeybinds and ABO._getExplicitKeybinds() or {}
    local d = ABO:GetDefaults()
    local contextToToken, labelToToken = {}, {}
    local managedKeys = {}

    local formCount = 0
    if GetNumShapeshiftForms then
        local ok, count = pcall(GetNumShapeshiftForms)
        if ok then
            formCount = math.min(tonumber(count) or 0, 10)
        end
    end

    for index = 1, formCount do
        local name, spellID = GetFormInfoForCombatRouting(index)
        local token = "f" .. tostring(index)
        contextToToken["form:index:" .. tostring(index)] = token
        if spellID then
            contextToToken["form:spell:" .. tostring(spellID)] = token
        end
        if name and name ~= "" then
            contextToToken["form:name:" .. tostring(name):gsub("[%c:]", "_")] = token
            labelToToken[name:lower()] = token
        end
    end

    local function resolveToken(storageKey, assignment)
        local contextKey, buttonName = ABO._splitAssignmentStorageKey(storageKey)
        buttonName = assignment.buttonName or buttonName
        local managedButton = ABO._isPrimaryActionButtonName(buttonName)
            or (assignment.slot and ABO._isLikelyFormActionSlot(assignment.slot))
        if not managedButton then
            return nil, buttonName
        end
        if not contextKey then
            return "normal", buttonName
        end

        local token = contextToToken[contextKey]
        if not token then
            local index = tonumber(contextKey:match("^form:index:(%d+)$"))
            if index and index >= 1 and index <= formCount then
                token = "f" .. tostring(index)
            end
        end
        if not token then
            local label = ABO._getContextLabelForAssignment and ABO._getContextLabelForAssignment(storageKey, assignment)
                or assignment.contextLabel
            if type(label) == "string" then
                token = labelToToken[label:lower()]
            end
        end
        return token, buttonName
    end

    local activeButtons = ABO:GetActionButtons()

    local function getKeys(storageKey, buttonName, assignment)
        -- Prefer the current provider's equivalent button. The original frame
        -- may still exist hidden after switching action-bar addons, but its
        -- binding command may no longer be the active click route.
        local info = ABO._findActionButtonInfoForAssignment
            and ABO._findActionButtonInfoForAssignment(storageKey, assignment, activeButtons)
            or nil
        local btn = info and info.frame or (buttonName and _G[buttonName] or nil)
        local keys = btn and ABO._getKeysForButton(btn) or {}
        if #keys == 0 and assignment.keybind then
            keys = { assignment.keybind }
        end
        return keys
    end

    local function addClick(token, key, target, assignment)
        if not (token and matrices[token] and key and target and target.GetName) then
            return
        end
        if explicit[key] or seen[token][key] then
            return
        end
        seen[token][key] = true
        managedKeys[key] = true
        matrices[token][#matrices[token] + 1] = {
            key = key,
            mode = "click",
            target = target,
            seqName = assignment.seqName,
            slot = assignment.slot,
        }
    end

    -- Preload only saved form-sensitive direct assignments. Inactive forms are
    -- resolved from their saved context key and saved action slot; the currently
    -- visible form page is never consulted, so one form cannot erase another.
    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName then
            local token, buttonName = resolveToken(storageKey, assignment)
            if token and matrices[token] then
                local keys = getKeys(storageKey, buttonName, assignment)
                for _, key in ipairs(keys) do
                    if key and not explicit[key] then
                        managedKeys[key] = true
                    end
                end

                -- Saved form assignments were already validated in their own
                -- form context when created. Do not re-check an inactive form
                -- against the currently visible action page here; doing so can
                -- silently omit its secure combat route from the preload matrix.
                if assignment.variantIdx then
                        local target = ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx)
                        if target then
                            for _, key in ipairs(keys) do
                                addClick(token, key, target, assignment)
                            end
                        end
                    else
                        local buttons = ABO._getVariantButtonMap(assignment.seqName)
                        if buttons.plain then
                            for _, key in ipairs(keys) do
                                addClick(token, key, buttons.plain, assignment)
                            end
                        end
                        if sv.includeVariants then
                            for _, mod in ipairs(d.VARIANT_MODIFIERS or {}) do
                                local target = buttons[mod]
                                local prefix = d.VARIANT_MODIFIER_PREFIX and d.VARIANT_MODIFIER_PREFIX[mod]
                                if target and prefix then
                                    for _, key in ipairs(keys) do
                                        addClick(token, prefix .. key, target, assignment)
                                    end
                                end
                            end
                        end
                    end
            end
        end
    end

    -- If a key is managed by any Druid form context but the active combat form
    -- has no ABO assignment for it, claim that key with its native binding. This
    -- prevents the low-priority 1.0.33 binding from leaking the previous form's
    -- sequence into an unassigned form while still allowing native actions.
    for _, token in ipairs(ABO._FORM_COMBAT_TOKENS) do
        for key in pairs(managedKeys) do
            if not seen[token][key] then
                seen[token][key] = true
                matrices[token][#matrices[token] + 1] = {
                    key = key,
                    mode = "command",
                    command = ABO._getNativeBindingActionForKey(key),
                }
            end
        end
    end

    return matrices
end

function ABO._writeFormCombatMatricesToDriver(matrices)
    local driver = ABO:EnsureFormCombatDriver()
    for _, token in ipairs(ABO._FORM_COMBAT_TOKENS) do
        local list = matrices[token] or {}
        driver:SetAttribute("formbindcount_" .. token, #list)
        for i, entry in ipairs(list) do
            driver:SetAttribute("formbindkey_" .. token .. "_" .. i, entry.key)
            driver:SetAttribute("formbindmode_" .. token .. "_" .. i, entry.mode)
            if entry.mode == "click" then
                SecureHandlerSetFrameRef(driver, "formbindtarget_" .. token .. "_" .. i, entry.target)
                driver:SetAttribute("formbindcommand_" .. token .. "_" .. i, nil)
            else
                driver:SetAttribute("formbindcommand_" .. token .. "_" .. i, entry.command)
            end
        end
    end
    ABO._lastFormCombatMatrices = matrices
end

function ABO._setSkyridePassForce(active)
    local driver = ABO:EnsureSkyridePassDriver()
    if active then
        local mounted = false
        if IsMounted then
            local ok, value = pcall(IsMounted)
            mounted = ok and value and true or false
        end
        driver:SetAttribute("mountedforce", mounted and "1" or nil)
        driver:SetAttribute("skyforce", "1")
    else
        driver:SetAttribute("mountedforce", nil)
        driver:SetAttribute("skyforce", nil)
    end
end

function ABO._applySkyridePassNow()
    local driver = ABO:EnsureSkyridePassDriver()
    SecureHandlerExecute(
        driver,
        [=[
        self:ClearBindings()
        local sky = (self:GetAttribute("aboskybarstate") == "skyride")
            or (self:GetAttribute("skyforce") == "1")
        local mounted = (self:GetAttribute("abomountedstate") == "mounted")
            or (self:GetAttribute("mountedforce") == "1")
        local travel = self:GetAttribute("aboformstate") == "travel"
        if sky and (mounted or travel) then
            local n = self:GetAttribute("passcount") or 0
            local noop = self:GetFrameRef("noop")
            for i = 1, n do
                local key = self:GetAttribute("passkey"..i)
                local command = self:GetAttribute("passcommand"..i)
                if key then
                    if command and command ~= "" then
                        self:SetBinding(true, key, command)
                    elseif noop then
                        self:SetBindingClick(true, key, noop, "LeftButton")
                    end
                end
            end
        end
    ]=]
    )
end

function ABO._applyDriverNow()
    local driver = ABO:EnsureDriver()
    SecureHandlerExecute(
        driver,
        [=[
        local st = self:GetAttribute("aboCurrentState")
        self:ClearBindings()
        if st == nil or st == "none" then
            local n = self:GetAttribute("bindcount") or 0
            for i = 1, n do
                local key = self:GetAttribute("bindkey"..i)
                local target = self:GetFrameRef("bindtarget"..i)
                if key and target then
                    self:SetBindingClick(false, key, target, "LeftButton")
                end
            end
        end
    ]=]
    )
end

function ABO:ClearLiveBindings()
    GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
    if ABO:IsRestricted() then
        self.pendingRefresh = true
        return
    end
    local driver = self:EnsureDriver()
    driver:SetAttribute("bindcount", 0)
    SecureHandlerExecute(driver, "self:ClearBindings()")
    local passDriver = self:EnsureSkyridePassDriver()
    passDriver:SetAttribute("passcount", 0)
    SecureHandlerExecute(passDriver, "self:ClearBindings()")
    local formDriver = self:EnsureFormCombatDriver()
    for _, token in ipairs(ABO._FORM_COMBAT_TOKENS) do
        formDriver:SetAttribute("formbindcount_" .. token, 0)
    end
    SecureHandlerExecute(formDriver, "self:ClearBindings()")
    self._lastFormCombatMatrices = {}
    self._lastMatrix = {}
    self._lastStats = { slots = 0, keys = 0, assigned = 0, macro = 0 }
end


function ABO:ReleaseLiveBindingsForSpecialBar()
    if ABO:IsRestricted() then
        self.pendingRefresh = true
        return false
    end
    local driver = self:EnsureDriver()
    SecureHandlerExecute(driver, "self:ClearBindings()")
    local passDriver = self:EnsureSkyridePassDriver()
    SecureHandlerExecute(passDriver, "self:ClearBindings()")
    return true
end

function ABO:BuildMatrix()
    local sv = ABO._ensureSV()
    if not (sv and sv.enabled) then
        return {}, { slots = 0, keys = 0, skippedExplicit = 0, noKey = 0, assigned = 0, macro = 0 }
    end

    local d = ABO:GetDefaults()
    local explicit = sv.respectExplicitKeybinds and ABO._getExplicitKeybinds() or {}
    local direct, generated = {}, {}
    local directSeen, generatedSeen = {}, {}
    local stats = { slots = 0, keys = 0, skippedExplicit = 0, noKey = 0, assigned = 0, macro = 0 }

    local function addEntry(bucket, seen, key, target, seqName, slot, generatedVariant, source)
        if not (key and target and target.GetName) then
            return
        end
        if explicit[key] then
            stats.skippedExplicit = stats.skippedExplicit + 1
            return
        end
        if seen[key] then
            return
        end
        seen[key] = true
        bucket[#bucket + 1] = {
            key = key,
            target = target,
            seqName = seqName,
            slot = slot,
            source = source,
            generatedVariant = generatedVariant and true or false,
        }
    end

    for _, info in ipairs(self:GetActionButtons()) do
        local resolved = ABO._resolveAssignedOverride(info.frame, info.slot) or ABO._resolveSequenceFromActionSlot(info.slot)
        if resolved then
            local keys = ABO._getKeysForButton(info.frame)
            if #keys == 0 then
                stats.noKey = stats.noKey + 1
            else
                stats.slots = stats.slots + 1
                if resolved.source == "assigned" then
                    stats.assigned = stats.assigned + 1
                else
                    stats.macro = stats.macro + 1
                end
                local buttons = ABO._getVariantButtonMap(resolved.seqName)
                if resolved.variantIdx then
                    local target = ABO._resolveSequenceButton(resolved.seqName, resolved.variantIdx)
                    if target then
                        for _, key in ipairs(keys) do
                            addEntry(direct, directSeen, key, target, resolved.seqName, info.slot, false, resolved.source)
                        end
                    end
                else
                    if buttons.plain then
                        for _, key in ipairs(keys) do
                            addEntry(direct, directSeen, key, buttons.plain, resolved.seqName, info.slot, false, resolved.source)
                        end
                    end
                    if sv.includeVariants then
                        for _, mod in ipairs(d.VARIANT_MODIFIERS or {}) do
                            local target = buttons[mod]
                            local prefix = d.VARIANT_MODIFIER_PREFIX and d.VARIANT_MODIFIER_PREFIX[mod]
                            if target and prefix then
                                for _, key in ipairs(keys) do
                                    addEntry(generated, generatedSeen, prefix .. key, target, resolved.seqName, info.slot, true, resolved.source)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local combined, seenKeys = {}, {}
    for _, entry in ipairs(direct) do
        if not seenKeys[entry.key] then
            seenKeys[entry.key] = true
            combined[#combined + 1] = entry
        end
    end
    for _, entry in ipairs(generated) do
        if not seenKeys[entry.key] and not directSeen[entry.key] then
            seenKeys[entry.key] = true
            combined[#combined + 1] = entry
        end
    end
    stats.keys = #combined
    return combined, stats
end

function ABO:Refresh(reason)
    self._refreshQueued = false
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    if ABO:IsRestricted() then
        self.pendingRefresh = true
        return
    end

    self:UpdateActiveProfileContext(reason, reason == "init")
    self:RefreshButtonHooks()

    if not sv.enabled then
        self:ClearLiveBindings()
        self:RefreshOverlays()
        return
    end

    self:RefreshOverlays()
    if self:IsActionBarSuspended() then
        if self:IsHardActionBarSuspended() then
            -- Vehicle/possess/override/pet-battle bars still fully suspend ABO.
            ABO._setSkyridePassForce(false)
            self:ReleaseLiveBindingsForSpecialBar()
        else
            -- Skyriding is different: keep the low-priority ABO binding prepared
            -- underneath and apply a high-priority native pass-through layer. The
            -- OOC force also heals a missed bonus-bar driver enter; secure mounted
            -- state still clears the pass-through immediately on combat dismount.
            ABO._setSkyridePassForce(true)
            ABO._applySkyridePassNow()
        end
        self.pendingRefresh = false
        return
    end

    ABO._setSkyridePassForce(false)
    local matrix, stats = self:BuildMatrix()
    ABO._writeMatrixToDriver(matrix)
    local formCombatMatrices = self:BuildFormCombatMatrices()
    ABO._writeFormCombatMatricesToDriver(formCombatMatrices)
    self._lastMatrix = matrix
    self._lastStats = stats
    ABO._applyDriverNow()
    ABO._applySkyridePassNow()
    self.pendingRefresh = false
    local ems = NS.GRIPEMS or _G.GRIPEMS
    if ems and ems.Debug then
        ems:Debug(
            string.format(
            "ActionBarOverrides refreshed (%s): %d slot(s), %d key override(s), %d direct assignment(s), %d macro-stub slot(s)",
            tostring(reason or "manual"),
            stats.slots or 0,
            stats.keys or 0,
            stats.assigned or 0,
            stats.macro or 0
        )
        )
    end
end

function ABO:ScheduleRefresh(reason, delay)
    if self._refreshQueued then
        return
    end
    if ABO:IsRestricted() then
        self.pendingRefresh = true
        return
    end
    self._refreshQueued = true
    local dly = delay or 0.35
    if C_Timer and C_Timer.After then
        C_Timer.After(dly, function()
            local abo = NS.ActionBarOverrides
            if abo and abo.Refresh then
                abo:Refresh(reason or "scheduled")
            end
        end)
    else
        self:Refresh(reason or "scheduled")
    end
end

function ABO:SetEnabled(enabled)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    sv.enabled = enabled and true or false
    if sv.enabled then
        self:ScheduleRefresh("enabled", 0)
    else
        self:ClearLiveBindings()
        self:ScheduleRefresh("disabled", 0)
    end
    NS:Print("Actionbar Overrides " .. (sv.enabled and "ON" or "OFF"))
end

function ABO:SetIncludeVariants(enabled)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    sv.includeVariants = enabled and true or false
    self:ScheduleRefresh("variants", 0)
    NS:Print("Actionbar Override variant keys " .. (sv.includeVariants and "ON" or "OFF"))
end

function ABO:SetRespectExplicitKeybinds(enabled)
    local sv = ABO._ensureSV()
    if not sv then
        return
    end
    sv.respectExplicitKeybinds = enabled and true or false
    self:ScheduleRefresh("keybind-conflict-policy", 0)
    NS:Print("Actionbar Overrides will " .. (sv.respectExplicitKeybinds and "skip" or "allow") .. " explicit EMS keybind conflicts")
end
