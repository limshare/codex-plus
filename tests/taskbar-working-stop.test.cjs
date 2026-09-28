const { readFileSync } = require('node:fs');
const { runInNewContext } = require('node:vm');
const assert = require('node:assert/strict');
const source = readFileSync(require('node:path').join(__dirname, '../src/codex/sidebar-paging.ps1'), 'utf8');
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
console.log('Working-state completion, interruption, cancellation and failure checks passed.');
