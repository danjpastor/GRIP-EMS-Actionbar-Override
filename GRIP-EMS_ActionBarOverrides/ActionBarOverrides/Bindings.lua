local _, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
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

function ABO._writeMatrixToDriver(list)
    local driver = ABO:EnsureDriver()
    driver:SetAttribute("bindcount", #list)
    for i, entry in ipairs(list) do
        driver:SetAttribute("bindkey" .. i, entry.key)
        driver:SetAttribute("bindpriority" .. i, entry.bartenderInherited and true or nil)
        SecureHandlerSetFrameRef(driver, "bindtarget" .. i, entry.target)
    end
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
    local overlayRoutes, overlayRouteIndexes = {}, {}
    local tokenContexts = { normal = "normal" }
    for _, token in ipairs(ABO._FORM_COMBAT_TOKENS) do
        matrices[token] = {}
        seen[token] = {}
    end
    matrices._overlayRoutes = overlayRoutes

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
        local preferredContext = spellID and ("form:spell:" .. tostring(spellID))
            or (name and name ~= "" and ("form:name:" .. tostring(name):gsub("[%c:]", "_")))
            or ("form:index:" .. tostring(index))
        tokenContexts[token] = preferredContext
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

    local function getButtonAndKeys(storageKey, buttonName, assignment)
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
        return btn, keys
    end

    local function addOverlayRoute(token, btn, target)
        local btnName = btn and ABO._getButtonName(btn) or nil
        local overlay = btnName and ABO._overlays and ABO._overlays[btnName] or nil
        if not (token and btnName and overlay and target) then
            return
        end

        local routeIndex = overlayRouteIndexes[btnName]
        local route = routeIndex and overlayRoutes[routeIndex] or nil
        if not route then
            route = {
                buttonName = btnName,
                overlay = overlay,
                targets = {},
            }
            overlayRoutes[#overlayRoutes + 1] = route
            routeIndex = #overlayRoutes
            overlayRouteIndexes[btnName] = routeIndex
        end
        route.targets[token] = target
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
                local btn, keys = getButtonAndKeys(storageKey, buttonName, assignment)
                for _, key in ipairs(keys) do
                    if key and not explicit[key] then
                        managedKeys[key] = true
                    end
                end

                -- Mouse clicks use the assignment's normal/fixed target, while
                -- modified hotkeys retain the existing variant-specific routes.
                -- The overlay itself was created before this matrix is written.
                local overlayTarget = ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx)
                if overlayTarget then
                    addOverlayRoute(token, btn, overlayTarget)
                end

                -- Saved form assignments were already validated in their own
                -- form context when created. Do not re-check an inactive form
                -- against the currently visible action page here; doing so can
                -- silently omit its secure combat route from the preload matrix.
                if assignment.variantIdx then
                    local target = overlayTarget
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
    -- prevents the low-priority normal binding from leaking the previous form's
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

    self._formTokenContextMap = tokenContexts
    return matrices
end

function ABO._writeFormCombatMatricesToDriver(matrices)
    local driver = ABO:EnsureFormCombatDriver()
    local tokenContexts = ABO._formTokenContextMap or { normal = "normal" }
    for _, token in ipairs(ABO._FORM_COMBAT_TOKENS) do
        local list = matrices[token] or {}
        driver:SetAttribute("formcontext_" .. token, tokenContexts[token])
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

    local overlayRoutes = matrices._overlayRoutes or {}
    driver:SetAttribute("formoverlaycount", #overlayRoutes)
    for i, route in ipairs(overlayRoutes) do
        SecureHandlerSetFrameRef(driver, "formoverlay_" .. i, route.overlay)
        for _, token in ipairs(ABO._FORM_COMBAT_TOKENS) do
            local target = route.targets and route.targets[token] or nil
            driver:SetAttribute("formoverlayassigned_" .. token .. "_" .. i, target and "1" or nil)
            local key = "aboMouseForm_" .. token
            local direct = target and ABO._prepareRetailMouseStep(route.overlay, key, target)
            driver:SetAttribute("formoverlaymouse_" .. token .. "_" .. i, direct and key or nil)
            if target and not direct then
                SecureHandlerSetFrameRef(driver, "formoverlaytarget_" .. token .. "_" .. i, target)
            end
        end
    end

    ABO._lastFormCombatMatrices = matrices
    ABO._lastFormCombatOverlayRoutes = overlayRoutes
end


function ABO:BuildSkyridingContextMatrix()
    local sv = ABO._ensureSV()
    local list, seen, managedKeys = {}, {}, {}
    local overlayRoutes, overlayRouteIndexes = {}, {}
    list._overlayRoutes = overlayRoutes
    if not (sv and sv.enabled) then
        return list
    end

    local overrides = ABO._getSlotOverrides(sv, true) or {}
    local explicit = sv.respectExplicitKeybinds and ABO._getExplicitKeybinds() or {}
    local d = ABO:GetDefaults()
    local activeButtons = ABO:GetActionButtons()

    local function getButton(storageKey, assignment)
        local info = ABO._findActionButtonInfoForAssignment
            and ABO._findActionButtonInfoForAssignment(storageKey, assignment, activeButtons)
            or nil
        local _contextKey, buttonName = ABO._splitAssignmentStorageKey(storageKey)
        return info and info.frame
            or (assignment.buttonName and _G[assignment.buttonName])
            or (buttonName and _G[buttonName])
    end

    local function getKeys(storageKey, assignment)
        local btn = getButton(storageKey, assignment)
        local keys = btn and ABO._getKeysForButton(btn) or {}
        if #keys == 0 and assignment.keybind then
            keys = { assignment.keybind }
        end
        return keys
    end

    local function addOverlayRoute(contextKey, storageKey, assignment)
        if contextKey ~= "normal" and contextKey ~= "skyriding" then
            return
        end
        local btn = getButton(storageKey, assignment)
        local btnName = btn and ABO._getButtonName(btn) or nil
        local overlay = btnName and ABO._overlays and ABO._overlays[btnName] or nil
        local variantButtons = not assignment.variantIdx and ABO._getVariantButtonMap(assignment.seqName) or nil
        local target = assignment.variantIdx
            and ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx)
            or (variantButtons and variantButtons.plain or nil)
        if not (btnName and overlay and target) then
            return
        end

        local index = overlayRouteIndexes[btnName]
        local route = index and overlayRoutes[index] or nil
        if not route then
            route = { buttonName = btnName, overlay = overlay, targets = {} }
            overlayRoutes[#overlayRoutes + 1] = route
            index = #overlayRoutes
            overlayRouteIndexes[btnName] = index
        end
        route.targets[contextKey] = target
    end

    local function addClick(key, target, assignment)
        if not (key and target and target.GetName) or explicit[key] or seen[key] then
            return
        end
        seen[key] = true
        managedKeys[key] = true
        list[#list + 1] = {
            key = key,
            mode = "click",
            target = target,
            seqName = assignment.seqName,
            slot = assignment.slot,
        }
    end

    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName then
            local _contextKey, buttonName = ABO._splitAssignmentStorageKey(storageKey)
            buttonName = assignment.buttonName or buttonName
            local managedButton = ABO._isPrimaryActionButtonName(buttonName)
                or (assignment.slot and ABO._isLikelyFormActionSlot(assignment.slot))
            if managedButton then
                local storedContext = ABO._splitAssignmentStorageKey(storageKey)
                local contextKey = assignment.contextKey or storedContext or "normal"
                if not (ABO.IsDruidFormSupportEnabled and ABO:IsDruidFormSupportEnabled()) then
                    addOverlayRoute(contextKey, storageKey, assignment)
                end
                for _, key in ipairs(getKeys(storageKey, assignment)) do
                    if key and not explicit[key] then
                        managedKeys[key] = true
                        if sv.includeVariants then
                            for _, mod in ipairs(d.VARIANT_MODIFIERS or {}) do
                                local prefix = d.VARIANT_MODIFIER_PREFIX and d.VARIANT_MODIFIER_PREFIX[mod]
                                local modifiedKey = prefix and (prefix .. key) or nil
                                if modifiedKey and not explicit[modifiedKey] then
                                    managedKeys[modifiedKey] = true
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName then
            local contextKey = assignment.contextKey or ABO._splitAssignmentStorageKey(storageKey)
            if contextKey == "skyriding" then
                local keys = getKeys(storageKey, assignment)
                if assignment.variantIdx then
                    local target = ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx)
                    for _, key in ipairs(keys) do
                        addClick(key, target, assignment)
                    end
                else
                    local buttons = ABO._getVariantButtonMap(assignment.seqName)
                    for _, key in ipairs(keys) do
                        addClick(key, buttons.plain, assignment)
                    end
                    if sv.includeVariants then
                        for _, mod in ipairs(d.VARIANT_MODIFIERS or {}) do
                            local target = buttons[mod]
                            local prefix = d.VARIANT_MODIFIER_PREFIX and d.VARIANT_MODIFIER_PREFIX[mod]
                            if target and prefix then
                                for _, key in ipairs(keys) do
                                    addClick(prefix .. key, target, assignment)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    for key in pairs(managedKeys) do
        if not seen[key] then
            seen[key] = true
            list[#list + 1] = {
                key = key,
                mode = "command",
                command = ABO._getNativeBindingActionForKey(key),
            }
        end
    end
    return list
end

function ABO._writeSkyridingContextMatrixToDriver(list)
    local driver = ABO:EnsureSkyridingContextDriver()
    list = list or {}
    driver:SetAttribute("skybindcount", #list)
    for i, entry in ipairs(list) do
        driver:SetAttribute("skybindkey" .. i, entry.key)
        driver:SetAttribute("skybindmode" .. i, entry.mode)
        if entry.mode == "click" then
            SecureHandlerSetFrameRef(driver, "skybindtarget" .. i, entry.target)
            driver:SetAttribute("skybindcommand" .. i, nil)
        else
            driver:SetAttribute("skybindcommand" .. i, entry.command)
        end
    end

    -- Reset every previously prepared route while normal Lua is allowed to
    -- touch protected attributes. The secure state snippet will only Show/Hide
    -- the fixed buttons written below; it never copies a restricted frame proxy
    -- into clickbutton.
    if ABO._resetSkyridingOverlayRouteButtons then
        ABO._resetSkyridingOverlayRouteButtons()
    end

    local overlayRoutes = list._overlayRoutes or {}
    driver:SetAttribute("skyoverlaycount", #overlayRoutes)
    for i, route in ipairs(overlayRoutes) do
        SecureHandlerSetFrameRef(driver, "skyoverlay" .. i, route.overlay)
        local normalTarget = route.targets and route.targets.normal or nil
        local activeTarget = route.targets and route.targets.skyriding or nil
        local normalRoute = ABO._prepareSkyridingOverlayRouteButton
            and ABO._prepareSkyridingOverlayRouteButton(route.overlay, "normal", normalTarget)
            or nil
        local activeRoute = ABO._prepareSkyridingOverlayRouteButton
            and ABO._prepareSkyridingOverlayRouteButton(route.overlay, "skyriding", activeTarget)
            or nil

        driver:SetAttribute("skyoverlayassigned_normal_" .. i, normalRoute and "1" or nil)
        driver:SetAttribute("skyoverlayassigned_active_" .. i, activeRoute and "1" or nil)
        if normalRoute then
            SecureHandlerSetFrameRef(driver, "skyoverlayroute_normal_" .. i, normalRoute)
        end
        if activeRoute then
            SecureHandlerSetFrameRef(driver, "skyoverlayroute_active_" .. i, activeRoute)
        end
    end
end

function ABO._applySkyridingContextMatrixNow()
    local driver = ABO:EnsureSkyridingContextDriver()
    SecureHandlerExecute(driver, 'self:RunAttribute("ABOApplySkyridingBindings")')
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
                    self:SetBindingClick(self:GetAttribute("bindpriority"..i) == true, key, target, "LeftButton")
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
    local formDriver = self:EnsureFormCombatDriver()
    for _, token in ipairs(ABO._FORM_COMBAT_TOKENS) do
        formDriver:SetAttribute("formbindcount_" .. token, 0)
    end
    formDriver:SetAttribute("formoverlaycount", 0)
    SecureHandlerExecute(formDriver, "self:ClearBindings()")
    local skyDriver = self:EnsureSkyridingContextDriver()
    skyDriver:SetAttribute("skybindcount", 0)
    skyDriver:SetAttribute("skyoverlaycount", 0)
    SecureHandlerExecute(skyDriver, "self:ClearBindings()")
    self._lastFormCombatMatrices = {}
    self._lastFormCombatOverlayRoutes = {}
    self._lastSkyridingMatrix = {}
    self._lastMatrix = {}
    self._lastNormalMatrix = {}
    self._lastStats = { slots = 0, keys = 0, assigned = 0, macro = 0 }
end



function ABO:ClearSkyridingAssignmentsRuntime()
    if self:IsRestricted() then
        self.pendingRefresh = true
        return false
    end
    if self.SyncSkyridingSequenceTargets then
        self:SyncSkyridingSequenceTargets({})
    end
    ABO._writeSkyridingContextMatrixToDriver({})
    ABO._applySkyridingContextMatrixNow()
    self._lastSkyridingMatrix = {}
    return true
end

function ABO:ReleaseLiveBindingsForSpecialBar()
    if ABO:IsRestricted() then
        self.pendingRefresh = true
        return false
    end
    local driver = self:EnsureDriver()
    SecureHandlerExecute(driver, "self:ClearBindings()")
    return true
end

function ABO:PrepareSkyridingAssignments()
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true) or {}
    local activeTargets = {}

    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName then
            local contextKey = assignment.contextKey or ABO._splitAssignmentStorageKey(storageKey)
            if contextKey == "skyriding" then
                local targets
                if assignment.variantIdx then
                    local fixed = ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx)
                    targets = fixed and { plain = fixed, shift = fixed, ctrl = fixed, alt = fixed } or nil
                else
                    targets = ABO._getVariantButtonMap(assignment.seqName)
                end
                if targets and targets.plain then
                    for _, target in pairs(targets) do
                        if target then
                            activeTargets[target] = true
                        end
                    end
                end
            end
        end
    end

    if self.SyncSkyridingSequenceTargets then
        self:SyncSkyridingSequenceTargets(activeTargets)
    end
    return activeTargets
end

-- Build the normal/caster direct-assignment routes without consulting the
-- currently displayed action page. This is used while skyriding is visible so
-- an out-of-combat mounted refresh cannot replace the dormant normal routes
-- with the skyriding page. The secure skyriding driver then releases back to
-- these prepared routes immediately after an in-combat dismount.
local function GetBartenderInheritedKeys(btn)
    local known = btn and ABO._getKnownActionButtonInfo(btn)
    if not (known and known.provider == "bartender4" and known.bindingCommand) then
        return nil
    end
    local keys = {}
    -- Bartender uses a non-priority override for inherited Blizzard bindings.
    ABO._addKeysForCommand({}, keys, known.bindingCommand)
    return keys
end

function ABO:BuildPreparedNormalContextMatrix()
    local sv = ABO._ensureSV()
    local list, seen = {}, {}
    if not (sv and sv.enabled) then
        return list
    end

    local overrides = ABO._getSlotOverrides(sv, true) or {}
    local explicit = sv.respectExplicitKeybinds and ABO._getExplicitKeybinds() or {}
    local d = ABO:GetDefaults()
    local activeButtons = ABO:GetActionButtons()

    local function addClick(key, target, assignment, generatedVariant, bartenderInherited)
        if not (key and target and target.GetName) or explicit[key] or seen[key] then
            return
        end
        seen[key] = true
        list[#list + 1] = {
            key = key,
            target = target,
            seqName = assignment.seqName,
            slot = assignment.slot,
            source = "assigned",
            generatedVariant = generatedVariant and true or false,
            bartenderInherited = bartenderInherited,
        }
    end

    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName then
            local storedContext, parsedName = ABO._splitAssignmentStorageKey(storageKey)
            local assignmentContext = storedContext or assignment.contextKey or "normal"
            if assignmentContext == "normal" then
                local info = ABO._findActionButtonInfoForAssignment
                    and ABO._findActionButtonInfoForAssignment(storageKey, assignment, activeButtons)
                    or nil
                local buttonName = assignment.buttonName or parsedName
                local btn = info and info.frame or (buttonName and _G[buttonName] or nil)
                local keys = btn and ABO._getKeysForButton(btn) or {}
                local inheritedKeys = GetBartenderInheritedKeys(btn)
                if #keys == 0 and assignment.keybind then
                    keys = { assignment.keybind }
                end

                if assignment.variantIdx then
                    local target = ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx)
                    for _, key in ipairs(keys) do
                        addClick(key, target, assignment, false, inheritedKeys and inheritedKeys[key])
                    end
                else
                    local buttons = ABO._getVariantButtonMap(assignment.seqName)
                    for _, key in ipairs(keys) do
                        addClick(key, buttons.plain, assignment, false, inheritedKeys and inheritedKeys[key])
                    end
                    if sv.includeVariants then
                        for _, mod in ipairs(d.VARIANT_MODIFIERS or {}) do
                            local target = buttons[mod]
                            local prefix = d.VARIANT_MODIFIER_PREFIX and d.VARIANT_MODIFIER_PREFIX[mod]
                            if target and prefix then
                                for _, key in ipairs(keys) do
                                    addClick(prefix .. key, target, assignment, true)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Macro-stub routes are discovered from native action slots and cannot be
    -- reconstructed reliably while another page is displayed. Preserve any
    -- previously prepared macro routes that do not conflict with a current
    -- direct assignment.
    for _, entry in ipairs(type(self._lastNormalMatrix) == "table" and self._lastNormalMatrix or {}) do
        if entry and entry.source == "macro" and entry.key and entry.target and not seen[entry.key] then
            seen[entry.key] = true
            list[#list + 1] = entry
        end
    end

    return list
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

    local function addEntry(bucket, seen, key, target, seqName, slot, generatedVariant, source, bartenderInherited)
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
            bartenderInherited = bartenderInherited,
        }
    end

    for _, info in ipairs(self:GetActionButtons()) do
        local resolved = ABO._resolveAssignedOverride(info.frame, info.slot) or ABO._resolveSequenceFromActionSlot(info.slot)
        if resolved then
            local keys = ABO._getKeysForButton(info.frame)
            local inheritedKeys = GetBartenderInheritedKeys(info.frame)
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
                            addEntry(direct, directSeen, key, target, resolved.seqName, info.slot, false, resolved.source, inheritedKeys and inheritedKeys[key])
                        end
                    end
                else
                    local plainTarget = buttons.plain
                    if plainTarget then
                        for _, key in ipairs(keys) do
                            addEntry(direct, directSeen, key, plainTarget, resolved.seqName, info.slot, false, resolved.source, inheritedKeys and inheritedKeys[key])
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
        self:ClearSkyridingAssignmentsRuntime()
        self:RefreshOverlays()
        return
    end

    self:PrepareSkyridingAssignments()
    local preparedOverrides = ABO._getSlotOverrides(sv, true) or {}
    if self.PrimeSkyridingTransitionOverlayVisuals then
        self:PrimeSkyridingTransitionOverlayVisuals(preparedOverrides)
    end
    local skyridingMatrix = self:BuildSkyridingContextMatrix()
    ABO._writeSkyridingContextMatrixToDriver(skyridingMatrix)
    self._lastSkyridingMatrix = skyridingMatrix

    -- Dormant form overlays must exist before their protected frame refs and
    -- per-form click targets are written into the secure combat driver.
    local formOverrides = preparedOverrides
    if self.PrimeDruidFormOverlayVisuals then
        self:PrimeDruidFormOverlayVisuals(formOverrides)
    end

    local formCombatMatrices = self:BuildFormCombatMatrices()
    ABO._writeFormCombatMatricesToDriver(formCombatMatrices)

    self:RefreshOverlays()

    -- Keep a dormant normal/caster route underneath the high-priority secure
    -- skyriding route. A mounted refresh must never rebuild the normal owner
    -- from the visible skyriding page, because combat prevents rebuilding it
    -- after dismount. When [mounted] clears, the skyriding driver releases and
    -- this already-prepared matrix becomes active immediately.
    if self:IsSkyridingBarActive() then
        local normalMatrix = self:BuildPreparedNormalContextMatrix()
        ABO._writeMatrixToDriver(normalMatrix)
        self._lastMatrix = normalMatrix
        self._lastNormalMatrix = normalMatrix
        ABO._applyDriverNow()
        ABO._applySkyridingContextMatrixNow()
        self.pendingRefresh = false
        return
    end

    if self:IsActionBarSuspended() then
        if self:IsHardActionBarSuspended() then
            -- Vehicle, possess, override, and pet-battle bars fully release the
            -- normal binding owner. Other temporary bonus bars remain untouched.
            self:ReleaseLiveBindingsForSpecialBar()
        end
        self.pendingRefresh = false
        return
    end

    local matrix, stats = self:BuildMatrix()
    ABO._writeMatrixToDriver(matrix)
    self._lastMatrix = matrix
    self._lastNormalMatrix = matrix
    self._lastStats = stats
    ABO._applyDriverNow()
    ABO._applySkyridingContextMatrixNow()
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
    if self.RefreshButtonHooks then
        self:RefreshButtonHooks()
    end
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
