-- Spicy Loot Rolls: the core. Saved data, events, addon messages, the group roster and small helpers.
-- Everything else talks to the game through here, so test mode (Test.lua) can stand in for it.
local ADDON, ns = ...
local core = {}
ns.core = core
ns.test = ns.test or { active = false }

core.VERSION = "0.2.1"
core.PREFIX = "SLR"
core.SEP = "~"
core.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
core.FONT_HEAD = core.MEDIA .. "Fonts\\Bangers.ttf"

local DEFAULTS = {
  profile = {
    theme = "classic", -- "classic" (Classic WoW, the default) or "spicy" (Modern)
    fanfare = true, -- a splash and a chat line when someone rolls a 100 or a 1 (the sounds: Sounds)
    derby = true, -- my own choice: show the Murloc Derby when an item is awarded (else a chat line)
    sound = true,
    sounds = {}, -- moment -> library key (Sounds.lua)
    minimap = { hide = false, angle = 205 },
    -- a new raid's switches (the leader changes them per raid): the bonuses, bis (BIS mode; off: MS / OS /
    -- Disenchant only) and derby (the Murloc Derby for the whole raid)
    mods = { regular = true, badluck = true, tax = false, derby = true, bis = true },
    autoRounds = true, -- players without the addon: the chat rounds run by themselves
    raidWarnings = true, -- chat round calls as raid warnings (off: plain raid chat)
    assistView = true, -- as an assist, open the results when the leader starts a roll
    rollSeconds = 30,
    roundSeconds = 20,
    minQuality = 4, -- items of this quality and up go on the loot list by themselves
    shareGuild = true, -- loot history, attendance and BIS lists with the guild
    testGroup = true, -- a test started while in a group includes the group (its players get the rolls)
    pos = {},
  },
  global = {
    history = {}, -- id -> entry (see History.lua)
    attendance = {}, -- "YYYY-MM-DD" -> { [guid] = true }
    bis = {}, -- guid -> { name, t, items = { [itemID] = addedTime } }
    session = nil, -- tonight's raid (see Rolls.lua)
    raids = {}, -- earlier raids, newest first (rolls.archive)
    seenVersion = nil,
  },
}

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------
function core.isSecret(v)
  return issecretvalue ~= nil and issecretvalue(v) or false
end

-- Text from other players: plain, short, no escape codes, no separator.
function core.safeText(s, max)
  if type(s) ~= "string" or core.isSecret(s) then return nil end
  s = s:gsub("[%c|~]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s:sub(1, max or 40)
end

function core.safeNumber(s, lo, hi)
  local n = tonumber(s)
  if not n or n ~= n or n < lo or n > hi then return nil end
  return math.floor(n)
end

-- "item:12345:..." only (we never pass on a whole link from someone else)
function core.safeItemString(s)
  if type(s) ~= "string" or core.isSecret(s) or #s > 200 then return nil end
  if not s:match("^item:%d+[%-%d:]*$") then return nil end
  return s
end

function core.itemString(link)
  if type(link) ~= "string" or core.isSecret(link) then return nil end
  return core.safeItemString(link:match("|H(item:[%-%d:]+)|h") or link:match("^(item:[%-%d:]+)$"))
end

function core.itemID(s)
  return tonumber(type(s) == "string" and s:match("item:(%d+)") or s)
end

-- What we know about an item: the instant fields always, the name and link once the game has them.
function core.itemInfo(item)
  local str = core.itemString(item) or (tonumber(item) and ("item:" .. tonumber(item)))
  if not str then return nil end
  local id = core.itemID(str)
  local info = { str = str, id = id }
  local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if instant then
    local ok, _, _, _, equipLoc, icon, classID, subclassID = pcall(instant, str)
    if ok then info.equipLoc, info.icon, info.classID, info.subclassID = equipLoc, icon, classID, subclassID end
  end
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if getInfo then
    local ok, name, link, quality, ilvl = pcall(getInfo, str)
    if ok and name and not core.isSecret(name) then
      info.name, info.link, info.quality, info.ilvl = name, link, quality, ilvl
    end
  end
  if not info.name then
    info.name = "item " .. id
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  end
  info.link = info.link or ("|cffffffff|H" .. str .. "|h[" .. info.name .. "]|h|r")
  info.quality = info.quality or 4
  info.icon = info.icon or 134400
  return info
end

function core.qualityColor(q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 4]
  if type(c) == "table" and c.r then return c.r, c.g, c.b end
  return 0.64, 0.21, 0.93
end

function core.classColor(classFile)
  local c = (C_ClassColor and C_ClassColor.GetClassColor and classFile and C_ClassColor.GetClassColor(classFile))
    or (RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile])
  if type(c) == "table" and c.r then return c.r, c.g, c.b end
  return 0.8, 0.8, 0.8
end

function core.sound(moment)
  if ns.sounds then ns.sounds.play(moment) end
end

function core.chat(msg)
  print("|cffe85429Spicy Loot Rolls|r " .. tostring(msg))
end

function core.short(name)
  if type(name) ~= "string" or core.isSecret(name) then return nil end
  if Ambiguate then
    local ok, s = pcall(Ambiguate, name, "none")
    if ok and type(s) == "string" then name = s end
  end
  return (name:gsub("%-.*$", ""))
end

function core.now()
  return time()
end

function core.today(t)
  return date("%Y-%m-%d", t or core.now())
end

function core.split(msg)
  local out = {}
  for part in (msg .. core.SEP):gmatch("(.-)" .. core.SEP) do out[#out + 1] = part end
  return out
end

-- ---------------------------------------------------------------------------------------------
-- Events and our own signals
-- ---------------------------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers, signals = {}, {}

function core.on(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    pcall(frame.RegisterEvent, frame, event) -- an unknown event errors on the retail client
  end
  table.insert(handlers[event], fn)
end

local function run(list, ...)
  if not list then return end
  for _, fn in ipairs(list) do
    local ok, err = pcall(fn, ...)
    if not ok then geterrorhandler()(err) end
  end
end

frame:SetScript("OnEvent", function(_, event, ...) run(handlers[event], ...) end)

-- Our own signals: "changed" (anything the windows show), "roll" (a roll changed), ...
function core.listen(name, fn)
  signals[name] = signals[name] or {}
  table.insert(signals[name], fn)
end

function core.fire(name, ...)
  run(signals[name], ...)
end

-- ---------------------------------------------------------------------------------------------
-- The group
-- ---------------------------------------------------------------------------------------------
function core.myGUID()
  return ns.test.active and ns.test.me.guid or UnitGUID("player")
end

function core.myName()
  return ns.test.active and ns.test.me.name or UnitName("player")
end

-- Everyone in the group: { name, guid, class, unit, leader, assist, online, guild }
function core.roster()
  if ns.test.active then return ns.test.roster end
  local list = {}
  local function add(unit, name, classFile, rank, online)
    if not name or core.isSecret(name) then return end
    local guid = UnitGUID(unit)
    if core.isSecret(guid) then guid = nil end
    list[#list + 1] = {
      name = core.short(name), guid = guid, class = classFile, unit = unit,
      leader = rank == 2, assist = rank == 1, online = online ~= false,
      guild = UnitIsInMyGuild and UnitIsInMyGuild(unit) or false,
    }
  end
  if IsInRaid() then
    for i = 1, 40 do
      local name, rank, _, _, _, classFile, _, online = GetRaidRosterInfo(i)
      if name then add("raid" .. i, name, classFile, rank, online) end
    end
  else
    local _, classFile = UnitClass("player")
    add("player", UnitName("player"), classFile, (not IsInGroup() or UnitIsGroupLeader("player")) and 2 or 0, true)
    if IsInGroup() then
      for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists(unit) then
          local _, cf = UnitClass(unit)
          add(unit, UnitName(unit), cf, UnitIsGroupLeader(unit) and 2 or 0, UnitIsConnected(unit))
        end
      end
    end
  end
  return list
end

-- The first name: WoW Forever characters have a family name, which UnitName leaves out ("Name")
-- but roll messages and some others include ("Name Family").
function core.firstName(name)
  name = core.short(name)
  return name and (name:match("^([^%s]+)") or name)
end

-- By GUID or name; a name with a family name ("Name Family") matches the roster's "Name"
-- when only one player has that first name.
function core.member(nameOrGUID)
  if not nameOrGUID then return nil end
  local short = core.short(nameOrGUID)
  local first, found, count = core.firstName(nameOrGUID), nil, 0
  for _, m in ipairs(core.roster()) do
    if m.guid == nameOrGUID or m.name == short then return m end
    if first and core.firstName(m.name) == first then found, count = m, count + 1 end
  end
  if count == 1 then return found end
end

-- The roster entry of a message's sender: by the GUID the message carries, when the sender's name
-- agrees with it (first names: the sender name can have the family name, "Name Family", where the
-- roster has "Name"); else by name. nil when the sender isn't in the group.
function core.senderMember(sender)
  if type(sender) ~= "table" then return core.member(sender) end
  local first = core.firstName(sender.name)
  for _, m in ipairs(core.roster()) do
    if m.guid and m.guid == sender.guid then
      return (first and core.firstName(m.name) == first) and m or nil
    end
  end
  local m = core.member(sender.name)
  if m and m.guid and sender.guid and m.guid ~= sender.guid then return nil end
  return m
end

-- May this player start rolls? The raid leader, an assistant, or anyone when solo (to try it out).
function core.canLead(nameOrMe)
  if ns.test.active then return true end
  if not nameOrMe then
    return not IsInGroup() or UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player"))
  end
  local m = core.senderMember(nameOrMe)
  return m and (m.leader or m.assist) or false
end

-- Guild officers: rank index 0-1 (as At War in Spicy Kill Streaks).
local officers = {}
function core.refreshOfficers()
  if not IsInGuild() then officers = {} return end
  local list = {}
  local n = GetNumGuildMembers and GetNumGuildMembers() or 0
  for i = 1, n do
    local name, _, rankIndex = GetGuildRosterInfo(i)
    if name and not core.isSecret(name) and rankIndex and rankIndex <= 1 then list[core.short(name)] = true end
  end
  officers = list
end

function core.isOfficer(name)
  if ns.test.active then return ns.test.officer ~= false end
  name = core.short(name or UnitName("player"))
  return name and officers[name] or false
end

core.on("GUILD_ROSTER_UPDATE", core.refreshOfficers)

-- ---------------------------------------------------------------------------------------------
-- Addon messages: fields joined by "~". Every message starts with its type and the sender's GUID.
-- ---------------------------------------------------------------------------------------------
core.msg = {}

function core.groupChannel()
  if IsInRaid() then return "RAID" end
  if IsInGroup() then return "PARTY" end
  return nil
end

function core.send(channel, kind, ...)
  local fields = { kind, core.myGUID() or "" }
  local n = select("#", ...)
  while n > 0 and select(n, ...) == nil do n = n - 1 end -- trailing nils: no field
  for i = 1, n do fields[#fields + 1] = tostring((select(i, ...))):gsub(core.SEP, "") end
  local msg = table.concat(fields, core.SEP)
  if #msg > 250 then return false end
  if ns.test.active then
    -- a group test: the roll messages really go to the group (marked as tests), the rest stays here
    if ns.test.group and channel == "GROUP" and core.TEST_SENDS[kind] then core.sendRaw(channel, msg) end
    return ns.test.loopback(channel, msg)
  end
  return core.sendRaw(channel, msg)
end

-- What a group test sends to the group, and what it listens to from the group
core.TEST_SENDS = { ["V?"] = true, O = true, M = true, C = true, W = true, D = true, T = true, S = true }
core.TEST_HEARS = { ["V!"] = true, A = true }

function core.sendRaw(channel, msg)
  if channel == "GROUP" then channel = core.groupChannel() end
  if channel == "GUILD" and (not IsInGuild() or not core.db.profile.shareGuild) then return false end
  if not channel then return false end
  local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  local ok = pcall(send, core.PREFIX, msg, channel)
  return ok
end

function core.receive(msg, channel, sender)
  if type(msg) ~= "string" or core.isSecret(msg) or #msg > 255 then return end
  local f = core.split(msg)
  local kind, guid = f[1], f[2]
  local handler = core.msg[kind]
  if not handler then return end
  if ns.test.active and not (ns.test.group and core.TEST_HEARS[kind]) then return end
  if guid == core.myGUID() then return end -- our own, already handled locally
  if type(guid) ~= "string" or not guid:match("^Player%-%d+%-%x+$") then return end
  handler({ guid = guid, name = core.short(sender), channel = channel }, f)
end

core.on("CHAT_MSG_ADDON", function(prefix, msg, channel, sender)
  if core.isSecret(prefix) or prefix ~= core.PREFIX then return end
  core.receive(msg, channel, sender)
end)

-- ---------------------------------------------------------------------------------------------
-- Start up
-- ---------------------------------------------------------------------------------------------
core.on("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  core.db = LibStub("AceDB-3.0"):New("SpicyLootRollsDB", DEFAULTS, true)
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(core.PREFIX) end
  core.fire("loaded")
end)

core.on("PLAYER_LOGIN", function()
  if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
  core.fire("login")
  local seen = core.db.global.seenVersion
  if seen ~= core.VERSION then
    core.db.global.seenVersion = core.VERSION
    if seen and ns.patchNotes then ns.patchNotes.announce(seen) end
  end
end)

-- ---------------------------------------------------------------------------------------------
-- /slr
-- ---------------------------------------------------------------------------------------------
SLASH_SPICYLOOTROLLS1 = "/slr"
SLASH_SPICYLOOTROLLS2 = "/lootrolls"
SlashCmdList.SPICYLOOTROLLS = function(arg)
  arg = arg or ""
  local cmd, rest = arg:match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  local ui, rolls, test = ns.ui, ns.rolls, ns.testMode
  if cmd == "" then ns.window.toggle()
  elseif ui.PAGES[cmd] and cmd ~= "bis" and cmd ~= "test" then ui.open(cmd)
  elseif cmd == "bis" then
    if rest ~= "" then ns.history.addMyBis(rest) end
    ui.open("bis")
  elseif cmd == "add" then
    if not rolls.addItem(rest, "added by hand") then core.chat("Shift-click an item into the command: /slr add [item]") end
    ui.open("loot")
  elseif cmd == "options" then ui.open("settings")
  elseif cmd == "test" then
    if rest == "" then ui.open("test") else test.start(rest:lower()) end
  elseif cmd == "newraid" then rolls.newSession(true) ui.open("loot")
  elseif cmd == "minimap" then
    core.db.profile.minimap.hide = not core.db.profile.minimap.hide
    ui.updateMinimap()
  elseif cmd == "theme" then ui.setTheme(core.db.profile.theme == "spicy" and "classic" or "spicy")
  else
    core.chat("/slr - the Spicy Loot Rolls window")
    core.chat("/slr loot - tonight's loot list")
    core.chat("/slr bis [item] - your BIS list")
    core.chat("/slr add [item] - add an item to the loot list")
    core.chat("/slr raids, /slr history, /slr raiders - the records")
    core.chat("/slr test [solo|rolls|tie|bis|lock|pug|regular|derby|stop] - try it without a raid")
    core.chat("/slr newraid - start a new raid night")
    core.chat("/slr settings, /slr theme, /slr minimap, /slr news")
  end
end
