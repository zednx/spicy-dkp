-- Spicy Loot Rolls: loot history, attendance and BIS lists, and sharing them.
--
-- Trust ("it is what it is", see CLAUDE.md): history and attendance are taken only from guild officers
-- and from the leader of the raid we're in, so someone who edits their own saved data changes only
-- what they see. A BIS list is a player's own claim, so anyone may send theirs.
local _, ns = ...
local h = {}
ns.history = h
local core, rules = ns.core, ns.rules

local function store()
  if ns.test.active then return ns.test.store end
  return core.db.global
end

-- ---------------------------------------------------------------------------------------------
-- Paced sending: a few messages a second, so the game doesn't throttle us
-- ---------------------------------------------------------------------------------------------
local queue, pumping = {}, false
local function pump()
  local job = table.remove(queue, 1)
  if not job then pumping = false return end
  job()
  C_Timer.After(0.3, pump)
end
function h.later(fn)
  queue[#queue + 1] = fn
  if not pumping then pumping = true; C_Timer.After(0.1, pump) end
end

-- Send a list in parts: kind, head fields..., part, parts, "a,b,c"
local function sendList(channel, kind, head, list, per)
  per = per or 9
  local parts = math.max(1, math.ceil(#list / per))
  for part = 1, parts do
    local chunk = {}
    for i = (part - 1) * per + 1, math.min(#list, part * per) do chunk[#chunk + 1] = list[i] end
    local fields = {}
    for _, v in ipairs(head) do fields[#fields + 1] = v end
    fields[#fields + 1] = part
    fields[#fields + 1] = parts
    fields[#fields + 1] = table.concat(chunk, ",")
    h.later(function() core.send(channel, kind, unpack(fields)) end)
  end
end

-- Is this sender trusted for history and attendance?
function h.trusted(sender)
  if core.isOfficer(sender.name) then return true end
  local m = core.senderMember(sender)
  return m and m.leader or false
end

local function validGUID(g)
  return type(g) == "string" and g:match("^Player%-%d+%-%x+$") and #g <= 30 and g or nil
end

local function guidList(s, max)
  local out = {}
  for g in tostring(s or ""):gmatch("[^,]+") do
    g = validGUID(g)
    if g then out[#out + 1] = g end
    if #out >= (max or 40) then break end
  end
  return out
end

-- ---------------------------------------------------------------------------------------------
-- History entries: { id, t, author, item, itemID, slot, winner, winnerName, winnerClass, tier, roll,
-- total, de, overrule, losers = { guid, ... } }
-- ---------------------------------------------------------------------------------------------
function h.entries()
  local list = {}
  for _, e in pairs(store().history) do list[#list + 1] = e end
  table.sort(list, function(a, b) return (a.t or 0) > (b.t or 0) end)
  return list
end

function h.record(e)
  local s = store()
  e.id = e.id or ((core.myGUID() or "x"):gsub("^Player%-", "") .. "-" .. core.now() .. "-" .. math.random(1000, 9999))
  e.t = e.t or core.now()
  e.author = e.author or core.myGUID()
  s.history[e.id] = e
  core.fire("changed")
  if not ns.test.active then h.share(e) end
  return e
end

function h.share(e, channel)
  local head = { e.id, e.t, e.item, e.slot or "", e.winner or "", e.winnerName or "", e.winnerClass or "",
    e.tier or "", e.total or 0, e.de and 1 or 0 }
  local function out(ch)
    h.later(function() core.send(ch, "H", unpack(head)) end)
    if e.losers and #e.losers > 0 then sendList(ch, "HL", { e.id }, e.losers, 9) end
  end
  if channel then out(channel) return end
  if core.groupChannel() then out("GROUP") end
  out("GUILD")
end

core.msg.H = function(sender, f)
  if not h.trusted(sender) then return end
  local id = core.safeText(f[3], 60)
  local t = core.safeNumber(f[4], 1, 4102444800)
  local item = core.safeItemString(f[5])
  if not (id and t and item) or store().history[id] then return end
  local winner = validGUID(f[7])
  store().history[id] = {
    id = id, t = t, author = sender.guid, item = item, itemID = core.itemID(item),
    slot = core.safeText(f[6], 20), winner = winner, winnerName = core.safeText(f[8], 40),
    winnerClass = core.safeText(f[9], 20), tier = rules.TIER_RANK[f[10]] and f[10] or nil,
    total = core.safeNumber(f[11], -999, 999) or 0, de = f[12] == "1", losers = {},
  }
  core.fire("changed")
end

core.msg.HL = function(sender, f)
  if not h.trusted(sender) then return end
  local e = store().history[core.safeText(f[3], 60) or ""]
  if not e or e.author ~= sender.guid then return end
  for _, g in ipairs(guidList(f[6], 9)) do table.insert(e.losers, g) end
end

-- Someone asked for history newer than a time: officers answer (at most 40 entries)
core.msg["H?"] = function(sender, f)
  if not core.isOfficer() or sender.channel ~= "GUILD" then return end
  local since = core.safeNumber(f[3], 0, 4102444800) or 0
  local n = 0
  for _, e in ipairs(h.entries()) do
    if e.t > since and n < 40 then n = n + 1; h.share(e, "GUILD") end
  end
end

-- Losses on this item since the player last won it (bad luck protection)
function h.lossesSinceWin(guid, itemID)
  local list = {}
  for _, e in pairs(store().history) do if e.itemID == itemID then list[#list + 1] = e end end
  table.sort(list, function(a, b) return a.t < b.t end)
  local n = 0
  for _, e in ipairs(list) do
    if e.winner == guid then n = 0 else
      for _, g in ipairs(e.losers or {}) do if g == guid then n = n + 1 break end end
    end
  end
  return n
end

-- The last time (before tonight) this player won a BIS item for this slot, within 3 months
function h.earlierBis(guid, slot, before)
  local since = core.now() - rules.BIS_LOOKBACK
  local last
  for _, e in pairs(store().history) do
    if e.winner == guid and e.tier == "BIS" and e.slot == slot and e.t >= since and e.t < (before or math.huge) then
      if not last or e.t > last then last = e.t end
    end
  end
  return last
end

-- ---------------------------------------------------------------------------------------------
-- Attendance: attendance["YYYY-MM-DD"][guid] = true, recorded by the raid leader's addon
-- ---------------------------------------------------------------------------------------------
function h.markAttendance(guids, day)
  day = day or core.today()
  local a = store().attendance
  a[day] = a[day] or {}
  local fresh = {}
  for _, g in ipairs(guids) do
    if not a[day][g] then a[day][g] = true; fresh[#fresh + 1] = g end
  end
  if #fresh > 0 and not ns.test.active then
    if core.groupChannel() then sendList("GROUP", "AT", { day }, fresh, 9) end
    sendList("GUILD", "AT", { day }, fresh, 9)
  end
end

core.msg.AT = function(sender, f)
  if not h.trusted(sender) then return end
  local day = f[3]
  if type(day) ~= "string" or not day:match("^%d%d%d%d%-%d%d%-%d%d$") then return end
  local a = store().attendance
  a[day] = a[day] or {}
  for _, g in ipairs(guidList(f[6], 9)) do a[day][g] = true end
end

-- A regular raided in at least 3 of the last 4 weeks (this week included)
function h.isRegular(guid)
  local thisWeek = rules.week(core.today())
  local weeks = {}
  for day, list in pairs(store().attendance) do
    local w = rules.week(day)
    if w and list[guid] and w > thisWeek - rules.REGULAR_WEEKS then weeks[w] = true end
  end
  local n = 0
  for _ in pairs(weeks) do n = n + 1 end
  return n >= rules.REGULAR_NEEDED, n
end

-- ---------------------------------------------------------------------------------------------
-- BIS lists: bis[guid] = { name, t, items = { [itemID] = addedTime } }
-- ---------------------------------------------------------------------------------------------
function h.bisOf(guid)
  return guid and store().bis[guid] or nil
end

function h.hasBis(guid, itemID)
  local b = h.bisOf(guid)
  return b and b.items[itemID] ~= nil or false
end

function h.myBis()
  local guid = core.myGUID()
  local s = store()
  s.bis[guid] = s.bis[guid] or { name = core.myName(), t = 0, items = {} }
  return s.bis[guid]
end

function h.shareMyBis(channel)
  if ns.test.active then return end
  local mine = h.myBis()
  local ids = {}
  for id in pairs(mine.items) do ids[#ids + 1] = id end
  table.sort(ids)
  local function out(ch) sendList(ch, "B", { core.myName(), mine.t }, ids, 30) end
  if channel then out(channel) return end
  if core.groupChannel() then out("GROUP") end
  out("GUILD")
end

-- text: an item link, "item:123" or an item ID
function h.addMyBis(text)
  local info = core.itemInfo(core.itemString(text) or tonumber(text))
  if not info then core.chat("That isn't an item. Shift-click one: /slr bis [item]") return false end
  local mine = h.myBis()
  mine.items[info.id] = core.now()
  mine.t = core.now()
  core.chat("Added to your BIS list: " .. info.link)
  core.fire("changed")
  h.shareMyBis()
  return true
end

function h.removeMyBis(id)
  local mine = h.myBis()
  mine.items[id] = nil
  mine.t = core.now()
  core.fire("changed")
  h.shareMyBis()
end

local incoming = {}
core.msg.B = function(sender, f)
  local name = core.safeText(f[3], 40)
  local t = core.safeNumber(f[4], 0, 4102444800)
  local part, parts = core.safeNumber(f[5], 1, 20), core.safeNumber(f[6], 1, 20)
  if not (name and t and part and parts) then return end
  local known = store().bis[sender.guid]
  if known and known.t >= t and part == 1 then return end -- we have this one already
  local key = sender.guid .. t
  local got = incoming[key] or { items = {}, seen = {} }
  incoming[key] = got
  if not got.seen[part] then
    got.seen[part] = true
    got.n = (got.n or 0) + 1
    for id in tostring(f[7] or ""):gmatch("%d+") do
      id = tonumber(id)
      if id and id < 10000000 then got.items[id] = t end
    end
  end
  if got.n == parts then
    incoming[key] = nil
    store().bis[sender.guid] = { name = name, t = t, items = got.items }
    core.fire("changed")
  end
end

core.msg["B?"] = function(sender)
  local mine = store().bis[core.myGUID()]
  if mine and next(mine.items) then
    C_Timer.After(math.random(1, 50) / 10, function() h.shareMyBis(sender.channel == "GUILD" and "GUILD" or "GROUP") end)
  end
end

-- Ask for what we missed, once after logging in
core.listen("login", function()
  C_Timer.After(15, function()
    if ns.test.active then return end
    local newest = 0
    for _, e in pairs(core.db.global.history) do if e.t > newest then newest = e.t end end
    core.send("GUILD", "H?", newest)
    core.send("GUILD", "B?")
  end)
end)
