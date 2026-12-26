function Get-CodexNewChatButtonPayload {
    @'
(function () {
  const BUTTON_ATTR = 'data-codex-plus-new-chat-button';
  const COMMIT_PUSH_BUTTON_ATTR = 'data-codex-plus-commit-push-button';
  const COMMIT_PUSH_LABEL = 'Commit or push';
  const NATIVE_NEW_CHAT_SELECTOR = 'button[aria-label="New chat"]';
  const COMPOSER_ACCESS_CELL_SELECTOR = 'div.col-start-1.row-start-2';
  const PROJECT_BUTTON_SELECTOR = 'button[aria-label^="Project:"], button[aria-label^="Change project:"], button[aria-label="Choose project"]';
  const PROJECT_CHOOSER_SELECTOR = 'button[aria-label="Choose project"], button[data-composer-navigation-target="workspace-project"][aria-label="Choose project"]';
  const PROJECT_OPTION_SELECTOR = '[role="option"], [role="menuitem"]';
  const COMPOSER_ROOT_SELECTOR = '[data-codex-composer-root]';
  const COMPOSER_EDITOR_SELECTOR = 'div.ProseMirror[data-codex-composer="true"], div.ProseMirror';
  const UTILITY_BAR_SCROLL_SELECTOR = '[data-composer-utility-bar-scroll-area]';
  const PERSISTENT_UTILITY_BAR_ATTR = 'data-codex-plus-persistent-composer-utility-bar';
  const TASK_UTILITY_BAR_ATTR = 'data-codex-plus-task-utility-bar';
  const TASK_UTILITY_HIDDEN_ATTR = 'data-codex-plus-task-utility-hidden';
  const CONVERSATION_ID_ATTR = 'data-above-composer-conversation-id';
  const PENDING_CONTEXT_STORAGE_KEY = 'codex-plus-new-chat-pending-context-v1';
  const SILENT_PROJECT_RESTORE_ATTR = 'data-codex-plus-silent-project-restore';
  const SILENT_PROJECT_RESTORE_STYLE_ID = 'codex-plus-silent-project-restore-style';
  const PERSISTENT_UTILITY_BAR_BACKGROUND = '#f1f1f1';
  const NATIVE_UTILITY_BAR_HEIGHT = '47.4px';
  const NATIVE_UTILITY_BAR_STYLE_ID = 'codex-plus-native-composer-utility-style';
  const NATIVE_UTILITY_BAR_SCOPE_ATTR = 'data-codex-plus-native-composer-geometry';
  const NATIVE_UTILITY_BAR_BOOTSTRAP_STYLE_ID = 'codex-plus-native-composer-bootstrap-style';
  const NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR = 'data-codex-plus-native-composer-bootstrap-ready';
  const IMAGE_PREVIEW_STYLE_ID = 'codex-plus-composer-image-preview-style';
  const HOME_COMPOSER_DOCK_ATTR = 'data-codex-plus-home-composer-dock';
  const RESTORE_TIMEOUT_MS = 15000;
  const PROJECT_CONFIRMATION_STABLE_MS = 5000;
  const PROJECT_SCOPED_NAVIGATION_GRACE_MS = 2000;
  const RESTORE_POLL_INTERVAL_MS = 120;
  let selectedThreadProjectName = '';
  let selectedThreadProjectKnown = false;
  let selectedThreadIsTask = false;
  let projectSelectionInFlight = '';
  let silentProjectRestoreActive = false;
  let commitPushAvailabilityObserver = null;
  let observedNativeCommitPushButton = null;
  let pendingCommitPushObserver = null;
  let pendingCommitPushTimeout = null;

  function installNativeUtilityBarBootstrapStyle() {
    if (document.getElementById(NATIVE_UTILITY_BAR_BOOTSTRAP_STYLE_ID)) return;
    const style = document.createElement('style');
    style.id = NATIVE_UTILITY_BAR_BOOTSTRAP_STYLE_ID;
    style.textContent = [
      'html:not([' + NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR + ']) [data-composer-rail]:has(' + UTILITY_BAR_SCROLL_SELECTOR + ') { visibility: hidden !important; margin: 0 !important; transition: none !important; height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; min-height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; border: 1px solid rgba(0, 0, 0, 0.12) !important; border-bottom: 0 !important; background: #f1f1f1 !important; border-radius: 32px 32px 0 0 !important; box-sizing: border-box !important; }',
      // Only the utility rail needs to wait for its compact geometry. A queued
      // follow-up can be the first rail mounted when an existing busy chat is
      // opened, so hiding non-utility rails here can make the message remain
      // invisible until an unrelated utility row finishes bootstrapping.
      'html:not([' + NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR + ']) [data-composer-rail][data-composer-rail-placement="above"]:not(:has(' + UTILITY_BAR_SCROLL_SELECTOR + ')) { visibility: visible !important; margin: 0 !important; padding-bottom: 0 !important; pointer-events: auto !important; z-index: 1 !important; transition: none !important; height: auto !important; min-height: 0 !important; border: 0 !important; background: transparent !important; border-radius: 0 !important; box-sizing: border-box !important; }',
      'html:not([' + NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR + ']) [data-composer-rail][data-composer-rail-placement="above"]:not(:has(' + UTILITY_BAR_SCROLL_SELECTOR + ')) [data-composer-rail-item] { border: 0 !important; background: transparent !important; border-radius: 0 !important; }',
      'html:not([' + NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR + ']) [data-composer-rail][data-composer-rail-placement="above"]:not(:has(' + UTILITY_BAR_SCROLL_SELECTOR + ')) * { border-color: transparent !important; }',
      'html:not([' + NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR + ']) [data-composer-rail][data-composer-rail-placement="above"]:not(:has(' + UTILITY_BAR_SCROLL_SELECTOR + '))::after { content: none !important; display: none !important; border: 0 !important; }',
      'html:not([' + NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR + ']) [data-above-composer-portal]:has([data-composer-rail][data-composer-rail-placement="above"]) { border: 0 !important; background: transparent !important; border-radius: 0 !important; box-shadow: none !important; }',
      'html:not([' + NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR + ']) [class*="_ComposerHomeUtilityBar_"] { padding: 0 !important; height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; min-height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; transition: none !important; }',
      'html:not([' + NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR + ']) [data-composer-utility-bar-scroll-area] { margin: 0 !important; transition: none !important; }'
    ].join('\n');
    (document.head || document.documentElement)?.appendChild(style);
  }

  installNativeUtilityBarBootstrapStyle();

  function normalizeText(value) {
    return String(value || '').replace(/\s+/g, ' ').trim();
  }

  function setSilentProjectRestore(active) {
    silentProjectRestoreActive = Boolean(active);
    const root = document.documentElement;
    if (!root) return;

    if (silentProjectRestoreActive) {
      if (!document.getElementById(SILENT_PROJECT_RESTORE_STYLE_ID)) {
        const style = document.createElement('style');
        style.id = SILENT_PROJECT_RESTORE_STYLE_ID;
        style.textContent = [
          'html[' + SILENT_PROJECT_RESTORE_ATTR + '] [data-slot="popover-content"][data-state="open"],',
          'html[' + SILENT_PROJECT_RESTORE_ATTR + '] [role="dialog"][data-state="open"] {',
          '  visibility: hidden !important;',
          '  pointer-events: none !important;',
          '}'
        ].join('\n');
        (document.head || root).appendChild(style);
      }
      root.setAttribute(SILENT_PROJECT_RESTORE_ATTR, 'true');
      return;
    }

    root.removeAttribute(SILENT_PROJECT_RESTORE_ATTR);
  }

  function hasInstalledButtons() {
    return Array.from(document.querySelectorAll('[' + BUTTON_ATTR + ']'))
      .some((candidate) => !candidate.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']'));
  }

  if (window.__CODEX_PLUS_NEW_CHAT_BUTTON && hasInstalledButtons()) return;

  function isElement(node) {
    return node instanceof Element;
  }

  function isVisibleElement(element) {
    return isElement(element) && element.getClientRects().length > 0;
  }

  function findVisibleButtonByLabel(ariaLabel) {
    return Array.from(document.querySelectorAll('button[aria-label="' + ariaLabel + '"]'))
      .filter(isVisibleElement)
      .reduce((selected, candidate) => {
        if (!selected) return candidate;
        return candidate.getBoundingClientRect().top >= selected.getBoundingClientRect().top
          ? candidate
          : selected;
      }, null);
  }

  function findVisibleCommitPushButton() {
    return Array.from(document.querySelectorAll('button'))
      .filter((candidate) => !candidate.hasAttribute(COMMIT_PUSH_BUTTON_ATTR))
      .filter((candidate) => !candidate.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']'))
      .find((candidate) => {
        if (!isVisibleElement(candidate)) return false;
        const label = [
          candidate.textContent,
          candidate.getAttribute('aria-label'),
          candidate.getAttribute('title')
        ].map(normalizeText).filter(Boolean).join(' ').toLowerCase();
        return /\bcommit\b/.test(label) && /\bpush\b/.test(label);
      })
      || null;
  }

  function isCommitPushButtonAvailable(nativeButton) {
    // The native control can be unmounted while Codex keeps its Git panel
    // collapsed. Keep our launcher enabled so it can open that panel first.
    if (!nativeButton) return true;
    return Boolean(
      !nativeButton.disabled
      && normalizeText(nativeButton.getAttribute('aria-disabled')) !== 'true'
    );
  }

  function updateCommitPushButtonAvailability(button, nativeButton) {
    if (!isElement(button)) return;
    const disabled = !isCommitPushButtonAvailable(nativeButton);
    if (button.disabled !== disabled) button.disabled = disabled;
    if (disabled) {
      if (button.getAttribute('aria-disabled') !== 'true') button.setAttribute('aria-disabled', 'true');
    } else if (button.hasAttribute('aria-disabled')) {
      button.removeAttribute('aria-disabled');
    }
  }

  function observeNativeCommitPushButton(nativeButton) {
    if (nativeButton === observedNativeCommitPushButton) return;
    if (commitPushAvailabilityObserver) commitPushAvailabilityObserver.disconnect();
    commitPushAvailabilityObserver = null;
    observedNativeCommitPushButton = nativeButton || null;
    if (!nativeButton) return;

    commitPushAvailabilityObserver = new MutationObserver(syncCommitPushAvailability);
    commitPushAvailabilityObserver.observe(nativeButton, {
      attributes: true,
      attributeFilter: ['disabled', 'aria-disabled', 'class']
    });
  }

  function syncCommitPushAvailability() {
    const nativeButton = findVisibleCommitPushButton();
    observeNativeCommitPushButton(nativeButton);
    document.querySelectorAll('button[' + COMMIT_PUSH_BUTTON_ATTR + ']').forEach((button) => {
      updateCommitPushButtonAvailability(button, nativeButton);
    });
  }

  function stopPendingCommitPushClick() {
    if (pendingCommitPushObserver) pendingCommitPushObserver.disconnect();
    pendingCommitPushObserver = null;
    if (pendingCommitPushTimeout) window.clearTimeout(pendingCommitPushTimeout);
    pendingCommitPushTimeout = null;
  }

  function clickCommitPushButtonWhenReady() {
    stopPendingCommitPushClick();
    const attempt = () => {
      const button = findVisibleCommitPushButton();
      if (!button || !isCommitPushButtonAvailable(button)) return false;
      stopPendingCommitPushClick();
      button.click();
      return true;
    };

    pendingCommitPushObserver = new MutationObserver(attempt);
    pendingCommitPushObserver.observe(document.documentElement, {
      attributes: true,
      attributeFilter: ['aria-label', 'aria-disabled', 'disabled', 'title'],
      childList: true,
      subtree: true
    });
    if (attempt()) return;
    pendingCommitPushTimeout = window.setTimeout(stopPendingCommitPushClick, 5000);
  }

  function isToggleOpen(button) {
    if (!isElement(button)) return false;
    if (normalizeText(button.getAttribute('aria-pressed')) === 'true') return true;
    if (normalizeText(button.getAttribute('data-state')) === 'open') return true;
    return normalizeText(button.closest('[data-state]')?.getAttribute('data-state')) === 'open';
  }

  function findBrowserWebview() {
    return Array.from(document.querySelectorAll('webview'))
      .find((candidate) => isVisibleElement(candidate) && getComputedStyle(candidate).visibility !== 'hidden')
      || document.querySelector('webview')
      || null;
  }

  function isBrowserWebviewOpen(webview) {
    return Boolean(
      webview
      && isVisibleElement(webview)
      && getComputedStyle(webview).visibility !== 'hidden'
      && !webview.classList.contains('invisible')
    );
  }

  function readBrowserWebviewSrc(webview) {
    return normalizeText(webview?.getAttribute('src') || webview?.src);
  }

  function findBrowserUrlInput() {
    return Array.from(document.querySelectorAll('input[placeholder="Enter a URL"]'))
      .find((candidate) => isVisibleElement(candidate))
      || null;
  }

  function pressBrowserAddressEnter(input) {
    if (!isElement(input)) return false;
    input.focus();
    const keyOptions = {
      bubbles: true,
      cancelable: true,
      key: 'Enter',
      code: 'Enter',
      which: 13,
      keyCode: 13
    };
    input.dispatchEvent(new KeyboardEvent('keydown', keyOptions));
    input.dispatchEvent(new KeyboardEvent('keypress', keyOptions));
    input.dispatchEvent(new KeyboardEvent('keyup', keyOptions));
    return true;
  }

  function findBrowserTabButton() {
    return Array.from(document.querySelectorAll('button'))
      .find((button) => {
        if (!isVisibleElement(button)) return false;
        const text = normalizeText(button.textContent);
        return /^Browser(?:\s|$)/.test(text) && !/^Browser options$/i.test(text);
      })
      || null;
  }

  function readBrowserUrl() {
    const browserUrlInput = findBrowserUrlInput();
    if (browserUrlInput) {
      return normalizeText(browserUrlInput.value || browserUrlInput.getAttribute('value'));
    }

    return readBrowserWebviewSrc(findBrowserWebview());
  }

  function hasClasses(element, classNames) {
    return isElement(element) && classNames.every((className) => element.classList.contains(className));
  }

  function isComposerAccessCell(element) {
    return hasClasses(element, ['min-w-0', 'col-start-1', 'row-start-2']);
  }

  function isComposerAccessRow(element) {
    return hasClasses(element, ['flex', 'min-w-0', 'items-center', 'gap-[5px]']);
  }

  function findComposerAccessCell() {
    return Array.from(document.querySelectorAll(COMPOSER_ACCESS_CELL_SELECTOR))
      .find(isComposerAccessCell)
      || null;
  }

  function findComposerAccessRow() {
    const accessCell = findComposerAccessCell();
    if (!accessCell) return null;
    return Array.from(accessCell.children).find(isComposerAccessRow) || null;
  }

  function getComposerAccessHost(row) {
    return Array.from(row.children)
      .find((candidate) => (candidate.textContent || '').trim() === 'Full access')
      || null;
  }

  function isInsideComposerAccessSurface(candidate) {
    return Boolean(candidate.closest(COMPOSER_ACCESS_CELL_SELECTOR));
  }

  function getNativeSidebarNewChatButton(projectName) {
    const targetProjectName = normalizeText(projectName);
    if (targetProjectName) {
      const projectNewChatLabel = 'Start new chat in ' + targetProjectName;
      const projectButton = Array.from(document.querySelectorAll('button'))
        .find((candidate) => isVisibleElement(candidate)
          && !candidate.hasAttribute(BUTTON_ATTR)
          && !isInsideComposerAccessSurface(candidate)
          && normalizeText(candidate.getAttribute('aria-label')) === projectNewChatLabel);
      if (projectButton) return projectButton;
    }

    return Array.from(document.querySelectorAll(NATIVE_NEW_CHAT_SELECTOR + ', [data-sidebar-nav-list] button'))
      .find((candidate) => isVisibleElement(candidate) && !candidate.hasAttribute(BUTTON_ATTR)
        && !isInsideComposerAccessSurface(candidate)
        && (candidate.matches(NATIVE_NEW_CHAT_SELECTOR) || normalizeText(candidate.textContent) === 'New chat'))
      || null;
  }

  function findComposerRoot() {
    return Array.from(document.querySelectorAll(COMPOSER_ROOT_SELECTOR))
      .find((root) => isVisibleElement(root) && root.querySelector(COMPOSER_EDITOR_SELECTOR))
      || null;
  }

  function ensureComposerImagePreviewStyle() {
    if (document.getElementById(IMAGE_PREVIEW_STYLE_ID)) return;
    const style = document.createElement('style');
    style.id = IMAGE_PREVIEW_STYLE_ID;
    style.textContent = [
      // Composer image attachments can be transparent, but the native preview
      // surface is dark in the current theme. Keep the image and its immediate
      // tile wrapper white without changing images elsewhere in the app.
      '[data-codex-composer-root] img { background-color: #fff !important; }',
      '[data-codex-composer-root] :has(> img) { background-color: #fff !important; }',
      '[data-codex-composer-root] :has(> picture) { background-color: #fff !important; }'
    ].join('\n');
    (document.head || document.documentElement)?.appendChild(style);
  }

  function findComposerContentHost(root) {
    if (!isElement(root)) return null;
    return Array.from(root.children)
      .find((candidate) => candidate.querySelector(COMPOSER_EDITOR_SELECTOR))
      || null;
  }

  function findHomeComposerDock(root) {
    if (!isElement(root) || root.getAttribute('data-composer-placement') !== 'home') return null;
    const homePane = root.closest('[class*="home-main-content"]');
    if (!isElement(homePane)) return null;

    let current = root.parentElement;
    while (current && current !== homePane) {
      const style = getComputedStyle(current);
      if (style.display === 'flex'
        && style.flexDirection === 'column'
        && style.justifyContent === 'flex-end'
        && style.flexGrow !== '0') {
        return { dock: current, homePane };
      }
      current = current.parentElement;
    }
    return null;
  }

  function ensureHomeComposerDock(root) {
    const placement = findHomeComposerDock(root);
    if (!placement) return null;
    const { dock, homePane } = placement;
    if (getComputedStyle(homePane).position === 'static') {
      homePane.style.position = 'relative';
    }
    dock.setAttribute(HOME_COMPOSER_DOCK_ATTR, 'true');
    Object.assign(dock.style, {
      position: 'absolute',
      left: '0',
      right: '0',
      bottom: '0',
      width: '100%',
      maxWidth: 'none',
      marginInline: '0',
      zIndex: '20'
    });
    return dock;
  }

  function findComposerUtilityBarRow(root) {
    if (!isElement(root)) return null;
    const scrollArea = Array.from(root.querySelectorAll(UTILITY_BAR_SCROLL_SELECTOR))
      .find((candidate) => !candidate.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']'));
    if (!scrollArea) return null;
    return isElement(scrollArea.firstElementChild) ? scrollArea.firstElementChild : null;
  }

  function findComposerUtilityBarAnchor(row) {
    if (!isElement(row)) return null;
    // Plus buttons cannot anchor one another: for branches other than main,
    // that swaps New chat/Commit on every pass and creates an observer loop.
    const nativeChildren = Array.from(row.children).filter((child) => (
      !child.matches('[' + BUTTON_ATTR + '],[' + COMMIT_PUSH_BUTTON_ATTR + ']')
    ));
    return nativeChildren
      .find((candidate) => normalizeText(candidate.textContent) === 'main')
      || nativeChildren[nativeChildren.length - 1]
      || null;
  }

  function utilityBarRow(candidate) {
    if (!isElement(candidate)) return null;
    const scrollArea = candidate.matches(UTILITY_BAR_SCROLL_SELECTOR)
      ? candidate
      : candidate.querySelector(UTILITY_BAR_SCROLL_SELECTOR);
    return scrollArea?.firstElementChild || candidate;
  }

  function topLevelUtilityBarChild(row, selector) {
    return Array.from(utilityBarRow(row)?.children || [])
      .find((child) => child.matches(selector) || child.querySelector(selector))
      || null;
  }

  function isTaskUtilityContext() {
    const root = findComposerRoot();
    if (root && !currentComposerConversationId(root)) return false;
    if (selectedThreadIsTask) return true;
    const activeThread = document.querySelector('[data-codex-plus-sidebar-synthetic-row="threads"][data-app-action-sidebar-thread-active="true"]');
    if (!activeThread) return false;
    return !normalizeText(activeThread.getAttribute('data-codex-plus-thread-project-title'))
      && normalizeText(activeThread.getAttribute('data-codex-plus-source-list-label')) === 'Tasks';
  }

  function setTaskUtilityHidden(element, hidden) {
    if (!isElement(element)) return;
    if (hidden) {
      element.setAttribute(TASK_UTILITY_HIDDEN_ATTR, 'true');
      element.hidden = true;
      element.setAttribute('aria-hidden', 'true');
      return;
    }
    if (!element.hasAttribute(TASK_UTILITY_HIDDEN_ATTR)) return;
    element.removeAttribute(TASK_UTILITY_HIDDEN_ATTR);
    element.hidden = false;
    element.removeAttribute('aria-hidden');
  }

  function applyTaskUtilityBarMode(candidate, taskMode) {
    const row = utilityBarRow(candidate);
    if (!row) return;
    row.setAttribute(TASK_UTILITY_BAR_ATTR, taskMode ? 'true' : 'false');

    const projectChild = topLevelUtilityBarChild(row, '[data-composer-navigation-target="workspace-project"]');
    const newChatChild = topLevelUtilityBarChild(row, 'button[' + BUTTON_ATTR + ']');
    Array.from(row.children).forEach((child) => {
      const keep = child === projectChild || child === newChatChild;
      setTaskUtilityHidden(child, taskMode && !keep);
    });

    // A task has no location, branch, or commit controls. Keep New chat
    // directly after the Task/project label, matching the compact task row.
    if (taskMode && projectChild && newChatChild && projectChild.nextElementSibling !== newChatChild) {
      row.insertBefore(newChatChild, projectChild.nextSibling);
    }
  }

  function currentComposerConversationId(root) {
    return normalizeText(root?.querySelector('[' + CONVERSATION_ID_ATTR + ']')?.getAttribute(CONVERSATION_ID_ATTR));
  }

  function isBlankComposer() {
    const root = findComposerRoot();
    return Boolean(root && !currentComposerConversationId(root));
  }

  function styleComposerUtilityBarSurface(surface) {
    if (!isElement(surface)) return;
    // Keep the native blank-chat row and the detached in-chat copy on the
    // same visual contract. The native row can carry transparent/theme
    // classes while the copied row can retain stale classes from the chat in
    // which it was captured, so the important surface values are explicit.
    surface.style.background = PERSISTENT_UTILITY_BAR_BACKGROUND;
    surface.style.backgroundImage = 'none';
    surface.style.borderTopLeftRadius = '32px';
    surface.style.borderTopRightRadius = '32px';
    surface.style.borderBottomLeftRadius = '0px';
    surface.style.borderBottomRightRadius = '0px';
    surface.style.boxSizing = 'border-box';
  }

  function styleComposerUtilityBarRow(row) {
    if (!isElement(row)) return;
    styleComposerUtilityBarSurface(row);
    // The native blank-chat row defaults to gap-2 and p-0.5, while the
    // persistent in-chat copy uses gap-1, px-4, and py-2. Apply the latter
    // geometry to the live row so both states have the same visual height and
    // breathing room around their controls.
    row.style.gap = '4px';
    row.style.padding = '8px 16px';
    row.style.border = '1px solid rgba(0, 0, 0, 0.12)';
    row.style.borderBottom = '0px';
  }

  function stylePersistentUtilityBar(bar) {
    if (!isElement(bar)) return;
    // Existing chats render this row as a detached copy above the native
    // composer. Give that copy the same solid, rounded top surface as the
    // utility row on a blank/new chat, regardless of the cloned wrapper's
    // native transparency or radius classes.
    styleComposerUtilityBarRow(bar);
    bar.style.opacity = '1';
    bar.style.backdropFilter = 'none';
    // The detached row sits directly against the composer body when a chat
    // already has content. Do not let native margin utilities create a
    // visible seam between the context row and the composer.
    bar.style.marginTop = '0px';
    bar.style.marginBottom = '0px';
  }

  function ensureNativeUtilityBarStyle(root) {
    if (!isElement(root)) return;
    if (root.getAttribute(NATIVE_UTILITY_BAR_SCOPE_ATTR) !== 'true') {
      root.setAttribute(NATIVE_UTILITY_BAR_SCOPE_ATTR, 'true');
    }
    if (document.getElementById(NATIVE_UTILITY_BAR_STYLE_ID)) return;

    const style = document.createElement('style');
    style.id = NATIVE_UTILITY_BAR_STYLE_ID;
    style.textContent = [
      '[' + NATIVE_UTILITY_BAR_SCOPE_ATTR + '] [data-composer-rail] { margin: 0 !important; transition: none !important; }',
      '[' + NATIVE_UTILITY_BAR_SCOPE_ATTR + '] [data-composer-rail]:has(' + UTILITY_BAR_SCROLL_SELECTOR + ') { border: 1px solid rgba(0, 0, 0, 0.12) !important; border-bottom: 0 !important; background: #f1f1f1 !important; border-radius: 32px 32px 0 0 !important; box-sizing: border-box !important; height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; min-height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; transition: none !important; }',
      '[data-codex-composer-root] [data-composer-rail][data-composer-rail-placement="above"]:not(:has(' + UTILITY_BAR_SCROLL_SELECTOR + ')) { border: 0 !important; }',
      '[data-codex-composer-root] [data-composer-rail][data-composer-rail-placement="above"]:not(:has(' + UTILITY_BAR_SCROLL_SELECTOR + ')) { height: auto !important; min-height: 0 !important; max-height: none !important; padding-bottom: 0 !important; pointer-events: auto !important; z-index: 1 !important; background: transparent !important; border-radius: 0 !important; }',
      '[data-codex-composer-root] [data-composer-rail][data-composer-rail-placement="above"]:not(:has(' + UTILITY_BAR_SCROLL_SELECTOR + ')) [data-composer-rail-item] { border: 0 !important; background: transparent !important; border-radius: 0 !important; }',
      '[data-codex-composer-root] [data-composer-rail][data-composer-rail-placement="above"]:not(:has(' + UTILITY_BAR_SCROLL_SELECTOR + ')) button { pointer-events: auto !important; }',
      '[data-codex-composer-root] [data-composer-rail][data-composer-rail-placement="above"]:not(:has(' + UTILITY_BAR_SCROLL_SELECTOR + ')) * { border-color: transparent !important; }',
      '[data-codex-composer-root] [data-composer-rail][data-composer-rail-placement="above"]:not(:has(' + UTILITY_BAR_SCROLL_SELECTOR + '))::after { content: none !important; display: none !important; border: 0 !important; }',
      '[data-codex-composer-root] [data-above-composer-portal]:has([data-composer-rail][data-composer-rail-placement="above"]) { border: 0 !important; background: transparent !important; border-radius: 0 !important; box-shadow: none !important; }',
      '[' + NATIVE_UTILITY_BAR_SCOPE_ATTR + '] [class*="_ComposerHomeUtilityBar_"] { padding: 0 !important; height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; min-height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; transition: none !important; }',
      '[' + NATIVE_UTILITY_BAR_SCOPE_ATTR + '] [data-composer-rail]:has(' + UTILITY_BAR_SCROLL_SELECTOR + ') [class*="_content_"] { height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; min-height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; transition: none !important; }',
      '[' + NATIVE_UTILITY_BAR_SCOPE_ATTR + '] [data-composer-rail]:has(' + UTILITY_BAR_SCROLL_SELECTOR + ') [class*="_ComposerFooter_"] { height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; min-height: ' + NATIVE_UTILITY_BAR_HEIGHT + ' !important; padding: 1.7px 0 !important; transition: none !important; }',
      '[' + NATIVE_UTILITY_BAR_SCOPE_ATTR + '] ' + UTILITY_BAR_SCROLL_SELECTOR + ' { margin: 0 !important; transition: none !important; }',
      '[' + NATIVE_UTILITY_BAR_SCOPE_ATTR + '] ' + UTILITY_BAR_SCROLL_SELECTOR + ' > * { gap: 4px !important; padding: 8px 16px !important; border: 0 !important; background: transparent !important; border-radius: 0 !important; box-sizing: border-box !important; transition: none !important; }'
    ].join('\n');
    document.head?.appendChild(style);
  }

  function styleNativeUtilityBar(root) {
    if (!isElement(root)) return;
    ensureNativeUtilityBarStyle(root);
    const rail = root.querySelector('[data-composer-rail]');
    const row = findComposerUtilityBarRow(root);
    if (isElement(rail)) {
      const isUtilityRail = Boolean(rail.querySelector(UTILITY_BAR_SCROLL_SELECTOR));
      const isGoalRail = rail.getAttribute('data-composer-rail-placement') === 'above' && !isUtilityRail;
      if (!isGoalRail) styleComposerUtilityBarSurface(rail);

      // The blank-chat home rail is rendered inside a grid item whose native
      // layout reserves an inline inset for the compact pill treatment. The
      // in-chat copy sits on the composer frame instead, so remove that inset
      // from the native path and let both surfaces share the exact same edges.
      const homeUtilityBar = rail.closest('[class*="_ComposerHomeUtilityBar_"]') || rail.parentElement;
      if (isElement(homeUtilityBar)) homeUtilityBar.style.setProperty('padding', '0px', 'important');
      rail.style.margin = '0px';
      rail.style.transition = 'none';
      rail.style.setProperty('height', NATIVE_UTILITY_BAR_HEIGHT, 'important');
      rail.style.setProperty('min-height', NATIVE_UTILITY_BAR_HEIGHT, 'important');
      if (isGoalRail) {
        rail.style.removeProperty('height');
        rail.style.removeProperty('min-height');
        rail.style.removeProperty('max-height');
        rail.style.setProperty('padding-bottom', '0px', 'important');
        rail.style.setProperty('pointer-events', 'auto', 'important');
        rail.style.setProperty('z-index', '1', 'important');
        rail.style.background = 'transparent';
        rail.style.backgroundImage = 'none';
        rail.style.borderRadius = '0px';
        rail.style.setProperty('border', '0px', 'important');
        rail.style.boxShadow = 'none';
        const goalPortal = rail.closest('[data-above-composer-portal]');
        if (isElement(goalPortal)) {
          goalPortal.style.setProperty('border', '0px', 'important');
          goalPortal.style.background = 'transparent';
          goalPortal.style.borderRadius = '0px';
          goalPortal.style.boxShadow = 'none';
        }
        rail.querySelectorAll('[data-composer-rail-item]').forEach((item) => {
          item.style.setProperty('border', '0px', 'important');
          item.style.setProperty('border-radius', '0px', 'important');
          item.style.setProperty('box-shadow', 'none', 'important');
          item.style.background = 'transparent';
        });
        rail.querySelectorAll('button').forEach((button) => {
          button.style.setProperty('pointer-events', 'auto', 'important');
        });
      } else {
        rail.style.removeProperty('border');
        rail.style.removeProperty('border-bottom');
        rail.style.border = '1px solid rgba(0, 0, 0, 0.12)';
        rail.style.borderBottom = '0px';
      }
    }
    const scrollArea = root.querySelector(UTILITY_BAR_SCROLL_SELECTOR);
    if (isElement(scrollArea)) {
      scrollArea.style.margin = '0px';
      scrollArea.style.transition = 'none';
    }
    styleComposerUtilityBarRow(row);
    if (isElement(row)) {
      row.style.border = '0px';
      row.style.transition = 'none';
    }
    if (isElement(rail) && isElement(row)) {
      if (document.documentElement?.getAttribute(NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR) !== 'true') {
        document.documentElement?.setAttribute(NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR, 'true');
      }
    }
  }

  function styleFlatComposerSurface(root) {
    if (!isElement(root)) return;

    ensureComposerImagePreviewStyle();

    // The native composer keeps its visible surface on the layout body rather
    // than on the root marker. Keep the utility row and composer as one flat
    // surface by removing the rounded corners and inter-row outline while
    // preserving a flat frame around the composer itself.
    const surface = findComposerContentHost(root);
    const layoutRoot = root.querySelector('[data-composer-radius-variant]');
    const layoutBody = layoutRoot?.querySelector(':scope > [data-composer-layout="multiline"]');
    styleNativeUtilityBar(root);
    root.style.transition = 'none';
    if (surface) {
      // The composer root also contains above-composer portals such as the
      // changed-files pill. Frame only the surface that owns the utility row
      // and editor so those notices stay outside the border.
      surface.style.border = '1px solid rgba(0, 0, 0, 0.12)';
      surface.style.borderTop = '0px';
      // Home's native rail is a sibling above this body. Rounding the body
      // cuts away the first 32px of both side borders at their junction.
      // A persistent in-chat rail lives inside the host and owns its top.
      const containsUtilityHeader = Boolean(surface.querySelector(UTILITY_BAR_SCROLL_SELECTOR)
        || surface.querySelector('[' + PERSISTENT_UTILITY_BAR_ATTR + ']'));
      surface.style.borderRadius = containsUtilityHeader ? '32px 32px 0px 0px' : '0px';
      surface.style.overflow = 'visible';
      // The native content host is a flex column with a default gap-2. Its
      // utility row and composer body are one surface, so that outer gap must
      // be removed as well as the inner layout gap below.
      surface.style.gap = '0px';
      surface.style.transition = 'none';
    }
    if (layoutRoot) {
      layoutRoot.style.gap = '0px';
      layoutRoot.style.borderRadius = '0px';
      layoutRoot.style.borderTopLeftRadius = '0px';
      layoutRoot.style.borderTopRightRadius = '0px';
      layoutRoot.style.border = '0px';
      layoutRoot.style.boxShadow = '0 2px 8px 0 rgba(0, 0, 0, 0.04), 0 4px 80px 8px rgba(0, 0, 0, 0.024)';
      layoutRoot.style.transition = 'none';
    }
    if (!layoutBody) return;

    layoutBody.style.borderRadius = '0px';
    layoutBody.style.borderTopLeftRadius = '0px';
    layoutBody.style.borderTopRightRadius = '0px';
    layoutBody.style.border = '0px';
    layoutBody.style.boxShadow = 'none';
    layoutBody.style.transition = 'none';
  }

  function createFallbackUtilityBar() {
    const bar = document.createElement('div');
    bar.setAttribute(PERSISTENT_UTILITY_BAR_ATTR, 'true');
    bar.setAttribute('aria-label', 'Composer context');
    bar.className = 'z-0 relative flex min-w-0 items-center gap-1 rounded-t-3xl border border-b-0 border-token-border bg-token-main-surface-secondary px-4 py-2 text-base text-token-text-tertiary';
    stylePersistentUtilityBar(bar);
    const project = document.createElement('button');
    project.type = 'button';
    project.textContent = currentProjectName() || (isTaskUtilityContext() ? 'Task' : 'Choose project');
    project.setAttribute('aria-label', 'Change project: ' + project.textContent);
    project.setAttribute('data-composer-navigation-target', 'workspace-project');
    project.className = 'no-drag flex items-center gap-2 rounded-md border border-transparent px-1.5 py-1 text-base text-token-text-primary';
    project.style.pointerEvents = 'none';
    project.insertBefore(createProjectFolderIcon(), project.firstChild);
    const location = document.createElement('span');
    location.className = 'flex items-center gap-2 px-1.5 py-1 text-base text-token-text-primary';
    location.innerHTML = '<svg width="20" height="20" viewBox="0 0 20 20" fill="none" xmlns="http://www.w3.org/2000/svg"><rect x="2.5" y="4.5" width="15" height="10.5" rx="1.5" stroke="currentColor" stroke-width="1.4"/><path d="M6 17h8" stroke="currentColor" stroke-width="1.4" stroke-linecap="round"/></svg><span>Local</span>';
    const branch = document.createElement('span');
    branch.className = 'flex items-center gap-2 px-1.5 py-1 text-base text-token-text-primary';
    branch.innerHTML = '<svg width="20" height="20" viewBox="0 0 20 20" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="6" cy="5" r="1.7" stroke="currentColor" stroke-width="1.4"/><circle cx="14" cy="15" r="1.7" stroke="currentColor" stroke-width="1.4"/><path d="M6 6.7v4.1c0 1.4 1.1 2.5 2.5 2.5H12M6 6.7v1.1c0 1.4 1.1 2.5 2.5 2.5H12V13.3" stroke="currentColor" stroke-width="1.4" stroke-linecap="round"/></svg><span data-codex-plus-branch-value="true">' + currentBranchName() + '</span>';
    const newChat = document.createElement('button');
    newChat.type = 'button';
    newChat.setAttribute(BUTTON_ATTR, 'true');
    newChat.setAttribute('aria-label', 'New chat');
    newChat.className = 'no-drag flex items-center gap-2 rounded-md border border-transparent px-2.5 py-1 text-base text-token-text-primary';
    newChat.setAttribute('dir', 'ltr');
    newChat.style.direction = 'ltr';
    newChat.style.unicodeBidi = 'isolate';
    newChat.appendChild(createNewChatIcon());
    const newChatLabel = document.createElement('span');
    newChatLabel.textContent = 'New chat';
    newChat.appendChild(newChatLabel);
    const commit = document.createElement('button');
    commit.type = 'button';
    commit.textContent = 'Commit or push';
    commit.setAttribute(COMMIT_PUSH_BUTTON_ATTR, 'true');
    commit.setAttribute('aria-label', 'Commit or push');
    commit.className = 'no-drag ms-auto rounded-md border border-transparent px-2.5 py-1 text-sm text-token-text-primary';
    bar.append(project, location, branch, newChat, commit);
    applyTaskUtilityBarMode(bar, isTaskUtilityContext());
    return bar;
  }

  const lastKnownBranchByThreadId = new Map();

  function currentBranchName() {
    const normalizeConversationId = (value) => normalizeText(value).replace(/^(?:local|remote):/i, '');
    const composerRoots = [
      findComposerRoot(),
      ...Array.from(document.querySelectorAll(COMPOSER_ROOT_SELECTOR)).filter(isVisibleElement)
    ].filter((root, index, roots) => root && roots.indexOf(root) === index);
    const activeNativeThreadId = normalizeConversationId(
      Array.from(document.querySelectorAll(
        '[data-app-action-sidebar-thread-active="true"][data-app-action-sidebar-thread-id]'
      )).find((row) => !row.closest('[data-codex-plus-sidebar-synthetic-row]'))
        ?.getAttribute('data-app-action-sidebar-thread-id')
    );
    const threadRoot = composerRoots.find((root) => (
      normalizeConversationId(currentComposerConversationId(root)) === activeNativeThreadId
    )) || composerRoots.find((root) => currentComposerConversationId(root)) || null;
    const conversationId = currentComposerConversationId(threadRoot);
    const threadId = normalizeConversationId(conversationId || activeNativeThreadId);
    const rememberBranch = (value) => {
      const branch = normalizeText(value);
      if (threadId && branch && branch.toLowerCase() !== 'unknown') {
        lastKnownBranchByThreadId.set(threadId, branch);
        return branch;
      }
      return '';
    };
    const switchBranchButton = threadRoot?.querySelector('button[title="Switch branch"]')
      || (!threadRoot ? document.querySelector('button[title="Switch branch"]') : null);
    const switchBranchValue = normalizeText(switchBranchButton?.textContent);
    if (switchBranchValue) {
      const remembered = rememberBranch(switchBranchValue);
      if (remembered) return remembered;
    }

    const threadBranch = normalizeText(
      window.__CODEX_PLUS_SIDEBAR_PAGING?.getThreadBranchById?.(conversationId)
    );
    if (threadBranch) {
      const remembered = rememberBranch(threadBranch);
      if (remembered) return remembered;
    }

    const active = Array.from(document.querySelectorAll(
      '[data-app-action-sidebar-thread-active]:not([data-app-action-sidebar-thread-active="false"])'
    )).find((row) => (
      normalizeConversationId(
        row.getAttribute('data-codex-plus-thread-id')
        || row.getAttribute('data-app-action-sidebar-thread-id')
      ) === normalizeConversationId(conversationId || activeNativeThreadId)
      && normalizeText(
        row.closest('[data-codex-plus-thread-branch]')?.getAttribute('data-codex-plus-thread-branch')
        || row.getAttribute('data-codex-plus-thread-branch')
      )
    ));
    const activeBranch = normalizeText(
      active?.closest('[data-codex-plus-thread-branch]')?.getAttribute('data-codex-plus-thread-branch')
      || active?.getAttribute('data-codex-plus-thread-branch')
    );
    if (activeBranch) {
      const remembered = rememberBranch(activeBranch);
      if (remembered) return remembered;
    }
    const nativeRow = threadRoot?.querySelector('[data-composer-utility-bar-scroll-area] > *');
    const nativeBranch = Array.from(nativeRow?.children || [])
      .map((child) => normalizeText(child.textContent))
      .find((value) => value
        && value !== currentProjectName()
        && value !== 'Local'
        && value !== 'This computer'
        && value !== 'Worktree'
        && value !== 'New chat'
        && value !== 'Commit or push');
    if (nativeBranch) {
      const remembered = rememberBranch(nativeBranch);
      if (remembered) return remembered;
    }
    if (window.__CODEX_PLUS_SIDEBAR_PAGING?.isManagedWorktreeThreadById?.(conversationId || activeNativeThreadId)) {
      return rememberBranch('detached worktree');
    }
    return lastKnownBranchByThreadId.get(threadId) || 'unknown';
  }

  function syncPersistentBranchLabels() {
    const branchName = currentBranchName();
    document.querySelectorAll('[' + PERSISTENT_UTILITY_BAR_ATTR + '] [data-codex-plus-branch-value]')
      .forEach((label) => {
        if (label.textContent !== branchName) label.textContent = branchName;
      });
  }

  function createProjectFolderIcon() {
    const template = document.createElement('span');
    template.innerHTML = '<svg width="20" height="20" viewBox="0 0 20 20" fill="none" xmlns="http://www.w3.org/2000/svg" class="icon-sm shrink-0" aria-hidden="true"><path d="M2.5 5.83333C2.5 4.91286 3.24619 4.16667 4.16667 4.16667H8.33333L10 5.83333H15.8333C16.7538 5.83333 17.5 6.57953 17.5 7.5V14.1667C17.5 15.0871 16.7538 15.8333 15.8333 15.8333H4.16667C3.24619 15.8333 2.5 15.0871 2.5 14.1667V5.83333Z" stroke="currentColor" stroke-width="1.4"/></svg>';
    return template.firstElementChild;
  }

  function ensureProjectFolderIcon(bar) {
    const project = bar?.querySelector('button[aria-label^="Project:"], button[aria-label^="Change project:"]') || bar?.querySelector('button');
    if (project && !project.querySelector('svg')) project.insertBefore(createProjectFolderIcon(), project.firstChild);
  }

  function wirePersistentNewChatButton(bar) {
    if (!isElement(bar)) return;
    const button = bar.querySelector('button[' + BUTTON_ATTR + ']') || bar.querySelector('button[aria-label="New chat"]');
    if (!button) return;
    const icon = button.querySelector('svg');
    if (icon) {
      icon.setAttribute('width', '16');
      icon.setAttribute('height', '16');
      icon.style.setProperty('width', '16px', 'important');
      icon.style.setProperty('height', '16px', 'important');
      icon.style.setProperty('flex', '0 0 16px', 'important');
      icon.style.setProperty('position', 'static', 'important');
      icon.classList.remove('absolute', 'inset-0', 'size-full');
      icon.classList.add('icon-xs', 'shrink-0');
    }
    // The surrounding composer is RTL, but this English control should read
    // and lay out left-to-right: icon first, then the New chat label.
    button.setAttribute('dir', 'ltr');
    button.style.direction = 'ltr';
    button.style.unicodeBidi = 'isolate';
    button.style.pointerEvents = 'auto';
    button.removeAttribute('tabindex');
    button.addEventListener('click', (event) => {
      event.preventDefault();
      event.stopPropagation();
      triggerNewChat();
    });
  }

  function wirePersistentCommitPushButton(bar) {
    if (!isElement(bar)) return;
    const button = bar.querySelector('button[' + COMMIT_PUSH_BUTTON_ATTR + ']');
    if (!button) return;
    button.style.pointerEvents = 'auto';
    button.removeAttribute('tabindex');
    button.addEventListener('click', (event) => {
      event.preventDefault();
      event.stopPropagation();
      triggerCommitOrPush();
    });
  }

  function installPersistentComposerUtilityBar(root = findComposerRoot(), taskMode = isTaskUtilityContext()) {
    const host = findComposerContentHost(root);
    if (!root || !host) return;

    // React can re-render the copied project control after the bar is mounted.
    // Re-assert the decorative icon on every install pass so it cannot flash
    // briefly and then disappear from the persistent row.
    host.querySelectorAll('[' + PERSISTENT_UTILITY_BAR_ATTR + ']').forEach(ensureProjectFolderIcon);

    const nativeScrollArea = Array.from(root.querySelectorAll(UTILITY_BAR_SCROLL_SELECTOR))
      .find((candidate) => !candidate.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']'));
    const existingPersistentBars = Array.from(host.querySelectorAll(':scope > [' + PERSISTENT_UTILITY_BAR_ATTR + ']'));
    if (existingPersistentBars.length > 0) syncPersistentBranchLabels();
    const conversationId = currentComposerConversationId(root);
    existingPersistentBars.forEach((bar) => applyTaskUtilityBarMode(bar, taskMode));

    // A blank/new chat owns a live native utility row. Do not show the
    // persisted row alongside it; the persisted copy is only needed after a
    // conversation has been created and the native row is hidden.
    if (nativeScrollArea && !conversationId) {
      existingPersistentBars.forEach((bar) => bar.remove());
      return;
    }

    // The native row is authoritative while it exists. Once it disappears
    // after a message is created, build a fresh informational row from the
    // current Codex state instead of restoring a serialized DOM snapshot.
    if (nativeScrollArea) {
      existingPersistentBars.forEach((bar) => bar.remove());
      return;
    }

    if (existingPersistentBars.length) return;

    const fallbackBar = createFallbackUtilityBar();
    ensureProjectFolderIcon(fallbackBar);
    wirePersistentNewChatButton(fallbackBar);
    wirePersistentCommitPushButton(fallbackBar);
    host.insertBefore(fallbackBar, host.firstElementChild);
    syncPersistentProjectLabels();
  }

  function createNewChatIcon() {
    const nativeIcon = getNativeSidebarNewChatButton()?.querySelector('svg');
    if (nativeIcon) {
      const icon = nativeIcon.cloneNode(true);
      if (icon?.classList) {
        // The sidebar icon can carry a larger responsive size class. This
        // button lives in the compact composer utility row, so keep the
        // cloned native shape but normalize its rendered footprint.
        icon.setAttribute('width', '16');
        icon.setAttribute('height', '16');
        icon.style.setProperty('width', '16px', 'important');
        icon.style.setProperty('height', '16px', 'important');
        icon.style.setProperty('flex', '0 0 16px', 'important');
        icon.style.setProperty('position', 'static', 'important');
        icon.classList.remove('absolute', 'inset-0', 'size-full');
        icon.classList.add('icon-xs');
        icon.classList.add('shrink-0');
      }
      return icon;
    }

    const template = document.createElement('span');
    template.innerHTML = '<svg width="16" height="16" viewBox="0 0 16 16" fill="none" xmlns="http://www.w3.org/2000/svg" class="icon-xs shrink-0"><path d="M6.33325 1.88379C6.58178 1.88379 6.78345 2.08546 6.78345 2.33398C6.78328 2.58237 6.58168 2.78418 6.33325 2.78418H4.66626C3.62638 2.78435 2.78362 3.62711 2.78345 4.66699V11.334C2.78361 12.3739 3.62637 13.2176 4.66626 13.2178H11.3333C12.3733 13.2178 13.2169 12.374 13.217 11.334V9.66699C13.2172 9.41872 13.418 9.21795 13.6663 9.21777C13.9147 9.21777 14.1163 9.41861 14.1165 9.66699V11.334C14.1163 12.871 12.8703 14.1172 11.3333 14.1172H4.66626C3.12932 14.117 1.88322 12.8709 1.88306 11.334V4.66699C1.88323 3.13006 3.12933 1.88396 4.66626 1.88379H6.33325Z" fill="currentColor"></path><path fill-rule="evenodd" clip-rule="evenodd" d="M10.8948 2.375C11.6494 1.63227 12.8628 1.63698 13.6116 2.38574C14.362 3.13643 14.3637 4.35266 13.6165 5.10644L9.36353 9.39355C9.01402 9.74579 8.56977 9.98985 8.08521 10.0967L6.17603 10.5166C5.74813 10.6107 5.36686 10.2296 5.46118 9.80176L5.88208 7.89746C5.98978 7.4105 6.23578 6.96428 6.59106 6.61426L10.8948 2.375ZM12.9749 3.02148C12.5756 2.62258 11.9289 2.62086 11.5266 3.0166L7.2229 7.25586C6.99148 7.4839 6.83116 7.77457 6.76099 8.0918L6.44165 9.53711L7.89185 9.21777C8.20744 9.14811 8.49721 8.98919 8.72485 8.75976L12.9778 4.47266C13.3759 4.07066 13.375 3.42164 12.9749 3.02148Z" fill="currentColor"></path></svg>';
    return template.firstElementChild;
  }

  function createCommitPushIcon() {
    const nativeIcon = findVisibleCommitPushButton()?.querySelector('svg');
    if (nativeIcon) {
      const icon = nativeIcon.cloneNode(true);
      icon.classList.add('shrink-0');
      return icon;
    }

    const template = document.createElement('span');
    template.innerHTML = '<svg width="20" height="20" viewBox="0 0 20 20" fill="none" xmlns="http://www.w3.org/2000/svg" class="icon-sm shrink-0" aria-hidden="true"><path d="M13.5013 10.0003C13.5013 8.06653 11.9341 6.49856 10.0003 6.49838C8.06641 6.49838 6.49837 8.06642 6.49837 10.0003C6.49855 11.9341 8.06652 13.5013 10.0003 13.5013C11.934 13.5011 13.5011 11.934 13.5013 10.0003ZM14.8314 10.0003C14.8312 12.6685 12.6685 14.8312 10.0003 14.8314C7.33198 14.8314 5.16847 12.6686 5.16829 10.0003C5.16829 7.33188 7.33187 5.1683 10.0003 5.1683C12.6686 5.16848 14.8314 7.33199 14.8314 10.0003Z" fill="currentColor"></path><path d="M5 9.33497C5.36727 9.33497 5.66504 9.63274 5.66504 10C5.66504 10.3673 5.36727 10.665 5 10.665H1.25C0.882731 10.665 0.584961 10.3673 0.584961 10C0.584961 9.63274 0.882731 9.33497 1.25 9.33497H5Z" fill="currentColor"></path><path d="M18.75 9.33497C19.1173 9.33497 19.415 9.63274 19.415 10C19.415 10.3673 19.117 10.665 18.75 10.665H15C14.6327 10.665 14.335 10.3673 14.335 10C14.335 9.63274 14.6327 9.33497 15 9.33497H18.75Z" fill="currentColor"></path></svg>';
    return template.firstElementChild;
  }

  function readProjectButtonName(button) {
    const ariaLabel = normalizeText(button?.getAttribute('aria-label'));
    const ariaMatch = ariaLabel.match(/^(?:Project|Change project):\s*(.+)$/);
    if (ariaMatch) return normalizeText(ariaMatch[1]);
    if (ariaLabel === 'Choose project') return '';
    const text = normalizeText(button?.textContent);
    if (text === 'Choose project') return '';
    const textMatch = text.match(/^(?:Project|Change project):\s*(.+)$/);
    if (textMatch) return normalizeText(textMatch[1]);
    return text;
  }

  function findCurrentProjectButton() {
    return Array.from(document.querySelectorAll(PROJECT_BUTTON_SELECTOR))
      .find((button) => isVisibleElement(button)
        && !button.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']')
        && getComputedStyle(button).pointerEvents !== 'none'
        && readProjectButtonName(button))
      || null;
  }

  function currentSidebarProjectName() {
    const activeThread = document.querySelector('[data-app-action-sidebar-thread-active]:not([data-app-action-sidebar-thread-active="false"])');
    const projectRow = activeThread?.closest('[data-app-action-sidebar-project-row]')
      || Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]')).find((row) => row.querySelector('[data-app-action-sidebar-thread-active]:not([data-app-action-sidebar-thread-active="false"])'));
    if (!projectRow) return '';

    const label = projectRow.getAttribute('data-app-action-sidebar-project-label')
      || projectRow.querySelector('[data-app-action-sidebar-project-label]')?.textContent
      || projectRow.textContent;
    return normalizeText(label);
  }

  function findProjectChooserButton() {
    return Array.from(document.querySelectorAll(PROJECT_CHOOSER_SELECTOR))
      .find((button) => isVisibleElement(button)
        && !button.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']')
        && getComputedStyle(button).pointerEvents !== 'none')
      || null;
  }

  function currentComposerProjectName() {
    return normalizeText(readProjectButtonName(findCurrentProjectButton()));
  }

  function currentExistingThreadProjectName() {
    const root = findComposerRoot();
    const bar = Array.from(root?.querySelectorAll('[' + PERSISTENT_UTILITY_BAR_ATTR + ']') || [])
      .find(isVisibleElement);
    if (!bar) return '';

    const projectName = normalizeText(readProjectButtonName(bar.querySelector(PROJECT_BUTTON_SELECTOR)));
    if (!projectName) return '';

    // The copied bar belongs to an existing thread, while a blank composer
    // has a live native row. Confirm its label against Codex's project action
    // before carrying the project into the next chat.
    const nativeButton = getNativeSidebarNewChatButton(projectName);
    return normalizeText(nativeButton?.getAttribute('aria-label')) === 'Start new chat in ' + projectName
      ? projectName
      : '';
  }

  function currentProjectName() {
    const directContext = normalizeText(window.__CODEX_PLUS_PROJECT_WINDOW_CONTEXT?.name);
    if (directContext) return directContext;

    // The live composer is authoritative after the user chooses a project.
    // Synthetic sidebar rows can remain active while a blank/new chat is
    // being composed, so consulting them first would restore the old project
    // over the user's current selection.
    const currentButton = findCurrentProjectButton();
    const selectedName = readProjectButtonName(currentButton);
    if (selectedName) return selectedName;

    // Tasks also appear in their project section. When the active thread was
    // opened from its ordinary project row, use the synthetic task catalog to
    // recover that same project's label for the persistent composer row.
    const conversationId = normalizeText(currentComposerConversationId(findComposerRoot()))
      .replace(/^(?:local|remote):/i, '');
    if (conversationId) {
      const matchingProjectTask = Array.from(document.querySelectorAll(
        '[data-codex-plus-sidebar-synthetic-row="threads"][data-codex-plus-thread-project-title]'
      )).find((row) => {
        const rowId = normalizeText(
          row.getAttribute('data-codex-plus-thread-id')
          || row.getAttribute('data-app-action-sidebar-thread-id')
        ).replace(/^(?:local|remote):/i, '');
        return rowId === conversationId;
      });
      const projectTitle = normalizeText(matchingProjectTask?.getAttribute('data-codex-plus-thread-project-title'));
      if (projectTitle) return projectTitle;
    }

    // A blank composer is the source of truth for the new chat.  The active
    // sidebar row can still point at the previous task/project while native
    // navigation is settling, so never fall through to that stale context
    // when the live composer has not mounted a selected project yet.
    if (isBlankComposer()) return '';

    const activeSyntheticThread = document.querySelector('[data-codex-plus-sidebar-synthetic-row="threads"][data-app-action-sidebar-thread-active="true"]');
    if (activeSyntheticThread) {
      const activeProjectName = normalizeText(activeSyntheticThread.getAttribute('data-codex-plus-thread-project-title'));
      if (activeProjectName) return activeProjectName;
      if (normalizeText(activeSyntheticThread.getAttribute('data-codex-plus-source-list-label')) === 'Tasks') return '';
    }

    if (findProjectChooserButton()) return '';

    if (selectedThreadProjectKnown && selectedThreadIsTask) return '';
    if (selectedThreadProjectKnown) return selectedThreadProjectName;

    const sidebarProject = currentSidebarProjectName();
    if (sidebarProject) return sidebarProject;

    return '';
  }

  function syncPersistentProjectLabels() {
    const projectName = normalizeText(currentProjectName());
    const taskMode = isTaskUtilityContext();
    const label = projectName || (taskMode ? 'Task' : 'Choose project');
    for (const button of document.querySelectorAll(PROJECT_BUTTON_SELECTOR)) {
      if (!button.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']')) continue;
      const value = button.querySelector('[data-tooltip-overflow-target]') || button.querySelector('._dropdownLabelValueContent_2l838_2');
      const labelNode = value || button;
      if (labelNode.textContent !== label) labelNode.textContent = label;
      const ariaLabel = projectName ? 'Change project: ' + projectName : (taskMode ? 'Task' : 'Choose project');
      if (button.getAttribute('aria-label') !== ariaLabel) button.setAttribute('aria-label', ariaLabel);
    }
  }

  function rememberSyntheticThreadProject(event) {
    const row = event.target instanceof Element
      ? event.target.closest('[data-codex-plus-sidebar-synthetic-row="threads"][data-codex-plus-thread-project-title]')
      : null;
    if (!row) return;
    const projectName = normalizeText(row.getAttribute('data-codex-plus-thread-project-title'));
    selectedThreadProjectKnown = true;
    selectedThreadProjectName = projectName;
    selectedThreadIsTask = !projectName;
    if (projectName) {
      window.setTimeout(() => selectComposerProject(projectName), 120);
    } else {
      window.setTimeout(clearComposerProject, 120);
    }
    window.setTimeout(syncPersistentProjectLabels, 120);
  }

  function syncSelectedThreadFromDom() {
    if (isBlankComposer()) return;
    const row = document.querySelector('[data-codex-plus-sidebar-synthetic-row="threads"][data-app-action-sidebar-thread-active="true"]');
    if (!row) return;
    const projectName = normalizeText(row.getAttribute('data-codex-plus-thread-project-title'));
    const isTask = !projectName && normalizeText(row.getAttribute('data-codex-plus-source-list-label')) === 'Tasks';
    const currentButton = findCurrentProjectButton();
    const currentName = readProjectButtonName(currentButton);
    const needsProjectSelection = Boolean(projectName && (!currentButton || currentName !== projectName));
    const threadStateUnchanged = selectedThreadProjectKnown
      && selectedThreadIsTask === isTask
      && selectedThreadProjectName === projectName;
    if (threadStateUnchanged && !needsProjectSelection) return;
    selectedThreadProjectKnown = true;
    selectedThreadIsTask = isTask;
    selectedThreadProjectName = projectName;
    syncPersistentProjectLabels();
    if (projectName && needsProjectSelection) {
      window.setTimeout(() => selectComposerProject(projectName), 120);
    } else if (isTask && !currentButton) {
      window.setTimeout(clearComposerProject, 120);
    }
  }

  function selectComposerProject(projectName) {
    const target = normalizeText(projectName);
    // Existing threads can render the composer in its blank/Choose project
    // state even though the active sidebar thread already has a project.
    // In that state there is no current-project button, so open the chooser
    // itself and select the matching project option.
    if (!target || projectSelectionInFlight === target) return;
    const button = findCurrentProjectButton() || findProjectChooserButton();
    if (!button || readProjectButtonName(button) === target) return;
    projectSelectionInFlight = target;
    button.click();
    const chooseProjectOption = () => {
      const option = Array.from(document.querySelectorAll(PROJECT_OPTION_SELECTOR)).find((candidate) => {
        return isVisibleElement(candidate)
          && normalizeText((candidate.textContent || '').split('\n')[0]) === target;
      });
      if (option) {
        activateProjectOption(option);
        projectSelectionInFlight = '';
        window.setTimeout(syncPersistentProjectLabels, 120);
        return;
      }
      if (projectSelectionInFlight !== target) return;
      if (Date.now() < chooseProjectOption.expiresAt) {
        window.setTimeout(chooseProjectOption, 100);
      } else {
        projectSelectionInFlight = '';
      }
    };
    chooseProjectOption.expiresAt = Date.now() + 2000;
    window.setTimeout(chooseProjectOption, 80);
  }

  function clearComposerProject() {
    const button = findCurrentProjectButton();
    if (!button || readProjectButtonName(button) === '') return;
    button.click();
    window.setTimeout(() => {
      const clear = document.querySelector('[data-clear-project-button], button[aria-label="Don\'t work in a project"]');
      clear?.click();
      window.setTimeout(syncPersistentProjectLabels, 120);
    }, 80);
  }

  function getSplitController() {
    const selector = window.__CODEX_PLUS_SPLIT_MODEL_EFFORT_SELECTOR;
    return selector?.getLiveController?.()
      || selector?.getController?.(document.querySelector('[data-codex-intelligence-trigger="true"]'))
      || null;
  }

  function getVisibleModels(controller) {
    return (controller?.models || []).filter((model) => !model.hidden);
  }

  function getEfforts(model) {
    return (model && Array.isArray(model.supportedReasoningEfforts) ? model.supportedReasoningEfforts : [])
      .map((entry) => typeof entry === 'string' ? entry : entry.reasoningEffort)
      .filter(Boolean);
  }

  function findModel(controller, modelName) {
    const target = normalizeText(modelName);
    if (!target) return null;
    return getVisibleModels(controller).find((candidate) => {
      return [
        candidate.model,
        candidate.id,
        candidate.displayName
      ].map(normalizeText).some((value) => value === target);
    }) || null;
  }

  function captureCurrentChatContext() {
    const controller = getSplitController();
    const selectedModel = controller ? findModel(controller, controller.model) : null;
    const model = normalizeText(controller?.model || selectedModel?.model || selectedModel?.id);
    const reasoningEffort = normalizeText(controller?.reasoningEffort || selectedModel?.defaultReasoningEffort || '');
    // A blank composer uses its live project selection. An existing thread
    // can hide that control, leaving the visible persistent bar as its project
    // label. Never infer the new chat's project from a stale sidebar row.
    const projectName = normalizeText(window.__CODEX_PLUS_PROJECT_WINDOW_CONTEXT?.name
      || currentComposerProjectName()
      || currentExistingThreadProjectName());
    const sidePanelOpen = isToggleOpen(findVisibleButtonByLabel('Toggle side panel'));
    const browserUrlInput = findBrowserUrlInput();
    const browserTabButton = findBrowserTabButton();
    const browserOptionsButton = findVisibleButtonByLabel('Browser options');
    const browserWebview = findBrowserWebview();
    const browserPanelOpen = Boolean(browserUrlInput || browserTabButton || browserOptionsButton || isBrowserWebviewOpen(browserWebview));
    const browserSrc = browserPanelOpen ? readBrowserUrl() : '';
    if (!projectName && !model && !reasoningEffort && !sidePanelOpen && !browserPanelOpen && !browserSrc) return null;

    const createdAt = Date.now();
    return {
      projectName,
      model,
      reasoningEffort,
      sidePanelOpen,
      browserPanelOpen,
      browserSrc,
      createdAt,
      expiresAt: createdAt + RESTORE_TIMEOUT_MS,
      projectMatchedAt: 0,
      projectMenuOpenedAt: 0,
      projectSelectionAttemptedAt: 0,
      sidePanelToggleAttemptedAt: 0,
      browserPanelToggleAttemptedAt: 0,
      browserSrcAttemptedAt: 0,
      modelSelectionAttemptedAt: 0,
      effortSelectionAttemptedAt: 0
    };
  }

  function setPendingContext(context) {
    window.__CODEX_PLUS_NEW_CHAT_BUTTON_PENDING_CONTEXT = context || null;
    try {
      if (context) sessionStorage.setItem(PENDING_CONTEXT_STORAGE_KEY, JSON.stringify(context));
      else sessionStorage.removeItem(PENDING_CONTEXT_STORAGE_KEY);
    } catch {
    }
  }

  function readPendingContext() {
    if (window.__CODEX_PLUS_NEW_CHAT_BUTTON_PENDING_CONTEXT) {
      return window.__CODEX_PLUS_NEW_CHAT_BUTTON_PENDING_CONTEXT;
    }
    try {
      const stored = sessionStorage.getItem(PENDING_CONTEXT_STORAGE_KEY);
      if (!stored) return null;
      const context = JSON.parse(stored);
      window.__CODEX_PLUS_NEW_CHAT_BUTTON_PENDING_CONTEXT = context;
      return context;
    } catch {
      return null;
    }
  }

  function clearPendingContext() {
    setSilentProjectRestore(false);
    setPendingContext(null);
  }

  function cancelPendingProjectRestoreForUser() {
    const pending = readPendingContext();
    if (!pending || !normalizeText(pending.projectName)) return;

    // The saved project belongs to the chat that was just copied into the
    // blank composer. Once the user opens the live project control, their
    // choice becomes authoritative and the restore loop must stop fighting it.
    pending.projectName = '';
    pending.projectMatchedAt = 0;
    pending.projectMenuOpenedAt = 0;
    pending.projectSelectionAttemptedAt = 0;
    projectSelectionInFlight = '';
    setSilentProjectRestore(false);
    setPendingContext(pending);
  }

  function handleUserProjectSelectionIntent(event) {
    // Programmatic restoration uses untrusted DOM events. Only a trusted user
    // gesture can override the project captured before New chat navigation.
    if (event?.isTrusted === false) return;
    const target = event?.target instanceof Element ? event.target : null;
    const button = target?.closest(PROJECT_BUTTON_SELECTOR);
    if (!button
      || button.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']')
      || !isVisibleElement(button)
      || getComputedStyle(button).pointerEvents === 'none') return;
    cancelPendingProjectRestoreForUser();
  }

  function getProjectOption(projectName) {
    const target = normalizeText(projectName);
    if (!target) return null;
    return Array.from(document.querySelectorAll(PROJECT_OPTION_SELECTOR))
      .find((item) => {
        if (!isVisibleElement(item)) return false;
        // innerText is layout-aware and becomes empty while the chooser is
        // intentionally hidden. textContent remains stable for this silent
        // selection path.
        const firstLine = normalizeText((item.textContent || item.innerText || '').split('\n')[0]);
        return firstLine === target;
      })
      || null;
  }

  function activateProjectOption(option) {
    if (!isElement(option)) return false;
    // React's command-menu handler is attached above the option. Dispatch a
    // bubbling mouse event so the native selection state is updated; calling
    // HTMLElement.click() alone is not reliable after repeated new-chat
    // remounts when the option was created by a fresh portal.
    return option.dispatchEvent(new MouseEvent('click', {
      bubbles: true,
      cancelable: true,
      view: window
    }));
  }

  function restoreProjectSelection(pending, now) {
    const targetProjectName = normalizeText(pending?.projectName);
    if (!targetProjectName) return false;
    // During native new-chat navigation the old composer can disappear
    // before the new one mounts.  currentProjectName() intentionally has
    // sidebar fallbacks for existing threads, but those fallbacks are stale
    // while restoring a new chat.  Only the live composer selection can prove
    // that the requested project was restored.
    const currentName = currentComposerProjectName();
    if (currentName === targetProjectName) {
      if (!pending.projectMatchedAt) pending.projectMatchedAt = now;
      setSilentProjectRestore(false);
      if (now - pending.projectMatchedAt < PROJECT_CONFIRMATION_STABLE_MS) return true;
      return false;
    }
    pending.projectMatchedAt = 0;

    // Codex's project-scoped action selects the project itself. Give its new
    // composer time to mount before trying to repair a missing selection.
    if (pending.projectScopedNewChat
      && now - Number(pending.createdAt || 0) < PROJECT_SCOPED_NAVIGATION_GRACE_MS) return true;

    const option = getProjectOption(targetProjectName);
    if (option) {
      if (!pending.projectSelectionAttemptedAt || now - pending.projectSelectionAttemptedAt >= 1000) {
        pending.projectSelectionAttemptedAt = now;
        pending.projectMenuOpenedAt = 0;
        activateProjectOption(option);
      }
      return true;
    }

    if (pending.projectSelectionAttemptedAt && now - pending.projectSelectionAttemptedAt < 1000) return true;

    const chooser = findProjectChooserButton();
    if (chooser && (!pending.projectMenuOpenedAt || now - pending.projectMenuOpenedAt >= 2000)) {
      // The renderer only exposes the project selection callback after the
      // chooser has mounted its options. Keep that internal mount invisible
      // so starting a new chat never flashes a project menu to the user.
      setSilentProjectRestore(true);
      pending.projectMenuOpenedAt = now;
      chooser.click();
    }
    if (pending.projectMenuOpenedAt && now - pending.projectMenuOpenedAt >= RESTORE_TIMEOUT_MS) {
      setSilentProjectRestore(false);
    }
    return true;
  }

  function restoreModelSelection(pending, now) {
    const targetModelName = normalizeText(pending?.model);
    const targetEffort = normalizeText(pending?.reasoningEffort);
    if (!targetModelName && !targetEffort) {
      return false;
    }

    const controller = getSplitController();
    if (!controller) return true;

    const currentModelName = normalizeText(controller.model);
    const currentEffort = normalizeText(controller.reasoningEffort);

    if (!targetModelName) {
      if (targetEffort && !controller.reasoningEffortDisabled && currentEffort !== targetEffort) {
        if (pending.effortSelectionAttemptedAt && now - pending.effortSelectionAttemptedAt < 1000) return true;
        pending.effortSelectionAttemptedAt = now;
        controller.onSelectReasoningEffort(targetEffort);
        return true;
      }
      return false;
    }

    const selectedModel = findModel(controller, targetModelName);
    if (!selectedModel) return true;

    const selectedModelName = normalizeText(selectedModel.model || selectedModel.id);
    const modelMatches = currentModelName === selectedModelName;
    const effortMatches = !targetEffort || currentEffort === targetEffort;
    if (modelMatches && effortMatches) {
      return false;
    }

    if (modelMatches) {
      if (targetEffort && !controller.reasoningEffortDisabled && currentEffort !== targetEffort) {
        if (pending.effortSelectionAttemptedAt && now - pending.effortSelectionAttemptedAt < 1000) return true;
        pending.effortSelectionAttemptedAt = now;
        controller.onSelectReasoningEffort(targetEffort);
      }
      return true;
    }

    if (pending.modelSelectionAttemptedAt && now - pending.modelSelectionAttemptedAt < 1000) return true;
    const efforts = getEfforts(selectedModel);
    const nextEffort = targetEffort && efforts.includes(targetEffort)
      ? targetEffort
      : (selectedModel.defaultReasoningEffort || efforts[0] || targetEffort || '');
    pending.modelSelectionAttemptedAt = now;
    controller.onSelectModel(selectedModel.model || selectedModel.id, nextEffort);
    return true;
  }

  function restoreSidePanelState(pending, now) {
    if (!pending?.sidePanelOpen) return false;
    const sidePanelButton = findVisibleButtonByLabel('Toggle side panel');
    if (!sidePanelButton) return true;
    if (isToggleOpen(sidePanelButton)) return false;
    if (pending.sidePanelToggleAttemptedAt && now - pending.sidePanelToggleAttemptedAt < 1000) return true;
    pending.sidePanelToggleAttemptedAt = now;
    sidePanelButton.click();
    return true;
  }

  function restoreBrowserPanelState(pending, now) {
    if (!pending?.browserPanelOpen) return false;

    const browserTabButton = findBrowserTabButton();
    const browserUrlInput = findBrowserUrlInput();
    const browserOptionsButton = findVisibleButtonByLabel('Browser options');
    const browserWebview = findBrowserWebview();
    const browserOpen = Boolean(browserUrlInput || browserOptionsButton || isBrowserWebviewOpen(browserWebview));

    if (!browserOpen) {
      if (!browserTabButton) return true;
      if (pending.browserPanelToggleAttemptedAt && now - pending.browserPanelToggleAttemptedAt < 1000) return true;
      pending.browserPanelToggleAttemptedAt = now;
      browserTabButton.click();
      return true;
    }

    const browserSrc = normalizeText(pending.browserSrc);
    if (!browserSrc) return false;

    if (browserUrlInput) {
      const currentValue = normalizeText(browserUrlInput.value || browserUrlInput.getAttribute('value'));
      if (currentValue !== browserSrc) {
        if (pending.browserSrcAttemptedAt && now - pending.browserSrcAttemptedAt < 1000) return true;
        pending.browserSrcAttemptedAt = now;
        const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value')?.set;
        if (setter) {
          setter.call(browserUrlInput, browserSrc);
        } else {
          browserUrlInput.value = browserSrc;
        }
        browserUrlInput.dispatchEvent(new Event('input', { bubbles: true }));
        browserUrlInput.dispatchEvent(new Event('change', { bubbles: true }));
        return true;
      }

      if (!isBrowserWebviewOpen(browserWebview)) {
        if (pending.browserPanelToggleAttemptedAt && now - pending.browserPanelToggleAttemptedAt < 1000) return true;
        pending.browserPanelToggleAttemptedAt = now;
        pressBrowserAddressEnter(browserUrlInput);
        return true;
      }
    }

    if (!browserWebview) return false;

    const currentSrc = readBrowserWebviewSrc(browserWebview);
    if (currentSrc === browserSrc) return false;
    if (pending.browserSrcAttemptedAt && now - pending.browserSrcAttemptedAt < 1000) return true;
    pending.browserSrcAttemptedAt = now;
    browserWebview.setAttribute('src', browserSrc);
    return true;
  }

  function isPendingNewChatContextSatisfied(pending) {
    const targetProjectName = normalizeText(pending?.projectName);
    if (targetProjectName) {
      if (currentComposerProjectName() !== targetProjectName) return false;
      if (!pending.projectMatchedAt || Date.now() - pending.projectMatchedAt < PROJECT_CONFIRMATION_STABLE_MS) return false;
    }

    const targetModelName = normalizeText(pending?.model);
    const targetEffort = normalizeText(pending?.reasoningEffort);
    if (targetModelName || targetEffort) {
      const controller = getSplitController();
      if (!controller) return false;

      if (targetModelName) {
        const selectedModel = findModel(controller, targetModelName);
        if (!selectedModel) return false;

        const selectedModelName = normalizeText(selectedModel.model || selectedModel.id);
        if (normalizeText(controller.model) !== selectedModelName) return false;
      }

      if (targetEffort && normalizeText(controller.reasoningEffort) !== targetEffort) return false;
    }

    if (pending?.sidePanelOpen) {
      if (!isToggleOpen(findVisibleButtonByLabel('Toggle side panel'))) return false;
    }

    if (pending?.browserPanelOpen) {
      const browserUrlInput = findBrowserUrlInput();
      const browserTabButton = findBrowserTabButton();
      const browserOptionsButton = findVisibleButtonByLabel('Browser options');
      const browserWebview = findBrowserWebview();
      if (!(browserUrlInput || browserTabButton || browserOptionsButton || isBrowserWebviewOpen(browserWebview))) return false;

      const browserSrc = normalizeText(pending?.browserSrc);
      if (browserSrc) {
        const currentBrowserSrc = browserUrlInput
          ? normalizeText(browserUrlInput.value || browserUrlInput.getAttribute('value'))
          : readBrowserWebviewSrc(browserWebview);
        if (currentBrowserSrc !== browserSrc) return false;
        if (browserUrlInput && !isBrowserWebviewOpen(browserWebview)) return false;
      }
    }

    return true;
  }

  function restorePendingNewChatContext() {
    const pending = readPendingContext();
    if (!pending) return false;
    if (Date.now() > Number(pending.expiresAt || 0)) {
      clearPendingContext();
      return false;
    }

    const now = Date.now();
    let restoring = false;
    const targetProjectName = normalizeText(pending.projectName);
    if (restoreSidePanelState(pending, now)) restoring = true;
    if (restoreBrowserPanelState(pending, now)) restoring = true;
    if (restoreModelSelection(pending, now)) restoring = true;

    // Model/effort restoration can remount the composer and clear its
    // project control.  Restore the project last so the final native render
    // is the one that owns the requested project selection.
    if (targetProjectName) {
      if (restoreProjectSelection(pending, now)) restoring = true;
    }

    if (restoring) return true;

    if (isPendingNewChatContextSatisfied(pending)) {
      clearPendingContext();
      return false;
    }

    return true;
  }

  function triggerNewChat() {
    const context = captureCurrentChatContext();
    // A project-selected composer must use Codex's project-scoped new-chat
    // action. The global sidebar action creates a projectless Task first and
    // makes project restoration depend on a later renderer remount.
    const nativeButton = getNativeSidebarNewChatButton(context?.projectName);
    if (!nativeButton) return false;
    if (context) {
      context.projectScopedNewChat = Boolean(context.projectName
        && normalizeText(nativeButton.getAttribute('aria-label')) === 'Start new chat in ' + context.projectName);
      setPendingContext(context);
    } else {
      clearPendingContext();
    }

    nativeButton.click();
    window.setTimeout(restorePendingNewChatContext, 0);
    window.setTimeout(restorePendingNewChatContext, 120);
    window.setTimeout(restorePendingNewChatContext, 400);
    return true;
  }

  function triggerCommitOrPush() {
    const nativeButton = findVisibleCommitPushButton();
    if (nativeButton) {
      if (!isCommitPushButtonAvailable(nativeButton)) return false;
      nativeButton.click();
      return true;
    }

    const panelToggle = findVisibleButtonByLabel('Toggle bottom panel');
    if (!panelToggle) return false;
    if (!isToggleOpen(panelToggle)) panelToggle.click();
    clickCommitPushButtonWhenReady();
    return true;
  }

  function hideNativeComposerNewChatButton(row) {
    const nativeButton = row.querySelector('button[aria-label="New chat"]:not([' + BUTTON_ATTR + '])');
    if (!nativeButton) return;
    nativeButton.hidden = true;
    nativeButton.setAttribute('aria-hidden', 'true');
  }

  function placeNewChatButton(row, button) {
    const anchor = findComposerUtilityBarAnchor(row);
    if (!anchor) {
      row.appendChild(button);
      return;
    }

    if (anchor.nextElementSibling === button) return;
    row.insertBefore(button, anchor.nextSibling);
  }

  function placeCommitPushButton(row, button) {
    button.style.marginInlineStart = 'auto';
    const newChatButton = row.querySelector('button[' + BUTTON_ATTR + ']');
    if (newChatButton) {
      if (newChatButton.nextElementSibling !== button) {
        row.insertBefore(button, newChatButton.nextSibling);
      }
      return;
    }

    const anchor = findComposerUtilityBarAnchor(row);
    if (!anchor) {
      row.appendChild(button);
      return;
    }

    if (anchor.nextElementSibling !== button) row.insertBefore(button, anchor.nextSibling);
  }

  function installCommitPushButton(row, projectName) {
    const existingButton = row.querySelector('button[' + COMMIT_PUSH_BUTTON_ATTR + ']');
    if (!normalizeText(projectName)) {
      existingButton?.remove();
      return;
    }

    if (existingButton) {
      placeCommitPushButton(row, existingButton);
      return;
    }

    const button = document.createElement('button');
    button.type = 'button';
    button.setAttribute(COMMIT_PUSH_BUTTON_ATTR, 'true');
    button.setAttribute('aria-label', COMMIT_PUSH_LABEL);
    button.title = COMMIT_PUSH_LABEL;
    button.className = 'no-drag rounded-md border border-transparent px-2.5 py-1 text-base font-normal leading-none outline-none transition-colors text-token-text-primary hover:bg-token-foreground/5 hover:text-token-foreground focus-visible:bg-token-foreground/5 focus-visible:text-token-foreground disabled:cursor-not-allowed disabled:opacity-40 disabled:text-token-text-secondary flex items-center gap-2 whitespace-nowrap';
    button.style.marginInlineStart = 'auto';

    const icon = createCommitPushIcon();
    if (icon) button.appendChild(icon);

    const label = document.createElement('span');
    label.textContent = COMMIT_PUSH_LABEL;
    button.appendChild(label);

    button.addEventListener('click', (event) => {
      event.preventDefault();
      event.stopPropagation();
      triggerCommitOrPush();
    });

    placeCommitPushButton(row, button);
  }

  function install() {
    syncSelectedThreadFromDom();
    const root = findComposerRoot();
    if (!root) return;
    // Resolve layout-dependent state before changing composer geometry.
    const projectName = currentProjectName();
    const taskMode = isTaskUtilityContext();

    ensureHomeComposerDock(root);
    styleFlatComposerSurface(root);

    const accessRow = findComposerAccessRow();
    if (accessRow) {
      hideNativeComposerNewChatButton(accessRow);
    }

    const row = findComposerUtilityBarRow(root);
    if (!row) {
      installPersistentComposerUtilityBar(root, taskMode);
      syncCommitPushAvailability();
      return;
    }

    // The native utility row can mount a moment after the composer root and
    // can also be replaced while its controls finish hydrating. Reapply the
    // shared geometry after locating the live row so a late mount cannot leave
    // the blank-chat composer on the compact native treatment.
    styleNativeUtilityBar(root);

    const existingButton = row.querySelector('[' + BUTTON_ATTR + ']');
    if (existingButton) {
      placeNewChatButton(row, existingButton);
      installCommitPushButton(row, projectName);
      applyTaskUtilityBarMode(row, taskMode);
      syncCommitPushAvailability();
      installPersistentComposerUtilityBar(root, taskMode);
      return;
    }

    const button = document.createElement('button');
    button.type = 'button';
    button.setAttribute(BUTTON_ATTR, 'true');
    button.setAttribute('aria-label', 'New chat');
    button.title = 'Start a new chat';
    button.className = 'no-drag rounded-md border border-transparent px-2.5 py-1 text-base font-normal leading-none outline-none transition-colors text-token-text-primary hover:bg-token-foreground/5 hover:text-token-foreground focus-visible:bg-token-foreground/5 focus-visible:text-token-foreground flex items-center gap-2 whitespace-nowrap';
    button.setAttribute('dir', 'ltr');
    button.style.direction = 'ltr';
    button.style.unicodeBidi = 'isolate';

    const icon = createNewChatIcon();
    if (icon) {
      icon.setAttribute('aria-hidden', 'true');
      button.appendChild(icon);
    }

    const label = document.createElement('span');
    label.textContent = 'New chat';
    button.appendChild(label);

    button.addEventListener('click', (event) => {
      event.preventDefault();
      event.stopPropagation();
      triggerNewChat();
    });

    placeNewChatButton(row, button);
    installCommitPushButton(row, projectName);
    applyTaskUtilityBarMode(row, taskMode);
    syncCommitPushAvailability();
    installPersistentComposerUtilityBar(root, taskMode);
  }

  let installPending = false;
  const COMPOSER_SURFACE_SELECTOR = [
    COMPOSER_ROOT_SELECTOR,
    COMPOSER_ACCESS_CELL_SELECTOR,
    '[' + BUTTON_ATTR + ']',
    '[' + COMMIT_PUSH_BUTTON_ATTR + ']',
    NATIVE_NEW_CHAT_SELECTOR,
    PROJECT_OPTION_SELECTOR,
    '[data-app-action-sidebar-thread-active="true"]'
  ].join(',');

  function mutationTouchesComposerSurface(record) {
    const target = record.target instanceof Element ? record.target : record.target?.parentElement;
    // Typing and ProseMirror decorations do not change the utility controls.
    if (target?.closest(COMPOSER_EDITOR_SELECTOR)) return false;
    if (target?.matches(COMPOSER_SURFACE_SELECTOR) || target?.closest(COMPOSER_SURFACE_SELECTOR)) return true;
    return [...Array.from(record.addedNodes || []), ...Array.from(record.removedNodes || [])].some((node) => (
      node instanceof Element && (node.matches(COMPOSER_SURFACE_SELECTOR) || Boolean(node.querySelector(COMPOSER_SURFACE_SELECTOR)))
    ));
  }

  const observeComposerSurface = () => composerSurfaceObserver.observe(document.documentElement, { childList: true, subtree: true });
  const reconcileComposerSurface = () => {
    // Do not schedule ourselves again because a Plus label or button moved.
    composerSurfaceObserver.disconnect();
    try {
      install();
      restorePendingNewChatContext();
    } finally {
      observeComposerSurface();
    }
  };
  const schedule = (records) => {
    if (records && !records.some(mutationTouchesComposerSurface)) return;
    if (installPending) return;
    installPending = true;
    window.setTimeout(() => {
      installPending = false;
      // A native new-chat navigation can mount the chooser options in a
      // later mutation pass. Retry from that pass as well as the interval so
      // silent project restoration runs as soon as the option exists.
      reconcileComposerSurface();
    }, 80);
  };

  install();
  restorePendingNewChatContext();
  window.__CODEX_PLUS_NEW_CHAT_BUTTON = true;
  for (const eventType of ['pointerdown', 'click', 'keydown']) {
    document.addEventListener(eventType, handleUserProjectSelectionIntent, true);
  }
  document.addEventListener('click', rememberSyntheticThreadProject, true);
  const composerSurfaceObserver = new MutationObserver(schedule);
  observeComposerSurface();
  window.setInterval(reconcileComposerSurface, 5000);
  window.setInterval(restorePendingNewChatContext, RESTORE_POLL_INTERVAL_MS);
})();
'@
}
