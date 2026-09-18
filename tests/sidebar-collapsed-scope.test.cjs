const { readFileSync } = require('node:fs');
const { runInNewContext } = require('node:vm');
const assert = require('node:assert/strict');
const path = require('node:path');

const source = readFileSync(path.join(__dirname, '../src/codex/sidebar-paging.ps1'), 'utf8');
const functions = source.slice(source.indexOf('  function getReactFiberFromSubtree('), source.indexOf('  function getReactRouterNavigatorFromSidebar('));
const scope = { node: { store: {} }, get() {}, set() {} };
const provider = { memoizedState: { memoizedState: { current: scope } } };
const element = () => ({ fiber: { return: provider }, querySelectorAll: () => [] });
const sidebar = element();
const toggle = element();
let rows = [];
let roots = [sidebar];
let toggles = [toggle];
const context = {
  SIDEBAR_ROOT_SELECTOR: '[data-app-action-sidebar-scroll]',
  getReactFiberForElement: element => element?.fiber,
  document: { querySelectorAll(selector) {
    if (selector === '[data-app-action-sidebar-scroll]') return roots;
    if (selector === '[data-app-action-sidebar-section-toggle]') return toggles;
    return rows;
  } }
};
runInNewContext(functions, context);
assert.equal(context.getAppScopeFromSidebar(), scope, 'All sections collapsed: discover the scope without mounted rows');
roots = [];
assert.equal(context.getAppScopeFromSidebar(), scope, 'Section controls can provide the scope while the scroll root is absent');
toggles = [];
assert.equal(context.getAppScopeFromSidebar(), null, 'An unmounted sidebar has no scope');
rows = [element()];
assert.equal(context.getAppScopeFromSidebar(), scope, 'Expanded native rows remain supported');
console.log('Collapsed sidebar scope tests passed.');
