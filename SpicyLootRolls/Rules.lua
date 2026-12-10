-- Spicy Loot Rolls: the rules. Tiers, armor types, slots, roll modifiers and the suggested order.
-- Pure logic over plain tables, so the smoke test can check it without a game.
local _, ns = ...
local rules = {}
ns.rules = rules

rules.TIERS = { "BIS", "MS", "OS" }
rules.TIER_RANK = { BIS = 1, MS = 2, OS = 3 }
rules.TIER_LABEL = { BIS = "BIS", MS = "Main spec", OS = "Off spec", PASS = "Pass" }
rules.TIER_SHOUT = { BIS = "BIS", MS = "MAIN SPEC", OS = "OFF SPEC" }

rules.DAY = 86400
rules.BIS_LOOKBACK = 90 * rules.DAY -- an earlier BIS win on the same slot is flagged for 3 months
rules.REGULAR_WEEKS, rules.REGULAR_NEEDED = 4, 3 -- a regular raided in 3 of the last 4 weeks
rules.MOD = { regular = 5, badluck = 5, tax = -5 }

rules.ARMOR = { [1] = "cloth", [2] = "leather", [3] = "mail", [4] = "plate" }
-- The highest armor type each class wears at max level
rules.CLASS_ARMOR = {
  MAGE = 1, PRIEST = 1, WARLOCK = 1,
  ROGUE = 2, DRUID = 2, MONK = 2, DEMONHUNTER = 2,
  HUNTER = 3, SHAMAN = 3, EVOKER = 3,
  WARRIOR = 4, PALADIN = 4, DEATHKNIGHT = 4,
}

rules.SLOTS = {
  INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulder", INVTYPE_CLOAK = "Back",
  INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest", INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands",
  INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet", INVTYPE_FINGER = "Finger",
  INVTYPE_TRINKET = "Trinket", INVTYPE_WEAPON = "Main hand", INVTYPE_2HWEAPON = "Main hand",
  INVTYPE_WEAPONMAINHAND = "Main hand", INVTYPE_WEAPONOFFHAND = "Off hand", INVTYPE_SHIELD = "Off hand",
  INVTYPE_HOLDABLE = "Off hand", INVTYPE_RANGED = "Ranged", INVTYPE_RANGEDRIGHT = "Ranged",
  INVTYPE_THROWN = "Ranged", INVTYPE_RELIC = "Ranged",
}
-- Slots you wear two of: BIS locks after the second BIS win that night
rules.SLOT_COUNT = { Finger = 2, Trinket = 2 }

function rules.slot(info)
  return info and rules.SLOTS[info.equipLoc or ""] or nil
end

-- 1-4 for cloth, leather, mail and plate; nil for anything else (cloaks are cloth in the game, but
-- everyone wears them)
function rules.armorType(info)
  if info and info.classID == 4 and rules.ARMOR[info.subclassID] and info.equipLoc ~= "INVTYPE_CLOAK" then
    return info.subclassID
  end
end

-- The higher armor type this class could wear instead ("plate"), or nil
function rules.crossArmor(info, classFile)
  local a = rules.armorType(info)
  local best = rules.CLASS_ARMOR[classFile or ""]
  if a and best and best > a then return rules.ARMOR[best] end
end

local function cap(s) return (s:gsub("^%l", string.upper)) end

-- "Cloth · Chest · Item level 66"
function rules.describe(info)
  local parts = {}
  local a = rules.armorType(info)
  if a then parts[#parts + 1] = cap(rules.ARMOR[a]) end
  local slot = rules.slot(info)
  if slot then parts[#parts + 1] = slot end
  if info and info.ilvl and info.ilvl > 1 then parts[#parts + 1] = "Item level " .. info.ilvl end
  return table.concat(parts, " · ")
end

function rules.armorLabel(classFile)
  local best = rules.CLASS_ARMOR[classFile or ""]
  return best and rules.ARMOR[best] or nil
end

-- Has this player used up BIS on this slot tonight? (bisWins[guid][slot] = count)
function rules.bisLocked(session, guid, slot)
  if not (session and guid and slot) then return false end
  local wins = session.bisWins and session.bisWins[guid]
  local n = wins and wins[slot] or 0
  return n >= (rules.SLOT_COUNT[slot] or 1)
end

-- Roll modifiers for one player: a list of { value, label } and their sum.
-- p = { guid, guild }, item = item info, session = tonight, h = the history module
function rules.modifiers(p, item, session, h)
  local list, total = {}, 0
  if not (p and p.guid and p.guild) then return list, 0 end -- pugs get none
  local mods = session and session.mods or {}
  local function add(value, label)
    if value ~= 0 then list[#list + 1] = { value = value, label = label }; total = total + value end
  end
  if mods.regular and h.isRegular(p.guid) then add(rules.MOD.regular, "regular") end
  if mods.badluck and item then add(rules.MOD.badluck * h.lossesSinceWin(p.guid, item.id), "bad luck") end
  if mods.tax then add(rules.MOD.tax * ((session.wins and session.wins[p.guid]) or 0), "tax") end
  return list, total
end

function rules.modText(list)
  local out = {}
  for _, m in ipairs(list or {}) do out[#out + 1] = (m.value > 0 and "+" or "-") .. math.abs(m.value) .. " " .. m.label end
  return table.concat(out, " · ")
end

-- The suggested order: tier, then fewer flags (armor, earlier BIS win, BIS used tonight), then total.
-- e = { name, tier, total, flags = { ... } }. Returns the list sorted and whether the top two tie.
function rules.rank(entries)
  table.sort(entries, function(a, b)
    local ta, tb = rules.TIER_RANK[a.tier] or 9, rules.TIER_RANK[b.tier] or 9
    if ta ~= tb then return ta < tb end
    local fa, fb = #(a.flags or {}), #(b.flags or {})
    if fa ~= fb then return fa < fb end
    if a.total ~= b.total then return a.total > b.total end
    return (a.name or "") < (b.name or "")
  end)
  local first, second = entries[1], entries[2]
  local tie = first and second and first.tier == second.tier and #(first.flags or {}) == #(second.flags or {})
    and first.total == second.total or false
  return entries, tie
end

-- "YYYY-MM-DD" -> a week number (weeks start on Monday)
function rules.week(day)
  local y, m, d = tostring(day):match("^(%d+)-(%d+)-(%d+)$")
  if not y then return nil end
  local t = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
  return math.floor((t - 4 * rules.DAY) / (7 * rules.DAY)) -- 1 Jan 1970 was a Thursday
end
