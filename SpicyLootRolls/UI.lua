-- Spicy Loot Rolls: the windows. Each is built the first time it opens (in the current look) and
-- redrawn by refresh() when something changes ("changed", "roll" and "popup" signals).
--   loot      tonight's loot list (the leader's home)       control   running a roll (addon check, chat rounds)
--   results   the ranked rolls and the award buttons        popup     a roll opened for you
--   bis       your BIS list                                 history   who got what
--   settings  look, flair, raid options                     news      patch notes
local _, ns = ...
local ui = {}
ns.ui = ui
local core, rules, h, T = ns.core, ns.rules, ns.history, ns.theme
local rolls = ns.rolls

ui.windows = {}
local build = {}

function ui.open(key)
  local f = ui.windows[key]
  if not f then
    f = build[key]()
    ui.windows[key] = f
  end
  f:Show()
  if f.refresh then f:refresh() end
  return f
end

function ui.close(key)
  if ui.windows[key] then ui.windows[key]:Hide() end
end

function ui.toggle(key)
  local f = ui.windows[key]
  if f and f:IsShown() then f:Hide() else ui.open(key) end
end

function ui.isOpen(key)
  return ui.windows[key] and ui.windows[key]:IsShown() or false
end

-- Switch the look: rebuild every window, reopening the ones that were open
function ui.setTheme(theme)
  core.db.profile.theme = theme
  local open = {}
  for key, f in pairs(ui.windows) do
    if f:IsShown() then open[#open + 1] = key end
    f:Hide()
  end
  ui.windows = {}
  for _, key in ipairs(open) do ui.open(key) end
  if ns.derby then ns.derby.reset() end
end

local function refreshOpen()
  for _, f in pairs(ui.windows) do
    if f:IsShown() and f.refresh then f:refresh() end
  end
end
core.listen("changed", refreshOpen)
core.listen("roll", refreshOpen)
core.listen("popup", function()
  if rolls.incoming then ui.open("popup") elseif ui.windows.popup then ui.windows.popup:Hide() end
end)
core.on("GET_ITEM_INFO_RECEIVED", function() C_Timer.After(0.2, refreshOpen) end)

-- ---------------------------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------------------------
local function clock(secs)
  secs = math.max(0, math.floor(secs or 0))
  return string.format("%d:%02d", math.floor(secs / 60), secs % 60)
end

local function hex(r, g, b)
  return string.format("%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local function classed(name, class)
  local r, g, b = core.classColor(class)
  return "|cff" .. hex(r, g, b) .. tostring(name) .. "|r"
end

local function colored(text, role)
  local c = T.color(role)
  return "|cff" .. hex(c[1], c[2], c[3]) .. text .. "|r"
end

local function itemName(info)
  local r, g, b = core.qualityColor(info.quality)
  return "|cff" .. hex(r, g, b) .. info.name .. "|r"
end

local function className(class)
  local name = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
  if type(name) == "string" then return name end
  return (type(class) == "string" and (class:sub(1, 1) .. class:sub(2):lower())) or "?"
end

-- A pool of rows: rows(i) makes or reuses row i
local function pool(make)
  local list = {}
  return function(i)
    if not list[i] then list[i] = make(i) end
    return list[i]
  end, list
end

local function hideFrom(list, n)
  for i = n, #list do list[i]:Hide() end
end

-- A card (panel) placed at x, y inside a window
local function card(parent, kind)
  local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  T.paint(c, kind or "card")
  return c
end

local function armorWord(info)
  local a = rules.armorType(info)
  return a and rules.ARMOR[a] or nil
end

-- Up to four stats: "+15 Intellect · +10 Spirit"
local function stats(info)
  local get = (C_Item and C_Item.GetItemStats) or GetItemStats
  if not get then return nil end
  local ok, t = pcall(get, info.link)
  if not ok or type(t) ~= "table" then return nil end
  local out = {}
  for key, v in pairs(t) do
    local label = _G[key]
    if type(v) == "number" and v > 0 and type(label) == "string" and #out < 4 and not key:match("RESISTANCE") then
      out[#out + 1] = "+" .. v .. " " .. label
    end
  end
  table.sort(out)
  return #out > 0 and table.concat(out, " · ") or nil
end

-- ---------------------------------------------------------------------------------------------
-- The loot list
-- ---------------------------------------------------------------------------------------------
local TEST_SCENARIOS = {
  { "solo", "Solo: a fake raid and its loot" }, { "rolls", "Rolls arriving" }, { "tie", "A tie" },
  { "lock", "BIS locked for you" }, { "pug", "Nobody has the addon" }, { "regular", "Modifiers: regular, bad luck, tax" },
  { "derby", "The Murloc Derby" },
}

function build.loot()
  local W, H = 600, 580
  local f = T.window("loot", W, H, "RAID LOOT", " ")
  local pad = f.pad
  local inner = W - pad * 2

  -- test mode banner
  f.banner = card(f, "strong")
  f.banner:SetSize(inner, 34)
  f.banner.text = T.text(f.banner, 11, "text")
  f.banner.text:SetPoint("LEFT", 10, 0)
  f.banner.text:SetPoint("RIGHT", -100, 0)
  f.banner.stop = T.button(f.banner, "Stop test", "secondary", function() ns.testMode.stop() end, 80, 22)
  f.banner.stop:SetPoint("RIGHT", -6, 0)

  -- tonight's modifiers
  f.modLabel = T.label(f, "Tonight's roll modifiers")
  f.mods = {}
  local mods = { { "regular", "Regular +5" }, { "badluck", "Bad luck +5 per lost roll" }, { "tax", "Winner tax -5 per win" } }
  local prev
  for i, m in ipairs(mods) do
    local t = T.toggle(f, m[2], false, function(on) rolls.setMod(m[1], on) end)
    t.key = m[1]
    if prev then t:SetPoint("LEFT", prev, "RIGHT", 6, 0) else t:SetPoint("TOPLEFT", f.modLabel, "BOTTOMLEFT", 0, -6) end
    prev = t
    f.mods[i] = t
  end

  -- the list
  f.head = {}
  for i, col in ipairs({ { "ITEM", 0 }, { "BIS", 330 }, { "STATUS", inner - 60 } }) do
    local fs = T.label(f, col[1])
    f.head[i] = fs
    fs.x = col[2]
  end
  f.sf, f.list = T.scroll(f, pad, -100, inner, 300)
  f.empty = T.text(f.list, 12, "muted")
  f.empty:SetPoint("TOP", 0, -30)
  f.empty:SetWidth(inner - 40)
  f.empty:SetWordWrap(true)
  f.empty:SetJustifyH("CENTER")
  f.row, f.rows = pool(function()
    local r = CreateFrame("Frame", nil, f.list)
    r:SetSize(inner, 46)
    r.icon = T.itemIcon(r, 34)
    r.icon:SetPoint("LEFT", 2, 0)
    r.name = T.text(r, 13, "text")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -1)
    r.name:SetWidth(280)
    r.sub = T.text(r, 11, "muted")
    r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
    r.sub:SetWidth(280)
    r.bis = T.text(r, 12, "gold")
    r.bis:SetPoint("LEFT", 330, 0)
    r.bis:SetWidth(40)
    r.bis:SetJustifyH("CENTER")
    r.status = T.text(r, 12, "muted")
    r.status:SetPoint("RIGHT", -4, 0)
    r.status:SetJustifyH("RIGHT")
    r.start = T.button(r, "Start roll", "primary", function() rolls.start(r.index); ui.open("control"); ui.open("results") end, 92, 24)
    r.start:SetPoint("RIGHT", -2, 0)
    r.open = CreateFrame("Button", nil, r)
    r.open:SetAllPoints(r.status)
    r.open:SetScript("OnClick", function() ui.open("control"); ui.open("results") end)
    r.remove = CreateFrame("Button", nil, r, "UIPanelCloseButton")
    r.remove:SetSize(20, 20)
    r.remove:SetPoint("RIGHT", r.start, "LEFT", -4, 0)
    r.remove:SetScript("OnClick", function() rolls.removeItem(r.index) end)
    r.remove:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Take it off the list"); GameTooltip:Show()
    end)
    r.remove:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.line = r:CreateTexture(nil, "BACKGROUND")
    r.line:SetPoint("BOTTOMLEFT")
    r.line:SetPoint("BOTTOMRIGHT")
    r.line:SetHeight(1)
    r.line:SetColorTexture(1, 1, 1, 0.07)
    return r
  end)

  -- adding an item by hand
  f.addBar = CreateFrame("Frame", nil, f)
  f.addBar:SetSize(inner, 28)
  f.addBox = T.editBox(f.addBar, inner - 170)
  f.addBox:SetPoint("LEFT")
  f.addBox:SetScript("OnEnterPressed", function(self)
    if rolls.addItem(self:GetText(), "added by hand") then self:SetText(""); self:ClearFocus() end
  end)
  f.addHint = T.text(f.addBox, 11, "muted")
  f.addHint:SetPoint("LEFT", 8, 0)
  f.addHint:SetText("Shift-click an item here")
  f.addBox:SetScript("OnTextChanged", function(self) f.addHint:SetShown(self:GetText() == "") end)
  local addOk = T.button(f.addBar, "Add", "primary", function()
    if rolls.addItem(f.addBox:GetText(), "added by hand") then f.addBox:SetText(""); f.addBox:ClearFocus() end
  end, 70, 24)
  addOk:SetPoint("LEFT", f.addBox, "RIGHT", 6, 0)
  local addCancel = T.button(f.addBar, "Done", "secondary", function() f.addBar:Hide(); f:refresh() end, 70, 24)
  addCancel:SetPoint("LEFT", addOk, "RIGHT", 6, 0)
  f.addBar:Hide()

  -- footer
  local footer = {}
  local function foot(label, fn)
    local b = T.button(f, label, "secondary", fn, nil, 24)
    footer[#footer + 1] = b
    return b
  end
  foot("Add item", function() f.addBar:Show(); f.addBox:SetFocus(); f:refresh() end)
  foot("My BIS list", function() ui.open("bis") end)
  foot("History", function() ui.open("history") end)
  foot("Settings", function() ui.open("settings") end)
  local testBtn = foot("Test", function() ui.testMenu(f.testBtn) end)
  f.testBtn = testBtn
  for i, b in ipairs(footer) do
    if i == 1 then b:SetPoint("BOTTOMLEFT", pad, pad - (T.classic() and 2 or 2))
    elseif i == #footer then b:SetPoint("BOTTOMRIGHT", -pad, pad - 2)
    else b:SetPoint("LEFT", footer[i - 1], "RIGHT", 6, 0) end
  end

  function f:refresh()
    local s = rolls.session()
    local roster = core.roster()
    local y = f.top
    -- subtitle
    local zone = GetRealZoneText and GetRealZoneText() or ""
    if core.isSecret(zone) then zone = "" end
    local n = s and #s.items or 0
    f.sub:SetText(table.concat({ zone ~= "" and zone or "Tonight", (s and s.date or core.today()),
      #roster .. " in " .. (IsInRaid() and "raid" or "group"), n .. (n == 1 and " item" or " items") }, " · "))
    -- banner
    if ns.test.active then
      f.banner:ClearAllPoints()
      f.banner:SetPoint("TOPLEFT", pad, y)
      f.banner.text:SetText(colored("TEST MODE", "gold") .. "  " .. (ns.test.label or "") .. " Nothing is saved or shared.")
      f.banner:Show()
      y = y - 42
    else
      f.banner:Hide()
    end
    -- modifiers
    f.modLabel:ClearAllPoints()
    f.modLabel:SetPoint("TOPLEFT", pad, y)
    local smods = s and s.mods or core.db.profile.mods
    for _, t in ipairs(f.mods) do t:Set(smods[t.key]) end
    y = y - 50
    -- add bar
    if f.addBar:IsShown() then
      f.addBar:ClearAllPoints()
      f.addBar:SetPoint("TOPLEFT", pad, y)
      y = y - 34
    end
    -- column heads and the list
    for _, fs in ipairs(f.head) do
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", pad + fs.x, y)
    end
    y = y - 16
    f.sf:ClearAllPoints()
    f.sf:SetPoint("TOPLEFT", pad, y)
    local listH = (H + y) - (pad + 38)
    f.sf:SetHeight(listH)
    local items = s and s.items or {}
    local leader = core.canLead()
    for i, it in ipairs(items) do
      local r = f.row(i)
      r.index = i
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -(i - 1) * 46)
      local info = core.itemInfo(it.item)
      r.icon:SetItem(info)
      r.name:SetText(itemName(info))
      local desc = rules.describe(info)
      r.sub:SetText((desc ~= "" and (desc .. " · ") or "") .. (it.source or ""))
      local bisCount = 0
      for _, m in ipairs(roster) do if m.guid and h.hasBis(m.guid, info.id) then bisCount = bisCount + 1 end end
      r.bis:SetText(bisCount > 0 and tostring(bisCount) or colored("–", "muted"))
      r.start:Hide(); r.remove:Hide(); r.status:Show(); r.open:Hide()
      if it.status == "new" then
        if leader then
          r.start:Show(); r.status:Hide()
          r.start:SetEnabled(rolls.current == nil)
          r.remove:Show()
        else
          r.status:SetText("Waiting")
        end
      elseif it.status == "rolling" then
        local cur = rolls.current
        local answered = 0
        if cur then for _ in pairs(cur.answers) do answered = answered + 1 end end
        local left = cur and (cur.ends - GetTime()) or 0
        r.status:SetText(colored("Rolling · " .. (left > 0 and clock(left) or "open") .. " · " .. answered .. "/" .. #roster, "on"))
        r.open:Show()
      elseif it.status == "done" then
        r.status:SetText("Won by " .. classed(it.winnerName, it.winnerClass) .. colored(" · " .. (it.tier or ""), "muted"))
      elseif it.status == "de" then
        r.status:SetText("Disenchanted")
      end
      r:Show()
    end
    hideFrom(f.rows, #items + 1)
    f.list:SetHeight(math.max(listH, #items * 46))
    f.empty:SetShown(#items == 0)
    f.empty:SetText(leader and "Nothing yet. Items go on the list when you open a loot window as raid leader or master looter, or when someone in the raid loots one. Add one by hand, or try /slr test."
      or "Nothing yet. The raid leader's loot shows up here.")
  end

  -- countdowns
  local acc = 0
  f:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc > 1 and rolls.current then acc = 0; self:refresh() end
  end)
  return f
end

-- The test menu (from the loot list's Test button)
function ui.testMenu(anchor)
  local m = ui.windows.testmenu
  if not m then
    m = CreateFrame("Frame", "SpicyLootRollsTestMenu", UIParent, "BackdropTemplate")
    T.paint(m, "card")
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetSize(250, #TEST_SCENARIOS * 24 + 44)
    tinsert(UISpecialFrames, "SpicyLootRollsTestMenu")
    for i, sc in ipairs(TEST_SCENARIOS) do
      local b = CreateFrame("Button", nil, m)
      b:SetSize(230, 22)
      b:SetPoint("TOPLEFT", 10, -10 - (i - 1) * 24)
      local fs = T.text(b, 12, "text")
      fs:SetPoint("LEFT", 4, 0)
      fs:SetText(sc[2])
      local hl = b:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints()
      hl:SetColorTexture(1, 1, 1, 0.08)
      b:SetScript("OnClick", function() m:Hide(); ns.testMode.start(sc[1]) end)
    end
    local stop = CreateFrame("Button", nil, m)
    stop:SetSize(230, 22)
    stop:SetPoint("BOTTOMLEFT", 10, 10)
    local fs = T.text(stop, 12, "muted")
    fs:SetPoint("LEFT", 4, 0)
    fs:SetText("Stop testing")
    stop:SetScript("OnClick", function() m:Hide(); ns.testMode.stop() end)
    ui.windows.testmenu = m
  end
  m:ClearAllPoints()
  m:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 4)
  m:SetShown(not m:IsShown())
end

-- ---------------------------------------------------------------------------------------------
-- Roll control (the leader): who has the addon, chat rounds, what was posted
-- ---------------------------------------------------------------------------------------------
function build.control()
  local W, H = 540, 600
  local f = T.window("control", W, H, "ROLL CONTROL", " ")
  local pad = f.pad
  local inner = W - pad * 2
  local y = f.top

  f.none = T.text(f, 13, "muted")
  f.none:SetPoint("TOP", 0, -120)
  f.none:SetText("No roll open. Start one from the loot list.")

  f.addonLabel = T.label(f, "Addon check")
  f.addonLabel:SetPoint("TOPLEFT", pad, y)
  f.addon = card(f)
  f.addon:SetPoint("TOPLEFT", pad, y - 16)
  f.addon:SetSize(inner, 104)
  f.addonText = T.text(f.addon, 12, "text")
  f.addonText:SetPoint("TOPLEFT", 10, -10)
  f.addonText:SetWidth(inner - 20)
  f.addonText:SetWordWrap(true)
  f.missing = T.text(f.addon, 12, "text")
  f.missing:SetPoint("TOPLEFT", f.addonText, "BOTTOMLEFT", 0, -6)
  f.missing:SetWidth(inner - 20)
  f.missing:SetWordWrap(true)
  f.tell = T.button(f.addon, "Tell them in raid chat", "secondary", function() rolls.tellMissing() end, nil, 22)
  f.tell:SetPoint("BOTTOMLEFT", 10, 8)
  f.recheck = T.button(f.addon, "Check again", "secondary", function() rolls.checkAddons() end, nil, 22)
  f.recheck:SetPoint("LEFT", f.tell, "RIGHT", 6, 0)
  f.tellHint = T.text(f.addon, 11, "muted")
  f.tellHint:SetPoint("LEFT", f.recheck, "RIGHT", 8, 0)
  f.tellHint:SetText("They /roll in the chat rounds below.")
  y = y - 132

  f.roundLabel = T.label(f, "Chat rounds (only for players without the addon)")
  f.roundLabel:SetPoint("TOPLEFT", pad, y)
  y = y - 16
  f.steps = {}
  local steps = { { "BIS" }, { "MS" }, { "OS" }, { "DE" } }
  for i, st in ipairs(steps) do
    local c = card(f)
    c:SetSize(inner, 36)
    c:SetPoint("TOPLEFT", pad, y - (i - 1) * 40)
    c.tier = st[1]
    c.name = T.text(c, 13, st[1] == "BIS" and "gold" or "text")
    c.name:SetPoint("LEFT", 10, 0)
    c.name:SetWidth(100)
    c.name:SetText(st[1] == "DE" and "Disenchant" or rules.TIER_LABEL[st[1]])
    c.state = T.text(c, 12, "muted")
    c.state:SetPoint("LEFT", 120, 0)
    c.state:SetWidth(inner - 240)
    c.btn = T.button(c, "Start", "secondary", function()
      local r = rolls.current
      if not r then return end
      if c.tier == "DE" then rolls.award(nil, true)
      elseif r.round == c.tier then rolls.endRound()
      else rolls.startRound(c.tier) end
    end, 100, 22)
    c.btn:SetPoint("RIGHT", -8, 0)
    f.steps[i] = c
  end
  y = y - 4 * 40 - 4
  f.note = T.text(f, 11, "muted")
  f.note:SetPoint("TOPLEFT", pad, y)
  f.note:SetWidth(inner)
  f.note:SetWordWrap(true)
  f.note:SetText("Popup answers and chat rolls end up in one result; the highest tier with any roll decides. With everyone on the addon, no rounds are needed.")
  y = y - 40

  f.postLabel = T.label(f, "Posted in raid chat")
  f.postLabel:SetPoint("TOPLEFT", pad, y)
  f.posted = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.posted:SetBackdrop({ bgFile = T.WHITE })
  f.posted:SetBackdropColor(0, 0, 0, 0.85)
  f.posted:SetPoint("TOPLEFT", pad, y - 16)
  f.posted:SetSize(inner, 66)
  f.postText = T.text(f.posted, 11, "text")
  f.postText:SetPoint("TOPLEFT", 8, -6)
  f.postText:SetWidth(inner - 16)
  f.postText:SetWordWrap(true)
  f.postText:SetSpacing(3)

  f.cancel = T.button(f, "Cancel roll", "secondary", function() rolls.cancel() end, nil, 24)
  f.cancel:SetPoint("BOTTOMLEFT", pad, pad - 2)
  f.results = T.button(f, "See results", "primary", function() ui.open("results") end, nil, 24)
  f.results:SetPoint("BOTTOMRIGHT", -pad, pad - 2)

  local parts = { f.addonLabel, f.addon, f.roundLabel, f.note, f.postLabel, f.posted, f.cancel, f.results }
  function f:refresh()
    local r = rolls.current
    for _, p in ipairs(parts) do p:SetShown(r ~= nil) end
    for _, c in ipairs(f.steps) do c:SetShown(r ~= nil) end
    f.none:SetShown(r == nil)
    if not r then f.sub:SetText(" ") return end
    f.sub:SetText(itemName(r.info) .. colored(" · " .. rules.describe(r.info), "muted"))
    local roster = core.roster()
    local have, answered = 0, 0
    for _, m in ipairs(roster) do if m.guid and rolls.addonUsers[m.guid] then have = have + 1 end end
    for _ in pairs(r.answers) do answered = answered + 1 end
    f.addonText:SetText(string.format("%s of %d raiders have Spicy Loot Rolls and answer in the popup straight away (%s so far).",
      colored(tostring(have), "gold"), #roster, colored(tostring(answered), "gold")))
    local missing = rolls.missing()
    if #missing == 0 then
      f.missing:SetText(colored("Everyone has it: no chat rounds needed.", "on"))
      f.tell:SetEnabled(false)
    else
      local names = {}
      for _, m in ipairs(missing) do names[#names + 1] = classed(m.name, m.class) end
      f.missing:SetText("Without it: " .. table.concat(names, ", "))
      f.tell:SetEnabled(true)
    end
    -- chat rounds
    local chatRolls = {}
    for g, x in pairs(r.rolls) do
      if x.chat then
        local a = r.answers[g]
        local tier = a and a.tier or "?"
        chatRolls[tier] = (chatRolls[tier] or 0) + 1
      end
    end
    for _, c in ipairs(f.steps) do
      local state = r.rounds[c.tier]
      local n = chatRolls[c.tier] or 0
      local function s(word) return n .. " /roll" .. (n == 1 and "" or "s") .. (word or "") end
      if c.tier == "DE" then
        c.state:SetText("If nobody wants it")
        c.btn:SetText("Disenchant")
      elseif state == "open" then
        c.state:SetText(colored("Open · " .. clock((r.roundEnds or 0) - GetTime()) .. " · " .. s(" so far"), "on"))
        c.btn:SetText("End round")
      elseif state == "done" then
        c.state:SetText(n > 0 and ("Done · " .. s()) or "No /rolls")
        c.btn:SetText("Again")
      else
        c.state:SetText("Not started")
        c.btn:SetText("Start")
      end
    end
    -- posted lines
    local lines = {}
    for i = math.max(1, #rolls.posted - 2), #rolls.posted do
      local p = rolls.posted[i]
      lines[#lines + 1] = (p.warning and "|cffff4800[Raid Warning] " or "|cffff7f00[Raid] ") .. p.text .. "|r"
    end
    f.postText:SetText(#lines > 0 and table.concat(lines, "\n") or colored("Nothing yet. Nothing is posted unless you click a button here.", "muted"))
  end
  local acc = 0
  f:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc > 0.5 and rolls.current then acc = 0; self:refresh() end
  end)
  return f
end

-- ---------------------------------------------------------------------------------------------
-- Results: ranked rolls, flags, the suggestion and the award buttons
-- ---------------------------------------------------------------------------------------------
local RAID_STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"

function build.results()
  local W, H = 680, 620
  local f = T.window("results", W, H, "ROLL RESULTS", " ")
  local pad = f.pad
  local inner = W - pad * 2
  local cols = { { "#", 0 }, { "PLAYER", 22 }, { "TIER", 150 }, { "ROLL", 200 }, { "MODIFIERS", 246 }, { "TOTAL", 352 }, { "NOTES", 402 } }
  for _, c in ipairs(cols) do
    local fs = T.label(f, c[1])
    fs:SetPoint("TOPLEFT", pad + c[2], f.top)
  end
  f.sf, f.list = T.scroll(f, pad, f.top - 16, inner, 300)
  f.none = T.text(f.list, 12, "muted")
  f.none:SetPoint("TOP", 0, -30)
  f.row, f.rows = pool(function()
    local r = CreateFrame("Button", nil, f.list, "BackdropTemplate")
    r:SetSize(inner, 40)
    r:SetBackdrop({ bgFile = T.WHITE, edgeFile = T.WHITE, edgeSize = 1 })
    r.rank = T.text(r, 12, "muted")
    r.rank:SetPoint("TOPLEFT", 4, -6)
    r.star = r:CreateTexture(nil, "OVERLAY")
    r.star:SetTexture(RAID_STAR)
    r.star:SetSize(12, 12)
    r.star:SetPoint("TOPLEFT", 22, -6)
    r.name = T.text(r, 13, "text")
    r.who = T.text(r, 10, "muted")
    r.who:SetPoint("TOPLEFT", 22, -22)
    r.tier = T.text(r, 12, "text")
    r.tier:SetPoint("TOPLEFT", 150, -6)
    r.roll = T.text(r, 12, "text")
    r.roll:SetPoint("TOPLEFT", 200, -6)
    r.mods = T.text(r, 10, "on")
    r.mods:SetPoint("TOPLEFT", 246, -6)
    r.mods:SetWordWrap(true)
    r.mods:SetWidth(100)
    r.total = T.text(r, 15, "text")
    r.total:SetPoint("TOPLEFT", 352, -4)
    r.chips = {}
    r:SetScript("OnClick", function()
      if f.picking then f.picked = r.guid; f:refresh() end
    end)
    return r
  end)

  f.lines = T.text(f, 11, "muted")
  f.lines:SetWidth(inner)
  f.lines:SetWordWrap(true)
  f.suggest = card(f, "strong")
  f.suggest:SetSize(inner, 46)
  f.suggestText = T.text(f.suggest, 12, "text")
  f.suggestText:SetPoint("LEFT", 10, 0)
  f.suggestText:SetWidth(inner - 20)
  f.suggestText:SetWordWrap(true)

  f.award = T.button(f, "Award", "primary", function()
    local guid = f.picked or (f.res and f.res.suggested and f.res.suggested.guid)
    if guid then f.picking, f.picked = false, nil; rolls.award(guid) end
  end, 170, 24)
  f.other = T.button(f, "Award to someone else...", "secondary", function()
    if not (core.isOfficer() or core.canLead()) then core.chat("Only officers and the raid leader can overrule.") return end
    f.picking = not f.picking
    if not f.picking then f.picked = nil end
    f:refresh()
  end, 180, 24)
  f.reroll = T.button(f, "Re-roll", "secondary", function() f.picking, f.picked = false, nil; rolls.reroll() end, 80, 24)
  f.de = T.button(f, "Disenchant", "secondary", function() f.picking, f.picked = false, nil; rolls.award(nil, true) end, 100, 24)
  f.award:SetPoint("BOTTOMLEFT", pad, pad + 18)
  f.other:SetPoint("LEFT", f.award, "RIGHT", 6, 0)
  f.reroll:SetPoint("LEFT", f.other, "RIGHT", 6, 0)
  f.de:SetPoint("BOTTOMRIGHT", -pad, pad + 18)
  f.foot = T.text(f, 11, "muted")
  f.foot:SetPoint("BOTTOMLEFT", pad, pad - 2)
  f.foot:SetText("Officers can overrule the result; the history notes who did it.")

  function f:refresh()
    local r = rolls.current
    local res = r and rolls.results(r)
    f.res = res
    local buttons = { f.award, f.other, f.reroll, f.de }
    for _, b in ipairs(buttons) do b:SetShown(r ~= nil) end
    f.suggest:SetShown(res ~= nil)
    if not r then
      f.sub:SetText(" ")
      hideFrom(f.rows, 1)
      f.none:SetText("No roll open.")
      f.none:Show()
      f.lines:SetText("")
      return
    end
    local answered = 0
    for _ in pairs(r.answers) do answered = answered + 1 end
    local left = r.ends - GetTime()
    f.sub:SetText(itemName(r.info) .. colored(" · " .. rules.describe(r.info) .. " · " .. (left > 0 and ("closes in " .. clock(left)) or "time's up")
      .. " · " .. answered .. " of " .. #core.roster() .. " answered", "muted"))
    local list = res.entries
    for i, e in ipairs(list) do
      local row = f.row(i)
      row.guid = e.guid
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 0, -(i - 1) * 42)
      local picked = f.picking and f.picked == e.guid
      if e.regular then row:SetBackdropColor(0.95, 0.76, 0.31, 0.10) else row:SetBackdropColor(0, 0, 0, 0) end
      if picked then row:SetBackdropBorderColor(1, 0.82, 0, 1)
      elseif f.picking then row:SetBackdropBorderColor(1, 1, 1, 0.15)
      else row:SetBackdropBorderColor(0, 0, 0, 0) end
      row.rank:SetText(i)
      row.star:SetShown(e.regular)
      row.name:ClearAllPoints()
      row.name:SetPoint("TOPLEFT", e.regular and 38 or 22, -5)
      row.name:SetText(classed(e.name, e.class))
      row.who:SetText(className(e.class) .. (e.armor and (" · " .. e.armor) or ""))
      row.tier:SetText(e.tier == "BIS" and colored("BIS", "gold") or e.tier)
      row.roll:SetText(e.roll)
      local mods = {}
      for _, m in ipairs(e.mods) do
        mods[#mods + 1] = colored((m.value > 0 and "+" or "-") .. math.abs(m.value) .. " " .. m.label, m.value > 0 and "on" or "warn")
      end
      row.mods:SetText(table.concat(mods, "\n"))
      row.total:SetText(e.total)
      -- chips: flags first (orange), then notes
      local chips = {}
      for _, fl in ipairs(e.flags) do chips[#chips + 1] = { fl, "warn" } end
      for _, n in ipairs(e.notes) do chips[#chips + 1] = { n, n == "Regular" and "gold" or "muted" } end
      local x, line = 402, 0
      for ci, ch in ipairs(chips) do
        local chip = row.chips[ci] or T.chip(row)
        row.chips[ci] = chip
        chip:Set(ch[1], ch[2])
        if x + chip:GetWidth() > inner - 2 and x > 402 then x, line = 402, line + 1 end
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", x, -4 - line * 18)
        x = x + chip:GetWidth() + 4
      end
      for ci = #chips + 1, #row.chips do row.chips[ci]:Hide() end
      row:Show()
    end
    hideFrom(f.rows, #list + 1)
    f.list:SetHeight(math.max(300, #list * 42))
    f.none:SetShown(#list == 0)
    f.none:SetText("No rolls yet. Answers from the popup and /rolls from chat show up here.")
    -- who passed, who's rolling, who hasn't answered
    local bits = {}
    if #res.passed > 0 then bits[#bits + 1] = "Passed: " .. table.concat(res.passed, ", ") end
    if #res.waiting > 0 then bits[#bits + 1] = "Rolling: " .. table.concat(res.waiting, ", ") end
    if #res.silent > 0 then bits[#bits + 1] = "No answer: " .. #res.silent end
    bits[#bits + 1] = "Order: tier, then players with nothing flagged, then total."
    f.lines:SetText(table.concat(bits, " · "))
    f.lines:ClearAllPoints()
    f.lines:SetPoint("TOPLEFT", f.sf, "BOTTOMLEFT", 0, -8)
    f.suggest:ClearAllPoints()
    f.suggest:SetPoint("TOPLEFT", f.lines, "BOTTOMLEFT", 0, -8)
    -- the suggestion
    local top = res.suggested
    local text
    if not top then
      text = colored("No rolls yet.", "muted")
    elseif res.tie then
      text = colored("Tie: ", "gold") .. list[1].name .. " and " .. list[2].name .. " both have " .. top.total .. ". Re-roll, or pick one."
    else
      local why = { top.tier == "?" and "tier unknown" or top.tier }
      if top.regular then why[#why + 1] = "regular" end
      text = colored("Suggested: " .. top.name, "gold") .. " (" .. table.concat(why, ", ") .. ")."
      local higher = {}
      for i = 2, #list do
        local e = list[i]
        if e.tier == top.tier and e.total > top.total and #e.flags > 0 then
          higher[#higher + 1] = e.name .. " (" .. e.flags[1]:lower() .. ")"
        end
      end
      if #higher > 0 then text = text .. " Scored higher but flagged: " .. table.concat(higher, ", ") .. "." end
      text = text .. " Your call."
    end
    f.suggestText:SetText(text)
    -- buttons
    local target
    if f.picking and f.picked then
      for _, e in ipairs(list) do if e.guid == f.picked then target = e end end
    end
    target = target or (not f.picking and top) or nil
    f.award:SetText(target and ("Award to " .. target.name) or (f.picking and "Pick a row" or "Award"))
    f.award:SetEnabled(target ~= nil)
    f.other:SetText(f.picking and "Cancel picking" or "Award to someone else...")
  end
  local acc = 0
  f:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc > 1 and rolls.current then acc = 0; self:refresh() end
  end)
  return f
end

-- ---------------------------------------------------------------------------------------------
-- The roll popup (every player)
-- ---------------------------------------------------------------------------------------------
function build.popup()
  local W = 400
  local f = T.window("popup", W, 330, "LOOT ROLL")
  local pad = f.pad
  local inner = W - pad * 2
  f.left = T.text(f, 12, "muted")
  f.left:SetPoint("TOPRIGHT", -(pad + 24), -(12 + f.inset))
  f.bar = f:CreateTexture(nil, "ARTWORK")
  f.bar:SetHeight(3)
  f.bar:SetPoint("TOPLEFT", pad, f.top + 6)
  f.bar:SetColorTexture(T.color("on")[1], T.color("on")[2], T.color("on")[3], 1)

  f.icon = T.itemIcon(f, 46)
  f.icon:SetPoint("TOPLEFT", pad, f.top - 4)
  f.name = T.text(f, 15, "text")
  f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, 0)
  f.name:SetWidth(inner - 60)
  f.desc = T.text(f, 12, "muted")
  f.desc:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
  f.stats = T.text(f, 12, { 0.12, 1, 0 })
  f.stats:SetPoint("TOPLEFT", f.desc, "BOTTOMLEFT", 0, -3)
  f.stats:SetWidth(inner - 60)

  local function line()
    local c = card(f)
    c:SetSize(inner, 28)
    c.fs = T.text(c, 12, "text")
    c.fs:SetPoint("LEFT", 10, 0)
    c.fs:SetWidth(inner - 20)
    c.fs:SetWordWrap(true)
    return c
  end
  f.bisLine, f.bonusLine, f.lockLine = line(), line(), line()

  f.buttons = {}
  local bw = (inner - 18) / 4
  for i, tier in ipairs({ "BIS", "MS", "OS", "PASS" }) do
    local b = T.button(f, tier == "BIS" and "BIS" or rules.TIER_LABEL[tier], i == 1 and "primary" or "secondary",
      function() rolls.choose(tier) end, bw, 30)
    b.tier = tier
    f.buttons[i] = b
  end
  f.status = T.text(f, 12, "gold")
  f.status:SetWidth(inner)
  f.status:SetWordWrap(true)
  f.foot = T.text(f, 11, "muted")
  f.foot:SetWidth(inner)
  f.foot:SetWordWrap(true)
  f.foot:SetText("Answer any time while the roll is open. Your button does a real /roll, so the result shows in chat. Your bonus is worked out by the raid leader's addon.")

  function f:refresh()
    local d = rolls.incoming
    if not d then f:Hide() return end
    local info = d.info
    f.icon:SetItem(info)
    f.name:SetText(itemName(info))
    f.desc:SetText(rules.describe(info))
    local st = stats(info)
    f.stats:SetText(st or "")
    local y = f.top - 4 - 54 - (st and 10 or 0)
    local function place(c, show)
      c:SetShown(show)
      if show then c:ClearAllPoints(); c:SetPoint("TOPLEFT", pad, y); y = y - c:GetHeight() - 6 end
    end
    f.bisLine.fs:SetText("|T" .. RAID_STAR .. ":12|t On your " .. colored("BIS list", "gold"))
    place(f.bisLine, h.hasBis(core.myGUID(), info.id))
    if #d.mods > 0 then
      f.bonusLine.fs:SetText("Your roll gets " .. colored((d.modTotal >= 0 and "+" or "-") .. math.abs(d.modTotal), d.modTotal >= 0 and "on" or "warn")
        .. ": " .. rules.modText(d.mods))
    end
    place(f.bonusLine, #d.mods > 0)
    local slot = rules.slot(info) or "this slot"
    f.lockLine.fs:SetText(colored("Locked: ", "warn") .. "you already won a BIS " .. slot .. " this raid, so you can't roll BIS on it again. Main spec and off spec are still open.")
    f.lockLine:SetHeight(d.locked and 42 or 28)
    place(f.lockLine, d.locked or false)
    y = y - 4
    local left = d.ends - GetTime()
    local open = left > 0 and not d.answer
    for i, b in ipairs(f.buttons) do
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", pad + (i - 1) * (bw + 6), y)
      b:SetEnabled(open and not (b.tier == "BIS" and d.locked))
    end
    y = y - 40
    if d.answer then
      local text = d.answer == "PASS" and "You passed." or ("You chose " .. rules.TIER_LABEL[d.answer] .. ". ")
      if d.answer ~= "PASS" then
        if d.myRoll then
          text = text .. "You rolled " .. d.myRoll .. (d.modTotal ~= 0 and (" (" .. (d.modTotal > 0 and "+" or "-") .. math.abs(d.modTotal) .. " = " .. (d.myRoll + d.modTotal) .. ")") or "") .. "."
        else
          text = text .. "Rolling..."
        end
      end
      f.status:SetText(text)
    elseif left <= 0 then
      f.status:SetText(colored("Time's up.", "muted"))
    else
      f.status:SetText("")
    end
    f.status:ClearAllPoints()
    f.status:SetPoint("TOPLEFT", pad, y)
    local statusH = f.status:GetText() ~= "" and 22 or 0
    f.foot:ClearAllPoints()
    f.foot:SetPoint("TOPLEFT", pad, y - statusH)
    f:SetHeight(-(y - statusH) + 44 + f.inset)
  end
  f:SetScript("OnUpdate", function(self)
    local d = rolls.incoming
    if not d then return end
    local left = d.ends - GetTime()
    f.left:SetText(left > 0 and (clock(left) .. " left") or "closed")
    f.bar:SetWidth(math.max(1, inner * math.max(0, left) / d.secs))
    if left <= 0 and not self.closedShown then self.closedShown = true; self:refresh() end
    if left > 0 then self.closedShown = false end
  end)
  return f
end

-- ---------------------------------------------------------------------------------------------
-- My BIS list
-- ---------------------------------------------------------------------------------------------
function build.bis()
  local W, H = 440, 500
  local f = T.window("bis", W, H, "MY BIS LIST", "Shared with your guild and raid, so the leader sees it.")
  local pad = f.pad
  local inner = W - pad * 2
  f.box = T.editBox(f, inner - 80)
  f.box:SetPoint("TOPLEFT", pad, f.top)
  f.hint = T.text(f.box, 11, "muted")
  f.hint:SetPoint("LEFT", 8, 0)
  f.hint:SetText("Shift-click an item here")
  f.box:SetScript("OnTextChanged", function(self) f.hint:SetShown(self:GetText() == "") end)
  local function add()
    if h.addMyBis(f.box:GetText()) then f.box:SetText(""); f.box:ClearFocus() end
  end
  f.box:SetScript("OnEnterPressed", add)
  local addBtn = T.button(f, "Add", "primary", add, 70, 24)
  addBtn:SetPoint("LEFT", f.box, "RIGHT", 6, 0)
  f.sf, f.list = T.scroll(f, pad, f.top - 36, inner, H + f.top - 36 - pad - 8)
  f.empty = T.text(f.list, 12, "muted")
  f.empty:SetPoint("TOP", 0, -30)
  f.empty:SetWidth(inner - 40)
  f.empty:SetWordWrap(true)
  f.empty:SetJustifyH("CENTER")
  f.empty:SetText("Your BIS list is empty. Shift-click an item into the box above (or type /slr bis [item]).")
  f.row, f.rows = pool(function()
    local r = CreateFrame("Frame", nil, f.list)
    r:SetSize(inner, 40)
    r.icon = T.itemIcon(r, 30)
    r.icon:SetPoint("LEFT", 2, 0)
    r.name = T.text(r, 13, "text")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -1)
    r.name:SetWidth(inner - 90)
    r.sub = T.text(r, 11, "muted")
    r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
    r.x = CreateFrame("Button", nil, r, "UIPanelCloseButton")
    r.x:SetSize(22, 22)
    r.x:SetPoint("RIGHT", -2, 0)
    r.x:SetScript("OnClick", function() h.removeMyBis(r.id) end)
    return r
  end)
  function f:refresh()
    local mine = h.myBis()
    local ids = {}
    for id in pairs(mine.items) do ids[#ids + 1] = id end
    local infos = {}
    for _, id in ipairs(ids) do infos[#infos + 1] = core.itemInfo(id) end
    table.sort(infos, function(a, b) return (rules.slot(a) or "z") .. a.name < (rules.slot(b) or "z") .. b.name end)
    for i, info in ipairs(infos) do
      local r = f.row(i)
      r.id = info.id
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -(i - 1) * 42)
      r.icon:SetItem(info)
      r.name:SetText(itemName(info))
      r.sub:SetText(rules.describe(info))
      r:Show()
    end
    hideFrom(f.rows, #infos + 1)
    f.list:SetHeight(math.max(f.sf:GetHeight(), #infos * 42))
    f.empty:SetShown(#infos == 0)
  end
  return f
end

-- ---------------------------------------------------------------------------------------------
-- History
-- ---------------------------------------------------------------------------------------------
function build.history()
  local W, H = 560, 500
  local f = T.window("history", W, H, "LOOT HISTORY", "Who got what. Shared with the guild by officers and raid leaders.")
  local pad = f.pad
  local inner = W - pad * 2
  f.sf, f.list = T.scroll(f, pad, f.top, inner, H + f.top - pad - 8)
  f.empty = T.text(f.list, 12, "muted")
  f.empty:SetPoint("TOP", 0, -30)
  f.empty:SetText("No loot handed out yet.")
  f.row, f.rows = pool(function()
    local r = CreateFrame("Frame", nil, f.list)
    r:SetSize(inner, 36)
    r.date = T.text(r, 11, "muted")
    r.date:SetPoint("LEFT", 0, 0)
    r.date:SetWidth(54)
    r.icon = T.itemIcon(r, 26)
    r.icon:SetPoint("LEFT", 56, 0)
    r.name = T.text(r, 12, "text")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 0)
    r.name:SetWidth(inner - 100)
    r.who = T.text(r, 11, "muted")
    r.who:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, 0)
    r.who:SetWidth(inner - 100)
    return r
  end)
  function f:refresh()
    local list = h.entries()
    local n = math.min(#list, 100)
    for i = 1, n do
      local e = list[i]
      local r = f.row(i)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -(i - 1) * 38)
      local info = core.itemInfo(e.item)
      r.date:SetText(date("%d %b", e.t))
      r.icon:SetItem(info)
      r.name:SetText(itemName(info))
      if e.de then r.who:SetText("Disenchanted")
      else
        r.who:SetText(classed(e.winnerName or "?", e.winnerClass) .. colored(" · " .. (e.tier or "?") .. " · " .. tostring(e.total or "")
          .. (e.overrule and (" · overruled by " .. e.overrule) or ""), "muted"))
      end
      r:Show()
    end
    hideFrom(f.rows, n + 1)
    f.list:SetHeight(math.max(f.sf:GetHeight(), n * 38))
    f.empty:SetShown(n == 0)
  end
  return f
end

-- ---------------------------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------------------------
function build.settings()
  local W, H = 470, 640
  local f = T.window("settings", W, H, "SETTINGS")
  local pad = f.pad
  local inner = W - pad * 2
  local p = core.db.profile
  local y = f.top

  local function section(text)
    local l = T.label(f, text)
    l:SetPoint("TOPLEFT", pad, y)
    y = y - 18
  end
  local function row(widget, height)
    widget:SetPoint("TOPLEFT", pad, y)
    y = y - (height or 30)
  end

  section("Look")
  local classicBtn, modernBtn
  classicBtn = T.toggle(f, "Classic WoW", T.classic(), function() ui.setTheme("classic") end)
  modernBtn = T.toggle(f, "Modern", not T.classic(), function() ui.setTheme("spicy") end)
  row(classicBtn, 0)
  modernBtn:SetPoint("LEFT", classicBtn, "RIGHT", 8, 0)
  y = y - 36

  section("Flair")
  row(T.toggle(f, "The Murloc Derby when an item is handed out", p.derby, function(on) p.derby = on end))
  row(T.toggle(f, "Sounds", p.sound, function(on) p.sound = on end), 34)
  local snd = ns.sounds
  for _, m in ipairs(snd.MOMENTS) do
    local label = T.text(f, 12, "text")
    label:SetText(m.label)
    label:SetPoint("TOPLEFT", pad + 6, y - 5)
    local b = T.button(f, "", "secondary", nil, 190, 22)
    local function show() b:SetText(snd.find(snd.choice(m.key)).label) end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, button)
      local cur = snd.choice(m.key)
      local idx = 1
      for i, s in ipairs(snd.LIBRARY) do if s.key == cur then idx = i end end
      idx = idx + (button == "RightButton" and -1 or 1)
      if idx > #snd.LIBRARY then idx = 1 elseif idx < 1 then idx = #snd.LIBRARY end
      p.sounds[m.key] = snd.LIBRARY[idx].key
      show()
      snd.playKey(p.sounds[m.key])
    end)
    b:SetPoint("TOPRIGHT", -pad, y)
    show()
    y = y - 26
  end
  local hint = T.text(f, 10, "muted")
  hint:SetPoint("TOPLEFT", pad + 6, y - 2)
  hint:SetText("Click a sound for the next one (right-click: back). It plays as you pick.")
  y = y - 26

  section("Raid")
  row(T.toggle(f, "Share loot history, attendance and BIS lists with the guild", p.shareGuild, function(on) p.shareGuild = on end))
  local function stepper(label, get, set, lo, hi, stepBy)
    local fs = T.text(f, 12, "text")
    fs:SetPoint("TOPLEFT", pad + 6, y - 5)
    local val = T.text(f, 12, "gold")
    val:SetJustifyH("CENTER")
    val:SetWidth(50)
    local minus = T.button(f, "-", "secondary", nil, 26, 22)
    local plus = T.button(f, "+", "secondary", nil, 26, 22)
    plus:SetPoint("TOPRIGHT", -pad, y)
    val:SetPoint("RIGHT", plus, "LEFT", -2, 0)
    minus:SetPoint("RIGHT", val, "LEFT", -2, 0)
    local function show() fs:SetText(label); val:SetText(get()) end
    minus:SetScript("OnClick", function() set(math.max(lo, get() - stepBy)); show() end)
    plus:SetScript("OnClick", function() set(math.min(hi, get() + stepBy)); show() end)
    show()
    y = y - 28
  end
  stepper("Seconds to answer the popup", function() return p.rollSeconds end, function(v) p.rollSeconds = v end, 10, 120, 5)
  stepper("Seconds per chat round", function() return p.roundSeconds end, function(v) p.roundSeconds = v end, 10, 60, 5)
  row(T.toggle(f, "Blue (rare) items go on the loot list too", p.minQuality <= 3, function(on) p.minQuality = on and 3 or 4 end))
  row(T.toggle(f, "Minimap button", not p.minimap.hide, function(on) p.minimap.hide = not on; ui.updateMinimap() end))
  y = y - 6
  local news = T.button(f, "Patch notes", "secondary", function() ui.open("news") end, nil, 24)
  news:SetPoint("BOTTOMLEFT", pad, pad - 2)
  local about = T.text(f, 10, "muted")
  about:SetPoint("BOTTOMRIGHT", -pad, pad + 4)
  about:SetJustifyH("RIGHT")
  about:SetText("Spicy Loot Rolls " .. core.VERSION .. " by Spicy Bubbletea")
  return f
end

-- ---------------------------------------------------------------------------------------------
-- Patch notes
-- ---------------------------------------------------------------------------------------------
function build.news()
  local W, H = 480, 460
  local f = T.window("news", W, H, "PATCH NOTES")
  local pad = f.pad
  local inner = W - pad * 2
  f.sf, f.list = T.scroll(f, pad, f.top, inner, H + f.top - pad - 8)
  local y = 0
  for _, v in ipairs(ns.patchNotes.list) do
    local head = T.head(f.list, 22, "v" .. v.version)
    head:SetPoint("TOPLEFT", 0, y)
    y = y - 28
    for _, kind in ipairs({ "new", "fixed" }) do
      for _, e in ipairs(v[kind] or {}) do
        local fs = T.text(f.list, 12, "text")
        fs:SetWidth(inner - 10)
        fs:SetWordWrap(true)
        fs:SetPoint("TOPLEFT", 6, y)
        fs:SetText(colored((kind == "new" and "New" or "Fixed") .. " · " .. e[1] .. ": ", "gold") .. e[2])
        y = y - math.max(18, (fs:GetStringHeight() or 14) + 6)
      end
    end
    y = y - 10
  end
  f.list:SetHeight(-y)
  return f
end

-- ---------------------------------------------------------------------------------------------
-- The minimap button: the chilli. Left-click: the loot list. Right-click: your BIS list.
-- ---------------------------------------------------------------------------------------------
function ui.updateMinimap()
  local p = core.db.profile.minimap
  local b = ui.minimap
  if not b then
    b = CreateFrame("Button", "SpicyLootRollsMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(core.MEDIA .. "Chilli")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    hl:SetAllPoints()
    b:SetScript("OnClick", function(_, button)
      if button == "RightButton" then ui.toggle("bis") else ui.toggle("loot") end
    end)
    b:SetScript("OnDragStart", function(self)
      self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        p.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
        ui.updateMinimap()
      end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine("Spicy Loot Rolls")
      GameTooltip:AddLine("Click: the raid loot list", 1, 1, 1)
      GameTooltip:AddLine("Right-click: your BIS list", 1, 1, 1)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.minimap = b
  end
  local angle = math.rad(p.angle or 205)
  local radius = (Minimap:GetWidth() / 2) + 10
  b:ClearAllPoints()
  b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
  b:SetShown(not p.hide)
end

core.listen("login", function() ui.updateMinimap() end)
