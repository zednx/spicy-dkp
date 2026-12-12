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

-- The main window's pages (Window.lua) under the names the old windows had
local PAGES = { home = "home", loot = "loot", bis = "bis", history = "history", raids = "raids", raiders = "raiders",
  settings = "rolls", sound = "sound", look = "look", test = "test", news = "news", about = "about" }
ui.PAGES = PAGES

function ui.open(key)
  if PAGES[key] then ns.window.show(PAGES[key]) return ns.window.frame end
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
  if PAGES[key] then if ns.window.current == PAGES[key] then ns.window.hide() end return end
  if ui.windows[key] then ui.windows[key]:Hide() end
end

function ui.toggle(key)
  if PAGES[key] then ns.window.toggle(PAGES[key]) return end
  local f = ui.windows[key]
  if f and f:IsShown() then f:Hide() else ui.open(key) end
end

function ui.isOpen(key)
  if PAGES[key] then return ns.window.isOpen() and ns.window.current == PAGES[key] end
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
  f.tellHint:SetText("They /roll in the rounds.")
  y = y - 132

  f.roundLabel = T.label(f, "Chat rounds (only for players without the addon)")
  f.roundLabel:SetPoint("TOPLEFT", pad, y)
  f.stopAuto = T.button(f, "Stop auto rounds", "secondary", function() rolls.stopAuto() end, 130, 18)
  f.stopAuto:SetPoint("TOPRIGHT", -pad, y + 4)
  y = y - 16
  f.stepsTop = y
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
  f.noteText = "Popup answers and chat rolls end up in one result; the highest tier with any roll decides. With everyone on the addon, no rounds are needed."
  f.note:SetText(f.noteText)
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
    local row = 0
    for _, c in ipairs(f.steps) do
      local show = r ~= nil and not (c.tier == "BIS" and r.nobis)
      c:SetShown(show)
      if show then
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", pad, f.stepsTop - row * 40)
        row = row + 1
      end
    end
    f.stopAuto:SetShown(r ~= nil and r.auto == true)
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
    if r.auto then
      f.note:SetText(colored("Rounds run by themselves: ", "on") .. table.concat(rolls.roundOrder(r), ", then ")
        .. ". End a round to go to the next one; start one yourself and they stop.")
    elseif core.db.profile.autoRounds ~= false and #missing > 0 and next(r.rounds) == nil then
      f.note:SetText("The rounds start by themselves in a moment, once the addon check is in.")
    else
      f.note:SetText(f.noteText)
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
    local r, res, mode = rolls.view()
    local watch = mode == "watch"
    f.res = res
    local buttons = { f.award, f.other, f.reroll, f.de }
    for _, b in ipairs(buttons) do b:SetShown(r ~= nil and not watch) end
    f.suggest:SetShown(res ~= nil)
    if not r then
      f.sub:SetText(" ")
      hideFrom(f.rows, 1)
      f.none:SetText("No roll open.")
      f.none:Show()
      f.lines:SetText("")
      f.foot:SetText("")
      return
    end
    local answered = #res.entries + #res.passed + #res.waiting
    local left = r.ends - GetTime()
    local state = left > 0 and ("closes in " .. clock(left)) or "time's up"
    if watch and r.closed then state = r.de and "disenchanted" or ("won by " .. tostring(r.winner)) end
    if r.round then state = state .. " · " .. r.round .. " round open" end
    local total = watch and (answered + (res.silentCount or 0)) or #core.roster()
    f.sub:SetText(itemName(r.info) .. colored(" · " .. rules.describe(r.info) .. " · " .. state
      .. " · " .. answered .. " of " .. total .. " answered", "muted"))
    if watch then
      f.foot:SetText((r.test and colored("TEST  ", "warn") or "") .. r.leader .. " runs this roll and hands it out; you're watching. Updates every few seconds.")
    else
      f.foot:SetText("Officers can overrule the result; the history notes who did it.")
    end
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
    local silent = res.silentCount or #res.silent
    if silent > 0 then bits[#bits + 1] = "No answer: " .. silent end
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
      text = text .. (watch and (" " .. r.leader .. "'s call.") or " Your call.")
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
    if acc > 1 and rolls.view() then acc = 0; self:refresh() end
  end)
  return f
end

-- ---------------------------------------------------------------------------------------------
-- Who picked what: the simple view of a roll for every raider (from the leader's snapshots)
-- ---------------------------------------------------------------------------------------------
local PICK_ORDER = { "BIS", "MS", "OS", "PASS" }
function build.picks()
  local W = 360
  local f = T.window("picks", W, 420, "WHO PICKED WHAT", " ")
  local pad = f.pad
  local inner = W - pad * 2
  f.foot = T.text(f, 11, "muted")
  f.foot:SetWidth(inner)
  f.foot:SetWordWrap(true)
  -- one row per line; a row with bonuses shows them in a tooltip on hover
  local rows = {}
  f.rows = rows
  local BONUS_NAME = { regular = "Regular", ["bad luck"] = "Bad luck", tax = "Winner tax" }
  local function bonusTip(self)
    if not self.mods or #self.mods == 0 then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.who or "Bonuses")
    GameTooltip:AddDoubleLine("Roll", tostring(self.roll or "?"), 0.8, 0.8, 0.8, 1, 1, 1)
    for _, x in ipairs(self.mods) do
      local good = (x.value or 0) > 0
      GameTooltip:AddDoubleLine(BONUS_NAME[x.label] or x.label or "Bonus", string.format("%+d", x.value or 0), 0.8, 0.8, 0.8,
        good and 0.35 or 1, good and 1 or 0.6, good and 0.48 or 0.24)
    end
    GameTooltip:AddDoubleLine("Total", tostring(self.total or "?"), 1, 0.82, 0, 1, 0.82, 0)
    GameTooltip:Show()
  end
  local function row(i)
    local b = rows[i]
    if not b then
      b = CreateFrame("Frame", nil, f)
      b.text = T.text(b, 12, "text")
      b.text:SetPoint("TOPLEFT")
      b.text:SetWidth(inner)
      b.text:SetWordWrap(true)
      b.text:SetJustifyH("LEFT")
      b:SetScript("OnEnter", bonusTip)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      rows[i] = b
    end
    return b
  end
  function f:refresh()
    local used, y = 0, f.top
    local function line(text, gap, data)
      used = used + 1
      local b = row(used)
      y = y - (gap or 0)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", pad, y)
      b.text:SetText(text)
      local h = math.max(15, b.text:GetStringHeight() or 0)
      local w = math.min(inner, (b.text:GetStringWidth() or inner) + 4)
      b:SetSize(w > 4 and w or inner, h)
      b.mods, b.who, b.roll, b.total = data and data.mods, data and data.name, data and data.roll, data and data.total
      b:EnableMouse(data ~= nil)
      b:Show()
      y = y - h - 2
    end
    local r, res = rolls.view()
    if not r then
      f.sub:SetText(" ")
      line(colored("No roll open.", "muted"))
    else
      local left = r.ends - GetTime()
      local state = left > 0 and ("closes in " .. clock(left)) or "time's up"
      if r.closed then state = r.de and "disenchanted" or ("won by " .. tostring(r.winner)) end
      f.sub:SetText(itemName(r.info) .. colored(" · " .. state, "muted"))
      -- each pick: name and total with the bonuses in brackets ("94 (+5)"), best total first
      local by = { BIS = {}, MS = {}, OS = {}, PASS = {} }
      for _, e in ipairs(res.entries) do
        local total = e.roll and (e.total or e.roll)
        if by[e.tier] then
          table.insert(by[e.tier], { e.name, e.class, total, total and e.roll and total - e.roll or 0,
            data = { name = e.name, roll = e.roll, total = total, mods = e.mods } })
        end
      end
      local waitingTiers = res.waitingTiers or {}
      for _, name in ipairs(res.waiting) do
        local m = core.member(name)
        local tier = waitingTiers[name] or (r.answers and m and r.answers[m.guid] and r.answers[m.guid].tier)
        if by[tier] then table.insert(by[tier], { name, m and m.class, nil }) end
      end
      for _, name in ipairs(res.passed) do local m = core.member(name); table.insert(by.PASS, { name, m and m.class }) end
      local first = true
      for _, tier in ipairs(PICK_ORDER) do
        local list = by[tier]
        if not (tier == "BIS" and r.nobis) then
          table.sort(list, function(a, b) return (a[3] or -1) > (b[3] or -1) end)
          line(colored(rules.TIER_LABEL[tier] .. " (" .. #list .. ")", tier == "BIS" and "gold" or "text"), first and 0 or 10)
          first = false
          if #list == 0 then line(colored("nobody", "muted"))
          elseif tier == "PASS" then
            local names = {}
            for _, x in ipairs(list) do names[#names + 1] = classed(x[1], x[2]) end
            line(table.concat(names, ", "))
          else
            for _, x in ipairs(list) do
              local score
              if not x[3] then score = colored(" rolling...", "muted")
              else
                score = " " .. tostring(x[3])
                if x[4] and x[4] ~= 0 then score = score .. colored(string.format(" (%+d)", x[4]), x[4] > 0 and "on" or "warn") end
              end
              local hasMods = x.data and x.data.mods and #x.data.mods > 0
              line(classed(x[1], x[2]) .. score, 0, hasMods and x.data or nil)
            end
          end
        end
      end
      local silent = res.silentCount or #res.silent
      if silent > 0 then line(colored(silent .. " haven't picked yet", "muted"), 10) end
    end
    for i = used + 1, #rows do rows[i]:Hide() end
    f.foot:ClearAllPoints()
    f.foot:SetPoint("TOPLEFT", pad, y - 10)
    f.foot:SetText(r and "Totals, with the bonuses in brackets: hover one to see them. The raid leader hands it out." or "")
    f:SetHeight(math.max(200, -y + 10 + 40 + f.inset))
  end
  local acc = 0
  f:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc > 1 then acc = 0; self:refresh() end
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
  f.testLine, f.bisLine, f.bonusLine, f.lockLine = line(), line(), line(), line()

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
  f.picksBtn = T.button(f, "Who picked what", "secondary", function()
    if core.canLead() and not rolls.current then ui.open("results") else ui.open("picks") end
  end, 140, 22)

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
    f.testLine.fs:SetText(colored("TEST", "warn") .. "  " .. (d.mine and "Your own test roll." or ((d.leader or "The leader") .. " is testing Spicy Loot Rolls.")) .. " Nothing is saved.")
    place(f.testLine, (d.test and not ns.test.quiet) or false)
    f.bisLine.fs:SetText("|T" .. RAID_STAR .. ":12|t On your " .. colored("BIS list", "gold"))
    place(f.bisLine, not d.nobis and h.hasBis(core.myGUID(), info.id))
    if #d.mods > 0 then
      f.bonusLine.fs:SetText("Your roll gets " .. colored((d.modTotal >= 0 and "+" or "-") .. math.abs(d.modTotal), d.modTotal >= 0 and "on" or "warn")
        .. ": " .. rules.modText(d.mods))
    end
    place(f.bonusLine, #d.mods > 0)
    local slot = rules.slot(info) or "this slot"
    f.lockLine.fs:SetText(colored("Locked: ", "warn") .. "you already won a BIS " .. slot .. " this raid, so you can't roll BIS on it again. Main spec and off spec are still open.")
    f.lockLine:SetHeight(d.locked and 42 or 28)
    place(f.lockLine, (d.locked and not d.nobis) or false)
    y = y - 4
    local left = d.ends - GetTime()
    local open = left > 0 and not d.answer
    local shownButtons = {}
    for _, b in ipairs(f.buttons) do
      b:SetShown(not (b.tier == "BIS" and d.nobis))
      if b:IsShown() then shownButtons[#shownButtons + 1] = b end
    end
    local w = (inner - 6 * (#shownButtons - 1)) / #shownButtons
    for i, b in ipairs(shownButtons) do
      b:ClearAllPoints()
      b:SetWidth(w)
      b:SetPoint("TOPLEFT", pad + (i - 1) * (w + 6), y)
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
    f.picksBtn:ClearAllPoints()
    f.picksBtn:SetPoint("TOPLEFT", pad, y - statusH - 46)
    f:SetHeight(-(y - statusH) + 44 + 30 + f.inset)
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
-- The minimap button: the chilli. Left-click: the main window. Right-click: your BIS list.
-- ---------------------------------------------------------------------------------------------
-- The fanfare splash: big text at the top of the screen for a rolled 100 or 1, fading out
function ui.splash(title, sub, good)
  local f = ui.splashFrame
  if not f then
    f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(700, 110)
    f:SetPoint("TOP", 0, -170)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(false)
    f.title = f:CreateFontString(nil, "OVERLAY")
    f.title:SetPoint("TOP")
    f.sub = f:CreateFontString(nil, "OVERLAY")
    f.sub:SetPoint("TOP", f.title, "BOTTOM", 0, -6)
    f:SetScript("OnUpdate", function(self, el)
      self.t = (self.t or 0) + el
      if self.t > 3.2 then self:Hide() elseif self.t > 2.4 then self:SetAlpha(1 - (self.t - 2.4) / 0.8) end
    end)
    ui.splashFrame = f
  end
  if not pcall(f.title.SetFont, f.title, core.FONT_HEAD, 52, "OUTLINE") or not f.title:GetFont() then
    f.title:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 44, "OUTLINE")
  end
  T.font(f.sub, 17, "OUTLINE")
  f.title:SetText(title)
  if good then f.title:SetTextColor(1, 0.82, 0.2) else f.title:SetTextColor(0.75, 0.75, 0.8) end
  f.sub:SetText(sub or "")
  f.sub:SetTextColor(1, 1, 1)
  f.t = 0
  f:SetAlpha(1)
  f:Show()
end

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
      if button == "RightButton" then ns.window.toggle("bis")
      else ns.window.toggle(rolls.session() and #rolls.session().items > 0 and "loot" or "home") end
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
      GameTooltip:AddLine("Click: open Spicy Loot Rolls", 1, 1, 1)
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
