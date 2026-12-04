import { defineConfig } from 'vite';

// Na GitHub Pages gra działa pod adresem https://<użytkownik>.github.io/farmertycoon/,
// dlatego przy budowaniu ustawiamy base = '/farmertycoon/'. Lokalnie (npm run dev) – '/'; podgląd builda (npm run preview) – jak na Pages.
export default defineConfig(({ command, isPreview }) => ({
  base: command === 'build' || isPreview ? '/farmertycoon/' : '/',
  build: {
    target: 'es2022',
    chunkSizeWarningLimit: 900,
  },
  test: {
    environment: 'node',
    include: ['tests/**/*.test.js'],
    testTimeout: 30000, // długie symulacje (lata gry) – nie zależą od obciążenia maszyny
  },
}));
