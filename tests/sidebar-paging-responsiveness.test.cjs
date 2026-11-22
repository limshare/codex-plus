const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const source = fs.readFileSync(path.join(__dirname, '../src/codex/sidebar-paging.ps1'), 'utf8');
function section(start, end) {
  const a = source.indexOf(start), b = source.indexOf(end, a);
  assert.ok(a >= 0 && b > a, start);
  return source.slice(a, b);
}
const attrs = new Map();
const more = {textContent: 'Show more', hidden: false};
const less = {textContent: 'Show less', hidden: true};
const pager = {
  hidden: false, style: {display: 'flex'}, nextSibling: null,
  querySelector: selector => selector.includes('"more"') ? more : less
};
const rows = Array.from({length: 100}, (_, id) => ({id, hidden: false}));
const list = {
  hasAttribute: () => false,
  querySelector: () => pager,
  insertBefore(node, before) { assert.equal(node, pager); pager.nextSibling = before; }
};
pager.parentElement = list;
let scans = 0, timestamps = 0, disconnects = 0, reconnects = 0, labels = 0;
const context = {
  reconciliationCache: null, observing: true,
  disconnect() { context.observing = false; disconnects++; },
  observe() { context.observing = true; reconnects++; },
  Map, WeakMap, PAGE_SIZE: 3, PAGER_ATTR: 'pager', ACTION_ATTR: 'action', SYNTHETIC_LIST_ATTR: 'synthetic',
  THREAD_PRELOAD_ENABLED: false,
  readLoaded: () => Number(attrs.get('loaded') || 0),
  writeLoaded: (_, n) => attrs.set('loaded', n),
  getSidebarRows: () => rows,
  getThreadBaseLabel: row => `Thread ${row.id}`,
  formatThreadLabel: row => `Thread ${row.id}`,
  setThreadLabel: () => { labels++; },
  stripThreadTimestampSuffix: label => label,
  setVisible: (row, visible) => { row.hidden = !visible; },
  bindSingleActivation: (button, fn) => { button.activate = fn; },
  event: {preventDefault(){}, stopPropagation(){}, stopImmediatePropagation(){}},
  sortSidebarRows: (_, rows) => rows.sort((a,b) => context.getSidebarRowTimestampMs(a) - context.getSidebarRowTimestampMs(b)),
  getSidebarRowTimestampMs: row => context.getReconciliationRowValue('timestamp', row, () => {
    timestamps++;
    context.getReconciliationValue('catalog', () => { scans++; return {}; });
    return row.id;
  })
};
vm.createContext(context);
vm.runInContext(section('  function getReconciliationValue(', '  function textOf(') +
  section('  function renderSidebarSection(', '  function apply()'), context);
const visible = () => rows.filter(row => !row.hidden).length;
function render() {
  const before = scans;
  context.renderSidebarSection(list, 3, 'tasks');
  assert.equal(scans - before, 1, 'one catalog snapshot per render, including sort comparisons');
  assert.equal(context.reconciliationCache, null, 'snapshot expires after each render');
  assert.equal(context.observing, true, 'observer is restored');
}
render();
assert.equal(visible(), 3);
assert.equal(timestamps, rows.length, 'sort and label rendering share row timestamp reads');
for (let i = 1; i <= 3; i++) {
  const before = scans;
  more.activate(context.event);
  assert.equal(scans - before, 1, 'Show more must share its catalog reads');
  assert.equal(visible(), 3 + 3 * i, 'each click reveals one page');
}
less.activate(context.event);
assert.equal(visible(), 3, 'Show less restores the initial page');
assert.equal(context.readLoaded(), 0);
assert.equal(disconnects, 5, 'direct renders suspend observer feedback');
assert.equal(reconnects, 5);
assert.equal(labels, rows.length * 5);

const outerCache = new Map();
context.reconciliationCache = outerCache;
context.observing = false;
context.renderSidebarSection(list, 3, 'tasks');
context.renderSidebarSection(list, 3, 'tasks');
assert.equal(context.reconciliationCache, outerCache, 'full apply keeps its shared cache');
assert.equal(disconnects, 5, 'nested rendering must not reconnect a suspended observer');
assert.equal(context.observing, false);

// Recents pages entire thread trees and skips native sorting; its direct
// render must get the same cache scope and preserve group visibility.
context.reconciliationCache = null;
context.observing = true;
context.SYNTHETIC_LIST_ATTR = 'synthetic';
context.THREAD_TREE_ROOT_ATTR = 'root';
context.normalizeThreadId = value => String(value || '');
context.getThreadIdForRow = row => String(row.id);
context.isAlwaysVisibleSyntheticThreadRow = () => false;
context.syncStartupThreadPreloadIndicators = () => {};
list.hasAttribute = () => true;
for (const row of rows) row.getAttribute = name => name === 'root' ? String(row.id) : null;
context.writeLoaded(list, 0);
const beforeRecents = scans;
context.renderSidebarSection(list, 3, 'threads');
assert.equal(visible(), 3);
more.activate(context.event);
assert.equal(visible(), 6, 'Recents reveals three more roots');
less.activate(context.event);
assert.equal(visible(), 3, 'Recents collapses back to three roots');
assert.equal(scans - beforeRecents, 3, 'each Recents activation scans the catalog once');

context.reconciliationCache = null;
context.observing = true;
context.getSidebarRows = () => { throw Error('detached list'); };
assert.throws(() => context.renderSidebarSection(list, 3, 'tasks'), /detached list/);
assert.equal(context.reconciliationCache, null, 'failure must not leak a stale catalog');
assert.equal(context.observing, true, 'failure must restore observation');
console.log('Sidebar paging responsiveness regressions passed.');
