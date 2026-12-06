// Stessa fixture UTF-8 del laboratorio Pascal; nessuna dipendenza npm.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { performance } from 'node:perf_hooks';

const [mode, countText, repetitionsText, fixturePath] = process.argv.slice(2);
const count = Number(countText);
const repetitions = Number(repetitionsText);
assert(['node-stringify', 'node-parse'].includes(mode));
assert(Number.isSafeInteger(count) && count > 0 && count <= 4096);
assert(Number.isSafeInteger(repetitions) && repetitions > 0 && repetitions <= 65536);
assert(count * repetitions <= 4194304);
const input = readFileSync(fixturePath);
const rows = JSON.parse(input.toString('utf8'));
assert.equal(rows.length, count);
let output;
let bytes = 0;

// Include conversione UTF-8 al confine di un servizio.
// Warm-up esplicito; il GC rimane nella misura.
function operation() {
  if (mode === 'node-stringify') {
    output = Buffer.from(JSON.stringify(rows), 'utf8');
    return output.length;
  }
  output = JSON.parse(input.toString('utf8'));
  assert.equal(output.length, count);
  return input.length;
}
for (let i = 0; i < 100; i++) operation();
output = undefined;
const start = performance.now();
for (let i = 0; i < repetitions; i++) bytes += operation();
const elapsed = performance.now() - start;
if (mode === 'node-stringify') {
  assert.deepEqual(JSON.parse(output.toString('utf8')), rows);
  assert.deepEqual(output, input);
} else {
  assert.deepEqual(output, rows);
}
console.log('RESULT mode=' + mode + ' rows=' + count +
  ' repetitions=' + repetitions + ' elapsed_ms=' + elapsed.toFixed(3) +
  ' bytes=' + bytes);
