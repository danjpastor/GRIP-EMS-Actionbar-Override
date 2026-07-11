local ADDON_NAME, NS = ...
local ABO = NS.ActionBarOverrides

function ABO:GetEMS()
    return _G.GRIPEMS
end

function ABO:GetPublicAPI()
    local ems = self:GetEMS()
    return ems and ems.API or nil
end

function ABO:GetDefaults()
    local ems = self:GetEMS()
    return (ems and ems.Defaults) or {}
end

function ABO:HasAPICapability(capability)
    local api = self:GetPublicAPI()
    if not (api and api.GetCapabilities and type(capability) == "string") then
        return false
    end
    local ok, caps = pcall(api.GetCapabilities, api)
    if not (ok and type(caps) == "table") then
        return false
    end
    for _, cap in ipairs(caps) do
        if cap == capability then
            return true
        end
    end
    return false
end

function ABO:IsRestricted()
    if InCombatLockdown and InCombatLockdown() then
        return true
    end
    local ems = self:GetEMS()
    local queue = ems and ems.OOCQueue
    if queue and queue.IsRestricted then
        local ok, restricted = pcall(queue.IsRestricted, queue)
        return ok and restricted and true or false
    end
    return false
end

function ABO:GetSequenceListSnapshot()
    local api = self:GetPublicAPI()
    if api and api.GetSequenceList then
        local ok, list = pcall(api.GetSequenceList, api)
        if ok and type(list) == "table" then
            return list
        end
    end

    local ems = self:GetEMS()
    local engine = ems and ems.Engine
    if engine and engine.GetSequenceList then
        local ok, list = pcall(engine.GetSequenceList, engine)
        if ok and type(list) == "table" then
            return list
        end
    end
    return {}
end

function ABO:InvalidateSequenceCaches(seqName)
    if seqName == nil or seqName == "" then
        self._sequenceStepsSnapshotCache = {}
        self._stepDetailsCache = {}
        self._autoIconCache = {}
        return
    end

    seqName = tostring(seqName)
    if type(self._sequenceStepsSnapshotCache) == "table" then
        self._sequenceStepsSnapshotCache[seqName] = nil
    end
    if type(self._stepDetailsCache) == "table" then
        local prefix = seqName .. "|"
        for key in pairs(self._stepDetailsCache) do
            if type(key) == "string" and key:sub(1, #prefix) == prefix then
                self._stepDetailsCache[key] = nil
            end
        end
    end
    if type(self._autoIconCache) == "table" then
        local prefix = seqName .. "|"
        for key in pairs(self._autoIconCache) do
            if type(key) == "string" and key:sub(1, #prefix) == prefix then
                self._autoIconCache[key] = nil
            end
        end
    end
end

function ABO:GetSequenceStepsSnapshot(seqName)
    if type(seqName) ~= "string" or seqName == "" then
        return nil
    end

    self._sequenceStepsSnapshotCache = self._sequenceStepsSnapshotCache or {}
    local cached = self._sequenceStepsSnapshotCache[seqName]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end

    local api = self:GetPublicAPI()
    if api and api.GetSequenceSteps then
        local ok, steps = pcall(api.GetSequenceSteps, api, seqName)
        if ok and type(steps) == "table" then
            self._sequenceStepsSnapshotCache[seqName] = steps
            return steps
        end
    end

    self._sequenceStepsSnapshotCache[seqName] = false
    return nil
end

function ABO:GetSequenceMacroIndexSnapshot(seqName)
    if type(seqName) ~= "string" or seqName == "" then
        return nil
    end
    local api = self:GetPublicAPI()
    if api and api.GetSequenceMacroIndex then
        local ok, macroIndex = pcall(api.GetSequenceMacroIndex, api, seqName)
        if ok then
            return tonumber(macroIndex)
        end
    end
    return nil
end

function ABO:GetSequenceInfoSnapshot(seqName)
    if type(seqName) ~= "string" or seqName == "" then
        return nil
    end
    local api = self:GetPublicAPI()
    if api and api.GetSequenceInfo then
        local ok, info = pcall(api.GetSequenceInfo, api, seqName)
        if ok and type(info) == "table" then
            return info
        end
    end

    local entry = self:GetSequenceEntryCompat(seqName)
    local data = entry and entry.data
    if not data then
        return nil
    end
    return {
        name = seqName,
        disabled = data.disabled and true or false,
        description = data.description,
        author = data.author,
        specID = data.specID,
        version = data.version,
    }
end

function ABO:GetSequenceEntryCompat(seqName)
    local ems = self:GetEMS()
    local engine = ems and ems.Engine
    return engine and engine.sequences and engine.sequences[seqName] or nil
end

function ABO:GetActiveVersionCompat(seqData)
    local ems = self:GetEMS()
    local engine = ems and ems.Engine
    if engine and engine.GetActiveVersion and seqData then
        local ok, version = pcall(engine.GetActiveVersion, engine, seqData)
        if ok then
            return version
        end
    end
    return nil
end

function ABO:SanitizeSequenceNameCompat(seqName)
    local ems = self:GetEMS()
    local engine = ems and ems.Engine
    if engine and engine.SanitizeName then
        local ok, sanitized = pcall(engine.SanitizeName, engine, seqName)
        if ok and sanitized then
            return sanitized
        end
    end
    return tostring(seqName or ""):gsub("[^%w_]", "_")
end

function ABO:ResolveSequenceButtonCompat(seqName, variantIdx)
    local info = self:GetSequenceInfoSnapshot(seqName)
    if not info or info.disabled then
        return nil
    end
    local d = self:GetDefaults()
    local prefix = d.BUTTON_PREFIX or "GRIPEMS_"
    local variantSuffix = d.VARIANT_BUTTON_SUFFIX or "_Variant"
    local baseName = prefix .. self:SanitizeSequenceNameCompat(seqName)
    if variantIdx then
        return _G[baseName .. variantSuffix .. tonumber(variantIdx)]
    end
    return _G[baseName]
end

function ABO:NotifyEMSKeybindChanged(seqName, key)
    local ems = self:GetEMS()
    if ems and ems.Fire then
        pcall(ems.Fire, ems, "KEYBIND_CHANGED", seqName, key)
    end
end

function ABO:PrintMessage(msg)
    if NS and NS.Print then
        NS:Print(msg)
    elseif DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00cc66GRIP-EMS Actionbar Overrides:|r " .. tostring(msg))
    end
end
