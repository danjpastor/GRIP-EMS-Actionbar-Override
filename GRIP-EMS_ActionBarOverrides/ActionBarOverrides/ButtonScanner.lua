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

function ABO._getButtonSlot(btn)
    if not btn then
        return nil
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
    if sv.onlyEmptySlots and not ABO._isActionSlotEmpty(slot) then
        return nil
    end
    if not ABO._resolveSequenceButton(assignment.seqName, assignment.variantIdx) then
        return nil
    end
    return {
        seqName = assignment.seqName,
        variantIdx = assignment.variantIdx,
        source = "assigned",
        assignment = assignment,
        storageKey = storageKey,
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

function ABO._getBindingCommandsForButton(btn)
    local commands, seen = {}, {}
    if not btn or not btn.GetName then
        return commands
    end
    local name = btn:GetName()
    if not name then
        return commands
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

    for prefix, commandPrefix in pairs(DEFAULT_BUTTON_COMMANDS) do
        local idx = name:match("^" .. prefix .. "(%d+)$")
        if idx then
            ABO._addUniqueCommand(commands, seen, commandPrefix .. idx)
            break
        end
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

function ABO._addButton(results, seenFrames, btn)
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
    seenFrames[name] = true
    results[#results + 1] = { frame = btn, slot = slot, name = name }
end

function ABO:GetActionButtons()
    local results, seenFrames = {}, {}

    local patterns = {
        "ActionButton",
        "MultiBarBottomLeftButton",
        "MultiBarBottomRightButton",
        "MultiBarRightButton",
        "MultiBarLeftButton",
        "MultiBar5Button",
        "MultiBar6Button",
        "MultiBar7Button",
    }
    for _, prefix in ipairs(patterns) do
        for i = 1, 12 do
            ABO._addButton(results, seenFrames, _G[prefix .. i])
        end
    end

    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("ElvUI") then
        for bar = 1, 10 do
            for slot = 1, 12 do
                ABO._addButton(results, seenFrames, _G["ElvUI_Bar" .. bar .. "Button" .. slot])
            end
        end
    end

    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Bartender4") then
        for i = 1, 120 do
            ABO._addButton(results, seenFrames, _G["BT4Button" .. i])
        end
    end

    return results
end
