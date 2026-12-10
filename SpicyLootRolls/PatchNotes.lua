-- Spicy Loot Rolls: the in-game patch notes (Settings > Patch notes, /slr news). Newest first.
-- { area, line }: "new" entries are also what the short "Updated to X. New:" chat note lists.
local _, ns = ...
local notes = {}
ns.patchNotes = notes

notes.list = {
  {
    version = "0.1.0",
    new = {
      { "Loot list", "Tonight's raid loot, from loot windows, items looted in the raid, or added by hand. Start a roll for any item, any time." },
      { "Roll popup", "BIS, Main spec, Off spec or Pass, straight away. Your button does a real /roll." },
      { "Chat rounds", "Players without the addon /roll in BIS, main spec and off spec rounds the leader starts. The addon check names them." },
      { "Results", "Ranked by tier, then flags, then total. Regulars highlighted; other armor types, earlier BIS wins and BIS already won tonight flagged." },
      { "Modifiers", "Regular +5, bad luck +5 per lost roll on the same item, winner tax -5 per win tonight. Switch each on or off per raid." },
      { "BIS lists", "Mark your BIS items (/slr bis); the leader sees them. One BIS win per slot per raid." },
      { "The Murloc Derby", "When an item is handed out, the top rolls race as murlocs, then the winner is revealed." },
      { "Sounds", "Pick a sound for each moment: the game's own, or a Spicy stinger." },
      { "History", "Who got what, shared with the guild by officers and raid leaders." },
      { "Test mode", "/slr test: a fake raid with fake players, to try everything solo." },
    },
    fixed = {},
  },
}

-- After an update: one chat line with what's new
function notes.announce(oldVersion)
  local v = notes.list[1]
  if not v then return end
  local names = {}
  for _, e in ipairs(v.new or {}) do names[#names + 1] = e[1] end
  ns.core.chat("Updated to " .. v.version .. ". New: " .. table.concat(names, ", ") .. ". /slr news for more.")
end
