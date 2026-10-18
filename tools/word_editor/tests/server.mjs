import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
const assets = resolve('../../assets/word_editor');
createServer(async (req, res) => {
  try {
    const name = new URL(req.url, 'http://localhost').pathname.slice(1) || 'index.html';
    if (name.includes('..') || name.includes('/')) throw new Error('not found');
    const path = name === 'document.docx' ? resolve('tests/fixture.docx') : resolve(assets, name);
    const data = await readFile(path);
    const type = name.endsWith('.js') ? 'application/javascript' : name.endsWith('.css') ? 'text/css' : name.endsWith('.html') ? 'text/html' : 'application/octet-stream';
    res.writeHead(200, { 'Content-Type': type });
    res.end(data);
  } catch { res.writeHead(404); res.end(); }
}).listen(Number(process.env.WORD_EDITOR_TEST_PORT || 18765), '127.0.0.1');
