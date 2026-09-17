const { readFileSync } = require('node:fs');
const { runInNewContext } = require('node:vm');
const assert = require('node:assert/strict');

const source = readFileSync(require('node:path').join(__dirname, '../src/codex/sidebar-paging.ps1'), 'utf8');
const guard = source.slice(source.indexOf('  let syntheticNavigationReveal = null;'), source.indexOf('  async function navigateThreadThroughCodex'));
const listeners = {};
class Element {
  constructor(id, sidebar = true, synthetic = false) { Object.assign(this, { id, sidebar, synthetic, calls: [] }); }
  closest(selector) {
    if (selector.includes('sidebar-scroll')) return this.sidebar ? this : null;
    if (selector.includes('synthetic-row')) return this.synthetic ? this : null;
    return this.id ? this : null;
  }
  getAttribute() { return this.id; }
  scrollIntoView(...args) { this.calls.push(args); }
}
const context = { Element, Date, normalizeThreadId: id => id?.replace(/^local:/, ''), document: { addEventListener(type, listener) { listeners[type] = listener; } } };
runInNewContext(`const SIDEBAR_ROOT_SELECTOR = '[data-app-action-sidebar-scroll]'; const SYNTHETIC_ROW_ATTR = 'data-codex-plus-sidebar-synthetic-row'; ${guard}
globalThis.arm = (expiresAt = Date.now() + 20000) => syntheticNavigationReveal = { threadId: 'target', expiresAt };`, context);
const native = new Element('local:target');
context.arm();
native.scrollIntoView({ block: 'center' });
native.scrollIntoView({ block: 'center' }); // delayed ResizeObserver reveal
assert.equal(native.calls.length, 0);
for (const row of [new Element('other'), new Element('target', false), new Element('target', true, true)]) {
  row.scrollIntoView({ block: 'nearest' });
  assert.deepEqual(row.calls, [[{ block: 'nearest' }]]);
}
for (const type of ['pointerdown', 'wheel', 'touchstart', 'keydown']) {
  context.arm();
  listeners[type]({ target: native });
  native.scrollIntoView();
}
assert.equal(native.calls.length, 4);
context.arm(Date.now() - 1);
native.scrollIntoView();
assert.equal(native.calls.length, 5);
console.log('Sidebar navigation scroll guard tests passed.');
