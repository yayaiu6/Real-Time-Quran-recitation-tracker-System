const { test } = require('node:test');
const assert = require('node:assert/strict');
require('../web/js/qvp.js');

test('QVP web page exposes the reflow row methods used by the Dart backend', () => {
  const page = Object.create(globalThis.QVP.QvpPage.prototype);
  page.wordRow = (word) => word === 12 ? 3 : null;
  page.rowWords = (row) => row === 3 ? [12, 13] : [];
  assert.equal(page.layoutWordRow(12), 3);
  assert.equal(page.layoutWordRow(99), null);
  assert.deepEqual(page.layoutRowWords(3), Uint32Array.of(12, 13));
  assert.deepEqual(page.layoutRowWords(99), new Uint32Array());
});
