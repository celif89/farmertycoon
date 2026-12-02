// Drzewko umiejętności (klawisz K): trzy gałęzie, węzły połączone liniami, wymagania.
import { el, setText } from '../dom.js';
import { canLearnSkill } from '../../sim/index.js';

export function skillsPanel(game) {
  const data = game.data;
  const points = el('b');
  const cols = data.skills.branches.map((branch) => {
    const nodes = data.skills.nodes.filter((n) => n.branch === branch.id);
    const rows = Math.max(...nodes.map((n) => n.row)) + 1;
    const W = 3;
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('class', 'skill-lines');
    svg.setAttribute('viewBox', `0 0 ${W * 100} ${rows * 120}`);
    svg.setAttribute('preserveAspectRatio', 'none');
    const grid = el('div', { class: 'skill-grid', style: `grid-template-rows: repeat(${rows}, 120px)` });
    const nodeEls = {};
    for (const n of nodes) {
      for (const r of n.requires) {
        const p = nodes.find((x) => x.id === r);
        if (!p) continue;
        const line = document.createElementNS('http://www.w3.org/2000/svg', 'line');
        line.setAttribute('x1', p.col * 100 + 50);
        line.setAttribute('y1', p.row * 120 + 60);
        line.setAttribute('x2', n.col * 100 + 50);
        line.setAttribute('y2', n.row * 120 + 60);
        line.dataset.to = n.id;
        line.dataset.from = p.id;
        svg.append(line);
      }
      const node = el('button', { class: 'skill-node', style: `grid-row:${n.row + 1}; grid-column:${n.col + 1}`, title: n.desc, onclick: () => game.dispatch({ type: 'learnSkill', skillId: n.id }) },
        el('span', { class: 'skill-name' }, n.name), el('span', { class: 'skill-desc' }, n.desc));
      nodeEls[n.id] = node;
      grid.append(node);
    }
    const wrap = el('div', { class: 'skill-wrap' }, svg, grid);
    return { branch, nodeEls, svg, el: el('div', { class: 'skill-col' }, el('h3', { style: `color:${branch.color}` }, `${branch.icon} ${branch.name}`), wrap) };
  });
  const body = el('div', {},
    el('p', { class: 'skills-points' }, 'Punkty umiejętności do wydania: ', points, el('span', { class: 'note' }, ' (1 punkt za każdy poziom gospodarza)')),
    el('div', { class: 'skill-cols' }, ...cols.map((c) => c.el)));
  return {
    kind: 'skills',
    title: '🌳 Drzewko umiejętności',
    className: 'skills-window',
    body,
    refresh() {
      const farm = game.player;
      setText(points, farm.skillPoints);
      for (const c of cols) {
        for (const [id, node] of Object.entries(c.nodeEls)) {
          const owned = farm.skills.includes(id);
          const can = canLearnSkill(data, farm, id);
          const reqOk = data.skills.nodes.find((n) => n.id === id).requires.every((r) => farm.skills.includes(r));
          node.className = `skill-node ${owned ? 'owned' : can.ok ? 'available' : reqOk ? 'waiting' : 'locked'}`;
          node.disabled = !can.ok;
        }
        for (const line of c.svg.querySelectorAll('line')) line.classList.toggle('on', farm.skills.includes(line.dataset.from));
      }
    },
  };
}
