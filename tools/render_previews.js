// Renders the procedural models with three.js in headless Chromium.
// usage: NODE_PATH=<dir with three>/node_modules node tools/render_previews.js models.json texdir outdir size
const fs = require('fs'), path = require('path'), http = require('http');
const { chromium } = require('playwright');
const [, , modelsFile, texDir, outDir, sizeArg] = process.argv;
const size = +(sizeArg || 128);
const three = path.join(path.dirname(require.resolve('three')), '..');

// part: [model, position, euler degrees (x,y,z), scale]
const module_ = (k, wings, extra = []) => {
  const p = k === 'sarh' ? [[0, 4.2, 1.2], [0, -4.2, 1.2]] : [[5, 3.6, 3], [5, -3.6, 3]];
  const parts = [[k]];
  p.forEach((q, i) => {
    const s = i ? -1 : 1;
    parts.push([k + '_wing', q, [i ? 180 : 0, 0, wings ? 0 : 88 * s]]);
  });
  if (k === 'tvir') parts.push(['tvir_eye', [25.5, 0, .4], [0, 0, 0]]);
  return parts.concat(extra);
};
// launcher head with rockets, pitched up by p degrees
const headed = ([, p], at) => {
  const a = -p * Math.PI / 180;
  const turn = ([x, y, z]) => [at[0] + x * Math.cos(a) - z * Math.sin(a), at[1] + y, at[2] + x * Math.sin(a) + z * Math.cos(a)];
  return [['launcher_head', at, [0, p, 0]], ...[[9, 9], [-9, 9], [9, -9], [-9, -9]].map(([y, z]) => [z > 0 ? 'rocket_arh' : 'rocket_ir', turn([8, y, z]), [0, p, 0]])];
};
const bomb = [['band', [-13.25, 0, -13.3]], ['band', [11.25, 0, -13.3]], ['#bomb', [0, 0, -13.3]]];
const scenes = {
  ent_jack_gmod_ezcagm_gnss: module_('gnss', true),
  ent_jack_gmod_ezcagm_tvir: module_('tvir', true),
  ent_jack_gmod_ezcagm_sarh: module_('sarh', true),
  ent_jack_gmod_ezrocketmotor_he: [['motor_he']],
  ent_jack_gmod_ezramjet: [['ramjet']],
  ent_jack_gmod_ezpistonengine: [['piston'], ['piston_prop', [-21.5, 0, 8], [15, 0, 0]]],
  ent_jack_gmod_ezturbojet: [['turbojet'], ['turbojet_fan', [15.5, 0, 1.2]]],
  ent_jack_gmod_ezrocketlauncher: [['launcher_base'], ...headed([0, -30, 0], [0, 0, 48])],
  ent_jack_gmod_ezrocketlauncher_v: [['launcher_v'], ...[[1, 1], [1, -1], [-1, 1], [-1, -1]].map(([x, y]) => ['rocket_sarh', [8.3 * x, 8.3 * y, 9], [0, -90, 0]])],
  ent_jack_gmod_ezcagmlauncher: [['ramp_base'], ['ramp_rail', [0, 0, 14], [0, -20, 0]]],
  wep_jack_gmod_ezmanpad: [['manpad_body'], ['manpad_tube'], ['manpad_nose'], ['manpad_trigger', [8.7, 0, -5.9]], ['manpad_battery', [18.5, 0, -6.4]]],
  ent_jack_gmod_ezphasedradar: [['phased_station']],
  ent_jack_gmod_ezphasedterminal: [['phased_terminal']],
  ent_jack_gmod_ezgnssterminal: [['terminal']],
  ent_jack_gmod_ezsarhradar: [['radar'], ['radar_head', [-4, 0, 24], [0, 0, -25]]],
  ent_jack_gmod_ezrwr: [['rwr']],
  ent_jack_gmod_ezcmlauncher: [['launcher']],
  ent_jack_gmod_ezcagm_laser: [['laser'], ['laser_wing', [5, 3.6, 3]], ['laser_wing', [5, -3.6, 3], [180, 0, 0]]],
  ent_jack_gmod_ezherocket_sarh: [['rocket_sarh']],
  ent_jack_gmod_ezherocket_arh: [['rocket_arh']],
  ent_jack_gmod_ezherocket_ir: [['rocket_ir']],
  ent_jack_gmod_ezirterminal: [['ir_terminal'], ['ir_head', [-4, 0, 24], [0, 0, -25]]],
  ent_jack_gmod_eztvterminal: [['tv_terminal']],
  ent_jack_gmod_ezircm: [['ircm'], ['ircm_lamp', [0, 0, .1]]],
  ent_jack_gmod_ezirsmoke: [['smoke', [0, 0, 0], [0, 0, 90]]],
  ent_jack_gmod_ezlaserdesignator: [['designator']],
  sheet_mounted_piston: [['piston'], ['piston_prop', [-21.5, 0, 8]], ['band', [-8, 0, -13.3]], ['band', [6, 0, -13.3]], ['#bomb', [0, 0, -13.3]]],
  sheet_mounted_ramjet: [['ramjet'], ['band', [-8, 0, -13.3]], ['band', [6, 0, -13.3]], ['#bomb', [0, 0, -13.3]]],
  sheet_folded: module_('gnss', false),
  sheet_mounted_gnss: module_('gnss', true, bomb),
  sheet_mounted_tvir: module_('tvir', true, bomb),
  sheet_mounted_sarh: module_('sarh', true, bomb.concat([['motor_he', [-34.4, 0, 0], [0, 90, 0]]])),
};
const html = `<canvas id=c></canvas><script type="importmap">{"imports":{"three":"/three/build/three.module.js"}}</script>
<script type=module>
import * as T from 'three';
const models = await (await fetch('/models.json')).json();
const size = ${size};
const r = new T.WebGLRenderer({canvas: c, alpha: true, antialias: true, preserveDrawingBuffer: true});
r.setSize(size, size); r.setClearColor(0, 0);
const loader = new T.TextureLoader(), mats = {};
for (const n of new Set(Object.values(models).flatMap(m => Object.keys(m)))) {
  const t = await loader.loadAsync('/tex/' + n + '.png');
  t.wrapS = t.wrapT = T.RepeatWrapping; t.flipY = false; t.colorSpace = T.SRGBColorSpace; t.anisotropy = 8;
  const shiny = n.startsWith('glass') ? .15 : n === 'metal_bare' ? .4 : .75;
  // stored clockwise = back faces for GL: a hole here means wrong winding in game terms
  mats[n] = new T.MeshStandardMaterial({map: t, side: T.BackSide, roughness: shiny, metalness: n.startsWith('metal') ? .35 : 0});
  mats[n].onBeforeCompile = s => { s.fragmentShader = s.fragmentShader.replace('float faceDirection = gl_FrontFacing ? 1.0 : - 1.0;', 'float faceDirection = 1.0;'); };
  mats[n].shadowSide = T.DoubleSide;
}
const geo = {};
function build(name) {
  const g = new T.Group();
  if (name === '#bomb') {
    const m = new T.MeshStandardMaterial({color: 0x3d4630, roughness: .8});
    const pts = [[-75, 4], [-60, 7], [-30, 8.2], [45, 8.2], [62, 6], [75, 1], [76, 0]].map(p => new T.Vector2(p[1], p[0]));
    const l = new T.Mesh(new T.LatheGeometry(pts, 32), m); l.rotation.z = -Math.PI / 2; g.add(l); return g;
  }
  for (const [mat, d] of Object.entries(models[name])) {
    const b = new T.BufferGeometry();
    b.setAttribute('position', new T.Float32BufferAttribute(d.pos, 3));
    b.setAttribute('normal', new T.Float32BufferAttribute(d.nrm, 3));
    b.setAttribute('uv', new T.Float32BufferAttribute(d.uv, 2));
    g.add(new T.Mesh(b, mats[mat]));
  }
  return g;
}
window.shoot = (parts, dir, ss) => {
  const s = new T.Scene();
  s.add(new T.HemisphereLight(0xffffff, 0x777066, 2.2));
  const k = new T.DirectionalLight(0xffffff, 3); k.position.set(4, -5, 9); s.add(k);
  const f = new T.DirectionalLight(0xbfd0ff, 1); f.position.set(-5, 4, 2); s.add(f);
  const root = new T.Group();
  for (const [n, p, e, sc] of parts) {
    const g = build(n);
    if (p) g.position.set(...p);
    if (e) { g.rotation.order = 'ZYX'; g.rotation.set(...e.map(a => a * Math.PI / 180)); }
    if (sc) g.scale.setScalar(sc);
    root.add(g);
  }
  s.add(root);
  const box = new T.Box3().setFromObject(root), ctr = box.getCenter(new T.Vector3());
  const cam = new T.OrthographicCamera(-1, 1, 1, -1, -1000, 1000);
  cam.up.set(0, 0, 1); cam.position.copy(ctr).add(new T.Vector3(...dir)); cam.lookAt(ctr); cam.updateMatrixWorld();
  let m = 0; const v = new T.Vector3(), inv = cam.matrixWorldInverse;
  let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9;
  root.updateMatrixWorld(true);
  root.traverse(o => { if (!o.geometry) return; const a = o.geometry.attributes.position;
    for (let i = 0; i < a.count; i++) { v.fromBufferAttribute(a, i).applyMatrix4(o.matrixWorld).applyMatrix4(inv);
      x0 = Math.min(x0, v.x); x1 = Math.max(x1, v.x); y0 = Math.min(y0, v.y); y1 = Math.max(y1, v.y); } });
  m = Math.max(x1 - x0, y1 - y0) / 2 * 1.06; const cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
  cam.left = cx - m; cam.right = cx + m; cam.bottom = cy - m; cam.top = cy + m; cam.updateProjectionMatrix();
  r.render(s, cam);
  return c.toDataURL('image/png');
};
window.ready = true;
</script>`;
(async () => {
  const types = { '.js': 'text/javascript', '.json': 'application/json', '.png': 'image/png' };
  const srv = http.createServer((q, s) => {
    const u = q.url.split('?')[0];
    if (u === '/') { s.setHeader('content-type', 'text/html'); return s.end(html); }
    const f = u === '/models.json' ? modelsFile : u.startsWith('/three/') ? path.join(three, u.slice(7)) : path.join(texDir, path.basename(u));
    if (!fs.existsSync(f)) { s.statusCode = 404; return s.end(); }
    s.setHeader('content-type', types[path.extname(f)] || 'text/plain'); fs.createReadStream(f).pipe(s);
  }).listen(0);
  const b = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
  const pg = await b.newPage();
  pg.on('pageerror', e => console.error(e.message));
  pg.on('console', m => m.type() === 'error' && console.error(m.text()));
  await pg.goto(`http://127.0.0.1:${srv.address().port}/`);
  await pg.waitForFunction('window.ready', null, { timeout: 60000 });
  fs.mkdirSync(outDir, { recursive: true });
  for (const [name, parts] of Object.entries(scenes)) {
    if (size <= 256 && name.startsWith('sheet')) continue;
    const view = name.includes('mounted_sarh') || name.includes('herocket') ? [3, -9, 3] : [6, -5, 4.2];
    const u = await pg.evaluate(([p, d]) => window.shoot(p, d), [parts, view]);
    fs.writeFileSync(path.join(outDir, name + '.png'), Buffer.from(u.split(',')[1], 'base64'));
  }
  await b.close(); srv.close();
})();
