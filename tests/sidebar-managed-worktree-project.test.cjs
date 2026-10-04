const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, '..', 'src', 'codex', 'sidebar-paging.ps1'), 'utf8');
assert.match(source, /normalizeThreadId\(props\?\.conversationId\) === threadId/, 'native row conversation metadata should be usable without a loaded summary');
assert.match(source, /reactInfo\?\.displayCwd/, 'managed worktree detection should use the native row display cwd when the catalog is unavailable');
const summaryStart = source.indexOf('  function getReactThreadSummaryForRow(');
const summaryEnd = source.indexOf('\n  function getNativePinnedThreadIds(', summaryStart);
assert.ok(summaryStart >= 0 && summaryEnd > summaryStart, 'native row summary resolver should be present');
const nativeRowInfo = vm.runInNewContext(
  `${source.slice(summaryStart, summaryEnd)}\ngetReactThreadSummaryForRow`,
  {
    getThreadIdForRow: () => 'local:thread-id',
    normalizeThreadId: (value) => String(value || '').replace(/^local:/, ''),
    getReactFiberCandidates: () => [{ memoizedProps: {
      conversationId: 'thread-id', threadSummary: null
    }, return: null }, { memoizedProps: {
      conversationId: 'thread-id', displayCwd: 'C:\\Users\\user\\.codex\\worktrees\\3be3\\rest',
      hoverCardProjectId: 'local-rest-id', hoverCardProjectLabel: 'rest', threadSummary: null
    }, return: null }],
    normalizeText: (value) => String(value || '').trim(),
    normalizeProjectId: (value) => String(value || '').trim().toLowerCase()
  }
)({});
assert.equal(nativeRowInfo.projectId, 'local-rest-id');
assert.equal(nativeRowInfo.projectTitle, 'rest');
assert.equal(nativeRowInfo.summary, null);
assert.match(nativeRowInfo.displayCwd, /worktrees.*rest/);
const start = source.indexOf('  function getManagedWorktreeProject(');
const end = source.indexOf('\n  function updateProjectThreadTimestamps(', start);
assert.ok(start >= 0 && end > start, 'managed-worktree resolver should be present');

const resolveProject = vm.runInNewContext(
  `${source.slice(start, end)}\ngetManagedWorktreeProject`,
  {
    normalizeProjectId: (value) => String(value || '').trim().replace(/\//g, '\\').replace(/\\+$/g, '').toLowerCase(),
    normalizeText: (value) => String(value || '').trim()
  }
);

const restProjects = new Map([
  ['local-rest-id', 'rest'],
  ['local-other-id', 'other']
]);
const managedCwd = 'C:\\Users\\user\\.codex\\worktrees\\3be3\\rest';
assert.equal(resolveProject(managedCwd, restProjects)?.id, 'local-rest-id');
assert.equal(resolveProject(managedCwd, restProjects)?.title, 'rest');
assert.equal(resolveProject('C:\\Users\\user\\Documents\\code\\rest worktree\\rest', restProjects), null);
assert.equal(resolveProject('C:\\Users\\user\\other\\worktrees\\3be3\\rest', restProjects), null);
assert.equal(resolveProject(managedCwd, new Map([['first', 'rest'], ['second', 'rest']])), null);
assert.equal(resolveProject('C:\\Users\\user\\.codex\\worktrees\\3be3\\unknown', restProjects), null);

const threadStart = source.indexOf('  function isManagedWorktreeThreadById(');
const threadEnd = source.indexOf('\n  function getLiveThreadTimestampMsById(', threadStart);
assert.ok(threadStart >= 0 && threadEnd > threadStart, 'managed-worktree thread detection should be present');
let currentCwd = managedCwd;
let recordAvailable = true;
const isManagedThread = vm.runInNewContext(
  `${source.slice(threadStart, threadEnd)}\nisManagedWorktreeThreadById`,
  {
    normalizeThreadId: (value) => String(value || '').trim().toLowerCase(),
    getLiveSidebarCatalog: () => ({}),
    getLiveThreadRecordById: () => recordAvailable ? { cwd: currentCwd } : null,
    getNativeThreadRows: () => [],
    getReactThreadSummaryForRow: () => ({ displayCwd: currentCwd }),
    normalizeProjectId: (value) => String(value || '').trim().replace(/\//g, '\\').replace(/\\+$/g, '').toLowerCase()
  }
);
assert.equal(isManagedThread('thread-id'), true);
recordAvailable = false;
assert.equal(isManagedThread('thread-id'), true, 'native row cwd should identify a managed worktree without the live catalog');
currentCwd = 'C:\\Users\\user\\Documents\\code\\rest worktree\\rest';
assert.equal(isManagedThread('thread-id'), false);
assert.equal(isManagedThread(''), false);

assert.ok(source.includes("kind: existing.kind === 'project' || nativeEntry.kind === 'project' ? 'project' : 'task'"),
  'native project metadata should not be overwritten by a stale task catalog entry');
console.log('Managed worktree project classification checks passed.');
