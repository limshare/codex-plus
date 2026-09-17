function Get-CodexAutoContinuePayload {
@'
(() => {
  if (window.__CODEX_PLUS_AUTO_CONTINUE) return;
  window.__CODEX_PLUS_AUTO_CONTINUE = true;

  const AUTO_EVENT = 'codex-plus-auto-continue';
  const AUTO_STATUS_EVENT = 'codex-plus-auto-continue-status';
  const AUTO_STATE_KEY = 'codex-plus-auto-continue-error-session';
  const CAPACITY_ERROR_PATTERN = /selected\s+model\s+is\s+at\s+capacity/i;
  const CAPACITY_FLAG_PATTERN = /(?:model[\s_-]*(?:at[\s_-]*)?capacity|server[\s_-]*(?:overload|busy)|overload(?:ed)?|model[\s_-]*unavailable)/i;
  const CAPACITY_RETRY_INTERVAL_MS = 500;
  const CAPACITY_RETRY_DELAY_MS = 60000;
  const CAPACITY_COUNTDOWN_ATTR = 'data-codex-plus-capacity-retry-countdown';

  const emitStatus = (detail) => {
    window.dispatchEvent(new CustomEvent(AUTO_STATUS_EVENT, { detail }));
  };

  const errorText = (error) => {
    const message = error?.message || error?.error || error;
    return String(message || 'unknown error').replace(/\s+/g, ' ').trim().slice(0, 240);
  };

  const normalizeText = (value) => String(value || '').replace(/\s+/g, ' ').trim();

  const isVisible = (element) => {
    if (!element || !element.isConnected) return false;
    const style = getComputedStyle(element);
    return style.display !== 'none'
      && style.visibility !== 'hidden'
      && element.getClientRects().length > 0;
  };

  const capacityRetryState = {
    fingerprint: '',
    nextRetryAt: 0,
    countdownElement: null
  };

  const removeCapacityCountdown = () => {
    capacityRetryState.countdownElement?.remove();
    capacityRetryState.countdownElement = null;
  };

  const renderCapacityCountdown = (match, remainingMs) => {
    let element = capacityRetryState.countdownElement;
    if (!element || !element.isConnected) {
      element = document.createElement('div');
      element.setAttribute(CAPACITY_COUNTDOWN_ATTR, 'true');
      element.setAttribute('role', 'status');
      element.setAttribute('aria-live', 'polite');
      Object.assign(element.style, {
        boxSizing: 'border-box',
        width: '100%',
        marginTop: '6px',
        padding: '6px 10px',
        border: '1px solid #d1d5db',
        borderRadius: '6px',
        background: '#f9fafb',
        color: '#374151',
        font: '12px system-ui',
        direction: 'ltr',
        textAlign: 'center'
      });
      capacityRetryState.countdownElement = element;
    }
    const parent = match.scope?.parentElement;
    if (parent && element.parentElement !== parent) {
      parent.insertBefore(element, match.scope.nextSibling);
    }
    const seconds = Math.max(0, Math.ceil(remainingMs / 1000));
    element.textContent = seconds > 0
      ? 'Automatic retry in ' + seconds + ' seconds...'
      : 'Retrying automatically...';
  };

  const readCapacityFlags = () => {
    const flags = [];
    for (const readState of [
      window.__CODEX_PLUS_SESSION_MONITOR_STATE,
      window.__CODEX_PLUS_SIDEBAR_PAGING?.getSessionMonitorState
    ]) {
      if (typeof readState !== 'function') continue;
      try {
        const state = readState();
        if (Array.isArray(state?.activeFlags)) flags.push(...state.activeFlags);
      } catch {}
    }
    return Array.from(new Set(flags.map(normalizeText).filter(Boolean)));
  };

  const findCapacityRetry = () => {
    const activeFlags = readCapacityFlags();
    const hasCapacityFlag = activeFlags.some((flag) => CAPACITY_FLAG_PATTERN.test(flag));
    const retryButtons = Array.from(document.querySelectorAll('button,[role="button"]'))
      .filter((button) => isVisible(button) && !button.disabled && /^retry$/i.test(normalizeText(
        button.innerText || button.textContent || button.getAttribute('aria-label')
      )));
    for (const button of retryButtons) {
      let scope = button.parentElement;
      let depth = 0;
      while (scope && depth++ < 8) {
        const text = normalizeText(scope.innerText || scope.textContent);
        if (CAPACITY_ERROR_PATTERN.test(text) || (hasCapacityFlag && text.length <= 1200)) {
          return {
            button,
            scope,
            fingerprint: JSON.stringify({ text: text.slice(0, 1000), activeFlags })
          };
        }
        scope = scope.parentElement;
      }
    }
    return null;
  };

  const scanCapacityRetry = () => {
    const match = findCapacityRetry();
    if (!match) {
      capacityRetryState.fingerprint = '';
      capacityRetryState.nextRetryAt = 0;
      removeCapacityCountdown();
      return;
    }
    if (capacityRetryState.fingerprint !== match.fingerprint) {
      capacityRetryState.fingerprint = match.fingerprint;
      capacityRetryState.nextRetryAt = Date.now();
    }
    const remainingMs = Math.max(0, capacityRetryState.nextRetryAt - Date.now());
    renderCapacityCountdown(match, remainingMs);
    if (remainingMs > 0) return;
    try {
      match.button.click();
      capacityRetryState.nextRetryAt = Date.now() + CAPACITY_RETRY_DELAY_MS;
    } catch {
      // A stale React node can disappear between the scan and the click. The
      // next polling pass will find the current Retry button if it remains.
      capacityRetryState.nextRetryAt = Date.now() + CAPACITY_RETRY_INTERVAL_MS;
    }
  };

  const getReactScope = () => {
    const getFiber = (element) => {
      const key = element && Object.keys(element).find((candidate) => candidate.startsWith('__reactFiber$'));
      return key ? element[key] : null;
    };
    for (const candidate of [
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-thread-id]')),
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]'))
    ]) {
      let fiber = getFiber(candidate);
      let depth = 0;
      while (fiber && depth < 200) {
        let hook = fiber.memoizedState;
        let hookDepth = 0;
        while (hook && hookDepth < 100) {
          const value = hook.memoizedState?.current;
          if (value?.node?.store && typeof value.get === 'function' && typeof value.set === 'function') return value;
          hook = hook.next;
          hookDepth += 1;
        }
        fiber = fiber.return;
        depth += 1;
      }
    }
    return null;
  };

  const getLocalManager = () => {
    const scope = getReactScope();
    for (const [family, members] of scope?.node?.familyBindings?.entries?.() || []) {
      for (const [key] of members?.entries?.() || []) {
        try {
          const manager = scope.get(family, key);
          if (manager && typeof manager.sendRequest === 'function' && typeof manager.hydrateBackgroundThreads === 'function') {
            return manager;
          }
        } catch {}
      }
    }
    return null;
  };

  const continueErroredThread = async (session, attempt) => {
    const threadId = String(session || '').trim();
    const attemptToken = String(attempt || threadId).trim();
    if (!threadId) {
      const result = { ok: false, reason: 'missing-session' };
      emitStatus({ ...result, message: 'Auto-continue could not start: missing session id.' });
      return result;
    }
    if (sessionStorage.getItem(AUTO_STATE_KEY) === attemptToken) {
      const result = { ok: false, reason: 'already-attempted', session: threadId };
      emitStatus({ ...result, message: 'Auto-continue was already attempted for this session.' });
      return result;
    }
    sessionStorage.setItem(AUTO_STATE_KEY, attemptToken);
    const manager = getLocalManager();
    if (!manager) {
      sessionStorage.removeItem(AUTO_STATE_KEY);
      const result = { ok: false, reason: 'conversation-manager-unavailable', session: threadId };
      emitStatus({ ...result, message: 'Auto-continue could not start: the conversation manager was unavailable.' });
      return result;
    }
    try {
      try {
        await manager.sendRequest('thread/resume', { threadId });
      } catch (error) {
        sessionStorage.removeItem(AUTO_STATE_KEY);
        const result = { ok: false, reason: 'thread-resume-failed', session: threadId, error: errorText(error) };
        emitStatus({ ...result, message: 'Auto-continue failed while resuming the thread: ' + result.error });
        return result;
      }
      try {
        await manager.sendRequest('turn/start', {
          threadId,
          clientUserMessageId: crypto.randomUUID(),
          input: [{ type: 'text', text: 'continue', text_elements: [] }]
        });
      } catch (error) {
        sessionStorage.removeItem(AUTO_STATE_KEY);
        const result = { ok: false, reason: 'turn-start-failed', session: threadId, error: errorText(error) };
        emitStatus({ ...result, message: 'Auto-continue failed while starting the new turn: ' + result.error });
        return result;
      }
      const result = { ok: true, reason: 'started', session: threadId };
      emitStatus({ ...result, message: 'Auto-continue started.' });
      return result;
    } catch (error) {
      sessionStorage.removeItem(AUTO_STATE_KEY);
      const result = { ok: false, reason: 'unexpected-error', session: threadId, error: errorText(error) };
      emitStatus({ ...result, message: 'Auto-continue failed: ' + result.error });
      return result;
    }
  };

  const canHandleErroredThread = () => Boolean(getLocalManager());
  const prefersErroredThread = (detail) => {
    const threadId = String(detail?.session || '').trim();
    const manager = getLocalManager();
    if (!manager || !threadId) return 0;
    const activeRow = document.querySelector('[data-app-action-sidebar-thread-active="true"]');
    const activeThreadId = String(activeRow?.getAttribute('data-app-action-sidebar-thread-id') || '').trim();
    if (activeThreadId === threadId) return 2;
    if (typeof manager.getConversation !== 'function') return 0;
    try { return manager.getConversation(threadId) ? 1 : 0; } catch { return 0; }
  };

  window.__CODEX_PLUS_AUTO_CONTINUE_CAN_HANDLE_ERROR = canHandleErroredThread;
  window.__CODEX_PLUS_AUTO_CONTINUE_PREFERS_ERROR = prefersErroredThread;
  window.__CODEX_PLUS_AUTO_CONTINUE_HANDLE_ERROR = (detail) => continueErroredThread(detail?.session, detail?.attempt);
  window.__CODEX_PLUS_AUTO_CONTINUE_LAST_PROMISE = null;
  window.addEventListener(AUTO_EVENT, (event) => {
    const promise = Promise.resolve(window.__CODEX_PLUS_AUTO_CONTINUE_HANDLE_ERROR(event.detail));
    window.__CODEX_PLUS_AUTO_CONTINUE_LAST_PROMISE = promise;
    void promise;
  });
  window.__CODEX_PLUS_CAPACITY_RETRY = { scan: scanCapacityRetry };
  scanCapacityRetry();
  window.setInterval(scanCapacityRetry, CAPACITY_RETRY_INTERVAL_MS);
})();
'@
}
