# Spicy Loot Rolls Probe

A throwaway test addon. It logs which addon-message channels and loot APIs work on WoW Forever, so Spicy Loot Rolls is built on what's really there. It never hands out loot, rolls or sends chat: only hidden addon messages with its own prefix.

## Install

Copy `probe/SpicyLootRollsProbe/` into `World of Warcraft\_<version>_\Interface\AddOns\` and restart the game (a new addon needs a restart, not just `/reload`).

## Tests, easiest first

Run `/slrtest all` at each step. Fight something too: entering combat sends a test message on its own.

1. **Solo in the open world:** guild and whisper messages, and the loot events when you loot any mob. Type `/roll` once.
2. **Solo inside an old raid** (if the server lets you in): does the GUILD channel work inside a raid instance, in and out of combat?
3. **With one friend who also has the probe:** party up, then *Convert to Raid* (the Raid tab, works anywhere). Set **Master Looter** and kill a mob. That tests the RAID channel, the master-loot list and the candidate names. If you can, enter an old raid or dungeon together and repeat.

## Send the results

`/reload` (or log out), then send the file `WTF\Account\<ACCOUNT>\SavedVariables\SpicyLootRollsProbe.lua`. It holds character names: send it privately, or blank them out.

`/slrtest last` shows the last lines in game; `/slrtest clear` empties the log.
