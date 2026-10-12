import { defineConfig } from 'vite';
export default defineConfig({
  base: './',
  build: {
    outDir: '../../assets/word_editor',
    emptyOutDir: true,
    assetsDir: '.',
    target: 'es2022',
  },
});
