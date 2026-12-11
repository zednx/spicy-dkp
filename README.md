# Spicy Loot Rolls

Raid loot for your guild on WoW Forever: BIS → MS → OS → Disenchant with rolls, synced BIS lists, a roll popup for everyone with the addon, chat rounds for those without, and a shared loot history. And murlocs.

## Try it

Copy `SpicyLootRolls/` into `World of Warcraft/_forever_/Interface/AddOns/` and restart the game, then:

- `/slr` (or the minimap chilli) opens the window: the Home page explains how it all works. `/slr help` lists the commands.
- `/slr test rolls` runs a fake raid so you can try everything solo (`solo`, `rolls`, `tie`, `lock`, `pug`, `regular`, `derby`; `/slr test stop` ends it). Nothing is saved in test mode. Lead a group (or assist) and your real players join the fake raid: their addons get the test rolls, their answers and `/roll`s count, and they see the Derby.

## Development

- `lua5.1 tests/smoke.lua SpicyLootRolls` runs the headless smoke test.
- `node tools/preview/serve.js` shows the windows in your browser (see `tools/preview/README.md`).
- `.\scripts\sync-local.ps1` copies the addon into your AddOns folder (set `WOW_ADDONS_DIR` in `.env`, from `.env.example`).
- `.\scripts\release.ps1 minor` releases.

By Spicy Bubbletea. GPL-2.0.
