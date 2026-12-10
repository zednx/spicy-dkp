-- Spicy Loot Rolls: the two looks, as in Spicy Kill Streaks.
--   Classic WoW (the default): WoW's dialog frame and tooltip edges, gold Friz headings, Blizzard buttons.
--   Modern (saved as "spicy"): flat and warm, Bangers headings, the chilli-orange accent.
-- Windows are built in the current look; switching theme rebuilds them (ui.setTheme).
local _, ns = ...
local T = {}
ns.theme = T
local core = ns.core

T.C = {
  bg = { 0.086, 0.071, 0.059 }, panel = { 0.125, 0.10, 0.085 }, field = { 0.07, 0.06, 0.05 },
  border = { 0.29, 0.24, 0.20 }, accent = { 0.91, 0.33, 0.16 }, gold = { 0.95, 0.76, 0.31 },
  text = { 0.93, 0.90, 0.87 }, muted = { 0.66, 0.61, 0.56 }, on = { 0.35, 1, 0.48 },
  warn = { 1, 0.6, 0.24 }, line = { 0.2, 0.16, 0.12 },
}
T.CLASSIC_GOLD, T.CLASSIC_EDGE = { 1, 0.82, 0 }, { 0.6, 0.6, 0.6 }
T.CLASSIC_TEXT, T.CLASSIC_MUTED = { 0.95, 0.95, 0.95 }, { 0.66, 0.66, 0.66 }
local WHITE = "Interface\\Buttons\\WHITE8X8"
T.WHITE = WHITE
T.DIALOG = {
  bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
  tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 11, top = 11, bottom = 11 },
}
T.TOOLTIP = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

function T.classic()
  return not core.db or core.db.profile.theme ~= "spicy"
end

-- A colour by role, in the current look
function T.color(role)
  if T.classic() then
    if role == "gold" then return T.CLASSIC_GOLD end
    if role == "text" then return T.CLASSIC_TEXT end
    if role == "muted" then return T.CLASSIC_MUTED end
    if role == "on" then return { 0.12, 1, 0 } end
  end
  return T.C[role] or T.C.text
end

-- kind: "window", "card", "field", "chip", "strong" (a card with a gold or accent edge)
function T.paint(frame, kind, alpha)
  if T.classic() then
    if kind == "window" then
      frame:SetBackdrop(T.DIALOG)
      frame:SetBackdropColor(1, 1, 1, 1)
      frame:SetBackdropBorderColor(1, 1, 1, 1)
    else
      frame:SetBackdrop(T.TOOLTIP)
      local a = kind == "field" and 1 or 0.92
      frame:SetBackdropColor(0.03, 0.03, 0.07, a * (alpha or 1))
      local b = kind == "strong" and T.CLASSIC_GOLD or T.CLASSIC_EDGE
      frame:SetBackdropBorderColor(b[1], b[2], b[3], 1)
    end
    return
  end
  frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  local c = kind == "window" and T.C.bg or kind == "field" and T.C.field or T.C.panel
  frame:SetBackdropColor(c[1], c[2], c[3], alpha or 0.97)
  local b = kind == "strong" and T.C.accent or T.C.border
  frame:SetBackdropBorderColor(b[1], b[2], b[3], 1)
end

local LATIN = { enUS = true, enGB = true, deDE = true, frFR = true, esES = true, esMX = true, itIT = true, ptBR = true }
function T.font(fs, size, flags)
  local path = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
  if not T.classic() and LATIN[GetLocale and GetLocale() or "enUS"] then path = "Fonts\\ARIALN.TTF"; size = size + 1 end
  fs:SetFont(path, size, flags or "")
end

function T.text(parent, size, role, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  T.font(fs, size or 12)
  local c = type(role) == "table" and role or T.color(role or "text")
  fs:SetTextColor(c[1], c[2], c[3])
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

-- A heading: Bangers (Modern), or WoW's gold Friz with a shadow, a bit smaller (Classic WoW)
T.BANGERS = core.FONT_HEAD
function T.head(parent, size, text)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  if T.classic() then
    fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", math.floor(size * 0.66 + 0.5), "")
    fs:SetTextColor(T.CLASSIC_GOLD[1], T.CLASSIC_GOLD[2], T.CLASSIC_GOLD[3])
    fs:SetShadowOffset(1, -1)
    if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, 1) end
  else
    if not fs:SetFont(core.FONT_HEAD, size, "") then fs:SetFont(STANDARD_TEXT_FONT, size * 0.8, "OUTLINE") end
    fs:SetTextColor(T.C.gold[1], T.C.gold[2], T.C.gold[3])
  end
  fs:SetJustifyH("LEFT")
  if text then fs:SetText(text) end
  return fs
end

-- A small grey label in capitals (section names)
function T.label(parent, text)
  local fs = T.text(parent, 10, "muted")
  fs:SetText(text:upper())
  return fs
end

-- A button. kind: "primary" or "secondary". Classic WoW uses Blizzard's red button for both.
function T.button(parent, label, kind, onClick, width, height)
  local b
  height = height or 24
  if T.classic() then
    b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetText(label)
    local fs = b:GetFontString()
    local textW = fs and fs:GetStringWidth() or 0
    if type(textW) ~= "number" or textW < 1 then textW = #tostring(label or "") * 7 end
    b:SetSize(width or math.max(80, textW + 26), math.min(height, 24))
  else
    b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    local primary = kind == "primary"
    local bg = primary and T.C.accent or T.C.panel
    local edge = primary and T.C.accent or T.C.border
    b:SetBackdropColor(bg[1], bg[2], bg[3], 1)
    b:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
    local fs = b:CreateFontString(nil, "OVERLAY")
    T.font(fs, 12, "")
    local c = primary and { 0.1, 0.05, 0.03 } or T.C.text
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    b:SetText(label)
    b:SetSize(width or math.max(70, fs:GetStringWidth() + 24), height)
    b:SetScript("OnEnter", function(self) if self:IsEnabled() then self:SetBackdropBorderColor(T.C.gold[1], T.C.gold[2], T.C.gold[3], 1) end end)
    b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1) end)
  end
  b:SetScript("OnClick", onClick)
  hooksecurefunc(b, "SetEnabled", function(self, on) self:SetAlpha(on and 1 or 0.45) end)
  return b
end

-- An on/off switch with a label
function T.toggle(parent, label, value, onChange)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetHeight(24)
  local box = CreateFrame("Frame", nil, b, "BackdropTemplate")
  local knob = box:CreateTexture(nil, "OVERLAY")
  local fs = T.text(b, 12, "text")
  fs:SetText(label)
  if T.classic() then
    box:SetSize(18, 18)
    box:SetPoint("LEFT", 2, 0)
    box:SetBackdrop(T.TOOLTIP)
    box:SetBackdropColor(0, 0, 0, 1)
    knob:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    knob:SetSize(20, 20)
    knob:SetPoint("CENTER")
  else
    box:SetSize(28, 14)
    box:SetPoint("LEFT", 6, 0)
    box:SetBackdrop({ bgFile = WHITE })
    knob:SetSize(10, 10)
    knob:SetColorTexture(0.05, 0.05, 0.05, 1)
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    b:SetBackdropColor(T.C.panel[1], T.C.panel[2], T.C.panel[3], 1)
    b:SetBackdropBorderColor(T.C.border[1], T.C.border[2], T.C.border[3], 1)
  end
  fs:SetPoint("LEFT", box, "RIGHT", 8, 0)
  b:SetWidth(fs:GetStringWidth() + (T.classic() and 32 or 52))
  function b:Set(on)
    self.value = on and true or false
    if T.classic() then
      knob:SetShown(self.value)
    else
      local c = self.value and T.C.on or T.C.line
      box:SetBackdropColor(c[1], c[2], c[3], 1)
      knob:ClearAllPoints()
      knob:SetPoint(self.value and "RIGHT" or "LEFT", self.value and -2 or 2, 0)
    end
    local tc = T.color(self.value and "text" or "muted")
    fs:SetTextColor(tc[1], tc[2], tc[3])
  end
  b:SetScript("OnClick", function(self) self:Set(not self.value); if onChange then onChange(self.value) end end)
  b:Set(value)
  return b
end

-- An item icon with a quality-coloured edge and the item's tooltip
function T.itemIcon(parent, size)
  local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
  f:SetSize(size, size)
  f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
  f:SetBackdropColor(0, 0, 0, 1)
  f.tex = f:CreateTexture(nil, "ARTWORK")
  f.tex:SetPoint("TOPLEFT", 2, -2)
  f.tex:SetPoint("BOTTOMRIGHT", -2, 2)
  f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  function f:SetItem(info)
    self.info = info
    self.tex:SetTexture(info and info.icon or 134400)
    local r, g, b = core.qualityColor(info and info.quality)
    self:SetBackdropBorderColor(r, g, b, 1)
  end
  f:SetScript("OnEnter", function(self)
    if not self.info then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    pcall(GameTooltip.SetHyperlink, GameTooltip, self.info.str)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return f
end

-- A small rounded label: "Regular", "Can wear plate"... role: "gold", "warn", "muted", "on"
function T.chip(parent)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  f:SetHeight(16)
  f:SetBackdrop({ bgFile = WHITE })
  f.fs = T.text(f, 10, "muted")
  f.fs:SetPoint("CENTER")
  function f:Set(text, role)
    self.fs:SetText(text)
    local c = T.color(role or "muted")
    self.fs:SetTextColor(c[1], c[2], c[3])
    if role == "warn" then self:SetBackdropColor(0.23, 0.12, 0.05, 1)
    elseif role == "gold" then self:SetBackdropColor(0.17, 0.13, 0.05, 1)
    else self:SetBackdropColor(0.16, 0.13, 0.10, 1) end
    self:SetWidth(self.fs:GetStringWidth() + 12)
    self:Show()
  end
  return f
end

-- A window: movable, closes with Escape, a title bar in the look, a close button.
-- Returns the frame; put content below f.top (the y offset under the title bar).
local made = 0
function T.window(key, width, height, title, sub)
  made = made + 1
  local name = "SpicyLootRolls_" .. key .. "_" .. made
  local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  f:SetSize(width, height)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint()
    core.db.profile.pos[key] = { point, rel, x, y }
  end)
  local pos = core.db.profile.pos[key]
  if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
  tinsert(UISpecialFrames, name)
  T.paint(f, "window")
  local inset = T.classic() and 14 or 0
  local barH = sub and 52 or 40
  if not T.classic() then
    local bar = f:CreateTexture(nil, "BORDER")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(barH)
    bar:SetColorTexture(1, 1, 1, 1)
    pcall(bar.SetGradient, bar, "HORIZONTAL", CreateColor(0.23, 0.06, 0.05, 1), CreateColor(0.15, 0.08, 0.19, 1))
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
    line:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
    line:SetHeight(2)
    line:SetColorTexture(T.C.accent[1], T.C.accent[2], T.C.accent[3], 1)
  else
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 22, -(barH + inset - 2))
    line:SetPoint("TOPRIGHT", -22, -(barH + inset - 2))
    line:SetHeight(1)
    line:SetColorTexture(T.CLASSIC_GOLD[1], T.CLASSIC_GOLD[2], T.CLASSIC_GOLD[3], 0.3)
  end
  local chilli = f:CreateTexture(nil, "OVERLAY")
  chilli:SetTexture(core.MEDIA .. "Chilli")
  chilli:SetSize(24, 24)
  chilli:SetPoint("TOPLEFT", 12 + inset, -(8 + inset))
  f.title = T.head(f, 26, title)
  f.title:SetPoint("TOPLEFT", chilli, "TOPRIGHT", 8, T.classic() and -3 or 2)
  if sub then
    f.sub = T.text(f, 11, "muted")
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
    f.sub:SetText(sub)
  end
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", T.classic() and -6 or -2, T.classic() and -6 or -2)
  close:SetScript("OnClick", function() f:Hide() end)
  f.inset = inset
  f.top = -(barH + inset + 8)
  f.pad = 14 + inset
  return f
end

-- A scrolling list area inside a window: returns the scroll frame and its content frame
function T.scroll(parent, x, y, w, h)
  local sf = CreateFrame("ScrollFrame", nil, parent)
  sf:SetPoint("TOPLEFT", x, y)
  sf:SetSize(w, h)
  local content = CreateFrame("Frame", nil, sf)
  content:SetSize(w, h)
  sf:SetScrollChild(content)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local max = math.max(0, content:GetHeight() - self:GetHeight())
    local v = math.min(max, math.max(0, self:GetVerticalScroll() - delta * 30))
    self:SetVerticalScroll(v)
  end)
  sf:SetClipsChildren(true)
  return sf, content
end

-- A one-line text box (shift-clicking an item while it has focus puts the link in)
T.linkBoxes = {}
function T.editBox(parent, width)
  local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  e:SetSize(width, 24)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal)
  e:SetTextInsets(8, 8, 0, 0)
  T.paint(e, "field")
  e:SetScript("OnEscapePressed", e.ClearFocus)
  T.linkBoxes[#T.linkBoxes + 1] = e
  return e
end

local function insertLink(link)
  for _, e in ipairs(T.linkBoxes) do
    if e:HasFocus() then e:Insert(link) return true end
  end
end
-- (one hook: on newer clients ChatEdit_InsertLink just calls ChatFrameUtil.InsertLink)
if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", insertLink)
elseif ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", insertLink) end
