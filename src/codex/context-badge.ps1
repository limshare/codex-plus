function Get-CodexContextBadgePayload {
    @'
(function () {
  const usageStatusStyle = document.createElement('style');
  usageStatusStyle.textContent = 'section[role="status"]:has(button[aria-label="Usage details"]){display:none!important}@keyframes codex-plus-preload-spin{to{transform:rotate(360deg)}}';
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
  const TOOLTIP_TRIGGER_SELECTOR = '[aria-label^="Context usage:"]';
  const CONVERSATION_SELECTOR = '[data-thread-find-target="conversation"]';
  const PLAN_PANEL_SELECTOR = '[role="tabpanel"][aria-label="Plan"][data-tab-id="plan"]';
  const COMPOSER_ROOT_SELECTOR = '[data-codex-composer-root]';
  const COMPOSER_EDITOR_SELECTOR = 'div.ProseMirror[data-codex-composer="true"], div.ProseMirror, textarea, [contenteditable="true"]';
  const COMPOSER_FEEDBACK_GRACE_MS = 3000;
  let statusText = '';

  const composerResponseGuard = {
    observer: null,
    discoveryObserver: null,
    observedRoot: null,
    threadId: '',
    responseInProgress: false,
    alertRaised: false,
    checkQueued: false,
    feedbackTimer: null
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
    const activeRow = Array.from(scopeDoc.querySelectorAll('[data-app-action-sidebar-thread-active="true"]'))
      .find((row) => !row.closest('[data-codex-plus-sidebar-synthetic-row="threads"]'));
    return normalizeThreadId(activeRow?.getAttribute('data-app-action-sidebar-thread-id'));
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

    const state = readSessionMonitorDisplayState(scopeDoc);
    const flags = Array.isArray(state.activeFlags) ? state.activeFlags : [];
    const nextText = [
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
    const label = normalizeText([
      button.getAttribute('aria-label'),
      button.getAttribute('title'),
      button.getAttribute('data-testid')
    ].filter(Boolean).join(' ')).toLowerCase();
    if (/^(?:like|good response|thumbs?\s*up|helpful)(?:\b|\s)/i.test(label)) return 'like';
    if (/^(?:dislike|bad response|thumbs?\s*down|not helpful)(?:\b|\s)/i.test(label)) return 'dislike';
    return '';
  }

  function findLatestFeedbackPair(scopeDoc = document) {
    const assistantMessages = Array.from(scopeDoc.querySelectorAll('[data-message-author-role="assistant"]'));
    const message = assistantMessages[assistantMessages.length - 1] || scopeDoc;
    const buttons = Array.from(message.querySelectorAll('button'));
    let like = null;
    let dislike = null;
    for (const button of buttons) {
      const kind = classifyFeedbackButton(button);
      if (kind === 'like') like = button;
      if (kind === 'dislike') dislike = button;
    }
    return like && dislike ? { like, dislike } : null;
  }

  function raiseComposerResponseAlert() {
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
        isConversationStreaming: displayState.isConversationStreaming,
        submitButtonMode: displayState.submitButtonMode
      }
    }));
  }

  function checkComposerResponseGuard() {
    composerResponseGuard.checkQueued = false;
    const composerState = readComposerReactState(document);
    if (!composerState?.known) return;
    const currentThreadId = normalizeThreadId(composerState.threadId || composerState.conversationId);
    if (composerResponseGuard.threadId && currentThreadId
      && composerResponseGuard.threadId !== currentThreadId) {
      if (composerResponseGuard.feedbackTimer) {
        window.clearTimeout(composerResponseGuard.feedbackTimer);
        composerResponseGuard.feedbackTimer = null;
      }
      composerResponseGuard.threadId = currentThreadId;
      composerResponseGuard.responseInProgress = false;
      composerResponseGuard.alertRaised = false;
      return;
    }
    if (currentThreadId) composerResponseGuard.threadId = currentThreadId;
    if (composerState.isResponseInProgress === true) {
      if (composerResponseGuard.feedbackTimer) {
        window.clearTimeout(composerResponseGuard.feedbackTimer);
        composerResponseGuard.feedbackTimer = null;
      }
      composerResponseGuard.responseInProgress = true;
      composerResponseGuard.alertRaised = false;
      return;
    }
    if (composerState.isResponseInProgress !== false || !composerResponseGuard.responseInProgress) return;
    composerResponseGuard.responseInProgress = false;
    if (composerResponseGuard.feedbackTimer || composerResponseGuard.alertRaised) return;
    // The response state settles before the assistant message's feedback
    // controls mount. Give the latest reply time to render before alerting.
    composerResponseGuard.feedbackTimer = window.setTimeout(() => {
      composerResponseGuard.feedbackTimer = null;
      const settledState = readComposerReactState(document);
      if (settledState?.isResponseInProgress !== false) return;
      const settledThreadId = normalizeThreadId(settledState.threadId || settledState.conversationId);
      if (!settledThreadId || settledThreadId !== composerResponseGuard.threadId) return;
      if (!findLatestFeedbackPair(document) && !composerResponseGuard.alertRaised) {
        composerResponseGuard.alertRaised = true;
        raiseComposerResponseAlert();
      }
    }, COMPOSER_FEEDBACK_GRACE_MS);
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
      'Active flags: ' + (Array.isArray(activeFlags) && activeFlags.length
        ? activeFlags.join(', ')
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
    Object.assign(alert.style, { position:'fixed', top:'56px', left:'50%', transform:'translateX(-50%)', zIndex:'2147483647', padding:'12px 16px', minWidth:'360px', maxWidth:'min(720px, calc(100vw - 32px))', borderRadius:'8px', background:'#7f1d1d', color:'#fff', font:'13px system-ui', boxShadow:'0 4px 18px #0008' });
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
