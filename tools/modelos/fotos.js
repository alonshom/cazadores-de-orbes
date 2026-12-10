// Saca fotos de los modelos con el visor.
// Uso: node fotos.js <carpeta_node_modules_padre> <carpeta_modelos(out)> <carpeta_fotos> <trabajos.json>
const http = require('http'), fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const [NM, OUT, SHOTS, JOBS] = process.argv.slice(2);
const VISOR = path.join(__dirname, 'visor.html');
const types = { '.js': 'text/javascript', '.html': 'text/html', '.glb': 'model/gltf-binary', '.png': 'image/png' };
const srv = http.createServer((req, res) => {
  const u = decodeURIComponent(req.url.split('?')[0]);
  let f = u === '/' ? VISOR : u.startsWith('/out/') ? path.join(OUT, u.slice(5)) : u.startsWith('/node_modules/') ? path.join(NM, u) : null;
  if (!f || !fs.existsSync(f)) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'Content-Type': types[path.extname(f)] || 'application/octet-stream' });
  fs.createReadStream(f).pipe(res);
}).listen(0, async () => {
  const port = srv.address().port;
  const jobs = JSON.parse(fs.readFileSync(JOBS, 'utf8'));
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  fs.mkdirSync(SHOTS, { recursive: true });
  for (const j of jobs) {
    const page = await browser.newPage({ viewport: { width: j.w || 900, height: j.h || 700 } });
    page.on('console', m => { if (m.type() === 'error') console.log('console:', m.text()); });
    page.on('pageerror', e => console.log('pageerror:', e.message));
    await page.goto(`http://localhost:${port}/?m=${j.m}&w=${j.w || 900}&h=${j.h || 700}${j.spin ? '&spin=1' : ''}${j.y ? '&y=' + j.y : ''}`);
    await page.waitForFunction(() => window.ready === true, null, { timeout: 20000 });
    const frames = j.frames || 1;
    for (let i = 0; i < frames; i++) {
      const t = (j.t0 || 0) + i * (j.dt || 0.05);
      await page.evaluate(([a, t, c, d, ty]) => window.pose(a, t, c, d, ty), [j.anim || 'quieto', t, j.cam, j.dist, j.ty]);
      const name = frames > 1 ? `${j.name}_${String(i).padStart(3, '0')}.png` : `${j.name}.png`;
      await page.locator('canvas').screenshot({ path: path.join(SHOTS, name) });
    }
    await page.close();
  }
  await browser.close(); srv.close();
});
