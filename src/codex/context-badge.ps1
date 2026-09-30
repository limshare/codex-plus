function Get-CodexContextBadgePayload {
    @'
(function () {
  const usageStatusStyle = document.createElement('style');
  usageStatusStyle.textContent = 'section[role="status"]:has(button[aria-label="Usage details"]){display:none!important}@keyframes codex-plus-preload-spin{to{transform:rotate(360deg)}}@keyframes codex-plus-chat-title-spin{to{transform:rotate(360deg)}}';
  (document.head || document.documentElement).appendChild(usageStatusStyle);

  const BADGE_ID = 'data-codex-plus-context-badge';
  const NEW_WINDOW_BUTTON_SELECTOR = '[data-codex-plus-shared-window-button]';
  const WINDOW_CONTROL_SELECTOR = [
    'button[aria-label="Minimize"]',
    'button[aria-label="Maximize"]',
    'button[aria-label="Restore"]',
    'button[aria-label="Close"]',
    '[data-window-control]'
  ].join(',');

  installPageHealthNoticeListener();

  if (window.__CODEX_PLUS_CONTEXT_BADGE && window.__CODEX_PLUS_CONTEXT_BADGE.observer) {
    return;
  }

  const BADGE_HOST_ID = 'data-codex-plus-context-badge-host';
  // User-facing shorthand: "sessionStateRow" means this live diagnostics row.
  const SESSION_MONITOR_ID = 'data-codex-plus-session-monitor-state';
  const SESSION_MONITOR_INTERVAL_MS = 1000;
  const TITLE_SELECTOR = [
    '[data-thread-title="true"]',
    'span[data-thread-title="true"]',
    'div[data-app-action-sidebar-project-row]',
    '[data-app-action-sidebar-project-label]',
    '[data-testid="app-shell-header-context-menu-surface"] .min-w-0.truncate[data-state]'
  ].join(',');
  const CHAT_TITLE_BUTTON_SELECTOR = '[data-app-shell-page-header] button';
  const USER_MESSAGE_SELECTOR = '[data-user-message-bubble="true"], [data-message-author-role="user"]';
  const WORKING_CHAT_TITLE_ATTR = 'data-codex-plus-working-chat-title';
  const WORKING_CHAT_TITLE_TEXT_ATTR = 'data-codex-plus-working-chat-title-text';
  const WORKING_CHAT_TITLE_SPINNER_ATTR = 'data-codex-plus-working-chat-title-spinner';
  const TOOLTIP_TRIGGER_SELECTOR = '[aria-label^="Context usage:"]';
  const CONVERSATION_SELECTOR = '[data-thread-find-target="conversation"]';
  const PLAN_PANEL_SELECTOR = '[role="tabpanel"][aria-label="Plan"][data-tab-id="plan"]';
  const COMPOSER_ROOT_SELECTOR = '[data-codex-composer-root]';
  const COMPOSER_EDITOR_SELECTOR = 'div.ProseMirror[data-codex-composer="true"], div.ProseMirror, textarea, [contenteditable="true"]';
  const ASSISTANT_MESSAGE_SELECTOR = [
    '[data-message-author-role="assistant"]',
    '[data-local-conversation-final-assistant]'
  ].join(',');
  const ASSISTANT_ANNOTATION_SELECTOR = '[data-response-annotation-conversation]';
  const COMPOSER_FEEDBACK_GRACE_MS = 10000;
  const COMPOSER_FEEDBACK_POLL_MS = 500;
  const workingChatTitleStates = new WeakMap();
  let lastPublishedActiveWorkingState = '';
  let statusText = '';

  const composerResponseGuard = {
    observer: null,
    discoveryObserver: null,
    observedRoot: null,
    threadId: '',
    responseInProgress: false,
    alertRaised: false,
    checkQueued: false,
    feedbackTimer: null,
    feedbackWaitStartedAt: 0,
    userStopRequested: false,
    stopIntentBound: false
  };

  function normalizeText(text) {
    return String(text || '').replace(/\s+/g, ' ').trim();
  }

  function normalizeThreadId(value) {
    return normalizeText(value).toLowerCase().replace(/^(?:local|remote):/, '');
  }

  function getReactFiberForElement(element) {
    if (!element) return null;
    const fiberKey = Object.keys(element).find((key) => key.startsWith('__reactFiber$'));
    return fiberKey ? element[fiberKey] : null;
  }

  function isVisibleElement(element) {
    if (!element) return false;
    const style = getComputedStyle(element);
    return style.display !== 'none'
      && style.visibility !== 'hidden'
      && element.getClientRects().length > 0;
  }

  function findLiveComposerRoot(scopeDoc = document) {
    const roots = Array.from(scopeDoc.querySelectorAll(COMPOSER_ROOT_SELECTOR));
    return roots.find((root) => isVisibleElement(root) && root.querySelector(COMPOSER_EDITOR_SELECTOR))
      || roots.find((root) => isVisibleElement(root))
      || null;
  }

  function readActiveThreadId(scopeDoc) {
    const activeRows = Array.from(scopeDoc.querySelectorAll('[data-app-action-sidebar-thread-active="true"]'));
    const activeRow = activeRows.find((row) =>
      !row.closest('[data-codex-plus-sidebar-synthetic-row="threads"]')) || activeRows[0];
    return normalizeThreadId(activeRow?.getAttribute('data-app-action-sidebar-thread-id'));
  }

  function findChatTitleButton(scopeDoc = document) {
    const header = scopeDoc.querySelector('[data-app-shell-page-header]');
    if (!header) return null;
    return Array.from(header.querySelectorAll(CHAT_TITLE_BUTTON_SELECTOR)).find((button) => {
      if (!isVisibleElement(button)) return false;
      // The project, Chat actions, and other toolbar buttons have accessible
      // labels. The only unlabeled text button in this header is the chat
      // title (or the title button while it is showing a working state).
      if (normalizeText(button.getAttribute('aria-label'))) return false;
      return Boolean(normalizeText(button.textContent)
        || button.querySelector('[' + WORKING_CHAT_TITLE_TEXT_ATTR + ']'));
    }) || null;
  }

  function readActiveThreadSidebarTitle(scopeDoc = document) {
    const rows = Array.from(scopeDoc.querySelectorAll('[data-app-action-sidebar-thread-active="true"]'));
    const row = rows.find((candidate) =>
      !candidate.closest('[data-codex-plus-sidebar-synthetic-row="threads"]')
    ) || rows[0];
    if (!row) return '';
    return normalizeText(
      row.getAttribute('data-app-action-sidebar-thread-title')
      || row.querySelector('[data-thread-title="true"]')?.textContent
      || ''
    );
  }

  function readLatestUserMessageText(scopeDoc = document) {
    const messages = Array.from(scopeDoc.querySelectorAll(USER_MESSAGE_SELECTOR));
    for (let index = messages.length - 1; index >= 0; index--) {
      const message = messages[index];
      const content = message.querySelector('[data-markdown-text-tone="user-message"]') || message;
      const text = normalizeText(content.innerText || content.textContent || '');
      if (text) return text;
    }
    return '';
  }

  function isWorkingChatTitleState(displayState) {
    if (!displayState) return false;
    // The mounted composer prop drives whether Codex presents Stop or Send.
    // Once it says the response ended, stale manager flags or a stale sidebar
    // loading marker must not keep the taskbar's processing state on.
    if (displayState.composerResponseKnown === true) {
      return displayState.isResponseInProgress === true;
    }
    if (displayState.isResponseInProgress === true
      || displayState.executionInProgress === true
      || displayState.isConversationStreaming === true) {
      return true;
    }
    const nativeType = normalizeText(
      displayState.nativeThreadRowStatusState?.statusState?.type
    ).toLowerCase();
    return nativeType === 'loading';
  }

  function publishActiveThreadWorkingState(scopeDoc, displayState) {
    const currentThreadId = normalizeThreadId(readActiveThreadId(scopeDoc));
    if (!currentThreadId) return;

    const state = {
      threadId: currentThreadId,
      working: isWorkingChatTitleState(displayState),
      authoritative: displayState?.composerResponseKnown === true,
      updatedAt: Date.now()
    };
    window.__CODEX_PLUS_ACTIVE_THREAD_WORKING_STATE = state;
    const signature = state.threadId + ':' + String(state.working) + ':' + String(state.authoritative);
    if (signature === lastPublishedActiveWorkingState) return;
    lastPublishedActiveWorkingState = signature;
    window.dispatchEvent(new CustomEvent('codex-plus-active-thread-working', { detail: state }));
  }

  function readWorkingChatElapsed(scopeDoc) {
    const root = scopeDoc.querySelector('.thread-scroll-container')
      || scopeDoc.querySelector('main');
    if (!root) return '';
    const walker = scopeDoc.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    let elapsed = '';
    while (walker.nextNode()) {
      const node = walker.currentNode;
      if (node.parentElement?.closest('[data-user-message-bubble], [data-app-shell-page-header], pre, code')) continue;
      const label = normalizeText(node.textContent);
      if (!/^Working for\b/i.test(label)) continue;
      const combined = /^Working for$/.test(label)
        ? normalizeText(node.parentElement?.textContent) : label;
      const match = combined.match(/^Working for\s*((?:\d+\s*[hms]\s*)+)$/i);
      if (match) elapsed = match[1].trim();
    }
    return elapsed;
  }

  function createWorkingChatTitleSpinner(scopeDoc) {
    const spinner = scopeDoc.createElement('span');
    spinner.setAttribute(WORKING_CHAT_TITLE_SPINNER_ATTR, 'true');
    spinner.setAttribute('aria-hidden', 'true');
    Object.assign(spinner.style, {
      display: 'inline-block',
      width: '12px',
      height: '12px',
      flex: '0 0 auto',
      border: '1.5px solid currentColor',
      borderTopColor: 'transparent',
      borderRadius: '50%',
      animation: 'codex-plus-chat-title-spin .8s linear infinite',
      opacity: '0.7'
    });
    return spinner;
  }

  function restoreWorkingChatTitle(scopeDoc, button) {
    if (!button) return;
    const state = workingChatTitleStates.get(button);
    const ownsTitle = button.getAttribute(WORKING_CHAT_TITLE_ATTR) === 'true';
    if (!ownsTitle && !state) return;

    const currentText = normalizeText(button.textContent);
    const ownedContent = button.querySelector('[' + WORKING_CHAT_TITLE_TEXT_ATTR + '], ['
      + WORKING_CHAT_TITLE_SPINNER_ATTR + ']');
    const fallbackTitle = readActiveThreadSidebarTitle(scopeDoc)
      || normalizeText(state?.originalTitle)
      || (state?.originalText && !/^Working for\b/i.test(normalizeText(state.originalText))
        ? normalizeText(state.originalText)
        : '');

    // React may have already reconciled the native title after the response
    // ended. In that case keep its children and only remove our marker/styles.
    // If the native status text is still present, use the sidebar title while
    // it is available so "Working for ..." cannot linger after completion.
    if (ownedContent || /^Working for\b/i.test(currentText)) {
      if (fallbackTitle) button.replaceChildren(scopeDoc.createTextNode(fallbackTitle));
      else if (state?.originalText) button.replaceChildren(scopeDoc.createTextNode(state.originalText));
    }
    button.removeAttribute(WORKING_CHAT_TITLE_ATTR);
    if (state?.display !== undefined) button.style.display = state.display;
    if (state?.alignItems !== undefined) button.style.alignItems = state.alignItems;
    if (state?.gap !== undefined) button.style.gap = state.gap;
    workingChatTitleStates.delete(button);
  }

  function syncWorkingChatTitle(scopeDoc = document, displayState = null) {
    const button = findChatTitleButton(scopeDoc);
    const state = displayState || readSessionMonitorDisplayState(scopeDoc);
    publishActiveThreadWorkingState(scopeDoc, state);
    if (!button) return;
    const elapsed = readWorkingChatElapsed(scopeDoc);
    const latestMessage = readActiveThreadSidebarTitle(scopeDoc)
      || workingChatTitleStates.get(button)?.originalTitle
      || normalizeText(button.textContent);
    if (!isWorkingChatTitleState(state) || !latestMessage) {
      restoreWorkingChatTitle(scopeDoc, button);
      return;
    }

    let titleState = workingChatTitleStates.get(button);
    if (!titleState) {
      const currentTitle = normalizeText(button.textContent);
      titleState = {
        originalTitle: readActiveThreadSidebarTitle(scopeDoc)
          || (!/^Working for\b/i.test(currentTitle) ? currentTitle : ''),
        originalText: button.textContent || '',
        display: button.style.display,
        alignItems: button.style.alignItems,
        gap: button.style.gap
      };
      workingChatTitleStates.set(button, titleState);
    }

    const existingText = button.querySelector('[' + WORKING_CHAT_TITLE_TEXT_ATTR + ']');
    const existingSpinner = button.querySelector('[' + WORKING_CHAT_TITLE_SPINNER_ATTR + ']');
    const existingTime = button.querySelector('[data-codex-plus-working-chat-time]');
    if (button.getAttribute(WORKING_CHAT_TITLE_ATTR) === 'true'
      && existingText?.textContent === latestMessage
      && existingSpinner && existingTime) {
      if (existingTime.textContent !== elapsed) existingTime.textContent = elapsed;
      return;
    }

    const text = scopeDoc.createElement('span');
    text.setAttribute(WORKING_CHAT_TITLE_TEXT_ATTR, 'true');
    text.dir = 'auto';
    text.textContent = latestMessage;
    Object.assign(text.style, {
      minWidth: '0',
      flex: '1 1 auto',
      overflow: 'hidden',
      textOverflow: 'ellipsis',
      whiteSpace: 'nowrap'
    });

    button.setAttribute(WORKING_CHAT_TITLE_ATTR, 'true');
    button.style.display = 'inline-flex';
    button.style.alignItems = 'center';
    button.style.gap = '6px';
    const time = scopeDoc.createElement('span');
    time.setAttribute('data-codex-plus-working-chat-time', 'true');
    time.dir = 'ltr';
    time.textContent = elapsed;
    Object.assign(time.style, { flex: '0 0 auto', whiteSpace: 'nowrap', fontVariantNumeric: 'tabular-nums' });
    button.replaceChildren(text, createWorkingChatTitleSpinner(scopeDoc), time);
  }

  function isComposerSubmitControl(button) {
    if (!button) return false;
    const label = normalizeText([
      button.getAttribute('aria-label'),
      button.getAttribute('title'),
      button.getAttribute('data-testid')
    ].filter(Boolean).join(' ')).toLowerCase();
    return /(?:stop|send|submit|resume|continue|interrupt|cancel)/i.test(label);
  }

  function readComposerReactState(scopeDoc = document) {
    const activeThreadId = readActiveThreadId(scopeDoc);
    const root = findLiveComposerRoot(scopeDoc);
    if (!root) return null;

    // The Stop button is presentation. The authoritative value is the React
    // prop that drives the composer mode: isResponseInProgress. Inspect the
    // mounted component state behind the composer controls so a transient
    // button remount cannot be mistaken for a completed turn.
    const buttons = Array.from(root.querySelectorAll('button'));
    // Start at the semantic submit/stop control. Walking from the generic
    // composer root or an unrelated toolbar button can otherwise select a
    // stale ancestor Fiber whose submitButtonMode remains "stop".
    const candidates = [
      ...buttons.filter(isComposerSubmitControl),
      ...buttons.filter((button) => !isComposerSubmitControl(button)),
      root
    ];
    const seenFibers = new Set();
    let best = null;
    for (const element of candidates) {
      let fiber = getReactFiberForElement(element);
      let depth = 0;
      while (fiber && depth++ < 80 && !seenFibers.has(fiber)) {
        seenFibers.add(fiber);
        const props = fiber.memoizedProps || {};
        if (typeof props.isResponseInProgress === 'boolean') {
          const candidate = {
            known: true,
            threadId: activeThreadId,
            conversationId: normalizeThreadId(props.conversationId),
            isResponseInProgress: props.isResponseInProgress,
            submitButtonMode: typeof props.submitButtonMode === 'string'
              ? normalizeText(props.submitButtonMode)
              : '',
            activeFlags: Array.isArray(props.activeFlags)
              ? Array.from(new Set(props.activeFlags.map(normalizeText).filter(Boolean)))
              : [],
            source: typeof props.submitButtonMode === 'string'
              ? 'react:isResponseInProgress:submit'
              : 'react:isResponseInProgress'
          };
          const score = typeof props.submitButtonMode === 'string' ? 2 : 1;
          if (!best || score > best.score) best = { score, state: candidate };
        }
        fiber = fiber.return;
      }
    }

    if (best) {
      const state = best.state;
      if (!state.threadId) state.threadId = state.conversationId;
      return state;
    }
    return null;
  }

  function getComposerThreadIdentity(scopeDoc, composerState) {
    const explicitId = normalizeThreadId(
      composerState?.threadId || composerState?.conversationId || readActiveThreadId(scopeDoc)
    );
    if (explicitId) return explicitId;
    const routeMatch = String(scopeDoc?.defaultView?.location?.pathname || window.location.pathname || '')
      .match(/\/(?:c|conversation|thread)\/([^/?#]+)/i);
    return normalizeThreadId(routeMatch?.[1]);
  }

  function readSessionMonitorState(scopeDoc = document) {
    const managerState = window.__CODEX_PLUS_SIDEBAR_PAGING?.getSessionMonitorState?.();
    if (managerState?.known) return managerState;

    const activeThreadId = readActiveThreadId(scopeDoc);
    const composerState = readComposerReactState(scopeDoc);
    if (composerState) return composerState;
    if (!findLiveComposerRoot(scopeDoc)) {
      return { known: false, threadId: activeThreadId, activeFlags: [], source: 'composer-missing' };
    }
    return { known: false, threadId: activeThreadId, activeFlags: [], source: 'react-state-unavailable' };
  }

  function readSessionMonitorDisplayState(scopeDoc = document) {
    const managerState = window.__CODEX_PLUS_SIDEBAR_PAGING?.getSessionMonitorState?.() || null;
    const nativeThreadRowStatusState = managerState?.nativeThreadRowStatusState
      || window.__CODEX_PLUS_SIDEBAR_PAGING?.getNativeThreadRowStatusState?.()
      || null;
    const composerState = readComposerReactState(scopeDoc);
    const composerProgressKnown = typeof composerState?.isResponseInProgress === 'boolean';
    const managerProgressKnown = typeof managerState?.executionInProgress === 'boolean'
      || typeof managerState?.isResponseInProgress === 'boolean';
    const managerProgress = managerState?.executionInProgress === true
      || managerState?.isResponseInProgress === true;
    const managerFlags = Array.isArray(managerState?.activeFlags) ? managerState.activeFlags : [];
    const activeFlags = Array.from(new Set([
      ...managerFlags.filter((flag) => !(composerProgressKnown
        && normalizeText(flag).toLowerCase() === 'streaming'
        && composerState.isResponseInProgress !== true)),
      ...(Array.isArray(composerState?.activeFlags) ? composerState.activeFlags : []),
      ...(composerState?.isResponseInProgress === true || (!composerProgressKnown && managerProgress)
        ? ['responseInProgress'] : []),
      ...(!composerProgressKnown && (managerState?.isStreaming === true || managerState?.isConversationStreaming === true)
        ? ['streaming'] : [])
    ].map(normalizeText).filter(Boolean)));
    return {
      isResponseInProgress: typeof composerState?.isResponseInProgress === 'boolean'
        ? composerState.isResponseInProgress
        : managerProgressKnown ? managerProgress : null,
      composerResponseKnown: composerProgressKnown,
      submitButtonMode: composerState?.submitButtonMode || '',
      isConversationStreaming: composerProgressKnown
        ? (composerState.isResponseInProgress === true
          && (managerState?.isStreaming === true || managerState?.isConversationStreaming === true))
        : (typeof managerState?.isStreaming === 'boolean'
          ? managerState.isStreaming
          : (typeof managerState?.isConversationStreaming === 'boolean'
            ? managerState.isConversationStreaming
            : null)),
      activeFlags,
      executionInProgress: typeof managerState?.executionInProgress === 'boolean'
        ? managerState.executionInProgress
        : null,
      managerStreaming: managerState?.isStreaming === true
        || managerState?.isConversationStreaming === true,
      nativeThreadRowStatusState,
      source: [
        managerState?.source ? 'manager' : '',
        composerState ? 'composer-react' : ''
      ].filter(Boolean).join('+') || 'unavailable'
    };
  }

  function formatSessionMonitorValue(value) {
    if (typeof value === 'boolean') return String(value);
    if (value === null || value === undefined || value === '') return 'unknown';
    return String(value);
  }

  function formatSessionMonitorObject(value) {
    if (value === null || value === undefined) return 'unknown';
    try {
      return JSON.stringify(value);
    } catch {
      return '[unserializable]';
    }
  }

  function hasActiveExecutionFlag(flags) {
    return Array.isArray(flags) && flags.some((flag) => {
      const normalized = normalizeText(flag).toLowerCase();
      return normalized === 'responseinprogress'
        || normalized === 'streaming'
        || normalized === 'executioninprogress';
    });
  }

  function isNativeThreadRowWorking(statusState) {
    const type = normalizeText(statusState?.statusState?.type || '').toLowerCase();
    return statusState?.known === true && (type === 'loading' || type === 'active');
  }

  function isResponseExecutionFinished(scopeDoc, composerState) {
    const displayState = readSessionMonitorDisplayState(scopeDoc);
    return composerState?.isResponseInProgress === false
      && displayState.executionInProgress === false
      && displayState.managerStreaming === false
      && displayState.isConversationStreaming === false
      && !hasActiveExecutionFlag(displayState.activeFlags)
      && !isNativeThreadRowWorking(displayState.nativeThreadRowStatusState);
  }

  function findChatPane(root) {
    if (!root) return null;
    return root.closest('[class*="left-panel"]')
      || root.closest('.thread-scroll-container')
      || root.closest('[class*="home-main-content"]')
      || root.parentElement;
  }

  function findComposerDock(root) {
    if (!root) return null;
    let current = root.parentElement;
    while (current && current !== document.body && current !== document.documentElement) {
      const style = getComputedStyle(current);
      if (style.position === 'absolute'
        && style.left === '0px'
        && style.right === '0px'
        && style.bottom === '0px'
        && current.getBoundingClientRect().width >= root.getBoundingClientRect().width) {
        return current;
      }
      current = current.parentElement;
    }
    return null;
  }

  function ensureSessionMonitor(scopeDoc) {
    if (!scopeDoc) return;
    const state = readSessionMonitorDisplayState(scopeDoc);
    syncWorkingChatTitle(scopeDoc, state);
    const root = findLiveComposerRoot(scopeDoc);
    const composerDock = findComposerDock(root);
    const chatPane = composerDock || findChatPane(root)
      || scopeDoc.querySelector('[class*="left-panel"]')
      || scopeDoc.querySelector('.thread-scroll-container')
      || scopeDoc.querySelector('[class*="home-main-content"]');
    let panel = scopeDoc.querySelector('[' + SESSION_MONITOR_ID + ']');
    if (!chatPane) {
      // Composer remounts briefly during navigation and while a turn starts.
      // Keep the last live row visible instead of deleting the diagnostic
      // surface and making active flags appear to vanish.
      return;
    }
    if (!composerDock && getComputedStyle(chatPane).position === 'static') {
      chatPane.style.position = 'relative';
    }
    if (!panel) {
      panel = scopeDoc.createElement('div');
      panel.setAttribute(SESSION_MONITOR_ID, 'true');
      panel.setAttribute('role', 'status');
      panel.setAttribute('aria-label', 'Codex live session state');
      Object.assign(panel.style, {
        position: 'absolute',
        left: '0',
        right: '0',
        bottom: '0',
        boxSizing: 'border-box',
        width: 'auto',
        maxWidth: 'none',
        margin: '0',
        padding: '4px 8px',
        borderTop: '0',
        color: 'rgba(127, 127, 127, 0.9)',
        background: 'rgba(127, 127, 127, 0.06)',
        font: '11px/1.35 ui-monospace, SFMono-Regular, Consolas, monospace',
        direction: 'ltr',
        textAlign: 'center',
        whiteSpace: 'nowrap',
        overflowX: 'auto',
        pointerEvents: 'none',
        userSelect: 'text'
      });
    }
    if (composerDock) {
      // Keep diagnostics inside the native bottom dock as a normal-flow sibling.
      // This preserves the fixed composer while the conversation
      // scrolls behind it and places the row directly below the composer.
      Object.assign(panel.style, {
        position: 'static',
        left: 'auto',
        right: 'auto',
        bottom: 'auto',
        width: '100%',
        flex: '0 0 auto',
        alignSelf: 'stretch',
        zIndex: 'auto'
      });
    } else {
      Object.assign(panel.style, {
        position: 'absolute',
        left: '0',
        right: '0',
        bottom: '0',
        width: 'auto',
        flex: 'none',
        alignSelf: 'auto'
      });
    }
    if (panel.parentElement !== chatPane) {
      chatPane.appendChild(panel);
    }

    const flags = Array.isArray(state.activeFlags) ? state.activeFlags : [];
    const nextText = [
      'nativeThreadRowStatusState: ' + formatSessionMonitorObject(state.nativeThreadRowStatusState),
      'isResponseInProgress: ' + formatSessionMonitorValue(state.isResponseInProgress),
      'submitButtonMode: ' + JSON.stringify(state.submitButtonMode || 'unknown'),
      'isConversationStreaming: ' + formatSessionMonitorValue(state.isConversationStreaming),
      'activeFlags: ' + (flags.length ? JSON.stringify(flags) : '[]'),
      'executionInProgress: ' + formatSessionMonitorValue(state.executionInProgress)
    ].join('  |  ');
    if (panel.textContent !== nextText) panel.textContent = nextText;
  }

  function classifyFeedbackButton(button) {
    if (!button || button.closest('[data-codex-plus-session-alert]')) return '';
    if (!isVisibleElement(button)) return '';
    const label = getFeedbackButtonLabel(button);
    if (/\b(?:dislike|bad response|thumbs?\s*down|not helpful|negative|feedback[-_ ]?down|rate[-_ ]?negative)\b/i.test(label)) return 'dislike';
    if (/\b(?:like|good response|thumbs?\s*up|helpful|positive|feedback[-_ ]?up|rate[-_ ]?positive)\b/i.test(label)) return 'like';
    // Current Codex exposes the Like/Dislike choices behind a single
    // per-message menu button until the user opens it.
    if (/\brate\s+response\b/i.test(label)) return 'rating';
    return '';
  }

  function getFeedbackButtonLabel(button) {
    return normalizeText([
      button.getAttribute('aria-label'),
      button.getAttribute('title'),
      button.getAttribute('data-testid')
    ].filter(Boolean).join(' ')).toLowerCase();
  }

  function getButtonStatus(button, index) {
    const ariaLabel = normalizeText(button.getAttribute('aria-label'));
    const title = normalizeText(button.getAttribute('title'));
    const testId = normalizeText(button.getAttribute('data-testid'));
    const text = normalizeText(button.textContent);
    return {
      index: index + 1,
      name: ariaLabel || title || testId || text || 'unlabeled',
      ariaLabel: ariaLabel || '',
      title: title || '',
      testId: testId || '',
      text: text || '',
      role: button.getAttribute('role') || button.tagName.toLowerCase(),
      kind: classifyFeedbackButton(button) || 'other',
      visible: isVisibleElement(button),
      disabled: Boolean(button.disabled || button.getAttribute('aria-disabled') === 'true'),
      ariaPressed: button.getAttribute('aria-pressed') || '',
      ariaExpanded: button.getAttribute('aria-expanded') || '',
      dataState: button.getAttribute('data-state') || ''
    };
  }

  function findFeedbackPairInScope(scope) {
    if (!scope) return null;
    const buttons = Array.from(scope.querySelectorAll('button, [role="button"]'));
    let like = null;
    let dislike = null;
    let rating = null;
    for (const button of buttons) {
      const kind = classifyFeedbackButton(button);
      if (kind === 'like') like = button;
      if (kind === 'dislike') dislike = button;
      if (kind === 'rating') rating = button;
    }
    if (like && dislike) return { like, dislike, rating };
    return rating ? { rating } : null;
  }

  function getAssistantMessages(scopeDoc = document) {
    const seen = new Set();
    const primaryMessages = Array.from(scopeDoc.querySelectorAll(ASSISTANT_MESSAGE_SELECTOR));
    const messages = primaryMessages.length
      ? primaryMessages
      : Array.from(scopeDoc.querySelectorAll(ASSISTANT_ANNOTATION_SELECTOR));
    return messages.filter((message) => {
      if (seen.has(message)) return false;
      seen.add(message);
      return true;
    });
  }

  function getLatestFeedbackScope(scopeDoc = document) {
    const assistantMessages = getAssistantMessages(scopeDoc);
    const message = assistantMessages[assistantMessages.length - 1] || null;
    if (!message) return { assistantMessages, message, scope: scopeDoc, depth: null };
    let scope = message;
    for (let depth = 0; scope && depth < 4; depth++, scope = scope.parentElement) {
      const assistantCount = (scope.matches(ASSISTANT_MESSAGE_SELECTOR) ? 1 : 0)
        + scope.querySelectorAll(ASSISTANT_MESSAGE_SELECTOR).length;
      if (assistantCount > 1) continue;
      return { assistantMessages, message, scope, depth };
    }
    return { assistantMessages, message, scope: message, depth: 0 };
  }

  function isAfterNode(reference, candidate) {
    return Boolean(reference && candidate
      && (reference.compareDocumentPosition(candidate) & Node.DOCUMENT_POSITION_FOLLOWING));
  }

  function findLatestFeedbackPair(scopeDoc = document) {
    const latest = getLatestFeedbackScope(scopeDoc);
    const pair = findFeedbackPairInScope(latest.scope);
    if (pair) return pair;
    const documentPair = findFeedbackPairInScope(scopeDoc);
    if (!documentPair) return null;
    // If the rail is mounted outside the message container, accept it only
    // when it is after the latest assistant reply. This avoids using feedback
    // controls belonging to an older reply in the same conversation.
    const documentFeedbackNodes = [documentPair.like, documentPair.dislike, documentPair.rating]
      .filter(Boolean);
    if (!latest.message || documentFeedbackNodes.every((node) => isAfterNode(latest.message, node))) {
      return documentPair;
    }
    return null;
  }

  function getFeedbackDiagnostics(scopeDoc = document) {
    const latest = getLatestFeedbackScope(scopeDoc);
    const buttons = Array.from(latest.scope.querySelectorAll('button, [role="button"]'));
    const buttonSet = new Set(buttons);
    if (latest.message) {
      for (const button of Array.from(scopeDoc.querySelectorAll('button, [role="button"]'))) {
        if (!buttonSet.has(button) && isAfterNode(latest.message, button)) {
          buttons.push(button);
          buttonSet.add(button);
        }
      }
    }
    const visibleButtons = buttons.filter(isVisibleElement);
    const labels = Array.from(new Set(buttons.map(getFeedbackButtonLabel).filter(Boolean)));
    const feedbackLabels = labels.filter((label) =>
      /\b(?:like|dislike|good response|bad response|thumbs?|helpful|not helpful|feedback|rate|positive|negative)\b/i.test(label));
    const pair = findLatestFeedbackPair(scopeDoc);
    return {
      assistantMessages: latest.assistantMessages.length,
      latestAssistant: Boolean(latest.message),
      scopeDepth: latest.depth,
      candidateButtons: buttons.length,
      visibleButtons: visibleButtons.length,
      feedbackLabels,
      likeButtons: visibleButtons.filter((button) => classifyFeedbackButton(button) === 'like').length,
      dislikeButtons: visibleButtons.filter((button) => classifyFeedbackButton(button) === 'dislike').length,
      ratingButtons: visibleButtons.filter((button) => classifyFeedbackButton(button) === 'rating').length,
      buttonStatuses: buttons.map(getButtonStatus),
      pairFound: Boolean(pair)
    };
  }

  function raiseComposerResponseAlert(feedbackDiagnostics) {
    const displayState = readSessionMonitorDisplayState(document);
    const composerState = readComposerReactState(document);
    const activeFlags = Array.isArray(displayState.activeFlags) ? displayState.activeFlags : [];
    window.dispatchEvent(new CustomEvent('codex-plus-session-alert', {
      detail: {
        composerResponseGuard: true,
        message: 'isResponseInProgress became false, but the latest assistant message has no Like/Dislike controls.',
        trigger: 'isResponseInProgress changed from true to false without the Like/Dislike feedback controls appearing.',
        project: normalizeText(document.querySelector(TITLE_SELECTOR)?.textContent || ''),
        session: composerState?.threadId || composerState?.conversationId || '',
        turn: composerState?.turnId || composerState?.turn_id || '',
        runtime_state: displayState.source,
        isResponseInProgress: displayState.isResponseInProgress,
        activeFlags,
        executionInProgress: displayState.executionInProgress,
        managerStreaming: displayState.managerStreaming,
        isConversationStreaming: displayState.isConversationStreaming,
        submitButtonMode: displayState.submitButtonMode,
        nativeThreadRowStatusState: displayState.nativeThreadRowStatusState,
        feedbackDiagnostics
      }
    }));
  }

  function isComposerStopControl(button) {
    if (!button) return false;
    const label = normalizeText([
      button.getAttribute('aria-label'),
      button.getAttribute('title'),
      button.getAttribute('data-testid')
    ].filter(Boolean).join(' ')).toLowerCase();
    return /(?:stop|cancel|interrupt)/i.test(label);
  }

  function handleComposerStopIntent(event) {
    if (event?.type === 'keydown' && event.key !== 'Escape') return;
    const state = readComposerReactState(document);
    if (!state?.known || state.isResponseInProgress !== true) return;

    if (event?.key === 'Escape') {
      composerResponseGuard.userStopRequested = true;
    } else {
      const target = event?.target;
      const button = target instanceof Element ? target.closest('button') : null;
      const root = findLiveComposerRoot(document);
      if (!button || !root?.contains(button) || !isComposerStopControl(button)) return;
      composerResponseGuard.userStopRequested = true;
    }
    composerResponseGuard.responseInProgress = true;

    if (composerResponseGuard.feedbackTimer) {
      window.clearTimeout(composerResponseGuard.feedbackTimer);
      composerResponseGuard.feedbackTimer = null;
    }
  }

  function checkComposerResponseGuard() {
    composerResponseGuard.checkQueued = false;
    const composerState = readComposerReactState(document);
    if (!composerState?.known) return;
    const currentThreadId = getComposerThreadIdentity(document, composerState);
    if (composerResponseGuard.threadId && currentThreadId
      && composerResponseGuard.threadId !== currentThreadId) {
      if (composerResponseGuard.feedbackTimer) {
        window.clearTimeout(composerResponseGuard.feedbackTimer);
        composerResponseGuard.feedbackTimer = null;
      }
      composerResponseGuard.threadId = currentThreadId;
      composerResponseGuard.responseInProgress = false;
      composerResponseGuard.alertRaised = false;
      composerResponseGuard.userStopRequested = false;
      composerResponseGuard.feedbackWaitStartedAt = 0;
      return;
    }
    if (currentThreadId) composerResponseGuard.threadId = currentThreadId;
    if (composerState.isResponseInProgress === true) {
      if (!composerResponseGuard.responseInProgress) {
        composerResponseGuard.userStopRequested = false;
      }
      if (composerResponseGuard.feedbackTimer) {
        window.clearTimeout(composerResponseGuard.feedbackTimer);
        composerResponseGuard.feedbackTimer = null;
      }
      composerResponseGuard.responseInProgress = true;
      composerResponseGuard.alertRaised = false;
      composerResponseGuard.feedbackWaitStartedAt = 0;
      return;
    }
    if (composerState.isResponseInProgress !== false || !composerResponseGuard.responseInProgress) return;
    composerResponseGuard.responseInProgress = false;
    if (composerResponseGuard.userStopRequested) {
      // A user-initiated Stop/Escape produces an intentionally incomplete turn;
      // it is not evidence that Codex lost the response feedback rail.
      composerResponseGuard.userStopRequested = false;
      composerResponseGuard.feedbackWaitStartedAt = 0;
      return;
    }
    if (composerResponseGuard.feedbackTimer || composerResponseGuard.alertRaised) return;
    // The response state settles before the assistant message's feedback
    // controls mount. Poll until the rail appears or the grace window is
    // exhausted instead of alerting on the first settled render.
    composerResponseGuard.feedbackWaitStartedAt = 0;
    const checkForFeedback = () => {
      composerResponseGuard.feedbackTimer = null;
      const settledState = readComposerReactState(document);
      if (settledState?.isResponseInProgress !== false) return;
      const settledThreadId = getComposerThreadIdentity(document, settledState);
      if (composerResponseGuard.threadId && settledThreadId
        && settledThreadId !== composerResponseGuard.threadId) return;
      if (!isResponseExecutionFinished(document, settledState)) {
        composerResponseGuard.feedbackWaitStartedAt = 0;
        composerResponseGuard.feedbackTimer = window.setTimeout(checkForFeedback, COMPOSER_FEEDBACK_POLL_MS);
        return;
      }
      if (!composerResponseGuard.feedbackWaitStartedAt) {
        composerResponseGuard.feedbackWaitStartedAt = Date.now();
      }
      const feedbackDiagnostics = getFeedbackDiagnostics(document);
      if (feedbackDiagnostics.pairFound) return;
      if (Date.now() - composerResponseGuard.feedbackWaitStartedAt < COMPOSER_FEEDBACK_GRACE_MS) {
        composerResponseGuard.feedbackTimer = window.setTimeout(checkForFeedback, COMPOSER_FEEDBACK_POLL_MS);
        return;
      }
      if (!composerResponseGuard.alertRaised) {
        composerResponseGuard.alertRaised = true;
        raiseComposerResponseAlert(feedbackDiagnostics);
      }
    };
    composerResponseGuard.feedbackTimer = window.setTimeout(checkForFeedback, COMPOSER_FEEDBACK_POLL_MS);
  }

  function queueComposerResponseGuardCheck() {
    if (composerResponseGuard.checkQueued) return;
    composerResponseGuard.checkQueued = true;
    const run = () => checkComposerResponseGuard();
    if (typeof window.requestAnimationFrame === 'function') {
      window.requestAnimationFrame(run);
    } else {
      window.setTimeout(run, 0);
    }
  }

  function bindComposerResponseGuard() {
    const root = findLiveComposerRoot(document);
    if (!root || composerResponseGuard.observedRoot === root) {
      queueComposerResponseGuardCheck();
      return;
    }
    composerResponseGuard.observer?.disconnect();
    composerResponseGuard.observedRoot = root;
    composerResponseGuard.observer = new MutationObserver((records) => {
      if (records.some((record) => record.type === 'childList' || record.type === 'attributes')) {
        queueComposerResponseGuardCheck();
      }
    });
    composerResponseGuard.observer.observe(root, {
      attributes: true,
      attributeFilter: ['aria-label', 'data-state', 'disabled'],
      childList: true,
      subtree: true
    });
    queueComposerResponseGuardCheck();
  }

  function startComposerResponseGuard() {
    bindComposerResponseGuard();
    if (composerResponseGuard.discoveryObserver || !document.documentElement) return;
    if (!composerResponseGuard.stopIntentBound) {
      document.addEventListener('pointerdown', handleComposerStopIntent, true);
      document.addEventListener('keydown', handleComposerStopIntent, true);
      composerResponseGuard.stopIntentBound = true;
    }
    composerResponseGuard.discoveryObserver = new MutationObserver((records) => {
      if (records.some((record) => record.type === 'childList')) bindComposerResponseGuard();
    });
    composerResponseGuard.discoveryObserver.observe(document.documentElement, {
      childList: true,
      subtree: true
    });
  }

  function stripBidiMarks(text) {
    return String(text || '').replace(/[\u0591-\u05C7\u200E\u200F\u202A-\u202E]/g, '');
  }

  function hasActiveThreadSurface(scopeDoc) {
    return Boolean(
      scopeDoc.querySelector(CONVERSATION_SELECTOR) ||
      scopeDoc.querySelector(PLAN_PANEL_SELECTOR) ||
      scopeDoc.querySelector(TOOLTIP_TRIGGER_SELECTOR) ||
      scopeDoc.body ||
      scopeDoc.documentElement
    );
  }

  function readContextPercent(scopeDoc) {
    const trigger = scopeDoc.querySelector(TOOLTIP_TRIGGER_SELECTOR);
    if (!trigger) return '';
    const ariaLabel = normalizeText(trigger.getAttribute('aria-label') || '');
    const percentMatch = ariaLabel.match(/(\d{1,3}%)/i);
    return percentMatch ? percentMatch[1] : '';
  }

  function readUsageText() {
    const usageTitle = normalizeText(window.__CODEX_PLUS_USAGE_WINDOW_TITLE);
    if (!usageTitle || usageTitle === 'Plus Codex') return '';
    const match = usageTitle.match(/^Plus Codex\s*-\s*(.+)$/i);
    return match ? '- ' + match[1] : usageTitle;
  }

  function readWindowTitle(scopeDoc) {
    const projectContext = window.__CODEX_PLUS_PROJECT_WINDOW_CONTEXT;
    if (projectContext?.name) return normalizeText(projectContext.name);
    const title = normalizeText(scopeDoc?.title);
    if (title.startsWith('Codex Plus Project:')) return normalizeText(title.slice('Codex Plus Project:'.length));
    // Ordinary Codex windows inherit the host application's generic
    // document/native title (currently "ChatGPT"). That is not a project
    // name, so never surface it in the Plus context badge.
    return '';
  }

  function positionBadge(scopeDoc, badge) {
    if (!badge) return;
    const newWindow = scopeDoc.querySelector(NEW_WINDOW_BUTTON_SELECTOR);
    const newWindowRect = newWindow?.getBoundingClientRect();
    // Native window buttons are outside the renderer DOM. Use the actual
    // New window position and reserve only their narrow right-side area.
    badge.style.position = 'fixed';
    const viewportWidth = Math.max(scopeDoc.defaultView?.innerWidth || 0, scopeDoc.documentElement?.clientWidth || 1);
    const controlsLeft = viewportWidth - 100;
    const gapStart = Number.isFinite(newWindowRect?.right) ? newWindowRect.right : viewportWidth * 0.3;
    const center = gapStart + Math.max(0, controlsLeft - gapStart) / 2;
    badge.style.setProperty('inset', '12px auto auto auto', 'important');
    badge.style.setProperty('inset-inline-start', center + 'px', 'important');
    badge.style.setProperty('inset-inline-end', 'auto', 'important');
    badge.style.setProperty('transform', 'translateX(-50%)', 'important');
  }

  function getBadgeAvailableWidth(scopeDoc) {
    const viewportWidth = Math.max(scopeDoc.defaultView?.innerWidth || 0, scopeDoc.documentElement?.clientWidth || 1);
    const newWindow = scopeDoc.querySelector(NEW_WINDOW_BUTTON_SELECTOR);
    const newWindowRight = newWindow?.getBoundingClientRect().right;
    const gapStart = Number.isFinite(newWindowRight) ? newWindowRight : viewportWidth * 0.3;
    return Math.max(0, viewportWidth - 100 - gapStart - 24);
  }

  function fitBadgeText(scopeDoc, badge, fullText) {
    const withoutPassed = fullText.replace(/,\s*\d{1,3}% passed/gi, '');
    const withoutResets = withoutPassed.replace(/\s*(?:[·-]|,)+\s*resets\s+(?:in|now)[^|]*/gi, '');
    const candidates = [fullText, withoutPassed, withoutResets];
    const availableWidth = getBadgeAvailableWidth(scopeDoc);
    for (const candidate of candidates) {
      badge.textContent = candidate;
      if (badge.scrollWidth <= availableWidth || candidate === withoutResets) return;
    }
  }

  function ensureBadge(scopeDoc) {
    if (!scopeDoc) return;

    let badge = scopeDoc.querySelector('[' + BADGE_ID + ']');
    if (!badge) {
      badge = scopeDoc.createElement('div');
      badge.setAttribute(BADGE_ID, 'true');
      badge.setAttribute('aria-hidden', 'true');
      badge.style.position = 'fixed';
      badge.style.insetInlineStart = '50%';
      badge.style.top = '12px';
      badge.style.transform = 'translateX(-50%)';
      badge.style.zIndex = '2147483647';
      badge.style.pointerEvents = 'none';
      badge.style.userSelect = 'none';
      badge.style.padding = '0';
      badge.style.margin = '0';
      badge.style.border = '0';
      badge.style.background = 'transparent';
      badge.style.boxShadow = 'none';
      badge.style.backdropFilter = 'none';
      badge.style.webkitBackdropFilter = 'none';
      badge.style.whiteSpace = 'nowrap';
      badge.style.display = 'inline-flex';
      badge.style.width = 'max-content';
      badge.style.maxWidth = 'none';
      badge.style.overflow = 'visible';
      badge.style.textOverflow = 'clip';
      badge.style.font = '600 13px/1.2 system-ui, sans-serif';
      badge.style.color = '#9ca3af';
    }

    const header = scopeDoc.querySelector('.app-header-tint');
    const host = header || scopeDoc.body || scopeDoc.documentElement || scopeDoc;
    if (badge.parentElement !== host) {
      if (badge.parentElement) badge.parentElement.removeChild(badge);
      if (host && host.style && getComputedStyle(host).position === 'static') {
        host.style.position = 'relative';
      }
      host.appendChild(badge);
    }

    const percent = readContextPercent(scopeDoc);
    const title = readWindowTitle(scopeDoc);
    const usage = readUsageText();
    const nextText = stripBidiMarks([
      title ? 'Plus (' + title + ')' : 'Plus',
      statusText,
      usage || percent
    ].filter(Boolean).join(' '));
    if (/^-\s*Preloading\b/i.test(statusText)) {
      badge.replaceChildren();
      const spinner = scopeDoc.createElement('span');
      spinner.setAttribute('aria-hidden', 'true');
      const preloadCount = statusText.match(/\b(\d+)\s+threads?\b/i)?.[1] || '';
      spinner.style.display = 'inline-block';
      spinner.style.width = '16px';
      spinner.style.height = '16px';
      spinner.style.lineHeight = '16px';
      spinner.style.textAlign = 'center';
      spinner.style.border = '2px solid currentColor';
      spinner.style.borderTopColor = 'transparent';
      spinner.style.borderRadius = '50%';
      spinner.style.animation = 'codex-plus-preload-spin .8s linear infinite';
      spinner.style.marginInlineEnd = '6px';
      const count = scopeDoc.createElement('span');
      count.textContent = preloadCount;
      count.setAttribute('aria-hidden', 'true');
      count.style.marginInlineEnd = '8px';
      const restText = stripBidiMarks([
        title ? 'Plus (' + title + ')' : 'Plus',
        usage || percent
      ].filter(Boolean).join(' '));
      const rest = scopeDoc.createElement('span');
      rest.textContent = restText;
      badge.append(spinner, count, rest);
      badge.setAttribute('role', 'status');
      badge.setAttribute('aria-label', [statusText, restText].filter(Boolean).join(' '));
    } else {
      fitBadgeText(scopeDoc, badge, nextText);
      badge.removeAttribute('role');
      badge.removeAttribute('aria-label');
    }
    positionBadge(scopeDoc, badge);
    // The application menubar and the Plus New window control are mounted by
    // separate render passes. Re-measure once after both have settled so the
    // fallback position cannot become the persistent position.
    window.setTimeout(() => positionBadge(scopeDoc, badge), 250);
  }

  let pending = false;
  let observing = false;
  let applying = false;
  let sessionMonitorTimer = null;
  const updateSessionMonitor = () => {
    for (const scopeDoc of [document, ...Array.from(document.querySelectorAll('iframe')).map((frame) => {
      try { return frame.contentDocument; } catch { return null; }
    }).filter(Boolean)]) {
      ensureSessionMonitor(scopeDoc);
    }
    checkComposerResponseGuard();
  };
  const schedule = () => {
    if (pending || applying) return;
    pending = true;
    window.setTimeout(() => {
      pending = false;
      apply();
    }, 50);
  };

  const BADGE_RELEVANT_SELECTOR = [
    TOOLTIP_TRIGGER_SELECTOR,
    TITLE_SELECTOR,
    CHAT_TITLE_BUTTON_SELECTOR,
    USER_MESSAGE_SELECTOR,
    COMPOSER_ROOT_SELECTOR,
    '.app-header-tint',
    NEW_WINDOW_BUTTON_SELECTOR,
    WINDOW_CONTROL_SELECTOR,
    'iframe'
  ].join(',');

  function mutationTouchesBadgeSource(record) {
    const target = record.target instanceof Element
      ? record.target
      : record.target?.parentElement;
    if (target?.hasAttribute(BADGE_ID) || target?.closest('[' + BADGE_ID + ']')) return false;
    if (target?.matches(BADGE_RELEVANT_SELECTOR) || target?.closest(BADGE_RELEVANT_SELECTOR)) return true;
    return Array.from(record.addedNodes || []).some((node) => {
      return node instanceof Element && (
        node.matches(BADGE_RELEVANT_SELECTOR) || Boolean(node.querySelector(BADGE_RELEVANT_SELECTOR))
      );
    });
  }

  const observer = new MutationObserver((records) => {
    if (records.some(mutationTouchesBadgeSource)) schedule();
  });
  window.addEventListener('resize', schedule, { passive: true });
  const observe = () => {
    if (observing || !document.documentElement) return;
    observer.observe(document.documentElement, {
      attributes: true,
      attributeFilter: ['aria-label', 'data-thread-title'],
      childList: true,
      subtree: true
    });
    observing = true;
  };
  const disconnect = () => {
    if (!observing) return;
    observer.disconnect();
    observing = false;
  };
  const apply = () => {
    const wasObserving = observing;
    if (wasObserving) disconnect();
    applying = true;
    try {
      for (const scopeDoc of [document, ...Array.from(document.querySelectorAll('iframe')).map((frame) => {
        try { return frame.contentDocument; } catch { return null; }
      }).filter(Boolean)]) {
        ensureBadge(scopeDoc);
        ensureSessionMonitor(scopeDoc);
      }
    } finally {
      applying = false;
      if (wasObserving) observe();
    }
  };

  const start = () => {
    disconnect();
    apply();
    observe();
    if (!sessionMonitorTimer) {
      sessionMonitorTimer = window.setInterval(updateSessionMonitor, SESSION_MONITOR_INTERVAL_MS);
    }
  };

  window.__CODEX_PLUS_CONTEXT_BADGE = {
    apply,
    observer,
    composerResponseGuard,
    setStatus(nextStatus) {
      statusText = normalizeText(nextStatus);
      apply();
    },
    clearStatus() {
      statusText = '';
      apply();
    }
  };

  window.__CODEX_PLUS_SESSION_MONITOR_STATE = () => readSessionMonitorState(document);

  window.addEventListener('codex-plus-usage-updated', apply);
  window.addEventListener('codex-plus-auto-continue-status', (event) => {
    const detail = event?.detail || {};
    if (document.querySelector('[data-codex-plus-auto-continue-alert]')) return;
    const alert = document.createElement('div');
    alert.setAttribute('data-codex-plus-auto-continue-alert', 'true');
    alert.setAttribute('role', 'status');
    alert.setAttribute('aria-label', 'Codex auto-continue status');
    const succeeded = detail.status === 'started' || detail.ok === true;
    const title = document.createElement('div');
    title.textContent = succeeded ? 'Auto-continue started' : 'Auto-continue did not start';
    title.style.fontWeight = '700';
    const details = document.createElement('div');
    details.textContent = String(detail.message || (succeeded
      ? 'A new turn was started after the model-capacity error.'
      : 'No automatic continuation was started.'));
    details.style.marginTop = '6px';
    const dismiss = document.createElement('button');
    dismiss.type = 'button';
    dismiss.textContent = 'Dismiss';
    dismiss.setAttribute('aria-label', 'Dismiss auto-continue alert');
    dismiss.style.marginTop = '10px';
    dismiss.style.padding = '4px 10px';
    dismiss.style.cursor = 'pointer';
    dismiss.addEventListener('click', () => alert.remove());
    alert.append(title, details, dismiss);
    Object.assign(alert.style, {
      position:'fixed', top:'56px', left:'50%', transform:'translateX(-50%)', zIndex:'2147483647',
      padding:'12px 16px', minWidth:'360px', maxWidth:'min(720px, calc(100vw - 32px))',
      borderRadius:'8px', background:succeeded ? '#166534' : '#92400e', color:'#fff',
      font:'13px system-ui', boxShadow:'0 4px 18px #0008'
    });
    (document.body || document.documentElement).appendChild(alert);
  });
  window.addEventListener('codex-plus-usage-limit-scheduled', (event) => {
    const detail = event?.detail || {};
    document.querySelector('[data-codex-plus-usage-limit-alert]')?.remove();
    const alert = document.createElement('div');
    alert.setAttribute('data-codex-plus-usage-limit-alert', 'true');
    alert.setAttribute('role', 'status');
    alert.setAttribute('aria-label', 'Codex usage limit auto-continue schedule');
    const title = document.createElement('div');
    title.textContent = 'Usage limit reached';
    title.style.fontWeight = '700';
    const details = document.createElement('div');
    details.textContent = String(detail.message || 'Auto-continue will run when usage resets.');
    details.style.marginTop = '6px';
    const dismiss = document.createElement('button');
    dismiss.type = 'button';
    dismiss.textContent = 'Dismiss';
    dismiss.setAttribute('aria-label', 'Dismiss usage limit schedule');
    dismiss.style.marginTop = '10px';
    dismiss.style.padding = '4px 10px';
    dismiss.style.cursor = 'pointer';
    dismiss.addEventListener('click', () => alert.remove());
    alert.append(title, details, dismiss);
    Object.assign(alert.style, {
      position:'fixed', top:'56px', left:'50%', transform:'translateX(-50%)', zIndex:'2147483647',
      padding:'12px 16px', minWidth:'360px', maxWidth:'min(720px, calc(100vw - 32px))',
      borderRadius:'8px', border:'1px solid #d1d5db', background:'#fff', color:'#111827',
      font:'13px system-ui', boxShadow:'0 4px 18px #0003'
    });
    (document.body || document.documentElement).appendChild(alert);
  });
  function installPageHealthNoticeListener() {
    if (window.__CODEX_PLUS_PAGE_HEALTH_NOTICE_LISTENER) return;
    window.__CODEX_PLUS_PAGE_HEALTH_NOTICE_LISTENER = true;
    window.addEventListener('codex-plus-page-health-notice', (event) => {
    const detail = event?.detail || {};
    const phase = String(detail.phase || 'incident');
    const recovered = phase === 'recovered';
    const attemptingRecovery = phase === 'recovery-attempt';
    const recoveryFailed = phase === 'recovery-failed';
    const incidentId = String(detail.incident_id || 'unknown');
    const applicationError = String(detail.reason || '') === 'snag-page' || String(detail.target_status || '') === 'responsive-snag';
    const recoveryAttempt = detail.recovery_attempt || {};
    const recoveryFailure = detail.recovery_failure || {};
    const recovery = detail.recovery || {};
    const cdp = detail.cdp_snapshot || {};
    const renderers = Array.isArray(detail.renderer_diagnostics) ? detail.renderer_diagnostics : [];
    const targetResults = Array.isArray(detail.target_results) ? detail.target_results : [];
    const formatBytes = (value) => {
      const number = Number(value);
      return Number.isFinite(number) ? `${(number / (1024 * 1024)).toFixed(1)} MB` : 'unknown';
    };
    const rendererLines = renderers.length
      ? renderers.map((renderer) => [
        'PID ' + String(renderer.process_id || '?'),
        'responding=' + String(renderer.responding ?? 'unknown'),
        'CPU=' + String(renderer.cpu_time_seconds ?? 'unknown') + 's',
        'memory=' + formatBytes(renderer.working_set_bytes),
        'threads=' + String(renderer.thread_count ?? 'unknown')
      ].join(' | '))
      : ['No renderer snapshot was available.'];
    const targetLines = targetResults.length
      ? targetResults.map((target) => [
        String(target.status || 'unknown'),
        String(target.target_url || target.target_id || 'unknown'),
        target.target_id ? 'target=' + String(target.target_id) : '',
        target.duration_ms !== undefined ? String(target.duration_ms) + 'ms' : ''
      ].filter(Boolean).join(' | '))
      : ['No per-target result was available.'];
    const snagEvidenceLines = applicationError
      ? [
        'Snag marker found: ' + String(detail.snag_marker_found ?? 'unknown'),
        'Retry marker found: ' + String(detail.retry_marker_found ?? 'unknown'),
        'Snag marker visible: ' + String(detail.snag_marker_visible ?? 'unknown'),
        'Retry marker visible: ' + String(detail.retry_marker_visible ?? 'unknown'),
        'Captured body length: ' + String(detail.body_text_length ?? 'unknown'),
        detail.snag_match_context ? 'Snag match context: ' + String(detail.snag_match_context) : ''
      ].filter(Boolean)
      : [];
    const fullText = [
      'Incident: ' + incidentId,
      'Detected: ' + String(detail.detected_at || 'unknown'),
      'Reason: ' + String(detail.reason || 'unknown'),
      'Diagnostic stage: ' + String(detail.diagnostic_stage || 'unknown'),
      'Target: ' + String(detail.target_url || detail.target_id || 'unknown'),
      'Target status: ' + String(detail.target_status || 'unknown'),
      'Reload: ' + String(recoveryAttempt.result || 'not requested'),
      recoveryFailure.result ? 'Recovery failure: ' + String(recoveryFailure.result) : '',
      recoveryFailure.error ? 'Recovery error: ' + String(recoveryFailure.error) : '',
      'Recovery attempt: ' + String(recoveryAttempt.result || 'none'),
      'Recovery observed: ' + String(recovery.observed_at || 'not yet'),
      'CDP endpoint reachable: ' + String(cdp.endpoint_reachable ?? 'unknown'),
      'CDP targets: ' + String(cdp.target_count ?? 'unknown') + ' (Codex pages: ' + String(cdp.codex_page_count ?? 'unknown') + ')',
      applicationError ? 'Automatic action: retrying in the background; a new Plus window opens if retries fail' : '',
      'Target results:\n' + targetLines.join('\n'),
      ...snagEvidenceLines,
      'Renderer diagnostics:\n' + rendererLines.join('\n'),
      detail.body_text ? 'Captured page text: ' + String(detail.body_text) : ''
    ].filter(Boolean).join('\n');
    const alert = document.querySelector('[data-codex-plus-page-health-alert]') || document.createElement('div');
    alert.setAttribute('data-codex-plus-page-health-alert', 'true');
    alert.setAttribute('data-incident-id', incidentId);
    alert.setAttribute('role', 'alertdialog');
    alert.setAttribute('aria-live', 'assertive');
    alert.setAttribute('aria-label', 'Codex page health notice');
    const title = document.createElement('div');
    title.textContent = recovered
      ? applicationError
        ? 'Codex page error cleared'
        : 'Codex recovered a window problem'
      : applicationError
        ? 'Codex found a page error (window kept open)'
        : attemptingRecovery
          ? 'Codex is recovering a window problem'
          : recoveryFailed
            ? 'Codex could not recover a window problem'
            : 'Codex detected a window problem';
    title.style.fontWeight = '700';
    const summary = document.createElement('div');
    summary.textContent = recovered
      ? applicationError
        ? 'The page is responding again. The original application-error diagnosis is retained below.'
        : 'The replacement window is responding. The original diagnosis is retained below.'
      : applicationError
        ? 'The page responded to diagnostics, so Codex is retrying it in the background while keeping this window open.'
        : attemptingRecovery
          ? 'A recovery action was started. The original diagnosis is retained below.'
          : recoveryFailed
            ? 'The recovery action did not produce a responsive document. Open Details to see the exact failure.'
            : 'Diagnostics were captured before recovery. Open Details to see what failed.';
    summary.style.marginTop = '6px';
    const details = document.createElement('pre');
    details.textContent = fullText;
    details.hidden = true;
    details.style.whiteSpace = 'pre-wrap';
    details.style.margin = '10px 0 0';
    details.style.maxHeight = 'calc(100vh - 180px)';
    details.style.overflow = 'auto';
    details.style.font = '12px ui-monospace, SFMono-Regular, Consolas, monospace';
    const buttons = document.createElement('div');
    buttons.style.display = 'flex';
    buttons.style.gap = '6px';
    buttons.style.marginTop = '10px';
    const detailsButton = document.createElement('button');
    detailsButton.type = 'button';
    detailsButton.textContent = 'Details';
    detailsButton.setAttribute('aria-expanded', 'false');
    detailsButton.addEventListener('click', () => {
      details.hidden = !details.hidden;
      detailsButton.textContent = details.hidden ? 'Details' : 'Hide details';
      detailsButton.setAttribute('aria-expanded', String(!details.hidden));
    });
    const copy = document.createElement('button');
    copy.type = 'button';
    copy.textContent = 'Copy';
    copy.setAttribute('aria-label', 'Copy Codex page health details');
    copy.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(fullText);
      } catch {
        const input = document.createElement('textarea');
        input.value = fullText;
        document.body.appendChild(input);
        input.select();
        document.execCommand('copy');
        input.remove();
      }
      copy.textContent = 'Copied';
    });
    const dismiss = document.createElement('button');
    dismiss.type = 'button';
    dismiss.textContent = 'Dismiss';
    dismiss.setAttribute('aria-label', 'Dismiss Codex page health notice');
    dismiss.addEventListener('click', () => alert.remove());
    for (const button of [detailsButton, copy, dismiss]) {
      button.style.padding = '4px 10px';
      button.style.cursor = 'pointer';
    }
    buttons.append(detailsButton, copy, dismiss);
    alert.replaceChildren(title, summary, details, buttons);
    Object.assign(alert.style, {
      position:'fixed', top:'16px', left:'50%', transform:'translateX(-50%)', zIndex:'2147483647',
      boxSizing:'border-box', maxHeight:'calc(100vh - 32px)', overflow:'hidden',
      padding:'12px 16px', minWidth:'360px', maxWidth:'min(760px, calc(100vw - 32px))',
      borderRadius:'8px', background:recovered ? '#166534' : attemptingRecovery ? '#92400e' : '#7f1d1d',
      color:'#fff', font:'13px system-ui', boxShadow:'0 4px 18px #0008'
    });
    if (!alert.isConnected) (document.body || document.documentElement).appendChild(alert);
    });
  }
  window.addEventListener('codex-plus-session-alert', (event) => {
    const detail = event?.detail || {};
    if (document.querySelector('[data-codex-plus-session-alert]')) return;
    const alert = document.createElement('div');
    alert.setAttribute('data-codex-plus-session-alert', 'true');
    alert.setAttribute('role', 'alertdialog');
    alert.setAttribute('aria-label', 'Codex session monitor alert');
    const title = document.createElement('div');
    title.textContent = detail.composerResponseGuard
      ? 'Response may have stopped early'
      : detail.shell_error ? 'Shell error' : 'Session may have stopped early';
    title.style.fontWeight = '700';
    const details = document.createElement('div');
    const responseInProgress = typeof detail.isResponseInProgress === 'boolean'
      ? detail.isResponseInProgress
      : detail.is_response_in_progress;
    const activeFlags = Array.isArray(detail.activeFlags) ? detail.activeFlags : detail.active_flags;
    const feedbackDiagnostics = detail.feedbackDiagnostics || {};
    const feedbackLabels = Array.isArray(feedbackDiagnostics.feedbackLabels)
      ? feedbackDiagnostics.feedbackLabels.join(' | ')
      : 'none';
    const buttonStatuses = Array.isArray(feedbackDiagnostics.buttonStatuses)
      ? feedbackDiagnostics.buttonStatuses
      : [];
    const buttonStatusLines = buttonStatuses.map((button) => [
      '#' + String(button.index),
      'name=' + JSON.stringify(button.name || 'unlabeled'),
      'kind=' + String(button.kind || 'other'),
      'role=' + String(button.role || 'unknown'),
      'visible=' + String(button.visible === true),
      'disabled=' + String(button.disabled === true),
      'pressed=' + JSON.stringify(button.ariaPressed || 'unknown'),
      'expanded=' + JSON.stringify(button.ariaExpanded || 'unknown'),
      'state=' + JSON.stringify(button.dataState || 'unknown'),
      'testid=' + JSON.stringify(button.testId || 'unknown')
    ].join(' '));
    const nativeThreadRowStatusState = detail.nativeThreadRowStatusState || {};
    const nativeStatusState = nativeThreadRowStatusState.statusState || null;
    let nativeStatusStateText = 'unknown';
    try {
      nativeStatusStateText = nativeStatusState ? JSON.stringify(nativeStatusState) : 'none';
    } catch {
      nativeStatusStateText = '[unserializable]';
    }
    const statusRows = [
        detail.error_message ? 'Error: ' + String(detail.error_message) : '',
        detail.error_code ? 'Code: ' + String(detail.error_code) : '',
        'Project: ' + String(detail.project || 'unknown'),
        'CWD: ' + String(detail.cwd || 'unknown'),
        'Name: ' + String(detail.name || detail.session || 'unknown'),
        'Session: ' + String(detail.session || 'unknown'),
        'Turn: ' + String(detail.turn || 'unknown'),
        'Path: ' + String(detail.path || 'unknown'),
        'Last event: ' + String(detail.last_type || 'unknown'),
        'Record: line ' + String(detail.record_line || '?') + ', ' + String(detail.record_type || 'unknown') + ', id ' + String(detail.record_id || 'unknown'),
        'Record timestamp: ' + String(detail.record_timestamp || 'unknown'),
        'Age: ' + String(detail.age_seconds || '?') + ' seconds',
        'Runtime state: ' + String(detail.runtime_state || 'unknown'),
        'isResponseInProgress: ' + String(responseInProgress === true
          ? true
          : responseInProgress === false ? false : 'unknown'),
        'Active flags: ' + (Array.isArray(activeFlags) && activeFlags.length
          ? activeFlags.join(', ')
          : 'none'),
        'Triggered by: ' + String(detail.trigger || 'missing terminal event')
      ].filter(Boolean);
    const composerStatusRows = [
      'Project: ' + String(detail.project || 'unknown'),
      'Name: ' + String(detail.name || detail.session || 'unknown'),
      'Session: ' + String(detail.session || 'unknown'),
      'Runtime state: ' + String(detail.runtime_state || 'unknown'),
      'isResponseInProgress: ' + String(responseInProgress === true
        ? true
        : responseInProgress === false ? false : 'unknown'),
      'submitButtonMode: ' + JSON.stringify(detail.submitButtonMode || 'unknown'),
      'isConversationStreaming: ' + String(typeof detail.isConversationStreaming === 'boolean'
        ? detail.isConversationStreaming : 'unknown'),
      'executionInProgress: ' + String(typeof detail.executionInProgress === 'boolean'
        ? detail.executionInProgress : 'unknown'),
      'managerStreaming: ' + String(typeof detail.managerStreaming === 'boolean'
        ? detail.managerStreaming : 'unknown'),
      'Native thread-row status known: ' + String(nativeThreadRowStatusState.known === true),
      'Native thread-row status thread: ' + String(nativeThreadRowStatusState.threadId || 'unknown'),
      'Native thread-row status type: ' + String(nativeStatusState?.type || 'unknown'),
      'Native thread-row React statusState: ' + nativeStatusStateText,
      'Active flags: ' + (Array.isArray(activeFlags) && activeFlags.length
        ? activeFlags.join(', ')
        : 'none'),
      'Feedback pair found: ' + String(feedbackDiagnostics.pairFound === true),
      'Feedback assistant messages: ' + String(feedbackDiagnostics.assistantMessages ?? 'unknown'),
      'Feedback latest assistant: ' + String(feedbackDiagnostics.latestAssistant ?? 'unknown'),
      'Feedback scope depth: ' + String(feedbackDiagnostics.scopeDepth ?? 'unknown'),
      'Feedback buttons: ' + String(feedbackDiagnostics.candidateButtons ?? 'unknown')
        + ' total, ' + String(feedbackDiagnostics.visibleButtons ?? 'unknown') + ' visible',
      'Feedback classifications: like=' + String(feedbackDiagnostics.likeButtons ?? 'unknown')
        + ', dislike=' + String(feedbackDiagnostics.dislikeButtons ?? 'unknown'),
      'Feedback labels: ' + feedbackLabels,
      'All button statuses:\n' + (buttonStatusLines.length
        ? buttonStatusLines.join('\n')
        : 'none'),
      'Triggered by: ' + String(detail.trigger || 'missing terminal event')
    ];
    details.textContent = detail.composerResponseGuard
      ? [
        String(detail.message || 'isResponseInProgress became false before Like/Dislike feedback controls appeared.'),
        '',
        ...composerStatusRows
      ].join('\n')
      : statusRows.join('\n');
    details.style.whiteSpace = 'pre-wrap';
    details.style.marginTop = '6px';
    details.style.maxHeight = 'calc(100vh - 120px)';
    details.style.overflowY = 'auto';
    details.style.overflowX = 'auto';
    details.style.paddingRight = '8px';
    const dismiss = document.createElement('button');
    dismiss.type = 'button';
    dismiss.textContent = 'Dismiss';
    dismiss.setAttribute('aria-label', 'Dismiss session monitor alert');
    dismiss.style.marginTop = '10px';
    dismiss.style.padding = '4px 10px';
    dismiss.style.cursor = 'pointer';
    dismiss.addEventListener('click', () => alert.remove());
    const copy = document.createElement('button');
    copy.type = 'button';
    copy.textContent = 'Copy';
    copy.setAttribute('aria-label', 'Copy session monitor alert details');
    copy.style.marginTop = '10px';
    copy.style.marginInlineStart = '6px';
    copy.style.padding = '4px 10px';
    copy.style.cursor = 'pointer';
    copy.addEventListener('click', async () => {
      const text = [title.textContent, details.textContent].join('\n');
      try {
        await navigator.clipboard.writeText(text);
      } catch {
        const input = document.createElement('textarea');
        input.value = text;
        document.body.appendChild(input);
        input.select();
        document.execCommand('copy');
        input.remove();
      }
      copy.textContent = 'Copied';
      alert.remove();
    });
    alert.append(title, details, dismiss, copy);
    Object.assign(alert.style, { position:'fixed', top:'16px', left:'50%', transform:'translateX(-50%)', zIndex:'2147483647', boxSizing:'border-box', maxHeight:'calc(100vh - 32px)', overflow:'hidden', padding:'12px 16px', minWidth:'360px', maxWidth:'min(720px, calc(100vw - 32px))', borderRadius:'8px', background:'#7f1d1d', color:'#fff', font:'13px system-ui', boxShadow:'0 4px 18px #0008' });
    (document.body || document.documentElement).appendChild(alert);
  });

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', () => {
      start();
    }, { once: true });
  } else {
    start();
  }
})();
'@
}
