local _, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local ABO = NS.ActionBarOverrides

ABO.enabled = false
ABO.pendingRefresh = false
ABO._refreshQueued = false
ABO._lastMatrix = {}
ABO._lastNormalMatrix = ABO._lastNormalMatrix or {}
ABO._lastStats = { slots = 0, keys = 0, assigned = 0, macro = 0 }
ABO._hookedButtons = ABO._hookedButtons or {}
ABO._overlays = ABO._overlays or {}
ABO._visualGraceByButton = ABO._visualGraceByButton or {}


function ABO:IsDruidFormSupportEnabled()
    if UnitClass then
        local ok, _localizedName, classToken = pcall(UnitClass, "player")
        return ok and classToken == "DRUID"
    end
    return false
end

ABO.SCHEMA_VERSION = 7

ABO.DEFAULTS = {
    schemaVersion = ABO.SCHEMA_VERSION,
    enabled = true,
    includeVariants = true,
    respectExplicitKeybinds = true,
    pickerOnRightClick = true,
    profileMode = "loadout",
    iconMode = "current",
    showCooldown = true,
    showGlobalCooldown = true,
    showUsability = true,
    dimUnusable = true,
    showOutOfRangeTint = true,
    showTooltips = true,
    dragDropAssignment = true,
    editMode = true,
    slotOverrides = {},
    profiles = {},
}

function ABO._copyDefaults(target, defaults)
    if type(target) ~= "table" or type(defaults) ~= "table" then
        return target
    end
    for key, value in pairs(defaults) do
        if target[key] == nil then
            if type(value) == "table" then
                target[key] = {}
                ABO._copyDefaults(target[key], value)
            else
                target[key] = value
            end
        end
    end
    return target
end

function ABO._migrateSavedVariables(sv)
    local version = tonumber(sv.schemaVersion) or 1
    if version < 2 then
        if sv.enablePicker ~= nil and sv.pickerOnRightClick == nil then
            sv.pickerOnRightClick = sv.enablePicker and true or false
            sv.enablePicker = nil
        end
        if sv.dragDrop ~= nil and sv.dragDropAssignment == nil then
            sv.dragDropAssignment = sv.dragDrop and true or false
            sv.dragDrop = nil
        end
        sv.slotOverrides = sv.slotOverrides or {}
        sv.profiles = sv.profiles or {}
    end
    if version < 3 then
        local hasAssignments = next(sv.slotOverrides or {}) ~= nil or next(sv.profiles or {}) ~= nil
        if not hasAssignments then
            sv.enabled = true
            sv.editMode = true
        end
    end
    if version < 4 then
        -- Earlier stable builds defaulted to Global, which made the feature feel
        -- broken for players expecting spec/loadout isolation. Treat the old
        -- implicit default as Per saved talent loadout going forward. Users who
        -- intentionally want shared assignments can still select Global again.
        if sv.profileMode == nil or sv.profileMode == "global" then
            sv.profileMode = "loadout"
        end
    end
    sv.schemaVersion = ABO.SCHEMA_VERSION
end

function ABO:IsSkyridingBarActive()
    local offset = 0
    if C_ActionBar and C_ActionBar.GetBonusBarOffset then
        local ok, value = pcall(C_ActionBar.GetBonusBarOffset)
        if ok then
            offset = tonumber(value) or 0
        end
    end
    if offset ~= 5 then
        return false
    end

    local mounted = false
    if IsMounted then
        local ok, value = pcall(IsMounted)
        mounted = ok and value and true or false
    end
    if mounted then
        return true
    end

    -- Druid Flight/Travel Form can expose the same skyriding page without
    -- IsMounted() returning true.
    if GetShapeshiftForm then
        local ok, value = pcall(GetShapeshiftForm)
        if ok and tonumber(value) == 3 then
            return true
        end
    end
    return false
end


function ABO:EnsureDriver()
    if self.driver then
        return self.driver
    end

    self.driver = _G["GRIPEMS_ABODriver"]
        or CreateFrame("Frame", "GRIPEMS_ABODriver", UIParent, "SecureHandlerAttributeTemplate")

    -- Secure bindings must be rebuilt out of combat. Vehicle, possess, generic
    -- override, and pet battle bars suspend the normal plugin-owned bindings.
    -- The supported skyriding page is routed by the independent context driver.
    self.driver:SetAttribute(
        "_onattributechanged",
        [=[
        if name == "aboState" then
            self:SetAttribute("aboCurrentState", value)
            self:ClearBindings()
            if value == "none" or value == nil then
                local n = self:GetAttribute("bindcount") or 0
                for i = 1, n do
                    local key = self:GetAttribute("bindkey"..i)
                    local target = self:GetFrameRef("bindtarget"..i)
                    if key and target then
                        self:SetBindingClick(self:GetAttribute("bindpriority"..i) == true, key, target, "LeftButton")
                    end
                end
            end
        end
    ]=]
    )

    RegisterAttributeDriver(
        self.driver,
        "aboState",
        "[vehicleui][possessbar][overridebar][petbattle] suspend; none"
    )
    return self.driver
end

ABO:EnsureDriver()

-- Combat-only Druid form routing layer. The normal driver owns out-of-combat
-- bindings; this high-priority secure owner selects a preloaded form matrix in
-- combat so [form:N] changes never require protected rebinding from insecure Lua.
function ABO:EnsureFormCombatDriver()
    if self.formCombatDriver then
        return self.formCombatDriver
    end

    local noOp = _G["GRIPEMS_ABOFormCombatNoOp"]
        or CreateFrame("Button", "GRIPEMS_ABOFormCombatNoOp", UIParent, "SecureActionButtonTemplate")
    noOp:SetAttribute("type", "macro")
    noOp:SetAttribute("macrotext", "")
    noOp:RegisterForClicks("AnyDown")
    noOp:Show()

    local driver = _G["GRIPEMS_ABOFormCombatDriver"]
        or CreateFrame("Frame", "GRIPEMS_ABOFormCombatDriver", UIParent, "SecureHandlerStateTemplate")

    SecureHandlerSetFrameRef(driver, "noop", noOp)

    -- Apply the preloaded form matrix entirely inside a secure state handler.
    -- Combat-time form transitions must not depend on insecure Lua callbacks.
    driver:SetAttribute(
        "ABOApplyFormCombatBindings",
        [=[
        local combatState = self:GetAttribute("aboCombatState") or "nocombat"
        local formState = self:GetAttribute("aboFormState") or "normal"
        local blockState = self:GetAttribute("aboFormBlockState") or "clear"
        local activeState = "inactive"

        self:ClearBindings()

        if combatState == "combat" and blockState ~= "blocked" then
            activeState = formState
            local n = self:GetAttribute("formbindcount_"..activeState) or 0
            local noop = self:GetFrameRef("noop")
            for i = 1, n do
                local key = self:GetAttribute("formbindkey_"..activeState.."_"..i)
                local mode = self:GetAttribute("formbindmode_"..activeState.."_"..i)
                if key and mode == "click" then
                    local target = self:GetFrameRef("formbindtarget_"..activeState.."_"..i)
                    if target then
                        self:SetBindingClick(true, key, target, "LeftButton")
                    end
                elseif key and mode == "command" then
                    local command = self:GetAttribute("formbindcommand_"..activeState.."_"..i)
                    if command and command ~= "" then
                        self:SetBinding(true, key, command)
                    elseif noop then
                        self:SetBindingClick(true, key, noop, "LeftButton")
                    end
                end
            end
        end

        -- The hotkey route and visible mouse-click route must switch in the same
        -- protected transition. Each physical Druid main-bar overlay and its
        -- per-form sequence target were prepared out of combat.
        local overlayCount = self:GetAttribute("formoverlaycount") or 0
        for i = 1, overlayCount do
            local overlay = self:GetFrameRef("formoverlay_"..i)
            if overlay then
                local assigned = activeState ~= "inactive"
                    and self:GetAttribute("formoverlayassigned_"..activeState.."_"..i) == "1"
                local mouseKey = assigned and self:GetAttribute("formoverlaymouse_"..activeState.."_"..i) or nil
                local target = assigned and not mouseKey and self:GetFrameRef("formoverlaytarget_"..activeState.."_"..i) or nil
                overlay:SetAttribute("aboMouseRoute", mouseKey)
                if mouseKey then
                    overlay:SetAttribute("type", nil)
                    overlay:SetAttribute("type1", nil)
                    overlay:SetAttribute("clickbutton", nil)
                    overlay:SetAttribute("clickbutton1", nil)
                    overlay:Show()
                elseif target then
                    overlay:SetAttribute("type", nil)
                    overlay:SetAttribute("type1", "click")
                    overlay:SetAttribute("clickbutton", target)
                    overlay:SetAttribute("clickbutton1", target)
                    overlay:Show()
                else
                    overlay:SetAttribute("type", nil)
                    overlay:SetAttribute("type1", nil)
                    overlay:SetAttribute("clickbutton", nil)
                    overlay:SetAttribute("clickbutton1", nil)
                    overlay:Hide()
                end
            end
        end

        self:SetAttribute("aboCurrentCombatFormState", activeState)
    ]=]
    )

    driver:SetAttribute(
        "_onstate-combat",
        [=[
        self:SetAttribute("aboCombatState", newstate or "nocombat")
        self:RunAttribute("ABOApplyFormCombatBindings")
    ]=]
    )
    driver:SetAttribute(
        "_onstate-form",
        [=[
        self:SetAttribute("aboFormState", newstate or "normal")
        self:RunAttribute("ABOApplyFormCombatBindings")
    ]=]
    )
    driver:SetAttribute(
        "_onstate-block",
        [=[
        self:SetAttribute("aboFormBlockState", newstate or "clear")
        self:RunAttribute("ABOApplyFormCombatBindings")
    ]=]
    )

    if self:IsDruidFormSupportEnabled() then
        -- Separate secure state drivers keep each transition observable and let
        -- the SecureHandlerStateTemplate apply bindings during combat.
        RegisterStateDriver(driver, "combat", "[combat] combat; nocombat")
        RegisterStateDriver(
            driver,
            "form",
            "[form:1] f1; [form:2] f2; [form:3] f3; [form:4] f4; [form:5] f5; "
                .. "[form:6] f6; [form:7] f7; [form:8] f8; [form:9] f9; [form:10] f10; normal"
        )
        RegisterStateDriver(
            driver,
            "block",
            "[vehicleui][possessbar][overridebar][petbattle][mounted] blocked; "
                .. "[bonusbar:5,form:3] blocked; clear"
        )
    else
        driver:SetAttribute("aboCombatState", "nocombat")
        driver:SetAttribute("aboFormState", "normal")
        driver:SetAttribute("aboFormBlockState", "clear")
        driver:SetAttribute("aboCurrentCombatFormState", "inactive")
    end

    self.formCombatDriver = driver
    self.formCombatNoOp = noOp
    return driver
end

ABO:EnsureFormCombatDriver()


-- Independent skyriding context router. This mirrors the Druid form driver
-- without modifying its tested combat behavior. Routes are preloaded out of
-- combat and applied securely whenever the skyriding page is active.
function ABO:EnsureSkyridingContextDriver()
    if self.skyridingContextDriver then
        return self.skyridingContextDriver
    end

    local noOp = _G["GRIPEMS_ABOSkyridingNoOp"]
        or CreateFrame("Button", "GRIPEMS_ABOSkyridingNoOp", UIParent, "SecureActionButtonTemplate")
    noOp:SetAttribute("type", "macro")
    noOp:SetAttribute("macrotext", "")
    noOp:RegisterForClicks("AnyDown")
    noOp:Show()

    local driver = _G["GRIPEMS_ABOSkyridingContextDriver"]
        or CreateFrame("Frame", "GRIPEMS_ABOSkyridingContextDriver", UIParent, "SecureHandlerStateTemplate")
    SecureHandlerSetFrameRef(driver, "noop", noOp)

    driver:SetAttribute(
        "ABOApplySkyridingBindings",
        [=[
        local state = self:GetAttribute("aboSkyridingState") or "inactive"
        self:ClearBindings()
        if state == "active" then
            local n = self:GetAttribute("skybindcount") or 0
            local noop = self:GetFrameRef("noop")
            for i = 1, n do
                local key = self:GetAttribute("skybindkey"..i)
                local mode = self:GetAttribute("skybindmode"..i)
                if key and mode == "click" then
                    local target = self:GetFrameRef("skybindtarget"..i)
                    if target then
                        self:SetBindingClick(true, key, target, "LeftButton")
                    end
                elseif key and mode == "command" then
                    local command = self:GetAttribute("skybindcommand"..i)
                    if command and command ~= "" then
                        self:SetBinding(true, key, command)
                    elseif noop then
                        self:SetBindingClick(true, key, noop, "LeftButton")
                    end
                end
            end
        end

        -- Keep visual visibility in the same protected transition as the
        -- skyriding hotkey owner, but never copy a restricted frame reference
        -- into a SecureActionButton's clickbutton attribute. Blizzard's click
        -- handler expects that attribute to contain a real frame object with an
        -- IsForbidden method. Each context therefore owns a separately prepared
        -- click route whose delegate was assigned by normal Lua before combat;
        -- the secure state handler only shows or hides those fixed routes.
        local overlayCount = self:GetAttribute("skyoverlaycount") or 0
        for i = 1, overlayCount do
            local overlay = self:GetFrameRef("skyoverlay"..i)
            local normalRoute = self:GetFrameRef("skyoverlayroute_normal_"..i)
            local activeRoute = self:GetFrameRef("skyoverlayroute_active_"..i)

            if normalRoute then
                normalRoute:Hide()
            end
            if activeRoute then
                activeRoute:Hide()
            end

            if overlay then
                -- UpdateOverlay may have armed the visual frame during the
                -- preceding out-of-combat refresh. It is only a visual parent
                -- while this context matrix is installed; the fixed route button
                -- above it owns mouse input.
                overlay:SetAttribute("type", nil)
                overlay:SetAttribute("type1", nil)
                overlay:SetAttribute("clickbutton", nil)
                overlay:SetAttribute("clickbutton1", nil)
                overlay:SetAttribute("aboMouseRoute", nil)

                local suffix = state == "active" and "active" or "normal"
                local assigned = self:GetAttribute("skyoverlayassigned_"..suffix.."_"..i) == "1"
                local route = suffix == "active" and activeRoute or normalRoute
                if assigned and route then
                    overlay:Show()
                    route:Show()
                else
                    overlay:Hide()
                end
            end
        end

        self:SetAttribute("aboCurrentSkyridingState", state)
    ]=]
    )

    driver:SetAttribute(
        "_onstate-skyriding",
        [=[
        self:SetAttribute("aboSkyridingState", newstate or "inactive")
        self:RunAttribute("ABOApplySkyridingBindings")
    ]=]
    )

    RegisterStateDriver(
        driver,
        "skyriding",
        "[bonusbar:5,mounted] active; [bonusbar:5,form:3] active; inactive"
    )

    self.skyridingContextDriver = driver
    self.skyridingContextNoOp = noOp
    return driver
end

ABO:EnsureSkyridingContextDriver()

-- Returns a context chosen entirely by secure state drivers while in combat.
-- nil means no supported prepared context is active (for example a vehicle,
-- possess, generic override, or pet-battle bar). Keeping this separate from the
-- API fallback lets combat-safe icon refreshes follow the exact matrix that is
-- currently receiving the keybind, even when shapeshift APIs lag behind it.
function ABO:GetPreparedSecureVisualContextKey()
    if not self:IsRestricted() then
        return nil
    end

    local skyDriver = self.skyridingContextDriver or self:EnsureSkyridingContextDriver()
    local skyState = skyDriver and skyDriver.GetAttribute and skyDriver:GetAttribute("aboCurrentSkyridingState") or nil
    if skyState == "active" then
        return "skyriding"
    end

    local formDriver = self.formCombatDriver or self:EnsureFormCombatDriver()
    local token = formDriver and formDriver.GetAttribute and formDriver:GetAttribute("aboCurrentCombatFormState") or nil
    if token and token ~= "inactive" then
        local contextKey = formDriver:GetAttribute("formcontext_" .. tostring(token))
        if type(contextKey) == "string" and contextKey ~= "" then
            return contextKey
        end
        if token == "normal" then
            return "normal"
        end
    end
    return nil
end

function ABO:GetSecureVisualContextKey()
    return self:GetPreparedSecureVisualContextKey()
        or (self.GetActiveFormContextKey and self:GetActiveFormContextKey())
        or "normal"
end

function ABO:IsHardActionBarSuspended()
    if self:IsSkyridingBarActive() then
        return false
    end
    local driver = self.driver or self:EnsureDriver()
    local state = driver and driver.GetAttribute and driver:GetAttribute("aboCurrentState") or nil
    if state and state ~= "none" then
        return true
    end
    if UnitHasVehicleUI and UnitHasVehicleUI("player") then
        return true
    end
    if HasVehicleActionBar and HasVehicleActionBar() then
        return true
    end
    if HasOverrideActionBar and HasOverrideActionBar() then
        return true
    end
    if C_ActionBar and C_ActionBar.IsPossessBarVisible then
        local ok, active = pcall(C_ActionBar.IsPossessBarVisible)
        if ok and active then
            return true
        end
    end
    if C_PetBattles and C_PetBattles.IsInBattle then
        local ok, active = pcall(C_PetBattles.IsInBattle)
        if ok and active then
            return true
        end
    end
    return false
end

function ABO:IsActionBarSuspended()
    if self:IsSkyridingBarActive() then
        return false
    end
    local driver = self.driver or self:EnsureDriver()
    local state = driver and driver.GetAttribute and driver:GetAttribute("aboCurrentState") or nil
    if state and state ~= "none" then
        return true
    end

    if UnitHasVehicleUI and UnitHasVehicleUI("player") then
        return true
    end
    if HasVehicleActionBar and HasVehicleActionBar() then
        return true
    end
    if HasOverrideActionBar and HasOverrideActionBar() then
        return true
    end
    -- Skyriding can leave bonusbar:5 readable for a short time after a mounted
    -- combat dismount. The secure driver deliberately treats that stale state as
    -- normal once the player is no longer mounted and no shapeshift form is active.
    -- Mirror the same rule here so visual refresh logic does not stay suspended.
    local bonusOffset = 0
    if C_ActionBar and C_ActionBar.GetBonusBarOffset then
        local ok, value = pcall(C_ActionBar.GetBonusBarOffset)
        if ok and type(value) == "number" then
            bonusOffset = value
        end
    end
    local mounted = false
    if IsMounted then
        local ok, value = pcall(IsMounted)
        mounted = ok and value and true or false
    end
    local formIndex = 0
    if GetShapeshiftForm then
        local ok, value = pcall(GetShapeshiftForm)
        if ok and type(value) == "number" then
            formIndex = value
        end
    end

    -- Druid Travel Form is the supported unmounted skyriding form context.
    -- Other Druid forms should continue to use their own ABO form assignments.
    if bonusOffset == 5 and (mounted or formIndex == 3) then
        return true
    end

    local staleMountedSkyrideExit = bonusOffset == 5 and not mounted and formIndex == 0

    if HasBonusActionBar and HasBonusActionBar() and not staleMountedSkyrideExit then
        -- Normal class form/stance bars, such as Druid Cat/Bear/Moonkin, are
        -- now supported as independent override contexts. Non-class bonus bars
        -- remain suspended so temporary special bars can keep Blizzard ownership.
        if not (self.IsClassFormBarActive and self:IsClassFormBarActive()) then
            return true
        end
    end
    if HasTempShapeshiftActionBar and HasTempShapeshiftActionBar() then
        if not (self.IsClassFormBarActive and self:IsClassFormBarActive()) then
            return true
        end
    end
    if C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle() then
        return true
    end

    return false
end
