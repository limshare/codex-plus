const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, '..', 'src', 'codex', 'new-chat-button.ps1'), 'utf8');
const start = source.indexOf('  const lastKnownBranchByThreadId = new Map();');
const end = source.indexOf('\n  function syncPersistentBranchLabels()', start);
assert.ok(start >= 0 && end > start, 'branch resolver and its per-thread cache should be present');

let branch = 'main';
const row = {
  getAttribute(name) {
    if (name === 'data-app-action-sidebar-thread-id') return 'local:thread-1';
    if (name === 'data-codex-plus-thread-id') return null;
    if (name === 'data-codex-plus-thread-branch') return null;
    return null;
  },
  closest() { return null; }
};
const root = { querySelector() { return null; } };
const context = {
  COMPOSER_ROOT_SELECTOR: '[composer-root]',
  normalizeText: value => String(value || '').trim(),
  findComposerRoot: () => root,
  isVisibleElement: () => true,
  currentComposerConversationId: () => 'local:thread-1',
  currentProjectName: () => 'codex-plus',
  document: {
    querySelectorAll(selector) {
      return selector === '[composer-root]' ? [root] : [row];
    }
  },
  window: {
    __CODEX_PLUS_SIDEBAR_PAGING: {
      getThreadBranchById: () => branch,
      isManagedWorktreeThreadById: () => false
    }
  }
};
vm.createContext(context);
vm.runInContext(`${source.slice(start, end)}\nglobalThis.resolveBranch = currentBranchName;`, context);

assert.equal(context.resolveBranch(), 'main');
branch = 'unknown';
assert.equal(context.resolveBranch(), 'main', 'a temporary unknown must preserve the last known branch');
branch = 'feature/new-work';
assert.equal(context.resolveBranch(), 'feature/new-work', 'a real branch change should replace the cached value');
branch = 'unknown';
assert.equal(context.resolveBranch(), 'feature/new-work');

console.log('Persistent branch fallback tests passed.');
