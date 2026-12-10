-- Spicy Loot Rolls Probe: a throwaway test addon. It logs which addon-message
-- channels and loot APIs work on WoW Forever, so Spicy Loot Rolls can be designed
-- around what is really there. Everything goes to SpicyLootRollsProbeDB.log
-- (WTF/Account/<account>/SavedVariables/SpicyLootRollsProbe.lua after /reload or logout).
--
-- It never hands out loot, never rolls and never sends chat: only addon messages
-- with this test prefix, and only when you type /slrtest or enter combat.

local PREFIX = "SLRProbe"
local MAX_LOG = 800
local f = CreateFrame("Frame")
local P = {}

local function secret(v)
  return issecretvalue ~= nil and issecretvalue(v) or false
end

-- Never compare or concatenate a value that may be secret: show it as a tag.
local function show(v)
  if secret(v) then return "<SECRET>" end
  if v == nil then return "nil" end
  return tostring(v)
end

local function context()
  local inInst, instType = IsInInstance()
  local raid = IsInRaid and IsInRaid() or false
  local grp = IsInGroup and IsInGroup() or false
  local combat = InCombatLockdown and InCombatLockdown() or false
  return string.format("[%s inst=%s/%s raid=%s group=%s combat=%s]",
    date("%H:%M:%S"), show(inInst), show(instType), show(raid), show(grp), show(combat))
end

function P.log(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = show((select(i, ...))) end
  local line = context() .. " " .. table.concat(parts, " ")
  local db = SpicyLootRollsProbeDB
  if db then
    db.log[#db.log + 1] = line
    while #db.log > MAX_LOG do table.remove(db.log, 1) end
  end
  if P.verbose then print("|cffe85429SLRProbe|r " .. line) end
end

-- Call fn, log its results or its error, never break the addon.
function P.try(label, fn, ...)
  if type(fn) ~= "function" then P.log(label, "MISSING") return end
  local res = { n = 0 }
  local function keep(...) res.n = select("#", ...) for i = 1, res.n do res[i] = (select(i, ...)) end end
  keep(pcall(fn, ...))
  if not res[1] then P.log(label, "ERROR", res[2]) return end
  P.log(label, "->", unpack(res, 2, math.max(res.n, 2)))
  return unpack(res, 2, math.max(res.n, 2))
end

-- Addon messages -----------------------------------------------------------

function P.send(why)
  local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
  local guid = UnitGUID("player")
  local channels = {}
  if IsInGuild() then channels[#channels + 1] = "GUILD" end
  if IsInRaid() then channels[#channels + 1] = "RAID"
  elseif IsInGroup(LE_PARTY_CATEGORY_HOME) then channels[#channels + 1] = "PARTY" end
  if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
    channels[#channels + 1] = "INSTANCE_CHAT"
  end
  for _, ch in ipairs(channels) do
    P.try("send " .. ch .. " (" .. why .. ")", send, PREFIX, "ping:" .. why .. ":" .. show(guid), ch)
  end
  local me = GetUnitName and GetUnitName("player", true) or UnitName("player")
  P.try("send WHISPER self (" .. why .. ")", send, PREFIX, "ping:" .. why, "WHISPER", me)
  if #channels == 0 then P.log("no group or guild channel to test") end
end

-- Loot ---------------------------------------------------------------------

function P.lootMethod()
  if C_PartyInfo and C_PartyInfo.GetLootMethod then P.try("C_PartyInfo.GetLootMethod", C_PartyInfo.GetLootMethod) end
  if GetLootMethod then P.try("GetLootMethod", GetLootMethod) end
  if not (C_PartyInfo and C_PartyInfo.GetLootMethod) and not GetLootMethod then P.log("no loot method API") end
  P.log("SetLootMethod", type(SetLootMethod), "C_PartyInfo.SetLootMethod", type(C_PartyInfo and C_PartyInfo.SetLootMethod))
  P.log("GiveMasterLoot", type(GiveMasterLoot), "GetMasterLootCandidate", type(GetMasterLootCandidate))
  P.log("C_LootHistory", type(C_LootHistory), "RandomRoll", type(RandomRoll), "C_Loot", type(C_Loot))
end

function P.lootWindow()
  local n = P.try("GetNumLootItems", GetNumLootItems)
  if type(n) ~= "number" or secret(n) then return end
  for slot = 1, n do
    P.try("GetLootSlotInfo " .. slot, GetLootSlotInfo, slot)
    local link = P.try("GetLootSlotLink " .. slot, GetLootSlotLink, slot)
    if type(link) == "string" and not secret(link) then
      local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
      P.try("GetItemInfo " .. slot, getInfo, link)
    end
    if GetMasterLootCandidate then
      local names = {}
      for i = 1, 40 do
        local ok, name = pcall(GetMasterLootCandidate, slot, i)
        if ok and name then names[#names + 1] = show(name) end
      end
      P.log("master candidates slot " .. slot .. ":", #names, table.concat(names, ","))
    end
  end
end

-- Events -------------------------------------------------------------------

local EVENTS = {
  "PLAYER_LOGIN", "CHAT_MSG_ADDON", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD",
  "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED",
  "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED", "LOOT_SLOT_CLEARED",
  "OPEN_MASTER_LOOT_LIST", "UPDATE_MASTER_LOOT_LIST",
  "START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "LOOT_ROLLS_COMPLETE",
  "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "ENCOUNTER_LOOT_RECEIVED",
  "LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER",
  "CHAT_MSG_LOOT", "CHAT_MSG_SYSTEM",
  "TRADE_SHOW", "TRADE_ACCEPT_UPDATE", "TRADE_CLOSED",
}
for _, ev in ipairs(EVENTS) do
  -- Unknown events error on the retail client: note them instead.
  if not pcall(f.RegisterEvent, f, ev) then P.missingEvents = (P.missingEvents or "") .. ev .. " " end
end

local lastCombatPing = 0

f:SetScript("OnEvent", function(_, ev, ...)
  if ev == "PLAYER_LOGIN" then
    SpicyLootRollsProbeDB = SpicyLootRollsProbeDB or {}
    SpicyLootRollsProbeDB.log = SpicyLootRollsProbeDB.log or {}
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
      P.try("RegisterAddonMessagePrefix", C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    end
    P.log("=== login, client", (GetBuildInfo()), "issecretvalue", type(issecretvalue))
    if P.missingEvents then P.log("unknown events:", P.missingEvents) end
    print("|cffe85429Spicy Loot Rolls Probe|r loaded. /slrtest for help.")
    return
  end
  if ev == "CHAT_MSG_ADDON" then
    local prefix, msg, channel, sender = ...
    if secret(prefix) then P.log("CHAT_MSG_ADDON with a secret prefix") return end
    if prefix ~= PREFIX then return end
    P.log("RECEIVED", channel, sender, msg)
    return
  end
  if ev == "PLAYER_REGEN_DISABLED" then
    -- One ping per combat (at most every 20 s), a second in so we are truly in combat.
    if GetTime() - lastCombatPing > 20 then
      lastCombatPing = GetTime()
      C_Timer.After(1, function() P.send("combat") end)
    end
    return
  end
  if ev == "ENCOUNTER_START" then
    P.log("ENCOUNTER_START", ...)
    C_Timer.After(2, function() P.send("encounter") end)
    return
  end
  if ev == "PLAYER_ENTERING_WORLD" then
    P.try("GetInstanceInfo", GetInstanceInfo)
    return
  end
  if ev == "CHAT_MSG_SYSTEM" then
    -- Only /roll results interest us (the roll popup will read them).
    local text = ...
    if secret(text) then P.log("CHAT_MSG_SYSTEM <SECRET>") return end
    if RANDOM_ROLL_RESULT then
      -- "%s rolls %d (%d-%d)": escape the magic characters, then capture.
      local p = RANDOM_ROLL_RESULT:gsub("%%%d%$", "%%")
      p = p:gsub("([%(%)%.%-%+%*%?%[%]%^%$])", "%%%1")
      p = p:gsub("%%s", "(.+)")
      p = p:gsub("%%d", "(%%d+)")
      local who, roll, lo, hi = string.match(text, "^" .. p .. "$")
      if who then P.log("ROLL", who, roll, lo, hi) end
    end
    return
  end
  P.log(ev, ...)
  if ev == "LOOT_OPENED" or ev == "OPEN_MASTER_LOOT_LIST" then P.lootWindow() end
  if ev == "PARTY_LOOT_METHOD_CHANGED" then P.lootMethod() end
end)

-- Slash command ------------------------------------------------------------

SLASH_SPICYLOOTROLLSPROBE1 = "/slrtest"
SlashCmdList.SPICYLOOTROLLSPROBE = function(arg)
  arg = (arg or ""):lower()
  if arg == "msg" then P.send("manual") print("Sent. Answers arrive in a second: /slrtest last")
  elseif arg == "loot" then P.lootMethod() P.lootWindow() print("Logged loot info: /slrtest last")
  elseif arg == "all" then P.log("--- all") P.lootMethod() P.send("manual") print("Logged: /slrtest last")
  elseif arg == "last" then
    local log = SpicyLootRollsProbeDB.log
    for i = math.max(1, #log - 14), #log do print(log[i]) end
  elseif arg == "verbose" then P.verbose = not P.verbose print("Verbose:", P.verbose)
  elseif arg == "clear" then SpicyLootRollsProbeDB.log = {} print("Log cleared.")
  else
    print("|cffe85429Spicy Loot Rolls Probe|r", #SpicyLootRollsProbeDB.log, "lines logged.")
    print("/slrtest all - log loot APIs and send test messages")
    print("/slrtest msg - send test messages only")
    print("/slrtest loot - log the open loot window")
    print("/slrtest last - show the last 15 lines")
    print("/slrtest verbose - print every line as it's logged")
    print("/slrtest clear - empty the log")
  end
end
