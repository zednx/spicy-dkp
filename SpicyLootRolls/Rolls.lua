-- Spicy Loot Rolls: tonight's loot list and the rolls.
--
-- The raid leader's addon is the authority (CHAT_MSG_SYSTEM rolls, its own records for modifiers).
-- Players' addons only send a choice (BIS / MS / OS / Pass) and then do a real /roll.
--
-- Addon messages (fields after the type and sender GUID, see core.send):
--   V?                      who has the addon?          V!  version
--   O  id, item, seconds    a roll opens                C   id: the roll is cancelled
--   M  id, part, parts, "guid:total:regular:badluck:tax:locked,..."   each player's modifiers
--   A  id, tier             a player's choice (to the leader)
--   W  id, item, winner, class, tier, roll, total, de, mods          an item is handed out
--   D  id, "name:class:total,..."   the Derby's runners
--   T  on|off, label        the leader started or stopped a group test
--   S  id, seq, part, parts, silent, round, tie, "name:CLASS:tier:roll:total:reg/bad/tax:codes,..."
--                           a snapshot of the roll (who picked what), so everyone can watch it
--   I  key, item, source    an item went on the loot list (to the raid's leader and assists)
--   N  start|end, zone      the leader started or ended the raid
-- O's 6th field holds flags: "T" a group test (Test.lua), "N" BIS mode off (MS / OS only). W ends with
-- an extra "T" field in a group test.
local _, ns = ...
local rolls = {}
ns.rolls = rolls
local core, rules, h = ns.core, ns.rules, ns.history

rolls.current = nil -- the roll we're running (as leader)
rolls.incoming = nil -- the roll someone opened for us (our popup)

-- ---------------------------------------------------------------------------------------------
-- Tonight
-- ---------------------------------------------------------------------------------------------
function rolls.session()
  if ns.test.active then return ns.test.session end
  return core.db.global.session
end

local function copy(t)
  local out = {}
  for k, v in pairs(t or {}) do out[k] = v end
  return out
end

-- Earlier raids (newest first): each night's list, kept when the next one starts. In test mode,
-- the test's own.
function rolls.raids()
  if ns.test.active then return ns.test.raids or {} end
  return core.db.global.raids
end

-- Keep a finished night in the raids record: where, who, and what happened to each item
local MAX_RAIDS = 100
function rolls.archive(s)
  if not s or not s.items or #s.items == 0 then return end
  local items = {}
  for _, it in ipairs(s.items) do
    items[#items + 1] = { item = it.item, status = it.status, winnerName = it.winnerName, winnerClass = it.winnerClass,
      tier = it.tier, total = it.total }
  end
  local list = rolls.raids()
  table.insert(list, 1, { date = s.date, start = s.start, last = s.last, zone = s.zone, raiders = s.raiders or {}, items = items })
  while #list > MAX_RAIDS do table.remove(list) end
end

-- What a raid record says in a line: "Molten Core · 14 raiders · 6 items"
function rolls.raidCounts(s)
  local raiders, handed = 0, 0
  for _ in pairs(s.raiders or {}) do raiders = raiders + 1 end
  for _, it in ipairs(s.items or {}) do if it.status == "done" or it.status == "de" then handed = handed + 1 end end
  return raiders, #(s.items or {}), handed
end

-- Tonight's raid: kept for 8 hours after its last loot, so a raid past midnight stays one night
function rolls.newSession(force)
  local s = rolls.session()
  if s and not force and rolls.active(s) then return s end
  rolls.archive(s)
  s = {
    date = core.today(), start = core.now(), last = core.now(), items = {}, seen = {},
    wins = {}, bisWins = {}, mods = copy(core.db.profile.mods), raiders = {},
  }
  if ns.test.active then ns.test.session = s else core.db.global.session = s end
  core.fire("changed")
  return s
end

-- Does the leader run the Murloc Derby this raid? (each player can still turn it off for themselves)
function rolls.raidDerby(s)
  s = s or rolls.session()
  local m = s and s.mods
  if m and m.derby ~= nil then return m.derby end
  return core.db.profile.mods.derby ~= false
end

-- BIS mode this raid? Off: MS / OS / Disenchant only
function rolls.raidBis(s)
  s = s or rolls.session()
  local m = s and s.mods
  if m and m.bis ~= nil then return m.bis end
  return core.db.profile.mods.bis ~= false
end

-- Is tonight's raid running? (Not ended, and loot in the last 8 hours.)
function rolls.active(s)
  s = s or rolls.session()
  return s ~= nil and not s.ended and core.now() - (s.last or s.start or 0) < 8 * 3600
end

-- Everyone in the group now goes in the raid's record and attendance
local function noteRaiders(s)
  local guids = {}
  s.raiders = s.raiders or {}
  for _, m in ipairs(core.roster()) do
    if m.guid then
      guids[#guids + 1] = m.guid
      s.raiders[m.guid] = { name = m.name, class = m.class }
    end
  end
  h.markAttendance(guids)
end

-- Start the raid (the leader or an assist): a fresh loot list, who came, and the addon check
function rolls.startRaid()
  if not core.canLead() then core.chat("Only the raid leader or an assistant can start the raid.") return end
  local s = rolls.session()
  -- (an empty night that's still open is reused, so pressing it twice doesn't make two)
  if not (s and rolls.active(s) and #s.items == 0) then s = rolls.newSession(true) end
  s.started, s.last = core.now(), core.now()
  local zone = GetRealZoneText and GetRealZoneText()
  if type(zone) == "string" and not core.isSecret(zone) and zone ~= "" then s.zone = zone end
  noteRaiders(s)
  rolls.checkAddons()
  if not ns.test.active then core.send("GROUP", "N", "start", s.zone or "") end
  local n = 0
  for _ in pairs(s.raiders) do n = n + 1 end
  core.chat("Raid started with " .. n .. (n == 1 and " player" or " players") .. ". Loot that drops goes on tonight's list.")
  core.fire("changed")
end

function rolls.endRaid()
  local s = rolls.session()
  if not s or s.ended then return end
  if rolls.current then core.chat("Finish the open roll first.") return end
  s.ended = core.now()
  if not ns.test.active then core.send("GROUP", "N", "end") end
  local _, items, handed = rolls.raidCounts(s)
  core.chat("Raid ended: " .. handed .. " of " .. items .. " items handed out. It's kept under Raids.")
  core.fire("changed")
end

-- The leader started or ended the raid: say so (and assists start their own list for it)
core.msg.N = function(sender, f)
  if ns.test.active or not core.canLead(sender) then return end
  if f[3] == "start" then
    if core.canLead() then
      local s = rolls.session()
      if not (s and rolls.active(s) and s.started and core.now() - s.started < 600) then
        s = rolls.newSession(true)
        s.started = core.now()
        noteRaiders(s)
      end
    end
    core.chat(sender.name .. " started the raid with Spicy Loot Rolls: loot rolls pop up for you here. /slr bis for your BIS list.")
  elseif f[3] == "end" then
    if core.canLead() then
      local s = rolls.session()
      if s and not s.ended then s.ended = core.now(); core.fire("changed") end
    end
    core.chat(sender.name .. " ended the raid.")
  end
end

function rolls.setMod(key, on)
  local s = rolls.newSession()
  s.mods[key] = on and true or false
  if not ns.test.active then core.db.profile.mods[key] = s.mods[key] end
  core.fire("changed")
end

-- Add an item to tonight's list. key: so the same drop isn't added twice.
function rolls.addItem(text, source, key, fromSync)
  local str = core.itemString(text) or (tonumber(text) and ("item:" .. tonumber(text)))
  if not str then return false end
  local s = rolls.newSession()
  if key then
    if s.seen[key] then return false end
    s.seen[key] = true
  end
  if not s.zone then
    local zone = GetRealZoneText and GetRealZoneText()
    if type(zone) == "string" and not core.isSecret(zone) and zone ~= "" then s.zone = zone end
  end
  table.insert(s.items, { item = str, source = source, status = "new", t = core.now() })
  s.last = core.now()
  -- the raid's leader and assists keep the same list
  if not fromSync and not ns.test.active and IsInGroup() and core.canLead() then
    core.send("GROUP", "I", key or "", str, core.safeText(source, 40) or "")
  end
  core.fire("changed")
  return true
end

-- An item someone else (the leader or an assist) put on the list. Drops seen by both of us have the
-- same key; for the rest, the same item still on the list counts as the same drop.
core.msg.I = function(sender, f)
  if ns.test.active or not core.canLead() or not core.canLead(sender) then return end
  local key, item, source = core.safeText(f[3], 80), core.safeItemString(f[4]), core.safeText(f[5], 40)
  if not item then return end
  local s = rolls.newSession()
  if not key or key == "" then
    key = nil
    for _, it in ipairs(s.items) do
      if it.item == item and (it.status == "new" or it.status == "rolling") then return end
    end
  end
  rolls.addItem(item, source or ("from " .. sender.name), key, true)
end

-- Our list's copy of an item someone else is rolling on or handed out
local function listItem(str, statuses)
  local s = rolls.session()
  if not s or ns.test.active then return nil end
  for _, it in ipairs(s.items) do if it.item == str and statuses[it.status] then return it end end
end

function rolls.removeItem(index)
  local s = rolls.session()
  if not s or not s.items[index] or s.items[index].status == "rolling" then return end
  table.remove(s.items, index)
  core.fire("changed")
end

-- An item's quality from the game, or from its link's colour code
local QUALITY_HEX = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5 }
local function linkQuality(link)
  local info = core.itemInfo(link)
  if info and info.name and not info.name:match("^item %d+$") then return info.quality end
  local q = link:match("|cnIQ(%d):") or link:match("|cff(%x%x%x%x%x%x)")
  return tonumber(q) or QUALITY_HEX[(q or ""):lower()]
end

local function isMasterLooter()
  local getMethod = (C_PartyInfo and C_PartyInfo.GetLootMethod) or GetLootMethod
  if not getMethod then return false end
  local ok, method, partyID, raidID = pcall(getMethod)
  if not ok then return false end
  if raidID and not core.isSecret(raidID) and IsInRaid() then return UnitIsUnit("raid" .. raidID, "player") end
  if partyID == 0 then return true end
  return method == "master" and UnitIsGroupLeader("player") or false
end
rolls.isMasterLooter = isMasterLooter

local function mayRecord()
  if ns.test.active then return true end
  return IsInGroup() and (core.canLead() or isMasterLooter())
end

-- A loot window: everything good enough goes on the list (once per corpse and slot)
core.on("LOOT_OPENED", function()
  if not mayRecord() then return end
  local n = GetNumLootItems()
  if core.isSecret(n) then return end
  for slot = 1, n or 0 do
    local link = GetLootSlotLink(slot)
    local quality = select(5, GetLootSlotInfo(slot))
    if link and not core.isSecret(link) and type(quality) == "number" and not core.isSecret(quality)
      and quality >= core.db.profile.minQuality then
      local source = GetLootSourceInfo and GetLootSourceInfo(slot)
      if core.isSecret(source) then source = nil end
      rolls.addItem(link, "dropped", tostring(source or "?") .. ":" .. slot .. ":" .. tostring(core.itemString(link)))
    end
  end
end)

-- "Bob receives loot: [item]." -> a pattern with captures
local function pattern(fmt)
  if type(fmt) ~= "string" then return nil end
  local p = fmt:gsub("%%%d%$", "%%")
  p = p:gsub("([%(%)%.%-%+%*%?%[%]%^%$])", "%%%1")
  p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
  return "^" .. p .. "$"
end
rolls.pattern = pattern

local lootPatterns
local function lootLine(text)
  if not lootPatterns then
    lootPatterns = {}
    for _, key in ipairs({ "LOOT_ITEM_MULTIPLE", "LOOT_ITEM", "LOOT_ITEM_PUSHED_MULTIPLE", "LOOT_ITEM_PUSHED" }) do
      local p = pattern(_G[key]); if p then lootPatterns[#lootPatterns + 1] = { p = p, other = true } end
    end
    for _, key in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF" }) do
      local p = pattern(_G[key]); if p then lootPatterns[#lootPatterns + 1] = { p = p } end
    end
  end
  for _, lp in ipairs(lootPatterns) do
    local a, b = text:match(lp.p)
    if a then
      if lp.other then return core.short(a), b end
      return core.myName(), a
    end
  end
end

-- Loot someone receives: a new item for the list, or the one we handed out arriving
function rolls.onLootLine(text)
  if type(text) ~= "string" or core.isSecret(text) or not mayRecord() then return end
  local who, link = lootLine(text)
  local str = link and core.itemString(link)
  if not str then return end
  local q = linkQuality(link)
  if not q or q < core.db.profile.minQuality then return end
  local s = rolls.newSession()
  for _, it in ipairs(s.items) do
    if it.item == str then
      if (it.status == "done" and it.winnerName == who and not it.received) then it.received = true; core.fire("changed") return end
      if it.status == "new" or it.status == "rolling" then return end -- the same drop, still on the list
    end
  end
  rolls.addItem(link, "looted by " .. tostring(who))
end
core.on("CHAT_MSG_LOOT", function(text) rolls.onLootLine(text) end)

-- ---------------------------------------------------------------------------------------------
-- Who has the addon
-- ---------------------------------------------------------------------------------------------
rolls.addonUsers = {}
core.msg["V?"] = function(sender)
  C_Timer.After(math.random(0, 20) / 10, function() core.send("GROUP", "V!", core.VERSION) end)
end
core.msg["V!"] = function(sender, f)
  rolls.addonUsers[sender.guid] = core.safeText(f[3], 12) or "?"
  core.fire("roll")
end

function rolls.checkAddons()
  rolls.addonUsers = { [core.myGUID() or ""] = core.VERSION }
  rolls.checked = GetTime()
  core.send("GROUP", "V?")
end

-- Online players who haven't answered "V?"
function rolls.missing()
  local out = {}
  for _, m in ipairs(core.roster()) do
    if m.online and m.guid and not rolls.addonUsers[m.guid] then out[#out + 1] = m end
  end
  return out
end

-- ---------------------------------------------------------------------------------------------
-- Chat: what the leader's addon posts, only when the leader clicks something
-- ---------------------------------------------------------------------------------------------
rolls.posted = {}
function rolls.post(text, warning)
  local channel = "RAID"
  if not IsInRaid() then channel = IsInGroup() and "PARTY" or nil end
  if warning and core.db.profile.raidWarnings == false then warning = nil end
  if warning and IsInRaid() and (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then channel = "RAID_WARNING" end
  table.insert(rolls.posted, { channel = channel or "SAY", text = text, warning = warning })
  if #rolls.posted > 6 then table.remove(rolls.posted, 1) end
  if ns.test.active and ns.test.group and channel then
    pcall(SendChatMessage, "[Test] " .. text, channel)
  elseif ns.test.active or not channel then
    core.chat("|cffff7f00[" .. (warning and "Raid Warning" or "Raid") .. "]|r " .. text .. (ns.test.active and " |cff888888(test: not sent)|r" or ""))
  else
    pcall(SendChatMessage, text, channel)
  end
  core.fire("roll")
end

function rolls.tellMissing()
  local names = {}
  for _, m in ipairs(rolls.missing()) do names[#names + 1] = m.name end
  if #names == 0 then return end
  rolls.post("Spicy Loot Rolls: " .. table.concat(names, ", ") .. ": no addon, so type /roll when your round starts.")
end

-- ---------------------------------------------------------------------------------------------
-- Running a roll (the leader)
-- ---------------------------------------------------------------------------------------------
local function myEntryFor(r, m)
  local s = rolls.session()
  local mods, total = rules.modifiers(m, r.info, s, h)
  local v = { regular = 0, ["bad luck"] = 0, tax = 0 }
  for _, x in ipairs(mods) do v[x.label] = x.value end
  return mods, total, v, rules.bisLocked(s, m.guid, r.slot)
end

function rolls.start(index)
  local s = rolls.session()
  local it = s and s.items[index]
  if not it then return end
  if not core.canLead() then core.chat("Only the raid leader or an assistant can start a roll.") return end
  if rolls.current then core.chat("Finish the open roll first.") return end
  local w = rolls.watching
  if w and not w.closed and not ns.test.active and GetTime() < w.ends + 120 then
    core.chat(w.leader .. " has a roll open. Wait for it to be handed out.") return
  end
  local info = core.itemInfo(it.item)
  local secs = core.db.profile.rollSeconds
  local r = {
    id = tostring(math.random(100000, 999999)), index = index, item = it.item, info = info, slot = rules.slot(info),
    opened = core.now(), ends = GetTime() + secs, secs = secs, answers = {}, rolls = {}, rounds = {},
    nobis = not rolls.raidBis(s),
  }
  rolls.current = r
  it.status = "rolling"
  s.last = core.now()
  noteRaiders(s) -- attendance: everyone in the raid when a roll opens
  rolls.checkAddons()
  local flags = (ns.test.active and "T" or "") .. (r.nobis and "N" or "")
  core.send("GROUP", "O", r.id, it.item, secs, flags ~= "" and flags or nil)
  local list = {}
  local mine
  for _, m in ipairs(core.roster()) do
    if m.guid then
      local mods, total, v, locked = myEntryFor(r, m)
      if m.guid == core.myGUID() then mine = { mods = mods, total = total, locked = locked } end
      if total ~= 0 or locked then
        list[#list + 1] = table.concat({ m.guid, total, v.regular, v["bad luck"], v.tax, locked and 1 or 0 }, ":")
      end
    end
  end
  if #list > 0 then
    -- (the same paced, split sending as history)
    local per, parts = 5, math.ceil(#list / 5)
    for part = 1, parts do
      local chunk = {}
      for i = (part - 1) * per + 1, math.min(#list, part * per) do chunk[#chunk + 1] = list[i] end
      h.later(function() core.send("GROUP", "M", r.id, part, parts, table.concat(chunk, ",")) end)
    end
  end
  rolls.onOpen({ id = r.id, item = it.item, secs = secs, leader = core.myName(), mine = true,
    mods = mine and mine.mods or {}, modTotal = mine and mine.total or 0, locked = mine and mine.locked,
    test = ns.test.active, nobis = r.nobis })
  core.fire("roll")
  core.fire("changed")
  if ns.test.active then ns.test.onOpen(r) end
  -- players without the addon: the chat rounds run by themselves once the addon check is in
  if core.db.profile.autoRounds ~= false then
    C_Timer.After(4, function()
      if rolls.current == r and not r.closed and not r.round and next(r.rounds) == nil and #rolls.missing() > 0 then
        r.auto = true
        rolls.startRound(rolls.nextRound(r), true)
      end
    end)
  end
end

-- The chat rounds in order: BIS (unless BIS mode is off), main spec, off spec
function rolls.roundOrder(r)
  if r and r.nobis then return { "MS", "OS" } end
  return { "BIS", "MS", "OS" }
end
function rolls.nextRound(r, after)
  local order, seen = rolls.roundOrder(r), after == nil
  for _, tier in ipairs(order) do
    if seen and not r.rounds[tier] then return tier end
    if tier == after then seen = true end
  end
end
function rolls.stopAuto()
  if rolls.current then rolls.current.auto = false; core.fire("roll") end
end

function rolls.answer(guid, tier)
  local r = rolls.current
  if not r or r.closed or not guid then return end
  if r.answers[guid] and not r.answers[guid].chat then return end -- the first answer stands
  r.answers[guid] = { tier = tier, t = core.now() }
  rolls.share()
  core.fire("roll")
end

core.msg.A = function(sender, f)
  local r = rolls.current
  if not r or f[3] ~= r.id then return end
  local tier = f[4]
  if not (rules.TIER_RANK[tier] or tier == "PASS") then return end
  if tier == "BIS" and r.nobis then tier = "MS" end
  local m = core.senderMember(sender)
  if not m then return end
  rolls.answer(sender.guid, tier)
end

-- A chat round, for players without the addon: their /roll counts for this tier
-- auto: started by the automatic rounds (a round the leader starts by hand stops them)
function rolls.startRound(tier, auto)
  local r = rolls.current
  if not r or not rules.TIER_RANK[tier] then return end
  if not auto then r.auto = false end
  if r.round then r.rounds[r.round] = "done" end
  r.round, r.rounds[tier] = tier, "open"
  local secs = core.db.profile.roundSeconds
  r.roundEnds = GetTime() + secs
  rolls.post(string.format("Roll for %s for %s: /roll now (%d sec).", tier, r.info.link, secs), true)
  core.sound("round")
  C_Timer.After(secs, function()
    if rolls.current == r and r.round == tier then rolls.endRound() end
  end)
  if ns.test.active then ns.test.onRound(r, tier) end
  rolls.share()
  core.fire("roll")
end

-- End the open round; with the automatic rounds on, the next one starts
function rolls.endRound()
  local r = rolls.current
  if not r or not r.round then return end
  local tier = r.round
  r.rounds[tier], r.round = "done", nil
  if r.auto and not r.closed then
    local nxt = rolls.nextRound(r, tier)
    if nxt then rolls.startRound(nxt, true) return end
    r.auto = false
  end
  rolls.share()
  core.fire("roll")
end

-- A 100 or a 1 while a roll is open: a sound, a splash and a chat line for everyone with the addon
-- (each player's chat shows the same /roll, so nothing is sent). Once per player per roll.
local fanfared = {}
function rolls.fanfare(who, n)
  local open = (rolls.current and not rolls.current.closed and rolls.current)
    or rolls.incoming or (rolls.watching and not rolls.watching.closed and rolls.watching)
  if not open or not who then return end
  local key = tostring(open.id) .. ":" .. core.firstName(who)
  if fanfared[key] then return end
  fanfared[key] = true
  core.sound(n == 100 and "hundred" or "one")
  if core.db.profile.fanfare == false then return end
  local link = open.info and open.info.link or (open.item and select(2, GetItemInfo(open.item))) or "the item"
  local line = n == 100 and (who .. " rolled a 100 on " .. link .. "!") or (who .. " rolled a 1 on " .. link .. ". It is what it is.")
  core.chat(line)
  if ns.ui and ns.ui.splash then
    ns.ui.splash(n == 100 and "NAT 100!" or "OOF. A 1.", who .. (n == 100 and " rolled a 100" or " rolled a 1"), n == 100)
  end
end

-- Rolls from chat: "Bob rolls 57 (1-100)". Only the first 1-100 roll after the roll opened counts.
local rollPattern
function rolls.onSystem(text)
  if type(text) ~= "string" or core.isSecret(text) then return end
  rollPattern = rollPattern or pattern(RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)")
  local who, n, lo, hi = text:match(rollPattern)
  if not who then return end
  n, lo, hi = tonumber(n), tonumber(lo), tonumber(hi)
  who = core.short(who)
  if lo == 1 and hi == 100 and (n == 100 or n == 1) then rolls.fanfare(who, n) end
  -- our own roll, for our popup
  local inc = rolls.incoming
  if inc and inc.answer and not inc.myRoll and core.firstName(who) == core.firstName(core.myName()) and lo == 1 and hi == 100 then
    inc.myRoll = n
    core.sound("counted")
    core.fire("popup")
  end
  local r = rolls.current
  if not r or r.closed or lo ~= 1 or hi ~= 100 then return end
  local m = core.member(who)
  if not m or not m.guid or r.rolls[m.guid] then return end
  local answered = r.answers[m.guid]
  if not answered and r.round then r.answers[m.guid] = { tier = r.round, chat = true, t = core.now() } end
  r.rolls[m.guid] = { roll = n, chat = not answered }
  rolls.share()
  core.fire("roll")
end
core.on("CHAT_MSG_SYSTEM", function(text) rolls.onSystem(text) end)

-- The results: ranked contenders, who passed, who's still rolling and who hasn't answered
function rolls.results(r)
  r = r or rolls.current
  if not r then return nil end
  local s = rolls.session()
  local res = { entries = {}, passed = {}, waiting = {}, silent = {} }
  for _, m in ipairs(core.roster()) do
    local g = m.guid
    local a, rr = g and r.answers[g], g and r.rolls[g]
    if a and a.tier == "PASS" then res.passed[#res.passed + 1] = m.name
    elseif rr then
      local tier = a and a.tier or "?"
      local mods, modTotal = rules.modifiers(m, r.info, s, h)
      local e = { guid = g, name = m.name, class = m.class, tier = tier, roll = rr.roll, mods = mods,
        total = rr.roll + modTotal, flags = {}, notes = {}, chat = rr.chat, armor = rules.armorLabel(m.class) }
      local cross = rules.crossArmor(r.info, m.class)
      if cross then table.insert(e.flags, "Can wear " .. cross) end
      if tier == "BIS" and r.slot then
        if rules.bisLocked(s, g, r.slot) then
          table.insert(e.flags, "BIS " .. r.slot .. " already won tonight")
        else
          local t = h.earlierBis(g, r.slot, s.start)
          if t then table.insert(e.flags, "Won a BIS " .. r.slot .. " on " .. date("%d %b", t)) end
        end
      end
      if m.guild and h.isRegular(g) then e.regular = true; table.insert(e.notes, "Regular") end
      if not r.nobis and h.hasBis(g, r.info.id) then table.insert(e.notes, "On BIS list") end
      if rr.chat then table.insert(e.notes, "/roll in chat") end
      if not m.guild then table.insert(e.notes, "Pug") end
      res.entries[#res.entries + 1] = e
    elseif a then res.waiting[#res.waiting + 1] = m.name
    elseif m.online then res.silent[#res.silent + 1] = m.name
    end
  end
  local _, tie = rules.rank(res.entries)
  res.tie, res.suggested = tie, res.entries[1]
  return res
end

-- Hand the item over in the loot window, when we're the master looter and it's open
local function giveLoot(str, name)
  if ns.test.active or not GiveMasterLoot or not GetMasterLootCandidate then return false end
  local n = GetNumLootItems and GetNumLootItems() or 0
  if core.isSecret(n) then return false end
  for slot = 1, n do
    local link = GetLootSlotLink(slot)
    if link and not core.isSecret(link) and core.itemString(link) == str then
      for i = 1, 40 do
        local ok, cand = pcall(GetMasterLootCandidate, slot, i)
        if ok and cand and not core.isSecret(cand) and core.short(cand) == name then
          return pcall(GiveMasterLoot, slot, i)
        end
      end
    end
  end
  return false
end

-- Award the open roll's item. guid: the winner (nil with de = true: disenchant).
function rolls.award(guid, de)
  local r = rolls.current
  if not r then return end
  local s = rolls.session()
  local it = s.items[r.index]
  local res = rolls.results(r)
  local winner
  for _, e in ipairs(res.entries) do if e.guid == guid then winner = e end end
  if guid and not winner then
    local m = core.member(guid)
    if m then winner = { guid = m.guid, name = m.name, class = m.class, tier = "MS", roll = 0, total = 0, mods = {} } end
  end
  if not de and not winner then return end
  r.closed = true
  rolls.current = nil
  if de then
    it.status = "de"
  else
    it.status, it.winner, it.winnerName, it.winnerClass = "done", winner.guid, winner.name, winner.class
    it.tier, it.total = winner.tier, winner.total
    s.wins[winner.guid] = (s.wins[winner.guid] or 0) + 1
    if winner.tier == "BIS" and r.slot then
      s.bisWins[winner.guid] = s.bisWins[winner.guid] or {}
      s.bisWins[winner.guid][r.slot] = (s.bisWins[winner.guid][r.slot] or 0) + 1
    end
  end
  local losers = {}
  for _, e in ipairs(res.entries) do if not winner or e.guid ~= winner.guid then losers[#losers + 1] = e.guid end end
  local overrule = winner and res.suggested and winner.guid ~= res.suggested.guid and core.myName() or nil
  h.record({
    item = it.item, itemID = r.info.id, slot = r.slot, winner = winner and winner.guid,
    winnerName = winner and winner.name, winnerClass = winner and winner.class, tier = winner and winner.tier,
    roll = winner and winner.roll, total = winner and winner.total, de = de or nil, overrule = overrule, losers = losers,
  })
  local modText = winner and rules.modText(winner.mods) or ""
  if not de then
    if giveLoot(it.item, winner.name) then core.chat("Gave " .. r.info.link .. " to " .. winner.name .. ".") end
  end
  rolls.sendAward(r.id, it.item, winner and winner.name, winner and winner.class, winner and winner.tier,
    winner and winner.roll, winner and winner.total, de, modText)
  -- the Derby's runners: the winner first, then the next best (up to 4)
  local runners = {}
  if winner and rolls.raidDerby(s) then
    runners[1] = { name = winner.name, class = winner.class, total = winner.total }
    for _, e in ipairs(res.entries) do
      if #runners >= 4 then break end
      if e.guid ~= winner.guid then runners[#runners + 1] = { name = e.name, class = e.class, total = e.total } end
    end
    rolls.sendRunners(r.id, runners)
  end
  rolls.onAward({ id = r.id, info = r.info, winner = winner and winner.name, class = winner and winner.class,
    tier = winner and winner.tier, roll = winner and winner.roll, total = winner and winner.total, de = de,
    mods = modText, runners = runners })
  core.fire("roll")
  core.fire("changed")
end

-- The award and the Derby's runners, to the group (W, then D)
function rolls.sendAward(id, item, name, class, tier, roll, total, de, modText)
  local test = ns.test.active and "T" or nil
  core.send("GROUP", "W", id, item, name or "", class or "", tier or "", roll or 0, total or 0, de and 1 or 0, modText or "", test)
end
function rolls.sendRunners(id, runners)
  local packed = {}
  for _, x in ipairs(runners) do packed[#packed + 1] = table.concat({ x.name, x.class or "", x.total or 0 }, ":") end
  core.send("GROUP", "D", id, table.concat(packed, ","))
end

function rolls.cancel()
  local r = rolls.current
  if not r then return end
  local s = rolls.session()
  if s.items[r.index] then s.items[r.index].status = "new" end
  rolls.current = nil
  core.send("GROUP", "C", r.id)
  if rolls.incoming and rolls.incoming.id == r.id then rolls.incoming = nil; core.fire("popup") end
  core.fire("roll")
  core.fire("changed")
end

function rolls.reroll()
  local r = rolls.current
  if not r then return end
  local index = r.index
  rolls.cancel()
  rolls.start(index)
end

-- ---------------------------------------------------------------------------------------------
-- Being rolled for (every player, the leader too)
-- ---------------------------------------------------------------------------------------------
function rolls.onOpen(d)
  d.info = core.itemInfo(d.item)
  d.ends = GetTime() + d.secs
  d.mods = d.mods or {}
  d.modTotal = d.modTotal or 0
  rolls.incoming = d
  core.sound("open")
  core.fire("popup")
end

core.msg.O = function(sender, f)
  if not core.canLead(sender) then return end
  local id, item, secs = core.safeText(f[3], 10), core.safeItemString(f[4]), core.safeNumber(f[5], 5, 180)
  if not (id and item and secs) then return end
  local flags = tostring(f[6] or "")
  local test, nobis = flags:find("T") ~= nil, flags:find("N") ~= nil
  rolls.onOpen({ id = id, item = item, secs = secs, leader = sender.name, test = test, nobis = nobis })
  rolls.watch(id, item, secs, sender.name, test, nobis)
  if not test then
    local it = listItem(item, { new = true })
    if it then it.status = "rolling"; it.byOther = sender.name; core.fire("changed") end
  end
end

-- A leader's group test starting or stopping: say so, and close its popup when it stops
rolls.testBy = nil
core.msg.T = function(sender, f)
  if not core.canLead(sender) then return end
  if f[3] == "on" then
    rolls.testBy = sender.name
    local label = core.safeText(f[4], 120)
    core.chat(sender.name .. " started a Spicy Loot Rolls test with the group" .. (label and (": " .. label) or ".")
      .. " The rolls you get are pretend: answer them as you like. Nothing is saved.")
  elseif f[3] == "off" then
    if rolls.testBy then core.chat(sender.name .. "'s test is over.") end
    rolls.testBy = nil
    local inc = rolls.incoming
    if inc and inc.test and inc.leader == sender.name then rolls.incoming = nil; core.fire("popup") end
    local w = rolls.watching
    if w and w.test and w.leader == sender.name then rolls.watching = nil; core.fire("roll") end
  end
end

core.msg.M = function(sender, f)
  local inc = rolls.incoming
  if not inc or inc.id ~= f[3] or inc.leader ~= sender.name then return end
  local me = core.myGUID()
  for entry in tostring(f[6] or ""):gmatch("[^,]+") do
    local g, total, reg, bad, tax, locked = entry:match("^(Player%-%d+%-%x+):(%-?%d+):(%-?%d+):(%-?%d+):(%-?%d+):([01])$")
    if g == me then
      inc.modTotal = core.safeNumber(total, -999, 999) or 0
      inc.mods = {}
      for _, x in ipairs({ { reg, "regular" }, { bad, "bad luck" }, { tax, "tax" } }) do
        local v = core.safeNumber(x[1], -999, 999)
        if v and v ~= 0 then inc.mods[#inc.mods + 1] = { value = v, label = x[2] } end
      end
      inc.locked = locked == "1"
      core.fire("popup")
    end
  end
end

core.msg.C = function(sender, f)
  local inc = rolls.incoming
  if inc and inc.id == f[3] and inc.leader == sender.name then rolls.incoming = nil; core.fire("popup") end
  local w = rolls.watching
  if w and w.id == f[3] and w.leader == sender.name then
    if not w.test then
      local it = listItem(w.item, { rolling = true })
      if it then it.status, it.byOther = "new", nil; core.fire("changed") end
    end
    rolls.watching = nil
    core.fire("roll")
  end
end

-- Our choice in the popup
function rolls.choose(tier)
  local inc = rolls.incoming
  if not inc or inc.answer then return end
  if tier == "BIS" and (inc.locked or inc.nobis) then return end
  inc.answer = tier
  if inc.mine then rolls.answer(core.myGUID(), tier) else core.send("GROUP", "A", inc.id, tier) end
  if tier ~= "PASS" then
    if ns.test.active and IsInGroup() and not ns.test.group then ns.test.myRoll()
    else
      local roll = RandomRoll or (C_RandomRoll and C_RandomRoll.Roll)
      if roll then pcall(roll, 1, 100) end
    end
  end
  core.fire("popup")
end

local derbyRunners = {}
core.msg.D = function(sender, f)
  if not core.canLead(sender) then return end
  local list = {}
  for entry in tostring(f[4] or ""):gmatch("[^,]+") do
    local name, class, total = entry:match("^([^:]+):([%u]*):(%-?%d+)$")
    name = core.safeText(name, 30)
    if name and #list < 4 then list[#list + 1] = { name = name, class = class ~= "" and class or nil, total = tonumber(total) } end
  end
  derbyRunners[f[3] or ""] = list
end

core.msg.W = function(sender, f)
  if not core.canLead(sender) then return end
  local item = core.safeItemString(f[4])
  if not item then return end
  local id = f[3]
  if rolls.incoming and rolls.incoming.id == id then rolls.incoming = nil; core.fire("popup") end
  local w = rolls.watching
  local winner, de = core.safeText(f[5], 40), f[10] == "1"
  if w and w.id == id then
    w.closed, w.winner, w.de = true, winner, de
    core.fire("roll")
  end
  if f[12] ~= "T" then
    local it = listItem(item, { rolling = true, new = true })
    if it then
      it.status, it.byOther = de and "de" or "done", nil
      if not de then
        it.winnerName, it.winnerClass = winner, core.safeText(f[6], 20)
        it.tier, it.total = rules.TIER_RANK[f[7]] and f[7] or nil, core.safeNumber(f[9], -999, 999)
      end
      core.fire("changed")
    end
  end
  -- wait a moment for the runners (D comes right after W)
  C_Timer.After(0.6, function()
    rolls.onAward({
      id = id, info = core.itemInfo(item), winner = core.safeText(f[5], 40), class = core.safeText(f[6], 20),
      tier = rules.TIER_RANK[f[7]] and f[7] or nil, roll = core.safeNumber(f[8], 0, 100),
      total = core.safeNumber(f[9], -999, 999), de = f[10] == "1", mods = core.safeText(f[11], 80),
      runners = derbyRunners[id] or {}, test = f[12] == "T",
    })
    derbyRunners[id] = nil
  end)
end

-- An item was handed out: close our popup, the Derby (or a chat line), and a sound. The Derby plays
-- when the leader ran it for the raid (sent runners) and we haven't turned it off for ourselves.
function rolls.onAward(d)
  if rolls.incoming and rolls.incoming.id == d.id then rolls.incoming = nil; core.fire("popup") end
  if d.test == nil then d.test = ns.test.active end
  local tag = d.test and " |cff888888(test)|r" or ""
  if d.de then core.chat((d.info and d.info.link or "The item") .. " will be disenchanted." .. tag) return end
  if not d.winner then return end
  if d.winner and core.firstName(d.winner) == core.firstName(core.myName()) then core.sound("won") end
  if core.db.profile.derby and ns.derby and #(d.runners or {}) > 0 then
    ns.derby.play(d)
  else
    core.sound("award")
    core.chat(string.format("%s wins %s (%s %s%s).", d.winner, d.info and d.info.link or "the item",
      d.tier or "", tostring(d.total or ""), (d.mods and d.mods ~= "") and (", " .. d.mods) or "") .. tag)
  end
end

-- ---------------------------------------------------------------------------------------------
-- Watching a roll: the leader's addon sends a snapshot of who picked what (S) every so often, so
-- assists see the whole results and everyone else a simple list of picks.
-- ---------------------------------------------------------------------------------------------
rolls.watching = nil -- { id, item, info, slot, leader, secs, ends, test, nobis, res, closed, winner, de }

function rolls.watch(id, item, secs, leader, test, nobis)
  local info = core.itemInfo(item)
  rolls.watching = { id = id, item = item, info = info, slot = rules.slot(info), leader = leader, secs = secs,
    ends = GetTime() + secs, test = test, nobis = nobis, parts = {},
    res = { entries = {}, passed = {}, waiting = {}, silent = {}, silentCount = 0 } }
  core.fire("roll")
  -- assists see the whole roll, as the leader does
  if core.canLead() and not ns.test.active and core.db.profile.assistView ~= false and ns.ui then ns.ui.open("results") end
end

-- The roll on screen: ours (we're running it) or the one we're watching
function rolls.view()
  local r = rolls.current
  if r then return r, rolls.results(r), "lead" end
  local w = rolls.watching
  if w then return w, w.res, "watch" end
end

-- Codes in a snapshot entry: r regular, c /roll in chat, p pug, l on their BIS list, a can wear a
-- heavier armor type, k BIS on that slot already won tonight, e a BIS on that slot in the last 3 months
local pending = false
local seq = 0
local function packEntry(e)
  local v = { regular = 0, ["bad luck"] = 0, tax = 0 }
  for _, x in ipairs(e.mods or {}) do v[x.label] = x.value end
  local codes = (e.regular and "r" or "") .. (e.chat and "c" or "")
  for _, n in ipairs(e.notes or {}) do
    if n == "Pug" then codes = codes .. "p" elseif n == "On BIS list" then codes = codes .. "l" end
  end
  for _, fl in ipairs(e.flags or {}) do
    if fl:match("^Can wear") then codes = codes .. "a"
    elseif fl:match("tonight") then codes = codes .. "k"
    elseif fl:match("^Won a BIS") then codes = codes .. "e" end
  end
  return table.concat({ e.name, e.class or "", e.tier or "?", e.roll or "", e.total or "",
    v.regular .. "/" .. v["bad luck"] .. "/" .. v.tax, codes }, ":")
end

function rolls.sendSnapshot()
  pending = false
  local r = rolls.current
  if not r or r.closed or not IsInGroup() then return end
  local res = rolls.results(r)
  local list = {}
  for _, e in ipairs(res.entries) do list[#list + 1] = packEntry(e) end
  for _, name in ipairs(res.waiting) do
    local m = core.member(name)
    list[#list + 1] = packEntry({ name = name, class = m and m.class, tier = (m and r.answers[m.guid] or {}).tier })
  end
  for _, name in ipairs(res.passed) do
    local m = core.member(name)
    list[#list + 1] = packEntry({ name = name, class = m and m.class, tier = "PASS" })
  end
  seq = seq + 1
  local per = 5
  local parts = math.max(1, math.ceil(#list / per))
  for part = 1, parts do
    local chunk = {}
    for i = (part - 1) * per + 1, math.min(#list, part * per) do chunk[#chunk + 1] = list[i] end
    local mySeq = seq
    h.later(function()
      core.send("GROUP", "S", r.id, mySeq, part, parts, #res.silent, r.round or "", res.tie and 1 or 0, table.concat(chunk, ","))
    end)
  end
end

-- Something changed in our roll: a snapshot goes out shortly (at most one every 2 seconds)
function rolls.share()
  if pending or not IsInGroup() then return end
  pending = true
  C_Timer.After(2, rolls.sendSnapshot)
end

core.msg.S = function(sender, f)
  local w = rolls.watching
  if not w or w.id ~= f[3] or w.leader ~= sender.name then return end
  local sq, part, parts = core.safeNumber(f[4], 1, 1e9), core.safeNumber(f[5], 1, 20), core.safeNumber(f[6], 1, 20)
  if not (sq and part and parts) or part > parts then return end
  if w.seq and sq < w.seq then return end
  if w.seq ~= sq then w.seq, w.parts = sq, {} end
  local entries = {}
  for entry in tostring(f[10] or ""):gmatch("[^,]+") do
    local name, class, tier, roll, total, reg, bad, tax, codes =
      entry:match("^([^:]+):(%u*):([%u%?]+):(%d*):(%-?%d*):(%-?%d+)/(%-?%d+)/(%-?%d+):(%l*)$")
    name = core.safeText(name, 30)
    if name and #entries < 8 then
      entries[#entries + 1] = { name = name, class = class ~= "" and class or nil, tier = tier,
        roll = tonumber(roll), total = tonumber(total), reg = tonumber(reg), bad = tonumber(bad), tax = tonumber(tax), codes = codes }
    end
  end
  w.parts[part] = entries
  w.silentCount = core.safeNumber(f[7], 0, 40) or 0
  w.round = rules.TIER_RANK[f[8]] and f[8] or nil
  w.tie = f[9] == "1"
  for i = 1, parts do if not w.parts[i] then return end end -- wait for the rest
  -- every part is in: the new picture
  local res = { entries = {}, passed = {}, waiting = {}, silent = {}, silentCount = w.silentCount, tie = w.tie }
  for i = 1, parts do
    for _, x in ipairs(w.parts[i]) do
      if x.tier == "PASS" then res.passed[#res.passed + 1] = x.name
      elseif not x.roll then res.waiting[#res.waiting + 1] = x.name
      else
        local e = { name = x.name, class = x.class, tier = x.tier, roll = x.roll, total = x.total or x.roll, mods = {},
          flags = {}, notes = {}, armor = rules.armorLabel(x.class), chat = x.codes:find("c") ~= nil, regular = x.codes:find("r") ~= nil }
        for _, m in ipairs({ { x.reg, "regular" }, { x.bad, "bad luck" }, { x.tax, "tax" } }) do
          if m[1] and m[1] ~= 0 then e.mods[#e.mods + 1] = { value = m[1], label = m[2] } end
        end
        local slot = w.slot or "slot"
        for c in x.codes:gmatch("%l") do
          if c == "a" then e.flags[#e.flags + 1] = "Can wear " .. (rules.crossArmor(w.info, x.class) or "heavier armor")
          elseif c == "k" then e.flags[#e.flags + 1] = "BIS " .. slot .. " already won tonight"
          elseif c == "e" then e.flags[#e.flags + 1] = "Won a BIS " .. slot .. " lately"
          elseif c == "r" then e.notes[#e.notes + 1] = "Regular"
          elseif c == "l" then e.notes[#e.notes + 1] = "On BIS list"
          elseif c == "c" then e.notes[#e.notes + 1] = "/roll in chat"
          elseif c == "p" then e.notes[#e.notes + 1] = "Pug" end
        end
        res.entries[#res.entries + 1] = e
      end
    end
  end
  -- who's still rolling: their pick, for the simple list
  res.waitingTiers = {}
  for i = 1, parts do for _, x in ipairs(w.parts[i]) do if x.tier ~= "PASS" and not x.roll then res.waitingTiers[x.name] = x.tier end end end
  res.suggested = res.entries[1]
  w.res = res
  core.fire("roll")
end
