function Get-CodexPlusRtlPayloadVersion {
    '2026.11.22.2'
}

function Get-CodexPlusPayload {
    $payload = @'
(function () {
  const RTL_PAYLOAD_VERSION = '__CODEX_PLUS_RTL_PAYLOAD_VERSION__';
  const existingEngine = window.__CODEX_RTL_FIX_CODEX;
  if (existingEngine?.observer && existingEngine.version === RTL_PAYLOAD_VERSION) {
    return;
  }
  if (existingEngine?.observer) {
    try { existingEngine.stop?.(); } catch (error) { }
  }

  const usageStatusStyle = (document.getElementById?.('codex-plus-hide-usage-status-css')) || document.createElement('style');
  usageStatusStyle.id = 'codex-plus-hide-usage-status-css';
  usageStatusStyle.textContent = 'section[role="status"]:has(button[aria-label="Usage details"]){display:none!important}';
  if (!usageStatusStyle.isConnected) (document.head || document.documentElement).appendChild(usageStatusStyle);

  const CONVERSATION_SELECTOR = '[data-thread-find-target="conversation"]';
  const USER_BUBBLE_SELECTOR = '[data-user-message-bubble="true"]';
  const TITLE_SELECTOR = [
    '[data-thread-title="true"]',
    'span[data-thread-title="true"]',
    'div[data-app-action-sidebar-project-row]',
    '[data-app-action-sidebar-project-label]',
    '[data-testid="app-shell-header-context-menu-surface"] [data-app-shell-page-header] button',
    '[data-testid="app-shell-header-context-menu-surface"] .min-w-0.truncate[data-state]'
  ].join(',');
  const SIDEBAR_ROOT_SELECTOR = '[data-app-action-sidebar-scroll]';
  const COMPOSER_SELECTOR = '[contenteditable], [contenteditable="true"], [contenteditable=true], div.ProseMirror, textarea';
  const LIST_CONTAINER_SELECTOR = 'ol, ul';
  const LIST_ITEM_SELECTOR = 'li';
  const BLOCKQUOTE_SELECTOR = 'blockquote';
  const TABLE_SELECTOR = 'table';
  const TABLE_CELL_SELECTOR = 'th, td';
  const TABLE_ALIGNMENT_ATTRIBUTE = 'data-codex-rtl-table-align';
  const TABLE_DIRECTION_ATTRIBUTE = 'data-codex-rtl-table-direction';
  const INLINE_TECHNICAL_SELECTOR = 'code, kbd, samp';
  const TASK_CHECKBOX_SELECTOR = 'input[type="checkbox"]';
  const REQUEST_CARD_PRIMARY_SELECTOR = '[data-codex-composer-request-navigation]';
  const REQUEST_CARD_FALLBACK_SELECTOR = '[class*="request-card"]';
  const REQUEST_CARD_SELECTOR = REQUEST_CARD_PRIMARY_SELECTOR + ', ' + REQUEST_CARD_FALLBACK_SELECTOR;
  const REQUEST_CARD_QUESTION_SELECTOR = '[class~="text-size-chat"]';
  const REQUEST_CARD_OPTION_SELECTOR = '[role="radio"], [role="checkbox"]';
  const REQUEST_CARD_DIRECTION_ATTRIBUTE = 'data-codex-rtl-request-card';
  const REQUEST_CARD_ACTION_ICON_SELECTOR = '[role="radio"] svg[aria-hidden="true"][class~="ms-auto"][class~="rotate-180"]';
  const requestCardOriginalState = new WeakMap();
  const TOOLTIP_SELECTOR = '[role="tooltip"]';
  const TEXT_BLOCK_SELECTOR = [
    'p',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'figcaption',
    '[role="article"]',
    '[data-message-author-role]',
    '[data-testid*="message"]',
    '[data-testid*="markdown"]'
  ].join(',');
  const SKIP_SELECTOR = [
    'pre',
    'code',
    'kbd',
    'samp',
    'textarea',
    'input',
    'button',
    'select',
    'option',
    'svg',
    'canvas',
    'table',
    'thead',
    'tbody',
    'tr',
    'th',
    'td',
    '[role="button"]',
    '[contenteditable="false"]',
    '.cm-editor',
    '.monaco-editor',
    '[data-language]'
  ].join(',');

  const APP_NAV_PILLAR_KEY = '__CODEX_PLUS_APP_NAV_PILLAR_AUTO_HIDE';
  const APP_NAV_PILLAR_SELECTOR = 'nav[aria-label="App navigation"]';
  const APP_NAV_PILLAR_HIDDEN_ATTR = 'data-codex-plus-app-nav-pillar-hidden';
  const APP_NAV_PILLAR_STYLE_ID = 'codex-plus-app-nav-pillar-auto-hide-style';
  const APP_NAV_PILLAR_EDGE_WIDTH = 12;

  function installAppNavigationPillarAutoHide() {
    const previous = window[APP_NAV_PILLAR_KEY];
    if (previous?.version === RTL_PAYLOAD_VERSION) return;
    try { previous?.stop?.(); } catch (error) { }

    // Codex 26.1209+ removed the left-edge `nav[aria-label="App navigation"]`
    // pillar (replaced by the mode switcher inside the sidebar). Skip adding
    // styles, pointermove listeners, and a document-wide MutationObserver when
    // the pillar is not present in this Codex version.
    const initialPillar = document.querySelector(APP_NAV_PILLAR_SELECTOR);
    if (!initialPillar) {
      document.getElementById(APP_NAV_PILLAR_STYLE_ID)?.remove();
      window[APP_NAV_PILLAR_KEY] = {
        version: RTL_PAYLOAD_VERSION,
        inactive: true,
        updateVisibility() {},
        stop() {
          if (window[APP_NAV_PILLAR_KEY]?.version === RTL_PAYLOAD_VERSION) delete window[APP_NAV_PILLAR_KEY];
        }
      };
      return;
    }

    let pillar = initialPillar;
    let lastPointer = null;
    let rememberedWidth = 0;
    let observer = null;
    const style = document.getElementById(APP_NAV_PILLAR_STYLE_ID) || document.createElement('style');
    style.id = APP_NAV_PILLAR_STYLE_ID;
    style.textContent = 'nav[aria-label="App navigation"][' + APP_NAV_PILLAR_HIDDEN_ATTR + '="true"] {'
      + ' flex: 0 0 0px !important; flex-basis: 0px !important; width: 0px !important;'
      + ' min-width: 0px !important; max-width: 0px !important; padding: 0px !important; gap: 0px !important;'
      + ' overflow: hidden !important; opacity: 0 !important; pointer-events: none !important;'
      + ' transition: opacity 120ms linear !important; }';
    if (!style.isConnected) (document.head || document.documentElement).appendChild(style);

    function findPillar() {
      const current = document.querySelector(APP_NAV_PILLAR_SELECTOR);
      if (current !== pillar) {
        pillar = current;
        const width = pillar?.getBoundingClientRect().width || 0;
        if (width > 0) rememberedWidth = width;
      }
      return pillar;
    }

    function isPointerInsideVisiblePillar(point, currentPillar) {
      if (!point || !currentPillar || currentPillar.hasAttribute(APP_NAV_PILLAR_HIDDEN_ATTR)) return false;
      const rect = currentPillar.getBoundingClientRect();
      if (rect.height <= 0) return false;
      const width = rect.width > 0 ? rect.width : rememberedWidth;
      return point.x >= rect.left && point.x <= rect.left + width
        && point.y >= rect.top && point.y <= rect.bottom;
    }

    function setPillarHidden(hidden) {
      const currentPillar = findPillar();
      if (!currentPillar) return;
      if (currentPillar.hasAttribute(APP_NAV_PILLAR_HIDDEN_ATTR) === hidden) return;
      const width = currentPillar.getBoundingClientRect().width;
      if (width > 0) rememberedWidth = width;
      if (hidden) currentPillar.setAttribute(APP_NAV_PILLAR_HIDDEN_ATTR, 'true');
      else currentPillar.removeAttribute(APP_NAV_PILLAR_HIDDEN_ATTR);
    }

    function updateVisibility() {
      const currentPillar = findPillar();
      if (!currentPillar) return;
      const focused = currentPillar.contains(document.activeElement);
      const atEdge = Boolean(lastPointer && lastPointer.x <= APP_NAV_PILLAR_EDGE_WIDTH);
      setPillarHidden(!(focused || atEdge || isPointerInsideVisiblePillar(lastPointer, currentPillar)));
    }

    function handlePointerMove(event) {
      if (event.isPrimary === false || (event.pointerType && event.pointerType !== 'mouse')) return;
      lastPointer = { x: Number(event.clientX), y: Number(event.clientY) };
      updateVisibility();
    }

    function handlePointerLeave() {
      lastPointer = null;
      setPillarHidden(true);
    }

    function handleFocusOut() {
      window.setTimeout(updateVisibility, 0);
    }

    window.addEventListener('pointermove', handlePointerMove, true);
    window.addEventListener('blur', handlePointerLeave, true);
    window.addEventListener('focus', updateVisibility, true);
    document.addEventListener('focusin', updateVisibility, true);
    document.addEventListener('focusout', handleFocusOut, true);

    observer = new MutationObserver(() => {
      const previousPillar = pillar;
      findPillar();
      if (pillar !== previousPillar) updateVisibility();
    });
    if (document.documentElement) observer.observe(document.documentElement, { childList: true, subtree: true });

    const currentPillar = findPillar();
    if (currentPillar) {
      const width = currentPillar.getBoundingClientRect().width;
      if (width > 0) rememberedWidth = width;
      currentPillar.setAttribute(APP_NAV_PILLAR_HIDDEN_ATTR, 'true');
    }

    window[APP_NAV_PILLAR_KEY] = {
      version: RTL_PAYLOAD_VERSION,
      updateVisibility,
      stop() {
        observer?.disconnect();
        observer = null;
        window.removeEventListener('pointermove', handlePointerMove, true);
        window.removeEventListener('blur', handlePointerLeave, true);
        window.removeEventListener('focus', updateVisibility, true);
        document.removeEventListener('focusin', updateVisibility, true);
        document.removeEventListener('focusout', handleFocusOut, true);
        pillar?.removeAttribute(APP_NAV_PILLAR_HIDDEN_ATTR);
        document.getElementById(APP_NAV_PILLAR_STYLE_ID)?.remove();
        if (window[APP_NAV_PILLAR_KEY]?.version === RTL_PAYLOAD_VERSION) delete window[APP_NAV_PILLAR_KEY];
      }
    };
  }

  const INLINE_STYLE_ID = 'data-codex-rtl-fix-style';
  const PROSE_CSS_SELECTORS = [
    '[data-thread-find-target="conversation"] p',
    '[data-thread-find-target="conversation"] h1',
    '[data-thread-find-target="conversation"] h2',
    '[data-thread-find-target="conversation"] h3',
    '[data-thread-find-target="conversation"] h4',
    '[data-thread-find-target="conversation"] h5',
    '[data-thread-find-target="conversation"] h6',
    '[data-thread-find-target="conversation"] figcaption',
    '[data-user-message-bubble="true"] p',
    '[data-user-message-bubble="true"] h1',
    '[data-user-message-bubble="true"] h2',
    '[data-user-message-bubble="true"] h3',
    '[data-user-message-bubble="true"] h4',
    '[data-user-message-bubble="true"] h5',
    '[data-user-message-bubble="true"] h6',
    '[data-user-message-bubble="true"] figcaption'
  ].join(',');
  const RTL_SHARED = window.__CODEX_RTL_SHARED_HELPERS;
  const RTL_RE = RTL_SHARED.RTL_RE;
  const LTR_RE = RTL_SHARED.LTR_RE;
  const STRONG_RE = RTL_SHARED.STRONG_RE;
  const normalizeText = RTL_SHARED.normalizeText;
  const getCellDirection = RTL_SHARED.cellDirection;
  const tableDirectionFromCells = RTL_SHARED.tableDirectionFromCells;
  function stripDiagnosticPrefix(text) {
    return RTL_SHARED.stripDiagnosticPrefix(text);
  }
  function getMeaningfulText(input) {
    return RTL_SHARED.getMeaningfulText(input, INLINE_TECHNICAL_SELECTOR);
  }
  function classifyDirection(input) {
    return RTL_SHARED.classifyDirection(input, INLINE_TECHNICAL_SELECTOR);
  }
  function classifyProseDirection(input) {
    const normalized = getMeaningfulText(input);
    if (!normalized) return 'neutral';

    return RTL_SHARED.proseDirection(normalized) || classifyDirection(normalized);
  }

  const MIXED_LTR_TAIL_ATTRIBUTE = 'data-codex-rtl-ltr-tail';
  const MIXED_LTR_TAIL_CONTAINER_ATTRIBUTE = 'data-codex-rtl-ltr-tail-container';
  const mixedLtrTailContainerOriginalDir = new WeakMap();

  function shouldSkipElement(element) {
    return Boolean(element.closest(SKIP_SELECTOR));
  }

  function cleanupOwnedDirection(element) {
    if (!element || !element.hasAttribute('data-codex-rtl-fix')) return;
    element.removeAttribute('data-codex-rtl-fix');
    element.removeAttribute('dir');
    element.removeAttribute(TABLE_ALIGNMENT_ATTRIBUTE);
    element.style.textAlign = '';
    element.style.unicodeBidi = '';
  }

  function setOwnedDirection(element, direction, marker, unicodeBidi, forceLtr) {
    const shouldApply = direction === 'rtl' || (direction === 'ltr' && forceLtr);
    if (!shouldApply) {
      cleanupOwnedDirection(element);
      return;
    }

    if (element.getAttribute('dir') !== direction) {
      element.setAttribute('dir', direction);
    }
    if (element.getAttribute('data-codex-rtl-fix') !== marker) {
      element.setAttribute('data-codex-rtl-fix', marker);
    }
    const textAlign = direction === 'rtl' ? 'right' : 'left';
    if (element.style.textAlign !== textAlign) {
      element.style.textAlign = textAlign;
    }
    if (element.style.unicodeBidi !== unicodeBidi) {
      element.style.unicodeBidi = unicodeBidi;
    }
  }

  function ensureInlineIslandsStyle() {
    if (!document.head) return;

    const style = document.head.querySelector('style[' + INLINE_STYLE_ID + ']') || document.createElement('style');
    if (style.isConnected) return;
    if (!style.isConnected) {
      style.setAttribute(INLINE_STYLE_ID, 'true');
    }
    style.textContent = [
      PROSE_CSS_SELECTORS + ' {',
      '  unicode-bidi: normal !important;',
      '}',
      '[data-codex-rtl-fix="rtl"] {',
      '  unicode-bidi: isolate !important;',
      '  text-align: right !important;',
      '}',
      '[data-codex-rtl-fix="ltr"] {',
      '  direction: ltr !important;',
      '  unicode-bidi: isolate !important;',
      '  text-align: left !important;',
      '}',
      '[' + MIXED_LTR_TAIL_ATTRIBUTE + '="true"] {',
      '  direction: ltr !important;',
      '  unicode-bidi: isolate !important;',
      '}',
      'blockquote[data-codex-rtl-fix="rtl"] {',
      '  border-left: 0 !important;',
      '  border-right: 0.25rem solid currentColor !important;',
      '  border-inline-start: 0;',
      '  border-inline-end: 0.25rem solid currentColor;',
      '  padding-left: 0 !important;',
      '  padding-right: 1rem !important;',
      '  padding-inline-start: 0;',
      '  padding-inline-end: 1rem;',
      '}',
      'li[data-codex-rtl-fix="rtl"] > ' + TASK_CHECKBOX_SELECTOR + ',',
      'li[data-codex-rtl-fix="rtl"] ' + TASK_CHECKBOX_SELECTOR + ' {',
      '  direction: ltr !important;',
      '  unicode-bidi: isolate !important;',
      '}',
      'ol[data-codex-rtl-fix="rtl"],',
      'ul[data-codex-rtl-fix="rtl"] {',
      '  direction: rtl !important;',
      '  text-align: right !important;',
      '  list-style-position: outside !important;',
      '  padding-inline-start: 1.5rem !important;',
      '  padding-inline-end: 0 !important;',
      '}',
      '[data-codex-rtl-fix="rtl"] ol,',
      '[data-codex-rtl-fix="rtl"] ul {',
      '  direction: rtl !important;',
      '  text-align: right !important;',
      '  list-style-position: outside !important;',
      '}',
      '[data-codex-rtl-fix="rtl"] li {',
      '  direction: rtl !important;',
      '  text-align: right !important;',
      '  unicode-bidi: isolate !important;',
      '}',
      '[' + REQUEST_CARD_DIRECTION_ATTRIBUTE + '="rtl"] {',
      '  direction: rtl !important;',
      '  text-align: start !important;',
      '  unicode-bidi: isolate !important;',
      '}',
      '[' + REQUEST_CARD_DIRECTION_ATTRIBUTE + '="rtl"] ' + REQUEST_CARD_ACTION_ICON_SELECTOR + ' {',
      '  transform: none !important;',
      '}',
      '[data-codex-rtl-table-direction="rtl"] {',
      '  direction: rtl !important;',
      '}',
      '[class*="bg-token-input-validation-error-background"]:has(.text-xs.font-semibold) {',
      '  display: none !important;',
      '}',
      '[data-markdown-image-preview-trigger="true"],',
      '[data-markdown-image-preview-trigger="true"] img,',
      '[role="dialog"][aria-label="Image preview"] [data-testid="image-preview-dismiss-area"],',
      '[role="dialog"][aria-label="Image preview"] img {',
      '  background-color: #fff !important;',
      '}'
    ].join('\n');
    if (!style.isConnected) document.head.appendChild(style);
  }

  function cleanupConversationRoot(root) {
    if (root.getAttribute('dir') === 'rtl' && root.getAttribute('data-codex-rtl-fix') !== 'rtl') {
      root.removeAttribute('dir');
    }
    if (root.getAttribute('data-codex-rtl-fix') === 'rtl') {
      cleanupOwnedDirection(root);
    }
  }

  function hasNestedTextBlock(element) {
    for (const child of element.querySelectorAll(TEXT_BLOCK_SELECTOR)) {
      if (child !== element && !shouldSkipElement(child) && child.innerText && child.innerText.trim()) {
        return true;
      }
    }
    return false;
  }

  function applyBlockDirection(element, direction, options) {
    const forceLtr = Boolean(options && options.forceLtr);

    if (direction === 'rtl') {
      setOwnedDirection(element, 'rtl', 'rtl', 'isolate', false);
      return;
    }

    if (direction === 'ltr' && forceLtr) {
      setOwnedDirection(element, 'ltr', 'ltr', 'isolate', true);
      return;
    }

    cleanupOwnedDirection(element);
  }

  function unwrapMixedLtrTails(root) {
    for (const wrapper of root.querySelectorAll('[' + MIXED_LTR_TAIL_ATTRIBUTE + '="true"]')) {
      const parent = wrapper.parentNode;
      if (!parent) continue;
      while (wrapper.firstChild) parent.insertBefore(wrapper.firstChild, wrapper);
      wrapper.remove();
      if (parent.matches?.('bdi') && !parent.querySelector('[' + MIXED_LTR_TAIL_ATTRIBUTE + '="true"]')) {
        restoreMixedLtrTailContainer(parent);
      }
    }
  }

  function markMixedLtrTailContainer(container) {
    if (!container?.matches?.('bdi')) return;
    if (!container.hasAttribute(MIXED_LTR_TAIL_CONTAINER_ATTRIBUTE)) {
      mixedLtrTailContainerOriginalDir.set(container, container.getAttribute('dir'));
      container.setAttribute(MIXED_LTR_TAIL_CONTAINER_ATTRIBUTE, 'rtl');
    }
    if (container.getAttribute('dir') !== 'rtl') container.setAttribute('dir', 'rtl');
  }

  function restoreMixedLtrTailContainer(container) {
    if (!container?.hasAttribute?.(MIXED_LTR_TAIL_CONTAINER_ATTRIBUTE)) return;
    const originalDir = mixedLtrTailContainerOriginalDir.get(container);
    if (originalDir === null || originalDir === undefined) container.removeAttribute('dir');
    else container.setAttribute('dir', originalDir);
    container.removeAttribute(MIXED_LTR_TAIL_CONTAINER_ATTRIBUTE);
    mixedLtrTailContainerOriginalDir.delete(container);
  }

  function getTrailingTextNode(root) {
    const walker = document.createTreeWalker(root, 4);
    let current = walker.nextNode();
    let last = null;
    while (current) {
      const parent = current.parentElement;
      if (current.textContent?.trim()
          && /[A-Za-z]/u.test(current.textContent)
          && parent
          && !parent.closest(SKIP_SELECTOR)
          && !parent.closest('[' + MIXED_LTR_TAIL_ATTRIBUTE + '="true"]')) {
        last = current;
      }
      current = walker.nextNode();
    }
    return last;
  }

  function ensureMixedLtrTail(element) {
    const normalized = getMeaningfulText(element);
    const needsTailIsolation = RTL_SHARED.hasMixedTerminalLtrTail(normalized);
    const existing = element.querySelector('[' + MIXED_LTR_TAIL_ATTRIBUTE + '="true"]');
    if (!needsTailIsolation) {
      if (existing) unwrapMixedLtrTails(element);
      return;
    }
    if (existing) {
      // A previous payload version wrapped the terminal punctuation inside
      // the LTR span. Unwrap that stale shape so the new layout can split the
      // word from its punctuation without changing the visible text.
      if (/[.!?,;:)\]}]+$/u.test(existing.textContent || '')) {
        unwrapMixedLtrTails(element);
      } else {
        markMixedLtrTailContainer(existing.parentElement?.closest('bdi'));
        return;
      }
    }

    const textNode = getTrailingTextNode(element);
    if (!textNode) return;
    // Codex can leave a trailing bidi formatting mark after punctuation.
    // Keep that mark outside the LTR word wrapper while still recognizing the
    // visible terminal punctuation as the end of the mixed sentence.
    const match = /[A-Za-z][A-Za-z0-9._/?#:@%+~=-]*[.!?,;:)\]}]*(?=[\s\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]*$)/u.exec(textNode.textContent || '');
    if (!match) return;

    const fullTail = match[0];
    const punctuationMatch = /[.!?,;:)\]}]+$/u.exec(fullTail);
    const punctuation = punctuationMatch?.[0] || '';
    const wordText = punctuation ? fullTail.slice(0, -punctuation.length) : fullTail;
    if (!wordText) return;

    const tail = match.index > 0 ? textNode.splitText(match.index) : textNode;
    if (wordText.length < (tail.textContent || '').length) {
      tail.splitText(wordText.length);
    }
    markMixedLtrTailContainer(tail.parentElement?.closest('bdi'));
    const wrapper = element.ownerDocument.createElement('span');
    wrapper.setAttribute(MIXED_LTR_TAIL_ATTRIBUTE, 'true');
    wrapper.setAttribute('dir', 'ltr');
    wrapper.style.unicodeBidi = 'isolate';
    tail.parentNode.insertBefore(wrapper, tail);
    wrapper.appendChild(tail);
  }

  function applyProseDirection(element) {
    ensureMixedLtrTail(element);
    applyBlockDirection(element, classifyProseDirection(element));
  }

  function runRtlSelfCheck() {
    const sample = 'נוסף מרווח תחת Recents בהתאם למרווח של Projects.';
    const mount = document.body || document.documentElement;
    const result = {
      ok: false,
      textPreserved: false,
      listRtl: false,
      itemRtl: false,
      itemBidiIsolate: false,
      proseRtl: false,
      tailLtr: false,
      orderedMarker: false,
      punctuationAfterTail: false,
      checkedAt: new Date().toISOString()
    };
    if (!mount) {
      window.__CODEX_RTL_FIX_CODEX_SELF_CHECK = result;
      return result;
    }

    const probe = document.createElement('div');
    probe.setAttribute('data-codex-rtl-self-check', 'true');
    probe.style.cssText = 'position:fixed;left:-10000px;top:-10000px;width:1200px;visibility:hidden;';
    probe.innerHTML = '<ol class="list-decimal"><li>נוסף מרווח תחת Recents בהתאם למרווח של <bdi>Projects.</bdi></li></ol>';
    mount.appendChild(probe);
    try {
      const list = probe.querySelector('ol');
      const item = probe.querySelector('li');
      const probeBdi = probe.querySelector('bdi');
      if (probeBdi?.firstChild?.textContent === 'Projects.') {
        probeBdi.firstChild.splitText('Projects'.length);
      }
      processLists(probe);
      const prose = item;
      const tail = prose.querySelector('[' + MIXED_LTR_TAIL_ATTRIBUTE + '="true"]');
      const tailText = tail?.firstChild;
      const tailContainer = tail?.parentElement?.closest('bdi');
      const punctuationText = tail?.nextSibling;
      const word = 'Projects';
      const wordStart = tailText ? (tailText.textContent || '').indexOf(word) : -1;
      const wordRange = tailText && wordStart >= 0 ? document.createRange() : null;
      const periodRange = punctuationText?.textContent === '.' ? document.createRange() : null;
      if (wordRange) {
        wordRange.setStart(tailText, wordStart);
        wordRange.setEnd(tailText, wordStart + word.length);
      }
      if (periodRange) {
        periodRange.setStart(punctuationText, 0);
        periodRange.setEnd(punctuationText, punctuationText.textContent.length);
      }
      const wordRect = wordRange?.getBoundingClientRect();
      const periodRect = periodRange?.getBoundingClientRect();
      result.textPreserved = prose.textContent === sample;
      result.listRtl = list?.getAttribute('dir') === 'rtl'
        && getComputedStyle(list).direction === 'rtl';
      result.itemRtl = item?.getAttribute('dir') === 'rtl'
        && getComputedStyle(item).direction === 'rtl';
      result.itemBidiIsolate = getComputedStyle(item).unicodeBidi === 'isolate';
      result.proseRtl = prose.getAttribute('dir') === 'rtl'
        && getComputedStyle(prose).direction === 'rtl';
      result.tailLtr = tail?.getAttribute('dir') === 'ltr'
        && getComputedStyle(tail).unicodeBidi === 'isolate'
        && tail.textContent === word
        && tailContainer?.getAttribute('dir') === 'rtl';
      result.orderedMarker = getComputedStyle(list).listStyleType !== 'none';
      result.punctuationAfterTail = Boolean(wordRect && periodRect
        && periodRect.right <= wordRect.left + 0.5);
      result.ok = result.textPreserved && result.listRtl && result.itemRtl
        && result.itemBidiIsolate && result.proseRtl && result.tailLtr && result.orderedMarker
        && result.punctuationAfterTail;
    } catch (error) {
      result.error = String(error?.message || error);
    } finally {
      probe.remove();
    }
    window.__CODEX_RTL_FIX_CODEX_SELF_CHECK = result;
    return result;
  }

  function applyDirection(element, direction) {
    applyBlockDirection(element, direction);
  }

  function processTextBlock(element) {
    if (shouldSkipElement(element)) return;
    // A nested paragraph can begin with English even when its list item also
    // contains Hebrew, so let it receive the same explicit RTL alignment.
    if (element.closest(BLOCKQUOTE_SELECTOR + ',table')) return;
    if (hasNestedTextBlock(element)) {
      cleanupOwnedDirection(element);
      return;
    }

    applyProseDirection(element);
  }

  function processTitles() {
    for (const title of document.querySelectorAll(TITLE_SELECTOR)) {
      // Keep the project row available for selector compatibility, but never
      // apply text bidi styles to its flex layout wrapper.
      if (title.matches('div[data-app-action-sidebar-project-row]')) continue;

      const text = getMeaningfulText(title);
      if (!text.trim()) continue;

      // Sidebar rows are flex layouts. Keep the row wrapper neutral, but use
      // the title's actual content direction so English-only labels remain
      // LTR while a project suffix after Hebrew resolves to visual left/end.
      if (title.closest(SIDEBAR_ROOT_SELECTOR)) {
        const sidebarDirection = classifyDirection(text);
        const sidebarUnicodeBidi = sidebarDirection === 'rtl' ? 'plaintext' : 'isolate';
        setOwnedDirection(title, sidebarDirection, sidebarDirection, sidebarUnicodeBidi, true);
        continue;
      }

      const direction = classifyDirection(text);
      setOwnedDirection(title, direction, direction, 'isolate', true);
    }
  }

  function processComposers() {
    for (const composer of document.querySelectorAll(COMPOSER_SELECTOR)) {
      const isDirectComposer = composer.matches('div.ProseMirror') || composer.matches('textarea') || composer.hasAttribute('contenteditable');
      if (!isDirectComposer && shouldSkipElement(composer)) continue;
      const composerText = composer.matches('textarea') || composer.matches('input')
        ? composer.value || ''
        : composer.textContent || '';
      const composerDirection = classifyDirection(composerText);
      const direction = composerDirection === 'rtl' || composerDirection === 'ltr'
        ? composerDirection
        : 'auto';
      if (composer.getAttribute('dir') !== direction) {
        composer.setAttribute('dir', direction);
      }
      if (composer.getAttribute('data-codex-rtl-fix') !== 'composer') {
        composer.setAttribute('data-codex-rtl-fix', 'composer');
      }
      const textAlign = direction === 'rtl' ? 'right' : direction === 'ltr' ? 'left' : 'start';
      if (composer.style.textAlign !== textAlign) {
        composer.style.textAlign = textAlign;
      }
      if (composer.style.unicodeBidi !== 'plaintext') {
        composer.style.unicodeBidi = 'plaintext';
      }
    }
  }

  function getRequestCards() {
    return Array.from(document.querySelectorAll(REQUEST_CARD_SELECTOR)).filter((candidate) => {
      if (candidate.matches(REQUEST_CARD_PRIMARY_SELECTOR)) return true;
      if (candidate.parentElement?.closest(REQUEST_CARD_PRIMARY_SELECTOR)) return false;
      return !candidate.parentElement?.closest(REQUEST_CARD_FALLBACK_SELECTOR);
    });
  }

  function cleanupRequestCardDirection(card) {
    if (!card || !card.hasAttribute(REQUEST_CARD_DIRECTION_ATTRIBUTE)) return;
    const originalState = requestCardOriginalState.get(card);
    card.removeAttribute(REQUEST_CARD_DIRECTION_ATTRIBUTE);
    if (originalState && originalState.dir !== null) {
      card.setAttribute('dir', originalState.dir);
    } else {
      card.removeAttribute('dir');
    }
    card.style.textAlign = originalState?.textAlign || '';
    card.style.unicodeBidi = originalState?.unicodeBidi || '';
    requestCardOriginalState.delete(card);
  }

  function applyRequestCardDirection(card, direction) {
    if (direction !== 'rtl') {
      cleanupRequestCardDirection(card);
      return;
    }

    if (!card.hasAttribute(REQUEST_CARD_DIRECTION_ATTRIBUTE)) {
      requestCardOriginalState.set(card, {
        dir: card.getAttribute('dir'),
        textAlign: card.style.textAlign,
        unicodeBidi: card.style.unicodeBidi
      });
    }
    if (card.getAttribute(REQUEST_CARD_DIRECTION_ATTRIBUTE) !== 'rtl') {
      card.setAttribute(REQUEST_CARD_DIRECTION_ATTRIBUTE, 'rtl');
    }
    if (card.getAttribute('dir') !== 'rtl') {
      card.setAttribute('dir', 'rtl');
    }
    if (card.style.textAlign !== 'start') {
      card.style.textAlign = 'start';
    }
    if (card.style.unicodeBidi !== 'isolate') {
      card.style.unicodeBidi = 'isolate';
    }
  }

  function processRequestCardLeafText(root, excludeSelector) {
    for (const textElement of root.querySelectorAll('span')) {
      if (excludeSelector && textElement.closest(excludeSelector)) continue;
      if (textElement.getAttribute('aria-hidden') === 'true') continue;
      if (textElement.closest(COMPOSER_SELECTOR)) continue;
      if (textElement.querySelector('span')) continue;
      if (!getMeaningfulText(textElement).trim()) continue;
      applyBlockDirection(textElement, classifyDirection(textElement), { forceLtr: true });
    }
  }

  function processRequestCards() {
    for (const card of getRequestCards()) {
      const question = card.querySelector(REQUEST_CARD_QUESTION_SELECTOR);
      const questionText = question ? getMeaningfulText(question).trim() : '';
      const cardDirection = questionText ? classifyDirection(questionText) : 'neutral';
      applyRequestCardDirection(card, cardDirection);

      if (questionText) {
        applyBlockDirection(question, cardDirection);
      }

      for (const option of card.querySelectorAll(REQUEST_CARD_OPTION_SELECTOR)) {
        processRequestCardLeafText(option);
      }

      processRequestCardLeafText(card, REQUEST_CARD_OPTION_SELECTOR);
    }
  }

  function processTooltips() {
    for (const tooltip of document.querySelectorAll(TOOLTIP_SELECTOR)) {
      if (!getMeaningfulText(tooltip).trim()) continue;
      applyBlockDirection(tooltip, classifyDirection(tooltip));
    }
  }

  function getListItemOwnText(item) {
    const clone = item.cloneNode(true);
    for (const nested of clone.querySelectorAll(LIST_CONTAINER_SELECTOR)) {
      nested.remove();
    }
    return getMeaningfulText(clone);
  }

  function processInlineTechnicalIslands(root) {
    for (const technical of root.querySelectorAll(INLINE_TECHNICAL_SELECTOR)) {
      if (technical.closest('pre')) continue;
      applyBlockDirection(technical, classifyDirection(technical), { forceLtr: true });
    }
  }

  function processLists(root) {
    for (const list of root.querySelectorAll(LIST_CONTAINER_SELECTOR)) {
      if (list.closest('pre, code, kbd, samp, [contenteditable="false"]')) continue;
      const listText = Array.from(list.querySelectorAll(':scope > ' + LIST_ITEM_SELECTOR))
        .map((item) => getListItemOwnText(item))
        .join(' ');
      const listDirection = classifyProseDirection(listText || list);
      applyProseDirection(list);

      for (const item of list.querySelectorAll(':scope > ' + LIST_ITEM_SELECTOR)) {
        if (item.closest('pre, code, kbd, samp, [contenteditable="false"]')) continue;
        const itemDirection = classifyProseDirection(getListItemOwnText(item));
        const direction = itemDirection === 'neutral' ? listDirection : itemDirection;
        ensureMixedLtrTail(item);
        applyBlockDirection(item, direction, { forceLtr: listDirection === 'rtl' });
        processInlineTechnicalIslands(item);
      }
    }
  }

  function processBlockquotes(root) {
    for (const blockquote of root.querySelectorAll(BLOCKQUOTE_SELECTOR)) {
      if (shouldSkipElement(blockquote)) continue;
      applyProseDirection(blockquote);
      processInlineTechnicalIslands(blockquote);
    }
  }

  function getTableDirection(table) {
    const headerCells = Array.from(table.querySelectorAll('thead th')).length
      ? Array.from(table.querySelectorAll('thead th'))
      : Array.from(table.querySelector('tr')?.querySelectorAll(TABLE_CELL_SELECTOR) || []);
    const headerDirections = headerCells.map((cell) => getCellDirection(cell.textContent || ''));
    const bodyRows = Array.from(table.querySelectorAll('tbody tr')).length
      ? Array.from(table.querySelectorAll('tbody tr'))
      : Array.from(table.querySelectorAll('tr')).slice(1);
    const firstColumnDirections = bodyRows.map((row) => getCellDirection(row.querySelector(TABLE_CELL_SELECTOR)?.textContent || ''));
    return tableDirectionFromCells(headerDirections, firstColumnDirections);
  }

  function applyTableAlignment(element, tableDirection, elementDirection) {
    if (tableDirection === 'rtl') {
      if (element.getAttribute(TABLE_ALIGNMENT_ATTRIBUTE) !== 'right') {
        element.setAttribute(TABLE_ALIGNMENT_ATTRIBUTE, 'right');
      }
      if (element.style.textAlign !== 'right') {
        element.style.textAlign = 'right';
      }
      return;
    }

    if (element.getAttribute(TABLE_ALIGNMENT_ATTRIBUTE) !== 'right') return;
    element.removeAttribute(TABLE_ALIGNMENT_ATTRIBUTE);
    if (elementDirection === 'rtl') {
      element.style.textAlign = 'start';
    } else {
      element.style.textAlign = '';
    }
  }

  function processTables(root) {
    for (const table of root.querySelectorAll(TABLE_SELECTOR)) {
      if (shouldSkipElement(table.parentElement || table)) continue;
      const tableDirection = getTableDirection(table);
      if (tableDirection === 'rtl') {
        applyBlockDirection(table, 'rtl');
        table.setAttribute(TABLE_DIRECTION_ATTRIBUTE, 'rtl');
      } else {
        if (table.hasAttribute(TABLE_DIRECTION_ATTRIBUTE)) table.removeAttribute(TABLE_DIRECTION_ATTRIBUTE);
        applyBlockDirection(table, 'ltr');
      }
      applyTableAlignment(table, tableDirection, tableDirection);

      for (const cell of table.querySelectorAll(TABLE_CELL_SELECTOR)) {
        const currentCellDirection = getCellDirection(cell.textContent || '');
        const direction = currentCellDirection == null ? tableDirection : currentCellDirection;
        applyBlockDirection(cell, direction, { forceLtr: tableDirection === 'rtl' });
        applyTableAlignment(cell, tableDirection, direction);
        processInlineTechnicalIslands(cell);
      }
    }
  }

  function processUserMessageBubbles() {
    for (const bubble of document.querySelectorAll(USER_BUBBLE_SELECTOR)) {
      const bubbleDirection = classifyProseDirection(bubble);
      applyProseDirection(bubble);

      processInlineTechnicalIslands(bubble);
      processLists(bubble);
      processBlockquotes(bubble);
      processTables(bubble);

      for (const block of bubble.querySelectorAll(TEXT_BLOCK_SELECTOR)) {
        processTextBlock(block);
      }
    }
  }

  function processConversationRoots() {
    for (const root of document.querySelectorAll(CONVERSATION_SELECTOR)) {
      cleanupConversationRoot(root);
      processInlineTechnicalIslands(root);
      processLists(root);
      processBlockquotes(root);
      processTables(root);
      for (const block of root.querySelectorAll(TEXT_BLOCK_SELECTOR)) {
        if (block.closest(USER_BUBBLE_SELECTOR)) continue;
        processTextBlock(block);
      }
    }
  }

  let pending = false;
  let pendingSince = 0;
  let scheduleGeneration = 0;
  let observing = false;
  let applying = false;
  let applyingSince = 0;
  let reconciliationTimer = 0;

  function hasUnownedRtlConversationContent() {
    for (const bubble of document.querySelectorAll(USER_BUBBLE_SELECTOR)) {
      if (classifyProseDirection(bubble) === 'rtl'
          && bubble.getAttribute('data-codex-rtl-fix') !== 'rtl') {
        return true;
      }

      for (const list of bubble.querySelectorAll(LIST_CONTAINER_SELECTOR)) {
        if (list.closest('pre, code, kbd, samp, [contenteditable="false"]')) continue;
        if (classifyProseDirection(list) === 'rtl'
            && list.getAttribute('data-codex-rtl-fix') !== 'rtl') {
          return true;
        }
        for (const item of list.querySelectorAll(':scope > ' + LIST_ITEM_SELECTOR)) {
          if (classifyProseDirection(item) === 'rtl'
              && item.getAttribute('data-codex-rtl-fix') !== 'rtl') {
            return true;
          }
        }
      }
    }
    return false;
  }

  const reconcileUnownedConversationContent = () => {
    if (applying || pending || !document.body) return;
    if (hasUnownedRtlConversationContent()) schedule();
  };

  const startReconciliationFallback = () => {
    if (reconciliationTimer) return;
    reconciliationTimer = window.setInterval(reconcileUnownedConversationContent, 1000);
  };

  const stopReconciliationFallback = () => {
    if (!reconciliationTimer) return;
    window.clearInterval(reconciliationTimer);
    reconciliationTimer = 0;
  };

  const schedule = () => {
    const now = Date.now();
    // A document transition can interrupt the synchronous pass after the
    // observer was disconnected. Do not let a stale applying flag suppress
    // all subsequent conversation mutations.
    if (applying && now - applyingSince >= 1000) {
      applying = false;
      applyingSince = 0;
    }
    if (applying) return;
    // A navigation can tear down the page while the debounce timer is still
    // pending. Recover instead of letting that stale flag suppress every
    // later conversation mutation.
    if (pending && now - pendingSince < 1000) return;
    pending = true;
    pendingSince = now;
    const generation = ++scheduleGeneration;
    window.setTimeout(() => {
      if (generation !== scheduleGeneration) return;
      pending = false;
      pendingSince = 0;
      apply();
    }, 50);
  };

  function mutationIsInsideComposer(record) {
    const target = record.target instanceof Element
      ? record.target
      : record.target?.parentElement;
    if (!target) return false;
    return Boolean(target.closest(COMPOSER_SELECTOR));
  }

  const RTL_SURFACE_SELECTOR = [
    CONVERSATION_SELECTOR, USER_BUBBLE_SELECTOR, TITLE_SELECTOR,
    COMPOSER_SELECTOR, REQUEST_CARD_SELECTOR, TOOLTIP_SELECTOR
  ].join(',');
  function mutationTouchesRtlSurface(record) {
    const target = record.target instanceof Element ? record.target : record.target?.parentElement;
    if (target?.matches(RTL_SURFACE_SELECTOR) || target?.closest(RTL_SURFACE_SELECTOR)) return true;
    return Array.from(record.addedNodes || []).some((node) => (
      node instanceof Element && (node.matches(RTL_SURFACE_SELECTOR) || Boolean(node.querySelector(RTL_SURFACE_SELECTOR)))
    ));
  }

  const observer = new MutationObserver((records) => {
    // Badges, utility bars and unrelated app panels do not alter prose. In a
    // long conversation a full pass clones many message/list subtrees.
    if (!records.some(mutationTouchesRtlSurface)) return;
    if (records.length > 0 && records.every(mutationIsInsideComposer)) {
      // The composer already uses dir=auto. Do not rescan and clone the full
      // conversation for every ProseMirror keystroke.
      processComposers();
      return;
    }
    schedule();
  });
  const observe = () => {
    if (observing || !document) return;
    // Codex can replace the document element while navigating between cached
    // conversations. Observe the document node so the RTL pass survives that
    // replacement and also catches the late native `dir="auto"` assignment
    // on markdown lists.
    observer.observe(document, {
      childList: true,
      characterData: true,
      subtree: true,
      attributes: true,
      attributeFilter: ['dir']
    });
    observing = true;
  };
  const disconnect = () => {
    if (!observing) return;
    observer.disconnect();
    observing = false;
  };

  function cleanupOwnedEngine() {
    unwrapMixedLtrTails(document);
    document.querySelectorAll('[data-codex-rtl-fix]').forEach((element) => cleanupOwnedDirection(element));
    document.querySelectorAll('[' + TABLE_DIRECTION_ATTRIBUTE + ']').forEach((table) => {
      table.removeAttribute(TABLE_DIRECTION_ATTRIBUTE);
      table.removeAttribute(TABLE_ALIGNMENT_ATTRIBUTE);
    });
    document.querySelectorAll('[' + REQUEST_CARD_DIRECTION_ATTRIBUTE + ']').forEach((card) => cleanupRequestCardDirection(card));
    document.head?.querySelector('style[' + INLINE_STYLE_ID + ']')?.remove();
  }

  function apply() {
    const wasObserving = observing;
    if (wasObserving) disconnect();
    applying = true;
    applyingSince = Date.now();
    try {
      ensureInlineIslandsStyle();
      processTitles();
      processComposers();
      processRequestCards();
      processTooltips();
      processUserMessageBubbles();
      processConversationRoots();
    } finally {
      applying = false;
      applyingSince = 0;
      if (wasObserving) observe();
    }
  }

  function start() {
    disconnect();
    installAppNavigationPillarAutoHide();
    apply();
    const selfCheck = runRtlSelfCheck();
    if (!selfCheck.ok) console.warn('[Codex Plus] RTL self-check failed', selfCheck);
    observe();
    startReconciliationFallback();
    reconcileUnownedConversationContent();
  }

  function stop() {
    disconnect();
    try { window[APP_NAV_PILLAR_KEY]?.stop?.(); } catch (error) { }
    stopReconciliationFallback();
    scheduleGeneration += 1;
    pending = false;
    pendingSince = 0;
    applying = false;
    applyingSince = 0;
    cleanupOwnedEngine();
  }

  window.__CODEX_RTL_FIX_CODEX = {
    version: RTL_PAYLOAD_VERSION,
    apply,
    start,
    stop,
    observer,
    classifyDirection,
    selfCheck: runRtlSelfCheck
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', start, { once: true });
  } else {
    start();
  }
})();
'@
    $payload.Replace('__CODEX_PLUS_RTL_PAYLOAD_VERSION__', (Get-CodexPlusRtlPayloadVersion))
}

function Get-CodexPlusPayloadBundle {
    @(
        Get-CodexPlusSharedPayload
        Get-CodexNewChatButtonPayload
        Get-CodexPlusPayload
        Get-CodexPlusPayloadPlan
        Get-CodexContextBadgePayload
        Get-CodexSplitModelEffortSelectorPayload
        Get-CodexProjectSelectorGuardPayload
        Get-CodexSidebarPagingPayload
        Get-CodexNewWindowButtonPayload
    ) -join "`n"
}
