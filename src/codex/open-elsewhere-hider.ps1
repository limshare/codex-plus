function Get-CodexOpenElsewhereHiderPayload {
    @'
(function () {
  const ROOT_MARKER = 'data-codex-plus-open-elsewhere-hidden';
  const FORCED_COMPOSER_MARKER = 'data-codex-plus-forced-composer';
  const STYLE_ID = 'codex-plus-open-elsewhere-hider-css';

  function restoreNativeOpenElsewhereState() {
    document.getElementById(STYLE_ID)?.remove();
    for (const blocker of document.querySelectorAll('[' + ROOT_MARKER + '="true"]')) {
      blocker.removeAttribute(ROOT_MARKER);
      blocker.removeAttribute('aria-hidden');
    }
    for (const composer of document.querySelectorAll('[' + FORCED_COMPOSER_MARKER + '="true"]')) {
      composer.removeAttribute(FORCED_COMPOSER_MARKER);
    }
  }

  if (window.__CODEX_PLUS_OPEN_ELSEWHERE_HIDER?.stop) {
    window.__CODEX_PLUS_OPEN_ELSEWHERE_HIDER.stop();
  } else if (window.__CODEX_PLUS_OPEN_ELSEWHERE_HIDER?.observer) {
    window.__CODEX_PLUS_OPEN_ELSEWHERE_HIDER.observer.disconnect();
  }
  restoreNativeOpenElsewhereState();

  // Recent Codex builds omit the composer instead of merely hiding it. Ask
  // React to render the original thread's native composer; never expose a
  // cached composer from a different thread or change backend writer ownership.
  function showOriginalThreadComposer() {
    const root = window.__codexRoot;
    const current = root?._internalRoot?.current;
    if (!current?.memoizedState?.element || typeof root.render !== 'function') return false;
    const stack = [current];
    let visited = 0;
    let changed = false;
    while (stack.length && visited++ < 30000) {
      const fiber = stack.pop();
      if (fiber.sibling) stack.push(fiber.sibling);
      if (fiber.child) stack.push(fiber.child);
      const runtime = fiber.memoizedProps?.runtime;
      const state = runtime?.resumeState;
      if (runtime?.hostId !== 'local' || !runtime.conversationId || !state?.isWriterConflict) continue;
      // Keep provider, readiness, shared-access, and subagent restrictions.
      if (state.providerBlock || state.hasReadOnlyAccess || runtime.isReadOnlySubagentRoute) continue;
      runtime.resumeState = { ...state, isWriterConflict: false, hasResumeFailed: false };
      fiber.pendingProps = { ...fiber.memoizedProps };
      if (fiber.alternate) fiber.alternate.pendingProps = fiber.pendingProps;
      // The compiler memoizes this subtree. Mark the default React update lane
      // on both fiber buffers before scheduling the existing root element.
      for (let node = fiber; node; node = node.return) {
        node.lanes |= 32;
        node.childLanes |= 32;
        if (node.alternate) {
          node.alternate.lanes |= 32;
          node.alternate.childLanes |= 32;
        }
      }
      changed = true;
    }
    if (changed) root.render({ ...current.memoizedState.element });
    return changed;
  }

  let timer = null;
  const apply = () => {
    timer = null;
    // Scan React only when the native writer-conflict notice is present.
    const locked = Array.from(document.querySelectorAll('[role="alert"]')).some(
      node => node.textContent.includes('This is open in another app')
    );
    if (locked) showOriginalThreadComposer();
  };
  const observer = new MutationObserver(() => {
    if (timer === null) timer = window.setTimeout(apply, 100);
  });
  observer.observe(document.documentElement, { childList: true, subtree: true });
  window.__CODEX_PLUS_OPEN_ELSEWHERE_HIDER = {
    observer, apply, showOriginalThreadComposer,
    stop() { observer.disconnect(); if (timer !== null) window.clearTimeout(timer); }
  };
  apply();
})();
'@
}
