// Draws the medals, trophies and the two shields in Settings: node art/medals.js (needs Playwright and Inter)
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const IMG = path.join(__dirname, '../web/img'), data = n => 'data:image/webp;base64,' + fs.readFileSync(path.join(IMG, n + '.webp')).toString('base64');
const tint = (n, c, x, y, s) => `<foreignObject x="${x}" y="${y}" width="${s}" height="${s}"><div xmlns="http://www.w3.org/1999/xhtml" style="width:${s}px;height:${s}px;background:${c};-webkit-mask:url(${data(n)}) center/contain no-repeat"></div></foreignObject>`;
const FONT = 'font-family="Inter Display,Inter" font-weight="800" text-anchor="middle"';
// a closed line with eight rounded points and a shallow hollow between them
const seal = (r, c = 126) => { const P = []; for (let i = 0; i < 360; i++) { const a = i * Math.PI / 180, k = 1 - .052 * (1 - Math.cos(8 * (a + Math.PI / 8))) + .012 * Math.cos(16 * (a + Math.PI / 8)); P.push([c + Math.cos(a) * r * k, c + Math.sin(a) * r * k]); } return 'M' + P.map(p => p.map(v => v.toFixed(2)).join(' ')).join('L') + 'Z'; };
const month = (top, unit, a, b, ink) => {
  const s = top.length > 2 ? 76 : 86;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="252" height="252"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient></defs>
  <path d="${seal(110)}" fill="#fff"/><path d="${seal(104)}" fill="url(#g)"/><path d="${seal(91)}" fill="none" stroke="${ink}" stroke-width="3.2"/>
  ${tint('g-flame', ink, 112, 46, 28)}
  <text x="126" y="${126 + s * .36}" ${FONT} font-size="${s}" letter-spacing="-3" fill="${ink}" stroke="${ink}" stroke-width="13" stroke-linejoin="round">${top}</text>
  <text x="126" y="${126 + s * .36}" ${FONT} font-size="${s}" letter-spacing="-3" fill="${a}">${top}</text>
  <text x="126" y="188" ${FONT} font-size="17" letter-spacing="1" fill="${ink}">${unit}</text></svg>`; };
const HEX = 'M126 14 L222 68 Q225 70 225 74 L225 178 Q225 182 222 184 L130 237 Q126 239 122 237 L30 184 Q27 182 27 178 L27 74 Q27 70 30 68 L122 15 Q126 13 126 14Z';
const hex = (n, [a, b], word) => { const s = n.length > 3 ? 50 : n.length > 2 ? 62 : 70;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="252" height="252"><defs><linearGradient id="o" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FF5A1F"/><stop offset=".55" stop-color="#F2440C"/><stop offset="1" stop-color="#B5320B"/></linearGradient><radialGradient id="d" cx=".5" cy=".28" r=".75"><stop offset="0" stop-color="${a}"/><stop offset="1" stop-color="${b}"/></radialGradient><linearGradient id="w" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#D5D8DA"/></linearGradient></defs>
  <path d="${HEX}" fill="url(#o)"/><path d="${HEX}" fill="url(#d)" transform="translate(126 126) scale(.84) translate(-126 -126)"/>
  ${tint('g-flame', '#F2440C', 112, 42, 28)}
  <text x="126" y="${128 + s * .36}" ${FONT} font-size="${s}" letter-spacing="-1.5" fill="url(#w)">${n}</text>
  ${word ? `<text x="126" y="186" ${FONT} font-size="17" letter-spacing="1" fill="#D5D8DA">${word}</text>` : ''}</svg>`; };
// 35.3 wide and 39.7 high in a square of 45
const SHIELD = 'M34 21 H212 Q226 21 226 35 V176 Q226 184 219 188 L132 237 Q123 242 114 237 L27 188 Q20 184 20 176 V35 Q20 21 34 21Z';
const shield = ([a, b], mark) => `<svg xmlns="http://www.w3.org/2000/svg" width="252" height="252"><defs><linearGradient id="o" x1="0" y1="0" x2=".3" y2="1"><stop offset="0" stop-color="${a}"/><stop offset=".5" stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient></defs>
  <g transform="translate(126 126) scale(.96) translate(-123 -131)"><path d="${SHIELD}" fill="none" stroke="url(#o)" stroke-width="13"/>${mark}</g></svg>`;
const navy = ['#22386E', '#0E1834'], green = ['#1E5C50', '#0A2420'], dark = ['#3A3D42', '#131416'], wine = ['#6E2436', '#2A0D16'];
// three rounds behind each other, the front one with a beat in it
const rings = `<svg xmlns="http://www.w3.org/2000/svg" width="252" height="252"><defs><mask id="a"><rect width="252" height="252" fill="#fff"/><circle cx="127" cy="125" r="91" fill="#000"/></mask><mask id="b"><rect width="252" height="252" fill="#fff"/><circle cx="162" cy="160" r="93" fill="#000"/></mask></defs><g fill="none" stroke="#fff" stroke-width="15" stroke-linecap="round" stroke-linejoin="round"><circle cx="92" cy="90" r="76" mask="url(#a)"/><circle cx="127" cy="125" r="76" mask="url(#b)"/><circle cx="162" cy="160" r="76"/><path d="M124 163 L142 163 L155 136 L171 186 L183 163 L199 163"/></g></svg>`;
const OUT = {
  'g-rings': rings,
  'e-c400': month('400', 'MINUTES', '#3AD0C6', '#25B5AC', '#0E2F3C'), 'e-c50': month('50', 'MILES', '#FF7A3D', '#F0520F', '#3A1206'), 'e-c80': month('80', 'KM', '#FF7A3D', '#F0520F', '#3A1206'),
  'e-c10k': month('10K', 'FEET UP', '#6C9BFF', '#3E6FE0', '#0F1E4A'), 'e-c3k': month('3K', 'METERS UP', '#6C9BFF', '#3E6FE0', '#0F1E4A'), 'e-c12': month('12', 'DAYS', '#A6DB4E', '#7DBB25', '#1E3408'),
  'g-shield-race': shield(['#F2501C', '#8E2A0C'], tint('g-flag-on', '#F2501C', 70, 66, 110)), 'g-shield-plan': shield(['#4BD3B8', '#1C7A68'], tint('g-path', '#4BD3B8', 68, 66, 112))
};
for (const [n, c] of [[1, dark], [10, dark], [25, navy], [50, green], [75, navy], [100, green], [150, green], [200, navy], [250, wine], [300, dark], [400, navy], [500, green], [750, wine], [1000, dark]]) OUT['e-t' + n] = hex('' + n, c, n === 1 ? 'FIRST' : '');
for (const [n, c] of [[100, green], [250, navy], [500, wine], [1000, dark]]) OUT['e-s' + n] = hex('' + n, c, 'TOTAL');
for (const [k, n, c] of [['5k', '5K', wine], ['10k', '10K', navy], ['15k', '15K', green], ['half', 'HALF', dark], ['full', 'FULL', dark]]) OUT['e-t' + k] = hex(n, c, 'FIRST');
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 252, height: 252 } }), dir = process.argv[2] || IMG;
  for (const [n, s] of Object.entries(OUT)) {
    if (!fs.existsSync(path.join(IMG, n + '.webp')) && !n.startsWith('g-')) { console.log('not used: ' + n); continue; }
    await p.setContent(`<body style="margin:0;background:transparent">${s}`); await p.waitForTimeout(30);
    const f = path.join(dir, n + '.png'); await p.screenshot({ path: f, omitBackground: true });
    execFileSync('python3', ['-c', 'import sys;from PIL import Image;f=sys.argv[1];Image.open(f).save(f[:-3]+"webp",quality=92,method=6)', f]); fs.unlinkSync(f);
  }
  await b.close();
})();
