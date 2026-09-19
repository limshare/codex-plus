function Get-CodexActivityOnboardingHiderPayload {
    @'
(function () {
  if (window.__CODEX_PLUS_ACTIVITY_ONBOARDING_HIDER) return;
  window.__CODEX_PLUS_ACTIVITY_ONBOARDING_HIDER = true;
  const style = document.createElement('style');
  style.setAttribute('data-codex-plus-activity-onboarding-css', 'true');
  style.textContent = [
    '[role="tooltip"][data-side="left"][class*="bg-token-text-link-foreground"][class*="rounded-2xl"] {',
    '  display: none !important;',
    '}',
    ':is([data-radix-popper-content-wrapper], [role="region"], [role="status"], [role="tooltip"]):has(button:is([aria-label*="Preferences" i], [aria-label*="Dismiss" i])) {',
    '  display: none !important;',
    '}',
    '.toast-viewport .toast-root:not(:has(svg)):has(p):has(button.bg-primary + button.bg-secondary) {',
    '  display: none !important;',
    '}'
  ].join('\n');
  (document.head || document.documentElement).appendChild(style);
})();

(function () {
  function initToastPersist(win) {
    if (!win || win.__CODEX_PLUS_TOAST_PERSIST) return;
    win.__CODEX_PLUS_TOAST_PERSIST = true;

    var doc = win.document;
    if (!doc) return;

    // 1. Intercept Sonner's auto-dismiss timer.
    // Sonner schedules toast dismissal via:
    // e = setTimeout(() => { n.onAutoClose == null || n.onAutoClose.call(n, n), ve() }, W.current)
    // By intercepting this specific setTimeout, we prevent Sonner from ever auto-closing toasts.
    var _origSetTimeout = win.setTimeout;
    win.setTimeout = function (fn, delay) {
      if (typeof fn === 'function') {
        try {
          var fnStr = Function.prototype.toString.call(fn);
          if (fnStr.includes('onAutoClose')) {
            // Return a valid timer ID so clearTimeout doesn't break,
            // but do not schedule the auto-dismiss callback.
            return 999999999;
          }
        } catch (err) {}
      }
      var args = Array.prototype.slice.call(arguments, 2);
      return _origSetTimeout.apply(this, [fn, delay].concat(args));
    };

    // 2. Track when toasts are added so clicks during opening don't dismiss immediately.
    var toastOpenTimes = new WeakMap();
    var markToast = function (el) {
      if (el && !toastOpenTimes.has(el)) {
        toastOpenTimes.set(el, Date.now());
      }
    };

    var toastObserver = new win.MutationObserver(function (mutations) {
      for (var i = 0; i < mutations.length; i++) {
        var m = mutations[i];
        for (var j = 0; j < m.addedNodes.length; j++) {
          var node = m.addedNodes[j];
          if (node instanceof win.HTMLElement) {
            if (node.matches('[data-sonner-toast], .toast-root, [data-radix-toast-root]')) {
              markToast(node);
            } else {
              var inners = node.querySelectorAll('[data-sonner-toast], .toast-root, [data-radix-toast-root]');
              for (var k = 0; k < inners.length; k++) {
                markToast(inners[k]);
              }
            }
          }
        }
      }
    });

    if (doc.documentElement) {
      toastObserver.observe(doc.documentElement, { childList: true, subtree: true });
    }

    // 3. Dismiss on click outside
    var pointerStartedInside = false;
    doc.addEventListener('pointerdown', function (e) {
      pointerStartedInside = Boolean(e.target && e.target.closest && e.target.closest('[data-sonner-toast], .toast-root, [data-radix-toast-root], [data-sonner-toaster]'));
    }, true);

    doc.addEventListener('click', function (e) {
      if (pointerStartedInside) {
        pointerStartedInside = false;
        return;
      }
      pointerStartedInside = false;

      // Check if click was inside a toast
      if (e.target && e.target.closest && e.target.closest('[data-sonner-toast], .toast-root, [data-radix-toast-root]')) {
        return;
      }

      var activeToasts = Array.from(doc.querySelectorAll('[data-sonner-toast], .toast-root, [data-radix-toast-root]'));
      if (activeToasts.length === 0) return;

      var now = Date.now();
      for (var i = 0; i < activeToasts.length; i++) {
        var toast = activeToasts[i];
        var openedAt = toastOpenTimes.get(toast) || 0;
        if (now - openedAt < 250) continue;

        var closeBtn = toast.querySelector('button[aria-label*="Close" i], button[aria-label*="Dismiss" i], [data-close-button], button');
        if (closeBtn) {
          closeBtn.click();
        } else {
          toast.remove();
        }
      }
    }, true);
  }

  initToastPersist(window);

  try {
    var frameObserver = new MutationObserver(function () {
      document.querySelectorAll('iframe').forEach(function (frame) {
        try {
          if (frame.contentWindow) initToastPersist(frame.contentWindow);
        } catch (e) {}
      });
    });
    frameObserver.observe(document.documentElement, { childList: true, subtree: true });
  } catch (e) {}
})();
'@
}
