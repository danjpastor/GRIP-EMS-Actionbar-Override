local ADDON_NAME, NS = ...
local ABO = NS.ActionBarOverrides



local function TrimText(value)
    if type(value) ~= "string" then
        return ""
    end
    return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function ConsumeLeadingConditionals(rest)
    local prefix = ""
    rest = tostring(rest or "")
    while true do
        local leading, conditional, trailing = rest:match("^(%s*)(%b[])(.*)$")
        if not conditional then
            break
        end
        prefix = prefix .. leading .. conditional
        rest = trailing or ""
    end
    return prefix, rest
end

local function SanitizeCommaCommandLine(line, commandPattern)
    local prefix, command, spacing, rest = line:match("^(%s*)(/[%a]+)(%s+)(.*)$")
    if not command then
        return line, false
    end
    if not command:lower():match(commandPattern) then
        return line, false
    end

    rest = rest or ""
    local condPrefix, spellPart = ConsumeLeadingConditionals(rest)

    local resetClause = ""
    if command:lower() == "/castsequence" then
        local reset, afterReset = spellPart:match("^(%s*reset=%S+%s*)(.*)$")
        if reset then
            resetClause = reset
            spellPart = afterReset or ""
        end
    end

    local tokens = {}
    local changed = false
    local pos = 1
    local len = #spellPart
    if spellPart:match(",%s*$") then
        changed = true
    end
    while pos <= len do
        local comma = spellPart:find(",", pos, true)
        local token
        if comma then
            token = spellPart:sub(pos, comma - 1)
            pos = comma + 1
        else
            token = spellPart:sub(pos)
            pos = len + 1
        end
        local cleaned = TrimText(token)
        if cleaned ~= "" then
            tokens[#tokens + 1] = cleaned
        else
            changed = true
        end
    end

    -- A trailing comma or duplicate comma is the common case that trips
    -- Blizzard's CastSequenceManager into calling C_Item.IsEquippableItem(nil).
    -- If nothing remains, make the line a no-op by removing it from the emitted
    -- macrotext instead of leaving an empty /castsequence command behind.
    if #tokens == 0 then
        if TrimText(spellPart) == "" then
            return "", true
        end
        return line, false
    end

    local rebuiltRest = condPrefix .. resetClause .. table.concat(tokens, ", ")
    local rebuilt = prefix .. command .. spacing .. rebuiltRest
    return rebuilt, changed or rebuilt ~= line
end

function ABO.SanitizeMacrotextForCastsequence(macrotext)
    if type(macrotext) ~= "string" or macrotext == "" then
        return macrotext, false
    end
    local changed = false
    local lines = {}
    for line in (macrotext .. "\n"):gmatch("([^\n]*)\n") do
        local cleaned = line
        local lineChanged = false
        cleaned, lineChanged = SanitizeCommaCommandLine(cleaned, "^/castsequence$")
        if not lineChanged then
            cleaned, lineChanged = SanitizeCommaCommandLine(cleaned, "^/castrandom$")
        end
        if lineChanged then
            changed = true
        end
        if cleaned ~= "" then
            lines[#lines + 1] = cleaned
        end
    end
    if not changed then
        return macrotext, false
    end
    return table.concat(lines, "\n"), true
end


function ABO:RecompileSequenceForMacrotextGuard(seqName)
    if type(seqName) ~= "string" or seqName == "" or not self._macrotextGuardsInstalled then
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    self._macrotextGuardRecompiled = self._macrotextGuardRecompiled or {}
    if self._macrotextGuardRecompiled[seqName] then
        return false
    end
    local ems = self:GetEMS()
    local engine = ems and ems.Engine
    if not (engine and engine.sequences and engine.sequences[seqName]) then
        return false
    end
    self._macrotextGuardRecompiled[seqName] = true
    if engine.RecompileSequence then
        local ok = pcall(engine.RecompileSequence, engine, seqName)
        return ok and true or false
    elseif engine.ReloadSequenceLive then
        local ok = pcall(engine.ReloadSequenceLive, engine, seqName)
        return ok and true or false
    end
    return false
end

function ABO:RecompileAssignedSequencesForMacrotextGuard()
    if not self._macrotextGuardsInstalled then
        return 0
    end
    if InCombatLockdown and InCombatLockdown() then
        return 0
    end
    local sv = self._ensureSV and self._ensureSV() or nil
    if not sv then
        return 0
    end
    local names = {}
    local function collect(overrides)
        if type(overrides) ~= "table" then
            return
        end
        for _, assignment in pairs(overrides) do
            if type(assignment) == "table" and type(assignment.seqName) == "string" and assignment.seqName ~= "" then
                names[assignment.seqName] = true
            end
        end
    end
    collect(sv.slotOverrides)
    if type(sv.profiles) == "table" then
        for _, profile in pairs(sv.profiles) do
            if type(profile) == "table" then
                collect(profile.slotOverrides)
            end
        end
    end
    local count = 0
    for seqName in pairs(names) do
        if self:RecompileSequenceForMacrotextGuard(seqName) then
            count = count + 1
        end
    end
    return count
end

function ABO:InstallMacrotextGuards()
    if self._macrotextGuardsInstalled then
        return true
    end
    local ems = self:GetEMS()
    local engine = ems and ems.Engine
    if not (engine and engine.BuildExecuteString) then
        return false
    end
    local originalBuildExecuteString = engine.BuildExecuteString
    local hookState = { active = true }
    self._macrotextHookState = hookState
    self._origBuildExecuteString = originalBuildExecuteString
    self._buildExecuteStringWrapper = function(engineSelf, compiledSteps, ...)
        local changedCount = 0
        if hookState.active and ABO.pluginEnabled and type(compiledSteps) == "table" then
            for _, step in ipairs(compiledSteps) do
                if type(step) == "table" and type(step.macrotext) == "string" then
                    local cleaned, changed = ABO.SanitizeMacrotextForCastsequence(step.macrotext)
                    if changed then
                        step.macrotext = cleaned or ""
                        changedCount = changedCount + 1
                    end
                end
            end
        end
        if changedCount > 0 then
            local msg = "Actionbar Overrides sanitized " .. tostring(changedCount) .. " /castsequence line(s) with empty comma entries before secure load."
            if ems and ems.Debug then
                pcall(ems.Debug, ems, msg)
            elseif NS and NS.Debug then
                NS:Debug(msg)
            end
        end
        return originalBuildExecuteString(engineSelf, compiledSteps, ...)
    end
    engine.BuildExecuteString = self._buildExecuteStringWrapper
    self._macrotextGuardsInstalled = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.1, function()
            if ABO and ABO.RecompileAssignedSequencesForMacrotextGuard then
                ABO:RecompileAssignedSequencesForMacrotextGuard()
            end
        end)
    elseif self.RecompileAssignedSequencesForMacrotextGuard then
        self:RecompileAssignedSequencesForMacrotextGuard()
    end
    return true
end

function ABO:UninstallMacrotextGuards()
    if self._macrotextHookState then
        self._macrotextHookState.active = false
    end
    local ems = self:GetEMS()
    local engine = ems and ems.Engine
    if engine and self._buildExecuteStringWrapper and engine.BuildExecuteString == self._buildExecuteStringWrapper then
        engine.BuildExecuteString = self._origBuildExecuteString
    end
    self._macrotextGuardsInstalled = nil
    self._macrotextHookState = nil
    self._buildExecuteStringWrapper = nil
    self._macrotextGuardRecompiled = {}
end

-- Explicit skyriding assignments use GRIP's compiled sequence button directly.
-- The compatibility body bypasses only GRIP's native pass-through decision and
-- makes its dismount prefix honor the game's autoDismountFlying mirror.
function ABO:PatchSkyridingOverrideClickBody(body)
    if type(body) ~= "string" or body == "" then
        return body, false
    end

    local passNeedle = "if skyriding then"
    local passMarker = 'local verdict = SecureCmdOptionParse("[@target,harm,nodead] seq; pass")'
    local passStart, passEnd
    local searchFrom = 1
    while true do
        local startPos, endPos = body:find(passNeedle, searchFrom, true)
        if not startPos then
            break
        end
        local markerPos = body:find(passMarker, endPos + 1, true)
        if markerPos and markerPos - endPos < 180 then
            passStart, passEnd = startPos, endPos
            break
        end
        searchFrom = endPos + 1
    end
    if not passStart then
        return body, false
    end

    local withPass = body:sub(1, passStart - 1)
        .. 'if skyriding and self:GetAttribute("aboSkyridingOverride") ~= "1" then'
        .. body:sub(passEnd + 1)

    local dismountNeedle = "if skyriding then"
    local dismountMarker = 'local mt = self:GetAttribute("macrotext")'
    local dismountStart, dismountEnd
    searchFrom = passStart + 1
    while true do
        local startPos, endPos = withPass:find(dismountNeedle, searchFrom, true)
        if not startPos then
            break
        end
        local markerPos = withPass:find(dismountMarker, endPos + 1, true)
        if markerPos and markerPos - endPos < 160 then
            dismountStart, dismountEnd = startPos, endPos
            break
        end
        searchFrom = endPos + 1
    end
    if not dismountStart then
        return body, false
    end

    local patched = withPass:sub(1, dismountStart - 1)
        .. 'if skyriding and drv and drv:GetAttribute("autodismount") == "1" then'
        .. withPass:sub(dismountEnd + 1)
    return patched, true
end

function ABO:RestoreSkyridingOverrideClickBody(body)
    if type(body) ~= "string" or body == "" then
        return body, false
    end
    local changed = false
    local function replaceLiteral(input, needle, replacement)
        local startPos, endPos = input:find(needle, 1, true)
        if not startPos then
            return input, false
        end
        return input:sub(1, startPos - 1) .. replacement .. input:sub(endPos + 1), true
    end

    local passPatched = 'if skyriding and self:GetAttribute("aboSkyridingOverride") ~= "1" then'
    local didChange
    body, didChange = replaceLiteral(body, passPatched, "if skyriding then")
    changed = changed or didChange

    local dismountPatched = 'if skyriding and drv and drv:GetAttribute("autodismount") == "1" then'
    body, didChange = replaceLiteral(body, dismountPatched, "if skyriding then")
    changed = changed or didChange
    return body, changed
end

function ABO:PatchSkyridingSequenceButton(btn)
    if not btn then
        return false
    end

    -- GRIP can rebuild a compiled sequence button after SEQUENCE_UPDATED. Re-read
    -- the current body every time instead of trusting an old per-button flag.
    -- Variant buttons do not carry _emsClickBody, so they borrow the base
    -- sequence body's current implementation.
    local sourceBody = btn._emsClickBody
    if not sourceBody and btn.seqName then
        local ems = self:GetEMS()
        local engine = ems and ems.Engine
        local entry = engine and engine.sequences and engine.sequences[btn.seqName]
        sourceBody = entry and entry.button and entry.button._emsClickBody
    end
    if type(sourceBody) ~= "string" or sourceBody == "" then
        return false
    end

    local unpatchedBody = sourceBody
    if sourceBody:find('self:GetAttribute("aboSkyridingOverride")', 1, true)
        or sourceBody:find('drv:GetAttribute("autodismount") == "1"', 1, true)
    then
        unpatchedBody = self:RestoreSkyridingOverrideClickBody(sourceBody)
    end
    local patchedBody, changed = self:PatchSkyridingOverrideClickBody(unpatchedBody)
    if not changed then
        return false
    end
    if not (SecureHandlerUnwrapScript and btn.WrapScript) then
        return false
    end

    self._skyridingClickBodyRecords = self._skyridingClickBodyRecords or {}
    local record = self._skyridingClickBodyRecords[btn]
    if not record then
        record = {}
        self._skyridingClickBodyRecords[btn] = record
    end

    -- If this exact body is already installed, only refresh the restoration
    -- snapshot. This avoids repeatedly unwrapping a secure script on every
    -- ordinary action-bar refresh.
    if record.lastPatchedBody == patchedBody and btn._aboSkyridingBodyPatched then
        record.originalBody = unpatchedBody
        record.originalEMSBody = btn._emsClickBody ~= nil and unpatchedBody or nil
        return true
    end

    if not pcall(SecureHandlerUnwrapScript, btn, "OnClick") then
        return false
    end
    if not pcall(btn.WrapScript, btn, btn, "OnClick", patchedBody) then
        -- Leave the sequence usable if the compatibility wrap fails.
        pcall(btn.WrapScript, btn, btn, "OnClick", unpatchedBody)
        btn._aboSkyridingBodyPatched = nil
        record.lastPatchedBody = nil
        return false
    end

    record.originalBody = unpatchedBody
    record.originalEMSBody = btn._emsClickBody ~= nil and unpatchedBody or nil
    record.lastPatchedBody = patchedBody
    if btn._emsClickBody ~= nil then
        btn._emsClickBody = patchedBody
    end
    btn._aboSkyridingBodyPatched = true
    return true
end

function ABO:SyncSkyridingSequenceTargets(activeTargets)
    if self:IsRestricted() then
        self.pendingRefresh = true
        return false
    end
    activeTargets = activeTargets or {}
    self._skyridingFlaggedTargets = self._skyridingFlaggedTargets or {}
    for target in pairs(self._skyridingFlaggedTargets) do
        if not activeTargets[target] then
            target:SetAttribute("aboSkyridingOverride", nil)
            self._skyridingFlaggedTargets[target] = nil
        end
    end
    for target in pairs(activeTargets) do
        if target and target.SetAttribute and self:PatchSkyridingSequenceButton(target) then
            target:SetAttribute("aboSkyridingOverride", "1")
            self._skyridingFlaggedTargets[target] = true
        end
    end
    return true
end

function ABO:UninstallSkyridingSequenceCompatibility()
    if self:IsRestricted() then
        return false
    end
    for target in pairs(self._skyridingFlaggedTargets or {}) do
        if target and target.SetAttribute then
            target:SetAttribute("aboSkyridingOverride", nil)
        end
    end
    self._skyridingFlaggedTargets = {}
    for btn, record in pairs(self._skyridingClickBodyRecords or {}) do
        if btn and record and record.originalBody and SecureHandlerUnwrapScript and btn.WrapScript then
            pcall(SecureHandlerUnwrapScript, btn, "OnClick")
            pcall(btn.WrapScript, btn, btn, "OnClick", record.originalBody)
            if record.originalEMSBody ~= nil then
                btn._emsClickBody = record.originalEMSBody
            end
            btn._aboSkyridingBodyPatched = nil
        end
    end
    self._skyridingClickBodyRecords = {}
    return true
end

function ABO:InstallCompatibilityBridge()
    local ems = self:GetEMS()
    if not ems then
        return false
    end

    -- The public Plugin API is intentionally read-only for secure buttons and keybind writes.
    -- These runtime hooks stay isolated here so the rest of the plugin uses API snapshots.
    ems.ActionBarOverrides = self

    if self.InstallSlashHook then
        self:InstallSlashHook()
    end
    if self.InstallKeybindHooks then
        self:InstallKeybindHooks()
    end
    if self.InstallSequenceListHooks then
        self:InstallSequenceListHooks()
    end
    if self.InstallKeybindTabIntegration then
        self:InstallKeybindTabIntegration()
    end
    if self.InstallMacrotextGuards then
        self:InstallMacrotextGuards()
    end
    return true
end
