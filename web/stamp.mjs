// Run after changing any file here: node web/stamp.mjs. Phones only pick up an update when the version changes.
import { createHash } from 'node:crypto'; import { readFileSync, writeFileSync } from 'node:fs';
const at = f => new URL(f, import.meta.url), sw = readFileSync(at('sw.js'), 'utf8'), files = /FILES = (\[.*?\])/s.exec(sw)[1].match(/'([^']+)'/g).map(s => s.slice(1, -1)).map(f => f === './' ? 'index.html' : f);
const h = createHash('sha256'); for (const f of files) h.update(f).update(readFileSync(at(f))); h.update(sw.replace(/VERSION = '.*?'/, ''));
const v = h.digest('hex').slice(0, 10), out = sw.replace(/VERSION = '.*?'/, `VERSION = '${v}'`);
if (process.argv.includes('--check')) { if (out !== sw) { console.error('sw.js is out of date. Run: node web/stamp.mjs'); process.exit(1); } } else writeFileSync(at('sw.js'), out); console.log(v);
