// Dzień i noc: słońce wędruje po niebie, światło zmienia barwę (ciepłe rano i wieczorem,
// chłodne niebieskie w nocy), w oknach zapalają się światła, niebo zmienia kolor.
import * as THREE from 'three';
import { windowMaterials } from './materials.js';
import { smoothstep, lerp } from './rand.js';

// Klatki kluczowe wg godziny: kolory nieba, słońca, światła otoczenia.
const KEYS = [
  { h: 0, sky: 0x1f2a4f, sun: 0x8fa8ff, sunI: 0.0, hemiSky: 0x3a4f8a, hemiGround: 0x2a2a3a, hemiI: 1.05, fog: 0x1f2a4f },
  { h: 4.5, sky: 0x2a3060, sun: 0x8fa8ff, sunI: 0.0, hemiSky: 0x3f4f8a, hemiGround: 0x2a2a3a, hemiI: 1.05, fog: 0x2a3060 },
  { h: 5.6, sky: 0xb88aa8, sun: 0xff9a6a, sunI: 0.5, hemiSky: 0xc09ab0, hemiGround: 0x5a4a4a, hemiI: 1.1, fog: 0xc89aa8 },
  { h: 6.8, sky: 0xf6d2b0, sun: 0xffd2a8, sunI: 2.1, hemiSky: 0xfff0dc, hemiGround: 0x8a7a5a, hemiI: 1.4, fog: 0xf6dcc0 },
  { h: 9, sky: 0xbfe3f0, sun: 0xfff2dc, sunI: 2.6, hemiSky: 0xdff0ff, hemiGround: 0x8a7a5a, hemiI: 1.35, fog: 0xcfe8f0 },
  { h: 13, sky: 0xaedcf2, sun: 0xfffaf0, sunI: 2.9, hemiSky: 0xe8f4ff, hemiGround: 0x8a7a5a, hemiI: 1.4, fog: 0xc0e4f2 },
  { h: 17, sky: 0xc4e0ea, sun: 0xffe8c4, sunI: 2.6, hemiSky: 0xfff0dc, hemiGround: 0x8a7050, hemiI: 1.3, fog: 0xd4e6ea },
  { h: 19.2, sky: 0xf5c09a, sun: 0xffc08a, sunI: 2.0, hemiSky: 0xffe6d0, hemiGround: 0x8a7058, hemiI: 1.3, fog: 0xf5c8a8 },
  { h: 20.3, sky: 0x9a7aa8, sun: 0xff9a7a, sunI: 0.5, hemiSky: 0xb09ac0, hemiGround: 0x4a3a48, hemiI: 1.15, fog: 0x9a7aa8 },
  { h: 21.5, sky: 0x2c3462, sun: 0x8fa8ff, sunI: 0.0, hemiSky: 0x44538e, hemiGround: 0x2a2a3a, hemiI: 1.05, fog: 0x2c3462 },
  { h: 24, sky: 0x1f2a4f, sun: 0x8fa8ff, sunI: 0.0, hemiSky: 0x3a4f8a, hemiGround: 0x2a2a3a, hemiI: 1.05, fog: 0x1f2a4f },
];
const colorCache = new Map();
const col = (hex) => {
  if (!colorCache.has(hex)) colorCache.set(hex, new THREE.Color(hex));
  return colorCache.get(hex);
};

function sample(hour) {
  let i = 0;
  while (i < KEYS.length - 2 && KEYS[i + 1].h <= hour) i++;
  const a = KEYS[i];
  const b = KEYS[i + 1];
  const t = THREE.MathUtils.clamp((hour - a.h) / (b.h - a.h), 0, 1);
  const s = t * t * (3 - 2 * t);
  return { a, b, t: s };
}

/** Godzina rzeczywista → wzorcowa (dzień 5:30–20:30). */
export function canonicalHour(h, sunrise, sunset) {
  const S0 = 5.5;
  const S1 = 20.5;
  if (h >= sunrise && h <= sunset) return S0 + ((h - sunrise) / (sunset - sunrise)) * (S1 - S0);
  // noc: od zachodu do wschodu rozciągamy na 20:30–5:30 (przez północ)
  const nightLen = 24 - (sunset - sunrise);
  const since = (h - sunset + 24) % 24;
  return (S1 + (since / nightLen) * (24 - (S1 - S0))) % 24;
}

export class DayNight {
  constructor(scene, renderer) {
    this.scene = scene;
    this.renderer = renderer;
    this.sky = new THREE.Color();
    scene.background = this.sky;
    scene.fog = new THREE.Fog(0xffffff, 280, 560);

    this.hemi = new THREE.HemisphereLight(0xffffff, 0x888866, 1);
    scene.add(this.hemi);

    this.sun = new THREE.DirectionalLight(0xffffff, 2.5);
    this.sun.castShadow = true;
    this.sun.shadow.mapSize.set(2048, 2048);
    this.sun.shadow.bias = -0.0006;
    this.sun.shadow.normalBias = 0.04;
    this.sun.shadow.camera.near = 1;
    this.sun.shadow.camera.far = 320;
    scene.add(this.sun, this.sun.target);

    // księżyc – chłodne, słabe światło w nocy (bez cieni)
    this.moon = new THREE.DirectionalLight(0x9fb4ff, 0);
    this.moon.position.set(-40, 80, 30);
    scene.add(this.moon);

    // ciepłe światło latarni (tylko kilka – są kosztowne)
    this.lampLights = [];
    this.lamps = [];
    this.nightFactor = 0;
  }

  addLantern(lamp, pos) {
    this.lamps.push(lamp);
    if (this.lampLights.length < 2) {
      const light = new THREE.PointLight(0xffb85a, 0, 11, 1.6);
      light.position.copy(pos);
      this.scene.add(light);
      this.lampLights.push(light);
    }
  }

  /**
   * @param hour       godzina z ułamkiem (0..24)
   * @param focus      punkt, na który patrzy kamera (cienie liczone wokół niego)
   * @param viewSize   promień obszaru z cieniami
   */
  update(realHour, focus, viewSize, season = null) {
    // Długość dnia zależy od pory roku: przeliczamy godzinę na „godzinę wzorcową”
    // (wschód 5:30, zachód 20:30), dla której ustawione są kolory nieba.
    const hour = season ? canonicalHour(realHour, season.sunrise, season.sunset) : realHour;
    const { a, b, t } = sample(hour);
    this.sky.copy(col(a.sky)).lerp(col(b.sky), t);
    this.scene.fog.color.copy(col(a.fog)).lerp(col(b.fog), t);
    this.sun.color.copy(col(a.sun)).lerp(col(b.sun), t);
    this.sun.intensity = lerp(a.sunI, b.sunI, t);
    this.hemi.color.copy(col(a.hemiSky)).lerp(col(b.hemiSky), t);
    this.hemi.groundColor.copy(col(a.hemiGround)).lerp(col(b.hemiGround), t);
    this.hemi.intensity = lerp(a.hemiI, b.hemiI, t);

    // słońce: wschód ok. 5:30 na wschodzie, zachód ok. 20:30 na zachodzie
    const dayT = (hour - 5.5) / 15;
    const elev = Math.sin(Math.PI * THREE.MathUtils.clamp(dayT, 0, 1));
    const az = Math.PI * THREE.MathUtils.clamp(dayT, -0.1, 1.1);
    const elevAngle = THREE.MathUtils.degToRad(20 + elev * 45);
    const dir = new THREE.Vector3(Math.cos(az) * Math.cos(elevAngle), Math.sin(elevAngle), 0.35 + Math.sin(az) * 0.45).normalize();
    const f = focus ?? new THREE.Vector3();
    this.sun.target.position.set(f.x, 0, f.z);
    this.sun.position.set(f.x + dir.x * 150, dir.y * 150, f.z + dir.z * 150);
    const size = THREE.MathUtils.clamp(viewSize, 12, 110);
    const cam = this.sun.shadow.camera;
    if (cam.right !== size) {
      cam.left = -size;
      cam.right = size;
      cam.top = size;
      cam.bottom = -size;
      cam.updateProjectionMatrix();
    }

    // noc: 0 w dzień, 1 w głęboką noc
    const night = 1 - smoothstep(5.2, 6.8, hour) + smoothstep(19.6, 21.2, hour);
    this.nightFactor = THREE.MathUtils.clamp(night, 0, 1);
    this.moon.intensity = this.nightFactor * 0.9;

    // światła w oknach: różne grupy zapalają/gaszą się o różnych porach
    const schedules = [
      [19.4, 23.2, 5.0, 6.6],
      [19.8, 22.4, 5.4, 6.9],
      [20.2, 24.5, 4.6, 6.2],
    ];
    windowMaterials.forEach((m, i) => {
      const [on, off, mOn, mOff] = schedules[i];
      let v = smoothstep(on, on + 0.6, hour) * (1 - smoothstep(off, off + 0.4, hour));
      v = Math.max(v, smoothstep(mOn, mOn + 0.3, hour) * (1 - smoothstep(mOff, mOff + 0.3, hour)));
      if (i === 2 && hour < 0.6) v = 1 - smoothstep(0.3, 0.6, hour);
      m.emissiveIntensity = v * 1.6;
      m.color.setHex(0x9fc6d8).lerp(col(0x5a6a8a), this.nightFactor * (1 - v));
    });
    for (const lamp of this.lamps) lamp.material.emissiveIntensity = this.nightFactor * 2;
    this.canonicalHour = hour;
    for (const l of this.lampLights) l.intensity = this.nightFactor * 6;
  }
}
