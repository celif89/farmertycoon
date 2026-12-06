// Etap 5.1 (4c): ikony uwagi nad budynkami gracza – „!” z ikonką powodu (brak paszy, pełne gniazdo, brudno, brak wody,
// czas doić, pełna zagroda). Stuknięcie = od razu właściwa akcja (to samo polecenie co w oknie budynku);
// gdy jednym stuknięciem nie da się tego załatwić (np. puste koryto – trzeba wybrać paszę), otwiera się okno budynku.
// Filtr mapy („Co wymaga uwagi”) przyciemnia świat, żeby ikony były dobrze widoczne.
// To osobna, KLIKALNA warstwa (#attention) – nie #fx (tam pointer-events zawsze none).
import { el } from './dom.js';
import { attentionList } from '../sim/index.js';

export class AttentionLayer {
  constructor(game) {
    this.game = game;
    this.root = el('div', { id: 'attention' });
    document.body.append(this.root);
    this.bubbles = new Map(); // placeId → element
    this.items = [];
    this.timer = 0;
    this.filter = false;
  }

  /** Lista uwag gracza pogrupowana po miejscach: [{ placeId, list }]. */
  groups() {
    const map = new Map();
    for (const a of this.items) {
      if (!map.has(a.placeId)) map.set(a.placeId, []);
      map.get(a.placeId).push(a);
    }
    return [...map].map(([placeId, list]) => ({ placeId, list }));
  }

  count() {
    return this.groups().length;
  }

  setFilter(on) {
    this.filter = on;
    document.body.classList.toggle('attn-filter', on);
  }

  /** Co klatkę: pozycje co 0,1 s, lista co 0,5 s. */
  update(dt) {
    this.timer -= dt;
    const g = this.game;
    if (!g.sim || !g.view) return;
    const hidden = g.windows?.blocking || g.buildMode || g.view.contextLost;
    this.root.style.display = hidden ? 'none' : '';
    if (hidden) return;
    if (this.timer <= 0) {
      this.timer = 0.5;
      try {
        this.items = attentionList(g.sim.state, g.data, g.player);
      } catch (err) {
        this.items = [];
        g.logError?.('ikony uwagi', err);
      }
      const groups = this.groups();
      const ids = new Set(groups.map((x) => x.placeId));
      for (const [id, node] of this.bubbles) {
        if (!ids.has(id)) {
          node.remove();
          this.bubbles.delete(id);
        }
      }
      for (const { placeId, list } of groups) {
        let node = this.bubbles.get(placeId);
        if (!node) {
          node = el('button', { class: 'attn-bubble', onclick: (e) => { e.stopPropagation(); this.act(placeId); } });
          this.bubbles.set(placeId, node);
          this.root.append(node);
        }
        const text = `❗${list.map((a) => a.icon).join('')}`;
        if (node.textContent !== text) node.textContent = text;
        node.title = `${list.map((a) => a.text).join(', ')} – stuknij, żeby ${list.some((a) => a.action) ? 'od razu załatwić' : 'otworzyć'}`;
      }
    }
    for (const [id, node] of this.bubbles) {
      const p = g.view.screenPos(id);
      if (!p || !p.visible) {
        node.style.display = 'none';
        continue;
      }
      node.style.display = '';
      // z boku dachu: ikona nie może zasłaniać budynku ani dymków nad nim (stuknięcie w kurnik ma otwierać kurnik – test npm run e2e)
      node.style.transform = `translate(${Math.round(p.x + 78)}px, ${Math.round(p.y - 34)}px) translate(-50%, -50%)`;
    }
  }

  /** Stuknięcie w ikonę: pierwsza akcja z listy (np. zbierz jajka), a gdy żadnej – okno miejsca. */
  act(placeId) {
    const g = this.game;
    const list = this.items.filter((a) => a.placeId === placeId);
    const actions = list.filter((a) => a.action);
    let done = 0;
    for (const a of actions) {
      const { farmId, ...cmd } = a.action;
      if (g.dispatch(cmd)?.ok) done += 1;
    }
    this.timer = 0;
    if (done) return;
    if (g.player.coops.some((c) => c.id === placeId)) g.onWorldClick({ type: 'coop', id: placeId, farmId: g.playerId });
    else g.onWorldClick({ type: 'building', id: placeId, farmId: g.playerId });
  }
}
