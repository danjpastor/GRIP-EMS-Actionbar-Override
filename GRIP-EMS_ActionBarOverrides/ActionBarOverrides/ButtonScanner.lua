local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local D = GRIPEMS and GRIPEMS.Defaults or {}
local L = LibStub("AceLocale-3.0"):GetLocale("GRIP-EMS", true)
local ABO = NS.ActionBarOverrides

function ABO._getCurrentSpec()
    if C_SpecializationInfo and C_SpecializationInfo.GetSpecialization then
        return C_SpecializationInfo.GetSpecialization() or 0
    end
    return 0
end

function ABO._getExplicitKeybinds()
    local out = {}
    if not (_G.GRIP_EMS_CHAR and GRIP_EMS_CHAR.keybinds) then
        return out
    end
    local ems = ABO:GetEMS()
    local KM = ems and ems.KeybindManager
    if KM and KM.GetAllKeybinds then
        local ok, binds = pcall(KM.GetAllKeybinds, KM)
        if ok and type(binds) == "table" then
            for key in pairs(binds) do
                out[key] = true
            end
            return out
        end
    end
    local spec = ABO._getCurrentSpec()
    local specBinds = GRIP_EMS_CHAR.keybinds[spec]
    if type(specBinds) == "table" then
        for key in pairs(specBinds) do
            if key ~= "_byLoadout" then
                out[key] = true
            end
        end
    end
    return out
end

function ABO._getButtonName(btn)
    return btn and btn.GetName and btn:GetName() or nil
end

local BARTENDER_INHERITED_BINDINGS = {
    [1] = "ACTIONBUTTON", [3] = "MULTIACTIONBAR3BUTTON",
    [4] = "MULTIACTIONBAR4BUTTON", [5] = "MULTIACTIONBAR2BUTTON",
    [6] = "MULTIACTIONBAR1BUTTON", [13] = "MULTIACTIONBAR5BUTTON",
    [14] = "MULTIACTIONBAR6BUTTON", [15] = "MULTIACTIONBAR7BUTTON",
}
local bartenderSlots = setmetatable({}, { __mode = "k" })

local function GetBartenderButtonIndex(name)
    local id = type(name) == "string" and tonumber(name:match("^BT4Button(%d+)$"))
    if id and id >= 1 and (id <= 120 or (id >= 145 and id <= 180)) then
        return id
    end
end

function ABO._getButtonSlot(btn)
    if not btn then
        return nil
    end
    if GetBartenderButtonIndex(ABO._getButtonName(btn)) then
        -- LibActionButton stores a different action per state/page; don't use
        -- a stale display cache or treat custom/vehicle exit actions as slots.
        if btn.GetAttribute and btn:GetAttribute("statehidden") then
            return nil
        end
        local bar = btn.GetParent and btn:GetParent()
        if bar and bar.config and bar.config.enabled == false then
            return nil
        end
        if type(btn.GetAction) == "function" then
            local ok, kind, action = pcall(btn.GetAction, btn)
            if ok and kind ~= nil then
                if kind ~= "action" then return nil end
                local slot = tonumber(action)
                return slot and slot > 0 and slot or nil
            end
        end
        if btn._state_type and btn._state_type ~= "action" then return nil end
        local slot = tonumber((btn.GetAttribute and btn:GetAttribute("action")) or btn.action or btn._state_action)
        return slot and slot > 0 and slot or nil
    end
    local slot = btn.action or btn._state_action or (btn.GetAttribute and btn:GetAttribute("action"))
    return tonumber(slot)
end

function ABO._isActionSlotEmpty(slot)
    slot = tonumber(slot)
    if not slot then
        return false
    end
    if HasAction then
        return not HasAction(slot)
    end
    if GetActionInfo then
        local actionType = GetActionInfo(slot)
        return actionType == nil
    end
    return false
end

function ABO._isButtonEmpty(btn)
    return ABO._isActionSlotEmpty(ABO._getButtonSlot(btn))
end

function ABO._getSequenceEntry(seqName)
    return ABO:GetSequenceEntryCompat(seqName)
end

function ABO._isSequenceUsable(seqName)
    local info = ABO:GetSequenceInfoSnapshot(seqName)
    return info and not info.disabled
end

function ABO._getSequenceNames()
    local names = {}
    for _, info in ipairs(ABO:GetSequenceListSnapshot()) do
        local name = type(info) == "table" and info.name or info
        if type(name) == "string" and ABO._isSequenceUsable(name) and ABO:ResolveSequenceButtonCompat(name) then
            names[#names + 1] = name
        end
    end
    table.sort(names, function(a, b)
        return tostring(a):lower() < tostring(b):lower()
    end)
    return names
end

function ABO._getVariantButtonMap(seqName)
    local result = { plain = nil, shift = nil, ctrl = nil, alt = nil }
    local entry = ABO:GetSequenceEntryCompat(seqName)
    if not entry then
        return result
    end
    local d = ABO:GetDefaults()
    local sanitized = ABO:SanitizeSequenceNameCompat(seqName)
    local baseName = (d.BUTTON_PREFIX or "GRIPEMS_") .. sanitized
    result.plain = _G[baseName]
    local ver = entry.data and ABO:GetActiveVersionCompat(entry.data) or nil
    local overrides = ver and ver.variantOverrides
    if type(overrides) == "table" then
        for ovIdx, override in ipairs(overrides) do
            local mod = override and override.modifier
            if mod and mod ~= "plain" and d.VARIANT_MODIFIER_SET and d.VARIANT_MODIFIER_SET[mod] then
                result[mod] = _G[baseName .. (d.VARIANT_BUTTON_SUFFIX or "_Variant") .. (ovIdx + 1)]
            end
        end
    end
    return result
end

function ABO._resolveSequenceButton(seqName, variantIdx)
    return ABO:ResolveSequenceButtonCompat(seqName, variantIdx)
end

function ABO._resolveSequenceFromMacroIndex(macroID)
    macroID = tonumber(macroID)
    if not macroID then
        return nil
    end
    for _, info in ipairs(ABO:GetSequenceListSnapshot()) do
        local name = type(info) == "table" and info.name or info
        if type(name) == "string" and ABO._isSequenceUsable(name) then
            local apiMacroID = ABO:GetSequenceMacroIndexSnapshot(name)
            if apiMacroID and apiMacroID == macroID then
                return { seqName = name, variantIdx = nil, source = "macro" }
            end
        end
    end
    return nil
end

function ABO._resolveSequenceFromActionSlot(slot)
    if not slot or not GetActionInfo then
        return nil
    end
    local actionType, macroID = GetActionInfo(slot)
    if actionType ~= "macro" or not macroID then
        return nil
    end

    -- Prefer the public API's macro-stub registry when available. This avoids
    -- parsing macro bodies for normal EMS sequence stubs and survives future
    -- changes to the generated /click text. Variant stubs still fall back to the
    -- legacy body parser below because the current public macro API is per sequence.
    local apiResolved = ABO._resolveSequenceFromMacroIndex(macroID)
    if apiResolved then
        return apiResolved
    end

    local _, _, body = GetMacroInfo(macroID)
    if type(body) ~= "string" or body == "" then
        return nil
    end

    local d = ABO:GetDefaults()
    local prefix = d.BUTTON_PREFIX or "GRIPEMS_"
    local variantSuffix = d.VARIANT_BUTTON_SUFFIX or "_Variant"
    local btnName = body:match("/click[!]?%s+(" .. prefix .. "%S+)")
    if not btnName then
        return nil
    end

    local originalSanitized = btnName:gsub("^" .. prefix, "")
    local sanitized = originalSanitized
    local variantIdx = nil
    local baseName, vTail = originalSanitized:match("^(.-)" .. variantSuffix .. "(%d+)$")
    if baseName and vTail then
        local n = tonumber(vTail)
        if n and n >= 2 and n <= ((d.MAX_VARIANT_OVERRIDES or 4) + 1) then
            sanitized = baseName
            variantIdx = n
        end
    end

    if variantIdx then
        for _, info in ipairs(ABO:GetSequenceListSnapshot()) do
            local name = type(info) == "table" and info.name or info
            local entry = ABO:GetSequenceEntryCompat(name)
            local ver = entry and entry.data and ABO:GetActiveVersionCompat(entry.data) or nil
            local override = ver and ver.variantOverrides and ver.variantOverrides[variantIdx - 1]
            if type(name) == "string" and ABO:SanitizeSequenceNameCompat(name) == sanitized and override and ABO._isSequenceUsable(name) then
                return { seqName = name, variantIdx = variantIdx, source = "macro" }
            end
        end
        sanitized = originalSanitized
    end

    for _, info in ipairs(ABO:GetSequenceListSnapshot()) do
        local name = type(info) == "table" and info.name or info
        if type(name) == "string" and ABO:SanitizeSequenceNameCompat(name) == sanitized and ABO._isSequenceUsable(name) then
            return { seqName = name, variantIdx = nil, source = "macro" }
        end
    end
    return nil
end

function ABO._resolveAssignedOverride(btn, slot)
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not overrides then
        return nil
    end
    local assignment, storageKey, name = ABO._getAssignmentForButton(overrides, btn, slot)
    if type(assignment) ~= "table" or not assignment.seqName then
        return nil
    end
    local contextKey = assignment.contextKey or ABO._splitAssignmentStorageKey(storageKey)
    -- An explicit saved override remains authoritative even if external UI or
    -- another addon later changes the native slot contents.
    if not ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx) then
        return nil
    end
    return {
        seqName = assignment.seqName,
        variantIdx = assignment.variantIdx,
        source = "assigned",
        assignment = assignment,
        storageKey = storageKey,
        contextKey = contextKey,
    }
end

function ABO._addUniqueCommand(commands, seen, command)
    if type(command) == "string" and command ~= "" and not seen[command] then
        seen[command] = true
        commands[#commands + 1] = command
    end
end

local DEFAULT_BUTTON_COMMANDS = {
    ActionButton = "ACTIONBUTTON",
    MultiBarBottomLeftButton = "MULTIACTIONBAR1BUTTON",
    MultiBarBottomRightButton = "MULTIACTIONBAR2BUTTON",
    MultiBarRightButton = "MULTIACTIONBAR3BUTTON",
    MultiBarLeftButton = "MULTIACTIONBAR4BUTTON",
    MultiBar5Button = "MULTIACTIONBAR5BUTTON",
    MultiBar6Button = "MULTIACTIONBAR6BUTTON",
    MultiBar7Button = "MULTIACTIONBAR7BUTTON",
}

local BLIZZARD_BUTTON_PAGES = {
    ActionButton = "main",
    MultiBarBottomLeftButton = 6,
    MultiBarBottomRightButton = 5,
    MultiBarRightButton = 3,
    MultiBarLeftButton = 4,
    MultiBar5Button = 13,
    MultiBar6Button = 14,
    MultiBar7Button = 15,
}

-- ElvUI's current action-bar module exposes bars 1-10 and the three newer
-- retail bars 13-15. bindPrefix mirrors ElvUI's barDefaults.bindButtons so
-- ABO can discover the user's keys without depending on LibActionButton internals.
local ELVUI_BAR_MAP = {
    [1] = { page = "main", bindPrefix = "ACTIONBUTTON" },
    [2] = { page = 2, bindPrefix = "ELVUIBAR2BUTTON" },
    [3] = { page = 3, bindPrefix = "MULTIACTIONBAR3BUTTON" },
    [4] = { page = 4, bindPrefix = "MULTIACTIONBAR4BUTTON" },
    [5] = { page = 5, bindPrefix = "MULTIACTIONBAR2BUTTON" },
    [6] = { page = 6, bindPrefix = "MULTIACTIONBAR1BUTTON" },
    [7] = { page = 7, bindPrefix = "ELVUIBAR7BUTTON" },
    [8] = { page = 8, bindPrefix = "ELVUIBAR8BUTTON" },
    [9] = { page = 9, bindPrefix = "ELVUIBAR9BUTTON" },
    [10] = { page = 10, bindPrefix = "ELVUIBAR10BUTTON" },
    [13] = { page = 13, bindPrefix = "MULTIACTIONBAR5BUTTON" },
    [14] = { page = 14, bindPrefix = "MULTIACTIONBAR6BUTTON" },
    [15] = { page = 15, bindPrefix = "MULTIACTIONBAR7BUTTON" },
}

-- EllesmereUI Action Bars names its secure buttons by their authored action
-- slot. These ranges and binding prefixes mirror its BAR_CONFIG/BINDING_MAP.
-- The first twelve buttons are the paged main bar; the remaining ranges are
-- stable pages even though Ellesmere's visible bar labels use a different order.
local ELLESMERE_SLOT_MAP = {
    { first = 1, last = 12, page = "main", bindPrefix = "ACTIONBUTTON" },
    { first = 13, last = 24, page = 2, bindPrefix = "EUI_BAR9_BUTTON" },
    { first = 25, last = 36, page = 3, bindPrefix = "MULTIACTIONBAR3BUTTON" },
    { first = 37, last = 48, page = 4, bindPrefix = "MULTIACTIONBAR4BUTTON" },
    { first = 49, last = 60, page = 5, bindPrefix = "MULTIACTIONBAR2BUTTON" },
    { first = 61, last = 72, page = 6, bindPrefix = "MULTIACTIONBAR1BUTTON" },
    { first = 109, last = 120, page = 10, bindPrefix = "EUI_BAR10_BUTTON" },
    { first = 145, last = 156, page = 13, bindPrefix = "MULTIACTIONBAR5BUTTON" },
    { first = 157, last = 168, page = 14, bindPrefix = "MULTIACTIONBAR6BUTTON" },
    { first = 169, last = 180, page = 15, bindPrefix = "MULTIACTIONBAR7BUTTON" },
}

local BLIZZARD_BUTTON_PREFIXES = {
    "ActionButton",
    "MultiBarBottomLeftButton",
    "MultiBarBottomRightButton",
    "MultiBarRightButton",
    "MultiBarLeftButton",
    "MultiBar5Button",
    "MultiBar6Button",
    "MultiBar7Button",
}

local ELVUI_BAR_IDS = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 13, 14, 15 }

local function AddOnIsLoaded(addonName)
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, addonName)
        if ok then
            return loaded and true or false
        end
    end
    if _G.IsAddOnLoaded then
        local ok, loaded = pcall(_G.IsAddOnLoaded, addonName)
        if ok then
            return loaded and true or false
        end
    end
    return false
end

local function CanonicalButtonID(page, index)
    index = tonumber(index)
    if not (page and index and index >= 1 and index <= 12) then
        return nil
    end
    if page == "main" then
        return "main:" .. tostring(index)
    end
    return "page:" .. tostring(page) .. ":" .. tostring(index)
end

local function GetEllesmereSlotInfo(buttonNumber)
    buttonNumber = tonumber(buttonNumber)
    if not buttonNumber then
        return nil
    end
    for _, info in ipairs(ELLESMERE_SLOT_MAP) do
        if buttonNumber >= info.first and buttonNumber <= info.last then
            return info, buttonNumber - info.first + 1
        end
    end
    return nil
end

function ABO._getKnownActionButtonInfo(btnOrName, slot)
    local name = type(btnOrName) == "string" and btnOrName or ABO._getButtonName(btnOrName)
    if not name then
        return nil
    end

    for prefix, page in pairs(BLIZZARD_BUTTON_PAGES) do
        local index = tonumber(name:match("^" .. prefix .. "(%d+)$"))
        if index then
            return {
                provider = "blizzard",
                canonicalID = CanonicalButtonID(page, index),
                bindingCommand = (DEFAULT_BUTTON_COMMANDS[prefix] or "") .. tostring(index),
                page = page,
                index = index,
            }
        end
    end

    local elvBar, elvIndex = name:match("^ElvUI_Bar(%d+)Button(%d+)$")
    elvBar, elvIndex = tonumber(elvBar), tonumber(elvIndex)
    local elvInfo = elvBar and ELVUI_BAR_MAP[elvBar]
    if elvInfo and elvIndex then
        return {
            provider = "elvui",
            canonicalID = CanonicalButtonID(elvInfo.page, elvIndex),
            bindingCommand = elvInfo.bindPrefix .. tostring(elvIndex),
            page = elvInfo.page,
            index = elvIndex,
        }
    end

    local eabNumber = tonumber(name:match("^EABButton(%d+)$"))
    if eabNumber then
        local eabInfo, eabIndex = GetEllesmereSlotInfo(eabNumber)
        if eabInfo then
            return {
                provider = "ellesmere",
                canonicalID = CanonicalButtonID(eabInfo.page, eabIndex),
                bindingCommand = eabInfo.bindPrefix .. tostring(eabIndex),
                page = eabInfo.page,
                index = eabIndex,
            }
        end
    end

    -- A BT4 frame ID identifies the physical button, not its current action
    -- slot. Use the physical ID for existing assignments and inherited keys.
    local btIndex = GetBartenderButtonIndex(name)
    if btIndex then
        local barID = math.floor((btIndex - 1) / 12) + 1
        local page = barID == 1 and "main" or barID
        local index = ((btIndex - 1) % 12) + 1
        local inherited = BARTENDER_INHERITED_BINDINGS[barID]
        return {
            provider = "bartender4",
            canonicalID = CanonicalButtonID(page, index),
            bindingCommand = inherited and (inherited .. index) or nil,
            page = page,
            index = index,
        }
    end

    return nil
end

function ABO._getCanonicalButtonID(btnOrName, slot)
    local info = ABO._getKnownActionButtonInfo(btnOrName, slot)
    return info and info.canonicalID or nil
end

function ABO._getAssignmentCanonicalID(storageKey, assignment)
    if type(assignment) ~= "table" then
        return nil
    end
    if type(assignment.canonicalID) == "string" and assignment.canonicalID ~= "" then
        return assignment.canonicalID
    end
    local parsedName
    if ABO._splitAssignmentStorageKey then
        local _context
        _context, parsedName = ABO._splitAssignmentStorageKey(storageKey)
    end
    local buttonName = assignment.buttonName or parsedName
    return ABO._getCanonicalButtonID(buttonName, assignment.slot)
end

function ABO._getActiveActionBarProvider()
    -- Prefer actual replacement frames over addon-loaded flags. Both ElvUI and
    -- Ellesmere can be installed with their action-bar module disabled, in which
    -- case their replacement buttons are not the active click targets.
    if _G.EABButton1 and (AddOnIsLoaded("EllesmereUIActionBars") or AddOnIsLoaded("EllesmereUI") or _G.EllesmereUI) then
        return "ellesmere", "EllesmereUI Action Bars"
    end
    if _G.ElvUI_Bar1Button1 and (AddOnIsLoaded("ElvUI") or _G.ElvUI) then
        return "elvui", "ElvUI"
    end
    if AddOnIsLoaded("Bartender4") then
        -- Bar 1 may be disabled; each configured bar has its own frames.
        for i = 1, 180 do
            if GetBartenderButtonIndex("BT4Button" .. i) and _G["BT4Button" .. i] then
                return "bartender4", "Bartender4"
            end
        end
    end
    return "blizzard", "Blizzard"
end

function ABO._getActiveActionBarProviderLabel()
    local _providerID, label = ABO._getActiveActionBarProvider()
    return label or "Blizzard"
end

function ABO._getBindingCommandsForButton(btn)
    local commands, seen = {}, {}
    if not btn or not btn.GetName then
        return commands
    end
    local name = btn:GetName()
    if not name then
        return commands
    end

    if GetBartenderButtonIndex(name) then
        ABO._addUniqueCommand(commands, seen, "CLICK " .. name .. ":Keybind")
    end
    ABO._addUniqueCommand(commands, seen, "CLICK " .. name .. ":LeftButton")
    ABO._addUniqueCommand(commands, seen, "CLICK " .. name .. ":AnyDown")
    ABO._addUniqueCommand(commands, seen, "CLICK " .. name .. ":AnyUp")

    if type(btn.commandName) == "string" then
        ABO._addUniqueCommand(commands, seen, btn.commandName)
    end
    if type(btn.bindingAction) == "string" then
        ABO._addUniqueCommand(commands, seen, btn.bindingAction)
    end
    if type(btn.GetBindingAction) == "function" then
        local ok, command = pcall(btn.GetBindingAction, btn)
        if ok then
            ABO._addUniqueCommand(commands, seen, command)
        end
    end

    local knownInfo = ABO._getKnownActionButtonInfo(btn, ABO._getButtonSlot(btn))
    if knownInfo and knownInfo.bindingCommand then
        ABO._addUniqueCommand(commands, seen, knownInfo.bindingCommand)
    end

    return commands
end

function ABO._addKeysForCommand(keys, seenKeys, command)
    if not (GetBindingKey and command) then
        return
    end
    local bindings = { GetBindingKey(command) }
    for _, key in ipairs(bindings) do
        if type(key) == "string" and key ~= "" and not seenKeys[key] then
            seenKeys[key] = true
            keys[#keys + 1] = key
        end
    end
end

function ABO._getKeysForButton(btn)
    local keys, seenKeys = {}, {}
    local commands = ABO._getBindingCommandsForButton(btn)
    for _, command in ipairs(commands) do
        ABO._addKeysForCommand(keys, seenKeys, command)
    end
    return keys
end

function ABO._addButton(results, seenFrames, btn, providerID)
    if not (btn and btn.GetName) then
        return
    end
    local name = btn:GetName()
    if not name or seenFrames[name] then
        return
    end
    local slot = ABO._getButtonSlot(btn)
    if not slot then
        return
    end
    local knownInfo = ABO._getKnownActionButtonInfo(btn, slot)
    if providerID == "bartender4" then bartenderSlots[btn] = slot end
    seenFrames[name] = true
    results[#results + 1] = {
        frame = btn,
        slot = slot,
        name = name,
        provider = providerID or (knownInfo and knownInfo.provider) or "unknown",
        canonicalID = knownInfo and knownInfo.canonicalID or nil,
    }
end

local function ScanBlizzardButtons(results, seenFrames)
    for _, prefix in ipairs(BLIZZARD_BUTTON_PREFIXES) do
        for i = 1, 12 do
            ABO._addButton(results, seenFrames, _G[prefix .. i], "blizzard")
        end
    end
end

local function ScanElvUIButtons(results, seenFrames)
    for _, bar in ipairs(ELVUI_BAR_IDS) do
        for index = 1, 12 do
            ABO._addButton(results, seenFrames, _G["ElvUI_Bar" .. bar .. "Button" .. index], "elvui")
        end
    end
end

local function ScanEllesmereButtons(results, seenFrames)
    for _, range in ipairs(ELLESMERE_SLOT_MAP) do
        for buttonNumber = range.first, range.last do
            ABO._addButton(results, seenFrames, _G["EABButton" .. buttonNumber], "ellesmere")
        end
    end
end

local function ScanBartenderButtons(results, seenFrames)
    -- Regular bars 1-10 and the three additional Retail bars 13-15.
    for bar = 1, 15 do
        if bar <= 10 or bar >= 13 then
            for i = (bar - 1) * 12 + 1, bar * 12 do
                ABO._addButton(results, seenFrames, _G["BT4Button" .. i], "bartender4")
            end
        end
    end
end

function ABO:InstallBartenderRefreshHooks()
    if not AddOnIsLoaded("Bartender4") then return end

    local function refresh()
        if self.pluginEnabled and self.ScheduleRefresh then
            self:ScheduleRefresh("bartender4", 0.05)
        end
    end

    local bt = _G.Bartender4
    if bt and hooksecurefunc and not self._bartenderLayoutHooks then
        local ok, bars = pcall(bt.GetModule, bt, "ActionBars", true)
        if ok and bars then
            self._bartenderLayoutHooks = true
            for _, method in ipairs({ "EnableBar", "DisableBar", "ReassignBindings", "ApplyConfig" }) do
                if type(bars[method]) == "function" then
                    hooksecurefunc(bars, method, refresh)
                end
            end
            if bt.ActionBar and type(bt.ActionBar.UpdateButtons) == "function" then
                hooksecurefunc(bt.ActionBar, "UpdateButtons", refresh)
            end
        end
    end

    -- LAB reports normal cooldown/visual redraws too. Only queue work when the
    -- effective slot on a Bartender button actually changes.
    if not self._bartenderSlotCallback then
        local lab = LibStub("LibActionButton-1.0", true)
        if lab and lab.RegisterCallback then
            lab.RegisterCallback(self, "OnButtonUpdate", function(_, button)
                if not GetBartenderButtonIndex(ABO._getButtonName(button)) then return end
                local slot = ABO._getButtonSlot(button) or 0
                local old = bartenderSlots[button]
                bartenderSlots[button] = slot
                if old ~= nil and old ~= slot then refresh() end
            end)
            self._bartenderSlotCallback = true
        end
    end
end

function ABO:GetActionButtons()
    local results, seenFrames = {}, {}
    local providerID = ABO._getActiveActionBarProvider()

    if providerID == "ellesmere" then
        ScanEllesmereButtons(results, seenFrames)
    elseif providerID == "elvui" then
        ScanElvUIButtons(results, seenFrames)
    elseif providerID == "bartender4" then
        ScanBartenderButtons(results, seenFrames)
    else
        ScanBlizzardButtons(results, seenFrames)
    end

    -- If a replacement addon has loaded but has not finished constructing its
    -- buttons yet, keep the addon functional on the Blizzard bar and let the
    -- delayed ADDON_LOADED/PLAYER_LOGIN refresh switch providers afterward.
    if #results == 0 and providerID ~= "blizzard" then
        ScanBlizzardButtons(results, seenFrames)
    end

    return results
end

function ABO._findActionButtonInfoByCanonicalID(canonicalID, buttons)
    if type(canonicalID) ~= "string" or canonicalID == "" then
        return nil
    end
    buttons = buttons or ABO:GetActionButtons()
    for _, info in ipairs(buttons) do
        if info.canonicalID == canonicalID then
            return info
        end
    end
    return nil
end

function ABO._findActionButtonInfoForAssignment(storageKey, assignment, buttons)
    if type(assignment) ~= "table" then
        return nil
    end
    buttons = buttons or ABO:GetActionButtons()
    local canonicalID = ABO._getAssignmentCanonicalID(storageKey, assignment)
    local canonicalMatch = ABO._findActionButtonInfoByCanonicalID(canonicalID, buttons)
    if canonicalMatch then
        return canonicalMatch
    end

    local parsedName
    if ABO._splitAssignmentStorageKey then
        local _context
        _context, parsedName = ABO._splitAssignmentStorageKey(storageKey)
    end
    local buttonName = assignment.buttonName or parsedName
    for _, info in ipairs(buttons) do
        if info.name == buttonName then
            return info
        end
    end
    return nil
end
