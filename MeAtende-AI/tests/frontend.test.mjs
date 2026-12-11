import test from 'node:test';
import assert from 'node:assert/strict';
import { lineChart, barChart, hBarChart, donut, funnelChart, sparkline } from '../js/charts.js';
import { num, pct } from '../js/utils.js';

const noNaN = (html) => assert.ok(!String(html).includes('NaN'), `não deve conter NaN: ${html}`);

test('gráficos com dados vazios/nulos/NaN mostram estado vazio sem quebrar', () => {
  for (const data of [[], null, undefined, [NaN, null, undefined]]) {
    noNaN(lineChart({ data }));
    noNaN(barChart({ data }));
    noNaN(sparkline(data));
  }
  noNaN(hBarChart({ data: [], labels: [] }));
  noNaN(hBarChart({ data: [NaN], labels: ['x'] }));
  noNaN(donut({ value: NaN }));
  noNaN(donut({ value: null }));
  noNaN(funnelChart({ stages: [], values: [] }));
  noNaN(funnelChart({ stages: ['a'], values: [NaN] }));
});

test('gráficos com um ponto e valores válidos renderizam', () => {
  assert.match(lineChart({ data: [10] }), /<svg/);
  assert.match(barChart({ data: [0, 5] }), /<svg/);
  assert.match(donut({ value: 50, label: '50%' }), /50%/);
});

test('num/pct de NaN viram travessão', () => {
  assert.equal(num(NaN), '—');
  assert.equal(pct(NaN), '—');
});

import { readFileSync } from 'node:fs';

test('menu lateral nunca é escondido pelo reveal cinematográfico (regressão v1.2.0)', () => {
  const cine = readFileSync(new URL('../js/cinematic.js', import.meta.url), 'utf8');
  const autoTag = cine.slice(cine.indexOf('function autoTag'));
  assert.ok(!autoTag.includes("'.nav-item'") && !autoTag.includes(', .nav-item'),
    'autoTag não pode marcar .nav-item com data-cine');
  const reveal = cine.slice(cine.indexOf('function revealIn'), cine.indexOf('export function disconnectCinematic'));
  assert.ok(!reveal.includes('observer.disconnect()'),
    'revealIn não pode desconectar o observer (cancelava a revelação do menu)');
  const css = readFileSync(new URL('../css/cinematic.css', import.meta.url), 'utf8');
  assert.match(css, /\.sidebar \[data-cine\][\s\S]*?opacity:\s*1/);
});
