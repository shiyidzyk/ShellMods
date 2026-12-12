// 打包：src/main.jsx + src/style.css + src/index.html
// → ..\_shellmods\manager\ 下的 app.js / style.css / index.html（本地服务只发这三个文件）
// 用法：在本目录执行 npm run build
import { build } from 'esbuild';
import { copyFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const here = path.dirname(fileURLToPath(import.meta.url));
const out = path.resolve(here, '..', '_shellmods', 'manager');

const common = { bundle: true, minify: true, logLevel: 'info', absWorkingDir: here };

await build({
  ...common,
  entryPoints: ['main.jsx'],
  format: 'iife',
  target: ['chrome110'],
  jsx: 'automatic',
  define: { 'process.env.NODE_ENV': '"production"' },
  outfile: path.join(out, 'app.js'),
});

await build({
  ...common,
  entryPoints: ['style.css'],
  outfile: path.join(out, 'style.css'),
});

await copyFile(path.join(here, 'index.html'), path.join(out, 'index.html'));
console.log('已输出到 ' + out);
