import { defineConfig } from 'vite';

// Na GitHub Pages gra działa pod adresem https://<użytkownik>.github.io/farmertycoon/,
// dlatego przy budowaniu ustawiamy base = '/farmertycoon/'. Lokalnie (npm run dev) – '/'; podgląd builda (npm run preview) – jak na Pages.
export default defineConfig(({ command, isPreview }) => ({
  base: command === 'build' || isPreview ? '/farmertycoon/' : '/',
  // wersja gry (data budowania) – widać ją w dzienniku problemów
  define: { __BUILD_ID__: JSON.stringify(new Date().toISOString().slice(0, 16)) },
  build: {
    target: 'es2022',
    chunkSizeWarningLimit: 900,
    // mapy źródeł (.map) obok plików gry: miejsce błędu z dziennika (Menu → 🩺) da się przełożyć na linię w kodzie
    sourcemap: 'hidden',
  },
  test: {
    environment: 'node',
    include: ['tests/**/*.test.js'],
    testTimeout: 30000, // długie symulacje (lata gry) – nie zależą od obciążenia maszyny
  },
}));
