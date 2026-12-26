import resolve from '@rollup/plugin-node-resolve';
import commonjs from '@rollup/plugin-commonjs';

export default {
  input: 'dist/esm/index.js',
  output: {
    file: 'dist/cjs/index.js',
    format: 'cjs',
    sourcemap: true,
    exports: 'named'
  },
  external: ['@capacitor/core', 'capacitor-plugin-cell'],
  plugins: [
    resolve(),
    commonjs()
  ]
};
