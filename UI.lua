-- UI: one window to paste an import string, preview which action button
-- each spell goes on, apply or undo, and copy a spell snapshot for the web app.
local _, ns = ...

local frame, editBox, preview, autoCheck, modeLabel
local previewSpecIndex -- index into profile.specs; nil = current spec

local STATUS_TEXT = {
	same = "|cff808080already there|r",
	new = "|cff40ff40empty slot|r",
	replace = "|cffffd100replaces %s|r",
}

local function PreviewSpec()
	local profile = ns.db.profile
	if not profile or #profile.specs == 0 then return nil end
	if previewSpecIndex then return profile.specs[previewSpecIndex] end
	local current = ns.ProfileSpec(ns.CurrentSpecID())
	if current then return current end
	return profile.specs[1]
end

local function PreviewText()
	local profile = ns.db.profile
	if not profile then
		return "Paste the string from Bind Forge's |cffffffffExport for WoW|r tab above and press Import."
	end
	local spec = PreviewSpec()
	if not spec then return "The imported profile has no specs." end

	local lines = {}
	local currentID = ns.CurrentSpecID()
	local header = ("|cffffffff%s %s|r (%d actions)"):format(spec.specName or "?", spec.className or "", #spec.binds)
	if not spec.specID then
		header = header .. "  |cffff4040unknown spec name, can't apply|r"
	elseif spec.specID == currentID then
		header = header .. "  |cff40ff40your current spec|r"
	end
	lines[#lines + 1] = header
	if profile.skipped and profile.skipped > 0 then
		lines[#lines + 1] = ("|cffff8040%d binds in the string were unreadable and left out.|r"):format(profile.skipped)
	end
	lines[#lines + 1] = " "

	for _, row in ipairs(ns.Plan(spec)) do
		local status
		if row.problem == "error" then
			status = "|cffff4040skipped: " .. row.message .. "|r"
		else
			status = STATUS_TEXT[row.status]
			if row.status == "replace" then status = status:format(ns.DescribeAction(row.current)) end
			if row.problem == "warning" then
				status = status .. "  |cffff8040(" .. row.message .. ")|r"
			end
		end
		lines[#lines + 1] = ("|cff4fc3f7%s|r  %s%s  %s"):format(row.bind.key,
			row.label and ("|cffaaaaaa" .. row.label .. "|r  ") or "", row.bind.value, status)
	end
	return table.concat(lines, "\n")
end

function ns.RefreshWindow()
	if not frame or not frame:IsShown() then return end
	preview.text:SetText(PreviewText())
	preview.child:SetHeight(preview.text:GetStringHeight() + 8)
	autoCheck:SetChecked(ns.db.autoApply)
	local profile = ns.db.profile
	frame.prevSpec:SetEnabled(profile ~= nil and #profile.specs > 1)
	frame.nextSpec:SetEnabled(profile ~= nil and #profile.specs > 1)
	local spec = PreviewSpec()
	frame.apply:SetEnabled(spec ~= nil and spec.specID ~= nil and spec.specID == ns.CurrentSpecID())
	frame.undo:SetEnabled(ns.CanUndo())
end

local function SetMode(text)
	modeLabel:SetText(text)
end

local function Import()
	local profile, err = ns.DecodeProfile(editBox:GetText())
	if not profile then
		ns.Print(err)
		return
	end
	ns.db.profile = profile
	previewSpecIndex = nil
	editBox:SetText("")
	SetMode("Paste an Export for WoW string:")
	local resolved = 0
	for _, spec in ipairs(profile.specs) do
		if spec.specID then resolved = resolved + 1 end
	end
	ns.Print("Imported %d specs (%d recognized). Check the preview, then press Apply.", #profile.specs, resolved)
	ns.RefreshWindow()
end

function ns.ShowSpellExport()
	local text, err = ns.ExportSpells()
	if not text then
		ns.Print(err)
		return
	end
	SetMode("Spell snapshot: press Ctrl+C, then paste it into Bind Forge.")
	editBox:SetText(text)
	editBox:SetFocus()
	editBox:HighlightText()
end

local function StepSpec(delta)
	local profile = ns.db.profile
	if not profile or #profile.specs == 0 then return end
	local index = previewSpecIndex
	if not index then
		index = 1
		local current = ns.ProfileSpec(ns.CurrentSpecID())
		for i, spec in ipairs(profile.specs) do
			if spec == current then index = i end
		end
	end
	previewSpecIndex = (index - 1 + delta) % #profile.specs + 1
	ns.RefreshWindow()
end

local function Button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

local function Create()
	frame = CreateFrame("Frame", "BindForgeFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(560, 520)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:SetScript("OnShow", ns.RefreshWindow)
	frame.TitleText:SetText("BindForge")
	tinsert(UISpecialFrames, "BindForgeFrame")

	modeLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	modeLabel:SetPoint("TOPLEFT", 16, -34)
	modeLabel:SetText("Paste an Export for WoW string:")

	-- Import / export text box.
	local inputScroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
	inputScroll:SetPoint("TOPLEFT", 16, -54)
	inputScroll:SetPoint("TOPRIGHT", -36, -54)
	inputScroll:SetHeight(80)
	local inputBg = inputScroll:CreateTexture(nil, "BACKGROUND")
	inputBg:SetAllPoints()
	inputBg:SetColorTexture(0, 0, 0, 0.5)
	editBox = CreateFrame("EditBox", nil, inputScroll)
	editBox:SetMultiLine(true)
	editBox:SetAutoFocus(false)
	editBox:SetFontObject(ChatFontSmall)
	editBox:SetWidth(500)
	editBox:SetMaxLetters(0)
	editBox:SetScript("OnEscapePressed", editBox.ClearFocus)
	inputScroll:SetScrollChild(editBox)
	inputScroll:SetScript("OnMouseDown", function() editBox:SetFocus() end)

	local import = Button(frame, "Import", 90, Import)
	import:SetPoint("TOPLEFT", inputScroll, "BOTTOMLEFT", 0, -8)
	local clear = Button(frame, "Clear", 70, function()
		editBox:SetText("")
		SetMode("Paste an Export for WoW string:")
	end)
	clear:SetPoint("LEFT", import, "RIGHT", 6, 0)
	local export = Button(frame, "Export spells", 120, ns.ShowSpellExport)
	export:SetPoint("TOPRIGHT", inputScroll, "BOTTOMRIGHT", 0, -8)

	-- Preview.
	local previewLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	previewLabel:SetPoint("TOPLEFT", import, "BOTTOMLEFT", 0, -14)
	previewLabel:SetText("Preview")
	frame.prevSpec = Button(frame, "<", 28, function() StepSpec(-1) end)
	frame.prevSpec:SetPoint("LEFT", previewLabel, "RIGHT", 10, 0)
	frame.nextSpec = Button(frame, ">", 28, function() StepSpec(1) end)
	frame.nextSpec:SetPoint("LEFT", frame.prevSpec, "RIGHT", 2, 0)

	preview = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
	preview:SetPoint("TOPLEFT", previewLabel, "BOTTOMLEFT", 0, -8)
	preview:SetPoint("BOTTOMRIGHT", -36, 74)
	local previewBg = preview:CreateTexture(nil, "BACKGROUND")
	previewBg:SetAllPoints()
	previewBg:SetColorTexture(0, 0, 0, 0.3)
	preview.child = CreateFrame("Frame", nil, preview)
	preview.child:SetSize(500, 10)
	preview:SetScrollChild(preview.child)
	preview.text = preview.child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	preview.text:SetPoint("TOPLEFT", 4, -4)
	preview.text:SetWidth(492)
	preview.text:SetJustifyH("LEFT")

	-- Actions.
	frame.apply = Button(frame, "Apply to current spec", 170, function() ns.ApplyCurrentSpec(true) end)
	frame.apply:SetPoint("BOTTOMLEFT", 16, 40)
	frame.undo = Button(frame, "Undo", 80, function() ns.Undo(true) end)
	frame.undo:SetPoint("LEFT", frame.apply, "RIGHT", 6, 0)

	autoCheck = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
	autoCheck:SetPoint("BOTTOMLEFT", 12, 10)
	autoCheck.text:SetText("Keep applied specs up to date when I import a new string")
	autoCheck:SetScript("OnClick", function(self) ns.db.autoApply = self:GetChecked() end)

	local note = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	note:SetPoint("BOTTOMRIGHT", -16, 18)
	note:SetText("Keybindings are never changed")
end

function ns.ShowWindow()
	if not frame then Create() end
	frame:Show()
	ns.RefreshWindow()
end

function ns.ToggleWindow()
	if frame and frame:IsShown() then
		frame:Hide()
	else
		ns.ShowWindow()
	end
end
