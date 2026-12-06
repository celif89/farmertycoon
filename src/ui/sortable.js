// Lista z przeciąganiem (mysz i palec) – kolejność zadań pomocnika (etap 5.1).
// Przeciąga się za uchwyt (.drag-handle). Wołamy onMove(from, to) po puszczeniu; okno samo się potem odświeży.
// Pointer Events + setPointerCapture: działa na tablecie i nie rusza kamery pod oknem.

/**
 * @param list element z dziećmi .sort-item (kolejność = kolejność w danych)
 * @param onMove (fromIndex, toIndex) => void
 */
export function makeSortable(list, onMove) {
  let drag = null;
  const items = () => [...list.querySelectorAll(':scope > .sort-item')];
  const indexAt = (y) => {
    const all = items();
    for (let i = 0; i < all.length; i++) {
      const r = all[i].getBoundingClientRect();
      if (y < r.top + r.height / 2) return i;
    }
    return all.length - 1;
  };
  list.addEventListener('pointerdown', (e) => {
    const handle = e.target.closest('.drag-handle');
    if (!handle || !list.contains(handle)) return;
    const item = handle.closest('.sort-item');
    const from = items().indexOf(item);
    if (from < 0) return;
    e.preventDefault();
    e.stopPropagation();
    handle.setPointerCapture?.(e.pointerId);
    drag = { item, from, to: from, startY: e.clientY, handle, id: e.pointerId };
    item.classList.add('dragging');
    list.classList.add('sorting');
  });
  list.addEventListener('pointermove', (e) => {
    if (!drag || e.pointerId !== drag.id) return;
    e.preventDefault();
    drag.item.style.transform = `translateY(${e.clientY - drag.startY}px)`;
    const to = indexAt(e.clientY);
    if (to !== drag.to) {
      drag.to = to;
      items().forEach((it, i) => it.classList.toggle('drop-target', i === to && i !== drag.from));
    }
  });
  const end = (e) => {
    if (!drag || (e.pointerId !== undefined && e.pointerId !== drag.id)) return;
    const { item, from, to } = drag;
    drag = null;
    item.style.transform = '';
    item.classList.remove('dragging');
    list.classList.remove('sorting');
    items().forEach((it) => it.classList.remove('drop-target'));
    if (to !== from) onMove(from, to);
  };
  list.addEventListener('pointerup', end);
  list.addEventListener('pointercancel', end);
  list.addEventListener('lostpointercapture', end);
}

/** Przeniesienie elementu tablicy (kopia). */
export function moveItem(arr, from, to) {
  const out = [...arr];
  const [x] = out.splice(from, 1);
  out.splice(to, 0, x);
  return out;
}
