function Get-CodexContextBadgePayload {
    @'
(function () {
  const usageStatusStyle = document.createElement('style');
  usageStatusStyle.textContent = 'section[role="status"]:has(button[aria-label="Usage details"]){display:none!important}';
  (document.head || document.documentElement).appendChild(usageStatusStyle);

  const BADGE_ID = 'data-codex-plus-context-badge';
  const OPEN_ELSEWHERE_HIDE_STYLE_ID = 'codex-plus-open-elsewhere-hide-style';
  const OPEN_ELSEWHERE_TITLE = 'This is open in another app';
  const OPEN_ELSEWHERE_MESSAGE = 'Close it there to continue here.';
  const observedOpenElsewhereDocuments = new WeakSet();

  function normalizeAlertText(text) {
    return String(text || '').replace(/\s+/g, ' ').trim();
  }

  function hideOpenElsewhereAlerts(scopeDoc) {
    if (!scopeDoc) return;
    const root = scopeDoc.head || scopeDoc.documentElement;
    if (root && !scopeDoc.getElementById(OPEN_ELSEWHERE_HIDE_STYLE_ID)) {
      const style = scopeDoc.createElement('style');
      style.id = OPEN_ELSEWHERE_HIDE_STYLE_ID;
      style.textContent = '[data-codex-plus-hide-open-alert]{display:none!important}';
      root.appendChild(style);
    }
    for (const alert of Array.from(scopeDoc.querySelectorAll('[role="alert"]'))) {
      const title = Array.from(alert.querySelectorAll('h1,h2,h3,[role="heading"]'))
        .some((heading) => normalizeAlertText(heading.textContent) === OPEN_ELSEWHERE_TITLE);
      const message = normalizeAlertText(alert.textContent).includes(OPEN_ELSEWHERE_MESSAGE);
      if (title && message) {
        alert.setAttribute('data-codex-plus-hide-open-alert', 'true');
      }
    }
  }

  function installOpenElsewhereAlertHider(scopeDoc) {
    if (!scopeDoc) return;
    hideOpenElsewhereAlerts(scopeDoc);
    if (observedOpenElsewhereDocuments.has(scopeDoc)) return;
    const observer = new MutationObserver(() => hideOpenElsewhereAlerts(scopeDoc));
    observer.observe(scopeDoc, { childList: true, subtree: true });
    observedOpenElsewhereDocuments.add(scopeDoc);
  }

  installOpenElsewhereAlertHider(document);

  if (window.__CODEX_PLUS_CONTEXT_BADGE && window.__CODEX_PLUS_CONTEXT_BADGE.observer) {
    return;
  }

  const BADGE_HOST_ID = 'data-codex-plus-context-badge-host';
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
  let statusText = '';

  function normalizeText(text) {
    return String(text || '').replace(/\s+/g, ' ').trim();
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
    const runtimeTitle = normalizeText(window.__CODEX_PLUS_NATIVE_WINDOW_TITLE);
    if (runtimeTitle) return runtimeTitle;
    const projectContext = window.__CODEX_PLUS_PROJECT_WINDOW_CONTEXT;
    if (projectContext?.name) return normalizeText(projectContext.name);
    const activeThread = scopeDoc?.querySelector('[data-codex-plus-sidebar-synthetic-row="threads"][data-app-action-sidebar-thread-active]:not([data-app-action-sidebar-thread-active="false"])');
    const activeProject = normalizeText(activeThread?.getAttribute('data-codex-plus-thread-project-title'));
    if (activeProject) return activeProject;
    const title = normalizeText(scopeDoc?.title);
    if (title.startsWith('Codex Plus Project:')) return normalizeText(title.slice('Codex Plus Project:'.length));
    return title;
  }

  function ensureBadge(scopeDoc) {
    if (!scopeDoc) return;
    installOpenElsewhereAlertHider(scopeDoc);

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
      badge.style.maxWidth = 'calc(100vw - 240px)';
      badge.style.overflow = 'visible';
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
    const nextText = stripBidiMarks(['Plus', title, statusText, usage || percent].filter(Boolean).join(' '));
    if (badge.textContent !== nextText) {
      badge.textContent = nextText;
    }
  }

  let pending = false;
  let observing = false;
  let applying = false;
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
  };

  window.__CODEX_PLUS_CONTEXT_BADGE = {
    apply,
    observer,
    setStatus(nextStatus) {
      statusText = normalizeText(nextStatus);
      apply();
    },
    clearStatus() {
      statusText = '';
      apply();
    }
  };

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
    title.textContent = detail.shell_error ? 'Shell error' : 'Session may have stopped early';
    title.style.fontWeight = '700';
    const details = document.createElement('div');
    details.textContent = [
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
      'Triggered by: ' + String(detail.trigger || 'missing terminal event')
    ].join('\n');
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
    document.addEventListener('DOMContentLoaded', start, { once: true });
  } else {
    start();
  }
})();
'@
}
