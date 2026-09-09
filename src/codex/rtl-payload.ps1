function Get-CodexRtlPayload {
    @'
(function () {
  const usageStatusStyle = document.createElement('style');
  usageStatusStyle.id = 'codex-plus-hide-usage-status-css';
  usageStatusStyle.textContent = 'section[role="status"]:has(button[aria-label="Usage details"]){display:none!important}';
  (document.head || document.documentElement).appendChild(usageStatusStyle);

  if (window.__CODEX_RTL_FIX_CODEX && window.__CODEX_RTL_FIX_CODEX.observer) {
    return;
  }

  const RTL_SETTINGS_KEY = 'codex-plus-rtl-settings-v1';
  const RTL_SETTINGS_DEFAULTS = {
    enabled: true,
    forceRtl: false,
    fixAtSign: true,
    rtlFont: '',
    englishFont: '',
    codeFont: '',
    lineHeight: '1.6'
  };
  function readRtlSettings() {
    try {
      const saved = JSON.parse(window.localStorage.getItem(RTL_SETTINGS_KEY) || '{}');
      return { ...RTL_SETTINGS_DEFAULTS, ...(saved && typeof saved === 'object' ? saved : {}) };
    } catch (_) {
      return { ...RTL_SETTINGS_DEFAULTS };
    }
  }
  function saveRtlSettings() {
    try { window.localStorage.setItem(RTL_SETTINGS_KEY, JSON.stringify(rtlSettings)); } catch (_) {}
  }
  const rtlSettings = readRtlSettings();
  let rtlEnabled = rtlSettings.enabled !== false;
  let forceRtl = rtlSettings.forceRtl === true;
  let fixAtSign = rtlSettings.fixAtSign !== false;
  let rtlFont = String(rtlSettings.rtlFont || '');
  let englishFont = String(rtlSettings.englishFont || '');
  let codeFont = String(rtlSettings.codeFont || '');
  let lineHeight = String(rtlSettings.lineHeight || '1.6');

  const CONVERSATION_SELECTOR = '[data-thread-find-target="conversation"]';
  const USER_BUBBLE_SELECTOR = '[data-user-message-bubble="true"]';
  const TITLE_SELECTOR = [
    '[data-thread-title="true"]',
    'span[data-thread-title="true"]',
    'div[data-app-action-sidebar-project-row]',
    '[data-app-action-sidebar-project-label]',
    '[data-testid="app-shell-header-context-menu-surface"] .min-w-0.truncate[data-state]'
  ].join(',');
  const COMPOSER_SELECTOR = '[contenteditable], [contenteditable="true"], [contenteditable=true], div.ProseMirror, textarea';
  const LIST_CONTAINER_SELECTOR = 'ol, ul';
  const LIST_ITEM_SELECTOR = 'li';
  const BLOCKQUOTE_SELECTOR = 'blockquote';
  const TABLE_SELECTOR = 'table';
  const TABLE_CELL_SELECTOR = 'th, td';
  const TABLE_ALIGNMENT_ATTRIBUTE = 'data-codex-rtl-table-align';
  const TABLE_DIRECTION_ATTRIBUTE = 'data-codex-rtl-table-direction';
  const MATH_ISLAND_ATTRIBUTE = 'data-codex-rtl-math-island';
  const RTL_WIDGET_CLASS = 'codex-plus-rtl-widget';
  const RTL_SETTINGS_STYLE_ID = 'codex-plus-rtl-settings-style';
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
    '[data-language]',
    '[class*="code"]',
    '[class*="Code"]',
    '.' + RTL_WIDGET_CLASS
  ].join(',');

  const LEFT_EDGE_SIDEBAR_GUARD_KEY = '__CODEX_PLUS_LEFT_EDGE_SIDEBAR_GUARD';
  const LEFT_EDGE_SIDEBAR_GUARD_WIDTH = 40;

  function installLeftEdgeSidebarGuard() {
    if (window[LEFT_EDGE_SIDEBAR_GUARD_KEY]) return;
    const blockEdgeActivation = (event) => {
      if (event.isTrusted && event.clientX <= LEFT_EDGE_SIDEBAR_GUARD_WIDTH
          && !document.querySelector('[data-app-shell-sidebar-trigger][aria-label="Hide sidebar"]')) {
        event.stopImmediatePropagation();
      }
    };
    for (const eventName of ['pointerenter', 'mouseenter', 'pointerover', 'mouseover', 'pointermove', 'mousemove']) {
      window.addEventListener(eventName, blockEdgeActivation, true);
    }
    window[LEFT_EDGE_SIDEBAR_GUARD_KEY] = true;
  }

  const INLINE_STYLE_ID = 'data-codex-rtl-fix-style';
  const RTL_SHARED = window.__CODEX_RTL_SHARED_HELPERS;
  const RTL_RE = RTL_SHARED.RTL_RE;
  const LTR_RE = RTL_SHARED.LTR_RE;
  const STRONG_RE = RTL_SHARED.STRONG_RE;
  const normalizeText = RTL_SHARED.normalizeText;
  const segmentText = RTL_SHARED.segmentText;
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
    if (element.style.textAlign !== 'start') {
      element.style.textAlign = 'start';
    }
    if (element.style.unicodeBidi !== unicodeBidi) {
      element.style.unicodeBidi = unicodeBidi;
    }
  }

  function ensureInlineIslandsStyle() {
    if (document.head && document.head.querySelector('style[' + INLINE_STYLE_ID + ']')) return;
    if (!document.head) return;

    const style = document.createElement('style');
    style.setAttribute(INLINE_STYLE_ID, 'true');
    style.textContent = [
      '[data-thread-find-target="conversation"] code,',
      '[data-thread-find-target="conversation"] kbd,',
      '[data-thread-find-target="conversation"] samp,',
      '[data-user-message-bubble="true"] code,',
      '[data-user-message-bubble="true"] kbd,',
      '[data-user-message-bubble="true"] samp {',
      '  direction: ltr !important;',
      '  unicode-bidi: isolate !important;',
      '}',
      '[data-codex-rtl-fix="rtl"],',
      '[data-codex-rtl-fix="ltr"] {',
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
      '[' + REQUEST_CARD_DIRECTION_ATTRIBUTE + '="rtl"] {',
      '  direction: rtl !important;',
      '  text-align: start !important;',
      '}',
      '[' + REQUEST_CARD_DIRECTION_ATTRIBUTE + '="rtl"] ' + REQUEST_CARD_ACTION_ICON_SELECTOR + ' {',
      '  transform: none !important;',
      '}',
      '[data-codex-rtl-math-island="true"] {',
      '  direction: ltr !important;',
      '  unicode-bidi: isolate !important;',
      '  text-align: left !important;',
      '}',
      '[data-codex-rtl-table-direction="rtl"] {',
      '  direction: rtl !important;',
      '}',
      '[class*="bg-token-input-validation-error-background"]:has(.text-xs.font-semibold) {',
      '  display: none !important;',
      '}'
    ].join('\n');
    document.head.appendChild(style);
  }

  function safeFontName(value) {
    return String(value || '').replace(/["'\\]/g, '').trim();
  }

  function safeLineHeight(value) {
    const parsed = Number.parseFloat(String(value || '1.6'));
    if (!Number.isFinite(parsed)) return '1.6';
    return String(Math.min(3, Math.max(1, parsed)));
  }

  function updateRtlSettingsStyle() {
    if (!document.head) return;
    let style = document.getElementById(RTL_SETTINGS_STYLE_ID);
    if (!style) {
      style = document.createElement('style');
      style.id = RTL_SETTINGS_STYLE_ID;
      document.head.appendChild(style);
    }
    if (!rtlEnabled) {
      style.textContent = '';
      return;
    }

    const rtlFontName = safeFontName(rtlFont);
    const englishFontName = safeFontName(englishFont);
    const codeFontName = safeFontName(codeFont);
    const rtlFontStack = (rtlFontName ? "'" + rtlFontName + "'," : '') + "'Vazirmatn', system-ui, sans-serif";
    const englishFontStack = (englishFontName ? "'" + englishFontName + "'," : '') + 'system-ui, sans-serif';
    const codeFontStack = (codeFontName ? "'" + codeFontName + "'," : '') + 'ui-monospace, SFMono-Regular, Consolas, monospace';
    const conversation = '[data-thread-find-target="conversation"]';
    const composer = '[contenteditable="true"], [data-lexical-text="true"], div.ProseMirror, textarea';
    const forceSelector = forceRtl
      ? conversation + ' p,' + conversation + ' li,' + conversation + ' h1,' + conversation + ' h2,' + conversation + ' h3,' + conversation + ' h4,' + conversation + ' h5,' + conversation + ' h6,' + composer
      : '';
    const embeddedFont = '__CODEX_PLUS_VAZIR_FONT__';
    const embeddedFontRule = embeddedFont && embeddedFont !== '__CODEX_PLUS_VAZIR_FONT__'
      ? "@font-face{font-family:'Vazirmatn';src:url('data:font/woff2;base64," + embeddedFont + "') format('woff2');font-weight:100 900;}"
      : '';
    style.textContent = [
      embeddedFontRule,
      conversation + ',' + conversation + ' *,' + composer + '{font-family:' + rtlFontStack + ',' + englishFontStack + ',"Apple Color Emoji","Segoe UI Emoji" !important;}',
      conversation + ' pre,' + conversation + ' code,' + conversation + ' pre *,' + conversation + ' code *,' + conversation + ' [data-line] span{' + 'font-family:' + codeFontStack + ' !important;}',
      conversation + ' p,' + conversation + ' li,' + conversation + ' h1,' + conversation + ' h2,' + conversation + ' h3,' + conversation + ' h4,' + conversation + ' h5,' + conversation + ' h6,' + composer + '{line-height:' + safeLineHeight(lineHeight) + ' !important;}',
      forceSelector ? forceSelector + '{direction:rtl !important;text-align:right !important;unicode-bidi:isolate !important;}' : ''
    ].join('\n');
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
      setOwnedDirection(element, 'rtl', 'rtl', 'plaintext', false);
      return;
    }

    if (direction === 'ltr' && forceLtr) {
      setOwnedDirection(element, 'ltr', 'ltr', 'isolate', true);
      return;
    }

    cleanupOwnedDirection(element);
  }

  function applyDirection(element, direction) {
    applyBlockDirection(element, direction);
  }

  function processTextBlock(element) {
    if (shouldSkipElement(element)) return;
    if (element.closest(LIST_CONTAINER_SELECTOR + ',' + BLOCKQUOTE_SELECTOR + ',table')) return;
    if (hasNestedTextBlock(element)) {
      cleanupOwnedDirection(element);
      return;
    }

    applyBlockDirection(element, classifyDirection(element));
  }

  function processTitles() {
    for (const title of document.querySelectorAll(TITLE_SELECTOR)) {
      const text = getMeaningfulText(title);
      if (!text.trim()) continue;
      const direction = classifyDirection(text);
      setOwnedDirection(title, direction, direction, 'isolate', true);
    }
  }

  function processComposers() {
    for (const composer of document.querySelectorAll(COMPOSER_SELECTOR)) {
      const isDirectComposer = composer.matches('div.ProseMirror') || composer.matches('textarea') || composer.hasAttribute('contenteditable');
      if (!isDirectComposer && shouldSkipElement(composer)) continue;
      if (composer.getAttribute('dir') !== 'auto') {
        composer.setAttribute('dir', 'auto');
      }
      if (composer.getAttribute('data-codex-rtl-fix') !== 'composer') {
        composer.setAttribute('data-codex-rtl-fix', 'composer');
      }
      if (composer.style.textAlign !== 'start') {
        composer.style.textAlign = 'start';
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
    if (card.style.unicodeBidi !== 'plaintext') {
      card.style.unicodeBidi = 'plaintext';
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
      if (technical.getAttribute('dir') !== 'ltr') {
        technical.setAttribute('dir', 'ltr');
      }
      if (technical.getAttribute('data-codex-rtl-fix') !== 'ltr') {
        technical.setAttribute('data-codex-rtl-fix', 'ltr');
      }
      if (technical.style.unicodeBidi !== 'isolate') {
        technical.style.unicodeBidi = 'isolate';
      }
    }
  }

  function processLists(root) {
    for (const list of root.querySelectorAll(LIST_CONTAINER_SELECTOR)) {
      if (list.closest('pre, code, kbd, samp, [contenteditable="false"]')) continue;
      const listText = Array.from(list.querySelectorAll(':scope > ' + LIST_ITEM_SELECTOR))
        .map((item) => getListItemOwnText(item))
        .join(' ');
      const listDirection = classifyDirection(listText || list);
      applyBlockDirection(list, listDirection);

      for (const item of list.querySelectorAll(':scope > ' + LIST_ITEM_SELECTOR)) {
        if (item.closest('pre, code, kbd, samp, [contenteditable="false"]')) continue;
        const itemDirection = classifyDirection(getListItemOwnText(item));
        const direction = itemDirection === 'neutral' ? listDirection : itemDirection;
        applyBlockDirection(item, direction, { forceLtr: listDirection === 'rtl' });
        processInlineTechnicalIslands(item);
      }
    }
  }

  function processBlockquotes(root) {
    for (const blockquote of root.querySelectorAll(BLOCKQUOTE_SELECTOR)) {
      if (shouldSkipElement(blockquote)) continue;
      applyBlockDirection(blockquote, classifyDirection(blockquote));
      processInlineTechnicalIslands(blockquote);
    }
  }

  function processMathIslands(root) {
    if (!root || typeof document.createTreeWalker !== 'function') return;
    const nodeFilter = window.NodeFilter || (typeof NodeFilter !== 'undefined' ? NodeFilter : null);
    if (!nodeFilter) return;
    const walker = document.createTreeWalker(root, nodeFilter.SHOW_TEXT, {
      acceptNode(node) {
        const value = node.nodeValue || '';
        if (!value || (!value.includes('$') && !value.includes('\\') && !/[0-9]/.test(value))) {
          return nodeFilter.FILTER_REJECT;
        }
        const parent = node.parentElement;
        if (!parent || parent.closest('pre, code, kbd, samp, table, ' + COMPOSER_SELECTOR + ', [' + MATH_ISLAND_ATTRIBUTE + '="true"]')) {
          return nodeFilter.FILTER_REJECT;
        }
        return nodeFilter.FILTER_ACCEPT;
      }
    });
    const textNodes = [];
    let node;
    while ((node = walker.nextNode())) textNodes.push(node);
    for (const textNode of textNodes) {
      const segments = segmentText(textNode.nodeValue || '');
      if (!segments.some((segment) => segment.type === 'math')) continue;
      const fragment = document.createDocumentFragment();
      for (const segment of segments) {
        if (segment.type !== 'math') {
          fragment.appendChild(document.createTextNode(segment.value));
          continue;
        }
        const island = document.createElement('span');
        island.setAttribute(MATH_ISLAND_ATTRIBUTE, 'true');
        island.textContent = segment.value;
        fragment.appendChild(island);
      }
      if (textNode.parentNode) textNode.parentNode.replaceChild(fragment, textNode);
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
      const bubbleDirection = classifyDirection(bubble);
      applyBlockDirection(bubble, bubbleDirection);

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
      processMathIslands(root);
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

  function mutationIsInsideComposer(record) {
    const target = record.target instanceof Element
      ? record.target
      : record.target?.parentElement;
    if (!target) return false;
    return Boolean(target.closest(COMPOSER_SELECTOR));
  }

  const observer = new MutationObserver((records) => {
    if (records.length > 0 && records.every(mutationIsInsideComposer)) {
      // The composer already uses dir=auto. Do not rescan and clone the full
      // conversation for every ProseMirror keystroke.
      processComposers();
      return;
    }
    schedule();
  });
  const observe = () => {
    if (observing || !document.documentElement) return;
    observer.observe(document.documentElement, {
      attributes: true,
      attributeFilter: ['dir', 'contenteditable', 'data-thread-title'],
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

  function cleanupOwnedEngine() {
    document.querySelectorAll('[data-codex-rtl-fix]').forEach((element) => cleanupOwnedDirection(element));
    document.querySelectorAll('[' + MATH_ISLAND_ATTRIBUTE + '="true"]').forEach((island) => {
      if (island.parentNode) island.parentNode.replaceChild(document.createTextNode(island.textContent || ''), island);
    });
    document.querySelectorAll('[' + TABLE_DIRECTION_ATTRIBUTE + ']').forEach((table) => {
      table.removeAttribute(TABLE_DIRECTION_ATTRIBUTE);
      table.removeAttribute(TABLE_ALIGNMENT_ATTRIBUTE);
    });
    document.querySelectorAll('[' + REQUEST_CARD_DIRECTION_ATTRIBUTE + ']').forEach((card) => cleanupRequestCardDirection(card));
    document.head?.querySelector('style[' + INLINE_STYLE_ID + ']')?.remove();
  }

  function installKeyboardFix() {
    if (window.__CODEX_PLUS_RTL_KEYBOARD_FIX) return;
    const listener = (event) => {
      if (!rtlEnabled || !fixAtSign || event.code !== 'Digit2' || !event.shiftKey) return;
      if (event.key !== '٬' && event.key !== '،') return;
      event.preventDefault();
      try { document.execCommand('insertText', false, '@'); } catch (_) {}
    };
    document.addEventListener('keydown', listener, { capture: true });
    window.__CODEX_PLUS_RTL_KEYBOARD_FIX = listener;
  }

  function createRtlWidget() {
    if (!document.body || document.querySelector('.' + RTL_WIDGET_CLASS)) return;
    const style = document.createElement('style');
    style.id = 'codex-plus-rtl-widget-style';
    style.textContent = [
      '.' + RTL_WIDGET_CLASS + '{position:fixed;right:16px;bottom:16px;z-index:2147483000;direction:ltr;font-family:system-ui,sans-serif;color:var(--color-token-foreground,#fff)}',
      '.' + RTL_WIDGET_CLASS + ' .codex-plus-rtl-trigger{width:40px;height:40px;border:0;border-radius:999px;background:var(--color-token-text-tertiary,#666);color:#fff;cursor:pointer;box-shadow:0 4px 16px #0004}',
      '.' + RTL_WIDGET_CLASS + ' .codex-plus-rtl-panel{position:absolute;right:0;bottom:48px;width:286px;padding:14px;border:1px solid var(--color-token-border-default,#555);border-radius:18px;background:var(--color-token-dropdown-background,#202123);box-shadow:0 10px 32px #0006;display:none;gap:10px}',
      '.' + RTL_WIDGET_CLASS + '[data-open="true"] .codex-plus-rtl-panel{display:grid}',
      '.' + RTL_WIDGET_CLASS + ' .codex-plus-rtl-row{display:flex;align-items:center;justify-content:space-between;gap:10px;font-size:12px}',
      '.' + RTL_WIDGET_CLASS + ' .codex-plus-rtl-row input[type="text"]{width:132px;box-sizing:border-box;border:1px solid var(--color-token-border-default,#555);border-radius:7px;padding:5px 7px;background:var(--color-token-input-background,#111);color:inherit}',
      '.' + RTL_WIDGET_CLASS + ' .codex-plus-rtl-row input[type="range"]{width:116px}',
      '.' + RTL_WIDGET_CLASS + ' button[data-setting]{min-width:42px;border:0;border-radius:999px;padding:4px 8px;color:#fff;background:#555;cursor:pointer}',
      '.' + RTL_WIDGET_CLASS + ' button[data-setting="on"]{background:var(--color-token-charts-blue,#339cff)}',
      '.' + RTL_WIDGET_CLASS + ' .codex-plus-rtl-title{font-weight:700;font-size:14px;padding-bottom:8px;border-bottom:1px solid var(--color-token-border-default,#555)}',
      '.' + RTL_WIDGET_CLASS + ' .codex-plus-rtl-hint{font-size:11px;opacity:.65;line-height:1.35}'
    ].join('\n');
    document.head?.appendChild(style);

    const wrapper = document.createElement('div');
    wrapper.className = RTL_WIDGET_CLASS;
    wrapper.innerHTML = `
      <button class="codex-plus-rtl-trigger" type="button" aria-label="RTL settings">文</button>
      <div class="codex-plus-rtl-panel" role="dialog" aria-label="RTL settings">
        <div class="codex-plus-rtl-title">Codex Plus RTL</div>
        <div class="codex-plus-rtl-row"><span>RTL engine</span><button type="button" data-setting="enabled"></button></div>
        <div class="codex-plus-rtl-row"><span>Force RTL</span><button type="button" data-setting="force"></button></div>
        <div class="codex-plus-rtl-row"><span>RTL font</span><input type="text" data-setting="rtlFont" spellcheck="false" placeholder="Vazirmatn"></div>
        <div class="codex-plus-rtl-row"><span>English font</span><input type="text" data-setting="englishFont" spellcheck="false" placeholder="System"></div>
        <div class="codex-plus-rtl-row"><span>Code font</span><input type="text" data-setting="codeFont" spellcheck="false" placeholder="System mono"></div>
        <div class="codex-plus-rtl-row"><span>Line height</span><input type="range" data-setting="lineHeight" min="1" max="2.5" step=".1"></div>
        <div class="codex-plus-rtl-row"><span>Persian Shift+2 @</span><button type="button" data-setting="atSign"></button></div>
        <div class="codex-plus-rtl-hint">Settings are stored locally for this Codex Plus profile.</div>
      </div>`;
    document.body.appendChild(wrapper);

    const trigger = wrapper.querySelector('.codex-plus-rtl-trigger');
    trigger.addEventListener('click', () => wrapper.setAttribute('data-open', wrapper.getAttribute('data-open') !== 'true' ? 'true' : 'false'));
    const setToggle = (name, enabled) => {
      const button = wrapper.querySelector('[data-setting="' + name + '"]');
      if (!button) return;
      button.setAttribute('data-setting', name);
      button.setAttribute('data-setting-value', enabled ? 'true' : 'false');
      button.textContent = enabled ? 'On' : 'Off';
      button.classList.toggle('codex-plus-rtl-on', enabled);
      button.style.background = enabled ? 'var(--color-token-charts-blue,#339cff)' : '#555';
    };
    const syncWidget = () => {
      setToggle('enabled', rtlEnabled);
      setToggle('force', forceRtl);
      setToggle('atSign', fixAtSign);
      wrapper.querySelector('[data-setting="rtlFont"]').value = rtlFont;
      wrapper.querySelector('[data-setting="englishFont"]').value = englishFont;
      wrapper.querySelector('[data-setting="codeFont"]').value = codeFont;
      wrapper.querySelector('[data-setting="lineHeight"]').value = safeLineHeight(lineHeight);
    };
    wrapper.querySelector('[data-setting="enabled"]').addEventListener('click', () => {
      rtlEnabled = !rtlEnabled;
      rtlSettings.enabled = rtlEnabled;
      saveRtlSettings();
      if (rtlEnabled) start(); else stop();
      syncWidget();
    });
    wrapper.querySelector('[data-setting="force"]').addEventListener('click', () => {
      forceRtl = !forceRtl;
      rtlSettings.forceRtl = forceRtl;
      saveRtlSettings();
      updateRtlSettingsStyle();
      if (rtlEnabled) apply();
      syncWidget();
    });
    wrapper.querySelector('[data-setting="atSign"]').addEventListener('click', () => {
      fixAtSign = !fixAtSign;
      rtlSettings.fixAtSign = fixAtSign;
      saveRtlSettings();
      syncWidget();
    });
    for (const [name, variable] of [['rtlFont', 'rtlFont'], ['englishFont', 'englishFont'], ['codeFont', 'codeFont'], ['lineHeight', 'lineHeight']]) {
      wrapper.querySelector('[data-setting="' + name + '"]').addEventListener('input', (event) => {
        if (name === 'lineHeight') lineHeight = safeLineHeight(event.target.value);
        else if (variable === 'rtlFont') rtlFont = event.target.value;
        else if (variable === 'englishFont') englishFont = event.target.value;
        else codeFont = event.target.value;
        rtlSettings[variable] = name === 'lineHeight' ? lineHeight : event.target.value;
        saveRtlSettings();
        updateRtlSettingsStyle();
      });
    }
    syncWidget();
  }

  function apply() {
    if (!rtlEnabled) return;
    const wasObserving = observing;
    if (wasObserving) disconnect();
    applying = true;
    try {
      ensureInlineIslandsStyle();
      updateRtlSettingsStyle();
      processTitles();
      processComposers();
      processRequestCards();
      processTooltips();
      processUserMessageBubbles();
      processConversationRoots();
    } finally {
      applying = false;
      if (wasObserving) observe();
    }
  }

  function start() {
    disconnect();
    installLeftEdgeSidebarGuard();
    installKeyboardFix();
    createRtlWidget();
    updateRtlSettingsStyle();
    apply();
    observe();
  }

  function stop() {
    disconnect();
    cleanupOwnedEngine();
    updateRtlSettingsStyle();
  }

  window.__CODEX_RTL_FIX_CODEX = {
    apply,
    start,
    stop,
    observer,
    classifyDirection,
    settings: rtlSettings
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', start, { once: true });
  } else {
    start();
  }
})();
'@
}

function Get-CodexPlusPayloadBundle {
    @(
        Get-CodexRtlSharedPayload
        Get-CodexNewChatButtonPayload
        Get-CodexRtlPayload
        Get-CodexRtlPayloadPlan
        Get-CodexContextBadgePayload
        Get-CodexSplitModelEffortSelectorPayload
        Get-CodexProjectSelectorGuardPayload
        Get-CodexSidebarPagingPayload
        Get-CodexNewWindowButtonPayload
    ) -join "`n"
}
