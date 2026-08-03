local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local D = GRIPEMS and GRIPEMS.Defaults or {}
local L = LibStub("AceLocale-3.0"):GetLocale("GRIP-EMS", true)
local ABO = NS.ActionBarOverrides

ABO.enabled = false
ABO.pendingRefresh = false
ABO._refreshQueued = false
ABO._lastMatrix = {}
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

ABO.SCHEMA_VERSION = 6

ABO.DEFAULTS = {
    schemaVersion = ABO.SCHEMA_VERSION,
    enabled = true,
    includeVariants = true,
    respectExplicitKeybinds = true,
    pickerOnRightClick = true,
    onlyEmptySlots = true,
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
    if version < 5 then
        -- 1.0.8 adds context-prefixed storage for active class form bars. Existing
        -- flat ActionButton assignments are intentionally left flat so they keep
        -- behaving as normal/caster-bar assignments and do not auto-bleed into
        -- Cat/Bear/Moonkin form bars.
    end
    if version < 6 then
        -- 1.0.47 records a non-destructive canonical action-bar identity on new
        -- assignments. Existing records are resolved lazily from their saved
        -- frame name, so no assignment rewrite or profile migration is required.
    end
    sv.schemaVersion = ABO.SCHEMA_VERSION
end


function ABO:EnsureDriver()
    if self.driver then
        return self.driver
    end

    self.driver = _G["GRIPEMS_ABODriver"]
        or CreateFrame("Frame", "GRIPEMS_ABODriver", UIParent, "SecureHandlerAttributeTemplate")

    -- Secure bindings must be rebuilt out of combat. Vehicle, possess, override,
    -- and pet battle bars suspend the plugin-owned click bindings. Skyriding is
    -- handled by a separate high-priority pass-through owner so the ABO binding
    -- can stay prepared underneath and never needs an in-combat restore.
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
                        self:SetBindingClick(false, key, target, "LeftButton")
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

-- Combat-only Druid form routing layer. The normal ABO driver remains the sole
-- binding owner out of combat so the tested 1.0.33 behavior is unchanged. When
-- combat starts, this high-priority secure owner selects a preloaded matrix for
-- the live Druid form and can switch it through [form:N] state changes without
-- attempting protected rebinding from insecure Lua.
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

    -- Apply the preloaded form matrix entirely inside the secure environment.
    -- The 1.0.42/1.0.43 AttributeTemplate version received state values, but its
    -- _onattributechanged body never executed for RegisterAttributeDriver writes.
    -- GSE's working actionbar override follows the same core rule: combat-time
    -- transitions must run from a secure state/wrapped handler, not insecure Lua.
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

function ABO:EnsureSkyridePassDriver()
    if self.skyridePassDriver then
        return self.skyridePassDriver
    end

    local noOp = _G["GRIPEMS_ABOSkyrideNoOp"]
        or CreateFrame("Button", "GRIPEMS_ABOSkyrideNoOp", UIParent, "SecureActionButtonTemplate")
    noOp:SetAttribute("type", "macro")
    noOp:SetAttribute("macrotext", "")
    noOp:RegisterForClicks("AnyDown")
    noOp:Show()

    local driver = _G["GRIPEMS_ABOSkyridePassDriver"]
        or CreateFrame("Frame", "GRIPEMS_ABOSkyridePassDriver", UIParent, "SecureHandlerAttributeTemplate")

    SecureHandlerSetFrameRef(driver, "noop", noOp)
    driver:SetAttribute(
        "_onattributechanged",
        [=[
        if name == "aboskybar" then
            self:SetAttribute("aboskybarstate", value)
        elseif name == "abomounted" then
            self:SetAttribute("abomountedstate", value)
            if value == "unmounted" then
                self:SetAttribute("mountedforce", nil)
            end
        elseif name == "aboform" then
            self:SetAttribute("aboformstate", value)
        end

        if name == "aboskybar" or name == "abomounted" or name == "aboform" or name == "skyforce" then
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
        end
    ]=]
    )

    -- Keep the bar page and mount/form facts as independent secure states. A
    -- combat dismount can leave bonusbar:5 stale, but abomounted still flips to
    -- unmounted and immediately clears this high-priority pass-through layer.
    RegisterAttributeDriver(driver, "aboskybar", "[bonusbar:5] skyride; none")
    RegisterAttributeDriver(driver, "abomounted", "[mounted] mounted; unmounted")
    RegisterAttributeDriver(driver, "aboform", "[form:3] travel; none")

    self.skyridePassDriver = driver
    self.skyridePassNoOp = noOp
    return driver
end

ABO:EnsureSkyridePassDriver()

function ABO:IsHardActionBarSuspended()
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
