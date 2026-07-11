local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local D = GRIPEMS and GRIPEMS.Defaults or {}
local L = LibStub("AceLocale-3.0"):GetLocale("GRIP-EMS", true)
local ABO = NS.ActionBarOverrides

function ABO:GetSequenceOverrideKey(seqName)
    if not seqName then
        return nil
    end
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and sv.enabled and overrides) then
        return nil
    end

    for storageKey, assignment in pairs(overrides) do
        local active, btnName = ABO._storageKeyMatchesActiveContext(storageKey)
        if active and type(assignment) == "table" and assignment.seqName == seqName then
            local key = assignment.keybind
            if not key and btnName and _G[btnName] then
                key = ABO._getPrimaryRawKeyForButton(_G[btnName])
            end
            if key then
                return key
            end
        end
    end
    return nil
end

function ABO:ClearOverridesForSequence(seqName)
    local sv = ABO._ensureSV()
    local overrides = ABO._getSlotOverrides(sv, true)
    if not (sv and overrides and seqName) then
        return 0
    end
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Overrides can only be edited out of combat.")
        return 0
    end

    local cleared = 0
    for storageKey, assignment in pairs(overrides) do
        if type(assignment) == "table" and assignment.seqName == seqName then
            local _contextKey, btnName = ABO._splitAssignmentStorageKey(storageKey)
            overrides[storageKey] = nil
            self:HideOverlay(btnName or storageKey)
            cleared = cleared + 1
        end
    end

    if cleared > 0 then
        -- Rebuild secure bindings immediately so a cleared slot cannot keep
        -- firing through a stale SetBindingClick owner.
        self:Refresh("sequence-overrides-cleared")
        self:NotifyEMSKeybindChanged(seqName, nil)
        ABO:PrintMessage("Override cleared for " .. tostring(seqName) .. " (" .. tostring(cleared) .. " slot(s))")
    end
    return cleared
end

function ABO._setDropHighlight(btn, show)
    if not btn then
        return
    end
    if show then
        if not btn._gripABODropHighlight then
            local tex = btn:CreateTexture(nil, "OVERLAY")
            tex:SetAllPoints(btn)
            tex:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
            tex:SetBlendMode("ADD")
            tex:SetAlpha(0.85)
            btn._gripABODropHighlight = tex
        end
        btn._gripABODropHighlight:Show()
    elseif btn._gripABODropHighlight then
        btn._gripABODropHighlight:Hide()
    end
end
