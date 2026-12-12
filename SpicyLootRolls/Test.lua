-- Spicy Loot Rolls: test mode. A fake raid, fake loot and fake players answering and rolling, fed
-- through the same code a real raid uses (rolls.answer, rolls.onSystem, the "V!" handler), so you can
-- try every screen solo. Nothing is saved or synced while it runs.
--
-- A group test: started by the leader (or an assistant) while in a group, the group's real players
-- join the fake raid. Their addons get the real roll popup (marked TEST), their answers and real
-- /rolls count, round calls go to raid chat with "[Test]", and the award plays their Derby. Fake
-- players fill the raid up to 20. Their addons save nothing from it either.
--   /slr test solo | rolls | tie | lock | pug | regular | derby | stop
local _, ns = ...
local testMode = {}
ns.testMode = testMode
local test = ns.test
local core, rules = ns.core, ns.rules

-- Real items (their names and icons come from the game)
local ITEMS = {
  robe = 19145, -- Robe of Volatile Power (cloth chest)
  chest = 16853, -- Lawbringer Chestguard (plate chest)
  talisman = 18820, -- Talisman of Ephemeral Power (trinket)
  gloves = 16805, -- Felheart Gloves (cloth hands)
  medallion = 17065, -- Medallion of Steadfast Might (neck)
  mace = 17073, -- Earthshaker (two-hand mace)
}

-- The fake raid: name, class, in the guild, has the addon, a regular
local PEOPLE = {
  { "Ashveil", "MAGE", true, true, true }, { "Brannoc", "PALADIN", true, true, false },
  { "Nyra", "PRIEST", true, true, false }, { "Lirael", "PRIEST", true, true, true },
  { "Kestrin", "WARLOCK", false, false, false }, { "Dorn", "DRUID", true, true, false },
  { "Torvak", "WARRIOR", true, false, true }, { "Selis", "HUNTER", false, false, false },
  { "Mirrin", "SHAMAN", true, true, true }, { "Quell", "ROGUE", true, true, false },
  { "Bramble", "DRUID", true, true, true }, { "Ozzle", "MAGE", true, true, false },
  { "Tamsin", "WARLOCK", true, true, true }, { "Grisk", "WARRIOR", true, true, false },
  { "Velka", "HUNTER", true, true, true }, { "Thorne", "PALADIN", true, true, true },
  { "Juniper", "PRIEST", true, true, false }, { "Rook", "ROGUE", true, true, false },
  { "Halden", "WARRIOR", true, true, false },
}

-- What each fake player does in a roll: { tier, roll } (nil: passes or doesn't answer)
local PLAN = {
  Ashveil = { "BIS", 71 }, Brannoc = { "BIS", 92 }, Nyra = { "BIS", 88 }, Lirael = { "MS", 58 },
  Kestrin = { "MS", 61 }, Dorn = { "OS", 100 }, Selis = { "OS", 44 }, Mirrin = { "PASS" }, Quell = { "PASS" },
  Ozzle = { "MS", 1 }, Tamsin = { "MS", 52 }, Juniper = { "MS", 47 }, Torvak = { "PASS" },
}

local function guidFor(i) return string.format("Player-1-%08X", 0x0F000000 + i) end

local RAID_SIZE = 20

-- real: the group's real players (core.roster before the test began), for a group test
local function setup(scenario, real)
  local _, myClass = UnitClass("player")
  local me = { name = core.short(UnitName("player")), guid = UnitGUID("player"), class = myClass,
    leader = true, online = true, guild = true, addon = true }
  test.me = me
  local roster = { me }
  local taken = { [me.name] = true }
  for _, m in ipairs(real or {}) do
    if m.guid and m.guid ~= me.guid and not taken[m.name] then
      roster[#roster + 1] = { name = m.name, guid = m.guid, class = m.class, unit = m.unit, online = m.online,
        guild = m.guild, real = true }
      taken[m.name] = true
    end
  end
  test.realCount = #roster - 1
  local nobodyHasIt = scenario == "pug"
  for i, p in ipairs(PEOPLE) do
    if #roster >= RAID_SIZE then break end
    if not taken[p[1]] then
      roster[#roster + 1] = { name = p[1], guid = guidFor(i), class = p[2], guild = p[3],
        addon = p[4] and not nobodyHasIt, regular = p[5], online = true }
    end
  end
  test.roster = roster
  test.officer = true
  -- a made-up past: attendance for the regulars, two lost rolls on the robe, an earlier BIS chest
  local store = { history = {}, attendance = {}, bis = {} }
  local now = core.now()
  for week = 0, 3 do
    local day = core.today(now - week * 7 * rules.DAY)
    store.attendance[day] = {}
    for _, m in ipairs(roster) do if m.regular or m == me then store.attendance[day][m.guid] = true end end
  end
  local byName = {}
  for _, m in ipairs(roster) do byName[m.name] = m end
  local function past(daysAgo, item, winner, tier, losers)
    local id = "test-" .. daysAgo .. "-" .. item
    local w = byName[winner] or me
    local ls = {}
    for _, n in ipairs(losers or {}) do if byName[n] then ls[#ls + 1] = byName[n].guid end end
    store.history[id] = { id = id, t = now - daysAgo * rules.DAY, item = "item:" .. item, itemID = item,
      slot = rules.slot(core.itemInfo(item)) or "Chest", winner = w.guid, winnerName = w.name, winnerClass = w.class,
      tier = tier, total = 80, losers = ls }
  end
  past(7, 16815, "Nyra", "BIS", { "Ashveil" }) -- Vestments of Prophecy: Nyra's BIS chest last week
  store.history["test-7-16815"].slot = "Chest"
  past(14, ITEMS.robe, "Ozzle", "MS", { "Lirael", "Ashveil" })
  past(21, ITEMS.robe, "Tamsin", "MS", { "Lirael" })
  for _, n in ipairs({ "Ashveil", "Brannoc", "Nyra" }) do
    if byName[n] then store.bis[byName[n].guid] = { name = n, t = now, items = { [ITEMS.robe] = now } } end
  end
  test.store = store
  -- three earlier raids, a week apart
  local function raiders(n)
    local t = {}
    for i = 1, math.min(n, #roster) do t[roster[i].guid] = { name = roster[i].name, class = roster[i].class } end
    return t
  end
  local function won(id, winner, tier, total)
    local w = winner and byName[winner]
    return { item = "item:" .. id, status = w and "done" or "de", winnerName = w and w.name, winnerClass = w and w.class,
      tier = tier, total = total }
  end
  test.raids = {}
  for week, list in ipairs({
    { won(16815, "Nyra", "BIS", 91), won(16853, "Brannoc", "MS", 77), won(18820, "Ozzle", "MS", 64), won(17065) },
    { won(ITEMS.robe, "Ozzle", "MS", 83), won(16805, "Tamsin", "OS", 52), won(17073, "Grisk", "BIS", 95) },
    { won(ITEMS.robe, "Tamsin", "MS", 71), won(18820, "Juniper", "MS", 66), won(16853), won(16815, "Lirael", "OS", 40) },
  }) do
    local t = now - week * 7 * rules.DAY
    table.insert(test.raids, { date = core.today(t), start = t - 3 * 3600, last = t, zone = week == 2 and "Onyxia's Lair" or "Molten Core",
      raiders = raiders(week == 2 and 14 or 20 - week), items = list })
  end
  test.session = {
    date = core.today(), start = now - 3600, started = now - 3600, last = now, items = {}, seen = {}, wins = {}, bisWins = {},
    mods = { regular = true, badluck = true, tax = scenario == "regular", derby = core.db.profile.mods.derby ~= false, bis = true }, zone = "Molten Core", raiders = raiders(20),
  }
  local s = test.session
  local function item(id, source, status, winner, tier)
    local w = winner and byName[winner]
    table.insert(s.items, { item = "item:" .. id, source = source, status = status or "new",
      winner = w and w.guid, winnerName = w and w.name, winnerClass = w and w.class, tier = tier })
  end
  item(ITEMS.robe, "dropped")
  item(ITEMS.chest, "dropped")
  item(ITEMS.talisman, "dropped")
  item(ITEMS.gloves, "dropped", "done", "Ashveil", "BIS")
  item(ITEMS.medallion, "looted by Grisk", "de")
  item(ITEMS.mace, "dropped")
  if byName.Ashveil then s.wins[byName.Ashveil.guid] = 1 end
  if scenario == "lock" then s.bisWins[me.guid] = { Chest = 1 } end
end

-- Later, unless the test stopped or restarted meanwhile
local function after(secs, fn)
  local gen = test.timers
  C_Timer.After(secs, function() if test.active and test.timers == gen then fn() end end)
end

local LABELS = {
  solo = "You lead a fake 20-player raid.", rolls = "Fake players answer and roll.",
  tie = "Two BIS rolls tie.", lock = "You already won a BIS chest tonight.",
  pug = "Nobody else has the addon: use the chat rounds.", regular = "Regular, bad luck and winner tax are on.",
  derby = "The Murloc Derby.",
}

function testMode.start(scenario)
  if scenario == "stop" then testMode.stop() return end
  if not LABELS[scenario] then core.chat("Test scenarios: solo, rolls, tie, lock, pug, regular, derby, stop.") return end
  if ns.rolls.current and not test.active then core.chat("Finish your real roll first.") return end
  testMode.stop(true)
  -- with the group? Only the leader or an assistant can (the group's addons only listen to them).
  local real, group = nil, false
  if IsInGroup() and core.db.profile.testGroup ~= false then
    if core.canLead() then real, group = core.roster(), true
    else core.chat("Only the group's leader or an assistant can include the group in a test, so this one is just yours.") end
  end
  test.active = true
  test.group = group
  test.scenario = scenario
  test.timers = (test.timers or 0) + 1
  setup(scenario, real)
  test.label = "Scenario \"" .. scenario .. "\": " .. LABELS[scenario]
  if group then
    test.label = test.label .. " With your group (" .. test.realCount .. " real player" .. (test.realCount == 1 and "" or "s") .. ")."
  end
  ns.rolls.addonUsers = {}
  if group then
    core.send("GROUP", "T", "on", LABELS[scenario])
    core.chat("Group test: " .. LABELS[scenario] .. " Your group's addons get the rolls, marked as tests. Nothing is saved. /slr test stop ends it.")
  else
    core.chat("Test mode: " .. LABELS[scenario] .. " Nothing is saved or shared. /slr test stop ends it.")
  end
  if scenario == "derby" then
    local runners = {
      { name = "Ashveil", class = "MAGE", total = 76 }, { name = "Brannoc", class = "PALADIN", total = 92 },
      { name = "Nyra", class = "PRIEST", total = 88 }, { name = "Lirael", class = "PRIEST", total = 73 } }
    local d = { id = "t" .. math.random(10000, 99999), winner = "Ashveil", class = "MAGE", info = core.itemInfo(ITEMS.robe),
      tier = "BIS", roll = 71, total = 76, mods = "+5 regular", runners = runners, test = true }
    if group then
      ns.rolls.sendAward(d.id, "item:" .. ITEMS.robe, d.winner, d.class, d.tier, d.roll, d.total, false, d.mods)
      ns.rolls.sendRunners(d.id, runners)
    end
    ns.derby.play(d)
    return
  end
  ns.ui.open("loot")
  core.fire("changed")
  if scenario ~= "solo" then
    after(0.5, function()
      ns.rolls.start(1) -- the robe
      ns.ui.open("control")
      ns.ui.open("results")
    end)
  end
end

function testMode.stop(quiet)
  if not test.active then return end
  if test.group then core.send("GROUP", "T", "off") end
  test.active = false
  test.group = false
  test.timers = (test.timers or 0) + 1 -- cancels pending fake answers
  ns.rolls.current, ns.rolls.incoming = nil, nil
  ns.rolls.addonUsers = {}
  for _, key in ipairs({ "control", "results", "popup" }) do ns.ui.close(key) end
  if not quiet then core.chat("Test mode off.") end
  core.fire("popup")
  core.fire("changed")
end

local function rollLine(name, n)
  return string.format(RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)", name, n, 1, 100)
end

-- Messages we "send" in test mode: answer the addon check like real players would
function test.loopback(channel, msg)
  local f = core.split(msg)
  if f[1] == "V?" then
    for _, m in ipairs(test.roster) do
      if m.addon and m ~= test.me and not m.real then
        after(0.2 + math.random() * 1.5, function()
          core.msg["V!"]({ guid = m.guid, name = m.name, channel = "RAID" }, { "V!", m.guid, core.VERSION })
        end)
      end
    end
  end
  return true
end

-- A roll opened: fake players with the addon answer in the popup and roll
function test.onOpen(r)
  local scenario = test.scenario
  for i, m in ipairs(test.roster) do
    local plan = PLAN[m.name]
    if scenario == "tie" and (m.name == "Brannoc" or m.name == "Nyra") then plan = { "BIS", 80 } end
    if m.addon and m ~= test.me and not m.real and plan then
      after(1 + i * 0.35 + math.random() * 1.5, function()
        ns.rolls.answer(m.guid, plan[1])
        if plan[2] then after(0.4, function() ns.rolls.onSystem(rollLine(m.name, plan[2])) end) end
      end)
    end
  end
end

-- A chat round: fake players without the addon roll if they want this tier
function test.onRound(r, tier)
  for _, m in ipairs(test.roster) do
    local plan = PLAN[m.name]
    if not m.addon and m ~= test.me and not m.real and plan and plan[1] == tier and plan[2] then
      after(1 + math.random() * 3, function() ns.rolls.onSystem(rollLine(m.name, plan[2])) end)
    end
  end
end

-- Our own roll while in a real group (a real /roll would show in their chat)
function test.myRoll()
  after(0.5, function() ns.rolls.onSystem(rollLine(test.me.name, math.random(1, 100))) end)
end
