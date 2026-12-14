// Syntax checks for the JavaScript that Firefox loads (no code is executed).
//   - firefox/defaults/pref/*.js   -> plain script
//   - firefox/firefox-zia.cfg      -> AutoConfig script; Firefox skips its FIRST line,
//                                     which must be a comment, so we check lines 2..n
//   - firefox/zia-media/*.sys.mjs  -> ES module
//   - profile/user.js, config/user-overrides.example.js -> preference files (plain script)
//   - profile/customKeys.json      -> JSON
// Uses `node --check`, which parses without running.
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const tmp = mkdtempSync(join(tmpdir(), 'zia-syntax-'));
let failures = 0;
let checked = 0;

function rel(p) { return relative(root, p).split('\\').join('/'); }

function nodeCheck(file, label) {
  checked++;
  const r = spawnSync(process.execPath, ['--check', file], { encoding: 'utf8' });
  if (r.status === 0) {
    console.log(`ok    ${label}`);
  } else {
    failures++;
    console.error(`FAIL  ${label}\n${(r.stderr || r.stdout || '').trim()}`);
  }
}

function listFiles(dir, predicate) {
  const out = [];
  for (const e of readdirSync(dir, { withFileTypes: true })) {
    const p = join(dir, e.name);
    if (e.isDirectory()) out.push(...listFiles(p, predicate));
    else if (predicate(e.name)) out.push(p);
  }
  return out;
}

try {
  // Plain scripts. Copy to a .js file in a temp dir so Node treats them as scripts.
  const plain = [
    ...listFiles(join(root, 'firefox', 'defaults', 'pref'), (n) => n.endsWith('.js')),
    join(root, 'profile', 'user.js'),
    join(root, 'config', 'user-overrides.example.js'),
  ];
  plain.forEach((f, i) => {
    const copy = join(tmp, `plain-${i}.cjs`);
    writeFileSync(copy, readFileSync(f));
    nodeCheck(copy, rel(f));
  });

  // AutoConfig: drop the first line (Firefox ignores it) and require it to be a comment.
  const cfg = join(root, 'firefox', 'firefox-zia.cfg');
  const lines = readFileSync(cfg, 'utf8').split(/\r?\n/);
  if (!/^\s*\/\//.test(lines[0])) {
    failures++;
    console.error(`FAIL  ${rel(cfg)}: first line must be a // comment (Firefox skips it)`);
  }
  const body = join(tmp, 'firefox-zia.cfg.cjs');
  writeFileSync(body, lines.slice(1).join('\n'));
  nodeCheck(body, `${rel(cfg)} (line 1 stripped)`);

  // ES modules.
  for (const f of listFiles(join(root, 'firefox'), (n) => n.endsWith('.mjs'))) {
    const copy = join(tmp, `module-${checked}.mjs`);
    writeFileSync(copy, readFileSync(f));
    nodeCheck(copy, rel(f));
  }

  // JSON.
  const keys = join(root, 'profile', 'customKeys.json');
  checked++;
  try { JSON.parse(readFileSync(keys, 'utf8')); console.log(`ok    ${rel(keys)}`); }
  catch (e) { failures++; console.error(`FAIL  ${rel(keys)}: ${e.message}`); }
} finally {
  rmSync(tmp, { recursive: true, force: true });
}

console.log(`\n${checked} file(s) checked, ${failures} failure(s).`);
process.exit(failures ? 1 : 0);
