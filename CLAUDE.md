# Spicy Loot Rolls: working notes for Claude

A WoW Forever addon (interface 16001) for running guild raid loot. The third "Spicy" addon by **zednx**, after Spicy Kill Streaks (`zednx/spicy-kill-streaks`, SKS) and Spicy Side Quests (`zednx/spicy-side-quests`, SSQ). It should look and feel like them; copy code from them (attach both read-only).

**Read `docs/wowf-notes.md` first** when working on the addon: everything learned about WoW Forever (blocked APIs, secret values, addon-message limits, family names, protected actions, UI quirks) and the Spicy suite's conventions. The same file is in SKS and SSQ; add to it when something new is verified in game.

## Status

v0.1.0, first test build. The probe (`probe/SpicyLootRollsProbe/`, see `probe/README.md`) still has to confirm in a real raid: addon messages, master-loot APIs, roll text, the murloc sound path.

## Layout

| Path | What |
|---|---|
| `SpicyLootRolls/` | The addon (only this folder ships). Load order in the `.toc`: `Core.lua` (`ns.core`: saved data via AceDB, events, signals `changed`/`roll`/`popup`, roster, officers, addon messages with the sender's GUID first, slash commands), `Sounds.lua` (`ns.sounds`: the sound library and the moments), `Rules.lua` (`ns.rules`: tiers, armor, slots, modifiers, ranking), `History.lua` (`ns.history`: loot history, attendance, BIS lists, guild sync), `Rolls.lua` (`ns.rolls`: the session, loot capture, addon check, rolls, rounds, results, award), `Theme.lua` (`ns.theme`: Classic WoW / Modern controls for the roll windows), `Kit.lua` (`ns.kit`: SKS's own window controls, ported unchanged: pill switches, dropdowns, sliders, segmented choices, cards), `UI.lua` (`ns.ui`: the roll windows (control, results, popup), the test menu, the minimap button; `ui.open` of a page name opens the main window there), `Window.lua` (`ns.window`: the main window, laid out like SKS's: header, a grouped menu with icons, card pages `home`, `loot`, `bis`, `raids`, `history`, `raiders`, `rolls`, `sound`, `look`, `test`, `about`, `news`; always the flat Spicy look, as SKS's window is; the theme only changes the roll windows, as in SKS it changes the popups), `Derby.lua` (`ns.derby`), `Test.lua` (`ns.testMode`, `ns.test`: the fake raid and scenarios), `PatchNotes.lua`. `libs/` is LibStub, CallbackHandler and AceDB (unchanged). |
| `tools/make_icons.js` | Draws the menu icons, `SpicyLootRolls/Media/Icons/<page>.tga` (as SKS's tool: 64x64 white line icons, tinted in game). `node tools/make_icons.js` (Playwright + Pillow). |
| `tools/make_art.py` | Draws `docs/logo.png`, `docs/logo-400.png` and the AddOns-list icon `SpicyLootRolls/Media/Logo.tga` (Pillow): SKS's tile and chilli with two gold dice. |
| `tools/make_fanfare.py` | Draws `SpicyLootRolls/Media/Fanfare/fanfare.ogg` (a rolled 100) and `sad.ogg` (a rolled 1: a sad trombone), our own synthesised sounds (numpy + ffmpeg). `rolls.fanfare` plays them with `ui.splash`, once per player per roll. |
| `docs/curseforge.md` | CurseForge project settings, upload setup and the listing description; `docs/screenshots/` for the listing, made by `bash tools/preview/listing.sh` (cropped to the window; `SLR_CLEAN=1` sets `ns.test.quiet`, which hides the test markers). |
| `tests/smoke.lua` | Headless smoke test: fake WoW API (from SKS), the real addon, every window in both looks, every test scenario, a real solo roll, message checks. `lua5.1 tests/smoke.lua SpicyLootRolls` (CI runs it). |
| `tools/preview/` | The windows outside the game (see its README): `node tools/preview/serve.js` (localhost:5174) and `node tools/preview/shot.js <screen> [out.png]` (screens: `page:<id>` for a page of the main window, `page:<id>+test` in a test raid; the roll windows `raid`, `control`, `results`, `popup`, `popup:lock`, `results:tie`, `results:pug`, `derby`, `derby:end`; `@modern` for their Modern look). `scene.lua` runs the addon in the smoke test's fake WoW. **Use it to check a UI change before saying it's done.** |
| `scripts/` | `check-release.sh`, `curseforge-upload.sh`, `discord-post.sh` (CI), `sync-local.ps1` (copies the addon into the AddOns folder from `.env`) and `release.ps1 major\|minor\|patch [-DryRun]` (Windows PowerShell 5.1: no `&&`). |
| `probe/` | The in-game API probe (`/slrtest`). |

## Decisions so far

- **Loot order:** BIS → MS → OS → Disenchant, a roll within each tier. With pugs, mostly MS → OS; BIS is then a note ("BIS for X"), not a hard rule.
- **No points system:** the order above plus rolls (and the roll modifiers below). The addon was first called Spicy DKP; renamed Spicy Loot Rolls.
- **BIS lists:** each player marks their own BIS items; the lists sync to the guild.
- **Master loot**, run by the **raid leader**. Our own roll popup (BIS / MS / OS / DE / Pass) the leader can start for an item.
- **Roll modifiers:** the leader switches each on or off per session (raid night); shown on every roll as a breakdown (e.g. `+5 regular · +10 bad luck · −5 tax`):
  - **Regular bonus: +5** for regular raiders (attendance the addon tracks; the raid leader's addon records who is in the raid, and the record syncs with the loot history). Regulars are also highlighted in the popup and the results.
  - **Bad luck protection: +5** for each earlier roll on the same item that the player lost. Proposed: counted by item ID from the shared loot history, reset once they win it.
  - **Winner tax: −5** for every item the player has already won that night.
  - Pugs have no attendance or history, so they get none of these.
- **Officers** (guild rank index 0-1, as in SKS At War) can overrule the result; the history notes who did it.
- **Loot history** is shared guild-wide.
- **One BIS per slot per raid:** once a player wins an item as BIS, BIS is locked for them on that slot (e.g. Chest) for the rest of that raid. The popup disables the BIS button and says why; for players rolling with `/roll` in chat, the results flag it for the leader. In **later raids** they may roll BIS on that slot again, but the results flag an earlier BIS win for that slot **within the last 3 months** ("Won a BIS Chest on 3 Dec") and the suggested order puts them after players with nothing flagged, like the armor flag. It may be an honest mistake, so it's highlighted for the leader, not blocked. The BIS-win history per player and slot comes from the shared loot history.
- **Chat rounds, only for players without the addon:** addon users answer BIS / MS / OS / Pass in the popup straight away, any time while the roll is open. For players without the addon, the leader runs chat rounds (BIS, then MS, then OS); a `/roll` typed in chat counts for the round that's open. Popup answers and chat rolls end up in one result; the highest tier with any roll decides. With everyone on the addon, no rounds are needed.
- **Addon check:** before a roll, the addon asks the raid who has it (an addon message the others' copies answer). The leader sees who doesn't, and a button posts their names to raid chat (only when the leader clicks; the addon never posts by itself). Round starts are announced in raid chat / raid warning by the leader's addon.
- **Award animation, "The Murloc Derby":** when the leader awards an item, the top contenders (up to ~4-6) race as named murlocs along lanes, then a "MRGLGLGL!" banner reveals the winner, the item and the roll breakdown. Pure theatre: the result is decided first and the winner always crosses first. The leader's award message makes every raider's addon play it (where addon messages work); about 5 s, skippable. Two switches: the leader's for the raid (`s.mods.derby`, its default `profile.mods.derby`, on Tonight's loot and the Rolls settings; off, the leader sends no `D` runners, so nobody races), and each player's own (`profile.derby`, the Look page; off, a chat line instead). In game: murloc models via a `ModelScene`/`PlayerModel` (creature display) or murloc icon textures, and a murloc sound kit.
- **Mockup:** https://claude.ai/artifact/LDymx8uuFyt462SGLYL8wo (loot list, roll popup, BIS-locked popup, results; both themes). Not approved yet.
- **Armor type matching:** for cloth, leather, mail and plate items, compare the item with the highest armor type the roller's class wears at max level (cloth: mage, priest, warlock; leather: rogue, druid; mail: hunter, shaman; plate: warrior, paladin). **No roll bonus.** A player who can wear a higher armor type (e.g. a paladin on cloth) is **highlighted** for the leader to pause on, and in the suggested order comes **after** players whose class can only wear that type, within the same tier. The leader decides; it can still be the paladin's BIS. Rings, necks, cloaks, trinkets and weapons have no armor type. The item's armor type comes from its item info (`classID` 4, `subclassID` 1-4), which the probe checks isn't secret.
- **Raid loot list:** the addon keeps a list of the items that dropped or were looted this raid. The leader (or an officer) goes through it in the UI and starts a roll for each item, at any time: during the raid or after it.
- **Rolling:** players with the addon get our roll popup; players without it type `/roll` in chat, and the addon reads that (`CHAT_MSG_SYSTEM`, `RANDOM_ROLL_RESULT`; the probe checks it isn't secret in raids). Both kinds of roll appear in one results view, with the extra info: tier, BIS marks, attendance bonus and the regular highlight.
- **Test mode is a first-class feature, not an afterthought.** The user can't get a full raid to test with. Every input (roster, loot drops, addon messages, `/roll` lines, officer actions) goes through one set of handlers, so a test scenario can feed in fake events and the real code runs. Scenarios should cover a solo player acting as leader, a fake roster (some regulars, some with BIS marks, some without the addon), fake drops, fake rolls arriving over a few seconds, ties and an overrule. Test data never reaches saved history or sync.
- **Group tests:** a test started by the group's leader or an assistant, with "Include my group" on (`profile.testGroup`, default on), mixes the real group into the fake raid (`test.group`, `m.real` in the roster, fakes fill it to 20). Only the roll messages go out (`core.TEST_SENDS`: `V?`, `O`, `M`, `C`, `W`, `D`, `T`; `O` and `W` end with a `T` field), and only `V!` and `A` are heard back (`core.TEST_HEARS`); guild sync never runs. `T on|off` tells the group a test started or ended (raiders' addons print it and close its popup). Round calls go to raid chat as `[Test] ...`; the leader's own answer is a real `/roll`. Raiders' addons save nothing from these messages (they never did: only the leader records).

- **Assists see what the leader sees:** the leader's addon sends each item it puts on the list (`I`) to the raid; leaders and assists add it to theirs (same key, or the same item still open, counts as the same drop) and follow its roll (`O` rolling, `C` back to new, `W` won or disenchanted). Nothing is recorded in their history.
- **Watching a roll:** the leader's addon sends a snapshot (`S`, at most one every 2 s, after answers, rolls and rounds) with each player's pick, roll, total, bonuses and flags as letter codes; every addon user keeps it in `rolls.watching` (`rolls.view()` gives the roll on screen, ours or the one watched). Assists get the full results window (no award buttons; `profile.assistView`); everyone else the "Who picked what" window (`picks`, from the popup).
- **Auto rounds** (`profile.autoRounds`, default on): 4 s after a roll opens, if anyone lacks the addon, the chat rounds run in order (`rolls.roundOrder`), each with a raid warning "Roll for BIS for [item]: /roll now (20 sec)."; ending one starts the next; starting one by hand stops them.
- **Start / End raid** (`rolls.startRaid` / `rolls.endRaid`, the loot page's Raid card): starting opens a fresh night (an empty open one is reused), notes the roster (`noteRaiders`) and checks addons; `N start|end zone` tells assists, who follow unless their night started under 10 min ago. A night counts as open (`rolls.active`) until ended or 8 h after its last loot.
- **BIS mode** (`mods.bis`, per raid via `rolls.raidBis`, the default in Rolls settings > A new raid starts with; switched on the loot page's Tonight's rules): off, `O` carries the `N` flag and there's no BIS button, round, BIS answer (a BIS answer counts as MS) or BIS notes.

Raids are kept in `db.global.raids` (newest first, up to 100): when a new night starts, `rolls.archive` stores the last one (zone, raiders by GUID, each item's outcome).

## Ethos and trust

**"It is what it is."** The addon makes handing out loot frictionless and fair-feeling, so there's no heated discussion in raid. Keep it simple; don't build anti-cheat machinery. Cheap, natural safeguards only:

- The raid leader's addon works out results and modifiers from its own data; players' addons only send a choice (BIS / MS / OS / Pass).
- Rolls are real `/roll`s (popup buttons call `RandomRoll(1, 100)`; the leader's addon reads the result from chat), so the server makes the number. The leader counts only a player's first 1-100 roll after the roll opened, read from `CHAT_MSG_SYSTEM` (a faked line typed in raid chat arrives as a different event), and never a number sent in an addon message. Fallback if the probe shows roll messages are secret in raids: the leader's addon rolls for addon users.
- Shared history and attendance are taken from officers and the raid leader only, so someone editing their own saved data changes only what they see.
- Trust the `CHAT_MSG_ADDON` sender, not a name inside the message. Untrusted input as always: `safeText`, range checks, escape `|`. Test-mode data never syncs.

## WoW Forever facts (verified in game for SKS)

- Interface **16001**, on the **modern retail client**: retail APIs, `SOUNDKIT`, file IDs and textures are all there. Reference: Blizzard's retail UI source (`Gethe/wow-ui-source`).
- `COMBAT_LOG_EVENT_UNFILTERED` is **blocked** for addons.
- Some values are **secret** in combat or in some content: check `issecretvalue` before comparing them or doing arithmetic on them.
- Addon messages: party, guild and whisper work outside instances; battlegrounds and arenas lock them all (result 11). **Raid instances: not verified** (the probe tests it).
- Characters have a family name: `UnitName("player")` can differ from the addon-message sender. Messages carry the sender's GUID. Roll lines (CHAT_MSG_SYSTEM) say "Name Family rolls 57" where UnitName and the roster give "Name": match names with `core.member` / `core.firstName`, never `==`.
- Loot rules and loot APIs (`GetLootInfo`, `LOOT_OPENED`, master loot, `START_LOOT_ROLL`, `ENCOUNTER_LOOT_RECEIVED`, `C_LootHistory`, trade events): **not verified** (the probe tests them).
- `.toc` files must be UTF-8 **without a BOM**.

## Look and vibe (copy from SKS)

Two themes; picking one restyles everything at once (open windows, popups, the setup):
- **Classic WoW** (default): WoW's own frames and fonts. From SKS `UI.lua`: `DIALOG_BACKDROP`, `TOOLTIP_BACKDROP`, `paint()`, `inLook()`, `headFont()`. Windows: `UI-DialogBox-Background-Dark` + `UI-DialogBox-Border` (edge 32, insets 11). Cards: `UI-Tooltip-Background` + `UI-Tooltip-Border` (edge 16). Headings gold Friz `{1, 0.82, 0}` at ~0.66× the Bangers size, with a shadow. Edges grey `{0.6, 0.6, 0.6}`, gold when highlighted. Buttons are Blizzard templates (`skin.native`).
- **Modern** (saved as `"spicy"`): flat and warm. Palette (SKS `UI.lua` `COLORS`, SSQ `Theme.lua` `spicy`):

```lua
bg     = { 0.086, 0.071, 0.059 }  -- window
panel  = { 0.125, 0.10, 0.085 }   -- cards, buttons
field  = { 0.07, 0.06, 0.05 }     -- inputs
border = { 0.29, 0.24, 0.20 }     -- 1px WHITE8X8 edges
accent = { 0.91, 0.33, 0.16 }     -- chilli orange
gold   = { 0.95, 0.76, 0.31 }     -- headings, highlights
text   = { 0.93, 0.90, 0.87 }
muted  = { 0.66, 0.61, 0.56 }
on     = { 0.35, 1, 0.48 }        -- toggles on
-- SSQ title bar: gradient {0.23,0.06,0.05} -> {0.15,0.08,0.19}, orange line under it
```

- Headings: Bangers (`Media/Fonts/Bangers.ttf`, OFL, ship its licence), category names in capitals. Body: WoW's default font (Modern may use `Fonts\ARIALN.TTF` on Latin locales).
- Logo and icon: the tile with the chilli and two gold dice (`tools/make_art.py`; `Media/Logo.tga` is the `.toc` `IconTexture`). The minimap button is the plain chilli (`Media/Chilli.tga`).
- Patterns: a settings window with a left menu of grouped pages (each with a tint and a 64×64 white line icon, `tools/make_icons.js`); a first-run setup, re-runnable from Home; a "New in X.Y" popup and a Patch notes page (`PatchNotes.lua`, `{ area, line }` entries, `new` / `fixed`); a minimap button and a slash command; every page also in Options > AddOns (`ui.registerSettings`). Ace3 (AceDB, AceConsole, AceGUI, AceConfig) in `libs/`, unchanged.
- **Per-character data by GUID in `db.global`**, not `db.char` (AceDB keys `db.char` by first name and realm, which family names break).

## Rules

- **Versioning:** semver (patch = fixes, minor = features, major = saved data or sync format breaks). Bump the `.toc` and the Lua `VERSION`, add CHANGELOG and PatchNotes sections. Claude can't push tags; the user releases with `.\scripts\release.ps1 <level>`.
- **Untrusted input:** everything from `CHAT_MSG_ADDON` goes through `safeText` and range checks; escape `|` before showing it.
- **Sharing** respects the user's switches: nothing is sent while sharing is off.
- **No personal details** (character or account names) in code, comments or commits. Exception: the credit "Spicy Bubbletea" in About and the docs.
- **Approved mockups:** build every element (fonts, icons, samples, badges, spacing); compare element by element before saying it's done.
- **Lua 5.1:** at most 200 locals per main chunk; group helpers in tables.
- **No network access** in the addon or scripts, apart from the CI uploads and posts.
- **Licence:** GPL-2.0.
- **Discord:** add a Spicy Loot Rolls category (releases, chat, bugs and ideas forums) to the user's server. SpicyBot posts through a Network secret for `discord.com` (send `Authorization: Bot dummy`). Never print the token or webhook links; show the user a post before sending it.

## About the user

Mostly codes in React Native/Expo/TypeScript; Windows 11 for gaming (CachyOS at times). Prefers short answers and small steps they can check. Values privacy; no bloat.
