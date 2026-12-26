import { defineConfig } from 'vite';
import vue from '@vitejs/plugin-vue';
import path from 'path';

export default defineConfig({
  plugins: [vue()],
  resolve: {
    alias: {
      '@': path.resolve(__dirname, './src')
    }
  },
  build: {
    lib: {
      entry: path.resolve(__dirname, 'src/index.ts'),
      name: 'CellUI',
      fileName: (format) => `cell-ui.${format === 'es' ? 'js' : 'umd.js'}`
    },
    sourcemap: true,
    rollupOptions: {
      external: (id) => {
        return !id.startsWith('.') && !id.startsWith('@/') && !path.isAbsolute(id);
      },
      output: {
        globals: {
          vue: 'Vue',
          vuetify: 'Vuetify'
        }
      }
    }
  }
});
