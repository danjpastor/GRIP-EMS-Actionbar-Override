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
    self._buildExecuteStringWrapper = function(engineSelf, compiledSteps)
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
        return originalBuildExecuteString(engineSelf, compiledSteps)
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
