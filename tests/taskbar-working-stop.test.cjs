const { readFileSync } = require('node:fs');
const { runInNewContext } = require('node:vm');
const assert = require('node:assert/strict');
const source = readFileSync(require('node:path').join(__dirname, '../src/codex/sidebar-paging.ps1'), 'utf8');
const contextBadgeSource = readFileSync(require('node:path').join(__dirname, '../src/codex/context-badge.ps1'), 'utf8');
const diagnostics = source.slice(source.indexOf('  function getTaskbarWorkingDiagnostics()'), source.indexOf('  function hasTaskbarNeedsInput()'));
const reporter = source.slice(source.indexOf('  let lastReportedTaskbarState'), source.indexOf('  const nativeThreadWorkingCache'));

for (const reason of ['completed', 'interrupted', 'cancelled', 'failed']) {
  const states = new Map([['first', true], ['second', true]]);
  const timers = new Map(), reports = [];
  let sequence = 0;
  const context = {
    // Deliberately retain stale active catalog entries and native markers.
    getWorkingThreadIds: () => new Set(states.keys()),
    getLiveSidebarCatalog: () => ({ scope: {} }),
    getThreadHydrationManager: () => ({ getThreadExecutionState: id => ({ inProgress: states.get(id) }) }),
    getLiveThreadRecordById: () => ({}),
    getLiveThreadStatus: () => ({ type: 'active' }),
    normalizeThreadId: id => id,
    document: { querySelectorAll: () => [...states.keys()].map(id => ({ getAttribute: () => id })) },
    getTaskbarNeedsInputCount: () => 0,
    getTaskbarUnreadCount: () => 2,
    immediateComposerWorkingThreadId: '',
    composerIdleThreadIds: new Set(),
    CustomEvent: class { constructor(name, options) { this.detail = options.detail; } },
    window: {
      setTimeout(fn, delay) { assert.equal(delay, 1000); timers.set(++sequence, fn); return sequence; },
      clearTimeout(id) { timers.delete(id); },
      dispatchEvent(event) { reports.push(JSON.parse(event.detail)); }
    }
  };
  runInNewContext(diagnostics + reporter, context);
  const tick = () => {
    assert.equal(timers.size, 1, `${reason}: exactly one pending check`);
    const [id, callback] = timers.entries().next().value;
    timers.delete(id); callback();
  };
  context.reportTaskbarNeedsInput();
  tick();
  assert.equal(reports.length, 1, 'Unchanged states do not spam the manager');
  states.set('first', false); tick();
  assert.equal(reports.at(-1).working_count, 1, 'Other work keeps the indicator on');
  states.set('second', false); tick();
  assert.equal(reports.at(-1).working, false, `${reason}: last task stopping clears working`);
  assert.equal(reports.at(-1).unread_count, 2, 'Unread status is preserved');
  assert.equal(timers.size, 0, 'No polling while idle');
  states.set('first', true); context.reportTaskbarNeedsInput();
  assert.equal(reports.at(-1).working, true, 'A new turn starts checking again');
  states.set('first', false); context.reportTaskbarNeedsInput();
  assert.equal(timers.size, 0, 'An immediate completion event cancels the check');
}

const immediateContext = {
  immediateComposerWorkingThreadId: 'current-thread',
  composerIdleThreadIds: new Set(),
  getWorkingThreadIds: () => new Set(),
  getLiveSidebarCatalog: () => ({ scope: {} }),
  getThreadHydrationManager: () => ({ getThreadExecutionState: () => ({ inProgress: false }) }),
  getLiveThreadRecordById: () => ({}),
  getLiveThreadStatus: () => ({ type: 'active' }),
  normalizeThreadId: id => id,
  document: { querySelectorAll: () => [] }
};
const immediate = runInNewContext(diagnostics + 'getTaskbarWorkingDiagnostics()', immediateContext);
assert.equal(immediate.working_count, 1, 'The chat-title composer signal starts working immediately even while manager state lags');
assert.deepEqual(Array.from(immediate.candidate_ids), ['current-thread']);
assert.match(contextBadgeSource, /dispatchEvent\(new CustomEvent\('codex-plus-active-thread-working'/,
  'Chat-title progress must publish the low-latency active-thread event');
assert.match(source, /addEventListener\('codex-plus-active-thread-working', handleImmediateComposerWorkingState\)/,
  'Sidebar paging must consume the low-latency chat-title event');

const composerIdleContext = {
  immediateComposerWorkingThreadId: '',
  composerIdleThreadIds: new Set(['current-thread']),
  getWorkingThreadIds: () => new Set(['current-thread']),
  getLiveSidebarCatalog: () => ({ scope: {} }),
  getThreadHydrationManager: () => ({ getThreadExecutionState: () => ({ inProgress: true }) }),
  getLiveThreadRecordById: () => ({}),
  getLiveThreadStatus: () => ({ type: 'active' }),
  normalizeThreadId: id => id,
  document: { querySelectorAll: () => [] }
};
const afterComposerStop = runInNewContext(diagnostics + 'getTaskbarWorkingDiagnostics()', composerIdleContext);
assert.equal(afterComposerStop.working_count, 0,
  'A definitive composer idle state clears stale execution and active-row signals');
assert.equal(afterComposerStop.threads[0].composer_idle, true);
assert.match(contextBadgeSource, /composerResponseKnown: composerProgressKnown/,
  'The session monitor must expose whether the live composer supplied an authoritative state');
assert.match(contextBadgeSource, /return displayState\.isResponseInProgress === true;/,
  'A definitive composer idle state must override stale manager flags');
console.log('Working-state completion, interruption, cancellation and failure checks passed.');
