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
      // Filter text first: visibility checks can force layout and almost all
      // buttons in a normal conversation have nothing to do with retrying.
      .filter((button) => !button.disabled && /^retry$/i.test(normalizeText(
        button.textContent || button.getAttribute('aria-label')
      )) && isVisible(button));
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

  const adaptedScopeCache = new WeakMap();
  const adaptReactScope = (candidate) => {
    if (!candidate?.node?.store) return null;
    if (typeof candidate.get === 'function' && typeof candidate.set === 'function') return candidate;
    const node = candidate.node;
    if ((node.familyBindings?.size || 0) < 100 || typeof node.store.get !== 'function') return null;
    let adapter = adaptedScopeCache.get(node);
    if (!adapter) {
      adapter = {
        node,
        get(binding, key) {
          if (arguments.length > 1) {
            return node.familyBindings.get(binding)?.get(key)?.value?.get?.();
          }
          return node.store.get(binding);
        },
        set(binding, key, value) {
          if (arguments.length > 2) {
            return node.familyBindings.get(binding)?.get(key)?.value?.set?.(value);
          }
          return node.store.set(binding, key);
        }
      };
      adaptedScopeCache.set(node, adapter);
    }
    return adapter;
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
      while (fiber && depth < 350) {
        let hook = fiber.memoizedState;
        let hookDepth = 0;
        while (hook && hookDepth < 100) {
          const scope = adaptReactScope(hook.memoizedState?.current);
          if (scope) return scope;
          hook = hook.next;
          hookDepth += 1;
        }
        fiber = fiber.return;
        depth += 1;
      }
    }
    return null;
  };

  const localManagerCache = new WeakMap();
  const getLocalManager = () => {
    const scope = getReactScope();
    if (!scope || typeof scope.get !== 'function') return null;
    if (localManagerCache.has(scope)) return localManagerCache.get(scope);
    // Reading a selector may instantiate more families. Never evaluate every
    // binding or walk the live map while those reads can grow it. Only the
    // existing local-host bindings can own the requests used below.
    const candidates = Array.from(scope.node?.familyBindings?.entries?.() || [])
      .filter(([, members]) => members?.has?.('local'));
    for (const [family] of candidates) {
      try {
        const manager = scope.get(family, 'local');
        // Current Codex exposes the request client without the older
        // hydration API. Auto-continue only needs sendRequest.
        if (typeof manager?.sendRequest === 'function'
            && (manager.hostId === 'local' || typeof manager.hydrateBackgroundThreads === 'function')) {
          localManagerCache.set(scope, manager);
          return manager;
        }
      } catch {}
    }
    return null;
  };

  const LOCAL_TURN_START_TIMEOUT_MS = 30000;
  const EXTENDED_LOCAL_TURN_START_TIMEOUT_MS = 60000;
  const LOCAL_TURN_START_TIMEOUT_PATCH_MARKER = '__codexPlusLocalTurnStartTimeoutPatch';
  const COMPOSER_ROOT_SELECTOR = '[data-codex-composer-root]';
  const COMPOSER_EDITOR_SELECTOR = '[data-codex-composer="true"], [contenteditable="true"][role="textbox"], div.ProseMirror[contenteditable="true"], textarea';

  const normalizeThreadId = (value) => String(value || '').replace(/\s+/g, ' ').trim().toLowerCase().replace(/^(?:local|remote):/, '');
  const normalizeDraftText = (value) => String(value || '').replace(/\s+/g, ' ').trim();

  const getPlainTextFromTurnInput = (input) => {
    if (!Array.isArray(input) || input.length === 0) return '';
    const textParts = [];
    for (const item of input) {
      if (item?.type !== 'text' || typeof item.text !== 'string') return null;
      textParts.push(item.text);
    }
    return normalizeDraftText(textParts.join(''));
  };

  const getActiveThreadId = () => {
    const rows = Array.from(document.querySelectorAll('[data-app-action-sidebar-thread-active="true"]'));
    const activeRow = rows.find((row) => !row.closest('[data-codex-plus-sidebar-synthetic-row="threads"]')) || rows[0];
    const rowThreadId = activeRow?.getAttribute('data-app-action-sidebar-thread-id');
    if (rowThreadId) return normalizeThreadId(rowThreadId);
    const routeMatch = String(window.location.pathname || '').match(/\/(?:c|conversation|thread)\/([^/?#]+)/i);
    return normalizeThreadId(routeMatch?.[1]);
  };

  const findLiveComposerEditor = () => {
    const roots = Array.from(document.querySelectorAll(COMPOSER_ROOT_SELECTOR));
    for (const root of roots) {
      if (!root.getClientRects().length) continue;
      const editor = root.querySelector(COMPOSER_EDITOR_SELECTOR);
      if (editor && editor.getClientRects().length) return editor;
    }
    return null;
  };

  const readComposerText = (editor) => normalizeDraftText(
    editor?.matches('textarea, input') ? editor.value : (editor?.innerText || editor?.textContent || '')
  );

  const findTurnByClientUserMessageId = (conversation, clientUserMessageId) => {
    const directTurns = Array.isArray(conversation?.turns) ? conversation.turns : [];
    for (let index = directTurns.length - 1; index >= 0; index -= 1) {
      const turn = directTurns[index];
      if (turn?.params?.clientUserMessageId === clientUserMessageId) return turn;
    }

    const history = conversation?.turnHistory?.kind === 'canonical'
      ? conversation.turnHistory.history
      : null;
    const entitiesByKey = history?.entitiesByKey;
    const islands = Array.isArray(history?.islands) ? history.islands : [];
    for (let islandIndex = islands.length - 1; islandIndex >= 0; islandIndex -= 1) {
      const entries = Array.isArray(islands[islandIndex]?.entries) ? islands[islandIndex].entries : [];
      for (let entryIndex = entries.length - 1; entryIndex >= 0; entryIndex -= 1) {
        const entityKey = entries[entryIndex]?.value;
        const turn = entityKey == null ? null : entitiesByKey?.[entityKey];
        if (turn?.params?.clientUserMessageId === clientUserMessageId) return turn;
      }
    }
    return null;
  };

  const clearComposerIfUnchanged = (threadId, submittedText) => {
    if (getActiveThreadId() !== normalizeThreadId(threadId)) return false;
    const editor = findLiveComposerEditor();
    if (!editor || readComposerText(editor) !== submittedText) return false;

    try {
      editor.focus({ preventScroll: true });
      const selected = document.execCommand('selectAll');
      const deleted = document.execCommand('delete');
      return selected && deleted && readComposerText(editor) === '';
    } catch {
      return false;
    }
  };

  const watchForConfirmedTurnAndClearComposer = (manager, request, wasEditedAfterSubmit, removeInputListener) => {
    let disposed = false;
    let unsubscribe = null;
    let pollTimer = null;
    let expiryTimer = null;
    const dispose = () => {
      if (disposed) return;
      disposed = true;
      if (typeof unsubscribe === 'function') {
        try { unsubscribe(); } catch {}
      }
      if (pollTimer !== null) window.clearInterval(pollTimer);
      if (expiryTimer !== null) window.clearTimeout(expiryTimer);
      removeInputListener();
    };
    const checkForConfirmedTurn = () => {
      if (disposed) return;
      if (wasEditedAfterSubmit()) {
        dispose();
        return;
      }
      let conversation = null;
      try { conversation = manager.getConversation(request.threadId); } catch {}
      const turn = findTurnByClientUserMessageId(conversation, request.clientUserMessageId);
      // The composer and its transcript can update optimistically. Only a
      // server-assigned turn ID for this exact client message is confirmation.
      if (!turn || turn.turnId == null || turn.turnId === '') return;
      if (clearComposerIfUnchanged(request.threadId, request.submittedText)) {
        window.__CODEX_PLUS_LOCAL_TURN_START_TIMEOUT = {
          ...(window.__CODEX_PLUS_LOCAL_TURN_START_TIMEOUT || {}),
          lastComposerRecovery: 'cleared-after-confirmed-turn'
        };
        dispose();
      }
    };

    if (typeof manager.addConversationCallback === 'function') {
      try { unsubscribe = manager.addConversationCallback(request.threadId, checkForConfirmedTurn); } catch {}
    }
    pollTimer = window.setInterval(checkForConfirmedTurn, 1000);
    expiryTimer = window.setTimeout(dispose, 120000);
    checkForConfirmedTurn();
    return dispose;
  };

  const installLocalTurnStartTimeoutPatch = () => {
    const manager = getLocalManager();
    if (!manager || typeof manager.sendRequest !== 'function') return false;

    const currentSendRequest = manager.sendRequest;
    if (currentSendRequest[LOCAL_TURN_START_TIMEOUT_PATCH_MARKER] === true) {
      window.__CODEX_PLUS_LOCAL_TURN_START_TIMEOUT = {
        installed: true,
        originalTimeoutMs: LOCAL_TURN_START_TIMEOUT_MS,
        timeoutMs: EXTENDED_LOCAL_TURN_START_TIMEOUT_MS,
        composerRecovery: 'confirmed-turn-only'
      };
      return true;
    }

    const patchedSendRequest = function (method, params, options) {
      if (method !== 'turn/start' || options?.timeoutMs !== LOCAL_TURN_START_TIMEOUT_MS) {
        return currentSendRequest.apply(this, arguments);
      }

      const threadId = String(params?.threadId || '').trim();
      const clientUserMessageId = String(params?.clientUserMessageId || options?.clientUserMessageId || '').trim();
      const submittedText = getPlainTextFromTurnInput(params?.input);
      // Recovery is limited to plain text on the active thread so a delayed
      // acknowledgement cannot erase an attachment or another thread's draft.
      const canRecoverComposer = Boolean(
        threadId
        && clientUserMessageId
        && submittedText
        && getActiveThreadId() === normalizeThreadId(threadId)
      );
      let editedAfterSubmit = false;
      let inputListenerInstalled = false;
      let stopComposerRecovery = null;
      const onComposerInput = (event) => {
        if (!canRecoverComposer || !event.isTrusted || getActiveThreadId() !== normalizeThreadId(threadId)) return;
        const editor = findLiveComposerEditor();
        const target = event.target;
        if (!editor || !(editor === target || editor.contains(target))) return;
        if (readComposerText(editor) !== submittedText) {
          editedAfterSubmit = true;
          stopComposerRecovery?.();
        }
      };
      const removeInputListener = () => {
        if (!inputListenerInstalled) return;
        document.removeEventListener('input', onComposerInput, true);
        inputListenerInstalled = false;
      };
      if (canRecoverComposer) {
        document.addEventListener('input', onComposerInput, true);
        inputListenerInstalled = true;
      }

      let requestPromise;
      try {
        requestPromise = currentSendRequest.call(this, method, params, {
          ...options,
          timeoutMs: EXTENDED_LOCAL_TURN_START_TIMEOUT_MS
        });
      } catch (error) {
        removeInputListener();
        throw error;
      }
      return Promise.resolve(requestPromise).then((result) => {
        removeInputListener();
        return result;
      }, (error) => {
        if (error?.delivery?.stage === 'outcome-unknown' && canRecoverComposer && !editedAfterSubmit) {
          stopComposerRecovery = watchForConfirmedTurnAndClearComposer(manager, {
            threadId,
            clientUserMessageId,
            submittedText
          }, () => editedAfterSubmit, removeInputListener);
        } else {
          removeInputListener();
        }
        throw error;
      });
    };
    Object.defineProperty(patchedSendRequest, LOCAL_TURN_START_TIMEOUT_PATCH_MARKER, { value: true });

    try {
      manager.sendRequest = patchedSendRequest;
      if (manager.sendRequest !== patchedSendRequest) return false;
    } catch {
      return false;
    }

    window.__CODEX_PLUS_LOCAL_TURN_START_TIMEOUT = {
      installed: true,
      originalTimeoutMs: LOCAL_TURN_START_TIMEOUT_MS,
      timeoutMs: EXTENDED_LOCAL_TURN_START_TIMEOUT_MS,
      composerRecovery: 'confirmed-turn-only'
    };
    return true;
  };

  let localTurnStartTimeoutPatchAttempts = 0;
  const tryInstallLocalTurnStartTimeoutPatch = () => {
    localTurnStartTimeoutPatchAttempts += 1;
    if (installLocalTurnStartTimeoutPatch()) return true;
    window.__CODEX_PLUS_LOCAL_TURN_START_TIMEOUT = {
      installed: false,
      originalTimeoutMs: LOCAL_TURN_START_TIMEOUT_MS,
      timeoutMs: EXTENDED_LOCAL_TURN_START_TIMEOUT_MS,
      composerRecovery: 'confirmed-turn-only',
      attempts: localTurnStartTimeoutPatchAttempts
    };
    return false;
  };

  if (!tryInstallLocalTurnStartTimeoutPatch()) {
    const timeoutPatchRetry = window.setInterval(() => {
      if (tryInstallLocalTurnStartTimeoutPatch() || localTurnStartTimeoutPatchAttempts >= 120) {
        window.clearInterval(timeoutPatchRetry);
      }
    }, 1000);
  }

  const continueErroredThread = async (session, attempt) => {
    const threadId = String(session || '').trim();
    const attemptToken = String(attempt || threadId).trim();
    const attemptStorageKey = `${AUTO_STATE_KEY}:${attemptToken}`;
    if (!threadId) {
      const result = { ok: false, reason: 'missing-session' };
      emitStatus({ ...result, message: 'Auto-continue could not start: missing session id.' });
      return result;
    }
    if (sessionStorage.getItem(attemptStorageKey) === '1') {
      const result = { ok: false, reason: 'already-attempted', session: threadId };
      emitStatus({ ...result, message: 'Auto-continue was already attempted for this session.' });
      return result;
    }
    sessionStorage.setItem(attemptStorageKey, '1');
    const manager = getLocalManager();
    if (!manager) {
      sessionStorage.removeItem(attemptStorageKey);
      const result = { ok: false, reason: 'conversation-manager-unavailable', session: threadId };
      emitStatus({ ...result, message: 'Auto-continue could not start: the conversation manager was unavailable.' });
      return result;
    }
    try {
      try {
        await manager.sendRequest('thread/resume', { threadId });
      } catch (error) {
        sessionStorage.removeItem(attemptStorageKey);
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
        sessionStorage.removeItem(attemptStorageKey);
        const result = { ok: false, reason: 'turn-start-failed', session: threadId, error: errorText(error) };
        emitStatus({ ...result, message: 'Auto-continue failed while starting the new turn: ' + result.error });
        return result;
      }
      const result = { ok: true, reason: 'started', session: threadId };
      emitStatus({ ...result, message: 'Auto-continue started.' });
      return result;
    } catch (error) {
      sessionStorage.removeItem(attemptStorageKey);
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
