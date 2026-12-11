# CurseForge listing

Everything to fill in when creating the project at <https://authors.curseforge.com> (Create Project → World of Warcraft → Addon).

## Project settings

| Field | Value |
|---|---|
| Name | Spicy Loot Rolls |
| Summary (one line) | Raid loot without the drama: BIS / MS / OS rolls in one click, fair bonuses, loot history and a murloc race for every win. Built for WoW Forever. |
| Primary category | Guild |
| Other categories | Boss Encounters, Chat & Communication, Bags & Inventory (pick the closest if the names differ) |
| License | GNU General Public License version 2 (GPLv2) |
| Source | GitHub: `https://github.com/zednx/spicy-loot-rolls` |
| Issues | `https://github.com/zednx/spicy-loot-rolls/issues` |
| Logo / avatar | `docs/logo.png` (1024×1024), or `docs/logo-400.png` if the uploader wants a smaller file. Drawn by `tools/make_art.py`. |
| File to upload | `SpicyLootRolls-vX.Y.Z.zip` from the GitHub Release |
| Game version for the file | WoW Forever |
| Release type | **Beta** for 0.1.0 (not tried in a real raid yet), Release after that |

Screenshots: `docs/screenshots/`, cropped to the window with no background and no test markers: the main window's pages (`page-*`: Home, tonight's loot, raids, raiders, BIS list) and the roll windows in both looks (`classic-*`, `modern-*`: popup, popup with BIS locked, results, results with chat rounds, roll control). Made again with `bash tools/preview/listing.sh`. The preview draws item icons as empty squares; in game they're the real icons.

## Automatic uploads

Each `v*` tag uploads the addon zip to CurseForge, set to the newest **WoW Forever** game version, with the changelog section as release notes. To turn it on once the project exists:

1. On CurseForge, create an **API token** (your account settings → API tokens). The one made for Spicy Kill Streaks works too.
2. On GitHub, open this repo's **Settings → Secrets and variables → Actions**:
   - **Secrets** tab → New repository secret: name `CF_API_KEY`, value the token.
   - **Variables** tab → New repository variable: name `CF_PROJECT_ID`, value the project id (the number in the project's URL on authors.curseforge.com).
3. If the upload picks the wrong game version, also add a variable `CF_GAME_VERSIONS` with the right version id(s), comma-separated. The workflow log lists them.
4. Optional: a `DISCORD_WEBHOOK` secret posts each release's notes to a Discord channel.

Without these, releases still publish on GitHub and just skip CurseForge. For the first release, uploading the zip by hand is fine too: make the project, upload the zip from the GitHub Release, then add the secret and variable for the next ones.

## Description

Paste everything below the line into the description editor (switch it to Markdown).

---

# 🌶️ Spicy Loot Rolls

**Raid loot without the drama, for WoW Forever.** The raid leader starts a roll and everyone with the addon gets a popup: **BIS**, **Main spec**, **Off spec** or **Pass**. One click does a real `/roll`, and the results rank themselves. When the item is handed out, the top rollers race as murlocs to reveal the winner. *It is what it is.*

## How it works

1. **Loot goes on a list.** Everything epic or better that drops or is looted in the raid lands on tonight's loot list. You can add items by hand too.
2. **The leader starts a roll**, for any item, any time: right after the boss or at the end of the night.
3. **Players answer in the popup.** BIS, MS, OS or Pass, then a real `/roll`, so the server picks the number.
4. **No addon? No problem.** The leader runs quick chat rounds (BIS, then MS, then OS) and a `/roll` typed in chat counts. An addon check names who's missing.
5. **The results rank themselves**, and the leader hands it out. 🐟 *MRGLGLGL!*

## Who comes first

* **BIS > Main spec > Off spec > Disenchant**, the highest roll wins within each.
* **Armor matching:** a paladin rolling on cloth is flagged and placed after the cloth wearers. It's still the leader's call.
* **One BIS per slot per raid.** Won a BIS chest tonight? BIS is locked on chests for you until next raid. A BIS win on that slot in the last 3 months is flagged too.
* **Bonuses the leader switches on per night:** Regular +5 for players who come most weeks, Bad luck +5 for every earlier roll you lost on that item, Winner tax −5 for every item you've won tonight. Every roll shows its breakdown.
* **Officers can overrule** the result, and the history notes who did.

## Features

* **BIS lists:** mark your BIS items, and the leader sees them on every roll.
* **Records:** every raid (where, who came, who got what), the loot history and attendance, shared with your guild.
* **The Murloc Derby:** the top rollers race as murlocs before the winner is revealed. Everyone in the raid sees it. Skippable, or turn it off.
* **Sounds** for a roll opening, your roll counting, a round starting and winning: pick from the game's own or Spicy stingers.
* **Two looks:** Classic WoW (the default) or Modern.
* **Test mode:** a fake 20-player raid with fake loot and fake players, so you can try every screen solo. Lead a group and your real players join in: they get the test rolls and see the Derby, and nothing is saved.

## Commands

| Command | What it does |
| --- | --- |
| `/slr` or `/lootrolls` | The window (the Home page explains it all) |
| `/slr loot` | Tonight's loot list |
| `/slr bis [item]` | Your BIS list (shift-click an item in to add it) |
| `/slr add [item]` | Put an item on the loot list |
| `/slr raids`, `/slr history`, `/slr raiders` | The records |
| `/slr test rolls` | A test raid (`/slr test` for every scenario, `/slr test stop` to end it) |
| `/slr newraid` | Start a new raid night |
| `/slr news` | What changed in each version |
| `/slr minimap` | Show or hide the minimap button |

## Fair play, kept simple

The raid leader's addon works everything out from its own records, and players' addons only send their choice. Rolls are real `/roll`s read from chat, and only your first one counts. Loot history is only taken from officers and raid leaders. That's it: no points, no bidding, no spreadsheets.

## Privacy

Everything travels as hidden addon messages to your raid and guild; players without the addon see nothing. Nothing is posted in chat unless the leader clicks a button that says it will. Sharing with the guild can be turned off in the settings.

## Credits

Made by **Spicy Bubbletea** (Horde, WoW Forever PvP), the maker of Spicy Kill Streaks and Spicy Side Quests. Uses **LibStub**, **CallbackHandler** and **AceDB** from Ace3. The heading font is Bangers (SIL Open Font License, licence in `Media/Fonts`). The code is open source under the GNU GPL v2 and on GitHub (linked on this project).

## Support

Come say hi on the **[Discord](https://discord.gg/BUYXTCjXYy)**: new releases, help and ideas.

Free, no ads, no tracking. If it's saved your raid an argument, you can buy me a chilli:

[![Support me on Ko-fi](https://storage.ko-fi.com/cdn/kofi6.png?v=6)](https://ko-fi.com/zednx)

## Feedback

This is the first test build: it hasn't been through a real raid yet, so bug reports are very welcome. Message **Spicy Bubbletea** in game or open a GitHub issue. Good luck on your rolls! 🌶️🎲

***

> **Disclaimer:** This is a hobby project, 100% vibe coded with AI for my own use. I'm sharing it in case it's useful to someone else. It's provided as-is, with no guarantees. Feedback and bug reports are welcome!
