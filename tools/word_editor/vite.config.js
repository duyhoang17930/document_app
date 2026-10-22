import { preserveBreakRevisions } from './superdoc-break-revisions.js';
import { preserveTocInstructions } from './superdoc-toc-preservation.js';
import { managedWordViewport } from './superdoc-viewport-policy.js';
import { defineConfig } from 'vite';
import { resolve } from 'node:path';
export default defineConfig({
  plugins: [preserveBreakRevisions(),preserveTocInstructions(),managedWordViewport()],
  base: './',
  build: {
    outDir: '../../assets/word_editor',
    emptyOutDir: true,
    assetsDir: '.',
    target: 'es2022',
    rollupOptions: {
      input: { index: resolve('index.html'), pdf: resolve('pdf.html') },
      output: {
        entryFileNames: '[name].js',
        chunkFileNames: '[name].js',
        assetFileNames: '[name].[ext]',
      },
    },
  },
});
