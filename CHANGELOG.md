# Changelog

## v0.2.1

- **Fanfare for 100s and 1s:** when someone rolls a 100 or a 1 during a roll, everyone with the addon gets a sound (a fanfare, or a sad trombone), a big splash and a chat line. The splash can be turned off on the Look page; the sounds are on the Sounds page.
- **Fixed: no popup for other players** when the leader has a family name (in a party or a raid): messages are now checked by the GUID they carry.
- **Raid warnings switch:** Rolls settings > "Call the rounds as raid warnings". Off, the chat round calls for players without the addon go to plain raid chat. Rolls work in a 5-player party too (calls go to party chat).
- **Fixed: your own roll was missing** for players with a family name (WoW Forever's roll line says "Name Family rolls 57"), in a real raid and in a test. The same went for raiders without the addon who have one.
- **Who picked what shows totals:** each roll with its bonuses, e.g. "81 (+10)", so everyone can see it's fair. Hover one to see the bonuses (regular, bad luck, winner tax).

## v0.2.0

- **Assists see what the leader sees:** the leader's loot list (items added, rolling, won, disenchanted) and the whole results of every roll, live: picks, rolls, bonuses, flags and the suggestion. Turn it off under Rolls settings.
- **Who picked what:** everyone with the addon can open a simple list of each roll's picks and rolls (the "Who picked what" button on the roll popup).
- **Chat rounds run by themselves:** when someone in the raid has no addon, starting a roll posts a raid warning "Roll for BIS for [item]", then MS, then OS. End a round to go to the next; start one by hand and they stop. A switch in the Rolls settings.
- **Start raid:** a Raid card on the loot page lists the group (who has the addon, regulars), and Start raid / End raid make it clear the night is on. Assists follow.
- **BIS mode:** a switch per raid in Tonight's rules (the default is in the Rolls settings). Off, rolls are just Main spec, Off spec and Disenchant: no BIS button, round or notes.
- **Murloc Derby switches:** the raid leader can turn it off for the whole raid, and each player for themselves.

## v0.1.0

First test build.

- **The window** (`/slr`, the minimap button): a home page that explains what it does and how to use it, tonight's loot, your BIS list, the records and the settings, in Spicy Kill Streaks' look.
- **Records:** every raid (where, who came, who got what), the loot history, and the raiders (nights in the last 4 weeks, items won).
- **Loot list:** everything epic or better that drops or is looted this raid, for the leader or an officer to roll on in any order.
- **Rolls:** players with the addon press BIS, MS, OS or Pass and roll at once; players without it `/roll` in chat rounds (BIS, MS, OS) the leader starts. Only a player's first 1-100 roll counts.
- **Addon check:** names who isn't running the addon, with a button to post their names in raid chat.
- **Results:** BIS > MS > OS, armor matching (someone who can wear heavier armor is flagged and placed after those who can't), BIS on that slot already won tonight, a BIS on that slot in the last 3 months, regulars, BIS lists. Officers can overrule.
- **Session bonuses** the leader turns on per night: Regular +5, Bad luck +5 per earlier lost roll on the item, Winner tax -5 per item won tonight.
- **BIS lists** players mark themselves, shared with the guild; **loot history** shared guild-wide (only accepted from officers and raid leaders).
- **Murloc Derby:** the top rollers race as murlocs before the winner is revealed.
- **Sounds** for opening a roll, counted rolls, rounds, the derby and the award: a dropdown for each, from game sounds and Spicy stingers.
- **Test mode:** `/slr test` scenarios with a fake raid, so you can try everything solo. Started by the leader in a group, the group's real players join in: their addons get the rolls (marked TEST), their answers and `/roll`s count, and they see the Derby. Nobody's addon saves anything from it.
- Classic WoW and Modern looks, a minimap button, and in-game patch notes (`/slr news`).
