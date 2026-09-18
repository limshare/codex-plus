const { readFileSync } = require('node:fs');
const { runInNewContext } = require('node:vm');
const assert = require('node:assert/strict');
const source = readFileSync(require('node:path').join(__dirname, '../src/codex/sidebar-paging.ps1'), 'utf8');
const guard = source.slice(source.indexOf('  let releaseRecentTasksGuard'), source.indexOf('  async function navigateThreadThroughCodex'));
let expanded = false, clicks = 0, observer, timeout;
const listeners = new Map();
const toggle = { click() { clicks++; expanded = false; } };
const context = {
  findSidebarSectionToggle: () => toggle,
  getSidebarSectionToggleExpanded: () => expanded,
  getSidebarSectionKeyForToggle: node => node === toggle ? 'tasks' : 'projects',
  SIDEBAR_ROOT_SELECTOR: 'sidebar', THREAD_NAVIGATION_TIMEOUT_MS: 20000,
  window: { setTimeout(fn) { timeout = fn; return 1; }, clearTimeout() {} },
  document: {
    querySelector: () => ({}),
    addEventListener: (name, fn) => listeners.set(name, fn),
    removeEventListener: name => listeners.delete(name)
  },
  MutationObserver: class {
    constructor(fn) { this.notify = fn; this.active = true; observer = this; }
    observe() {} disconnect() { this.active = false; }
  }
};
runInNewContext(guard, context);
context.preserveCollapsedTasksForNavigation();
expanded = true; observer.notify();
assert.equal(expanded, false, 'Native expansion during loading is reverted');
observer.notify(); expanded = true; observer.notify();
assert.equal(clicks, 2, 'Delayed native expansion is also reverted');
listeners.get('keydown')({ type: 'keydown', key: 'ArrowDown', target: { closest: () => toggle } });
assert.equal(observer.active, true);
listeners.get('pointerdown')({ type: 'pointerdown', target: { closest: () => toggle } });
assert.equal(observer.active, false, 'User can explicitly open Tasks');
expanded = true;
context.preserveCollapsedTasksForNavigation();
assert.equal(listeners.size, 0, 'Already expanded Tasks stays expanded');
expanded = false;
context.preserveCollapsedTasksForNavigation();
const oldObserver = observer;
context.preserveCollapsedTasksForNavigation();
assert.equal(oldObserver.active, false, 'Next navigation cleans up the old observer');
timeout();
assert.equal(observer.active, false);
assert.equal(listeners.size, 0);
console.log('Recents collapsed Tasks navigation tests passed.');
