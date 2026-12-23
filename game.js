import * as THREE from 'three';

const canvas = document.getElementById('c');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.shadowMap.enabled = true;

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x6d8ea8);
scene.fog = new THREE.Fog(0x6d8ea8, 60, 260);

const camera = new THREE.PerspectiveCamera(65, window.innerWidth / window.innerHeight, 0.2, 400);

scene.add(new THREE.HemisphereLight(0xdbeafe, 0x334155, 1.1));
const sun = new THREE.DirectionalLight(0xffffff, 1.4);
sun.position.set(40, 80, 30);
sun.castShadow = true;
scene.add(sun);

const ground = new THREE.Mesh(
  new THREE.PlaneGeometry(600, 1200),
  new THREE.MeshStandardMaterial({ color: 0x2f4f36 })
);
ground.rotation.x = -Math.PI / 2;
scene.add(ground);

const road = new THREE.Mesh(
  new THREE.PlaneGeometry(18, 1200),
  new THREE.MeshStandardMaterial({ color: 0x26292e })
);
road.rotation.x = -Math.PI / 2;
road.position.y = 0.02;
scene.add(road);

for (let z = -580; z < 580; z += 18) {
  const line = new THREE.Mesh(
    new THREE.PlaneGeometry(0.35, 8),
    new THREE.MeshBasicMaterial({ color: 0xe2e8f0 })
  );
  line.rotation.x = -Math.PI / 2;
  line.position.set(0, 0.04, z);
  scene.add(line);
}

const bus = new THREE.Group();
const body = new THREE.Mesh(
  new THREE.BoxGeometry(3.1, 3.2, 10.5),
  new THREE.MeshStandardMaterial({ color: 0x2563eb, roughness: 0.4 })
);
body.position.y = 2.0;
body.castShadow = true;
bus.add(body);

const doorMesh = new THREE.Mesh(
  new THREE.BoxGeometry(0.25, 2.3, 1.6),
  new THREE.MeshStandardMaterial({ color: 0x93c5fd })
);
doorMesh.position.set(1.58, 1.7, 1.5);
bus.add(doorMesh);

const wheelGeo = new THREE.CylinderGeometry(0.65, 0.65, 0.45, 16);
wheelGeo.rotateZ(Math.PI / 2);
const wheelMat = new THREE.MeshStandardMaterial({ color: 0x111827 });
for (const [x, z] of [[-1.6, 3.4], [1.6, 3.4], [-1.6, -3.4], [1.6, -3.4]]) {
  const w = new THREE.Mesh(wheelGeo, wheelMat);
  w.position.set(x, 0.65, z);
  bus.add(w);
}
scene.add(bus);

const trafficZ = -140;
const lightBulb = new THREE.Mesh(
  new THREE.SphereGeometry(0.9, 16, 16),
  new THREE.MeshBasicMaterial({ color: 0x3fb950 })
);
lightBulb.position.set(10.5, 6.5, trafficZ);
scene.add(lightBulb);

let level = 1;
let money = 0;
let stopsDone = 0;
let stopsTarget = 3;
let stopZones = [];

function buildStops() {
  stopZones.forEach(z => scene.remove(z.mesh));
  stopZones = [];
  stopsDone = 0;
  stopsTarget = 2 + level;

  for (let i = 1; i <= stopsTarget; i++) {
    const z = -90 - i * 130;
    const mesh = new THREE.Mesh(
      new THREE.BoxGeometry(3.5, 0.2, 12),
      new THREE.MeshBasicMaterial({ color: 0xf59e0b, transparent: true, opacity: 0.45 })
    );
    mesh.position.set(6.5, 0.12, z);
    scene.add(mesh);
    stopZones.push({ z, done: false, mesh });
  }
  document.getElementById('stopsTotal').textContent = stopsTarget;
}
buildStops();

const traffic = [];
for (let i = 0; i < 8; i++) {
  const car = new THREE.Mesh(
    new THREE.BoxGeometry(2.2, 1.6, 4.6),
    new THREE.MeshStandardMaterial({ color: i % 2 ? 0xef4444 : 0xeab308 })
  );
  car.position.set(-4.5, 1.1, -60 - i * 95);
  scene.add(car);
  traffic.push({ mesh: car, speed: 0.28 + (i % 3) * 0.06 });
}

const keys = {};
window.addEventListener('keydown', e => {
  keys[e.code] = true;
  if (e.code === 'KeyE') toggleDoors();
  if (e.code === 'KeyC') toggleCam();
});
window.addEventListener('keyup', e => { keys[e.code] = false; });

let speed = 0;
let doorsOpen = false;
let cabinCam = true;

function toggleDoors() {
  doorsOpen = !doorsOpen;
  doorMesh.position.z = doorsOpen ? 2.6 : 1.5;
  document.getElementById('doorsBtn').textContent = `Двери: ${doorsOpen ? 'ОТКР' : 'ЗАКР'} (E)`;
}

function toggleCam() {
  cabinCam = !cabinCam;
  document.getElementById('camBtn').textContent = `Камера: ${cabinCam ? 'Кабина' : 'Внешняя'} (C)`;
}

document.getElementById('doorsBtn').onclick = toggleDoors;
document.getElementById('camBtn').onclick = toggleCam;
document.getElementById('nextLevelBtn').onclick = () => {
  level += 1;
  bus.position.set(4.5, 0, 0);
  speed = 0;
  document.getElementById('level').textContent = level;
  document.getElementById('nextLevelBtn').disabled = true;
  buildStops();
};

bus.position.set(4.5, 0, 0);

let clock = 0;
function currentLight() {
  const t = clock % 18;
  if (t < 8) return 'green';
  if (t < 11) return 'yellow';
  return 'red';
}

function loop() {
  requestAnimationFrame(loop);
  clock += 0.016;

  const accel = (keys['KeyW'] || keys['ArrowUp']) ? 0.025 : 0;
  const reverse = (keys['KeyS'] || keys['ArrowDown']) ? -0.02 : 0;
  const brake = keys['Space'] ? 0.06 : 0;

  if (!doorsOpen) {
    speed += accel + reverse;
  }
  if (brake > 0) speed *= (1 - brake);
  speed *= 0.985;
  speed = Math.max(-0.35, Math.min(1.15 + level * 0.06, speed));

  const steer = ((keys['KeyA'] || keys['ArrowLeft']) ? 1 : 0) - ((keys['KeyD'] || keys['ArrowRight']) ? 1 : 0);
  bus.rotation.y += steer * 0.015 * Math.sign(speed || 0.1);

  bus.position.x -= Math.sin(bus.rotation.y) * speed;
  bus.position.z -= Math.cos(bus.rotation.y) * speed;
  bus.position.x = Math.max(-7.5, Math.min(7.5, bus.position.x));

  const light = currentLight();
  const lightEl = document.getElementById('light');
  lightEl.className = light;
  lightEl.textContent = light === 'green' ? 'ЗЕЛЁНЫЙ' : light === 'yellow' ? 'ЖЁЛТЫЙ' : 'КРАСНЫЙ';
  lightBulb.material.color.setHex(light === 'green' ? 0x3fb950 : light === 'yellow' ? 0xd29922 : 0xf85149);

  if (light === 'red' && Math.abs(bus.position.z - trafficZ) < 2.2 && Math.abs(speed) > 0.25) {
    money = Math.max(0, money - 50);
    document.getElementById('msg').textContent = 'Штраф -50 грн за проезд на красный!';
  }

  for (const z of stopZones) {
    if (!z.done && Math.abs(bus.position.z - z.z) < 6 && doorsOpen && Math.abs(speed) < 0.08) {
      z.done = true;
      z.mesh.material.color.setHex(0x22c55e);
      stopsDone += 1;
      money += 120 * level;
      document.getElementById('stops').textContent = stopsDone;
      document.getElementById('money').textContent = money;
      document.getElementById('msg').textContent = `Пассажиры высажены! +${120 * level} грн`;
      if (stopsDone >= stopsTarget) {
        document.getElementById('nextLevelBtn').disabled = false;
        document.getElementById('msg').textContent = 'Маршрут выполнен! Жми «След. уровень».';
      }
    }
  }

  for (const item of traffic) {
    item.mesh.position.z += item.speed;
    if (item.mesh.position.z > 60) item.mesh.position.z = -620;
  }

  if (cabinCam) {
    camera.position.set(bus.position.x + 0.6, 2.7, bus.position.z - 2.6);
    camera.lookAt(bus.position.x + 0.4, 2.1, bus.position.z - 28);
  } else {
    camera.position.set(bus.position.x, 7.5, bus.position.z + 15);
    camera.lookAt(bus.position.x, 2.0, bus.position.z - 12);
  }

  document.getElementById('speed').textContent = `${Math.round(Math.abs(speed) * 95)} км/ч`;
  document.getElementById('gear').textContent = speed > 0.04 ? 'D' : speed < -0.04 ? 'R' : 'N';

  renderer.render(scene, camera);
}
loop();

window.addEventListener('resize', () => {
  camera.aspect = window.innerWidth / window.innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(window.innerWidth, window.innerHeight);
});
