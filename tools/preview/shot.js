// tools/preview/shot.js: a screenshot of a screen of the addon, drawn outside the game.
//   node tools/preview/shot.js <screen> [out.png] [--tall] [--crop=x,y,w,h]
// Screens: page:<id> (home, loot, bis, raids, history, raiders, rolls, sound, look, test, about, news;
// page:<id>+test in a test raid), raid, control, results, popup, popup:lock, popup:raider, popup:nobis, picks, results:assist, results:tie, results:pug,
// derby, derby:end; add @modern for the roll windows' Modern look. Needs Lua 5.1 and Node with Playwright. To look around in your own browser
// instead, run serve.js.
const path = require('path');
const C = require('./common');
const { render } = require('./render');

const args = process.argv.slice(2);
const plain = args.filter(a => !a.startsWith('--'));
const screen = plain[0] || 'page:home';
const out = plain[1] || path.join(__dirname, 'shots', screen.replace(/[^\w-]/g, '_') + '.png');
const cropArg = (args.find(a => a.startsWith('--crop=')) || '').slice(7);
const crop = cropArg ? (([x, y, width, height]) => ({ x, y, width, height }))(cropArg.split(',').map(Number)) : undefined;
require('fs').mkdirSync(path.dirname(path.resolve(out)), { recursive: true });
render(C.buildScene(screen, args.includes('--tall')), out, crop);
