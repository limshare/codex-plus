function Get-CodexOpenElsewhereHiderPayload {
    @'
(function () {
  const ROOT_MARKER = 'data-codex-plus-open-elsewhere-hidden';
  const FORCED_COMPOSER_MARKER = 'data-codex-plus-forced-composer';
  const BLOCKER_HEADING = 'This is open in another app';
  const BLOCKER_DETAIL = 'Close it there to continue here';
  const COMPOSER_SELECTOR = '[data-codex-composer="true"], [data-codex-composer-root], div.ProseMirror[contenteditable="true"], [contenteditable="true"][role="textbox"], textarea';
  const STYLE_ID = 'codex-plus-open-elsewhere-hider-css';

  function normalize(value) {
    return String(value || '').replace(/\s+/g, ' ').trim();
  }

  function installStyle() {
    if (!document.head) return;
    let style = document.getElementById(STYLE_ID);
    if (!style) {
      style = document.createElement('style');
      style.id = STYLE_ID;
      document.head.appendChild(style);
    }
    const css = [
      '[' + ROOT_MARKER + '="true"] { display: none !important; }',
      '[' + FORCED_COMPOSER_MARKER + '="true"] {',
      '  display: block !important;',
      '  visibility: visible !important;',
      '  opacity: 1 !important;',
      '  pointer-events: auto !important;',
      '}'
    ].join('\n');
    if (style.textContent !== css) style.textContent = css;
  }

  function containsBlocker(element) {
    const text = normalize(element?.textContent);
    return text.includes(BLOCKER_HEADING) && text.includes(BLOCKER_DETAIL);
  }

  function isSmallEnough(element) {
    const text = normalize(element?.textContent);
    return text.length > 0 && text.length <= 600;
  }

  function findBlocker() {
    const body = document.body;
    if (!body) return null;
    const bodyText = normalize(body.textContent);
    if (!bodyText.includes(BLOCKER_HEADING) || !bodyText.includes(BLOCKER_DETAIL)) return null;

    const walker = document.createTreeWalker(body, NodeFilter.SHOW_TEXT);
    let node;
    while ((node = walker.nextNode())) {
      if (!normalize(node.nodeValue).includes(BLOCKER_HEADING)) continue;
      let root = node.parentElement;
      for (let depth = 0; root && depth < 8; depth += 1, root = root.parentElement) {
        if (!isSmallEnough(root) || !containsBlocker(root)) continue;
        if (root.querySelector('button, [role="button"]') || root === node.parentElement) return root;
      }
    }
    return null;
  }

  function hideBlocker() {
    const blocker = findBlocker();
    if (!blocker) return false;
    blocker.setAttribute(ROOT_MARKER, 'true');
    blocker.setAttribute('aria-hidden', 'true');
    return true;
  }

  function forceComposerVisible() {
    const composers = Array.from(document.querySelectorAll(COMPOSER_SELECTOR));
    if (composers.length === 0) return false;

    for (const composer of composers) {
      composer.removeAttribute('hidden');
      if (composer.getAttribute('aria-hidden') === 'true') composer.removeAttribute('aria-hidden');
      composer.setAttribute(FORCED_COMPOSER_MARKER, 'true');

      let ancestor = composer.parentElement;
      for (let depth = 0; ancestor && depth < 4; depth += 1, ancestor = ancestor.parentElement) {
        if (ancestor.hasAttribute('hidden')) ancestor.removeAttribute('hidden');
        if (ancestor.getAttribute('aria-hidden') === 'true') ancestor.removeAttribute('aria-hidden');
        const computed = getComputedStyle(ancestor);
        if (computed.display === 'none') ancestor.style.setProperty('display', 'block', 'important');
        if (computed.visibility === 'hidden') ancestor.style.setProperty('visibility', 'visible', 'important');
        if (computed.opacity === '0') ancestor.style.setProperty('opacity', '1', 'important');
      }
    }
    return true;
  }

  function apply() {
    installStyle();
    const blockerHidden = hideBlocker();
    if (blockerHidden || document.querySelector('[' + ROOT_MARKER + '="true"]')) forceComposerVisible();
  }

  let scheduleTimer = null;
  const schedule = () => {
    if (scheduleTimer) return;
    scheduleTimer = window.setTimeout(() => {
      scheduleTimer = null;
      apply();
    }, 100);
  };

  function start() {
    apply();
    if (!document.documentElement) return;
    const observer = new MutationObserver(schedule);
    observer.observe(document.documentElement, {
      childList: true,
      subtree: true
    });
    window.__CODEX_PLUS_OPEN_ELSEWHERE_HIDER = { observer, apply };
  }

  if (window.__CODEX_PLUS_OPEN_ELSEWHERE_HIDER?.observer) {
    window.__CODEX_PLUS_OPEN_ELSEWHERE_HIDER.apply();
  } else if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', start, { once: true });
  } else {
    start();
  }
})();
'@
}
