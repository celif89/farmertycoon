// Sprzątanie po obiektach usuwanych ze sceny.
//
// BŁĄD Z TABLETU (po etapie 5, dziennik: „shaderSource must be an instance of WebGLShader”): przeglądarka odebrała grze
// grafikę (utrata kontekstu WebGL), bo z każdym dniem gry przybywało brył i tekstur w pamięci karty graficznej –
// `scene.remove()` zdejmuje obiekt ze sceny, ale jego bryły (geometry) i obrazki (CanvasTexture) zostają w karcie,
// dopóki ktoś nie zawoła `dispose()`. Po kilkudziesięciu dniach gry Safari na iPadzie traciło cierpliwość.
//
// Zasada: obiekt zdejmowany ze sceny na dobre → `removeAndDispose(scene, obj)`.
// `dispose()` w Three.js jest bezpieczne: gdy obiekt (albo wspólna bryła) wróci na scenę, zostanie wysłany do karty od nowa.
// Bryły wspólne dla wielu modeli (np. wzór królika) mają `geometry.userData.shared = true` – tych nie zwalniamy.
// Materiały zostawiamy (są wspólne z paletą; nie zajmują pamięci karty), zwalniamy tylko tekstury rysowane w kodzie.

/** Zwalnia bryły i tekstury-płótna (CanvasTexture) całego poddrzewa. */
export function disposeTree(...objs) {
  for (const obj of objs) {
    obj?.traverse?.((o) => {
      // duszki (plakietki) dzielą jedną bryłę z Three.js – jej nie ruszamy
      if (o.geometry && !o.isSprite && !o.geometry.userData?.shared) o.geometry.dispose();
      if (o.isInstancedMesh) o.dispose(); // atrybuty instancji
      const mats = Array.isArray(o.material) ? o.material : o.material ? [o.material] : [];
      for (const m of mats) {
        for (const v of Object.values(m)) if (v?.isTexture && (v.isCanvasTexture || v.userData?.owned)) v.dispose();
        if (o.isSprite) m.dispose(); // materiał duszka (plakietki) jest zawsze jego własny
      }
    });
  }
}

/** Zdejmuje obiekty ze sceny i zwalnia ich pamięć w karcie graficznej. */
export function removeAndDispose(scene, ...objs) {
  const list = objs.filter(Boolean);
  if (!list.length) return;
  scene.remove(...list);
  disposeTree(...list);
}
