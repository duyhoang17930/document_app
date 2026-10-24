import { copyFile, readdir, readFile, stat, writeFile } from 'node:fs/promises';
import { gzip } from 'node:zlib';
import { promisify } from 'node:util';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const gzipAsync = promisify(gzip);
const scriptDirectory = dirname(fileURLToPath(import.meta.url));
const projectDirectory = resolve(scriptDirectory, '..');
const outputDirectory = resolve(projectDirectory, '../../assets/word_editor');
const licenseSource = resolve(
  projectDirectory,
  'node_modules/html-to-image/LICENSE',
);

await copyFile(
  licenseSource,
  resolve(outputDirectory, 'HTML-TO-IMAGE-LICENSE.txt'),
);

let originalBytes = 0;
let compressedBytes = 0;
for (const file of await readdir(outputDirectory)) {
  if (!/\.(?:js|css)$/.test(file)) continue;
  const path = resolve(outputDirectory, file);
  if (!(await stat(path)).isFile()) continue;

  const source = await readFile(path);
  const compressed = await gzipAsync(source, { level: 9 });
  await writeFile(`${path}.gz`, compressed);
  originalBytes += source.length;
  compressedBytes += compressed.length;
}

console.log(
  `Compressed editor assets: ${originalBytes} -> ${compressedBytes} bytes`,
);
