// Realistic architectural 3D scene (walls with door/window openings, furniture, shadows, fire + smoke).
// Needs internet once to load three.js + OrbitControls from CDNs.
const String threeHtml = r'''
<!DOCTYPE html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<style>
html,body{margin:0;overflow:hidden;background:#0a0d14;font-family:sans-serif}canvas{display:block}
#hud{position:absolute;top:8px;right:8px;display:flex;gap:6px}
#hud button{background:rgba(15,23,42,.8);color:#e2e8f0;border:1px solid rgba(255,255,255,.2);border-radius:14px;padding:5px 10px;font-size:11px}
</style>
<script src="https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/three@0.128.0/examples/js/controls/OrbitControls.js"></script>
</head><body>
<div id="hud"><button id="cut">Cutaway: off</button><button id="reset">Reset view</button></div>
<script>
let scene, cam, ren, ctl, st, wallsG, floors = {}, info = {}, fx = {}, humanAvatars = {}, flow = [], curve = null, route = null, marker = null, beam = null;
let cut = false, lastZ = {}, lastP = [], lastD = false;
const H = 2.8, T = 0.22;
const M = (c, r) => new THREE.MeshStandardMaterial({color: c, roughness: r == null ? 0.85 : r});
const mat = {
  wall: M(0xe5e7eb), glass: new THREE.MeshStandardMaterial({color: 0x7dd3fc, transparent: true, opacity: 0.25, roughness: 0.1}),
  desk: M(0xa16207, 0.6), dark: M(0x1f2937), chair: M(0x334155), metal: M(0x9ca3af, 0.4),
  sofa: M(0x475569), plant: M(0x15803d), led: new THREE.MeshBasicMaterial({color: 0x22c55e}),
  screen: new THREE.MeshBasicMaterial({color: 0x38bdf8})
};
const FLOOR = {office: 0x94a3b8, lab: 0x64748b, hall: 0xd1d5db, exit: 0x6ee7b7, lobby: 0xd6c7a1};
const dot = (() => {
  const c = document.createElement('canvas'); c.width = c.height = 64;
  const g = c.getContext('2d'), gr = g.createRadialGradient(32, 32, 0, 32, 32, 32);
  gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = gr; g.fillRect(0, 0, 64, 64); return new THREE.CanvasTexture(c);
})();

function box(p, w, h, d, x, y, z, m, sh) {
  const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m);
  o.position.set(x, y, z); o.castShadow = sh !== false; o.receiveShadow = true; p.add(o); return o;
}
function tex(text, fg, bg, w, h, fs) {
  const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d');
  if (bg) { g.fillStyle = bg; g.fillRect(0, 0, w, h); }
  g.fillStyle = fg; g.font = 'bold ' + fs + 'px sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle';
  g.fillText(text, w / 2, h / 2 + 2); return new THREE.CanvasTexture(c);
}

function init() {
  scene = new THREE.Scene(); scene.background = new THREE.Color(0x0a0d14); scene.fog = new THREE.Fog(0x0a0d14, 70, 160);
  cam = new THREE.PerspectiveCamera(42, innerWidth / innerHeight, 0.5, 400);
  ren = new THREE.WebGLRenderer({antialias: true});
  ren.setPixelRatio(Math.min(devicePixelRatio, 2)); ren.setSize(innerWidth, innerHeight);
  ren.shadowMap.enabled = true; ren.shadowMap.type = THREE.PCFSoftShadowMap;
  ren.toneMapping = THREE.ACESFilmicToneMapping; ren.toneMappingExposure = 1.15;
  document.body.appendChild(ren.domElement);
  ctl = new THREE.OrbitControls(cam, ren.domElement);
  ctl.enableDamping = true; ctl.dampingFactor = 0.07; ctl.maxPolarAngle = 1.45; ctl.minDistance = 8; ctl.maxDistance = 80;
  resetView();
  scene.add(new THREE.HemisphereLight(0xdbeafe, 0x1e293b, 0.7));
  const sun = new THREE.DirectionalLight(0xffffff, 1.1); sun.position.set(25, 45, 20); sun.castShadow = true;
  sun.shadow.mapSize.set(1024, 1024);
  Object.assign(sun.shadow.camera, {left: -28, right: 28, top: 28, bottom: -28, near: 5, far: 120}); sun.shadow.bias = -0.0006;
  scene.add(sun);
  const ground = new THREE.Mesh(new THREE.PlaneGeometry(300, 300), M(0x111827)); ground.rotation.x = -Math.PI / 2; ground.position.y = -0.31; ground.receiveShadow = true;
  scene.add(ground);
  document.getElementById('cut').onclick = e => { cut = !cut; if (wallsG) wallsG.scale.y = cut ? 0.4 : 1; e.target.textContent = 'Cutaway: ' + (cut ? 'on' : 'off'); };
  document.getElementById('reset').onclick = resetView;
  addEventListener('resize', () => { cam.aspect = innerWidth / innerHeight; cam.updateProjectionMatrix(); ren.setSize(innerWidth, innerHeight); });
  animate();
}
function resetView() { cam.position.set(24, 30, 34); ctl.target.set(0, 0, 0); ctl.update(); }

function wall(r, side) {
  const ns = side === 'n' || side === 's', L = ns ? r.w : r.d;
  const off = side === 'n' ? -r.d / 2 : side === 's' ? r.d / 2 : side === 'w' ? -r.w / 2 : r.w / 2;
  const ops = (r.doors || []).filter(o => o.wall === side).map(o => ({at: o.at, w: o.w, t: 'd'}))
    .concat((r.windows || []).filter(o => o.wall === side).map(o => ({at: o.at, w: o.w, t: 'w'}))).sort((a, b) => a.at - b.at);
  const seg = (a, b, y0, y1, m) => {
    const len = b - a; if (len < 0.01) return;
    const c = (a + b) / 2, h = y1 - y0, y = (y0 + y1) / 2, mm = m || mat.wall;
    if (ns) box(wallsG, len, h, T, r.x + c, y, r.z + off, mm, mm !== mat.glass);
    else box(wallsG, T, h, len, r.x + off, y, r.z + c, mm, mm !== mat.glass);
  };
  let cur = -L / 2;
  ops.forEach(o => {
    const a = o.at - o.w / 2, b = o.at + o.w / 2; seg(cur, a, 0, H);
    if (o.t === 'd') seg(a, b, 2.1, H); else { seg(a, b, 0, 0.9); seg(a, b, 2.1, H); seg(a, b, 0.9, 2.1, mat.glass); }
    cur = b;
  });
  seg(cur, L / 2, 0, H);
}

function props(r) {
  const p = st;
  if (r.type === 'office') for (let j = 0; j < 2; j++) for (let i = 0; i < 3; i++) {
    const x = r.x - 4 + i * 4, z = r.z - 0.5 + j * 3.2;
    box(p, 1.6, 0.06, 0.8, x, 0.74, z, mat.desk); box(p, 0.06, 0.72, 0.8, x - 0.75, 0.37, z, mat.desk); box(p, 0.06, 0.72, 0.8, x + 0.75, 0.37, z, mat.desk);
    box(p, 0.55, 0.34, 0.04, x, 1.0, z - 0.2, mat.screen, false); box(p, 0.06, 0.2, 0.06, x, 0.85, z - 0.2, mat.dark, false);
    box(p, 0.45, 0.06, 0.45, x, 0.46, z + 0.85, mat.chair); box(p, 0.45, 0.5, 0.06, x, 0.75, z + 1.08, mat.chair); box(p, 0.06, 0.4, 0.06, x, 0.22, z + 0.85, mat.dark, false);
  }
  if (r.type === 'lab') for (let j = 0; j < 2; j++) for (let i = 0; i < 4; i++) {
    const x = r.x - 4.5 + i * 3, z = r.z - 1.5 + j * 3.5;
    box(p, 0.9, 2.1, 1, x, 1.05, z, mat.dark); box(p, 0.7, 0.06, 0.02, x, 1.7, z + 0.51, mat.led, false); box(p, 0.7, 0.06, 0.02, x, 1.3, z + 0.51, mat.led, false);
  }
  if (r.type === 'lobby') {
    box(p, 4, 1, 1, r.x, 0.5, r.z + 2, M(0xb45309, 0.6)); box(p, 2.6, 0.5, 0.9, r.x - 3.5, 0.25, r.z - 1, mat.sofa);
    box(p, 2.6, 0.55, 0.2, r.x - 3.5, 0.65, r.z - 1.4, mat.sofa); box(p, 0.5, 0.9, 0.5, r.x + 4.5, 0.45, r.z - 3, mat.plant);
  }
  if (r.type === 'exit') {
    for (let k = 0; k < 8; k++) box(p, 0.6, 0.3 * (k + 1), 4, r.x + 2 + k * 0.6, 0.15 * (k + 1), r.z - 1, mat.metal);
    const s = new THREE.Mesh(new THREE.PlaneGeometry(1.4, 0.45), new THREE.MeshBasicMaterial({map: tex('EXIT', '#ffffff', '#16a34a', 128, 40, 26)}));
    s.position.set(r.x, 2.45, r.z + r.d / 2 + 0.14); p.add(s);
  }
}

function buildRoom(r) {
  info[r.id] = r;
  const fm = M(FLOOR[r.type] || 0x94a3b8, 0.5); fm.userData.base = FLOOR[r.type] || 0x94a3b8;
  floors[r.id] = box(st, r.w, 0.06, r.d, r.x, 0.03, r.z, fm, false);
  (r.walls || ['n', 's', 'e', 'w']).forEach(s => wall(r, s));
  props(r);
  if (r.type !== 'hall') {
    const sp = new THREE.Sprite(new THREE.SpriteMaterial({map: tex(r.name || r.id, '#ffffff', 'rgba(15,23,42,0.75)', 256, 64, 26), depthTest: false}));
    sp.scale.set(5, 1.25, 1); sp.position.set(r.x, 3.7, r.z); st.add(sp);
  }
}

window.setBuilding = b => {
  if (st) { scene.remove(st); st.traverse(o => o.geometry && o.geometry.dispose()); }
  Object.values(humanAvatars).forEach(ha => { scene.remove(ha.g); ha.g.traverse(o => o.geometry && o.geometry.dispose()); });
  humanAvatars = {};
  st = new THREE.Group(); scene.add(st); wallsG = new THREE.Group(); st.add(wallsG); floors = {}; info = {};
  const f = b.floors[0], S = f.size || [38, 24];
  box(st, S[0], 0.3, S[1], 0, -0.15, 0, M(0x9ca3af), false).receiveShadow = true;
  f.mesh_data.rooms.forEach(buildRoom);
  wallsG.scale.y = cut ? 0.4 : 1; window.update(lastZ, lastP, lastD);
};

function createHumanAvatar(r, count, dist) {
  const g = new THREE.Group(); g.position.set(r.x, 0, r.z);
  const matHead = M(0x38bdf8, 0.3), matBody = M(0x0284c7, 0.4), matLegs = M(0x1e293b, 0.5);
  const numToDraw = Math.min(count || 1, 3);
  for (let i = 0; i < numToDraw; i++) {
    const ox = (i - (numToDraw - 1) / 2) * 0.9, bodyG = new THREE.Group(); bodyG.position.set(ox, 0, 0);
    const head = new THREE.Mesh(new THREE.SphereGeometry(0.22, 16, 16), matHead); head.position.set(0, 1.55, 0); head.castShadow = true; bodyG.add(head);
    const body = new THREE.Mesh(new THREE.CylinderGeometry(0.25, 0.2, 0.65, 12), matBody); body.position.set(0, 1.05, 0); body.castShadow = true; bodyG.add(body);
    const legL = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.08, 0.65, 8), matLegs); legL.position.set(-0.1, 0.35, 0); legL.castShadow = true; bodyG.add(legL);
    const legR = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.08, 0.65, 8), matLegs); legR.position.set(0.1, 0.35, 0); legR.castShadow = true; bodyG.add(legR);
    g.add(bodyG);
  }
  const radar = new THREE.Mesh(new THREE.RingGeometry(0.8, 1.3, 32), new THREE.MeshBasicMaterial({color: 0x06b6d4, side: THREE.DoubleSide, transparent: true, opacity: 0.6}));
  radar.rotation.x = -Math.PI / 2; radar.position.y = 0.08; g.add(radar);
  const badgeText = (count > 1 ? count + ' PEOPLE' : 'PERSON DETECTED') + '\n' + (dist ? (dist / 100).toFixed(1) + 'm (HLK-LD2410C)' : 'Radar active');
  const badge = new THREE.Sprite(new THREE.SpriteMaterial({map: tex(badgeText, '#ffffff', 'rgba(14,116,144,0.92)', 256, 80, 20), depthTest: false}));
  badge.scale.set(4, 1.25, 1); badge.position.set(0, 2.35, 0); g.add(badge);
  return {g: g, radar: radar, count: count, dist: dist};
}

function updateHumans(zones) {
  Object.keys(info).forEach(id => {
    const r = info[id], z = zones[id];
    const hasHuman = z && (z.human === true || (z.count && z.count > 0));
    const count = z ? (z.count || (z.human ? 1 : 0)) : 0;
    const dist = z ? (z.dist || 0) : 0;
    if (hasHuman) {
      if (!humanAvatars[id]) {
        const ha = createHumanAvatar(r, count, dist); scene.add(ha.g); humanAvatars[id] = ha;
      } else if (humanAvatars[id].count !== count || humanAvatars[id].dist !== dist) {
        scene.remove(humanAvatars[id].g); humanAvatars[id].g.traverse(o => o.geometry && o.geometry.dispose());
        const ha = createHumanAvatar(r, count, dist); scene.add(ha.g); humanAvatars[id] = ha;
      }
    } else if (humanAvatars[id]) {
      scene.remove(humanAvatars[id].g); humanAvatars[id].g.traverse(o => o.geometry && o.geometry.dispose()); delete humanAvatars[id];
    }
  });
}

function makeP(n, size, color, add, rx, rz, top) {
  const geo = new THREE.BufferGeometry(), a = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) { a[i * 3] = (Math.random() - 0.5) * rx; a[i * 3 + 1] = Math.random() * top; a[i * 3 + 2] = (Math.random() - 0.5) * rz; }
  geo.setAttribute('position', new THREE.BufferAttribute(a, 3));
  const p = new THREE.Points(geo, new THREE.PointsMaterial({map: dot, size: size, color: color, transparent: true, opacity: add ? 0.9 : 0.45, depthWrite: false, blending: add ? THREE.AdditiveBlending : THREE.NormalBlending}));
  p.userData = {top: top, speed: add ? 0.04 : 0.02}; return p;
}
function setFx(id, lv) {
  const cur = fx[id]; if (cur && cur.lv === lv) return;
  if (cur) { scene.remove(cur.g); cur.g.traverse(o => o.geometry && o.geometry.dispose()); delete fx[id]; }
  if (!lv || !info[id]) return;
  const r = info[id], g = new THREE.Group(); g.position.set(r.x, 0, r.z);
  const rx = Math.min(r.w - 2, 8), rz = Math.min(r.d - 2, 6);
  g.add(makeP(40, 2.4, 0x4b5563, false, rx, rz, 3.4));
  if (lv === 2) { g.add(makeP(70, 1.2, 0xff5a00, true, rx, rz, 1.7)); const L = new THREE.PointLight(0xff4a1a, 2, 14); L.position.y = 1.5; g.add(L); }
  scene.add(g); fx[id] = {g: g, lv: lv};
}

window.update = (zones, path, dg) => {
  lastZ = zones; lastP = path; lastD = dg;
  Object.keys(floors).forEach(id => {
    const m = floors[id].material, z = zones[id];
    if (z && z.flame) { m.color.setHex(0x7f1d1d); m.emissive.setHex(0x450a0a); setFx(id, 2); }
    else if (z && z.smoke > 100) { m.color.setHex(0x92400e); m.emissive.setHex(0x1c0f02); setFx(id, 1); }
    else { m.color.setHex(m.userData.base); m.emissive.setHex(0x000000); setFx(id, 0); }
  });
  updateHumans(zones);
  if (route) { scene.remove(route); route.geometry.dispose(); route = null; }
  flow.forEach(s => scene.remove(s)); flow = []; curve = null;
  if (marker) { scene.remove(marker); marker = null; }
  if (beam) { scene.remove(beam); beam = null; }
  if (path.length > 1) {
    const col = dg ? 0xf97316 : 0x22c55e, v = path.map(p => new THREE.Vector3(p[0], 0.22, p[2]));
    curve = new THREE.CatmullRomCurve3(v, false, 'catmullrom', 0);
    route = new THREE.Mesh(new THREE.TubeGeometry(curve, 64, 0.14, 8, false), new THREE.MeshBasicMaterial({color: col, transparent: true, opacity: 0.75}));
    scene.add(route);
    for (let i = 0; i < 8; i++) { const s = new THREE.Mesh(new THREE.SphereGeometry(0.26, 12, 12), new THREE.MeshBasicMaterial({color: 0xffffff})); s.userData.o = i / 8; scene.add(s); flow.push(s); }
    marker = new THREE.Mesh(new THREE.ConeGeometry(0.45, 1.1, 12), new THREE.MeshBasicMaterial({color: 0xfbbf24}));
    marker.rotation.x = Math.PI; marker.position.set(v[0].x, 1.9, v[0].z); scene.add(marker);
    const e = v[v.length - 1];
    beam = new THREE.Mesh(new THREE.CylinderGeometry(0.5, 0.5, 3.2, 16, 1, true), new THREE.MeshBasicMaterial({color: col, transparent: true, opacity: 0.3, side: THREE.DoubleSide}));
    beam.position.set(e.x, 1.6, e.z); scene.add(beam);
  }
};

function animate() {
  requestAnimationFrame(animate); ctl.update();
  const t = Date.now() / 1000;
  Object.values(humanAvatars).forEach(ha => {
    if (ha.radar) {
      const s = 1 + Math.sin(t * 4) * 0.2;
      ha.radar.scale.set(s, s, 1);
      ha.radar.material.opacity = 0.4 + Math.cos(t * 4) * 0.2;
    }
  });
  Object.values(fx).forEach(f => f.g.children.forEach(o => {
    if (o.isPoints) { const a = o.geometry.attributes.position.array; for (let i = 1; i < a.length; i += 3) { a[i] += o.userData.speed; if (a[i] > o.userData.top) a[i] = 0.1; } o.geometry.attributes.position.needsUpdate = true; }
    else if (o.isLight) o.intensity = 1.6 + Math.random() * 1.2;
  }));
  if (curve) flow.forEach(s => { s.userData.o = (s.userData.o + 0.004) % 1; s.position.copy(curve.getPoint(s.userData.o)); });
  if (marker) marker.position.y = 1.9 + Math.sin(t * 3) * 0.2;
  ren.render(scene, cam);
}
init();
</script></body></html>
''';
