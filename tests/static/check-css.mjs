// Parses the Firefox stylesheets with PostCSS. Any parse error fails the check.
// PostCSS is a purely structural parser, so it accepts Firefox-only syntax
// (@-moz-document, CSS nesting, anchor positioning, corner-shape, light-dark(),
// -moz-* properties) but rejects real syntax errors: unclosed blocks, unclosed
// strings/comments/brackets, stray tokens and declarations without a colon.
// On top of that we run a few cheap sanity checks of our own.
import { readFileSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import postcss from 'postcss';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const files = process.argv.slice(2).length
  ? process.argv.slice(2).map((f) => resolve(f))
  : [join(root, 'profile', 'chrome', 'userChrome.css'), join(root, 'profile', 'chrome', 'userContent.css')];

let failures = 0;
for (const file of files) {
  const name = relative(root, file).split('\\').join('/');
  const problems = [];
  let rules = 0;
  let decls = 0;
  try {
    const ast = postcss.parse(readFileSync(file, 'utf8'), { from: name });
    ast.walk((node) => {
      if (node.type === 'rule' || node.type === 'atrule') rules++;
      if (node.type === 'decl') {
        decls++;
        if (node.value.trim() === '') problems.push(`line ${node.source.start.line}: empty value for "${node.prop}"`);
      }
    });
  } catch (e) {
    problems.push(`line ${e.line ?? '?'}:${e.column ?? '?'}  ${e.reason ?? e.message}`);
  }
  if (!problems.length && rules === 0) problems.push('no rules were parsed');
  if (problems.length) {
    failures++;
    console.error(`FAIL  ${name}`);
    problems.forEach((p) => console.error(`      ${p}`));
  } else {
    console.log(`ok    ${name} (${rules} rules/at-rules, ${decls} declarations)`);
  }
}
console.log(`\n${files.length} stylesheet(s) checked, ${failures} failure(s).`);
process.exit(failures ? 1 : 0);
