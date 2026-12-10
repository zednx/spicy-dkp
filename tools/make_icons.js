// Draws the menu icons (SpicyLootRolls/Media/Icons/*.tga): 24-unit line icons, white on
// transparent at 64x64, tinted in game. Needs Playwright (Chromium) and Python with Pillow:
//   node tools/make_icons.js
// Add an icon: a new key (the page's id) with its SVG paths below, then run it again.
const I={
home:'<path d="M3 11 12 3l9 8"/><path d="M5 10v10h5v-6h4v6h5V10"/>',
loot:'<path d="M4 9h16l-1.5 11h-13z"/><path d="M8.5 9a3.5 3.5 0 0 1 7 0"/><path d="M4 9l1.5-4h13L20 9"/><path d="M12 13v3"/>',
bis:'<path d="M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8L12 16.8l-5.2 2.8 1-5.8-4.3-4.1 5.9-.9z"/>',
raids:'<rect x="3.5" y="5" width="17" height="15" rx="2"/><path d="M3.5 10h17M8 3v4M16 3v4"/><path d="M8 14h2M14 14h2M8 17h2"/>',
history:'<path d="M3.5 12a8.5 8.5 0 1 0 2.5-6"/><path d="M3 4v4.5h4.5"/><path d="M12 7.5V12l3 2"/>',
raiders:'<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0"/><circle cx="17" cy="9" r="2.5"/><path d="M16.5 14a5 5 0 0 1 5 5"/>',
rolls:'<rect x="4" y="4" width="16" height="16" rx="3"/><circle cx="8.5" cy="8.5" r=".6"/><circle cx="15.5" cy="15.5" r=".6"/><circle cx="12" cy="12" r=".6"/><circle cx="15.5" cy="8.5" r=".6"/><circle cx="8.5" cy="15.5" r=".6"/>',
sound:'<path d="M3 10v4h3l6 4V6l-6 4z"/><path d="M15.5 9a4 4 0 0 1 0 6"/><path d="M18.5 6.5a7.5 7.5 0 0 1 0 11"/>',
look:'<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/><path d="M12 6.8l1 2.1 2.2.4-1.6 1.5.4 2.2-2-1.1-2 1.1.4-2.2-1.6-1.5 2.2-.4z"/>',
test:'<path d="M9 3h6M10 3v6L4.5 19a1.5 1.5 0 0 0 1.3 2h12.4a1.5 1.5 0 0 0 1.3-2L14 9V3"/><path d="M7 15h10"/>',
about:'<circle cx="12" cy="12" r="9"/><path d="M12 11v6"/><path d="M12 7.6v.2"/>',
news:'<path d="M6 3h9l4 4v14H6z"/><path d="M15 3v4h4M9 11h7M9 15h7"/>'};
const { chromium } = require('playwright');
const path = require('path'), fs = require('fs'), os = require('os'), { execFileSync } = require('child_process');
const out = path.join(__dirname, '..', 'SpicyLootRolls', 'Media', 'Icons');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'slr-icons-'));
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 64, height: 64 }, deviceScaleFactor: 1 });
  for (const [k, d] of Object.entries(I)) {
    await p.setContent(`<html><body style="margin:0;background:transparent"><svg width="64" height="64" viewBox="0 0 24 24" style="display:block;fill:none;stroke:#fff;stroke-width:2;stroke-linecap:round;stroke-linejoin:round">${d}</svg></body></html>`);
    await p.screenshot({ path: path.join(tmp, k + '.png'), omitBackground: true, clip: { x: 0, y: 0, width: 64, height: 64 } });
  }
  await b.close();
  // PNG -> TGA (white, keeping the alpha), which WoW reads
  execFileSync('python3', ['-c', `
import glob, os, sys
from PIL import Image
src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
for f in glob.glob(os.path.join(src, '*.png')):
    a = Image.open(f).convert('RGBA').split()[3]
    im = Image.new('RGBA', a.size, (255, 255, 255, 0)); im.putalpha(a)
    im.save(os.path.join(dst, os.path.basename(f)[:-4] + '.tga'))
`, tmp, out], { stdio: 'inherit' });
  console.log('Icons written to', out);
})();
