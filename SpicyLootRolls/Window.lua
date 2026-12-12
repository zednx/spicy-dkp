-- Spicy Loot Rolls: the main window, laid out like Spicy Kill Streaks' own: the logo in a header,
-- a menu of pages in groups down the left (each with its icon in a tile of its colour), and the
-- page on the right as cards of controls (Kit.lua). Always this flat look: the Classic WoW / Modern
-- theme is for the roll windows (UI.lua), as in SKS it's for the popups.
--
-- Pages (ns.window.show(id)): home, loot (tonight), bis, raids (earlier raids), history, raiders,
-- rolls, sound, look, test, about, news.
local _, ns = ...
local win = {}
ns.window = win
local core, rules, h, T, K = ns.core, ns.rules, ns.history, ns.theme, ns.kit
local rolls = ns.rolls
local C = K.COLORS
local text, paint, font = K.text, K.paint, K.font

local WIN_W, WIN_H, WIN_SCALE = 940, 740, 0.85
local NAV_W, HEADER_H = 200, 58
local CONTENT_X, CONTENT_RIGHT = NAV_W + 24, 28
local NAV_ROW, NAV_STEP, NAV_HEADER = 28, 30, 22

-- Each page's colour (its menu tile, and the strip and title icon on its cards)
local TINT = {
  home = { 0.95, 0.76, 0.31 }, loot = { 0.64, 0.21, 0.93 }, bis = { 0.95, 0.76, 0.31 },
  raids = { 0.37, 0.71, 1 }, history = { 0.37, 0.71, 1 }, raiders = { 0.37, 0.71, 1 },
  rolls = { 0.91, 0.33, 0.16 }, sound = { 0.91, 0.33, 0.16 }, look = { 0.91, 0.33, 0.16 },
  test = { 0.35, 1, 0.48 }, about = { 0.66, 0.61, 0.56 }, news = { 0.66, 0.61, 0.56 },
}
local GROUPS = {
  { nil, { "home" } },
  { "TONIGHT", { "loot", "bis" } },
  { "RECORDS", { "raids", "history", "raiders" } },
  { "SETTINGS", { "rolls", "sound", "look" } },
  { "MORE", { "test", "about" } },
}

-- ---------------------------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------------------------
local function hex(c) return string.format("%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)) end
local function col(s, c) return "|cff" .. hex(c) .. tostring(s) .. "|r" end
local function gold(s) return col(s, C.gold) end
local function muted(s) return col(s, C.muted) end
local function classed(name, class)
  local r, g, b = core.classColor(class)
  return col(name or "?", { r, g, b })
end
local function itemName(info)
  local r, g, b = core.qualityColor(info.quality)
  return col(info.name, { r, g, b })
end
local function plural(n, one, many) return n .. " " .. (n == 1 and one or (many or (one .. "s"))) end
local function when(t) return type(t) == "number" and date("%a %d %b", t) or "" end
local function dayText(day)
  local y, m, d = tostring(day or ""):match("^(%d+)-(%d+)-(%d+)$")
  if not y then return tostring(day or "") end
  return date("%a %d %b", time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }))
end
local function clock(secs)
  secs = math.max(0, math.floor(secs or 0))
  return string.format("%d:%02d", math.floor(secs / 60), secs % 60)
end
local function lasted(s)
  local secs = (s.last or 0) - (s.start or 0)
  if secs < 600 then return nil end
  return string.format("%dh %02dm", math.floor(secs / 3600), math.floor(secs % 3600 / 60))
end

-- A card item made of rows (items, raids, raiders): make(parent) builds a row, fill(row, data, width)
-- fills it and returns its height. refresh() runs fill again (a countdown, a changed status).
local function rows(list, make, fill, empty)
  local f = CreateFrame("Frame", nil, UIParent)
  local made = {}
  local item = { frame = f }
  local function layout(width)
    local y = 0
    for i, data in ipairs(list) do
      local r = made[i]
      if not r then r = make(f); made[i] = r end
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -y)
      r:SetWidth(width)
      local rh = fill(r, data, width, i) or 40
      r:SetHeight(rh)
      r:Show()
      y = y + rh
    end
    if #list == 0 and empty then
      f.empty = f.empty or text(f, 13, C.muted)
      f.empty:SetPoint("TOPLEFT")
      f.empty:SetWidth(width)
      f.empty:SetText(empty)
      y = math.max(18, f.empty:GetStringHeight() or 18) + 4
    end
    return math.max(y, 1)
  end
  item.fit = function(width) item.width = width; return layout(width) end
  item.refresh = function() if item.width then layout(item.width) end end
  return item
end

-- A text box for an item link (shift-click one in): Enter or the button next to it adds it
local function linkEdit(label, onAdd)
  local f = CreateFrame("Frame", nil, UIParent)
  K.fieldLabel(f, label)
  local e = CreateFrame("EditBox", nil, f, "BackdropTemplate")
  paint(e, C.field, 1)
  e:SetPoint("TOPLEFT", 0, -16)
  e:SetPoint("TOPRIGHT", 0, -16)
  e:SetHeight(30)
  font(e, 13)
  e:SetTextColor(C.text[1], C.text[2], C.text[3])
  e:SetTextInsets(10, 10, 0, 0)
  e:SetAutoFocus(false)
  local function add()
    if onAdd(e:GetText()) then e:SetText(""); e:ClearFocus() end
  end
  e:SetScript("OnEnterPressed", add)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  T.linkBoxes[#T.linkBoxes + 1] = e
  return { frame = f, box = e, add = add, height = 48, labelled = true, label = label }
end

-- A row's bottom line
local function rule(r)
  local line = r:CreateTexture(nil, "BACKGROUND")
  line:SetPoint("BOTTOMLEFT")
  line:SetPoint("BOTTOMRIGHT")
  line:SetHeight(1)
  line:SetColorTexture(1, 1, 1, 0.06)
end

-- An item row: icon, name, a line under it, and something on the right
local function itemRow(parent)
  local r = CreateFrame("Frame", nil, parent)
  r.icon = T.itemIcon(r, 32)
  r.icon:SetPoint("LEFT", 0, 0)
  r.name = text(r, 13)
  r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -1)
  r.name:SetWordWrap(false)
  r.sub = text(r, 11, C.muted)
  r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
  r.sub:SetWordWrap(false)
  r.right = text(r, 12, C.muted)
  r.right:SetPoint("RIGHT", -4, 0)
  r.right:SetJustifyH("RIGHT")
  rule(r)
  return r
end

-- The group in columns: class-coloured names, a star for regulars, and (after an addon check) who
-- has the addon. A card item with fit and refresh.
local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12|t"
local function rosterGrid()
  local f = CreateFrame("Frame", nil, UIParent)
  local cells = {}
  local item = { frame = f }
  local function layout(width)
    local list = core.roster()
    local checked = rolls.checked ~= nil
    local cols = math.max(1, math.floor(width / 150))
    local colW = width / cols
    for i, m in ipairs(list) do
      local c = cells[i]
      if not c then c = text(f, 12); c:SetWordWrap(false); cells[i] = c end
      local mark = ""
      if checked and m.guid then
        mark = rolls.addonUsers[m.guid] and col(" +", C.on) or muted(" (no addon)")
      end
      local regular = m.guid and m.guild and h.isRegular(m.guid)
      c:SetText((regular and (STAR .. " ") or "") .. classed(m.name, m.class) .. mark)
      c:SetWidth(colW - 8)
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", ((i - 1) % cols) * colW, -math.floor((i - 1) / cols) * 20)
      c:Show()
    end
    for i = #list + 1, #cells do cells[i]:Hide() end
    return math.max(20, math.ceil(#list / cols) * 20)
  end
  item.fit = function(width) item.width = width; return layout(width) end
  item.refresh = function() if item.width then layout(item.width) end end
  return item
end

-- ---------------------------------------------------------------------------------------------
-- Pages: each builds its cards (K.newCard) when shown. sig(): what the page shows in a word; when
-- something changes and the word is different, the page is built again (else its rows refresh).
-- ---------------------------------------------------------------------------------------------
local pages = {}
local PAGE = {}

local function ptoggle(key, label, desc)
  local p = core.db.profile
  return K.toggle(label, desc, function() return p[key] end, function(v) p[key] = v end)
end

local function testBanner()
  if not ns.test.active or ns.test.quiet then return nil end -- quiet: the preview's listing shots
  local c = K.newCard(nil)
  local tail = ns.test.group and " Nothing is saved; your group sees the rolls as tests." or " Nothing is saved or shared."
  c:add(K.para(gold("TEST MODE") .. "  " .. (ns.test.label or "") .. tail, 13), 0.74)
  c:add(K.button("Stop test", function() ns.testMode.stop() end), 0.26)
  return c
end

local function addCards(list, ...)
  for i = 1, select("#", ...) do
    local c = select(i, ...)
    if c then list[#list + 1] = c end
  end
  return list
end

-- Home: what the addon is for and how to use it, and where tonight's raid is at
PAGE[#PAGE + 1] = { id = "home", label = "Home", sig = function()
  local s = rolls.session()
  return tostring(ns.test.active) .. (s and #s.items or 0)
end, build = function()
  local s = rolls.session()
  local intro = K.newCard(nil)
  local greet = K.para("Hey, " .. (core.myName() or "raider") .. "!", 20, C.gold)
  intro:add(greet, 0.66)
  intro:add(K.button("Tonight's loot", function() win.show("loot") end, "primary"), 0.34)
  intro:add(K.para("Raid loot for your guild: BIS, main spec and off spec rolls, a popup for everyone who has the "
    .. "addon, chat rounds for those who don't, and a record of every raid. The leader decides; the addon keeps it fair and quick.", 13), 1)
  local tonight
  if s and #s.items > 0 then
    local _, n, handed = rolls.raidCounts(s)
    tonight = "Tonight " .. gold((s.zone or "your raid")) .. ": " .. plural(n, "item") .. ", " .. handed .. " handed out"
  else
    tonight = "No loot tonight yet"
  end
  local mine = 0
  for _ in pairs(h.myBis().items) do mine = mine + 1 end
  intro:add(K.para(muted(tonight .. "  ·  Your BIS list: " .. plural(mine, "item") .. "  ·  Version " .. core.VERSION), 12), 1)
  intro:add(K.button("My BIS list", function() win.show("bis") end), 0.34)
  intro:add(K.button("Earlier raids", function() win.show("raids") end), 0.33)
  intro:add(K.button("Try a test raid", function() win.show("test") end), 0.33)

  local how = K.newCard("How it works")
  for i, line in ipairs({
    "The raid leader runs master loot. Every epic that drops goes on " .. gold("tonight's loot") .. " list by itself (or add one by hand).",
    "The leader or an officer starts a roll on any item on the list, whenever they like.",
    "Everyone with the addon gets a " .. gold("popup") .. ": press BIS, Main spec, Off spec or Pass. It does a real /roll for you.",
    "Anyone without it: the leader runs " .. gold("chat rounds") .. " (BIS, then main spec, then off spec) and they type /roll.",
    "The results rank everyone with notes for the leader, who hands it out. Then the murlocs race for it.",
  }) do
    how:add(K.para(gold(i .. ".") .. "  " .. line, 13), 1)
  end

  local order = K.newCard("Who comes first")
  order:add(K.para(gold("BIS") .. " > " .. gold("Main spec") .. " > " .. gold("Off spec") .. " > Disenchant. Within a tier, the highest total wins.", 13), 1)
  order:add(K.para("Flagged players go after those with nothing flagged, whatever they rolled. The leader sees why, and can still pick them:", 13), 1)
  order:add(K.para("  -  " .. gold("Can wear heavier armor") .. ": a paladin on a cloth robe comes after the cloth wearers.\n"
    .. "  -  " .. gold("BIS on that slot already won tonight") .. ": they can't pick BIS for that slot again tonight.\n"
    .. "  -  " .. gold("A BIS on that slot in the last 3 months") .. ": they can, but come after.", 12, C.muted), 1)
  order:add(K.para("Bonuses the leader turns on per raid: " .. gold("Regular +5") .. " (3 of the last 4 weeks), "
    .. gold("Bad luck +5") .. " per earlier lost roll on the item, " .. gold("Winner tax -5") .. " per item won tonight.", 13), 1)

  local raiders = K.newCard("For raiders")
  raiders.half = true
  raiders:add(K.para("Mark your " .. gold("BIS list") .. ": the leader sees it beside your roll, and it's shared with the guild.\n\n"
    .. "Answer the popup any time while the roll is open. Your roll is a real /roll in chat, and only your first one counts.", 13), 1)
  local leaders = K.newCard("For leaders")
  leaders.half = true
  leaders:add(K.para("The " .. gold("addon check") .. " names anyone without it, and one click posts their names in raid chat.\n\n"
    .. "Officers can overrule the result; the history notes who did. It is what it is.", 13), 1)

  local cmds = K.newCard("Commands")
  cmds:add(K.para(gold("/slr") .. " this window    " .. gold("/slr bis [item]") .. " add to your BIS list    "
    .. gold("/slr test rolls") .. " a test raid    " .. gold("/slr news") .. " patch notes    " .. gold("/slr help") .. " the rest", 12), 1)
  return addCards({}, testBanner(), intro, how, order, raiders, leaders, cmds)
end }

-- Tonight's loot
PAGE[#PAGE + 1] = { id = "loot", label = "Tonight's loot", sig = function()
  local s = rolls.session()
  local out = { tostring(ns.test.active), tostring(core.canLead()), tostring(rolls.active(s)), tostring(s and s.started),
    #core.roster(), tostring(rolls.checked), #rolls.missing() }
  for _, it in ipairs(s and s.items or {}) do out[#out + 1] = it.status end
  return table.concat(out, ",")
end, build = function()
  local s = rolls.session()
  local roster = core.roster()
  local items = s and s.items or {}
  local leader = core.canLead()

  -- the raid: start it, who's in it, end it
  local raid = K.newCard("Raid")
  local active = rolls.active(s)
  local zone = (s and s.zone) or (GetRealZoneText and GetRealZoneText()) or ""
  if core.isSecret(zone) then zone = "" end
  raid.note = table.concat({ zone ~= "" and zone or "Tonight", plural(#roster, "in the group", "in the group") }, " · ")
  if active then
    local since = s.started or s.start
    local mins = math.floor((core.now() - (since or core.now())) / 60)
    local _, n, handed = rolls.raidCounts(s)
    raid:add(K.para(col("Raid running", C.on) .. muted("  since " .. date("%H:%M", since) .. " (" .. (mins >= 60 and (math.floor(mins / 60) .. " h " .. mins % 60 .. " min") or (mins .. " min"))
      .. ") · " .. plural(n, "item") .. ", " .. handed .. " handed out" .. (s.started and "" or " · started by itself when loot dropped")), 13), 1)
  elseif s and s.ended then
    raid:add(K.para(muted("The raid ended at " .. date("%H:%M", s.ended) .. ". Its loot is below and under Raids.") , 13), 1)
  else
    raid:add(K.para("No raid running. Start it when the group is in: tonight's loot list starts fresh, the addon notes who came "
      .. "(attendance, for the regular bonus) and checks who has the addon.", 13), 1)
  end
  raid:add(rosterGrid(), 1)
  if rolls.checked then
    local missing = rolls.missing()
    raid:add(K.para(muted(col("+", C.on) .. " has the addon" .. (#missing > 0 and (" · " .. #missing .. " without it roll in the chat rounds") or " · everyone has it")
      .. "  ·  " .. STAR .. " regular"), 11), 1)
  end
  if leader then
    if active then
      raid:add(K.button("Check addons", function() rolls.checkAddons() end), 0.25)
      raid:add(K.button("Post who's missing", function() rolls.tellMissing() end), 0.3)
      raid:add(K.gap(1), 0.2)
      raid:add(K.button("End raid", function() rolls.endRaid() end), 0.25)
    else
      raid:add(K.button("Start raid", function() rolls.startRaid() end, "primary"), 0.3)
    end
  elseif not active then
    raid:add(K.para(muted("Waiting for the raid leader to start the raid."), 12), 1)
  end

  local night = K.newCard("Tonight's rules")
  local mods = (s and s.mods) or core.db.profile.mods
  for _, m in ipairs({ { "regular", "Regular +5", "3 of the last 4 weeks" }, { "badluck", "Bad luck +5", "per earlier lost roll" },
    { "tax", "Winner tax -5", "per item won tonight" } }) do
    night:add(K.toggle(m[2], m[3], function() return mods[m[1]] end, function(v) rolls.setMod(m[1], v) end), 1 / 3)
  end
  night:add(K.toggle("BIS mode", "off: MS / OS / disenchant", function() return rolls.raidBis(s) end,
    function(v) rolls.setMod("bis", v) end), 1 / 3)
  night:add(K.toggle("Murloc Derby", "the award race, for everyone", function() return rolls.raidDerby(s) end,
    function(v) rolls.setMod("derby", v) end), 1 / 3)

  local list = K.newCard("Items")
  list.note = plural(#items, "item")
  local bisCounts = {}
  local rowsItem = rows(items, function(parent)
    local r = itemRow(parent)
    r.bis = text(r, 11, C.gold)
    r.start = K.makeButton(r, "Start roll", function() win.startRoll(r.index) end, "primary", 100, 26)
    r.start:SetPoint("RIGHT", -2, 0)
    r.x = K.makeButton(r, "x", function() rolls.removeItem(r.index) end, "ghost", 26, 26)
    r.x:SetPoint("RIGHT", r.start, "LEFT", -6, 0)
    r.open = K.makeButton(r, "Open", function()
      if rolls.current then ns.ui.open("control") end
      ns.ui.open("results")
    end, "secondary", 70, 26)
    r.open:SetPoint("RIGHT", -2, 0)
    r:SetScript("OnUpdate", function(self, el)
      self.acc = (self.acc or 0) + el
      if self.acc < 0.5 or not self.rolling then return end
      self.acc = 0
      local cur, res = rolls.view()
      local answered = 0
      if res then answered = #res.entries + #res.passed + #res.waiting end
      local left = cur and (cur.ends - GetTime()) or 0
      local by = self.byOther and (" · " .. self.byOther) or ""
      self.right:SetText(col("Rolling" .. by .. " · " .. (left > 0 and clock(left) or "open") .. " · " .. answered .. "/" .. #core.roster(), C.on))
    end)
    return r
  end, function(r, it, width, i)
    r.index = i
    local info = core.itemInfo(it.item)
    r.icon:SetItem(info)
    r.name:SetText(itemName(info))
    local desc = rules.describe(info)
    local n = bisCounts[info.id]
    if n == nil then
      n = 0
      for _, m in ipairs(roster) do if m.guid and h.hasBis(m.guid, info.id) then n = n + 1 end end
      bisCounts[info.id] = n
    end
    if not rolls.raidBis(s) then n = 0 end
    r.sub:SetText((desc ~= "" and (desc .. " · ") or "") .. (it.source or "") .. (n > 0 and ("  " .. gold("BIS for " .. n)) or ""))
    r.name:SetWidth(width - 220)
    r.sub:SetWidth(width - 220)
    r.start:Hide(); r.x:Hide(); r.open:Hide(); r.right:Show()
    r.rolling = false
    r.right:ClearAllPoints()
    r.right:SetPoint("RIGHT", -4, 0)
    if it.status == "new" then
      if leader then
        r.start:Show(); r.x:Show(); r.right:Hide()
        local busy = rolls.current or (rolls.watching and not rolls.watching.closed)
        r.start:SetAlpha(busy and 0.45 or 1)
        r.start:SetEnabled(not busy)
      else
        r.right:SetText("Waiting")
      end
    elseif it.status == "rolling" then
      r.rolling = true
      r.byOther = it.byOther
      r.acc = 1
      r.open:Show()
      r.right:ClearAllPoints()
      r.right:SetPoint("RIGHT", r.open, "LEFT", -10, 0)
      r.right:SetText(col("Rolling", C.on))
    elseif it.status == "done" then
      r.right:SetText("Won by " .. classed(it.winnerName, it.winnerClass) .. muted(" · " .. (it.tier or "")))
    elseif it.status == "de" then
      r.right:SetText("Disenchanted")
    end
    return 46
  end, leader and "Nothing yet. Items go on the list when you open a loot window as raid leader or master looter, or when someone in the raid loots one. Add one by hand below, or try a test raid."
    or "Nothing yet. The raid leader's loot shows up here.")
  list:add(rowsItem, 1)
  list.rowsItem = rowsItem
  if leader then
    local add = linkEdit("Add an item (shift-click it into the box)", function(v) return rolls.addItem(v, "added by hand") end)
    list:add(add, 0.74)
    list:add(K.button("Add", add.add, "primary"), 0.26)
  end
  local cards = addCards({}, testBanner(), raid, night, list)
  cards.refreshers = { rowsItem }
  return cards
end }

-- My BIS list
PAGE[#PAGE + 1] = { id = "bis", label = "My BIS list", sig = function()
  local n = 0
  for _ in pairs(h.myBis().items) do n = n + 1 end
  return tostring(n)
end, build = function()
  local mine = h.myBis()
  local infos = {}
  for id in pairs(mine.items) do infos[#infos + 1] = core.itemInfo(id) end
  table.sort(infos, function(a, b) return (rules.slot(a) or "z") .. a.name < (rules.slot(b) or "z") .. b.name end)
  local c = K.newCard("My BIS list")
  c.note = plural(#infos, "item")
  c:add(K.para("The items you'd call best in slot. The leader sees it beside your roll, and it's shared with your guild "
    .. "(Settings > Rolls). It's a note, not a lock: you still pick BIS or Main spec when the item drops.", 13, C.muted), 1)
  local add = linkEdit("Add an item (shift-click it into the box, or /slr bis [item])", function(v) return h.addMyBis(v) end)
  c:add(add, 0.74)
  c:add(K.button("Add", add.add, "primary"), 0.26)
  c:add(rows(infos, function(parent)
    local r = itemRow(parent)
    r.x = K.makeButton(r, "Remove", function() h.removeMyBis(r.id) end, "secondary", 80, 26)
    r.x:SetPoint("RIGHT", -2, 0)
    return r
  end, function(r, info, width)
    r.id = info.id
    r.icon:SetItem(info)
    r.name:SetText(itemName(info))
    r.sub:SetText(rules.describe(info))
    r.name:SetWidth(width - 140)
    return 44
  end, "Your BIS list is empty."), 1)
  return addCards({}, testBanner(), c)
end }

-- Earlier raids (and tonight's, at the top)
local function raidCard(s, title)
  local raiders, n, handed = rolls.raidCounts(s)
  local c = K.newCard(title or (s.zone or "Raid"))
  c.note = dayText(s.date)
  local bits = { plural(raiders, "raider"), plural(n, "item"), handed .. " handed out" }
  local long = lasted(s)
  if long then bits[#bits + 1] = long end
  c:add(K.para(muted(table.concat(bits, "  ·  ")), 12), 1)
  c:add(rows(s.items or {}, itemRow, function(r, it, width)
    local info = core.itemInfo(it.item)
    r.icon:SetItem(info)
    r.name:SetText(itemName(info))
    r.sub:SetText(rules.describe(info))
    r.name:SetWidth(width - 260)
    if it.status == "done" then
      r.right:SetText(classed(it.winnerName, it.winnerClass) .. muted("  " .. (it.tier or "") .. (it.total and (" · " .. it.total) or "")))
    elseif it.status == "de" then r.right:SetText(muted("Disenchanted"))
    else r.right:SetText(muted("Not handed out")) end
    return 44
  end), 1)
  return c
end

PAGE[#PAGE + 1] = { id = "raids", label = "Raids", sig = function()
  local s = rolls.session()
  return tostring(ns.test.active) .. #rolls.raids() .. (s and #s.items or 0)
end, build = function()
  local cards = addCards({}, testBanner())
  local list = rolls.raids()
  local intro = K.newCard(nil)
  intro:add(K.para("Every raid you led or looted in: where, who came and who got what. " .. plural(#list, "earlier raid")
    .. " kept (up to 100).", 13), 1)
  cards[#cards + 1] = intro
  local s = rolls.session()
  if s and #s.items > 0 then cards[#cards + 1] = raidCard(s, "Tonight: " .. (s.zone or "your raid")) end
  for i = 1, math.min(#list, 20) do cards[#cards + 1] = raidCard(list[i]) end
  if #list == 0 and not (s and #s.items > 0) then
    local c = K.newCard("No raids yet")
    c:add(K.para("A raid is kept here once its loot list has items. Try a test raid to see what it looks like.", 13, C.muted), 1)
    cards[#cards + 1] = c
  end
  return cards
end }

-- Loot history
PAGE[#PAGE + 1] = { id = "history", label = "Loot history", sig = function()
  return tostring(ns.test.active) .. #h.entries()
end, build = function()
  local list = h.entries()
  local shown = {}
  for i = 1, math.min(#list, 150) do shown[i] = list[i] end
  local c = K.newCard("Who got what")
  c.note = plural(#list, "item")
  c:add(K.para("Shared with the guild by officers and raid leaders, so everyone's addon knows the bad luck and the earlier BIS wins.", 13, C.muted), 1)
  c:add(rows(shown, itemRow, function(r, e, width)
    local info = core.itemInfo(e.item)
    r.icon:SetItem(info)
    r.name:SetText(itemName(info))
    r.name:SetWidth(width - 280)
    r.sub:SetText(when(e.t) .. (e.slot and (" · " .. e.slot) or ""))
    if e.de then r.right:SetText(muted("Disenchanted"))
    else
      r.right:SetText(classed(e.winnerName, e.winnerClass) .. muted("  " .. (e.tier or "?") .. (e.total and (" · " .. e.total) or "")
        .. (e.overrule and ("\noverruled by " .. e.overrule) or "")))
    end
    return 44
  end, "No loot handed out yet."), 1)
  return addCards({}, testBanner(), c)
end }

-- Raiders: who comes, how often, what they won
PAGE[#PAGE + 1] = { id = "raiders", label = "Raiders", sig = function()
  return tostring(ns.test.active) .. #rolls.raids() .. #h.entries()
end, build = function()
  local people = {}
  local function know(guid, name, class)
    if not guid then return end
    local p = people[guid] or { guid = guid, won = 0 }
    p.name, p.class = p.name or name, p.class or class
    people[guid] = p
    return p
  end
  local s = rolls.session()
  for guid, r in pairs(s and s.raiders or {}) do know(guid, r.name, r.class) end
  for _, raid in ipairs(rolls.raids()) do
    for guid, r in pairs(raid.raiders or {}) do know(guid, r.name, r.class) end
  end
  for _, e in ipairs(h.entries()) do
    local p = e.winner and know(e.winner, e.winnerName, e.winnerClass)
    if p then
      p.won = p.won + 1
      if not p.last or (e.t or 0) > p.last.t then p.last = e end
    end
  end
  local list = {}
  local cutoff = core.today(core.now() - 28 * rules.DAY)
  for guid, p in pairs(people) do
    p.regular = h.isRegular(guid)
    p.nights = 0
    for day, who in pairs(ns.test.active and ns.test.store.attendance or core.db.global.attendance) do
      if day >= cutoff and who[guid] then p.nights = p.nights + 1 end
    end
    if p.name then list[#list + 1] = p end
  end
  table.sort(list, function(a, b)
    if a.nights ~= b.nights then return a.nights > b.nights end
    return a.name < b.name
  end)
  local c = K.newCard("Raiders")
  c.note = plural(#list, "raider")
  c:add(K.para("Everyone seen in your raids: nights in the last 4 weeks (3 or more makes a " .. gold("regular")
    .. "), and items won.", 13, C.muted), 1)
  c:add(rows(list, function(parent)
    local r = CreateFrame("Frame", nil, parent)
    r.name = text(r, 13)
    r.name:SetPoint("LEFT", 4, 0)
    r.reg = T.chip(r)
    r.reg:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
    r.nights = text(r, 12, C.text)
    r.nights:SetPoint("LEFT", 250, 0)
    r.won = text(r, 12, C.muted)
    r.won:SetPoint("LEFT", 420, 0)
    r.won:SetWordWrap(false)
    rule(r)
    return r
  end, function(r, p, width)
    r.name:SetText(classed(p.name, p.class))
    if p.regular then r.reg:Set("Regular", "gold") else r.reg:Hide() end
    r.nights:SetText(p.nights .. " of the last 4 weeks")
    local last = p.last and core.itemInfo(p.last.item)
    r.won:SetWidth(width - 424)
    r.won:SetText(plural(p.won, "item") .. " won" .. (last and ("  ·  last: " .. itemName(last)) or ""))
    return 30
  end, "Nobody yet: raiders show up once a roll has been started in a raid."), 1)
  return addCards({}, testBanner(), c)
end }

-- Settings: rolls
PAGE[#PAGE + 1] = { id = "rolls", label = "Rolls", build = function()
  local p = core.db.profile
  local bonus = K.newCard("A new raid starts with")
  bonus:add(K.para("When you lead. You can still change them for the night on Tonight's loot.", 12, C.muted), 1)
  for _, m in ipairs({ { "regular", "Regular +5", "Came 3 of the last 4 weeks (tracked by the addon)" },
    { "badluck", "Bad luck +5", "For each earlier roll on the same item they lost" },
    { "tax", "Winner tax -5", "For each item they've already won tonight" },
    { "bis", "BIS mode", "Players can roll BIS, ahead of main spec. Off: just Main spec, Off spec and Disenchant (no BIS button, round or notes)." },
    { "derby", "The Murloc Derby", "The award race for everyone in the raid. Off: everyone gets a chat line instead." } }) do
    bonus:add(K.toggle(m[2], m[3], function() return p.mods[m[1]] end, function(v) p.mods[m[1]] = v end), 1)
  end
  local how = K.newCard("How rolls work")
  how:add(ptoggle("autoRounds", "Chat rounds run by themselves", "When someone in the raid doesn't have the addon, a roll starts the rounds for them: a call \"Roll for BIS for [item]\", then MS, then OS."), 1)
  how:add(ptoggle("raidWarnings", "Call the rounds as raid warnings", "The \"Roll for MS for [item]\" calls for players without the addon go out as raid warnings (big text on screen). Off: plain raid chat. In a party they go to party chat."), 1)
  how:add(ptoggle("assistView", "As an assist, show me the results", "When the leader starts a roll, open the whole results for you too (who picked what, the bonuses and flags)."), 1)
  local timing = K.newCard("Timers")
  timing:add(K.slider("Seconds to answer the popup", 10, 120, 5, function() return p.rollSeconds end, function(v) p.rollSeconds = v end), 0.5)
  timing:add(K.slider("Seconds per chat round", 10, 60, 5, function() return p.roundSeconds end, function(v) p.roundSeconds = v end), 0.5)
  local list = K.newCard("The loot list")
  list:add(K.dropdown("Put items on the list by themselves from", { [3] = "Rare (blue) and up", [4] = "Epic (purple) and up", [5] = "Legendary only" },
    { 3, 4, 5 }, function() return p.minQuality end, function(v) p.minQuality = v end), 1)
  local share = K.newCard("Sharing")
  share:add(ptoggle("shareGuild", "Share with the guild", "Loot history, attendance and BIS lists. Off: nothing is sent to the guild."), 1)
  return { how, bonus, timing, list, share }
end }

-- Settings: sounds
PAGE[#PAGE + 1] = { id = "sound", label = "Sounds", build = function()
  local p, snd = core.db.profile, ns.sounds
  local names, order = {}, {}
  for _, s in ipairs(snd.LIBRARY) do names[s.key] = s.label; order[#order + 1] = s.key end
  local c = K.newCard("Sounds")
  c:add(ptoggle("sound", "Play sounds", nil), 1)
  for _, m in ipairs(snd.MOMENTS) do
    c:add(K.dropdown(m.label, names, order, function() return snd.choice(m.key) end, function(v)
      p.sounds[m.key] = v
      snd.playKey(v)
    end), 0.72)
    c:add(K.button("Play it", function() snd.playKey(snd.choice(m.key)) end), 0.28)
  end
  local about = K.newCard(nil)
  about:add(K.para("Game sounds and Spicy Kill Streaks' stingers. A sound plays as you pick it.", 12, C.muted), 0.72)
  about:add(K.button("Back to the defaults", function()
    p.sounds = {}
    win.show("sound", true)
  end), 0.28)
  return { c, about }
end }

-- Settings: look
PAGE[#PAGE + 1] = { id = "look", label = "Look", build = function()
  local p = core.db.profile
  local theme = K.newCard("Theme")
  theme:add(K.segmented(nil, { { "classic", "Classic WoW" }, { "spicy", "Modern" } },
    function() return p.theme == "spicy" and "spicy" or "classic" end,
    function(v) ns.ui.setTheme(v) end,
    function(v)
      return v == "spicy" and "The roll windows (roll control, results, the popup, the Derby) in our own bold look, like this window."
        or "The roll windows (roll control, results, the popup, the Derby) look like WoW's own dialogs."
    end), 1)
  local flair = K.newCard("Flair")
  flair:add(ptoggle("derby", "Show me the Murloc Derby", "When an item is handed out, the top rollers race as murlocs before the winner is revealed. "
    .. "Just for you: off, you get a chat line instead. (The raid leader can also turn it off for the whole raid.)"), 1)
  flair:add(ptoggle("fanfare", "Fanfare for 100s and 1s", "When someone rolls a 100 or a 1 while a roll is open: a big splash and a chat line. (The sounds: Sounds page.)"), 1)
  flair:add(K.toggle("Minimap button", "Click: this window. Right-click: your BIS list.",
    function() return not p.minimap.hide end, function(v) p.minimap.hide = not v; ns.ui.updateMinimap() end), 1)
  local preview = K.newCard(nil)
  preview:add(K.button("Show the Derby", function() ns.testMode.start("derby") end), 0.5)
  preview:add(K.button("Show the roll popup", function() ns.testMode.start("rolls") end), 0.5)
  return { theme, flair, preview }
end }

-- Test mode
PAGE[#PAGE + 1] = { id = "test", label = "Test mode", sig = function()
  return tostring(ns.test.active) .. tostring(ns.test.scenario) .. tostring(ns.test.group) .. tostring(IsInGroup())
    .. tostring(core.db.profile.testGroup)
end,
build = function()
  local c = K.newCard("Try it without a raid")
  c:add(K.para("A fake 20-player raid with its loot, so you can try everything solo. Nothing is saved, and on your own "
    .. "nothing is shared or posted in chat. Pick a scenario:", 13), 1)
  for _, sc in ipairs({
    { "solo", "Solo", "You lead a fake raid: start rolls yourself" },
    { "rolls", "Rolls arriving", "Fake players answer and roll" },
    { "tie", "A tie", "Two BIS rolls tie" },
    { "lock", "BIS locked", "You already won a BIS chest tonight" },
    { "pug", "Pug raid", "Nobody else has the addon: chat rounds" },
    { "regular", "Bonuses", "Regular, bad luck and winner tax" },
    { "derby", "The Murloc Derby", "The award race" },
  }) do
    local on = ns.test.active and ns.test.scenario == sc[1]
    c:add(K.button((on and "> " or "") .. sc[2], function() ns.testMode.start(sc[1]) end, on and "primary" or nil), 0.3)
    c:add(K.para(muted(sc[3]), 12), 0.7)
  end
  if ns.test.active then c:add(K.button("Stop test", function() ns.testMode.stop() end), 0.3) end
  local g = K.newCard("Test with your group")
  g:add(ptoggle("testGroup", "Include my group",
    "When you lead a group (or assist), your real players join the fake raid. Their addons get the roll popup, "
    .. "marked TEST; their answers and /rolls count; round calls go to raid chat with [Test]; and they see the Derby. "
    .. "Fake players fill the raid up to 20. Nobody's addon saves anything from it."), 1)
  local status
  if not core.db.profile.testGroup then status = muted("Off: tests are just yours.")
  elseif not IsInGroup() then status = muted("You're not in a group, so tests are just yours.")
  elseif not core.canLead() and not ns.test.active then status = muted("Only the leader or an assistant can include the group.")
  elseif ns.test.active and ns.test.group then status = gold("On: ") .. (ns.test.realCount or 0) .. " real players are in this test."
  else status = "Your group joins the next test you start." end
  g:add(K.para(status, 12), 1)
  return addCards({}, testBanner(), c, g)
end }

-- About
PAGE[#PAGE + 1] = { id = "about", label = "About", build = function()
  local c = K.newCard("Spicy Loot Rolls")
  c.note = "v" .. core.VERSION
  c:add(K.para("Raid loot for guilds on WoW Forever. By " .. gold("Spicy Bubbletea") .. ", who also made Spicy Kill Streaks and Spicy Side Quests.", 13), 1)
  c:add(K.para("Free and open source (GPL-2.0). No ads, nothing sent anywhere but your group and guild, and only while sharing is on.", 12, C.muted), 1)
  c:add(K.button("Patch notes", function() win.show("news") end), 0.34)
  return { c }
end }

-- Patch notes
PAGE[#PAGE + 1] = { id = "news", label = "Patch notes", bottom = true, build = function()
  local cards = {}
  for _, v in ipairs(ns.patchNotes.list) do
    local c = K.newCard("v" .. v.version)
    c.note = v.date or ""
    for _, kind in ipairs({ "new", "fixed" }) do
      for _, e in ipairs(v[kind] or {}) do
        c:add(K.para(gold((kind == "new" and "New" or "Fixed") .. " · " .. e[1] .. ":  ") .. e[2], 13), 1)
      end
    end
    cards[#cards + 1] = c
  end
  return cards
end }

local byId = {}
for _, s in ipairs(PAGE) do byId[s.id] = s end
win.pages = PAGE

-- ---------------------------------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------------------------------
local frame, scroll, current, navButtons
local built = {} -- id -> { content, sig, refreshers }

local function styleNav(b, selected)
  local t = b.tint
  if selected then
    b.bg:SetColorTexture(0.17, 0.11, 0.09, 1)
    b.name:SetTextColor(1, 1, 1)
    b.tile:SetColorTexture(t[1], t[2], t[3], 0.22)
  else
    b.bg:SetColorTexture(0, 0, 0, 0)
    b.name:SetTextColor(C.text[1], C.text[2], C.text[3])
    b.tile:SetColorTexture(0.14, 0.11, 0.09, 1)
  end
end

local function buildPage(section)
  local width = math.floor(scroll:GetWidth() - 14)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetWidth(width)
  local ok, cards = pcall(section.build)
  if not ok then
    local c = K.newCard("Could not build this page")
    c:add(K.para(tostring(cards), 12, { 1, 0.4, 0.4 }), 1)
    cards = { c }
  end
  local tint = TINT[section.id] or C.muted
  local look = { tint = tint, icon = core.MEDIA .. "Icons\\" .. section.id, page = section.id, labels = {} }
  local y, pairedH, pairedF = 0, nil, nil
  for i, card in ipairs(cards) do
    local w, x = width, 0
    if card.half and (pairedH or (cards[i + 1] and cards[i + 1].half)) then
      w = math.floor((width - 12) / 2)
      x = pairedH and (w + 12) or 0
    end
    local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
    f:SetPoint("TOPLEFT", x, -y)
    paint(f, C.panel, 1)
    local strip = f:CreateTexture(nil, "ARTWORK")
    strip:SetColorTexture(tint[1], tint[2], tint[3], 0.85)
    strip:SetPoint("TOPLEFT", 1, -1)
    strip:SetPoint("BOTTOMLEFT", 1, 1)
    strip:SetWidth(3)
    if not card.title then
      local wash = f:CreateTexture(nil, "BORDER")
      wash:SetPoint("TOPLEFT", 1, -1)
      wash:SetPoint("BOTTOMRIGHT", -1, 1)
      wash:SetColorTexture(tint[1], tint[2], tint[3], 0.07)
    end
    local ch = K.layoutCard(f, card, w, look)
    f:SetSize(w, ch)
    if w < width and not pairedH then
      pairedH, pairedF = ch, f
    elseif pairedH then
      local tall = math.max(pairedH, ch)
      pairedF:SetHeight(tall)
      f:SetHeight(tall)
      y = y + tall + 14
      pairedH = nil
    else
      y = y + ch + 14
    end
  end
  if pairedH then y = y + pairedH + 14 end
  content:SetHeight(math.max(y, 10))
  return content, cards.refreshers
end

local function updateScrollbar()
  if not scroll then return end
  local range = scroll:GetVerticalScrollRange() or 0
  local track = scroll:GetHeight()
  if range <= 0 then scroll.thumb:Hide() return end
  local size = math.max(30, track * track / (track + range))
  scroll.thumb:SetHeight(size)
  scroll.thumb:ClearAllPoints()
  scroll.thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 10, -(track - size) * (scroll:GetVerticalScroll() / range))
  scroll.thumb:Show()
end

-- Show a page (building it, or again if rebuild or what it shows changed)
function win.show(id, rebuild, keepScroll)
  if not byId[id] then id = "home" end
  if not frame then win.build() end
  win.showing = true
  if not frame:IsShown() then frame:Show() end
  win.showing = false
  local scrolled = keepScroll and scroll:GetVerticalScroll() or 0
  current = id
  win.current = id
  K.closePopup()
  for _, b in ipairs(navButtons) do styleNav(b, b.id == id) end
  for _, p in pairs(built) do p.content:Hide() end
  local s = byId[id]
  local sig = s.sig and s.sig() or nil
  local p = built[id]
  if rebuild or not p or (sig and sig ~= p.sig) or not s.sig then
    if p then p.content:Hide() end
    local content, refreshers = buildPage(s)
    p = { content = content, sig = sig, refreshers = refreshers }
    built[id] = p
  end
  scroll:SetScrollChild(p.content)
  p.content:Show()
  scroll:SetVerticalScroll(0)
  if scrolled > 0 then
    C_Timer.After(0, function()
      scroll:SetVerticalScroll(math.min(scrolled, scroll:GetVerticalScrollRange() or 0))
      updateScrollbar()
    end)
  end
  C_Timer.After(0, updateScrollbar)
end

-- Something changed: the open page shows it (built again if what it shows changed)
function win.refresh()
  if win.showing or not frame or not frame:IsShown() or not current then return end
  local s = byId[current]
  local p = built[current]
  if not p then return end
  if s.sig and s.sig() ~= p.sig then
    win.show(current, true, true)
  else
    for _, item in ipairs(p.refreshers or {}) do item.refresh() end
  end
end
core.listen("changed", win.refresh)
core.listen("roll", win.refresh)
-- a switch or a choice changed: pages that show something about it are built again (after the click)
ns.kit.onChange = function() C_Timer.After(0, win.refresh) end

-- After a resize: every page is built again at the new width
function win.relayout()
  for id, p in pairs(built) do p.content:Hide(); built[id] = nil end
  if current then win.show(current, true) end
end

function win.startRoll(index)
  rolls.start(index)
  if rolls.current then ns.ui.open("control"); ns.ui.open("results") end
end

function win.toggle(id)
  if frame and frame:IsShown() and (not id or id == current) then frame:Hide() else win.show(id or current or "home") end
end
function win.isOpen() return frame ~= nil and frame:IsShown() end
function win.hide() if frame then frame:Hide() end end

function win.build()
  local saved = core.db.profile.window or {}
  core.db.profile.window = saved
  frame = CreateFrame("Frame", "SpicyLootRollsWindow", UIParent, "BackdropTemplate")
  win.frame = frame
  frame:SetSize(saved.width or WIN_W, saved.height or WIN_H)
  -- resizable from the bottom-right corner (the menu needs 640 high)
  frame:SetResizable(true)
  if frame.SetResizeBounds then frame:SetResizeBounds(760, 640, 1600, 1200)
  elseif frame.SetMinResize then frame:SetMinResize(760, 640); frame:SetMaxResize(1600, 1200) end
  frame:SetScale(WIN_SCALE)
  if saved.point then frame:SetPoint(saved.point, UIParent, saved.point, saved.x or 0, saved.y or 0) else frame:SetPoint("CENTER") end
  frame:SetFrameStrata("HIGH")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local point, _, _, x, y = frame:GetPoint()
    saved.point, saved.x, saved.y = point, x, y
  end)
  frame:SetScript("OnHide", K.closePopup)
  frame:SetScript("OnShow", function() win.refresh() end)
  paint(frame, C.bg, 0.98)
  tinsert(UISpecialFrames, "SpicyLootRollsWindow")

  -- Header: the gradient band, the chilli, the name, the version, actions
  local band = frame:CreateTexture(nil, "BORDER")
  band:SetPoint("TOPLEFT", 1, -1)
  band:SetPoint("TOPRIGHT", -1, -1)
  band:SetHeight(HEADER_H)
  K.gradient(band, 0.20, 0.07, 0.05, 0.13, 0.06, 0.16)
  local line = frame:CreateTexture(nil, "ARTWORK")
  line:SetPoint("TOPLEFT", band, "BOTTOMLEFT")
  line:SetPoint("TOPRIGHT", band, "BOTTOMRIGHT")
  line:SetHeight(2)
  K.gradient(line, C.accent[1], C.accent[2], C.accent[3], 0.69, 0.32, 0.87)
  local icon = frame:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(core.MEDIA .. "Chilli")
  icon:SetSize(38, 38)
  icon:SetPoint("TOPLEFT", 14, -10)
  local name = frame:CreateFontString(nil, "OVERLAY")
  font(name, 30, "OUTLINE", T.BANGERS)
  name:SetPoint("LEFT", icon, "RIGHT", 10, 0)
  name:SetText("SPICY |cffe8552aLOOT ROLLS|r")
  local version = text(frame, 12, C.muted)
  version:SetPoint("BOTTOMLEFT", name, "BOTTOMRIGHT", 10, 4)
  version:SetText("v" .. core.VERSION)
  local close = K.makeClose(frame, function() frame:Hide() end)
  close:SetPoint("TOPRIGHT", -8, -14)
  local hist = K.makeButton(frame, "Raids", function() win.show("raids") end)
  hist:SetPoint("RIGHT", close, "LEFT", -8, 0)
  local bis = K.makeButton(frame, "My BIS list", function() win.show("bis") end)
  bis:SetPoint("RIGHT", hist, "LEFT", -8, 0)
  local loot = K.makeButton(frame, "Tonight's loot", function() win.show("loot") end, "primary")
  loot:SetPoint("RIGHT", bis, "LEFT", -8, 0)

  -- The menu
  local nav = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  nav:SetPoint("TOPLEFT", 1, -(HEADER_H + 3))
  nav:SetPoint("BOTTOMLEFT", 1, 1)
  nav:SetWidth(NAV_W)
  nav:SetBackdrop({ bgFile = K.WHITE })
  nav:SetBackdropColor(0.07, 0.058, 0.048, 1)
  navButtons = {}
  local function navButton(s)
    local b = CreateFrame("Button", nil, nav)
    b:SetSize(NAV_W - 16, NAV_ROW)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.04)
    b.tint = TINT[s.id] or C.muted
    b.tile = b:CreateTexture(nil, "ARTWORK")
    b.tile:SetSize(26, 26)
    b.tile:SetPoint("LEFT", 4, 0)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("CENTER", b.tile, "CENTER")
    b.icon:SetTexture(core.MEDIA .. "Icons\\" .. s.id)
    b.icon:SetVertexColor(b.tint[1], b.tint[2], b.tint[3])
    b.name = text(b, 14)
    b.name:SetPoint("LEFT", b.tile, "RIGHT", 10, 0)
    b.name:SetText(s.label)
    b.id = s.id
    b:SetScript("OnClick", function() win.show(s.id) end)
    navButtons[#navButtons + 1] = b
    return b
  end
  local y = 14
  for _, group in ipairs(GROUPS) do
    if group[1] then
      local header = text(nav, 10, { 0.49, 0.44, 0.40 })
      header:SetPoint("TOPLEFT", 14, -(y + 8))
      header:SetText(group[1])
      y = y + NAV_HEADER
    end
    for _, id in ipairs(group[2]) do
      navButton(byId[id]):SetPoint("TOPLEFT", 8, -y)
      y = y + NAV_STEP
    end
  end
  for _, s in ipairs(PAGE) do
    if s.bottom then navButton(s):SetPoint("BOTTOMLEFT", 8, 12) end
  end

  -- The page: scrolls, with a thin scrollbar of our own
  scroll = CreateFrame("ScrollFrame", nil, frame)
  scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", CONTENT_X, -(HEADER_H + 16))
  scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(CONTENT_RIGHT + 6), 16)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    local range = self:GetVerticalScrollRange() or 0
    self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * 60)))
    updateScrollbar()
  end)
  scroll:SetScript("OnScrollRangeChanged", updateScrollbar)
  scroll.thumb = frame:CreateTexture(nil, "OVERLAY")
  scroll.thumb:SetWidth(4)
  scroll.thumb:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.7)

  -- The resize grip: drag the corner; the pages are laid out again for the new width
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(18, 18)
  grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function() K.closePopup(); frame:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function()
    frame:StopMovingOrSizing()
    saved.width, saved.height = frame:GetSize()
    local point, _, _, x, y = frame:GetPoint()
    saved.point, saved.x, saved.y = point, x, y
    win.relayout()
  end)
end
