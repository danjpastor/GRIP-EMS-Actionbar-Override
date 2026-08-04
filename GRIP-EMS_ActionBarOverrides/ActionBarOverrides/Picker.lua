local ADDON_NAME, NS = ...
local GRIPEMS = NS.GRIPEMS or _G.GRIPEMS
local ABO = NS.ActionBarOverrides

local PICKER_ROWS = math.min(12, ABO.PICKER_ROWS or 12)
local MENU_WIDTH = 270
local ROW_HEIGHT = 20
local CONTENT_PAD = 10
local CLOSE_GRACE_SECONDS = 0.25

function ABO:HidePickerMenu()
    if self.pickerFrame then
        self.pickerFrame:Hide()
    end
end

local function applyFlyoutBackdrop(frame)
    if not frame or not frame.SetBackdrop then
        return
    end
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    if frame.SetBackdropColor then
        frame:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
    end
    if frame.SetBackdropBorderColor then
        frame:SetBackdropBorderColor(0.55, 0.55, 0.55, 1)
    end
end

local function createMenuRow(parent, templateText, fontObject)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(MENU_WIDTH - (CONTENT_PAD * 2), ROW_HEIGHT)

    row.marker = row:CreateFontString(nil, "OVERLAY", fontObject or "GameFontHighlightSmall")
    row.marker:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.marker:SetSize(16, ROW_HEIGHT)
    row.marker:SetJustifyH("CENTER")
    row.marker:SetText("")

    row.text = row:CreateFontString(nil, "OVERLAY", fontObject or "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", row.marker, "RIGHT", 2, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetText(templateText or "")

    if row.SetHighlightTexture then
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    end
    return row
end

local function createSeparator(parent)
    local sep = parent:CreateTexture(nil, "ARTWORK")
    sep:SetTexture("Interface\\Common\\UI-TooltipDivider-Transparent")
    sep:SetHeight(8)
    sep:SetPoint("LEFT", parent, "LEFT", CONTENT_PAD, 0)
    sep:SetPoint("RIGHT", parent, "RIGHT", -CONTENT_PAD, 0)
    return sep
end

local function setRowEnabled(row, enabled)
    if not row then
        return
    end
    if enabled then
        row:Enable()
        if row.text then
            row.text:SetTextColor(1, 1, 1, 1)
        end
        if row.marker then
            row.marker:SetTextColor(0.2, 1, 0.2, 1)
        end
    else
        row:Disable()
        if row.text then
            row.text:SetTextColor(0.55, 0.55, 0.55, 1)
        end
        if row.marker then
            row.marker:SetTextColor(0.55, 0.55, 0.55, 1)
        end
    end
end

local function positionFlyout(frame, button)
    frame:ClearAllPoints()

    local point, relativePoint, xOffset = "TOPLEFT", "TOPRIGHT", 6
    if button and button.GetRight and UIParent and UIParent.GetWidth then
        local right = button:GetRight()
        local uiWidth = UIParent:GetWidth()
        if right and uiWidth and (right + MENU_WIDTH + 12) > uiWidth then
            point, relativePoint, xOffset = "TOPRIGHT", "TOPLEFT", -6
        end
    end

    if button and button.GetObjectType then
        frame:SetPoint(point, button, relativePoint, xOffset, 2)
        return
    end

    if GetCursorPosition and UIParent and UIParent.GetEffectiveScale then
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale() or 1
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (x / scale) + 6, (y / scale) - 6)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

local function isMouseOver(frame)
    return frame and frame.IsShown and frame:IsShown() and frame.IsMouseOver and frame:IsMouseOver()
end

function ABO:CreatePickerMenu()
    if self.pickerFrame then
        return self.pickerFrame
    end

    local frame = CreateFrame("Frame", "GRIPEMS_ABOPicker", UIParent, "BackdropTemplate")
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(900)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetSize(MENU_WIDTH, 300)
    applyFlyoutBackdrop(frame)
    frame:Hide()

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", CONTENT_PAD, -8)
    frame.title:SetPoint("RIGHT", frame, "RIGHT", -32, 0)
    frame.title:SetJustifyH("LEFT")
    frame.title:SetText("Actionbar Override")

    frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    frame.close:SetSize(22, 22)
    frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -3)
    frame.close:SetScript("OnClick", function()
        ABO:HidePickerMenu()
    end)

    frame.subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame.subtitle:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -2)
    frame.subtitle:SetPoint("RIGHT", frame, "RIGHT", -CONTENT_PAD, 0)
    frame.subtitle:SetJustifyH("LEFT")

    frame.current = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.current:SetPoint("TOPLEFT", frame.subtitle, "BOTTOMLEFT", 0, -6)
    frame.current:SetPoint("RIGHT", frame, "RIGHT", -CONTENT_PAD, 0)
    frame.current:SetJustifyH("LEFT")

    frame.clear = createMenuRow(frame, "Clear Override", "GameFontHighlightSmall")
    frame.clear:SetScript("OnClick", function()
        if frame.storageKey then
            ABO:ClearOverrideForButton(frame.storageKey)
        elseif frame.btnName then
            ABO:ClearOverrideForButton(frame.btnName)
        end
        ABO:HidePickerMenu()
    end)

    frame.separatorTop = createSeparator(frame)

    frame.rows = {}
    for i = 1, PICKER_ROWS do
        local row = createMenuRow(frame, "", "GameFontHighlightSmall")
        row:SetScript("OnClick", function(self)
            if self.seqName and frame.sourceButton then
                ABO:AssignSequenceToButton(frame.sourceButton, self.seqName)
            end
            ABO:HidePickerMenu()
        end)
        frame.rows[i] = row
    end

    frame.separatorBottom = createSeparator(frame)

    frame.footer = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame.footer:SetJustifyH("LEFT")
    frame.footer:SetText("Mouse wheel scrolls")

    frame:SetScript("OnMouseWheel", function(_, delta)
        if not frame.names or #frame.names <= PICKER_ROWS then
            return
        end
        local maxOffset = math.max(0, #frame.names - PICKER_ROWS)
        if delta < 0 then
            frame.offset = math.min(maxOffset, (frame.offset or 0) + 1)
        else
            frame.offset = math.max(0, (frame.offset or 0) - 1)
        end
        ABO:RefreshPickerRows()
    end)

    frame:SetScript("OnUpdate", function(self, elapsed)
        if isMouseOver(self) or isMouseOver(self.sourceButton) then
            self.closeTimer = 0
            return
        end
        self.closeTimer = (self.closeTimer or 0) + (elapsed or 0)
        if self.closeTimer >= CLOSE_GRACE_SECONDS then
            ABO:HidePickerMenu()
        end
    end)

    frame:SetScript("OnHide", function()
        frame.sourceButton = nil
        frame.btnName = nil
        frame.storageKey = nil
        frame.slot = nil
        frame.currentSeqName = nil
        frame.closeTimer = 0
    end)

    if UISpecialFrames then
        UISpecialFrames[#UISpecialFrames + 1] = "GRIPEMS_ABOPicker"
    end

    self.pickerFrame = frame
    return frame
end

function ABO:RefreshPickerRows()
    local frame = self.pickerFrame
    if not frame then
        return
    end

    local names = frame.names or {}
    local offset = frame.offset or 0
    local currentName = frame.currentSeqName

    if #names == 0 then
        for i, row in ipairs(frame.rows) do
            row.seqName = nil
            row.marker:SetText("")
            if i == 1 then
                row.text:SetText("No active sequences found")
                setRowEnabled(row, false)
                row:Show()
            else
                row:Hide()
            end
        end
        frame.separatorBottom:ClearAllPoints()
        frame.separatorBottom:SetPoint("TOPLEFT", frame.rows[1], "BOTTOMLEFT", 0, -3)
        frame.separatorBottom:SetPoint("TOPRIGHT", frame.rows[1], "BOTTOMRIGHT", 0, -3)
        frame.footer:SetText("Create or enable a sequence first.")
        return
    end

    for i, row in ipairs(frame.rows) do
        local seqName = names[offset + i]
        if seqName then
            row.seqName = seqName
            row:Show()
            setRowEnabled(row, true)
            row.text:SetText(tostring(seqName))
            if currentName and currentName == seqName then
                row.marker:SetText("|cff33ff33X|r")
            else
                row.marker:SetText("")
            end
        else
            row.seqName = nil
            row.marker:SetText("")
            row:Hide()
        end
    end

    local visibleRows = math.min(#names, PICKER_ROWS)
    if visibleRows < 1 then
        visibleRows = 1
    end
    frame.separatorBottom:ClearAllPoints()
    frame.separatorBottom:SetPoint("TOPLEFT", frame.rows[visibleRows], "BOTTOMLEFT", 0, -3)
    frame.separatorBottom:SetPoint("TOPRIGHT", frame.rows[visibleRows], "BOTTOMRIGHT", 0, -3)

    if #names > PICKER_ROWS then
        frame.footer:SetText("Mouse wheel: " .. tostring(offset + 1) .. "-" .. tostring(math.min(#names, offset + PICKER_ROWS)) .. " / " .. tostring(#names))
    else
        frame.footer:SetText("Select a sequence")
    end
end

function ABO:LayoutPickerMenu()
    local frame = self.pickerFrame
    if not frame then
        return
    end

    frame.clear:ClearAllPoints()
    frame.separatorTop:ClearAllPoints()

    if frame.clear:IsShown() then
        frame.clear:SetPoint("TOPLEFT", frame.current, "BOTTOMLEFT", 0, -4)
        frame.clear:SetPoint("RIGHT", frame, "RIGHT", -CONTENT_PAD, 0)
        frame.separatorTop:SetPoint("TOPLEFT", frame.clear, "BOTTOMLEFT", 0, -3)
        frame.separatorTop:SetPoint("TOPRIGHT", frame.clear, "BOTTOMRIGHT", 0, -3)
    else
        frame.separatorTop:SetPoint("TOPLEFT", frame.current, "BOTTOMLEFT", 0, -7)
        frame.separatorTop:SetPoint("TOPRIGHT", frame.current, "BOTTOMRIGHT", 0, -7)
    end

    for i, row in ipairs(frame.rows) do
        row:ClearAllPoints()
        if i == 1 then
            row:SetPoint("TOPLEFT", frame.separatorTop, "BOTTOMLEFT", 0, -2)
        else
            row:SetPoint("TOPLEFT", frame.rows[i - 1], "BOTTOMLEFT", 0, -1)
        end
    end

    frame.footer:ClearAllPoints()
    frame.footer:SetPoint("TOPLEFT", frame.separatorBottom, "BOTTOMLEFT", 0, -1)
    frame.footer:SetPoint("RIGHT", frame, "RIGHT", -CONTENT_PAD, 0)
end

function ABO:ShowPickerMenu(btn, btnName, slot, current, names, storageKey)
    local frame = self:CreatePickerMenu()
    frame.sourceButton = btn
    frame.btnName = btnName
    frame.storageKey = storageKey
    frame.slot = slot
    frame.names = names or {}
    frame.offset = 0
    frame.currentSeqName = current and current.seqName or nil
    frame.closeTimer = 0

    local contextLabel = ABO.GetActiveFormContextLabel and ABO:GetActiveFormContextLabel() or "Normal/Caster"
    frame.subtitle:SetText(tostring(btnName) .. "  |cff888888slot " .. tostring(slot) .. " • " .. tostring(contextLabel) .. "|r")
    if current and current.seqName then
        frame.current:SetText("Current: " .. tostring(current.seqName))
        frame.clear:Show()
    else
        frame.current:SetText("Current: none")
        frame.clear:Hide()
    end

    self:LayoutPickerMenu()
    self:RefreshPickerRows()

    local rowCount = math.min(#(frame.names or {}), PICKER_ROWS)
    if rowCount < 1 then
        rowCount = 1
    end
    local clearHeight = frame.clear:IsShown() and (ROW_HEIGHT + 7) or 0
    local height = 8 + 16 + 14 + 22 + clearHeight + 10 + (rowCount * (ROW_HEIGHT + 1)) + 13 + 17 + 10
    frame:SetHeight(math.max(136, math.min(300, height)))

    positionFlyout(frame, btn)
    frame:Show()
    if frame.Raise then
        frame:Raise()
    elseif frame.SetFrameLevel then
        frame:SetFrameLevel(1000)
    end
end

function ABO:OpenPickerForButton(btn)
    local sv = ABO._ensureSV()
    if not (sv and sv.pickerOnRightClick and sv.editMode ~= false) then
        return
    end
    if ABO:IsRestricted() then
        ABO:PrintMessage("Actionbar Overrides can only be edited out of combat.")
        return
    end
    local btnName = ABO._getButtonName(btn)
    local slot = ABO._getButtonSlot(btn)
    if not (btnName and slot) then
        return
    end

    local overrides = ABO._getSlotOverrides(sv, true)
    local current, storageKey = ABO._getAssignmentForButton(overrides, btn, slot)
    local empty = ABO._isActionSlotEmpty(slot)
    local activeContextKey = ABO.GetActiveFormContextKey and ABO:GetActiveFormContextKey() or "normal"
    if not current and sv.onlyEmptySlots and activeContextKey ~= "skyriding" and not empty then
        return
    end

    local names = ABO._getSequenceNames()
    self:ShowPickerMenu(btn, btnName, slot, current, names, storageKey)
end
