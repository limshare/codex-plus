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

// Verify WeakMap-backed manager lookup only probes preferred host keys ('local', 'codex', 'remote')
// and never evaluates unrelated selector family keys during sidebar catalog resolution.
const managerStart = source.indexOf('  function getThreadHydrationManager(');
const managerEnd = source.indexOf('\n  async function preloadStartupThreads(', managerStart);
assert.ok(managerStart >= 0 && managerEnd > managerStart, 'hydration manager function should be present');
const localManager = {
  getConversation() { return null; },
  hydrateBackgroundThreads() { return Promise.resolve(); }
};
const badFamily = {};
const hostFamily = {};
let managerReads = 0;
const weakScope = {
  node: {
    cachedBindings: new WeakMap(),
    familyBindings: new Map([
      [badFamily, new Map([['pinnedTargets', {}], ['thread-1', {}]])],
      [hostFamily, new Map([['local', {}]])]
    ])
  },
  get(family, key) {
    managerReads += 1;
    if (family === badFamily) throw new Error('must not evaluate arbitrary family key: ' + key);
    if (family === hostFamily && key === 'local') return localManager;
    return null;
  }
};
const managerContext = {
  threadHydrationManagerCache: new WeakMap()
};
vm.runInNewContext(source.slice(managerStart, managerEnd), managerContext);
assert.equal(managerContext.getThreadHydrationManager(weakScope, false), localManager);
assert.equal(managerReads, 1, 'WeakMap-backed manager lookup should only read the matching local host key');

// Verify turn activity and updatedAt timestamps advance thread recency when recencyAt lags.
const turnTsStart = source.indexOf('  function getTurnLatestTimestampMs(');
const turnTsEnd = source.indexOf('\n  function addLiveThreadRecord(', turnTsStart);
const toTsStart = source.indexOf('  function toTimestampMs(');
const toTsEnd = source.indexOf('\n  function getThreadTitleElement(', toTsStart);
assert.ok(turnTsStart >= 0 && turnTsEnd > turnTsStart && toTsStart >= 0 && toTsEnd > toTsStart);
const tsContext = {
  Math, Number, Object, Array, Date,
  normalizeLiveThreadKey: v => String(v || '').trim().toLowerCase(),
  normalizeThreadId: v => String(v || '').trim().replace(/^local:/, ''),
  parseThreadTimestampMs: () => 1700000000000,
  getThreadGroupFromRow: () => null,
  getProjectGroupFromRow: () => null,
  normalizeText: v => String(v || '').trim(),
  textOf: () => '',
  getThreadTitleElement: () => null
};
vm.runInNewContext(
  `${source.slice(turnTsStart, turnTsEnd)}\n${source.slice(toTsStart, toTsEnd)}`,
  tsContext
);
assert.equal(
  tsContext.toTimestampMs('2026-11-17T09:38:04.000Z'),
  Date.parse('2026-11-17T09:38:04.000Z'),
  'toTimestampMs should parse ISO dateString values from native metaContent props'
);
assert.equal(
  tsContext.getLiveThreadTimestampMs({
    id: 'thread-1',
    key: 'local:thread-1',
    recencyAt: 1700000100000,
    updatedAt: 1700000500000
  }, null),
  1700000500000,
  'getLiveThreadTimestampMs should not ignore a newer updatedAt when recencyAt is stale'
);
assert.equal(
  tsContext.getLiveThreadTimestampMs({
    id: 'thread-1',
    key: 'local:thread-1',
    recencyAt: 1700000100000,
    updatedAt: 1700000100000,
    turns: [{
      turnStartedAtMs: 1700000100000,
      agentMessageCompletedAtMsById: { 'item-1': 1700000900000 }
    }]
  }, null),
  1700000900000,
  'getLiveThreadTimestampMs should advance to the latest completed assistant message timestamp'
);

console.log('Sidebar live catalog startup guard tests passed.');
