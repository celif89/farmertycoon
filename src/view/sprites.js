// Ikonki rysowane na płótnie (canvas) i pokazywane jako „duszki” (sprite) nad obiektami.
import * as THREE from 'three';

function canvas(w, h) {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  return [c, c.getContext('2d')];
}

function toTexture(c) {
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

function bubble(ctx, w, h, fill = '#fff8ec', stroke = '#8a5a3c') {
  const r = h / 2 - 6;
  ctx.fillStyle = fill;
  ctx.strokeStyle = stroke;
  ctx.lineWidth = 6;
  ctx.beginPath();
  ctx.roundRect(4, 4, w - 8, h - 8, r);
  ctx.fill();
  ctx.stroke();
}

function drawEgg(ctx, x, y, s) {
  ctx.fillStyle = '#f5e2c4';
  ctx.strokeStyle = '#b88a62';
  ctx.lineWidth = 4;
  ctx.beginPath();
  ctx.ellipse(x, y, s * 0.72, s, 0, 0, Math.PI * 2);
  ctx.fill();
  ctx.stroke();
  ctx.fillStyle = 'rgba(255,255,255,0.7)';
  ctx.beginPath();
  ctx.ellipse(x - s * 0.25, y - s * 0.35, s * 0.15, s * 0.25, -0.4, 0, Math.PI * 2);
  ctx.fill();
}

/** Plakietka „jajka × N” nad kurnikiem. */
export function makeBadgeSprite() {
  const [c, ctx] = canvas(256, 128);
  const tex = toTexture(c);
  const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: tex, depthTest: false, transparent: true }));
  sprite.renderOrder = 10;
  sprite.scale.set(1.6, 0.8, 1);
  sprite.userData.draw = (kind, count) => {
    ctx.clearRect(0, 0, 256, 128);
    if (kind === 'eggs') {
      bubble(ctx, 256, 120);
      drawEgg(ctx, 70, 62, 34);
      ctx.fillStyle = '#7d4a2a';
      ctx.font = 'bold 64px Nunito, "Trebuchet MS", sans-serif';
      ctx.textBaseline = 'middle';
      ctx.fillText(`×${count}`, 112, 66);
    } else if (['sick', 'frost', 'water', 'dirt'].includes(kind)) {
      const look = { sick: ['#e4f5d8', '#5a9a3a', 'Chore!'], frost: ['#e0f0ff', '#4a7ab0', 'Mróz!'], water: ['#dff2ff', '#3a8ac0', 'Woda!'], dirt: ['#f3e6d2', '#8a5a2a', 'Brudno!'] }[kind];
      bubble(ctx, 256, 120, look[0], look[1]);
      ctx.fillStyle = look[1];
      ctx.font = 'bold 50px Nunito, "Trebuchet MS", sans-serif';
      ctx.textBaseline = 'middle';
      ctx.textAlign = 'center';
      ctx.fillText(look[2], 128, 64);
    } else if (kind === 'scraps') {
      // dymek nad domem sąsiada: „resztki dla świnki” (etap 5) – różowy, z ryjkiem i liczbą wiader
      bubble(ctx, 256, 120, '#ffe6ea', '#c0577a');
      ctx.fillStyle = '#f2a6b4';
      ctx.strokeStyle = '#c0577a';
      ctx.lineWidth = 4;
      ctx.beginPath();
      ctx.ellipse(58, 64, 30, 22, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      ctx.fillStyle = '#c0577a';
      for (const x of [49, 67]) {
        ctx.beginPath();
        ctx.ellipse(x, 64, 5, 8, 0, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.font = 'bold 46px Nunito, "Trebuchet MS", sans-serif';
      ctx.textBaseline = 'middle';
      ctx.textAlign = 'center';
      ctx.fillText(count > 1 ? `Resztki ×${count}` : 'Resztki!', 160, 66, 150);
    } else if (kind === 'feed') {
      bubble(ctx, 256, 120, '#ffe9c8', '#c0573f');
      ctx.fillStyle = '#c0573f';
      ctx.font = 'bold 54px Nunito, "Trebuchet MS", sans-serif';
      ctx.textBaseline = 'middle';
      ctx.textAlign = 'center';
      ctx.fillText('Pusto!', 128, 64);
    }
    tex.needsUpdate = true;
  };
  return sprite;
}

/** Smutna chmurka nad głodną kurą. */
export function makeSadSprite() {
  const [c, ctx] = canvas(128, 128);
  ctx.fillStyle = '#9fb4d8';
  ctx.strokeStyle = '#5b6f9a';
  ctx.lineWidth = 5;
  ctx.beginPath();
  ctx.arc(44, 52, 24, Math.PI * 0.5, Math.PI * 1.5);
  ctx.arc(66, 34, 26, Math.PI, Math.PI * 2);
  ctx.arc(90, 52, 22, Math.PI * 1.5, Math.PI * 0.5);
  ctx.closePath();
  ctx.fill();
  ctx.stroke();
  // smutna minka
  ctx.fillStyle = '#3a4060';
  ctx.beginPath();
  ctx.arc(55, 50, 4, 0, Math.PI * 2);
  ctx.arc(79, 50, 4, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = '#3a4060';
  ctx.lineWidth = 4;
  ctx.beginPath();
  ctx.arc(67, 70, 10, Math.PI * 1.15, Math.PI * 1.85);
  ctx.stroke();
  // krople deszczu
  ctx.fillStyle = '#6fa3e0';
  for (const [x, y] of [[48, 92], [68, 104], [88, 92]]) {
    ctx.beginPath();
    ctx.moveTo(x, y - 9);
    ctx.quadraticCurveTo(x + 7, y + 3, x, y + 6);
    ctx.quadraticCurveTo(x - 7, y + 3, x, y - 9);
    ctx.fill();
  }
  const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: toTexture(c), transparent: true, depthWrite: false }));
  sprite.scale.set(0.5, 0.5, 1);
  return sprite;
}

/** Znacznik sklepu: drewniana plakietka z koszykiem. */
export function makeShopMarker() {
  const [c, ctx] = canvas(256, 256);
  ctx.fillStyle = '#fff3dc';
  ctx.strokeStyle = '#8a5a3c';
  ctx.lineWidth = 12;
  ctx.beginPath();
  ctx.arc(128, 120, 96, 0, Math.PI * 2);
  ctx.fill();
  ctx.stroke();
  ctx.beginPath();
  ctx.moveTo(108, 214);
  ctx.lineTo(128, 248);
  ctx.lineTo(148, 214);
  ctx.fillStyle = '#8a5a3c';
  ctx.fill();
  // koszyk
  ctx.strokeStyle = '#a0402e';
  ctx.lineWidth = 10;
  ctx.beginPath();
  ctx.arc(128, 112, 38, Math.PI, 0);
  ctx.stroke();
  ctx.fillStyle = '#d88a4a';
  ctx.beginPath();
  ctx.moveTo(72, 112);
  ctx.lineTo(184, 112);
  ctx.lineTo(166, 168);
  ctx.lineTo(90, 168);
  ctx.closePath();
  ctx.fill();
  ctx.strokeStyle = '#a0602e';
  ctx.lineWidth = 5;
  for (const x of [104, 128, 152]) {
    ctx.beginPath();
    ctx.moveTo(x, 118);
    ctx.lineTo(x - (x - 128) * 0.2, 162);
    ctx.stroke();
  }
  drawEgg(ctx, 112, 100, 16);
  drawEgg(ctx, 140, 98, 15);
  const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: toTexture(c), transparent: true }));
  sprite.scale.set(2.4, 2.4, 1);
  return sprite;
}

// Ikonka-emoji nad głową pomocnika (etap 5.1). Obrazki emoji są wspólne (jeden na znak) – nie tworzymy
// nowej tekstury przy każdej zmianie zadania. Gdy pomocnik odchodzi, removeAndDispose zwolni teksturę z karty,
// a następny duszek z tym znakiem wyśle ją ponownie (dispose w Three.js jest bezpieczne).
const emojiTextures = new Map();
function emojiTexture(emoji) {
  let t = emojiTextures.get(emoji);
  if (!t) {
    const [c, ctx] = canvas(128, 128);
    bubble(ctx, 128, 128);
    ctx.font = '72px "Apple Color Emoji", "Segoe UI Emoji", "Noto Color Emoji", sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(emoji, 64, 70);
    t = toTexture(c);
    emojiTextures.set(emoji, t);
  }
  return t;
}

/** Duszek z emoji w dymku; sprite.userData.set(emoji | null) – zmiana ikonki albo ukrycie. */
export function makeIconSprite() {
  const mat = new THREE.SpriteMaterial({ transparent: true, depthWrite: false });
  const sprite = new THREE.Sprite(mat);
  sprite.scale.set(0.9, 0.9, 1);
  sprite.renderOrder = 9;
  let cur = null;
  sprite.userData.set = (emoji) => {
    if (emoji === cur) return;
    cur = emoji;
    sprite.visible = !!emoji;
    if (emoji) {
      mat.map = emojiTexture(emoji);
      mat.needsUpdate = true;
    }
  };
  return sprite;
}
