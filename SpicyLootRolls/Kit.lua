-- Spicy Loot Rolls: the main window's controls, ported as they are from Spicy Kill Streaks' UI.lua
-- (so they look the same): a flat look, pill switches, dropdowns, sliders, segmented choices, and
-- cards that lay their items out in rows. Each control returns an item for a card:
-- { frame, height = n or fit = function(width) return height end }.
local _, ns = ...
local kit = {}
ns.kit = kit
local function core() return ns.core end
local skin = { native = false, classic = false }
local WHITE = "Interface\\Buttons\\WHITE8X8"
local COLORS = {
	bg = { 0.086, 0.071, 0.059 },
	panel = { 0.125, 0.10, 0.085 },
	field = { 0.07, 0.06, 0.05 },
	border = { 0.29, 0.24, 0.20 },
	accent = { 0.91, 0.33, 0.16 },
	gold = { 0.95, 0.76, 0.31 },
	text = { 0.93, 0.90, 0.87 },
	muted = { 0.66, 0.61, 0.56 },
	on = { 0.35, 1, 0.48 },
}
local NATIVE_TEXT, NATIVE_MUTED = { 1, 1, 1 }, { 0.62, 0.62, 0.62 }

local WHITE = "Interface\\Buttons\\WHITE8X8"
local COLORS = {
	bg = { 0.086, 0.071, 0.059 },
	panel = { 0.125, 0.10, 0.085 },
	field = { 0.07, 0.06, 0.05 },
	border = { 0.29, 0.24, 0.20 },
	accent = { 0.91, 0.33, 0.16 },
	gold = { 0.95, 0.76, 0.31 },
	text = { 0.93, 0.90, 0.87 },
	muted = { 0.66, 0.61, 0.56 },
	on = { 0.35, 1, 0.48 },
}

local DIALOG_BACKDROP = {
	bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
	tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 11, top = 11, bottom = 11 },
}
local TOOLTIP_BACKDROP = {
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
}
local CLASSIC_GOLD, CLASSIC_EDGE = { 1, 0.82, 0 }, { 0.6, 0.6, 0.6 }

local function paint(frame, color, alpha, border)
	if skin.classic then
		frame.classicLook = true
		if color == COLORS.bg then
			frame:SetBackdrop(DIALOG_BACKDROP)
			frame:SetBackdropColor(1, 1, 1, 1)
			frame:SetBackdropBorderColor(1, 1, 1, 1)
		else
			frame:SetBackdrop(TOOLTIP_BACKDROP)
			frame:SetBackdropColor(0.03, 0.03, 0.07, 0.92 * (alpha or 1))
			local b = border == COLORS.accent and CLASSIC_GOLD or CLASSIC_EDGE
			frame:SetBackdropBorderColor(b[1], b[2], b[3], 1)
		end
		return
	end
	frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	frame:SetBackdropColor(color[1], color[2], color[3], alpha or 0.97)
	local b = border or COLORS.border
	frame:SetBackdropBorderColor(b[1], b[2], b[3], 1)
end

local function font(fs, size, flags, path)
	fs:SetFont(path or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags or "")
end

local function text(parent, size, color, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	font(fs, size)
	local c = color or COLORS.text
	if skin.native then
		if c == COLORS.text then c = NATIVE_TEXT elseif c == COLORS.muted then c = NATIVE_MUTED end
	end
	if skin.classic and c == COLORS.gold then c = CLASSIC_GOLD end
	fs:SetTextColor(c[1], c[2], c[3])
	fs:SetJustifyH("LEFT")
	return fs
end

local function gradient(tex, r1, g1, b1, r2, g2, b2)
	tex:SetColorTexture(1, 1, 1, 1)
	local ok = CreateColor and pcall(tex.SetGradient, tex, "HORIZONTAL", CreateColor(r1, g1, b1, 1), CreateColor(r2, g2, b2, 1))
	if not ok then ok = pcall(tex.SetGradient, tex, "HORIZONTAL", r1, g1, b1, r2, g2, b2) end
	if not ok then tex:SetColorTexture(r1, g1, b1, 1) end
end

-- A flat button. kind: "primary" (orange), "secondary" (dark, bordered) or "ghost" (text only)
local function nativeButton(parent, label, onClick, width, height)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.text:SetPoint("CENTER", 0, 1)
	b.text:SetText(label)
	b:SetSize(width or math.max(90, (b.text:GetStringWidth() or 60) + 28), math.min(height or 22, 24))
	b:SetScript("OnClick", onClick)
	function b:SetLabel(t) self.text:SetText(t) end
	-- (the window's code marks the picked button by its border: here it stays lit)
	function b:SetBackdropBorderColor(r, g)
		if r == COLORS.accent[1] and g == COLORS.accent[2] then self:LockHighlight() else self:UnlockHighlight() end
	end
	function b:SetBackdropColor() end
	return b
end

local function makeButton(parent, label, onClick, kind, width, height)
	if skin.native and kind ~= "ghost" then return nativeButton(parent, label, onClick, width, height) end
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	kind = kind or "secondary"
	b.text = text(b, 13, kind == "ghost" and COLORS.gold or COLORS.text)
	b.text:SetPoint("CENTER")
	b.text:SetJustifyH("CENTER")
	b.text:SetText(label)
	if kind == "primary" then
		paint(b, { 0.76, 0.27, 0.12 }, 1, COLORS.accent)
	elseif kind == "secondary" then
		paint(b, { 0.17, 0.135, 0.115 }, 1, { 0.38, 0.31, 0.26 })
	end
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetPoint("TOPLEFT", 1, -1)
	hl:SetPoint("BOTTOMRIGHT", -1, 1)
	hl:SetColorTexture(1, 1, 1, kind == "ghost" and 0.04 or 0.08)
	b:SetSize(width or math.max(90, (b.text:GetStringWidth() or 60) + 32), height or 30)
	b:SetScript("OnClick", onClick)
	function b:SetLabel(t) self.text:SetText(t) end
	return b
end

-- A small "x" close button
local function makeClose(parent, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(28, 28)
	b.text = text(b, 18, COLORS.muted)
	b.text:SetPoint("CENTER", 0, 1)
	b.text:SetText("x")
	b:SetScript("OnEnter", function() b.text:SetTextColor(1, 1, 1) end)
	b:SetScript("OnLeave", function() b.text:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3]) end)
	b:SetScript("OnClick", onClick)
	return b
end


local changed = function() if kit.onChange then kit.onChange() end end

-- A round texture (a circle mask over a flat colour); square where the client has no masks
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local function circle(parent, size, layer)
	local t = parent:CreateTexture(nil, layer or "ARTWORK")
	t:SetSize(size, size)
	t:SetColorTexture(1, 1, 1, 1)
	if parent.CreateMaskTexture then
		pcall(function()
			local mask = parent:CreateMaskTexture()
			mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetAllPoints(t)
			t:AddMaskTexture(mask)
		end)
	end
	return t
end

-- A pill-shaped track: two round ends and a bar between them, all one colour
local function pill(parent, width, height)
	local p = { parts = {} }
	local left = circle(parent, height)
	left:SetPoint("TOPLEFT", 0, -2)
	local right = circle(parent, height)
	right:SetPoint("TOPLEFT", width - height, -2)
	local mid = parent:CreateTexture(nil, "ARTWORK")
	mid:SetPoint("TOPLEFT", height / 2, -2)
	mid:SetSize(width - height, height)
	p.parts = { left, right, mid }
	function p:SetColor(r, g, b) for _, t in ipairs(self.parts) do t:SetColorTexture(r, g, b, 1) end end
	p.anchor = left
	return p
end


-- A switch with a label and an optional line of description
local function toggle(label, desc, get, set)
		local f = CreateFrame("Button", nil, UIParent)
	local track = pill(f, 34, 18)
	local knob = circle(f, 14, "OVERLAY")
	local title = text(f, 13)
	title:SetPoint("TOPLEFT", 46, -3)
	title:SetText(label)
	local sub
	if desc then
		sub = text(f, 11, COLORS.muted)
		sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
		sub:SetText(desc)
	end
	local function refresh()
		local on = get() and true or false
		if on then
			track:SetColor(0.76, 0.27, 0.12)
			knob:SetColorTexture(1, 1, 1, 1)
		else
			track:SetColor(0.23, 0.19, 0.16)
			knob:SetColorTexture(0.75, 0.70, 0.65, 1)
		end
		knob:ClearAllPoints()
		knob:SetPoint("TOPLEFT", track.anchor, "TOPLEFT", on and 18 or 2, -2)
	end
	f:SetScript("OnClick", function()
		set(not get())
		refresh()
		changed()
	end)
	refresh()
	return {
		frame = f, refresh = refresh, label = label, desc = desc,
		fit = function(width)
			title:SetWidth(width - 50)
			if sub then sub:SetWidth(width - 50) end
			return sub and (24 + (sub:GetStringHeight() or 12)) or 24
		end,
	}
end

-- The shared popup list for dropdowns, and an invisible layer that closes it on outside clicks
local popup, catcher
local POPUP_ROWS = 12
local function closePopup()
	if popup then popup:Hide() end
	if catcher then catcher:Hide() end
end

local function openPopup(anchor, list, order, current, onPick)
	if not popup then
		catcher = CreateFrame("Button", nil, UIParent)
		catcher:SetAllPoints(UIParent)
		catcher:SetFrameStrata("FULLSCREEN")
		catcher:SetScript("OnClick", closePopup)
		catcher:Hide()
		popup = CreateFrame("Frame", "SpicyLootRollsDropdown", UIParent, "BackdropTemplate")
		popup:SetFrameStrata("FULLSCREEN_DIALOG")
		paint(popup, { 0.06, 0.05, 0.04 }, 1)
		popup:EnableMouse(true)
		popup:EnableMouseWheel(true)
		popup.rows = {}
		for i = 1, POPUP_ROWS do
			local row = CreateFrame("Button", nil, popup)
			row:SetHeight(24)
			row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 24)
			row:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * 24)
			row.text = text(row, 13)
			row.text:SetPoint("LEFT", 10, 0)
			row.mark = row:CreateTexture(nil, "BACKGROUND")
			row.mark:SetAllPoints()
			row.mark:SetColorTexture(COLORS.accent[1], COLORS.accent[2], COLORS.accent[3], 0.25)
			local hl = row:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(1, 1, 1, 0.08)
			popup.rows[i] = row
		end
		tinsert(UISpecialFrames, "SpicyLootRollsDropdown")
		popup:SetScript("OnHide", function() if catcher then catcher:Hide() end end)
	end
	popup.offset = 0
	if anchor.native then
		popup:SetBackdropColor(0, 0, 0, 0.95)
		popup:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
	else
		paint(popup, { 0.06, 0.05, 0.04 }, 1)
	end
	local function render()
		for i, row in ipairs(popup.rows) do
			local key = order[popup.offset + i]
			if key then
				row.text:SetText(list[key])
				if anchor.native then row.text:SetTextColor(1, 1, 1) else row.text:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3]) end
				row.mark:SetShown(key == current)
				row:SetScript("OnClick", function()
					closePopup()
					onPick(key)
				end)
				row:Show()
			else
				row:Hide()
			end
		end
	end
	popup:SetScript("OnMouseWheel", function(_, delta)
		popup.offset = math.max(0, math.min(#order - POPUP_ROWS, popup.offset - delta))
		render()
	end)
	-- Start scrolled to the current choice
	for i, key in ipairs(order) do
		if key == current then popup.offset = math.max(0, math.min(#order - POPUP_ROWS, i - 3)) end
	end
	render()
	popup:SetSize(math.max(anchor:GetWidth(), 180), math.min(#order, POPUP_ROWS) * 24 + 8)
	popup:ClearAllPoints()
	popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
	catcher:Show()
	popup:Show()
end

local function fieldLabel(f, label)
	local l = skin.native and f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall") or text(f, 11, COLORS.muted)
	l:SetJustifyH("LEFT")
	l:SetPoint("TOPLEFT", 0, 0)
	l:SetText(label)
	return l
end

-- A dropdown: a label, then a field showing the choice; click for the list
local function dropdown(label, list, order, get, set)
	local f = CreateFrame("Frame", nil, UIParent)
	fieldLabel(f, label)
	local b = CreateFrame("Button", nil, f, "BackdropTemplate")
	local native = skin.native
	b.native = native
	b:SetPoint("TOPLEFT", 0, -16)
	b:SetPoint("TOPRIGHT", 0, -16)
	local value = text(b, native and 12 or 13)
	value:SetPoint("LEFT", 10, 0)
	value:SetPoint("RIGHT", -28, 0)
	value:SetWordWrap(false)
	local arrow = b:CreateTexture(nil, "OVERLAY")
	if native then
		-- (Blizzard's round down-arrow button at the end of a dark field)
		paint(b, { 0, 0, 0 }, 0.55, { 0.42, 0.42, 0.42 })
		b:SetHeight(24)
		arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
		arrow:SetSize(22, 22)
		arrow:SetPoint("RIGHT", -1, 0)
	else
		paint(b, COLORS.field, 1)
		b:SetHeight(30)
		arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
		arrow:SetSize(14, 14)
		arrow:SetPoint("RIGHT", -8, 0)
		pcall(arrow.SetRotation, arrow, -math.pi / 2)
	end
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.05)
	local function refresh() value:SetText(list[get()] or tostring(get() or "")) end
	b:SetScript("OnClick", function()
		if popup and popup:IsShown() then closePopup() return end
		openPopup(b, list, order, get(), function(key)
			set(key)
			refresh()
			changed()
		end)
	end)
	refresh()
	return { frame = f, height = native and 42 or 48, refresh = refresh, labelled = true, label = label }
end

-- A slider with its value on the right
local function slider(label, min, max, step, get, set, isPercent)
	local f = CreateFrame("Frame", nil, UIParent)
	fieldLabel(f, label)
	local shown = text(f, 11, COLORS.gold)
	shown:SetPoint("TOPRIGHT", 0, 0)
	shown:SetJustifyH("RIGHT")
	local s = CreateFrame("Slider", nil, f, "BackdropTemplate")
	s:SetOrientation("HORIZONTAL")
	s:SetPoint("TOPLEFT", 0, -22)
	s:SetPoint("TOPRIGHT", 0, -22)
	if skin.native then
		-- (Blizzard's slider bar and its knob)
		s:SetHeight(17)
		s:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
			tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
		local knob = s:CreateTexture(nil, "OVERLAY")
		knob:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
		knob:SetSize(32, 32)
		s:SetThumbTexture(knob)
	else
		s:SetHeight(8)
		paint(s, COLORS.field, 1)
		s:SetThumbTexture(WHITE)
		local thumb = s:GetThumbTexture()
		if thumb then
			thumb:SetSize(10, 18)
			thumb:SetVertexColor(COLORS.accent[1], COLORS.accent[2], COLORS.accent[3], 1)
		end
	end
	s:SetMinMaxValues(min, max)
	s:SetValueStep(step)
	if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
	local function show(v)
		shown:SetText(isPercent and (math.floor(v * 100 + 0.5) .. "%") or tostring(v))
	end
	local quiet = false
	s:SetScript("OnValueChanged", function(_, v)
		v = math.floor(v / step + 0.5) * step
		show(v)
		if quiet then return end
		set(v)
		changed()
	end)
	s:EnableMouseWheel(true)
	s:SetScript("OnMouseWheel", function(self, delta) self:SetValue(self:GetValue() + delta * step) end)
	local function refresh()
		quiet = true
		s:SetValue(get())
		show(get())
		quiet = false
	end
	refresh()
	return { frame = f, height = 40, refresh = refresh, label = label }
end

-- A one-line text box; saves on Enter or when it loses focus
local function edit(label, get, set)
	local f = CreateFrame("Frame", nil, UIParent)
	fieldLabel(f, label)
	local native = skin.native
	local e = CreateFrame("EditBox", nil, f, native and "InputBoxTemplate" or "BackdropTemplate")
	if native then
		-- (the template draws its edges just outside the box)
		e:SetPoint("TOPLEFT", 6, -16)
		e:SetPoint("TOPRIGHT", 0, -16)
		e:SetHeight(24)
		e:SetFontObject(ChatFontNormal)
	else
		paint(e, COLORS.field, 1)
		e:SetPoint("TOPLEFT", 0, -16)
		e:SetPoint("TOPRIGHT", 0, -16)
		e:SetHeight(30)
		font(e, 13)
		e:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3])
		e:SetTextInsets(10, 10, 0, 0)
	end
	e:SetAutoFocus(false)
	local function save()
		set(e:GetText())
		changed()
	end
	e:SetScript("OnEnterPressed", function(self) save() self:ClearFocus() end)
	e:SetScript("OnEditFocusLost", save)
	e:SetScript("OnEscapePressed", function(self) self:SetText(get() or "") self:ClearFocus() end)
	local function refresh() e:SetText(get() or "") end
	refresh()
	return { frame = f, box = e, height = native and 42 or 48, refresh = refresh, labelled = true, label = label }
end

local function button(label, onClick, kind)
	local b = makeButton(UIParent, label, onClick, kind)
	return { frame = b, height = skin.native and 22 or 30, stretch = true, button = true, label = label }
end

-- Text that wraps to the card's width
local function para(str, size, color)
	local f = CreateFrame("Frame", nil, UIParent)
	local fs = text(f, size or 13, color)
	fs:SetPoint("TOPLEFT")
	fs:SetText(str)
	return {
		frame = f, fs = fs,
		fit = function(width)
			fs:SetWidth(width)
			return math.max(size or 13, fs:GetStringHeight() or 13) + 2
		end,
	}
end

local function gap(height) return { frame = CreateFrame("Frame", nil, UIParent), height = height or 6 } end

-- ---------------------------------------------------------------------------------------------
-- Cards and pages
-- ---------------------------------------------------------------------------------------------
local CARD_PAD, ITEM_GAP_X, ITEM_GAP_Y = 18, 18, 12

-- A card holds items laid out left to right in rows; `width` is a share of the row (default 1)
local function newCard(title)
	local card = { title = title, items = {} }
	function card:add(item, width)
		item.width = width or 1
		self.items[#self.items + 1] = item
		return item
	end
	-- The switches a bundle sets, under it (all shown for now; to review which to keep)
	function card:more(item, width)
		return self:add(item, width)
	end
	return card
end

-- Place a card's items inside `frame` at `width`; returns the card's height
-- look: the page's { tint, icon } for the title's icon and the divider under it (or nil)
local function layoutCard(frame, card, width, look)
	-- (WoW's settings: no box around a card, so less padding, and Blizzard's heading)
	local native = look and look.native
	local pad = native and 4 or CARD_PAD
	local inner = width - pad * 2
	local y = pad
	if card.title and not (native and look.pageLabel == card.title) then
		local x = pad
		if look and look.icon and not native then
			local icon = frame:CreateTexture(nil, "ARTWORK")
			icon:SetSize(15, 15)
			icon:SetPoint("TOPLEFT", pad, -pad + 1)
			icon:SetTexture(look.icon)
			icon:SetVertexColor(look.tint[1], look.tint[2], look.tint[3])
			x = x + 22
		end
		local t = native and frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge") or text(frame, 15, COLORS.gold)
		t:SetPoint("TOPLEFT", x, -pad + 2)
		t:SetText(card.title)
		if card.note then
			local n = text(frame, 11, COLORS.muted)
			n:SetPoint("TOPRIGHT", -pad, -pad + 1)
			n:SetText(card.note)
		end
		if look then
			local line = frame:CreateTexture(nil, "ARTWORK")
			if native then line:SetColorTexture(1, 1, 1, 0.14)
			else line:SetColorTexture(COLORS.border[1], COLORS.border[2], COLORS.border[3], 0.6) end
			line:SetHeight(1)
			line:SetPoint("TOPLEFT", pad, -(pad + 23))
			line:SetPoint("TOPRIGHT", -pad, -(pad + 23))
			y = y + 4
		end
		y = y + 28
	end
	local items = card.items
	local x, rowHeight, used = 0, 0, 0
	-- A button in a row with a labelled field (dropdown, text box) lines up with the field's box,
	-- below its label: which rows have one
	local labelledRow, row, rowUsed = {}, 1, 0
	for _, item in ipairs(items) do
		if rowUsed + item.width > 1.001 then row, rowUsed = row + 1, 0 end
		rowUsed = rowUsed + item.width
		if item.labelled then labelledRow[row] = true end
	end
	row = 1
	for _, item in ipairs(items) do
		local w = math.floor(inner * item.width - (item.width < 1 and ITEM_GAP_X * (1 - item.width) or 0))
		if used + item.width > 1.001 then
			y = y + rowHeight + ITEM_GAP_Y
			x, rowHeight, used = 0, 0, 0
			row = row + 1
		end
		local f = item.frame
		f:SetParent(frame)
		f:ClearAllPoints()
		local drop = (item.button and labelledRow[row]) and 16 or 0
		f:SetPoint("TOPLEFT", frame, "TOPLEFT", pad + x, -(y + drop))
		local h = item.fit and item.fit(w) or item.height or 24
		f:SetSize(w, h)
		f:Show()
		if look and look.labels and item.label then look.labels[item.label] = f end
		if look and look.demo and item.label then look.demo(f, item.label) end
		x = x + w + ITEM_GAP_X
		used = used + item.width
		rowHeight = math.max(rowHeight, h + drop)
	end
	return y + rowHeight + pad
end


local function segmented(label, options, get, set, note, onHover)
		local f = CreateFrame("Frame", nil, UIParent)
	local top = 0
	if label then
		fieldLabel(f, label)
		top = 16
	end
	local buttons = {}
	local line = note and text(f, 12, COLORS.muted) or nil
	local function refresh()
		local picked = get()
		for _, b in ipairs(buttons) do
			local on = b.key == picked
			if on then
				b:SetBackdropColor(0.23, 0.10, 0.06, 1)
				b.text:SetTextColor(1, 1, 1)
			else
				b:SetBackdropColor(COLORS.field[1], COLORS.field[2], COLORS.field[3], 1)
				b.text:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])
			end
			b.under:SetShown(on)
		end
		if line then line:SetText(note(picked)) end
	end
	for i, o in ipairs(options) do
		local b = CreateFrame("Button", nil, f, "BackdropTemplate")
		b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		b:SetBackdropBorderColor(COLORS.border[1], COLORS.border[2], COLORS.border[3], 1)
		b.key = o[1]
		b.text = text(b, 13)
		b.text:SetPoint("CENTER")
		b.text:SetJustifyH("CENTER")
		b.text:SetText(o[2])
		b.under = b:CreateTexture(nil, "OVERLAY")
		b.under:SetColorTexture(COLORS.accent[1], COLORS.accent[2], COLORS.accent[3], 1)
		b.under:SetPoint("BOTTOMLEFT", 1, 1)
		b.under:SetPoint("BOTTOMRIGHT", -1, 1)
		b.under:SetHeight(2)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.05)
		b:SetScript("OnClick", function()
			set(o[1])
			refresh()
			changed()
		end)
		if onHover then b:SetScript("OnEnter", function() onHover(o[1]) end) end
		buttons[i] = b
	end
	refresh()
	return {
		frame = f, refresh = refresh, label = label, desc = note and note(get()) or nil,
		fit = function(width)
			local w = (width - (#buttons - 1) * -1) / #buttons
			for i, b in ipairs(buttons) do
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", f, "TOPLEFT", math.floor((i - 1) * (w - 1)), -top)
				b:SetSize(math.floor(w), 30)
			end
			local h = top + 30
			if line then
				line:ClearAllPoints()
				line:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(h + 8))
				line:SetWidth(width)
				h = h + 8 + math.max(14, line:GetStringHeight() or 14)
			end
			return h
		end,
	}
end


kit.COLORS, kit.WHITE, kit.skin = COLORS, WHITE, skin
kit.paint, kit.font, kit.text, kit.gradient = paint, font, text, gradient
kit.makeButton, kit.makeClose, kit.circle = makeButton, makeClose, circle
kit.toggle, kit.dropdown, kit.slider, kit.edit, kit.button, kit.para, kit.gap = toggle, dropdown, slider, edit, button, para, gap
kit.segmented, kit.newCard, kit.layoutCard, kit.closePopup = segmented, newCard, layoutCard, closePopup
kit.fieldLabel = fieldLabel
