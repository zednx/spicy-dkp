-- Spicy Loot Rolls: the in-game patch notes (the window's Patch notes page, /slr news). Newest first.
-- { area, line }: "new" entries are also what the short "Updated to X. New:" chat note lists.
local _, ns = ...
local notes = {}
ns.patchNotes = notes

notes.list = {
  {
    version = "0.2.1",
    new = {
      { "Fanfare", "Someone rolls a 100 or a 1? A fanfare (or a sad trombone), a splash and a chat line." },
      { "Raid warnings", "A switch in the Rolls settings: call the chat rounds in plain raid chat instead." },
      { "Who picked what", "Shows each total with its bonuses, e.g. 81 (+10); hover it to see the bonuses." },
    },
    fixed = {
      { "Popups", "Other players get the roll popup again when the leader has a family name, in a party or a raid." },
      { "Rolls", "Your own roll (and anyone's with a family name) counts again: the roll line has the family name." },
    },
  },
  {
    version = "0.2.0",
    new = {
      { "Assists", "Raid assists see the leader's loot list and the whole results of every roll as it happens." },
      { "Who picked what", "Everyone with the addon can see each roll's picks: the button on the roll popup." },
      { "Auto rounds", "Players without the addon get raid warnings by themselves: Roll for BIS, then MS, then OS." },
      { "Start raid", "The loot page lists your group and who has the addon. Start raid and End raid make the night clear." },
      { "BIS mode", "Turn BIS off for a raid (Tonight's rules) for plain Main spec / Off spec / Disenchant rolls." },
      { "Murloc Derby", "The leader can turn it off for the raid, and you for yourself (the Look page)." },
    },
    fixed = {},
  },
  {
    version = "0.1.0",
    new = {
      { "The window", "/slr or the minimap button: a home page that explains it all, tonight's loot, your BIS list, the records and the settings." },
      { "Loot list", "Tonight's raid loot, from loot windows, items looted in the raid, or added by hand. Start a roll for any item, any time." },
      { "Roll popup", "BIS, Main spec, Off spec or Pass, straight away. Your button does a real /roll." },
      { "Chat rounds", "Players without the addon /roll in BIS, main spec and off spec rounds the leader starts. The addon check names them." },
      { "Results", "Ranked by tier, then flags, then total. Regulars highlighted; other armor types, earlier BIS wins and BIS already won tonight flagged." },
      { "Modifiers", "Regular +5, bad luck +5 per lost roll on the same item, winner tax -5 per win tonight. Switch each on or off per raid." },
      { "BIS lists", "Mark your BIS items (/slr bis); the leader sees them. One BIS win per slot per raid." },
      { "The Murloc Derby", "When an item is handed out, the top rolls race as murlocs, then the winner is revealed." },
      { "Sounds", "Pick a sound for each moment from a dropdown, and play it: the game's own, or a Spicy stinger." },
      { "Records", "Every raid (where, who came, who got what), the loot history shared with the guild, and the raiders: nights in the last 4 weeks and items won." },
      { "Test mode", "/slr test: a fake raid with fake players, to try everything solo. Lead a group and your real players join in: they get the test rolls and the Derby, and nothing is saved." },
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
