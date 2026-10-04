const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, '..', 'src', 'codex', 'sidebar-paging.ps1'), 'utf8');
const match = source.match(/  function getLiveThreadCatalogState\([\s\S]*?\n  }\n\n  function /);
assert.ok(match, 'live catalog function should be present');
const functionSource = match[0].slice(0, -'\n\n  function '.length);

let reads = 0;
let enumerations = 0;
const familyBindings = new Map([[{}, new Map([['bad', {}]])]]);
const scope = {
  node: {cachedBindings: new WeakMap(), familyBindings},
  get() { reads += 1; throw new TypeError('transient Codex selector'); }
};
const context = {
  scope,
  liveCatalogStateBinding: null,
  liveCatalogScope: null,
  liveCatalogStateLookupMissScope: null,
  liveCatalogStateLookupMissFamilyBindings: null,
  liveCatalogStateLookupMissFamilyCount: 0,
  getLiveBindingSource() { enumerations += 1; throw new Error('unsafe family enumeration'); },
  readLiveBinding() { reads += 1; throw new Error('unsafe store read'); },
  isLiveThreadCatalog() { return false; }
};
vm.createContext(context);
vm.runInContext(functionSource, context);
assert.equal(context.getLiveThreadCatalogState(scope), null);
assert.equal(reads, 0, 'WeakMap-backed startup must not evaluate unrelated bindings');
assert.equal(enumerations, 0, 'WeakMap-backed startup must not enumerate family members');

const catalogBinding = {};
const catalog = {threadKeys: ['local:example'], projectGroups: [], threadRecencyAtByKey: new Map()};
const legacyScope = {node: {cachedBindings: new Map([[catalogBinding, true]]), familyBindings: new Map()}, get() {}};
context.getLiveBindingSource = currentScope => currentScope.node.cachedBindings;
context.readLiveBinding = (_currentScope, binding) => binding === catalogBinding ? catalog : null;
context.isLiveThreadCatalog = value => value === catalog;
const result = context.getLiveThreadCatalogState(legacyScope);
assert.equal(result.state, catalog, 'enumerable legacy bindings should remain readable');

assert.match(source, /const holdCatalog = shouldHoldSidebarCatalog\(\);\s*if \(syntheticNavigationReveal && Date\.now\(\) >= syntheticNavigationReveal\.expiresAt\)\s*\{\s*syntheticNavigationReveal = null;/,
  'the synthetic navigation guard must expire before the catalog hold check');

console.log('Sidebar live catalog startup guard tests passed.');
