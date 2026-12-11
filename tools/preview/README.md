# UI preview

See the addon's windows outside the game: every page of the main window, and the roll windows
(roll control, results, the popup, the Murloc Derby) in a fake raid from the `rolls` test scenario. It runs the real addon (in the smoke test's fake WoW), so what you
see is what the code builds. WoW's own textures (item icons, the murlocs) are stand-ins, and animations are a still frame.

## In your browser

```powershell
node tools\preview\serve.js
```

Then open <http://localhost:5174>. Pick a screen from the bar at the top (**Modern look** switches the theme), and **click buttons
in the window to use them**: Start roll, BIS / Main spec, Award, switches. Each click goes
into the address and the addon runs again with it, so what happens is what the code does; your
browser's Back button undoes a click. Edit the Lua, save, refresh. **Tall** shows a whole long page.
Restart the server only when the preview's own `.js` files change.

Needs **Node** and **Lua 5.1**:

- Node: `winget install OpenJS.NodeJS.LTS`
- Lua 5.1: download `lua-5.1.5_Win64_bin.zip` from LuaBinaries (luabinaries.sourceforge.net),
  unzip it somewhere (e.g. `C:\Tools\lua51`), and add `LUA=C:\Tools\lua51\lua5.1.exe` to `.env`.

## Screenshots

```powershell
node tools\preview\shot.js page:home               # saved in tools\preview\shots
node tools\preview\shot.js results@modern out.png
```

Screens: `page:<id>` (home, loot, bis, raids, history, raiders, rolls, sound, look, test, about, news;
`page:<id>+test` in a test raid), `raid` (the roll windows together), `control`, `results`, `popup`,
`popup:lock`, `results:tie`, `results:pug`, `derby`, `derby:end`; add `@modern` for the roll windows'
Modern look. Screenshots also need Playwright: `npm install playwright` in the
repo, then `npx playwright install chromium`.

## WoW's font

The game keeps its fonts packed in its data (the `.slugo` files you see are pre-built glyphs for
its text engine, not fonts). Export `fonts/frizqt__.ttf` (and `skurri.ttf`, `arialn.ttf`) with
wow.export, and put them in `tools\preview\fonts\` (git ignores that folder) or in a `Fonts`
folder in your game directory (found from `WOW_ADDONS_DIR` in `.env`). If Friz Quadrata is
installed on your PC, the browser uses that first. Keep the file local: Friz
Quadrata is a commercial font, so it must not be committed.

Without it, **Marcellus** stands in (`fonts-free/`, SIL Open Font License, free to share): the
closest free look-alike, with nearly the same width, so text wraps about the same. Its numbers sit
on the line where Friz's dip ("60" against "6o").

## Listing screenshots

`bash tools/preview/listing.sh` makes the CurseForge screenshots in `docs/screenshots/`: the main window's pages and the roll windows in both looks, cropped to the window, without the test markers (`SLR_CLEAN=1`). Needs Pillow too.
