-- Headless smoke test: a permissive fake WoW API (from Spicy Kill Streaks' tests/ui_smoke.lua), the real
-- addon and its libraries, then every window, every test scenario and a roll from start to award.
-- Run from the repo root: lua5.1 tests/smoke.lua SpicyLootRolls
-- It catches mistakes in our own code (nil fields, typos, bad calls); it can't show how
-- anything looks, so test in game too.
local root = arg[1] or "SpicyLootRolls"
local errors = {}
-- Any unknown method/field on a fake object is a function returning another fake object.
-- PREVIEW (tools/preview): the same fake API also records how things are drawn (anchors, sizes,
-- colours, textures, text) so tools/preview can lay the UI out in a browser. The setters below
-- only record; the getters that change answers (text widths, scale, alpha) do so in preview only.
local PREVIEW = rawget(_G, "PREVIEW")
OBJECTS = {}
local objectCount = 0
local function textWidth(self)
  local text = tostring(self.__text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "WW")
  local size = self.__fontSize or 12
  local factor = tostring(self.__font or ""):lower():find("bangers") and 0.42 or 0.55
  return #text * size * factor
end
-- (preview) a frame's size from its anchors when it has none of its own: two points across
local function anchoredSize(self, horizontal, depth)
  depth = (depth or 0) + 1
  if depth > 30 then return 0 end
  local own = horizontal and self.__w or self.__h
  if (horizontal and self.__wset) or (not horizontal and self.__hset) or self.__isRoot then return own end
  local lo, hi
  for _, p in ipairs(self.__points or {}) do
    local rel = p.rel
    if type(rel) == "string" then rel = rawget(_G, rel) end
    rel = rel or self.__parent
    local relSize = rel and anchoredSize(rel, horizontal, depth) or 0
    local a, b = horizontal and "LEFT" or "TOP", horizontal and "RIGHT" or "BOTTOM"
    local function at(pt) return pt:find(a) and 0 or pt:find(b) and relSize or relSize / 2 end
    local off = horizontal and (p.x or 0) or -(p.y or 0)
    local pos = at(p.relPoint or p.point) + off
    if p.point:find(a) then lo = { rel = rel, pos = pos } elseif p.point:find(b) then hi = { rel = rel, pos = pos } end
  end
  if lo and hi and lo.rel == hi.rel then return math.max(0, hi.pos - lo.pos) end
  return own
end
local function stub(name)
  objectCount = objectCount + 1
  local o = { __name = name, __scripts = {}, __shown = false, __w = 100, __h = 100, __id = objectCount, __points = {} }
  OBJECTS[#OBJECTS + 1] = o
  return setmetatable(o, { __call = function() return nil end, __index = function(t, k)
    -- recording, for tools/preview
    if k == "SetPoint" then return function(self, point, a, b, c, d)
      if type(a) == "number" then a, b, c, d = nil, nil, a, b end
      if type(b) == "number" then b, c, d = nil, b, c end
      table.insert(self.__points, { point = point, rel = a, relPoint = b or point, x = c or 0, y = d or 0 })
    end end
    if k == "ClearAllPoints" then return function(self) self.__points = {} end end
    if k == "SetAllPoints" then return function(self, rel)
      self.__points = { { point = "TOPLEFT", rel = rel, relPoint = "TOPLEFT", x = 0, y = 0 },
        { point = "BOTTOMRIGHT", rel = rel, relPoint = "BOTTOMRIGHT", x = 0, y = 0 } }
    end end
    if k == "SetScale" then return function(self, v) self.__scale = v end end
    if k == "SetAlpha" then return function(self, v) self.__alpha = v end end
    if k == "SetColorTexture" then return function(self, r, g, b, a) self.__color, self.__tex, self.__grad = { r, g, b, a or 1 }, nil, nil end end
    if k == "SetTexture" then return function(self, path) self.__tex, self.__color = path, nil end end
    if k == "SetVertexColor" then return function(self, r, g, b, a) self.__vc = { r, g, b, a or 1 } end end
    if k == "SetGradient" then return function(self, orient, c1, c2, ...)
      if type(c1) == "table" and type(c2) == "table" then self.__grad = { orient, c1, c2 } else error("old SetGradient") end
    end end
    if k == "SetBlendMode" then return function(self, v) self.__blend = v end end
    if k == "SetBackdrop" then return function(self, t) self.__backdrop = t end end
    if k == "SetBackdropColor" then return function(self, r, g, b, a) self.__bdc = { r, g, b, a or 1 } end end
    if k == "SetBackdropBorderColor" then return function(self, r, g, b, a) self.__bdb = { r, g, b, a or 1 } end end
    if k == "SetTextColor" then return function(self, r, g, b, a) self.__tc = { r, g, b, a or 1 } end end
    if k == "SetShadowOffset" then return function(self, x, y) self.__so = { x, y } end end
    if k == "SetJustifyH" then return function(self, v) self.__jh = v end end
    if k == "SetJustifyV" then return function(self, v) self.__jv = v end end
    if k == "SetWordWrap" then return function(self, v) self.__ww = v end end
    if k == "SetFrameLevel" then return function(self, v) self.__level = v end end
    if k == "SetFrameStrata" then return function(self, v) self.__strata = v end end
    if k == "SetDrawLayer" then return function(self, layer, sub) self.__layer, self.__sub = layer, sub end end
    if k == "AddMaskTexture" then return function(self) self.__round = true end end
    if k == "SetClipsChildren" then return function(self, v) self.__clip = v end end
    if k == "SetEnabled" then return function(self, v) self.__disabled = not v end end
    if k == "EnableMouse" then return function(self, v) self.__nomouse = not v end end
    if k == "SetScrollChild" then return function(self, child) child.__scrollParent, self.__clip, self.__scrollChild = self, true, child end end
    if k == "SetVerticalScroll" then return function(self, v) self.__vscroll = v end end
    if PREVIEW then
      if k == "GetScale" then return function(self) return self.__scale or 1 end end
      if k == "GetAlpha" then return function(self) return self.__alpha or 1 end end
      if k == "GetFrameLevel" then return function(self) return self.__level or 1 end end
      if k == "GetStringWidth" or k == "GetTextWidth" or k == "GetUnboundedStringWidth" then return function(self) return textWidth(self) end end
      if k == "GetStringHeight" then return function(self)
        local size = self.__fontSize or 12
        local w = textWidth(self)
        local lines = (self.__wset and self.__w > 0 and self.__ww ~= false) and math.max(1, math.ceil(w / self.__w)) or 1
        return lines * size * 1.2
      end end
    end
    if k == "GetWidth" then return function(self) if PREVIEW then return anchoredSize(self, true) end return self.__w end end
    if k == "GetHeight" then return function(self) if PREVIEW then return anchoredSize(self, false) end return self.__h end end
    if k == "SetWidth" then return function(self, v) self.__w, self.__wset = v, true end end
    if k == "SetHeight" then return function(self, v) self.__h, self.__hset = v, true end end
    if k == "SetSize" then return function(self, w, h) self.__w, self.__h, self.__wset, self.__hset = w, h, true, true end end
    if k == "RegisterEvent" then return function(self, e) self.__events = self.__events or {}; self.__events[e] = true end end
    if k == "SetScript" then return function(self, n, f) self.__scripts[n] = f end end
    if k == "HookScript" then return function(self, n, f) self.__scripts[n] = f end end
    if k == "GetScript" then return function(self, n) return self.__scripts[n] end end
    if k == "Show" then return function(self) self.__shown, self.__hid = true, nil; if self.__scripts.OnShow then self.__scripts.OnShow(self) end end end
    if k == "Hide" then return function(self) self.__shown, self.__hid = false, true end end
    if k == "IsShown" or k == "IsVisible" then return function(self) return self.__shown end end
    if k == "SetShown" then return function(self, v) self.__shown = v and true or false; self.__hid = not v or nil end end
    if k == "GetText" then return function(self) return self.__text or "" end end
    -- (as in game: a font string without a font can't take text)
    if k == "SetText" then return function(self, v)
      if self.__name == "CreateFontString" and not self.__font and not self.__template then error("Font not set", 2) end
      self.__text = v
      if self.__fs then self.__fs.__text = v end end end
    if k == "SetFontString" then return function(self, fs) self.__fs = fs end end
    if k == "SetFont" then return function(self, path, size, flags) self.__font, self.__fontSize, self.__flags = path, size, flags return true end end
    if k == "SetFontObject" then return function(self, o) self.__font = o end end
    if k == "GetCenter" then return function() return 500, 400 end end
    if k == "GetTop" then return function() return 450 end end
    if k == "GetBottom" then return function() return 350 end end
    if k == "GetLeft" then return function() return 0 end end
    if k == "GetRight" then return function() return 1000 end end
    if k == "GetEffectiveScale" or k == "GetScale" then return function() return 1 end end
    if k == "GetNumPoints" then return function() return 0 end end
    if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
    if k == "GetFrameLevel" then return function() return 1 end end
    if k == "GetStringWidth" or k == "GetStringHeight" or k == "GetTextWidth" then return function() return 10 end end
    if k == "IsMouseOver" then return function() return false end end
    if k == "GetFont" then return function() return "Fonts\\FRIZQT__.TTF", 12, "" end end
    if k == "GetObjectType" then return function() return "Frame" end end
    if k == "GetName" then return function(self) return self.__gname end end
    if k == "GetParent" then return function(self) return self.__parent or UIParent end end
    if k == "SetParent" then return function(self, p) self.__parent = p end end
    if k == "GetChildren" or k == "GetRegions" then return function() return end end
    if k == "GetVerticalScrollRange" or k == "GetVerticalScroll" then return function() return 0 end end
    if k == "GetValue" then return function(self) return self.__value or 0 end end
    if k == "SetValue" then return function(self, v) self.__value = v end end
    if k == "SetMinMaxValues" then return function(self, a, b) self.__min, self.__max = a, b end end
    if k == "GetMinMaxValues" then return function() return 0, 1 end end
    if k == "GetChecked" then return function(self) return self.__checked end end
    if k == "SetChecked" then return function(self, v) self.__checked = v end end
    if k == "IsEnabled" then return function() return true end end
    if k == "GetFontString" or k == "GetNormalTexture" or k == "GetHighlightTexture" or k == "GetPushedTexture" or k == "GetDisabledTexture" or k == "GetCheckedTexture" or k == "GetThumbTexture" or k == "GetFontObject" or k == "GetScrollChild" then
      return function(self) self["__" .. k] = self["__" .. k] or stub(k); return self["__" .. k] end end
    if type(k) == "string" and k:match("^Create") then return function(self, ...) local c = stub(k); c.__parent = self; if k == "CreateFontString" then c.__template = select(3, ...) end; if k == "CreateTexture" or k == "CreateFontString" then c.__layer = select(2, ...); c.__sub = select(4, ...) end; if k == "CreateFontString" then FONTSTRINGS[#FONTSTRINGS + 1] = c end; return c end end
    if type(k) == "string" and k:match("^%u") then return function() end end
    return nil
  end })
end
-- globals
setmetatable(_G, { __index = function(t, k)
  if type(k) == "string" and (k:match("^%u") or k:match("^C_")) and not k:match("^Lib") and not k:match("^Ace") and not k:match("^SpicyLootRolls") then
    local v = stub(k); rawset(t, k, v); return v
  end
end })
UIParent = stub("UIParent"); Minimap = stub("Minimap"); WorldFrame = stub("WorldFrame")
UIParent.__w, UIParent.__h, UIParent.__wset, UIParent.__hset, UIParent.__isRoot = 1366, 768, true, true, true
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a or 1 } end
GameTooltip = stub("GameTooltip")
ALLFRAMES = {}
FONTSTRINGS = {} -- every font string made, to find text shown on screen
-- Forget the text shown so far (button labels stay, to find the buttons by)
function clearShown()
  for _, f in ipairs(FONTSTRINGS) do if not (f.__parent and f.__parent.__scripts.OnClick) then f.__text = nil end end
end
function CreateFrame(kind, name, parent, template) local f = stub(kind); f.__gname = name; f.__parent = parent; f.__ftemplate = template; if name then rawset(_G, name, f) end ALLFRAMES[#ALLFRAMES + 1] = f return f end
function CreateFont(n) local f = stub("Font"); rawset(_G, n, f); return f end
issecretvalue = nil
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
table.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
UISpecialFrames = {}; tinsert = table.insert; tremove = table.remove; wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
strsplit = function(sep, s, n) local out = {} for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end return unpack(out) end
string.split = function(sep, s) return strsplit(sep, s) end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
strlower, strupper, strsub, strmatch, strfind, strlen, strrep, format, gsub = string.lower, string.upper, string.sub, string.match, string.find, string.len, string.rep, string.format, string.gsub
floor, ceil, abs, min, max, sqrt = math.floor, math.ceil, math.abs, math.min, math.max, math.sqrt
atan2 = math.atan2
date = os.date; time = os.time
GetTime = function() return os.clock() end
GetLocale = function() return "enUS" end
GetBuildInfo = function() return "1.60.1", "12345", "", 16001 end
UnitName = function() return "Tester" end
RegionalUniqueNamesEnabled = function() return false end
UnitNameUnmodified = function() return "Tester" end
UnitFactionGroup = function() return "Horde", "Horde" end
UnitSex = function() return 2 end
GetRealmName = function() return "Realm" end
UnitRace = function() return "Orc", "Orc" end
UnitClass = function() return "Warrior", "WARRIOR" end
GetCurrentRegion = function() return 1 end
GetCurrentRegionName = function() return "US" end
UnitGUID = function() return "Player-1-0001" end
UnitLevel = function() return 60 end
UnitExists = function() return false end
IsInInstance = function() return false, "none" end
IsInGuild = function() return true end
GetGuildInfo = function() return "Spice Guild" end
IsShiftKeyDown = function() return false end
IsInGroup = function() return false end
IsInRaid = function() return false end
GetCursorPosition = function() return 600, 500 end
PlaySoundFile = function() return true end
PlaySound = function() return true end
SendChatMessage = function() end
Screenshot = function() end
hooksecurefunc = function() end
geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) .. "\n" .. debug.traceback("", 2) end end
securecallfunction = function(f, ...) return f(...) end
-- WoW's xpcall passes extra arguments on (Lua 5.1's does not)
do
  local xp = xpcall
  xpcall = function(f, handler, ...)
    local args, n = { ... }, select("#", ...)
    return xp(function() return f(unpack(args, 1, n)) end, handler)
  end
end
-- Timers queue up; runTimers() runs the ones waiting (new ones wait for the next call)
local timerQueue = {}
C_Timer = { After = function(_, fn) timerQueue[#timerQueue + 1] = fn end, NewTicker = function() return stub("ticker") end }
local function runTimers()
  local due = timerQueue
  timerQueue = {}
  for _, fn in ipairs(due) do fn() end
end
C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end, SendAddonMessage = function() return true end }
Settings = nil
SlashCmdList = {}
local printed = {}
print = function(...) local t = {} for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end printed[#printed + 1] = table.concat(t, " ") end

-- ---------------------------------------------------------------------------------------------
-- What Spicy Loot Rolls needs on top
-- ---------------------------------------------------------------------------------------------
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
LOOT_ITEM = "%s receives loot: %s."
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
ITEM_MOD_INTELLECT_SHORT = "Intellect"
ITEM_MOD_SPIRIT_SHORT = "Spirit"
Ambiguate = function(name) return name end
UnitIsInMyGuild = function() return true end
UnitIsGroupLeader = function() return true end
UnitIsGroupAssistant = function() return false end
UnitIsUnit = function(a, b) return a == b end
UnitIsConnected = function() return true end
GetNumGuildMembers = function() return 2 end
GetGuildRosterInfo = function(i) return i == 1 and "Tester-Realm" or "Bob-Realm", "Officer", i - 1 end
GetRealZoneText = function() return "Molten Core" end
GetNumLootItems = function() return 0 end
UnitGUID = function() return "Player-1-00000001" end
UnitName = function() return "Tester" end
local ITEMS = {
  [19145] = { "Robe of Volatile Power", 4, 66, "INVTYPE_ROBE", 4, 1 },
  [16853] = { "Lawbringer Chestguard", 4, 66, "INVTYPE_CHEST", 4, 4 },
  [18820] = { "Talisman of Ephemeral Power", 4, 66, "INVTYPE_TRINKET", 4, 0 },
  [16805] = { "Felheart Gloves", 4, 66, "INVTYPE_HAND", 4, 1 },
  [17065] = { "Medallion of Steadfast Might", 4, 66, "INVTYPE_NECK", 4, 0 },
  [17073] = { "Earthshaker", 4, 66, "INVTYPE_2HWEAPON", 2, 4 },
  [16815] = { "Vestments of Prophecy", 4, 66, "INVTYPE_CHEST", 4, 1 },
}
local function itemOf(s) return ITEMS[tonumber(tostring(s):match("item:(%d+)") or s)] end
C_Item = {
  GetItemInfoInstant = function(s)
    local it = itemOf(s); if not it then return nil end
    return tonumber(tostring(s):match("item:(%d+)") or s), "Armor", "Cloth", it[4], 134400, it[5], it[6]
  end,
  GetItemInfo = function(s)
    local it = itemOf(s); if not it then return nil end
    local id = tonumber(tostring(s):match("item:(%d+)") or s)
    return it[1], "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[" .. it[1] .. "]|h|r", it[2], it[3]
  end,
  GetItemStats = function() return { ITEM_MOD_INTELLECT_SHORT = 15, ITEM_MOD_SPIRIT_SHORT = 10 } end,
  RequestLoadItemDataByID = function() end,
}
local sentAddon, sentChat = {}, {}
C_ChatInfo.SendAddonMessage = function(prefix, msg, channel) sentAddon[#sentAddon + 1] = { msg = msg, channel = channel } return true end
SendChatMessage = function(text, channel) sentChat[#sentChat + 1] = { text = text, channel = channel } end
local rolled = 0
RandomRoll = function(lo, hi) rolled = rolled + 1 end

-- load the .toc
local ns = {}
local function loadFile(path)
  path = path:gsub("\\", "/")
  local fh = io.open(root .. "/" .. path); if not fh then error("missing file in the .toc: " .. path) end; fh:close()
  if path:match("%.xml$") then
    local dir = path:match("^(.*)/")
    for line in io.lines(root .. "/" .. path) do
      local file = line:match('<Script file="([^"]+)"') or line:match('<Include file="([^"]+)"')
      if file then loadFile(dir .. "/" .. file) end
    end
    return
  end
  local chunk = assert(loadfile(root .. "/" .. path))
  chunk("SpicyLootRolls", ns)
end
for line in io.lines(root .. "/SpicyLootRolls.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then loadFile(line) end
end

local function fire(event, ...)
  for _, f in ipairs(ALLFRAMES) do
    if f.__events and f.__events[event] and f.__scripts.OnEvent then f.__scripts.OnEvent(f, event, ...) end
  end
end
local function runAll(times) for _ = 1, times or 10 do runTimers() end end
local function update(key, secs)
  local w = ns.ui.windows[key]
  if w and w.__scripts.OnUpdate then w.__scripts.OnUpdate(w, secs or 2) end
end
local failed = false
local function step(name, fn)
  local ok, err = pcall(fn)
  io.write((ok and "ok   " or "FAIL ") .. name .. (ok and "" or (": " .. tostring(err))), "\n")
  if not ok then failed = true end
end
local function shown(key) return ns.ui.windows[key] and ns.ui.windows[key].__shown end

step("load and log in", function()
  fire("ADDON_LOADED", "SpicyLootRolls")
  fire("PLAYER_LOGIN")
  assert(ns.core.db, "no saved data")
  runAll(3)
end)

-- tools/preview: the addon loaded and logged in, then scene.lua draws one screen
if PREVIEW then
  PREVIEW.run({ ns = ns, fire = fire, runTimers = runTimers })
  return
end

step("rules: armor, slots, ranking", function()
  local r = ns.rules
  local robe = ns.core.itemInfo(19145)
  assert(r.slot(robe) == "Chest", "robe slot")
  assert(r.crossArmor(robe, "PALADIN") == "plate", "paladin on cloth")
  assert(r.crossArmor(robe, "MAGE") == nil, "mage on cloth")
  local list, tie = r.rank({
    { name = "A", tier = "MS", total = 90, flags = {} },
    { name = "B", tier = "BIS", total = 92, flags = { "Can wear plate" } },
    { name = "C", tier = "BIS", total = 75, flags = {} },
  })
  assert(list[1].name == "C" and list[2].name == "B" and list[3].name == "A", "order " .. list[1].name .. list[2].name .. list[3].name)
  assert(not tie)
  assert(ns.rolls.pattern(RANDOM_ROLL_RESULT) and ("Bob rolls 57 (1-100)"):match(ns.rolls.pattern(RANDOM_ROLL_RESULT)) == "Bob")
end)

step("every window opens, in both looks", function()
  for _, theme in ipairs({ "classic", "spicy" }) do
    ns.ui.setTheme(theme)
    for _, key in ipairs({ "control", "results" }) do
      ns.ui.open(key)
      assert(shown(key), key .. " not shown")
      ns.ui.close(key)
    end
  end
  ns.ui.setTheme("classic")
end)

-- every page of the main window, with nothing in it and in a test raid; no page may fail to build
local function allPages(when)
  for _, s in ipairs(ns.window.pages) do
    ns.window.show(s.id, true)
    assert(ns.window.frame.__shown, "window not shown")
    for _, o in ipairs(OBJECTS) do
      if o.__shown and o.__text and tostring(o.__text):find("Could not build this page", 1, true) then
        error(s.id .. " (" .. when .. ") failed to build")
      end
    end
  end
end
step("main window: every page, empty", function() allPages("empty") end)
step("main window: resizing lays the page out again", function()
  ns.window.show("home")
  ns.window.frame:SetSize(1200, 900)
  ns.window.relayout()
  assert(ns.window.current == "home")
end)

step("slash commands", function()
  for _, cmd in ipairs({ "", "help", "history", "settings", "news", "bis", "bis item:19145", "add item:16853", "theme", "theme", "minimap", "minimap" }) do
    SlashCmdList.SPICYLOOTROLLS(cmd)
  end
  assert(ns.history.hasBis("Player-1-00000001", 19145), "bis not added")
  local s = ns.rolls.session()
  assert(s and #s.items == 1, "item not added")
  runAll(5)
end)

step("loot lines add items once", function()
  local before = #ns.rolls.session().items
  IsInGroup = function() return true end
  fire("CHAT_MSG_LOOT", "Bob receives loot: |cffa335ee|Hitem:19145::::::::60:::::|h[Robe of Volatile Power]|h|r.")
  assert(#ns.rolls.session().items == before + 1, "loot line not added")
  fire("CHAT_MSG_LOOT", "Bob receives loot: |cffa335ee|Hitem:19145::::::::60:::::|h[Robe of Volatile Power]|h|r.")
  assert(#ns.rolls.session().items == before + 1, "the same drop added twice")
  IsInGroup = function() return false end
end)

for _, scenario in ipairs({ "solo", "rolls", "tie", "lock", "pug", "regular", "derby" }) do
  step("test scenario: " .. scenario, function()
    SlashCmdList.SPICYLOOTROLLS("test " .. scenario)
    runAll(12)
    for _, key in ipairs({ "control", "results", "popup", "derby" }) do update(key, 1.2) end
    if scenario == "derby" then
      local d = ALLFRAMES
      for _ = 1, 10 do for _, f in ipairs(d) do if f.__shown and f.__scripts.OnUpdate then pcall(f.__scripts.OnUpdate, f, 1) end end end
      return
    end
    assert(ns.window.isOpen() and ns.window.current == "loot", "loot page not shown: " .. tostring(ns.window.isOpen()) .. " " .. tostring(ns.window.current))
    if scenario ~= "solo" then
      local r = ns.rolls.current
      assert(r, "no roll open")
      assert(shown("popup"), "popup not shown")
      if scenario == "pug" then
        for _, tier in ipairs({ "BIS", "MS", "OS" }) do ns.rolls.startRound(tier); runAll(8); ns.rolls.endRound() end
      end
      local res = ns.rolls.results()
      assert(#res.entries > 0, "no rolls arrived")
      if scenario == "rolls" then
        assert(res.suggested.name == "Ashveil", "suggested " .. tostring(res.suggested.name))
        local flagged = {}
        for _, e in ipairs(res.entries) do for _, fl in ipairs(e.flags) do flagged[e.name .. ":" .. fl] = true end end
        assert(flagged["Brannoc:Can wear plate"], "Brannoc not flagged")
        local nyra
        for k in pairs(flagged) do if k:match("^Nyra:Won a BIS Chest") then nyra = true end end
        assert(nyra, "Nyra's earlier BIS not flagged")
      end
      if scenario == "tie" then assert(res.tie or res.suggested, "tie") end
      if scenario == "lock" then
        assert(ns.rolls.incoming.locked or ns.rolls.rules == nil, "")
        ns.rolls.choose("BIS")
        assert(not ns.rolls.incoming.answer, "a locked BIS was accepted")
      end
      -- answer our own popup, then award
      ns.rolls.choose("MS")
      fire("CHAT_MSG_SYSTEM", "Tester rolls 50 (1-100)")
      update("popup", 1)
      ns.ui.open("results")
      local rs = ns.ui.windows.results
      rs.__scripts.OnUpdate(rs, 2)
      ns.rolls.award(ns.rolls.results().suggested.guid)
      runAll(5)
      for _, f in ipairs(ALLFRAMES) do if f.__shown and f.__scripts.OnUpdate then pcall(f.__scripts.OnUpdate, f, 2) end end
      assert(ns.rolls.current == nil, "roll still open")
      assert(ns.rolls.session().items[1].status == "done", "item not done")
    end
  end)
end

step("main window: every page, in a test raid, both looks", function()
  SlashCmdList.SPICYLOOTROLLS("test rolls")
  runAll(12)
  allPages("test")
  ns.ui.setTheme("spicy")
  allPages("test, modern")
  ns.ui.setTheme("classic")
  -- the page follows what changes
  ns.window.show("loot")
  ns.rolls.addItem("item:16805", "added by hand")
  ns.window.show("raids")
end)

step("test mode leaves nothing behind", function()
  SlashCmdList.SPICYLOOTROLLS("test stop")
  local real = ns.core.db.global
  for _, e in pairs(real.history) do assert(not tostring(e.winnerName):match("^Ashveil"), "test history saved") end
  assert(#sentChat == 0, "test mode posted to chat")
  for _, m in ipairs(sentAddon) do assert(not m.msg:match("^O~"), "test mode sent an addon message") end
end)

step("a real roll, solo: start, answer, chat roll, award", function()
  local s = ns.rolls.session()
  ns.rolls.start(1)
  assert(ns.rolls.current, "no roll")
  assert(ns.rolls.incoming, "no popup for the leader")
  assert(not ns.rolls.incoming.answer, "already answered: " .. tostring(ns.rolls.incoming.answer))
  local before = rolled
  ns.rolls.choose("BIS")
  assert(rolled == before + 1, "RandomRoll not called")
  fire("CHAT_MSG_SYSTEM", "Tester Family rolls 77 (1-100)") -- WoW Forever: the roll line has the family name
  fire("CHAT_MSG_SYSTEM", "Tester rolls 99 (1-100)") -- a second roll doesn't count
  local res = ns.rolls.results()
  assert(res.entries[1] and res.entries[1].roll == 77, "roll not counted once")
  assert(ns.rolls.incoming and ns.rolls.incoming.myRoll == 77, "our roll not on our popup")
  ns.rolls.award(res.entries[1].guid)
  runAll(10)
  assert(#ns.history.entries() >= 1, "no history")
  ns.window.show("history")
  ns.window.show("raids")
end)

step("a finished raid goes into the raids record", function()
  local before = #ns.rolls.raids()
  ns.rolls.newSession(true)
  assert(#ns.rolls.raids() == before + 1, "raid not kept")
  local r = ns.rolls.raids()[1]
  assert(#r.items >= 1 and r.raiders and next(r.raiders), "raid record incomplete")
  ns.window.show("raids", true)
  ns.window.show("raiders", true)
end)

step("messages from others are checked", function()
  local core = ns.core
  -- a stranger's history is ignored; a bad item string is ignored
  core.receive("H~Player-9-0000BEEF~x1~1700000000~item:1~Chest~Player-9-0000BEEF~Evil~MAGE~BIS~100~0", "GUILD", "Stranger")
  local found
  for _, e in ipairs(ns.history.entries()) do if e.id == "x1" then found = true end end
  assert(not found, "untrusted history accepted")
  core.receive("O~Player-9-0000BEEF~123~item:1|cff~30", "RAID", "Tester")
  core.receive("B~Player-9-0000BEEF~Bob~1700000000~1~1~19145,16853", "GUILD", "Bob")
  assert(ns.history.hasBis("Player-9-0000BEEF", 16853), "a BIS list wasn't taken")
end)

-- A group: the real players behind raid1-3 (name, rank, class, GUID)
local function inRaid(people)
  IsInGroup = function() return true end
  IsInRaid = function() return true end
  GetRaidRosterInfo = function(i)
    local p = people[i]; if not p then return nil end
    return p[1], p[2], 1, 60, p[3], p[3], "Molten Core", true
  end
  UnitGUID = function(unit)
    local i = tonumber(tostring(unit):match("^raid(%d+)$"))
    if i and people[i] then return people[i][4] end
    return "Player-1-00000001"
  end
  UnitIsGroupLeader = function(unit)
    if unit == "player" then return people[1][2] == 2 end
    return true
  end
end
local function outOfRaid()
  IsInGroup = function() return false end
  IsInRaid = function() return false end
  UnitGUID = function() return "Player-1-00000001" end
  UnitIsGroupLeader = function() return true end
end
local function sentSince(n, pattern)
  for i = n + 1, #sentAddon do if sentAddon[i].msg:match(pattern) then return sentAddon[i] end end
end

step("group test, the leader: the real players get the roll, nothing is saved", function()
  local core = ns.core
  inRaid({ { "Tester", 2, "WARRIOR", "Player-1-00000001" }, { "Bob", 0, "PRIEST", "Player-1-0000000B" },
    { "Carl", 0, "WARRIOR", "Player-1-0000000C" } })
  local saved = #ns.history.entries()
  local a0, c0, before = #sentAddon, #sentChat, rolled
  SlashCmdList.SPICYLOOTROLLS("test rolls")
  assert(ns.test.active and ns.test.group, "not a group test")
  assert(ns.test.realCount == 2, "real players: " .. tostring(ns.test.realCount))
  assert(#ns.test.roster == 20, "raid size " .. #ns.test.roster)
  assert(sentSince(a0, "^T~Player%-1%-00000001~on~"), "the group wasn't told")
  runAll(3)
  local r = ns.rolls.current
  assert(r, "no roll open")
  local o = sentSince(a0, "^O~")
  assert(o and o.channel == "RAID" and o.msg:match("~T$"), "the roll didn't go to the raid as a test: " .. tostring(o and o.msg))
  -- Bob has the addon: answers the check and the popup, then really rolls
  core.receive("V!~Player-1-0000000B~0.1.0", "RAID", "Bob")
  assert(ns.rolls.addonUsers["Player-1-0000000B"], "Bob's V! not heard")
  core.receive("A~Player-1-0000000B~" .. r.id .. "~MS", "RAID", "Bob")
  assert(r.answers["Player-1-0000000B"], "Bob's answer not heard")
  fire("CHAT_MSG_SYSTEM", "Bob Family rolls 64 (1-100)")
  assert(r.rolls["Player-1-0000000B"] and r.rolls["Player-1-0000000B"].roll == 64, "Bob's roll not counted")
  -- a stranger's answer and guild history are still ignored in a test
  core.receive("A~Player-9-0000BEEF~" .. r.id .. "~BIS", "RAID", "Stranger")
  assert(not r.answers["Player-9-0000BEEF"], "a stranger's answer counted")
  core.receive("H~Player-1-0000000B~x9~1700000000~item:19145~Chest~Player-1-0000000B~Bob~PRIEST~BIS~99~0", "GUILD", "Bob")
  -- Carl has no addon: a chat round in raid chat, marked as a test, and his /roll counts
  assert(#ns.rolls.missing() >= 1, "Carl not missing")
  ns.rolls.startRound("BIS")
  assert(sentChat[#sentChat] and sentChat[#sentChat].text:match("^%[Test%] "), "round call not posted as a test")
  fire("CHAT_MSG_SYSTEM", "Carl rolls 33 (1-100)")
  assert(r.rolls["Player-1-0000000C"], "Carl's chat roll not counted")
  -- our own answer is a real /roll now
  ns.rolls.choose("OS")
  assert(rolled == before + 1, "our roll wasn't a real /roll")
  runAll(12)
  local a1 = #sentAddon
  ns.rolls.award("Player-1-0000000B")
  local w = sentSince(a1, "^W~")
  assert(w and w.msg:match("~T$"), "the award wasn't marked as a test: " .. tostring(w and w.msg))
  assert(sentSince(a1, "^D~"), "no Derby runners")
  runAll(5)
  for i = a0 + 1, #sentAddon do assert(sentAddon[i].channel ~= "GUILD", "a group test sent to the guild: " .. sentAddon[i].msg) end
  local a2 = #sentAddon
  SlashCmdList.SPICYLOOTROLLS("test stop")
  assert(sentSince(a2, "^T~Player%-1%-00000001~off"), "the group wasn't told the test is over")
  assert(#ns.history.entries() == saved, "a group test saved history")
  for _, e in ipairs(ns.history.entries()) do assert(e.id ~= "x9", "guild history taken during a test") end
  assert(#sentChat > c0, "")
  -- the Derby scenario plays for the group too
  local a3 = #sentAddon
  SlashCmdList.SPICYLOOTROLLS("test derby")
  assert(sentSince(a3, "^W~.*~T$") and sentSince(a3, "^D~"), "the Derby wasn't sent to the group")
  SlashCmdList.SPICYLOOTROLLS("test stop")
  -- not the leader: the test is just ours
  inRaid({ { "Tester", 0, "WARRIOR", "Player-1-00000001" }, { "Lead", 2, "MAGE", "Player-1-000000AA" } })
  UnitIsGroupAssistant = function() return false end
  local a4 = #sentAddon
  SlashCmdList.SPICYLOOTROLLS("test solo")
  assert(ns.test.active and not ns.test.group, "a raider's test included the group")
  assert(not sentSince(a4, "^T~"), "a raider's test told the group")
  SlashCmdList.SPICYLOOTROLLS("test stop")
end)

step("group test, a raider: a test roll from the leader", function()
  local core = ns.core
  inRaid({ { "Tester", 0, "WARRIOR", "Player-1-00000001" }, { "Lead", 2, "MAGE", "Player-1-000000AA" } })
  local saved = #ns.history.entries()
  core.receive("T~Player-1-000000AA~on~Fake players answer and roll.", "RAID", "Lead")
  assert(ns.rolls.testBy == "Lead", "test start not heard")
  core.receive("O~Player-1-000000AA~555111~item:19145~30~T", "RAID", "Lead")
  local inc = ns.rolls.incoming
  assert(inc and inc.test and inc.id == "555111", "no test popup")
  ns.ui.open("popup")
  assert(shown("popup"), "popup not shown")
  ns.ui.setTheme("spicy"); ns.ui.open("popup"); ns.ui.setTheme("classic")
  local a0, before = #sentAddon, rolled
  ns.rolls.choose("MS")
  assert(sentSince(a0, "^A~Player%-1%-00000001~555111~MS$"), "our answer wasn't sent")
  assert(rolled == before + 1, "no real /roll")
  core.receive("W~Player-1-000000AA~555111~item:19145~Tester~WARRIOR~MS~50~50~0~~T", "RAID", "Lead")
  core.receive("D~Player-1-000000AA~555111~Tester:WARRIOR:50,Ashveil:MAGE:40", "RAID", "Lead")
  runAll(5)
  assert(ns.rolls.incoming == nil, "popup still open after the award")
  -- a second test roll, closed when the leader stops the test
  core.receive("O~Player-1-000000AA~555222~item:16853~30~T", "RAID", "Lead")
  assert(ns.rolls.incoming, "second roll")
  core.receive("T~Player-1-000000AA~off", "RAID", "Lead")
  assert(ns.rolls.incoming == nil and ns.rolls.testBy == nil, "the popup stayed after the test ended")
  -- someone who isn't the leader can't start one
  core.receive("T~Player-9-0000BEEF~on~x", "RAID", "Stranger")
  assert(ns.rolls.testBy == nil, "a stranger started a test")
  assert(#ns.history.entries() == saved, "a raider saved test history")
  outOfRaid()
end)

step("the Murloc Derby: the leader's switch for the raid, and each player's own", function()
  local core, rolls = ns.core, ns.rolls
  local played = 0
  local realPlay = ns.derby.play
  ns.derby.play = function(d) played = played + 1 end
  local function award()
    rolls.addItem("item:16805", "added by hand")
    local s = rolls.session()
    rolls.start(#s.items)
    rolls.choose("MS")
    fire("CHAT_MSG_SYSTEM", "Tester rolls 40 (1-100)")
    rolls.award(rolls.results().entries[1].guid)
    runAll(5)
  end
  -- on for the raid and for me: the race
  core.db.profile.derby = true
  rolls.setMod("derby", true)
  local a0 = #sentAddon
  award()
  assert(played == 1, "the Derby didn't play")
  -- the leader turns it off for the raid: no runners go out, and no race here either
  rolls.setMod("derby", false)
  assert(core.db.profile.mods.derby == false, "the raid default wasn't kept")
  local a1 = #sentAddon
  award()
  assert(played == 1, "the Derby played with the raid's switch off")
  for i = a1 + 1, #sentAddon do assert(not sentAddon[i].msg:match("^D~"), "runners sent with the Derby off") end
  rolls.setMod("derby", true)
  -- a raider who turned it off: the leader's runners arrive, but they get a chat line
  core.db.profile.derby = false
  rolls.onAward({ id = "x", info = core.itemInfo("item:16805"), winner = "Bob", class = "PRIEST", tier = "MS", total = 50,
    runners = { { name = "Bob", class = "PRIEST", total = 50 } } })
  assert(played == 1, "the Derby played for someone who turned it off")
  core.db.profile.derby = true
  rolls.onAward({ id = "y", info = core.itemInfo("item:16805"), winner = "Bob", class = "PRIEST", tier = "MS", total = 50,
    runners = { { name = "Bob", class = "PRIEST", total = 50 } } })
  assert(played == 2, "the Derby didn't play for a raider")
  ns.derby.play = realPlay
  ns.window.show("loot", true)
  ns.window.show("rolls", true)
  ns.window.show("look", true)
end)

step("auto chat rounds, BIS mode off, and the snapshots everyone watches", function()
  local core, rolls = ns.core, ns.rolls
  inRaid({ { "Tester", 2, "WARRIOR", "Player-1-00000001" }, { "Bob", 0, "PRIEST", "Player-1-0000000B" },
    { "Carl", 0, "WARRIOR", "Player-1-0000000C" } })
  -- auto rounds: Carl has no addon, so the rounds run by themselves
  rolls.addItem("item:19145", "added by hand")
  local c0 = #sentChat
  rolls.start(#rolls.session().items)
  local r = rolls.current
  core.receive("V!~Player-1-0000000B~0.1.0", "RAID", "Bob")
  runTimers() -- the addon check and the 4 s wait
  assert(r.auto and r.round == "BIS", "the rounds didn't start by themselves: " .. tostring(r.round))
  assert(sentChat[c0 + 1] and sentChat[c0 + 1].text:match("^Roll for BIS for .*: /roll now") and sentChat[c0 + 1].channel == "RAID_WARNING",
    "no raid warning: " .. tostring(sentChat[c0 + 1] and sentChat[c0 + 1].text))
  rolls.endRound()
  assert(r.round == "MS" and r.auto, "MS didn't follow")
  assert(sentChat[#sentChat].text:match("^Roll for MS for "), "no MS warning")
  fire("CHAT_MSG_SYSTEM", "Carl rolls 33 (1-100)")
  assert(r.answers["Player-1-0000000C"].tier == "MS", "Carl's roll not in the MS round")
  core.receive("A~Player-1-0000000B~" .. r.id .. "~OS", "RAID", "Bob")
  fire("CHAT_MSG_SYSTEM", "Bob rolls 81 (1-100)")
  -- the snapshot that goes out
  local a0 = #sentAddon
  runTimers()
  runAll(4)
  local snap
  for i = a0 + 1, #sentAddon do if sentAddon[i].msg:match("^S~") then snap = sentAddon[i].msg end end
  assert(snap and snap:match("Carl:WARRIOR:MS:33:") and snap:match("Bob:PRIEST:OS:81:"), "snapshot: " .. tostring(snap))
  rolls.startRound("OS") -- by hand: the automatic rounds stop
  assert(not r.auto, "a round by hand didn't stop the auto rounds")
  rolls.cancel()
  runAll(4)

  -- BIS mode off: no BIS in the popup, the rounds or the answers
  rolls.setMod("bis", false)
  a0 = #sentAddon
  rolls.addItem("item:16853", "added by hand")
  rolls.start(#rolls.session().items)
  r = rolls.current
  local o
  for i = a0 + 1, #sentAddon do if sentAddon[i].msg:match("^O~") then o = sentAddon[i].msg end end
  assert(o and o:match("~N$"), "O didn't say BIS mode is off: " .. tostring(o))
  ns.ui.open("popup")
  rolls.choose("BIS")
  assert(not rolls.incoming.answer, "BIS accepted with BIS mode off")
  runTimers()
  assert(r.round == "MS", "with BIS mode off the rounds should start at MS: " .. tostring(r.round))
  core.receive("A~Player-1-0000000B~" .. r.id .. "~BIS", "RAID", "Bob")
  assert(r.answers["Player-1-0000000B"].tier == "MS", "a BIS answer counted with BIS mode off")
  ns.ui.open("control")
  rolls.cancel()
  runAll(4)
  rolls.setMod("bis", true)

  -- a raider (no assist): watches the leader's roll in the simple list
  inRaid({ { "Tester", 0, "WARRIOR", "Player-1-00000001" }, { "Lead", 2, "MAGE", "Player-1-000000AA" },
    { "Bob", 0, "PRIEST", "Player-1-0000000B" } })
  core.receive("O~Player-1-000000AA~777001~item:19145~30", "RAID", "Lead")
  assert(rolls.watching and rolls.watching.id == "777001", "not watching")
  assert(not shown("results"), "a raider got the full results")
  core.receive("S~Player-1-000000AA~777001~3~1~2~4~MS~0~Bob:PRIEST:BIS:88:93:5/0/0:rl,Ashveil:MAGE:MS:71:71:0/0/0:", "RAID", "Lead")
  assert(#rolls.watching.res.entries == 0, "half a snapshot was used")
  core.receive("S~Player-1-000000AA~777001~3~2~2~4~MS~0~Kestrin:WARLOCK:MS:::0/0/0:,Nyra:PRIEST:PASS:::0/0/0:", "RAID", "Lead")
  local res = rolls.watching.res
  assert(#res.entries == 2 and res.entries[1].name == "Bob" and res.entries[1].regular, "snapshot not read")
  assert(res.waiting[1] == "Kestrin" and res.passed[1] == "Nyra", "waiting / passed not read")
  core.receive("S~Player-1-000000AA~777001~2~1~1~0~~0~Evil:MAGE:BIS:100:100:0/0/0:", "RAID", "Lead") -- an older one
  assert(rolls.watching.res.entries[1].name == "Bob", "an older snapshot replaced a newer one")
  core.receive("S~Player-9-0000BEEF~777001~9~1~1~0~~0~Evil:MAGE:BIS:100:100:0/0/0:", "RAID", "Stranger")
  assert(rolls.watching.res.entries[1].name == "Bob", "a stranger's snapshot was taken")
  ns.ui.open("picks")
  assert(shown("picks"), "picks window not shown")
  local tipRow
  for _, b in ipairs(ns.ui.windows.picks.rows) do if b.mods and #b.mods > 0 then tipRow = b end end
  assert(tipRow and tipRow.who == "Bob" and tipRow.total == 93, "no bonus tooltip on Bob's row")
  tipRow:GetScript("OnEnter")(tipRow)
  ns.ui.setTheme("spicy"); ns.ui.open("picks"); ns.ui.setTheme("classic")
  core.receive("W~Player-1-000000AA~777001~item:19145~Bob~PRIEST~BIS~88~93~0~+5 regular", "RAID", "Lead")
  runAll(3)
  assert(rolls.watching.closed and rolls.watching.winner == "Bob", "the award didn't close the watched roll")
  ns.ui.close("picks")

  -- an assist: the leader's loot list and the whole results
  UnitIsGroupAssistant = function() return true end
  local s = rolls.session()
  local n = #s.items
  core.receive("I~Player-1-000000AA~Creature-0-1-2-3-4-5:1:item:17073~item:17073~dropped", "RAID", "Lead")
  core.receive("I~Player-1-000000AA~Creature-0-1-2-3-4-5:1:item:17073~item:17073~dropped", "RAID", "Lead")
  assert(#s.items == n + 1 and s.items[#s.items].item == "item:17073", "the leader's item didn't reach the assist once")
  core.receive("I~Player-9-0000BEEF~~item:17065~dropped", "RAID", "Stranger")
  assert(#s.items == n + 1, "a stranger's item was taken")
  core.receive("O~Player-1-000000AA~777002~item:17073~30", "RAID", "Lead")
  assert(s.items[#s.items].status == "rolling", "the assist's list doesn't show the roll")
  assert(shown("results"), "the assist didn't get the results")
  core.receive("S~Player-1-000000AA~777002~1~1~1~0~~0~Bob:PRIEST:MS:50:55:5/0/0:ra", "RAID", "Lead")
  ns.ui.open("results")
  local before = #ns.history.entries()
  local a1 = #sentAddon
  rolls.start(#s.items - 0) -- can't start a second roll while the leader's is open
  assert(rolls.current == nil, "an assist started a roll over the leader's")
  core.receive("W~Player-1-000000AA~777002~item:17073~Bob~PRIEST~MS~50~55~0~", "RAID", "Lead")
  runAll(3)
  assert(s.items[#s.items].status == "done" and s.items[#s.items].winnerName == "Bob", "the award didn't reach the assist's list")
  assert(#ns.history.entries() == before, "the assist recorded history")
  ns.window.show("loot", true)
  UnitIsGroupAssistant = function() return false end
  outOfRaid()
end)

step("start and end the raid", function()
  local core, rolls = ns.core, ns.rolls
  inRaid({ { "Tester", 2, "WARRIOR", "Player-1-00000001" }, { "Bob", 0, "PRIEST", "Player-1-0000000B" },
    { "Carl", 0, "WARRIOR", "Player-1-0000000C" } })
  local raidsBefore = #rolls.raids()
  local a0 = #sentAddon
  ns.window.show("loot", true)
  rolls.startRaid()
  local s = rolls.session()
  assert(s.started and #s.items == 0 and rolls.active(s), "raid not started fresh")
  assert(#rolls.raids() == raidsBefore + 1, "the last night wasn't kept")
  assert(s.raiders["Player-1-0000000C"], "the group wasn't noted")
  assert(sentSince(a0, "^N~Player%-1%-00000001~start") and sentSince(a0, "^V%?~"), "the group wasn't told / checked")
  core.receive("V!~Player-1-0000000B~0.2.0", "RAID", "Bob")
  ns.window.show("loot")
  assert(#rolls.missing() == 1 and rolls.missing()[1].name == "Carl", "missing: " .. #rolls.missing())
  rolls.startRaid() -- again straight away, with nothing on the list: the same night
  assert(#rolls.raids() == raidsBefore + 1, "an empty night was kept")
  rolls.addItem("item:19145", "added by hand")
  rolls.endRaid()
  assert(s.ended and not rolls.active(s), "raid not ended")
  assert(sentSince(a0, "^N~Player%-1%-00000001~end"), "the group wasn't told it ended")
  ns.window.show("loot")
  rolls.addItem("item:16853", "dropped")
  assert(rolls.session() ~= s and #rolls.raids() == raidsBefore + 2, "loot after the end didn't start a new night")
  -- an assist follows the leader's start and end
  inRaid({ { "Tester", 0, "WARRIOR", "Player-1-00000001" }, { "Lead", 2, "MAGE", "Player-1-000000AA" } })
  UnitIsGroupAssistant = function() return true end
  core.receive("N~Player-1-000000AA~start~Molten Core", "RAID", "Lead")
  assert(rolls.session().started and #rolls.session().items == 0, "the assist didn't start the night")
  core.receive("N~Player-1-000000AA~end", "RAID", "Lead")
  assert(rolls.session().ended, "the assist's night didn't end")
  core.receive("N~Player-9-0000BEEF~start~x", "RAID", "Stranger")
  assert(rolls.session().ended, "a stranger started a night")
  UnitIsGroupAssistant = function() return false end
  -- a raider: just told
  local p0 = #printed
  core.receive("N~Player-1-000000AA~start~Molten Core", "RAID", "Lead")
  outOfRaid()
end)

step("the raid warning switch", function()
  local core = ns.core; local p = core.db.profile
  inRaid({ { "Tester", 2, "WARRIOR", "Player-1-00000001" }, { "Bob", 0, "PRIEST", "Player-1-0000000B" } })
  UnitIsGroupLeader = function() return true end
  ns.rolls.post("Roll for MS for x", true)
  assert(ns.rolls.posted[#ns.rolls.posted].channel == "RAID_WARNING", "not a raid warning")
  p.raidWarnings = false
  ns.rolls.post("Roll for MS for x", true)
  assert(ns.rolls.posted[#ns.rolls.posted].channel == "RAID", "still a raid warning with the switch off")
  p.raidWarnings = true
  UnitIsGroupLeader = function() return false end
  outOfRaid()
end)

step("a roll in a party (no raid): addon messages, chat rounds and the award", function()
  local core, rolls = ns.core, ns.rolls
  local party = { party1 = { "Bob", "PRIEST", "Player-1-0000000B" }, party2 = { "Carl", "WARRIOR", "Player-1-0000000C" } }
  local oldExists, oldName, oldClass = UnitExists, UnitName, UnitClass
  IsInGroup = function() return true end
  IsInRaid = function() return false end
  UnitExists = function(u) return party[u] ~= nil or u == "player" end
  UnitName = function(u) return party[u] and party[u][1] or "Tester" end
  UnitClass = function(u) local p = party[u]; if p then return p[2], p[2] end return "Warrior", "WARRIOR" end
  UnitGUID = function(u) return party[u] and party[u][3] or "Player-1-00000001" end
  UnitIsGroupLeader = function(u) return u == "player" end
  assert(#core.roster() == 3, "party roster: " .. #core.roster())
  assert(core.canLead(), "the party leader can't lead")
  local a0, c0 = #sentAddon, #sentChat
  rolls.addItem("item:19145::::::::60:::::", "test")
  local s = rolls.session()
  rolls.start(#s.items)
  local r = rolls.current
  assert(r, "no roll in a party")
  local o = sentSince(a0, "^O~")
  assert(o and o.channel == "PARTY", "the roll didn't go to the party: " .. tostring(o and o.channel))
  core.receive("V!~Player-1-0000000B~0.2.1", "PARTY", "Bob")
  core.receive("A~Player-1-0000000B~" .. r.id .. "~MS", "PARTY", "Bob")
  assert(r.answers["Player-1-0000000B"], "Bob's answer not heard in a party")
  fire("CHAT_MSG_SYSTEM", "Bob Family rolls 64 (1-100)")
  assert(r.rolls["Player-1-0000000B"], "Bob's roll not counted in a party")
  rolls.startRound("MS")
  local call = sentChat[#sentChat]
  assert(call and #sentChat > c0 and call.channel == "PARTY", "the round call didn't go to party chat: " .. tostring(call and call.channel))
  fire("CHAT_MSG_SYSTEM", "Carl rolls 33 (1-100)")
  assert(r.rolls["Player-1-0000000C"], "Carl's chat roll not counted in a party")
  -- a 1: the fanfare (once per player per roll)
  local p0 = #printed
  fire("CHAT_MSG_SYSTEM", "Carl Family rolls 1 (1-100)")
  fire("CHAT_MSG_SYSTEM", "Carl rolls 1 (1-100)")
  local ones = 0
  for i = p0 + 1, #printed do if tostring(printed[i]):find("rolled a 1") then ones = ones + 1 end end
  assert(ones == 1, "the fanfare for a 1: " .. ones)
  assert(ns.ui.splashFrame and ns.ui.splashFrame.__shown ~= false, "no splash")
  rolls.endRound()
  local res = rolls.results()
  assert(res.suggested and res.suggested.name == "Bob", "suggested: " .. tostring(res.suggested and res.suggested.name))
  rolls.award(res.suggested.guid)
  runAll(10)
  assert(sentSince(a0, "^W~") and sentSince(a0, "^W~").channel == "PARTY", "the award didn't go to the party")
  -- the other side: we're a party member, the leader has a family name ("Lead Family")
  party = { party1 = { "Lead", "MAGE", "Player-1-000000AA" }, party2 = { "Bob", "PRIEST", "Player-1-0000000B" } }
  UnitIsGroupLeader = function(u) return u == "party1" end
  rolls.incoming, rolls.watching = nil, nil
  core.receive("O~Player-1-0000000B~p1~item:19145~30", "PARTY", "Bob Family") -- not the leader
  assert(not rolls.incoming, "a party member who isn't the leader started a roll")
  core.receive("O~Player-1-000000AA~p2~item:19145~30", "PARTY", "Bob Family") -- the leader's GUID, someone else's name
  assert(not rolls.incoming, "a forged leader GUID was taken")
  core.receive("O~Player-1-000000AA~p3~item:19145~30", "PARTY", "Lead Family-Realm")
  assert(rolls.incoming and rolls.incoming.id == "p3", "no popup from a party leader with a family name")
  rolls.incoming, rolls.watching = nil, nil
  UnitExists, UnitName, UnitClass = oldExists, oldName, oldClass
  outOfRaid()
end)

if #errors > 0 then
  for _, e in ipairs(errors) do io.write("ERROR ", e, "\n") end
  failed = true
end
if failed then os.exit(1) end
io.write("all good\n")
