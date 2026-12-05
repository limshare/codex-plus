function Get-CodexPlusPayloadBundleVersion {
    return 'smooth-startup-20261123.2'
}

function Get-CodexPlusPayloadBundle {
    $payloadVersion = Get-CodexPlusPayloadBundleVersion
    $payloadVersionLiteral = $payloadVersion | ConvertTo-Json -Compress
    $modules = @(
        @{ Name = 'shared'; Code = (
            Get-CodexPlusSharedPayload
        ) }
        @{ Name = 'newChatButton'; Code = (
            Get-CodexNewChatButtonPayload
        ) }
        @{ Name = 'rtl'; Code = (
            Get-CodexPlusPayload
        ) }
        @{ Name = 'rtlPlan'; Code = (
            Get-CodexPlusPayloadPlan
        ) }
        @{ Name = 'badge'; Code = (
            Get-CodexContextBadgePayload
        ) }
        @{ Name = 'activityOnboardingHider'; Code = (
            Get-CodexActivityOnboardingHiderPayload
        ) }
        @{ Name = 'openElsewhereHider'; Code = (
            Get-CodexOpenElsewhereHiderPayload
        ) }
        @{ Name = 'splitModelEffortSelector'; Code = (
            Get-CodexSplitModelEffortSelectorPayload
        ) }
        @{ Name = 'projectSelectorGuard'; Code = (
            Get-CodexProjectSelectorGuardPayload
        ) }
        @{ Name = 'sidebarPaging'; Code = (
            Get-CodexSidebarPagingPayload
        ) }
        @{ Name = 'newWindowButton'; Code = (
            Get-CodexNewWindowButtonPayload
        ) }
        @{ Name = 'autoContinue'; Code = (
            Get-CodexAutoContinuePayload
        ) }
    )

    $moduleBlocks = foreach ($mod in $modules) {
@"
  try {
$($mod.Code)
  } catch (e) {
    console.error('[Codex Plus] $($mod.Name) payload error:', e);
    reportHealth('$($mod.Name)', 'error', e && e.message ? e.message : String(e));
  }
"@
    }
    $joinedModules = $moduleBlocks -join "`n"

    return @"
(function(){window.__CODEX_PLUS_PAYLOAD_VERSION=$payloadVersionLiteral;})();
(function(){
  if (window.__CODEX_PLUS_HEALTH && window.__CODEX_PLUS_HEALTH.intervalId) {
    try { clearInterval(window.__CODEX_PLUS_HEALTH.intervalId); } catch (e) {}
  }

  const healthModules = {};
  let lastHealthWarnSig = '';
  let didSetHealthBadge = false;

  function reportHealth(name, status, reason, details) {
    healthModules[name] = {
      status: status || 'ok',
      reason: reason || null,
      details: details || null,
      updatedAt: Date.now()
    };
  }

  function checkModule(name, ok, degradedReason, details) {
    const existing = healthModules[name];
    if (existing && existing.status === 'error') return;
    reportHealth(name, ok ? 'ok' : 'degraded', ok ? null : degradedReason, details || null);
  }

  function evaluateAllHealth() {
    checkModule('shared', Boolean(window.__CODEX_RTL_SHARED_HELPERS), 'shared_missing');
    checkModule('newChatButton', Boolean(window.__CODEX_PLUS_NEW_CHAT_BUTTON), 'new_chat_btn_missing');

    const rtlOk = Boolean(window.__CODEX_RTL_FIX_CODEX);
    let rtlSelfOk = true;
    let rtlSelfDetails = null;
    if (rtlOk && typeof window.__CODEX_RTL_FIX_CODEX.selfCheck === 'function') {
      try {
        rtlSelfDetails = window.__CODEX_RTL_FIX_CODEX.selfCheck();
        if (rtlSelfDetails && rtlSelfDetails.ok === false) rtlSelfOk = false;
      } catch (e) {
        rtlSelfOk = false;
        rtlSelfDetails = { error: e && e.message ? e.message : String(e) };
      }
    }
    checkModule('rtl', rtlOk && rtlSelfOk, !rtlOk ? 'rtl_not_installed' : 'rtl_self_check_failed', rtlSelfDetails);
    checkModule('rtlPlan', Boolean(window.__CODEX_PLUS_RTL_PLAN), 'rtl_plan_not_installed');
    checkModule('badge', Boolean(window.__CODEX_PLUS_CONTEXT_BADGE), 'badge_not_installed');
    checkModule('activityOnboardingHider', Boolean(window.__CODEX_PLUS_ACTIVITY_ONBOARDING_HIDER), 'activity_hider_not_installed');
    checkModule('openElsewhereHider', Boolean(window.__CODEX_PLUS_OPEN_ELSEWHERE_HIDER), 'open_elsewhere_hider_not_installed');
    checkModule('splitModelEffortSelector', Boolean(window.__CODEX_PLUS_SPLIT_MODEL_EFFORT_SELECTOR), 'split_model_effort_not_installed');
    checkModule('projectSelectorGuard', Boolean(window.__CODEX_PLUS_PROJECT_SELECTOR_GUARD), 'project_selector_guard_not_installed');

    const hasSidebarDom = Boolean(document.querySelector('[data-testid="conversation-list-sidebar"], div[data-app-action-sidebar-project-row]'));
    const sidebarLoaded = Boolean(window.__CODEX_PLUS_SIDEBAR_PAGING);
    checkModule('sidebarPaging', sidebarLoaded, 'sidebar_paging_not_installed', { hasSidebarDom });

    checkModule('newWindowButton', Boolean(window.__CODEX_PLUS_NEW_WINDOW_BUTTON), 'new_window_btn_not_installed');
    checkModule('autoContinue', Boolean(window.__CODEX_PLUS_AUTO_CONTINUE), 'auto_continue_not_installed');

    return getHealthSummary();
  }

  function getHealthSummary() {
    const unhealthy = Object.entries(healthModules)
      .filter(([, m]) => m && (m.status === 'error' || m.status === 'degraded'))
      .map(([name, m]) => ({ name, status: m.status, reason: m.reason }));
    return {
      overallStatus: unhealthy.length > 0 ? 'degraded' : 'ok',
      unhealthy,
      modules: healthModules
    };
  }

  function notifyHealth() {
    const summary = getHealthSummary();
    if (summary.unhealthy.length > 0) {
      const sig = summary.unhealthy.map(u => u.name + ':' + u.status + ':' + (u.reason || '')).join('|');
      if (lastHealthWarnSig !== sig) {
        lastHealthWarnSig = sig;
        console.warn('[Codex Plus] Health degraded:', summary.unhealthy);
      }
      if (window.__CODEX_PLUS_CONTEXT_BADGE && typeof window.__CODEX_PLUS_CONTEXT_BADGE.setStatus === 'function') {
        didSetHealthBadge = true;
        const names = summary.unhealthy.map(u => u.name).join(', ');
        window.__CODEX_PLUS_CONTEXT_BADGE.setStatus('- ' + names + ' broken (run -Doctor)');
      }
    } else {
      lastHealthWarnSig = '';
      if (didSetHealthBadge) {
        didSetHealthBadge = false;
        if (window.__CODEX_PLUS_CONTEXT_BADGE && typeof window.__CODEX_PLUS_CONTEXT_BADGE.clearStatus === 'function') {
          window.__CODEX_PLUS_CONTEXT_BADGE.clearStatus();
        }
      }
    }
    return summary;
  }

  window.__CODEX_PLUS_HEALTH = {
    modules: healthModules,
    report: reportHealth,
    evaluate: function() { evaluateAllHealth(); return notifyHealth(); },
    getSummary: getHealthSummary,
    intervalId: null
  };

$joinedModules

  try {
    setTimeout(function() {
      try { window.__CODEX_PLUS_HEALTH.evaluate(); } catch (e) {}
    }, 1500);
    window.__CODEX_PLUS_HEALTH.intervalId = setInterval(function() {
      try { window.__CODEX_PLUS_HEALTH.evaluate(); } catch (e) {}
    }, 5000);
  } catch (e) {}
})();
"@
}
