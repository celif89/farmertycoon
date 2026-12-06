// Działki wokół wsi: tabliczki „Na sprzedaż” / „Licytacja”, a po zakupie – płot i tabliczka właściciela.
import * as THREE from 'three';
import { createModel } from './models/registry.js';
import { makeFence } from './models/buildings.js';
import { heightAt } from './terrain.js';
import { mergeStatic } from './merge.js';
import { PALETTE } from './palette.js';
import { PLOTS } from './layout.js';
import { plotPrice } from '../sim/index.js';
import { removeAndDispose } from './dispose.js';

export class PlotsView {
  constructor(scene, data) {
    this.scene = scene;
    this.data = data;
    this.items = new Map(); // plotId → { key, group, hit }
    this.hitMat = new THREE.MeshBasicMaterial({ visible: false });
  }

  get pickables() {
    return [...this.items.values()].map((i) => i.hit);
  }

  sync(state) {
    for (const [plotId, plot] of Object.entries(PLOTS)) {
      if (plot.home) continue;
      const owner = state.land.owners[plotId] ?? null;
      const auction = state.land.auction?.plotId === plotId;
      const key = `${owner}|${auction}`;
      const cur = this.items.get(plotId);
      if (cur && cur.key === key) continue;
      if (cur) removeAndDispose(this.scene, cur.group, cur.hit);
      this.items.set(plotId, { key, ...this.build(state, plotId, plot, owner, auction) });
    }
  }

  build(state, plotId, plot, owner, auction) {
    const g = new THREE.Group();
    const [x0, z0, x1, z1] = plot.rect;
    const gx = plot.gate.x;
    const gz = plot.gate.z;
    if (owner) {
      const farm = state.farms.find((f) => f.id === owner);
      const fence = makeFence([[x0, z0], [x1, z0], [x1, z1], [x0, z1]], heightAt, { closed: true, gaps: [{ x: gx, z: gz, width: plot.gate.width }], spacing: 2 });
      mergeStatic(fence);
      g.add(fence);
      const sign = createModel('farmSign', { text: farm?.ownerType === 'player' ? 'U Ciebie' : `U ${farm?.ownerShort === 'Heniek' ? 'Heńka' : farm?.ownerShort === 'Grażyna' ? 'Grażyny' : farm?.ownerShort ?? '?'}`, color: farm?.color ?? '#888' });
      sign.position.set(gx + plot.gate.width / 2 + 0.6, heightAt(gx + 2, gz) - 0.05, gz - 0.6);
      g.add(sign);
    } else {
      // narożniki z czerwonymi wstążkami
      for (const [x, z] of [[x0, z0], [x1, z0], [x0, z1], [x1, z1]]) {
        const post = new THREE.Mesh(new THREE.CylinderGeometry(0.08, 0.1, 1.2, 5), new THREE.MeshLambertMaterial({ color: PALETTE.woodLight, flatShading: true }));
        post.position.set(x, heightAt(x, z) + 0.6, z);
        g.add(post);
        const ribbon = new THREE.Mesh(new THREE.BoxGeometry(0.25, 0.12, 0.02), new THREE.MeshLambertMaterial({ color: auction ? 0xe8b84a : 0xd0574a }));
        ribbon.position.set(x + 0.12, heightAt(x, z) + 1.1, z);
        g.add(ribbon);
      }
      const sign = createModel('plotSign', auction ? { text: 'LICYTACJA', sub: 'u sołtysa', color: '#b8860b' } : { text: 'NA SPRZEDAŻ', sub: `${plotPrice(this.data, plotId)} zł`, color: '#a0402e' });
      sign.position.set(gx, heightAt(gx, gz) - 0.05, gz + (gz === z0 ? 0.8 : -0.8));
      g.add(sign);
    }
    this.scene.add(g);
    const hit = new THREE.Mesh(new THREE.BoxGeometry(x1 - x0, 0.3, z1 - z0), this.hitMat);
    hit.position.set((x0 + x1) / 2, heightAt((x0 + x1) / 2, (z0 + z1) / 2) + 0.15, (z0 + z1) / 2);
    hit.userData.pick = { type: 'plot', plotId };
    this.scene.add(hit);
    return { group: g, hit };
  }
}
