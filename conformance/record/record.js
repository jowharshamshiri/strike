// Copyright 2026 The strike contributors
// SPDX-License-Identifier: Apache-2.0

// Writes down every match that Test262's files on regular expressions make in V8, as cases for run.sh:
//
//     node record.js TEST262 OUT
//
// It writes OUT/matches.txt, one case a line, and OUT/left-out.txt, the files that gave no cases and why. A file is run twice: as
// it is, to see whether V8 passes it, and then with an `exec` that writes down what it is asked. Then each case is asked again with
// the flag `d`, which says where the groups are. A pattern has at most 50 cases, and a text at most 200 code units and a
// pattern at most 1,000, since some files go through all characters or have millions of zeros.

'use strict';
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const [test262, out] = process.argv.slice(2);
const FOLDERS = [
  'built-ins/RegExp', 'annexB/built-ins/RegExp', 'language/literals/regexp', 'annexB/language/literals/regexp', 'staging/sm/RegExp',
  ...['match', 'matchAll', 'replace', 'replaceAll', 'search', 'split'].map(it => 'built-ins/String/prototype/' + it),
];
const CASES = 50;
const LENGTH = 200;
const PATTERN = 1000;

const files = folder => fs.readdirSync(path.join(test262, 'test', folder), { withFileTypes: true }).sort((a, b) => a.name < b.name ? -1 : 1)
  .flatMap(it => it.isDirectory() ? files(folder + '/' + it.name) : it.name.endsWith('.js') ? [folder + '/' + it.name] : []);
const harness = file => fs.readFileSync(path.join(test262, 'harness', file), 'utf8');

const HOOK = `(() => {
  const exec = RegExp.prototype.exec, apply = Reflect.apply;
  const source = Object.getOwnPropertyDescriptor(RegExp.prototype, 'source').get;
  const flags = Object.getOwnPropertyDescriptor(RegExp.prototype, 'flags').get;
  RegExp.prototype.exec = function (text) {
    let asked;
    try { asked = [apply(source, this, []), apply(flags, this, []), String(text), Number(this.lastIndex)]; } catch {}
    const result = apply(exec, this, [text]);
    if (asked) write(...asked);
    return result;
  };
})();`;

function run(text, about, write) {
  const context = vm.createContext({ print() {}, write });
  const includes = (/includes:\s*\[([^\]]*)\]/.exec(about)?.[1] ?? '').split(',').map(it => it.trim()).filter(it => it);
  for (const it of about.matchAll(/^\s+- (\S+\.js)$/gm)) includes.push(it[1]);
  const before = ['assert.js', 'sta.js', ...includes].map(harness).join('\n');
  vm.runInContext(before + (write ? HOOK : ''), context, { timeout: 10000 });
  vm.runInContext((/flags:.*onlyStrict/.test(about) ? '"use strict";' : '') + text, context, { timeout: 10000 });
}

// Printable ASCII but for the backslash stands for itself.
const written = text => Array.from({ length: text.length }, (_, i) => text.charCodeAt(i))
  .map(it => it > 0x20 && it < 0x7f && it !== 0x5c ? String.fromCharCode(it) : '\\' + it.toString(16).padStart(4, '0')).join('');

const cases = new Map(), leftOut = [];
let ran = 0;
for (const file of FOLDERS.flatMap(files)) {
  // Their lists are read by run.sh itself.
  if (/\/generated\//.test(file)) continue;
  const text = fs.readFileSync(path.join(test262, 'test', file), 'utf8');
  const about = /\/\*---([\s\S]*?)---\*\//.exec(text)?.[1] ?? '';
  // A file that must not parse has no matches. run.sh reads those with a literal.
  if (/negative:/.test(about)) continue;
  const needs = /\$262\.|createRealm|CanBlock/.test(text) ? 'it needs another realm or agent'
    : /flags:.*(async|module)/.test(about) ? 'it is a module or asynchronous'
    : /regexp-legacy|regexp-buffer-boundaries|regexp-duplicate-named-groups-x/.test(about) ? 'it tests a proposal' : '';
  if (needs) { leftOut.push([file, needs]); continue; }
  try { run(text, about); } catch (error) {
    leftOut.push([file, 'V8 fails it: ' + String(error?.message ?? error).split('\n')[0].replace(/[^\x20-\x7e]/g, '?')]);
    continue;
  }
  ran++;
  try {
    run(text, about, (source, flags, text, start) => {
      if (text.length > LENGTH || source.length > PATTERN) return;
      const sticky = flags.includes('y'), from = sticky || flags.includes('g') ? Math.min(Math.max(Math.trunc(start) || 0, 0), 2 ** 32) : 0;
      if (from > text.length) return;
      const kept = [...flags].filter(it => 'imsuv'.includes(it)).join('');
      const key = written(source) + '\t' + kept, one = [sticky ? 'at' : 'from', from, written(text)].join('\t');
      if (!cases.has(key)) cases.set(key, new Map());
      const all = cases.get(key);
      if (all.has(one) || all.size >= CASES) return;
      const again = new RegExp(source, kept + 'd' + (sticky ? 'y' : 'g'));
      again.lastIndex = from;
      const found = again.exec(text);
      all.set(one, found ? found.indices.map(it => it ? it.join('-') : '?').join(' ') : 'none');
    });
  } catch { /* A file that looks at \`exec\` itself fails with another one. What it asked before is right. */ }
}
const lines = [...cases].flatMap(([key, all]) => [...all].map(([one, result]) => key + '\t' + one + '\t' + result));
fs.writeFileSync(path.join(out, 'matches.txt'), lines.join('\n') + '\n');
fs.writeFileSync(path.join(out, 'left-out.txt'), leftOut.map(it => it.join('\t')).join('\n') + '\n');
console.log(`Node.js ${process.version}, V8 ${process.versions.v8}: ${ran} files, ${cases.size} patterns, ${lines.length} cases, ${leftOut.length} files left out`);
