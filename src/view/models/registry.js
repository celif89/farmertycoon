// Rejestr (fabryka) modeli 3D.
// Cała gra tworzy modele WYŁĄCZNIE przez createModel('nazwa', opcje).
// W etapie 3 wystarczy zarejestrować nową fabrykę, np. ładującą plik .glb:
//   registerModel('hen', (opts) => cloneGltf(henGltf, opts));
// i reszta kodu zostaje bez zmian.
const factories = new Map();

export function registerModel(name, factory) {
  factories.set(name, factory);
}

export function createModel(name, options = {}) {
  const factory = factories.get(name);
  if (!factory) throw new Error(`Brak modelu: ${name}`);
  const object = factory(options);
  object.userData.modelName = name;
  return object;
}

export function hasModel(name) {
  return factories.has(name);
}
