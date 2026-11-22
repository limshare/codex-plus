const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

const source = fs.readFileSync('src/codex/auto-continue.ps1', 'utf8');
const start = source.indexOf('  const localManagerCache =');
const end = source.indexOf('  const LOCAL_TURN_START_TIMEOUT_MS', start);
assert.ok(start >= 0 && end > start);
function lookupFor(getReactScope) {
  const context = { getReactScope };
  vm.runInNewContext(source.slice(start, end) + '\nglobalThis.lookup = getLocalManager;', context);
  return context.lookup;
}

// Current Codex's local request client no longer has hydrateBackgroundThreads.
const manager = { hostId: 'local', sendRequest() {} };
const unsafeFamily = {};
const hostFamily = {};
let reads = 0;
const scope = {
  node: { familyBindings: new Map([
    [unsafeFamily, new Map([['thread-specific-selector', {}]])],
    [hostFamily, new Map([['local', {}]])]
  ]) },
  get(family, key) {
    reads++;
    assert.equal(family, hostFamily, 'must not instantiate unrelated selector state');
    assert.equal(key, 'local');
    return manager;
  }
};
const lookup = lookupFor(() => scope);
assert.equal(lookup(), manager);
assert.equal(lookup(), manager);
assert.equal(reads, 1, 'cache successful discovery instead of resolving state repeatedly');

// A read can append new families. Discovery must finish over its initial
// candidates, without following a map that grows during iteration.
let growingReads = 0;
const growingScope = {
  node: { familyBindings: new Map([[{}, new Map([['local', {}]])]]) },
  get() {
    growingReads++;
    assert.ok(growingReads <= 1, 'live map iteration would keep creating state');
    this.node.familyBindings.set({}, new Map([['local', {}]]));
    return null;
  }
};
assert.equal(lookupFor(() => growingScope)(), null);
assert.equal(growingReads, 1);

// Mounting can finish later: do not cache misses or reuse a previous scope.
let mounted = false;
let currentScope = { node: scope.node, get: () => mounted ? manager : null };
const delayedLookup = lookupFor(() => currentScope);
assert.equal(delayedLookup(), null);
mounted = true;
assert.equal(delayedLookup(), manager);
currentScope = { node: scope.node, get: () => ({ hostId: 'remote', sendRequest() {} }) };
assert.equal(delayedLookup(), null, 'must not send a local continuation through a remote client');

const legacy = { sendRequest() {}, hydrateBackgroundThreads() {} };
const legacyScope = { node: scope.node, get: () => legacy };
assert.equal(lookupFor(() => legacyScope)(), legacy);
assert.equal(lookupFor(() => null)(), null);
console.log('Auto-continue manager lookup regressions passed.');
