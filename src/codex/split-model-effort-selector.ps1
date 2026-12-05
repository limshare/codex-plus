function Get-CodexSplitModelEffortSelectorPayload {
    @'
(function () {
  const existing = window.__CODEX_PLUS_SPLIT_MODEL_EFFORT_SELECTOR;
  if (existing && typeof existing.apply === 'function') return;

  const HOST_ATTR = 'data-codex-plus-split-model-effort-selector';
  const STYLE_ATTR = 'data-codex-plus-split-model-effort-style';
  const NATIVE_HIDDEN_ATTR = 'data-codex-plus-native-selector-hidden';
  const NATIVE_TRIGGER_SELECTOR = '[data-codex-intelligence-trigger="true"],button[data-composer-navigation-target="reasoning"]';
  const DRAFT_SELECTION_KEY = 'codex-plus-thread-model-drafts-v1';
  let draftSelections = {};
  try { draftSelections = JSON.parse(sessionStorage.getItem(DRAFT_SELECTION_KEY) || '{}') || {}; } catch {}
  const applyingDrafts = new Set();
  const attemptedDrafts = new WeakSet();

  function saveDraftSelections() {
    try { sessionStorage.setItem(DRAFT_SELECTION_KEY, JSON.stringify(draftSelections)); } catch {}
  }
  const EFFORT_LABELS = {
    low: 'Light',
    medium: 'Medium',
    high: 'High',
    xhigh: 'Extra High',
    ultra: 'Ultra'
  };
  const SELECT_CLASSES = [
    'border-token-border',
    'no-drag',
    'cursor-interaction',
    'border',
    'whitespace-nowrap',
    'select-none',
    'focus:outline-none',
    'disabled:cursor-not-allowed',
    'disabled:opacity-40',
    'rounded-full',
    'text-token-text-tertiary',
    'enabled:hover:bg-token-list-hover-background',
    'focus:bg-token-list-hover-background',
    'border-transparent',
    'h-token-button-composer',
    'text-sm',
    'leading-[18px]',
    'min-w-0'
  ].join(' ');
  const CHEVRON = '<svg width="16" height="16" viewBox="0 0 16 16" fill="currentColor" xmlns="http://www.w3.org/2000/svg" aria-hidden="true" class="cp-split-selector-chevron h-3.5 w-3.5 shrink-0 text-token-text-tertiary"><path d="M12.1338 5.94433C12.3919 5.77382 12.7434 5.80202 12.9707 6.02929C13.1979 6.25656 13.2261 6.60807 13.0556 6.8662L12.9707 6.9707L8.47067 11.4707C8.21097 11.7304 7.78896 11.7304 7.52926 11.4707L3.02926 6.9707L2.9443 6.8662C2.77379 6.60807 2.80199 6.25656 3.02926 6.02929C3.25653 5.80202 3.60804 5.77382 3.86617 5.94433L3.97067 6.02929L7.99996 10.0586L12.0293 6.02929L12.1338 5.94433Z"></path></svg>';
  const LIGHTNING_EMPTY = '<svg width="16" height="16" viewBox="0 0 16 16" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M9.271 1.75 3.5 8.5h3.75l-.521 5.75L12.5 7.5H8.75l.521-5.75Z" stroke="currentColor" stroke-width="1.25" stroke-linejoin="round"></path></svg>';
  const LIGHTNING_FULL = '<svg width="16" height="16" viewBox="0 0 16 16" fill="currentColor" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M9.271 1.75 3.5 8.5h3.75l-.521 5.75L12.5 7.5H8.75l.521-5.75Z" fill="currentColor" stroke="#facc15" stroke-width="1.35" stroke-linejoin="round" paint-order="stroke"></path></svg>';

  let host = null;
  let pending = false;
  let destroyed = false;
  let syncInterval = null;
  let hiddenNativeTrigger = null;
  let hiddenNativeTriggerState = null;
  let activeNativeTrigger = null;
  let modelMenu = null;
  let effortMenu = null;
  let selectorRecoveryTimer = null;
  let selectorRecoveryInterval = null;
  let selectorRecoveryDeadline = 0;
  const SELECTOR_RECOVERY_GRACE_MS = 700;
  const SELECTOR_RECOVERY_POLL_MS = 120;
  const SELECTOR_RECOVERY_WINDOW_MS = 2000;

  function modelLabel(model) {
    return String(model.displayName || model.model || model.id || 'Model')
      .replace(/^GPT-/i, '')
      .replace(/-Mini$/i, ' Mini')
      .replace(/-(Sol|Terra|Luna)$/i, ' $1');
  }

  function effortLabel(effort) {
    return EFFORT_LABELS[effort] || String(effort || '').replace(/^./, (value) => value.toUpperCase());
  }

  function serviceTierLabel(option) {
    const label = option && option.label;
    return typeof label === 'string' ? label : (label && label.defaultMessage) || (option && option.value ? 'Fast' : 'Standard');
  }

  function serviceTierDescription(option) {
    const description = option && option.description;
    return typeof description === 'string'
      ? description
      : (description && description.defaultMessage) || serviceTierLabel(option);
  }

  function getServiceTiers(controller) {
    return (Array.isArray(controller.serviceTierOptions) ? controller.serviceTierOptions : [])
      .map((option) => ({
        ...option,
        nativeValue: option.value == null ? null : option.value,
        label: serviceTierLabel(option),
        description: serviceTierDescription(option),
        iconKind: option.iconKind || (option.value == null ? 'empty' : 'full')
      }));
  }

  function getController(nativeTrigger) {
    if (!nativeTrigger) return null;
    const fiberKey = Object.keys(nativeTrigger).find((key) => key.startsWith('__reactFiber$'));
    let fiber = fiberKey ? nativeTrigger[fiberKey] : null;
    let nativeController = null;
    let draftController = null;
    for (let depth = 0; fiber && depth < 60; depth += 1, fiber = fiber.return) {
      const props = fiber.memoizedProps || {};
      if (
        Array.isArray(props.models) &&
        typeof props.onSelectModel === 'function' &&
        Array.isArray(props.powerSelections)
      ) {
        nativeController = props;
      }
      // A locked thread has a native loading button even though its catalog
      // and current selection are already available. Read the compiler cache
      // by object shape, without depending on minified names or cache offsets.
      const id = props.conversationId;
      if (!id || draftController) continue;
      const values = fiber.updateQueue?.memoCache?.data?.flat() || [];
      const selection = values.find(value => value?.modelSettings
        && typeof value.setModelAndReasoningEffortForNextTurn === 'function');
      const models = values.find(value => Array.isArray(value) && value.length
        && value.every(model => typeof model?.model === 'string' && Array.isArray(model.supportedReasoningEfforts)));
      if (!selection || !models) continue;
      const settings = selection.modelSettings;
      const draft = draftSelections[id];
      if (draft && !settings.isLoading && !applyingDrafts.has(id) && !attemptedDrafts.has(draft)) {
        applyingDrafts.add(id);
        attemptedDrafts.add(draft);
        Promise.resolve().then(() => selection.setModelAndReasoningEffortForNextTurn(draft.model, draft.reasoningEffort))
          .then(result => {
            if (result !== false && draftSelections[id] === draft) {
              delete draftSelections[id];
              saveDraftSelections();
            }
          }).catch(() => {}).finally(() => { applyingDrafts.delete(id); schedule(); });
      }
      draftController = {
        conversationId: id, models, model: draft?.model || settings.model,
        reasoningEffort: draft?.reasoningEffort || settings.reasoningEffort,
        powerSelections: [], draftOnly: Boolean(settings.isLoading),
        onSelectModel(model, reasoningEffort) {
          // Keep locked-thread choices local. The native next-turn setter is
          // used only after resume; never fall back to global model defaults.
          draftSelections[id] = { model, reasoningEffort };
          saveDraftSelections();
          schedule();
        }
      };
    }
    return draftController && (draftController.draftOnly || draftSelections[draftController.conversationId])
      ? draftController : (nativeController || draftController);
  }

  function getLiveSelector() {
    const entries = [];
    for (const nativeTrigger of document.querySelectorAll(NATIVE_TRIGGER_SELECTOR)) {
      const controller = getController(nativeTrigger);
      if (controller) entries.push({ nativeTrigger, controller });
    }
    if (entries.length === 0) return null;

    const visibleEntries = entries.filter(({ nativeTrigger }) => {
      const rect = nativeTrigger.getBoundingClientRect();
      return !nativeTrigger.hasAttribute(NATIVE_HIDDEN_ATTR)
        && !nativeTrigger.hidden
        && getComputedStyle(nativeTrigger).display !== 'none'
        && nativeTrigger.getClientRects().length > 0
        && rect.width > 0
        && rect.height > 0;
    });

    const isOpenSurface = (surface) => {
      if (!surface || surface.hidden || surface.getAttribute('aria-hidden') === 'true') return false;
      const styles = getComputedStyle(surface);
      if (styles.display === 'none' || styles.visibility === 'hidden') return false;
      const rect = surface.getBoundingClientRect();
      return rect.width > 0 && rect.height > 0;
    };

    // Sidechat uses an active tabpanel rather than a dialog. Its native
    // trigger may already be hidden by Plus while the main-chat trigger is
    // still visible, so include the trigger currently owned by Plus when the
    // sidechat panel itself is open.
    const sidechatEntry = entries.find(({ nativeTrigger }) => {
      const panel = nativeTrigger.closest('[role="tabpanel"][data-tab-id^="sidechat:"]');
      return isOpenSurface(panel) && (
        !nativeTrigger.hasAttribute(NATIVE_HIDDEN_ATTR)
        || nativeTrigger === hiddenNativeTrigger
      );
    });
    if (sidechatEntry) return sidechatEntry;

    // Sidechat is rendered as a dialog while the original chat remains
    // mounted underneath it. Prefer the dialog's trigger as a unit so the
    // selector cannot alternate between the two React controllers while the
    // dialog is opening or re-rendering.
    const modalEntry = visibleEntries.find(({ nativeTrigger }) => {
      return nativeTrigger.closest('[role="dialog"], [aria-modal="true"]');
    });
    if (modalEntry) return modalEntry;

    // Existing chats can briefly retain a hidden composer while mounting the
    // current one. Prefer a newly mounted trigger in the same toolbar as the
    // currently owned trigger, then fall back to another visible trigger.
    // This keeps a React replacement stable without pinning the selector to a
    // detached or stale composer.
    const currentTrigger = activeNativeTrigger || hiddenNativeTrigger;
    const currentToolbar = currentTrigger?.isConnected
      ? findToolbar(currentTrigger)
      : (host?.isConnected ? host.parentElement : null);
    const sameToolbar = currentToolbar && visibleEntries.find(({ nativeTrigger }) => {
      return findToolbar(nativeTrigger) === currentToolbar;
    });
    if (sameToolbar) return sameToolbar;
    if (visibleEntries.length > 0) return visibleEntries[0];

    // Plus deliberately gives its active native trigger a 0x0 box. Once it
    // owns the only live composer, that trigger must remain selectable while
    // the replacement host is visible. Otherwise each reconciliation treats
    // the selector as missing, restores the native button, and builds Plus's
    // buttons again on the next pass.
    const ownedEntry = entries.find(({ nativeTrigger }) => nativeTrigger === hiddenNativeTrigger);
    if (ownedEntry && host?.isConnected && isOpenSurface(host)) {
      const ownedToolbar = findToolbar(ownedEntry.nativeTrigger);
      if (ownedToolbar && host.parentElement === ownedToolbar) return ownedEntry;
    }

    // During an existing-thread composer remount every remaining trigger can
    // be connected but have no layout box. Do not fall back to one of those
    // stale nodes: doing so alternates ownership between the old and new
    // composer and makes the Plus surface bounce between live and 0x0.
    return null;
  }

  function getLiveController() {
    return getLiveSelector()?.controller || null;
  }

  function getVisibleModels(controller) {
    return (controller.models || []).filter((model) => !model.hidden);
  }

  function getEfforts(model) {
    return (model && Array.isArray(model.supportedReasoningEfforts) ? model.supportedReasoningEfforts : [])
      .map((entry) => typeof entry === 'string' ? entry : entry.reasoningEffort)
      .filter(Boolean);
  }

  function selectModelAndEffort(controller, model, effort) {
    if (!controller || typeof controller.onSelectModel !== 'function') return;
    controller.onSelectModel(model, effort);
  }

  function syncButtonWidth(button, label) {
    if (!button) return;

    const styles = getComputedStyle(button);
    const canvas = document.createElement('canvas');
    const context = canvas.getContext('2d');
    if (!context) return;

    context.font = [styles.fontStyle, styles.fontWeight, styles.fontSize, styles.fontFamily].join(' ');
    const letterSpacing = parseFloat(styles.letterSpacing) || 0;
    const textWidth = context.measureText(label).width + letterSpacing * Math.max(0, label.length - 1);
    const horizontalPadding = parseFloat(styles.paddingInlineStart) + parseFloat(styles.paddingInlineEnd);
    const horizontalBorder = parseFloat(styles.borderInlineStartWidth) + parseFloat(styles.borderInlineEndWidth);
    const width = Math.ceil(textWidth + horizontalPadding + horizontalBorder) + 'px';
    if (button.style.width !== width) button.style.width = width;
  }

  function findComposerDictationGroup(nativeTrigger) {
    const composerRoot = nativeTrigger.closest('[data-codex-composer-root]');
    const dictateButton = composerRoot?.querySelector('button[aria-label="Dictate"]');
    const voiceButton = composerRoot?.querySelector('button[aria-label="Start new voice chat"]');
    if (!composerRoot || !dictateButton || !voiceButton) return null;

    let node = dictateButton.parentElement;
    while (node && node !== composerRoot) {
      const style = getComputedStyle(node);
      if (
        (style.display === 'flex' || style.display === 'inline-flex') &&
        (style.flexDirection === 'row' || style.flexDirection === 'row-reverse') &&
        style.position !== 'absolute' &&
        node.contains(voiceButton)
      ) {
        const dictateSlot = directChildContaining(node, dictateButton);
        const voiceSlot = directChildContaining(node, voiceButton);
        if (dictateSlot && voiceSlot && dictateSlot !== voiceSlot) return node;
      }
      node = node.parentElement;
    }
    return null;
  }

  function findToolbar(nativeTrigger) {
    const dictationGroup = findComposerDictationGroup(nativeTrigger);
    if (dictationGroup) return dictationGroup;

    const composerRoot = nativeTrigger.closest('[data-codex-composer-root]');
    if (composerRoot) {
      let node = nativeTrigger.parentElement;
      let nearestHorizontalRow = null;
      let widestHorizontalRow = null;
      let widestHorizontalRowWidth = 0;
      while (node) {
        const style = getComputedStyle(node);
        if (
          (style.display === 'flex' || style.display === 'inline-flex') &&
          (style.flexDirection === 'row' || style.flexDirection === 'row-reverse') &&
          style.position !== 'absolute'
        ) {
          const width = node.getBoundingClientRect().width;
          if (width > 0) {
            if (!nearestHorizontalRow) nearestHorizontalRow = node;
            if (width > widestHorizontalRowWidth) {
              widestHorizontalRow = node;
              widestHorizontalRowWidth = width;
            }
          }
        }
        if (node === composerRoot) break;
        node = node.parentElement;
      }
      // The composer controls can sit inside several nested flex rows. Use
      // the widest visible row inside the composer so the replacement joins
      // its footer toolbar, not a narrower control wrapper or a vertical shell.
      return widestHorizontalRow || nearestHorizontalRow || nativeTrigger.parentElement;
    }

    let node = nativeTrigger.parentElement;
    let nearestHorizontalRow = null;
    while (node && node !== document.body) {
      const style = getComputedStyle(node);
      if (
        (style.display === 'flex' || style.display === 'inline-flex') &&
        (style.flexDirection === 'row' || style.flexDirection === 'row-reverse') &&
        style.position !== 'absolute'
      ) {
        if (!nearestHorizontalRow) nearestHorizontalRow = node;
        if (parseFloat(style.columnGap || style.gap || '0') > 0) return node;
      }
      node = node.parentElement;
    }
    return nearestHorizontalRow || nativeTrigger.parentElement;
  }

  function getToolbarAnchor(toolbar, nativeTrigger) {
    if (toolbar && findComposerDictationGroup(nativeTrigger) === toolbar) {
      const composerRoot = nativeTrigger.closest('[data-codex-composer-root]');
      const dictateButton = composerRoot?.querySelector('button[aria-label="Dictate"]');
      const dictateSlot = directChildContaining(toolbar, dictateButton);
      if (dictateSlot) {
        const style = getComputedStyle(toolbar);
        const domOrderMovesRight = (style.flexDirection === 'row' && style.direction === 'ltr')
          || (style.flexDirection === 'row-reverse' && style.direction === 'rtl');
        // Insert before the microphone in visual order so the selectors stay
        // immediately to its left in both LTR and RTL composer layouts.
        return domOrderMovesRight ? dictateSlot : dictateSlot.nextElementSibling;
      }
    }
    return directChildContaining(toolbar, nativeTrigger) || nativeTrigger;
  }

  function isOpaqueColor(color) {
    const normalized = String(color || '').trim().toLowerCase();
    if (!normalized || normalized === 'transparent') return false;
    const alphaMatch = normalized.match(/\/\s*([0-9.]+%?)\s*\)$/i)
      || normalized.match(/^rgba\([^,]+,[^,]+,[^,]+,\s*([^\)]+)\)$/i);
    if (!alphaMatch) return true;
    const alphaText = alphaMatch[1].trim();
    const alpha = alphaText.endsWith('%')
      ? Number.parseFloat(alphaText) / 100
      : Number.parseFloat(alphaText);
    return Number.isFinite(alpha) && alpha >= 0.99;
  }

  function getOpaqueSurfaceBackground(start) {
    let node = start instanceof Element ? start : null;
    while (node) {
      const background = getComputedStyle(node).backgroundColor;
      if (isOpaqueColor(background)) return background;
      node = node.parentElement;
    }
    const rootBackground = getComputedStyle(document.documentElement).backgroundColor;
    if (isOpaqueColor(rootBackground)) return rootBackground;
    const isDark = getComputedStyle(document.documentElement).colorScheme.includes('dark');
    return isDark ? 'rgb(32, 33, 35)' : 'rgb(255, 255, 255)';
  }

  function applyOpaqueSurfaceBackground() {
    if (!host) return;
    const background = getOpaqueSurfaceBackground(host.parentElement);
    for (const element of host.querySelectorAll('.cp-split-selector, .cp-split-selector-speed-button')) {
      if (element.style.getPropertyValue('background-color') !== background
        || element.style.getPropertyPriority('background-color') !== 'important') {
        element.style.setProperty('background-color', background, 'important');
      }
    }
  }

  function directChildContaining(parent, descendant) {
    let child = descendant;
    while (child && child.parentElement !== parent) child = child.parentElement;
    return child;
  }

  function restoreTrigger(trigger, state) {
    if (!trigger) return;

    trigger.hidden = Boolean(state?.hidden);
    if (state?.ariaHidden == null) {
      trigger.removeAttribute('aria-hidden');
    } else {
      trigger.setAttribute('aria-hidden', state.ariaHidden);
    }
    trigger.removeAttribute(NATIVE_HIDDEN_ATTR);
    if (state?.display) {
      trigger.style.setProperty('display', state.display);
    } else {
      trigger.style.removeProperty('display');
    }
  }

  function restoreNativeTrigger() {
    if (!hiddenNativeTrigger) return;

    const trigger = hiddenNativeTrigger;
    const state = hiddenNativeTriggerState;
    hiddenNativeTrigger = null;
    hiddenNativeTriggerState = null;
    restoreTrigger(trigger, state);
  }

  function hideNativeTrigger(nativeTrigger) {
    if (!nativeTrigger) return;
    const previousTrigger = hiddenNativeTrigger !== nativeTrigger ? hiddenNativeTrigger : null;
    const previousState = hiddenNativeTriggerState;
    if (hiddenNativeTrigger !== nativeTrigger) {
      hiddenNativeTrigger = nativeTrigger;
      hiddenNativeTriggerState = {
        hidden: nativeTrigger.hidden,
        ariaHidden: nativeTrigger.getAttribute('aria-hidden'),
        display: nativeTrigger.style.display
      };
    }

    if (!nativeTrigger.hidden) nativeTrigger.hidden = true;
    if (nativeTrigger.getAttribute('aria-hidden') !== 'true') nativeTrigger.setAttribute('aria-hidden', 'true');
    if (!nativeTrigger.hasAttribute(NATIVE_HIDDEN_ATTR)) nativeTrigger.setAttribute(NATIVE_HIDDEN_ATTR, 'true');
    if (nativeTrigger.style.getPropertyValue('display') !== 'none'
      || nativeTrigger.style.getPropertyPriority('display') !== 'important') {
      nativeTrigger.style.setProperty('display', 'none', 'important');
    }
    // Hide the replacement before restoring the previous trigger. React can
    // paint between mutation batches while an existing thread is mounting;
    // restoring first briefly exposes the native selector and causes a flash.
    if (previousTrigger) restoreTrigger(previousTrigger, previousState);
  }

  function ensureStyle() {
    if (!document.head || document.head.querySelector('style[' + STYLE_ATTR + ']')) return;
    const style = document.createElement('style');
    style.setAttribute(STYLE_ATTR, 'true');
    style.textContent = `
      [${HOST_ATTR}] { align-items: center; display: inline-flex; gap: 0; min-width: 0; }
      [${HOST_ATTR}] .cp-split-selector-wrap { display: inline-flex; min-width: 0; position: relative; }
      [${HOST_ATTR}] .cp-split-selector {
        align-items: center; appearance: none; background-color: var(--token-main-surface); display: inline-flex;
        font-size: 13px; font-weight: 445; height: 28px; justify-content: space-between;
        line-height: 18px; max-width: 118px; padding-block: 0; padding-inline-end: 14px; padding-inline-start: 8px;
      }
      [${HOST_ATTR}] .cp-split-selector-effort { max-width: 112px; }
      .cp-split-selector-menu {
        background: var(--token-main-surface); border: 1px solid var(--token-border);
        border-radius: 8px; box-shadow: 0 8px 24px rgba(0, 0, 0, 0.18); display: none;
        isolation: isolate; max-height: 320px; min-width: 132px; overflow: auto; padding: 4px;
        pointer-events: auto; position: fixed; z-index: 2147483647;
      }
      .cp-split-selector-menu[hidden] { display: none !important; }
      .cp-split-selector-menu[data-open="true"] { display: block !important; }
      .cp-split-selector-option {
        background: transparent; border: 0; border-radius: 6px; color: #000;
        cursor: pointer; display: block; font: inherit; min-height: 28px; padding: 5px 8px;
        text-align: start; width: 100%;
      }
      .cp-split-selector-option:hover {
        background-color: rgba(0, 0, 0, 0.08); color: inherit;
      }
      [${HOST_ATTR}] .cp-split-selector:not(:disabled):hover { background-color: rgba(0, 0, 0, 0.08); color: inherit; }
      .cp-split-selector-option:focus-visible { outline: 2px solid var(--token-focus-border); outline-offset: -2px; }
      [${HOST_ATTR}] .cp-split-selector-speed-button {
        align-items: center; appearance: none; background-color: var(--token-main-surface); display: inline-flex; height: 28px;
        justify-content: center; padding: 0; width: 28px;
      }
      [${HOST_ATTR}] .cp-split-selector-speed-button:not(:disabled):hover { background-color: var(--token-list-hover-background); }
      [${HOST_ATTR}] .cp-split-selector-speed-icon {
        align-items: center; display: inline-flex; justify-content: center; pointer-events: none;
      }
      [${HOST_ATTR}] .cp-split-selector-speed-icon svg { height: 16px; width: 16px; }
      [${HOST_ATTR}] .cp-split-selector-chevron {
        inset-inline-end: 0; margin: 0; pointer-events: none; position: absolute; top: 50%; transform: translateY(-50%);
      }
    `;
    document.head.appendChild(style);
  }

  function replaceMenuOptions(menu, signature, options, selectedValue, onSelect) {
    if (!menu) return;
    if (menu.dataset.signature === signature) {
      for (const option of menu.querySelectorAll('[data-codex-plus-selector-option]')) {
        option.toggleAttribute('data-selected', option.dataset.value === selectedValue);
        const selected = option.dataset.value === selectedValue ? 'true' : 'false';
        if (option.getAttribute('aria-selected') !== selected) option.setAttribute('aria-selected', selected);
      }
      return;
    }
    menu.replaceChildren();
    for (const optionData of options) {
      const option = document.createElement('button');
      option.type = 'button';
      option.className = 'cp-split-selector-option';
      option.setAttribute('role', 'option');
      option.setAttribute('data-codex-plus-selector-option', 'true');
      option.dataset.value = optionData.value;
      option.textContent = optionData.label;
      option.setAttribute('aria-selected', optionData.value === selectedValue ? 'true' : 'false');
      option.toggleAttribute('data-selected', optionData.value === selectedValue);
      option.addEventListener('click', () => onSelect(optionData.value));
      menu.appendChild(option);
    }
    menu.dataset.signature = signature;
  }

  function closeMenus() {
    for (const menu of [modelMenu, effortMenu]) {
      if (!menu) continue;
      menu.dataset.open = 'false';
      menu.hidden = true;
    }
    if (host) {
      for (const button of host.querySelectorAll('[data-codex-plus-selector-button]')) {
        button.setAttribute('aria-expanded', 'false');
      }
    }
  }

  function removeMenus() {
    closeMenus();
    modelMenu?.remove();
    effortMenu?.remove();
    modelMenu = null;
    effortMenu = null;
  }

  function clearSelectorRecoveryTimer() {
    if (selectorRecoveryTimer == null) return;
    window.clearTimeout(selectorRecoveryTimer);
    selectorRecoveryTimer = null;
  }

  function teardownSelectorSurface() {
    selectorRecoveryTimer = null;
    if (host) host.hidden = true;
    removeMenus();
    restoreNativeTrigger();
    activeNativeTrigger = null;
  }

  function scheduleSelectorRecovery() {
    if ((host?.isConnected && !host.hidden) || hiddenNativeTrigger?.isConnected) {
      armSelectorRecoveryPoll();
    }
    if (selectorRecoveryTimer != null) return;
    selectorRecoveryTimer = window.setTimeout(() => {
      selectorRecoveryTimer = null;
      if (!getLiveSelector()) teardownSelectorSurface();
    }, SELECTOR_RECOVERY_GRACE_MS);
  }

  function armSelectorRecoveryPoll() {
    if (selectorRecoveryInterval != null) return;
    selectorRecoveryDeadline = Date.now() + SELECTOR_RECOVERY_WINDOW_MS;
    selectorRecoveryInterval = window.setInterval(() => {
      recoverSelectorSurfaceIfNeeded();
      if (Date.now() >= selectorRecoveryDeadline) {
        window.clearInterval(selectorRecoveryInterval);
        selectorRecoveryInterval = null;
      }
    }, SELECTOR_RECOVERY_POLL_MS);
  }

  function positionMenu(button, menu) {
    if (!button || !menu) return;
    const rect = button.getBoundingClientRect();
    menu.style.backgroundColor = getOpaqueSurfaceBackground(button.parentElement);
    menu.style.color = getComputedStyle(button).color;
    const width = Math.max(rect.width, 132);
    const left = Math.max(8, Math.min(rect.left, window.innerWidth - width - 8));
    const estimatedHeight = Math.min(320, Math.max(36, menu.scrollHeight || 36));
    const top = rect.bottom + estimatedHeight + 8 <= window.innerHeight
      ? rect.bottom + 4
      : Math.max(8, rect.top - estimatedHeight - 4);
    menu.style.left = left + 'px';
    menu.style.top = top + 'px';
    menu.style.minWidth = width + 'px';
  }

  function toggleMenu(button, menu) {
    const isOpen = menu?.dataset.open === 'true';
    closeMenus();
    if (isOpen || !menu || button.disabled) return;
    menu.hidden = false;
    menu.dataset.open = 'true';
    button.setAttribute('aria-expanded', 'true');
    positionMenu(button, menu);
  }

  function render(controller) {
    if (!host) return;
    const models = getVisibleModels(controller);
    const selectedModel = models.find((model) => model.model === controller.model || model.id === controller.model) || models[0];
    if (!selectedModel) return;
    const efforts = getEfforts(selectedModel);
    const serviceTiers = getServiceTiers(controller);
    const modelButton = host.querySelector('[data-codex-plus-model-button]');
    const effortButton = host.querySelector('[data-codex-plus-effort-button]');
    const speedButton = host.querySelector('[data-codex-plus-speed-button]');
    const speedIcon = host.querySelector('[data-codex-plus-speed-icon]');
    const draftHint = controller.draftOnly ? 'Draft selection; applied when this chat resumes.' : '';
    if (modelButton.title !== draftHint) modelButton.title = draftHint;
    if (effortButton.title !== draftHint) effortButton.title = draftHint;

    const selectedModelValue = selectedModel.model || selectedModel.id;
    const selectedEffort = efforts.includes(controller.reasoningEffort) ? controller.reasoningEffort : (selectedModel.defaultReasoningEffort || efforts[0]);
    replaceMenuOptions(
      modelMenu,
      models.map((model) => model.model || model.id).join('|'),
      models.map((model) => ({ value: model.model || model.id, label: modelLabel(model) })),
      selectedModelValue,
      (value) => {
        const latest = getLiveController();
        if (!latest || latest.modelOptionsDisabled) return;
        const model = getVisibleModels(latest).find((candidate) => candidate.model === value || candidate.id === value);
        if (!model) return;
        const modelEfforts = getEfforts(model);
        const nextEffort = modelEfforts.includes(latest.reasoningEffort)
          ? latest.reasoningEffort
          : (model.defaultReasoningEffort || modelEfforts[0]);
        closeMenus();
        selectModelAndEffort(latest, model.model || model.id, nextEffort);
        scheduleAfterSelection();
      }
    );
    replaceMenuOptions(
      effortMenu,
      (selectedModel.model || selectedModel.id) + ':' + efforts.join('|'),
      efforts.map((effort) => ({ value: effort, label: effortLabel(effort) })),
      selectedEffort,
      (value) => {
        const latest = getLiveController();
        if (!latest || latest.reasoningEffortDisabled) return;
        closeMenus();
        selectModelAndEffort(latest, latest.model || selectedModelValue, value);
        scheduleAfterSelection();
      }
    );
    const modelText = modelLabel(selectedModel);
    const effortText = effortLabel(selectedEffort);
    const modelLabelNode = modelButton.querySelector('[data-codex-plus-selector-label]');
    const effortLabelNode = effortButton.querySelector('[data-codex-plus-selector-label]');
    if (modelLabelNode.textContent !== modelText) modelLabelNode.textContent = modelText;
    if (effortLabelNode.textContent !== effortText) effortLabelNode.textContent = effortText;
    const selectedServiceTier = serviceTiers.find((option) => option.nativeValue === (controller.selectedServiceTier == null ? null : controller.selectedServiceTier)) || serviceTiers[0];
    if (selectedServiceTier) {
      const speedMarkup = selectedServiceTier.iconKind === 'fast' ? LIGHTNING_FULL : LIGHTNING_EMPTY;
      if (speedIcon.dataset.iconKind !== selectedServiceTier.iconKind) {
        speedIcon.innerHTML = speedMarkup;
        speedIcon.dataset.iconKind = selectedServiceTier.iconKind;
      }
      if (speedIcon.getAttribute('aria-label') !== selectedServiceTier.label) speedIcon.setAttribute('aria-label', selectedServiceTier.label);
      if (speedButton.title !== selectedServiceTier.description) speedButton.title = selectedServiceTier.description;
      const speedAriaLabel = 'Speed: ' + selectedServiceTier.label + '. ' + selectedServiceTier.description;
      if (speedButton.getAttribute('aria-label') !== speedAriaLabel) speedButton.setAttribute('aria-label', speedAriaLabel);
      speedButton.toggleAttribute('data-codex-plus-speed-active', selectedServiceTier.iconKind === 'fast');
    }
    syncButtonWidth(modelButton, modelText);
    syncButtonWidth(effortButton, effortText);
    applyOpaqueSurfaceBackground();
    modelButton.disabled = Boolean(controller.modelOptionsDisabled);
    effortButton.disabled = Boolean(controller.reasoningEffortDisabled || efforts.length === 0);
    if (modelMenu?.dataset.open === 'true') positionMenu(modelButton, modelMenu);
    if (effortMenu?.dataset.open === 'true') positionMenu(effortButton, effortMenu);
    speedButton.disabled = Boolean(controller.serviceTierOptionsLoading || serviceTiers.length <= 1 || typeof controller.onSelectServiceTier !== 'function');
  }

  function buildUi(nativeTrigger, controller) {
    const toolbar = findToolbar(nativeTrigger);
    if (!toolbar) return;
    const anchor = getToolbarAnchor(toolbar, nativeTrigger);
    host = document.createElement('span');
    host.setAttribute(HOST_ATTR, 'true');
    host.innerHTML = `<span class="cp-split-selector-wrap"><button type="button" class="cp-split-selector cp-split-selector-model ${SELECT_CLASSES}" data-codex-plus-model-button data-codex-plus-selector-button aria-haspopup="listbox" aria-expanded="false" aria-label="Model"><span data-codex-plus-selector-label></span>${CHEVRON}</button><div class="cp-split-selector-menu" data-codex-plus-model-menu role="listbox" hidden></div></span><span class="cp-split-selector-wrap"><button type="button" class="cp-split-selector cp-split-selector-effort ${SELECT_CLASSES}" data-codex-plus-effort-button data-codex-plus-selector-button aria-haspopup="listbox" aria-expanded="false" aria-label="Effort"><span data-codex-plus-selector-label></span>${CHEVRON}</button><div class="cp-split-selector-menu" data-codex-plus-effort-menu role="listbox" hidden></div></span><span class="cp-split-selector-wrap cp-split-selector-speed-wrap"><button type="button" class="cp-split-selector-speed-button ${SELECT_CLASSES}" data-codex-plus-speed-button aria-label="Speed"><span class="cp-split-selector-speed-icon" data-codex-plus-speed-icon aria-hidden="true"></span></button></span>`;
    modelMenu = host.querySelector('[data-codex-plus-model-menu]');
    effortMenu = host.querySelector('[data-codex-plus-effort-menu]');
    document.body.append(modelMenu, effortMenu);
    toolbar.insertBefore(host, anchor);

    host.querySelector('[data-codex-plus-model-button]').addEventListener('click', (event) => {
      event.stopPropagation();
      toggleMenu(event.currentTarget, modelMenu);
    });
    host.querySelector('[data-codex-plus-effort-button]').addEventListener('click', (event) => {
      event.stopPropagation();
      toggleMenu(event.currentTarget, effortMenu);
    });

    host.querySelector('[data-codex-plus-speed-button]').addEventListener('click', () => {
      const latest = getLiveController();
      if (!latest || latest.serviceTierOptionsLoading || typeof latest.onSelectServiceTier !== 'function') return;
      const serviceTiers = getServiceTiers(latest);
      if (serviceTiers.length <= 1) return;
      const currentIndex = serviceTiers.findIndex((option) => option.nativeValue === (latest.selectedServiceTier == null ? null : latest.selectedServiceTier));
      const nextTier = serviceTiers[(currentIndex + 1 + serviceTiers.length) % serviceTiers.length] || serviceTiers[0];
      latest.onSelectServiceTier(nextTier.nativeValue);
      scheduleAfterSelection();
    });
    document.addEventListener('pointerdown', (event) => {
      if (
        host && !host.contains(event.target) &&
        !modelMenu?.contains(event.target) && !effortMenu?.contains(event.target)
      ) closeMenus();
    });
    document.addEventListener('keydown', (event) => {
      if (event.key === 'Escape') closeMenus();
    });
    render(controller);
  }

  function apply() {
    if (destroyed) return;
    ensureStyle();
    const liveSelector = getLiveSelector();
    const nativeTrigger = liveSelector?.nativeTrigger;
    const controller = liveSelector?.controller;
    if (!nativeTrigger || !controller) {
      // Existing-thread navigation briefly removes the native trigger while
      // the composer remounts. Keep the already-rendered Plus surface alive
      // through that gap instead of exposing the native trigger and rebuilding
      // both menus on the next mutation.
      if ((host?.isConnected && !host.hidden) || hiddenNativeTrigger?.isConnected) scheduleSelectorRecovery();
      return;
    }

    clearSelectorRecoveryTimer();
    activeNativeTrigger = nativeTrigger;
    hideNativeTrigger(nativeTrigger);
    const toolbar = findToolbar(nativeTrigger);
    const anchor = getToolbarAnchor(toolbar, nativeTrigger);
    // Keep the Plus surface object across a composer remount. React can remove
    // its toolbar (and therefore disconnect host) for a frame while keeping
    // the document and menu nodes alive; rebuilding here makes the selector
    // flash and briefly transfers ownership back to the native trigger.
    if (!host || !modelMenu?.isConnected || !effortMenu?.isConnected) {
      host?.remove();
      host = null;
      removeMenus();
      buildUi(nativeTrigger, controller);
    } else {
      host.hidden = false;
      if (host.parentElement !== toolbar || host.nextElementSibling !== anchor) toolbar.insertBefore(host, anchor);
      render(controller);
    }
  }

  function schedule() {
    if (pending || destroyed) return;
    pending = true;
    window.setTimeout(() => {
      pending = false;
      try {
        apply();
      } catch {
        scheduleSelectorRecovery();
      }
    }, 40);
  }

  function scheduleAfterSelection() {
    for (const delay of [0, 120, 400, 800, 1600]) {
      window.setTimeout(schedule, delay);
    }
  }

  function isSurfaceAttachedTo(nativeTrigger) {
    if (!nativeTrigger || !host?.isConnected || host.hidden) return false;
    const toolbar = findToolbar(nativeTrigger);
    const anchor = getToolbarAnchor(toolbar, nativeTrigger);
    const rect = host.getBoundingClientRect();
    return Boolean(
      toolbar
      && host.parentElement === toolbar
      && host.nextElementSibling === anchor
      && rect.width > 0
      && rect.height > 0
      && nativeTrigger.hidden
      && nativeTrigger.hasAttribute(NATIVE_HIDDEN_ATTR)
    );
  }

  function recoverSelectorSurfaceIfNeeded() {
    try {
      const liveSelector = getLiveSelector();
      if (liveSelector?.nativeTrigger && liveSelector.controller) {
        // React can replace the composer without producing a mutation that our
        // observer can associate with the old toolbar. Repair the host directly
        // when a visible trigger has a stale or zero-layout Plus surface.
        if (!isSurfaceAttachedTo(liveSelector.nativeTrigger)) {
          pending = false;
          clearSelectorRecoveryTimer();
          apply();
        }
        return;
      }

      const nativeTriggerCount = document.querySelectorAll(NATIVE_TRIGGER_SELECTOR).length;
      if (
        nativeTriggerCount > 1
        || !activeNativeTrigger
        || !activeNativeTrigger.isConnected
        || !host?.isConnected
      ) {
        schedule();
      }
    } catch {
      // React can expose a partially-detached fiber during the remount. Keep
      // the recovery loop alive and retry after the next bounded delay.
      schedule();
    }
  }

  function destroy() {
    destroyed = true;
    clearSelectorRecoveryTimer();
    observer.disconnect();
    nativeTriggerResizeObserver?.disconnect();
    if (syncInterval) window.clearInterval(syncInterval);
    if (selectorRecoveryInterval) window.clearInterval(selectorRecoveryInterval);
    if (host) host.remove();
    removeMenus();
    restoreNativeTrigger();
    activeNativeTrigger = null;
  }

  const SELECTOR_SURFACE = NATIVE_TRIGGER_SELECTOR + ',[' + HOST_ATTR + ']';
  function mutationTouchesSelector(record) {
    const target = record.target instanceof Element
      ? record.target
      : record.target?.parentElement;
    if (target?.matches(SELECTOR_SURFACE) || target?.closest(SELECTOR_SURFACE)) return true;
    return [...Array.from(record.addedNodes || []), ...Array.from(record.removedNodes || [])].some((node) => {
      return node instanceof Element && (
        node.matches(SELECTOR_SURFACE) || Boolean(node.querySelector(SELECTOR_SURFACE))
      );
    });
  }

  function mutationAddsNativeTrigger(record) {
    return Array.from(record.addedNodes || []).some((node) => (
      node instanceof Element && (
        node.matches(NATIVE_TRIGGER_SELECTOR)
        || Boolean(node.querySelector(NATIVE_TRIGGER_SELECTOR))
      )
    ));
  }

  // React sometimes keeps the next existing-thread trigger mounted at 0x0
  // and later gives it layout without adding a node. A targeted resize
  // callback catches that transition even when background-tab timers stall.
  const observedNativeTriggers = new WeakSet();
  const nativeTriggerResizeObserver = typeof ResizeObserver === 'function'
    ? new ResizeObserver((entries) => {
      if (entries.some(({ target, contentRect }) => (
        contentRect.width > 0 && !target.hasAttribute(NATIVE_HIDDEN_ATTR)
      ))) recoverSelectorSurfaceIfNeeded();
    })
    : null;
  function observeNativeTriggers() {
    if (!nativeTriggerResizeObserver) return;
    for (const trigger of document.querySelectorAll(NATIVE_TRIGGER_SELECTOR)) {
      if (observedNativeTriggers.has(trigger)) continue;
      observedNativeTriggers.add(trigger);
      nativeTriggerResizeObserver.observe(trigger);
    }
  }

  const observer = new MutationObserver((records) => {
    // React inserts the replacement composer before Plus's delayed timers
    // necessarily run. React only to a newly added native trigger here: host
    // reparenting and menu rendering cannot re-trigger this direct recovery.
    if (records.some(mutationAddsNativeTrigger)) {
      observeNativeTriggers();
      armSelectorRecoveryPoll();
      recoverSelectorSurfaceIfNeeded();
    }
    if (records.some(mutationTouchesSelector)) schedule();
  });
  const start = () => {
    try {
      apply();
    } catch {
      scheduleSelectorRecovery();
    }
    if (document.documentElement) {
      observeNativeTriggers();
      observer.observe(document.documentElement, {
        attributes: true,
        attributeFilter: ['data-selected-reasoning-effort'],
        childList: true,
        characterData: true,
        subtree: true
      });
    }
    syncInterval = window.setInterval(schedule, 2000);
  };

  window.__CODEX_PLUS_SPLIT_MODEL_EFFORT_SELECTOR = { apply, destroy, getController, getLiveController };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start, { once: true });
  else start();
})();
'@
}
