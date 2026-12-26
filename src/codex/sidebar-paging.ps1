function Get-CodexSidebarPagingPayload {
    @'
(function () {
  if (window.__CODEX_PLUS_SIDEBAR_PAGING && window.__CODEX_PLUS_SIDEBAR_PAGING.observer) {
    return;
  }

  const SECTION_SELECTOR = '[class*="group/nav-section-title"], [class*="group/section-toggle"], [data-app-action-sidebar-section] button, h2, h3';
  const SIDEBAR_ROOT_SELECTOR = '[data-app-action-sidebar-scroll]';
  const PAGE_SIZE = 3;
  const RECENT_WINDOW_MS = 24 * 60 * 60 * 1000;
  const SYNTHETIC_SECTION_ATTR = 'data-codex-plus-sidebar-synthetic-section';
  const SYNTHETIC_LIST_ATTR = 'data-codex-plus-sidebar-synthetic-list';
  const SYNTHETIC_ROW_ATTR = 'data-codex-plus-sidebar-synthetic-row';
  const SOURCE_LIST_ATTR = 'data-codex-plus-source-list-label';
  const SOURCE_TEXT_ATTR = 'data-codex-plus-source-row-text';
  const SOURCE_PROJECT_ID_ATTR = 'data-codex-plus-source-project-id';
  const THREAD_PROJECT_TITLE_ATTR = 'data-codex-plus-thread-project-title';
  const THREAD_PROJECT_MARKER_ATTR = 'data-codex-plus-thread-project-marker';
  const THREAD_KIND_ATTR = 'data-codex-plus-thread-kind';
  const THREAD_BRANCH_ATTR = 'data-codex-plus-thread-branch';
  const NAVIGATION_PENDING_ATTR = 'data-codex-plus-thread-navigation-pending';
  const THREAD_SPINNER_ATTR = 'data-codex-plus-thread-spinner';
  const THREAD_PRELOAD_SPINNER_ATTR = 'data-codex-plus-thread-preload-spinner';
  const THREAD_PRELOAD_COMPLETE_ATTR = 'data-codex-plus-thread-preload-complete';
  const THREAD_NAVIGATION_OVERLAY_ATTR = 'data-codex-plus-thread-navigation-overlay';
  const THREAD_NAVIGATION_MIN_DISPLAY_MS = 100;
  const THREAD_NAVIGATION_TIMEOUT_MS = 20000;
  const SYNTHETIC_NAVIGATION_REVEAL_MAX_MS = 60000;
  const THREAD_RENDER_RECOVERY_RETRY_MS = 750;
  const THREAD_RENDER_RECOVERY_MAX_ATTEMPTS = 3;
  const THREAD_RENDER_RECOVERY_MAX_WAIT_ATTEMPTS = 12;
  const THREAD_RENDER_RECOVERY_REMOUNT_DELAY_MS = 100;
  const THREAD_PRELOAD_TIMEOUT_MS = 15000;
  const THREAD_PRELOAD_START_DELAY_MS = 500;
  // Full-history startup preload serializes app-server reads and can make a
  // user click wait behind unrelated Recents rows. Synthetic navigation lets
  // the native row own routing and history loading instead.
  const THREAD_PRELOAD_ENABLED = false;
  const NATIVE_PROJECT_PAGER_MAX_EXPANSIONS = 8;
  const SIDEBAR_REFRESH_DEBOUNCE_MS = 250;
  const SIDEBAR_NAVIGATION_REFRESH_RETRY_MS = 100;
  const SIDEBAR_POLL_INTERVAL_MS = 30000;
  const USER_ACTIVITY_SETTLE_MS = 500;
  const STARTUP_SORT_RETRY_DELAYS_MS = [0, 100, 500, 1500, 3000, 6000, 10000];
  const THREAD_LIST_PAGE_SIZE = 100;
  const THREAD_LIST_REFRESH_MS = 30000;
  const THREAD_LIST_RETRY_MS = 5000;
  const SYNTHETIC_RECENT_RENDER_BATCH_SIZE = 100;
  const PAGER_ATTR = 'data-codex-plus-sidebar-pager';
  const ACTION_ATTR = 'data-codex-plus-sidebar-action';
  const STATE_ATTR = 'data-codex-plus-sidebar-loaded';
  const COLLAPSED_ATTR = 'data-codex-plus-sidebar-collapsed';
  const THREAD_BASE_LABEL_ATTR = 'data-codex-plus-thread-base-label';
  const THREAD_TIMESTAMP_ATTR = 'data-codex-plus-thread-timestamp-label';
  const THREAD_TIMESTAMP_GUTTER = '2.75rem';
  const NATIVE_TIMESTAMP_ELEMENT_ATTR = 'data-codex-plus-native-timestamp';
  const PROJECT_WINDOW_MARKER = 'data-codex-plus-project-window';
  const THREAD_UNREAD_INDICATOR_ATTR = 'data-codex-plus-thread-unread-indicator';
  const TASKBAR_BADGE_UPDATE_ATTR = 'data-codex-plus-taskbar-badge-update';
  const THREAD_NEEDS_INPUT_INDICATOR_ATTR = 'data-codex-plus-thread-needs-input-indicator';
  const THREAD_NEEDS_INPUT_ATTR = 'data-codex-plus-thread-needs-input';
  const THREAD_REVIEW_INDICATOR_ATTR = 'data-codex-plus-thread-review-indicator';
  const THREAD_STATUS_ATTR = 'data-codex-plus-thread-status';
  const THREAD_UPDATED_ATTR = 'data-codex-plus-thread-updated-ms';
  const THREAD_SOURCE_TEMPLATE_ATTR = 'data-codex-plus-thread-source-template-id';
  const THREAD_PARENT_ATTR = 'data-codex-plus-thread-parent-id';
  const THREAD_TREE_ROOT_ATTR = 'data-codex-plus-thread-tree-root-id';
  const THREAD_TREE_DEPTH_ATTR = 'data-codex-plus-thread-tree-depth';
  const THREAD_TREE_LAYOUT_ATTR = 'data-codex-plus-thread-tree-layout';
  const THREAD_TREE_INDENT_ATTR = 'data-codex-plus-thread-tree-indent';
  const THREAD_TREE_SLOT_ATTR = 'data-codex-plus-thread-tree-slot';
  const THREAD_CHILDREN_TOGGLE_ATTR = 'data-codex-plus-thread-children-toggle';
  const THREAD_CHILD_COUNT_ATTR = 'data-codex-plus-thread-child-count';
  const THREAD_CHILDREN_EXPANDED_ATTR = 'data-codex-plus-thread-children-expanded';
  const THREAD_CHILDREN_COLLAPSED_STORAGE_KEY = 'codexPlusSidebarThreadChildrenCollapsedV1';
  const THREADS_HEADER_ATTR = 'data-codex-plus-sidebar-threads-header';
  const THREADS_CONTAINER_ATTR = 'data-codex-plus-sidebar-threads-container';
  const THREADS_HEADER_ACTIONS_ATTR = 'data-codex-plus-sidebar-threads-actions';
  const DOTS_SECTION_TOGGLE_ATTR = 'data-codex-plus-dots-section-toggle';
  const DOTS_SECTION_COLLAPSED_ATTR = 'data-codex-plus-dots-section-collapsed';
  const DOTS_SECTION_CONTENT_ATTR = 'data-codex-plus-dots-section-content';
  const PROJECT_THREADS_HIDDEN_ATTR = 'data-codex-plus-project-threads-hidden';
  const PROJECTS_SECTION_COLLAPSED_ATTR = 'data-codex-plus-projects-section-collapsed';
  const PROJECTS_LIST_HIDDEN_ATTR = 'data-codex-plus-projects-list-hidden';
  const SIDEBAR_EXPANSION_STORAGE_KEY = 'codexPlusSidebarExpansionStateV1';
  const SIDEBAR_EXPANSION_RESTORE_DELAYS_MS = [0, 100, 500, 1500, 3000, 6000, 10000];
  const SIDEBAR_EXPANSION_PERSIST_DELAY_MS = 400;
  const MARK_ALL_READ_ACTION = 'mark-all-read';
  const BUTTON_CLASS = 'border-token-border no-drag cursor-interaction flex items-center gap-1 border whitespace-nowrap select-none focus:outline-none disabled:cursor-not-allowed disabled:opacity-40 rounded-full text-token-muted-foreground enabled:hover:bg-transparent data-[state=open]:bg-transparent hover:text-token-foreground border-transparent px-2 py-0.5 text-sm leading-[18px] text-token-description-foreground hover:text-token-foreground -ml-[9px]';
  const LEGACY_TIMESTAMP_SUFFIX_SELECTOR = 'span[aria-hidden="true"].pointer-events-none.select-none.whitespace-nowrap.text-token-description-foreground';
  let startupThreadPreloadStarted = false;
  const startupThreadPreloadPromises = new Map();
  const startupThreadPreloadActiveIds = new Set();
  const startupThreadPreloadCompletedIds = new Set();
  const startupThreadPreloadFailedIds = new Set();
  const threadNavigationHydrationPromises = new Map();
  const startupThreadPreloadState = {
    phase: 'idle',
    batchSize: 0,
    completedCount: 0,
    failedCount: 0,
    lastError: '',
    threadPhases: {},
    threadTurnCounts: {},
    threadItemCounts: {},
    updatedAt: 0
  };
  const nativeThreadTitleCache = new Map();
  const threadHistoryRelationCache = new WeakMap();
  const threadTreeLayoutStyleCache = new WeakMap();
  let liveCatalogScope = null;
  let liveCatalogStateBinding = null;
  let liveCatalogStateLookupMissScope = null;
  let liveCatalogStateLookupMissFamilyBindings = null;
  let liveCatalogStateLookupMissFamilyCount = 0;
  let liveCatalogCache = null;
  let liveCatalogThreadSignature = '';
  let liveCatalogLastRefreshMs = 0;
  let liveFamilyBindingSourceScope = null;
  let liveFamilyBindingSourceFamilies = null;
  let liveFamilyBindingSource = null;
  let liveFamilyBindingAdapters = new WeakMap();
  let appScopeFallbackLastScanAt = 0;
  const ROUTER_CONTEXT_FALLBACK_INTERVAL_MS = 5000;
  let cachedRouterNavigator = null;
  let cachedRouterContextFiber = null;
  let routerFallbackLastScanAt = 0;
  let lastLiveSidebarCatalog = null;
  let lastLiveSidebarCatalogAt = 0;
  let threadListScope = null;
  let threadListManager = null;
  let threadListSnapshot = new Map();
  let clientThreadIdAliases = new Map();
  let threadListUpdatedAt = 0;
  let threadListLastAttemptAt = 0;
  let threadListRequest = null;
  let syntheticRecentRenderLimit = SYNTHETIC_RECENT_RENDER_BATCH_SIZE;
  let syntheticRecentTotalCount = 0;
  const LIVE_CATALOG_GAP_GRACE_MS = 2000;
  // The first React mount also exposes partially initialized bindings. Let
  // native rows seed Recents before reading the app catalog on a new page.
  let sidebarCatalogGuardUntil = Date.now() + LIVE_CATALOG_GAP_GRACE_MS;
  let catalogActiveThreadId = '';
  let catalogActiveThreadInitialized = false;
  let liveCatalogSubscriptionScope = null;
  let liveCatalogSubscriptions = [];
  const dirtyLiveCatalogBindings = new Set();
  const threadHydrationManagerCache = new WeakMap();
  let requestSidebarRefresh = () => {};
  let nativeProjectPagerExpansionAttempts = 0;
  const LIVE_CATALOG_FULL_REFRESH_MS = 30000;
  const LIVE_CATALOG_FORCE_REFRESH_MS = 5000;

  function shouldHoldSidebarCatalog() {
    const activeThreadId = normalizeThreadId(getActiveThreadId());
    if (!catalogActiveThreadInitialized) {
      catalogActiveThreadId = activeThreadId;
      catalogActiveThreadInitialized = true;
    } else if (activeThreadId && activeThreadId !== catalogActiveThreadId) {
      catalogActiveThreadId = activeThreadId;
      sidebarCatalogGuardUntil = Math.max(
        sidebarCatalogGuardUntil,
        Date.now() + SYNTHETIC_NAVIGATION_REVEAL_MAX_MS
      );
    }
    return Date.now() < sidebarCatalogGuardUntil;
  }
  const PAGE_START_TIME = Number(window.performance?.timeOrigin || Date.now());
  const nativeThreadUnreadStateCache = new Set();
  let cachedTaskbarUnreadThreadIds = new Set();
  let taskbarBadgeUpdateScheduled = false;
  let immediateComposerWorkingThreadId = '';
  const composerIdleThreadIds = new Set();

  function getTaskbarUnreadThreadIds() {
    // `getRecentThreadEntries` already reconciles the live catalog with the
    // native rows and updates both caches below. Do not walk every native row
    // and its React fiber tree again from the badge timer: that path is hot
    // during startup/reconciliation and can monopolize the renderer when a
    // large sidebar is mounted.
    const unreadThreadIds = new Set([
      ...cachedTaskbarUnreadThreadIds,
      ...nativeThreadUnreadStateCache
    ]);
    const addThreadId = (value) => {
      const threadId = normalizeThreadId(value);
      if (threadId) unreadThreadIds.add(threadId);
    };

    // The live catalog is cached during normal sidebar reconciliation, so this
    // timer remains cheap even while a large thread store is hydrating. Keep
    // rendered rows as a fallback while the catalog is settling and as a
    // source for the native unread dot when Codex has not exposed its
    // attention state through the catalog yet. Deduplicate by thread id so a
    // native row and its synthetic mirror count only once.
    const unreadElements = document.querySelectorAll(
      '[data-codex-plus-thread-unread="true"], [' + THREAD_UNREAD_INDICATOR_ATTR + ']'
    );
    for (const element of Array.from(unreadElements)) {
      const row = element.closest?.(
        '[' + SYNTHETIC_ROW_ATTR + '="threads"], [data-app-action-sidebar-thread-row], [data-app-action-sidebar-thread-id]'
      ) || element;
      addThreadId(row.getAttribute?.('data-codex-plus-thread-id') || getThreadIdForRow(row));
    }

    // Include store state directly. DOM and Recents caches cannot see a thread
    // whose source row is unmounted while the sidebar or its section is
    // collapsed.
    const authoritativeUnreadById = new Map();
    for (const [threadKey, record] of (liveCatalogCache?.records?.entries?.() || [])) {
      const threadId = normalizeThreadId(record?.id || threadKey);
      if (!threadId) continue;

      const attentionState = liveCatalogCache?.state?.threadAttentionStateByKey?.get?.(threadKey);
      const recordUnread = Boolean(record?.hasUnreadTurn || Number(record?.unreadCount || 0) > 0);
      const unreadKnown = attentionState === 'unread'
        || attentionState === 'read'
        || record?.unreadStateKnown === true;
      const isUnread = attentionState === 'unread'
        || (attentionState !== 'read' && recordUnread);
      if (isUnread) {
        addThreadId(threadId);
        authoritativeUnreadById.set(threadId, true);
      } else if (unreadKnown && !authoritativeUnreadById.has(threadId)) {
        authoritativeUnreadById.set(threadId, isUnread);
      }
    }
    for (const threadId of Array.from(unreadThreadIds)) {
      if (authoritativeUnreadById.get(threadId) === false) {
        unreadThreadIds.delete(threadId);
      }
    }
    // An opened thread has already been read. The conversation summary can
    // retain its previous unread flag while Codex settles its attention state,
    // so do not let that stale value inflate the taskbar badge.
    const activeThreadId = normalizeThreadId(getActiveThreadId());
    if (activeThreadId) unreadThreadIds.delete(activeThreadId);

    return unreadThreadIds;
  }

  function getTaskbarUnreadCount() {
    return getTaskbarUnreadThreadIds().size;
  }

  function getTaskbarUnreadDiagnostics() {
    const taskbarUnreadThreadIds = getTaskbarUnreadThreadIds();
    const candidateThreadIds = new Set([
      ...taskbarUnreadThreadIds,
      ...cachedTaskbarUnreadThreadIds,
      ...nativeThreadUnreadStateCache
    ]);
    const domUnreadThreadIds = new Set();
    for (const element of Array.from(document.querySelectorAll(
      '[data-codex-plus-thread-unread="true"], [' + THREAD_UNREAD_INDICATOR_ATTR + ']'
    ))) {
      const row = element.closest?.(
        '[' + SYNTHETIC_ROW_ATTR + '="threads"], [data-app-action-sidebar-thread-row], [data-app-action-sidebar-thread-id]'
      ) || element;
      const threadId = normalizeThreadId(
        row.getAttribute?.('data-codex-plus-thread-id') || getThreadIdForRow(row)
      );
      if (threadId) domUnreadThreadIds.add(threadId);
    }
    const catalogRecords = [];
    for (const [threadKey, record] of (liveCatalogCache?.records?.entries?.() || [])) {
      const threadId = normalizeThreadId(record?.id || threadKey);
      if (!threadId || !candidateThreadIds.has(threadId)) continue;
      const attentionState = liveCatalogCache?.state?.threadAttentionStateByKey?.get?.(threadKey);
      catalogRecords.push({
        id: threadId,
        attentionState: typeof attentionState === 'string' ? attentionState : null,
        unreadStateKnown: record?.unreadStateKnown === true,
        hasUnreadTurn: Boolean(record?.hasUnreadTurn),
        unreadCount: Number(record?.unreadCount || 0)
      });
    }
    return {
      ids: Array.from(taskbarUnreadThreadIds),
      activeThreadId: normalizeThreadId(getActiveThreadId()),
      cachedIds: Array.from(cachedTaskbarUnreadThreadIds),
      nativeIds: Array.from(nativeThreadUnreadStateCache),
      domIds: Array.from(domUnreadThreadIds),
      catalogRecords
    };
  }

  function getTaskbarNeedsInputThreadIds() {
    const needsInputThreadIds = new Set();
    // Refresh only bindings that store subscriptions already marked dirty.
    // Taskbar polling should use the live cache instead of rediscovering every
    // family binding in the renderer.
    refreshDirtyLiveThreadBindings();
    // Include unmounted/paged-out tasks as well as the rendered sidebar rows.
    for (const record of (liveCatalogCache?.records?.values?.() || [])) {
      if (isNeedsInputStatus(record.threadRuntimeStatus)) {
        const id = normalizeThreadId(record.id);
        if (id) needsInputThreadIds.add(id);
      }
    }
    let fallbackIndex = 0;
    const needsInputElements = document.querySelectorAll(
      '[' + THREAD_NEEDS_INPUT_ATTR + '="true"]'
    );
    for (const element of Array.from(needsInputElements)) {
      const row = element.closest?.(
        '[' + SYNTHETIC_ROW_ATTR + '="threads"], [data-app-action-sidebar-thread-row], [data-app-action-sidebar-thread-id]'
      ) || element;
      const threadId = normalizeThreadId(
        row.getAttribute?.('data-codex-plus-thread-id') || getThreadIdForRow(row)
      );
      // Keep a truthy fallback for a partially-mounted native row. The native
      // marker still represents actionable input even before Codex exposes its
      // thread id to the DOM.
      needsInputThreadIds.add(threadId || ('unknown-' + String(fallbackIndex++)));
    }
    return needsInputThreadIds;
  }

  function getTaskbarNeedsInputCount() {
    return getTaskbarNeedsInputThreadIds().size;
  }

  function getTaskbarWorkingDiagnostics() {
    if (typeof refreshDirtyLiveThreadBindings === 'function') {
      refreshDirtyLiveThreadBindings();
    }
    const threadIds = getWorkingThreadIds();
    const immediateThreadId = normalizeThreadId(immediateComposerWorkingThreadId);
    if (immediateThreadId) threadIds.add(immediateThreadId);
    const catalog = typeof getLiveSidebarCatalog === 'function' ? getLiveSidebarCatalog() : null;
    const manager = typeof getThreadHydrationManager === 'function'
      ? getThreadHydrationManager(catalog?.scope || (typeof getAppScopeFromSidebar === 'function' ? getAppScopeFromSidebar() : null))
      : null;
    // The catalog candidates are collected from Codex's store, not from the
    // mounted sidebar rows, so collapsing the sidebar does not drop them.
    const allThreadIds = Array.from(threadIds);
    const candidateIds = allThreadIds.slice(0, 100);
    const domWorkingIds = Array.from(document.querySelectorAll(
      '[data-codex-plus-thread-working="true"]'
    )).map((row) => normalizeThreadId(
      row.getAttribute?.('data-codex-plus-thread-id') || getThreadIdForRow(row)
    )).filter(Boolean).slice(0, 100);
    const threads = [];
    let workingCount = 0;

    // A live catalog can keep a conversation's runtime type at `active` after
    // its response has stopped. Prefer the thread execution API when it has a
    // definitive answer so that stale active summaries cannot hold the taskbar
    // processing icon on. Keep the runtime-status result as a fallback for
    // older Codex builds that do not expose execution state.
    for (const threadId of allThreadIds) {
      let executionState = null;
      let executionKnown = false;
      let isStreaming = null;
      let streamingKnown = false;
      try {
        executionState = manager?.getThreadExecutionState?.(threadId) || null;
        if (typeof executionState?.inProgress === 'boolean') {
          executionKnown = true;
        } else if (typeof manager?.isConversationStreaming === 'function') {
          const streaming = manager.isConversationStreaming(threadId);
          if (typeof streaming === 'boolean') {
            isStreaming = streaming;
            streamingKnown = true;
          }
        }
      } catch {
      }
      const known = executionKnown || streamingKnown;
      const runtimeWorking = threadIds.has(threadId);
      // The composer reports response-in-progress before the catalog and
      // execution manager finish reconciling the submitted turn. Treat that
      // immediate UI signal as authoritative for its own active thread. Its
      // definitive idle state also suppresses stale `active`/`loading` entries
      // that would otherwise keep the taskbar processing icon on.
      const composerWorking = threadId === immediateThreadId;
      const working = composerWorking
        ? true
        : composerIdleThreadIds.has(threadId)
          ? false
          : executionKnown
            ? executionState.inProgress === true
            : streamingKnown
              ? isStreaming === true
              : runtimeWorking;
      if (working) workingCount++;
      const liveRecord = getLiveThreadRecordById(catalog, threadId);
      const liveStatus = getLiveThreadStatus(liveRecord);
      if (threads.length < 100) {
        threads.push({
          id: threadId,
          known,
          effective_working: working,
          execution_in_progress: executionKnown ? executionState.inProgress : null,
          streaming: streamingKnown ? isStreaming : null,
          composer_idle: composerIdleThreadIds.has(threadId),
          runtime_status_type: typeof liveStatus?.type === 'string' ? liveStatus.type : null,
          native_marker: domWorkingIds.includes(threadId)
        });
      }
    }

    return {
      working_count: workingCount,
      candidate_count: allThreadIds.length,
      candidate_ids: candidateIds,
      dom_working_ids: domWorkingIds,
      manager_available: Boolean(manager),
      threads
    };
  }

  function getTaskbarWorkingThreadCount() {
    return getTaskbarWorkingDiagnostics().working_count;
  }

  function hasTaskbarNeedsInput() {
    return getTaskbarNeedsInputCount() > 0;
  }

  function updateCodexTaskbarBadge() {
    taskbarBadgeUpdateScheduled = false;
    reportTaskbarNeedsInput();
  }

  function scheduleCodexTaskbarBadgeUpdate() {
    if (taskbarBadgeUpdateScheduled) return;
    taskbarBadgeUpdateScheduled = true;
    // requestAnimationFrame can remain suspended while a desktop window is
    // minimized or behind another window. A timer still runs in that state,
    // which is required for a taskbar badge whose only purpose is to update
    // while the app is not in the foreground.
    window.setTimeout(updateCodexTaskbarBadge, 0);
  }

  let lastReportedTaskbarState = '';
  let taskbarWorkingCheckTimer = null;
  function reconcileTaskbarWorkingCheck(workingCount) {
    if (workingCount <= 0) {
      if (taskbarWorkingCheckTimer !== null) window.clearTimeout(taskbarWorkingCheckTimer);
      taskbarWorkingCheckTimer = null;
      return;
    }
    if (taskbarWorkingCheckTimer !== null) return;
    // Cancellation/error can change execution state without changing a sidebar
    // binding or DOM marker. Re-read execution until the last task stops.
    taskbarWorkingCheckTimer = window.setTimeout(() => {
      taskbarWorkingCheckTimer = null;
      reportTaskbarNeedsInput();
    }, 1000);
  }
  function reportTaskbarNeedsInput() {
    const needsInputCount = getTaskbarNeedsInputCount();
    const workingDiagnostics = getTaskbarWorkingDiagnostics();
    const workingCount = workingDiagnostics.working_count;
    reconcileTaskbarWorkingCheck(workingCount);
    const unreadCount = getTaskbarUnreadCount();
    const summary = JSON.stringify({
      needs_input: needsInputCount > 0,
      needs_input_count: needsInputCount,
      working: workingCount > 0,
      working_count: workingCount,
      unread: unreadCount > 0,
      unread_count: unreadCount
    });
    if (summary === lastReportedTaskbarState) return;
    lastReportedTaskbarState = summary;
    const state = JSON.stringify({
      needs_input: needsInputCount > 0,
      needs_input_count: needsInputCount,
      working: workingCount > 0,
      working_count: workingCount,
      working_diagnostics: workingDiagnostics,
      unread: unreadCount > 0,
      unread_count: unreadCount
    });
    window.dispatchEvent(new CustomEvent('codex-plus-taskbar-state', { detail: state }));
  }
  function handleImmediateComposerWorkingState(event) {
    const detail = event?.detail || {};
    const threadId = normalizeThreadId(detail.threadId);
    if (!threadId) return;
    if (detail.working === true) {
      immediateComposerWorkingThreadId = threadId;
      composerIdleThreadIds.delete(threadId);
    } else {
      immediateComposerWorkingThreadId = '';
      if (detail.authoritative === true) {
        composerIdleThreadIds.delete(threadId);
        composerIdleThreadIds.add(threadId);
        if (composerIdleThreadIds.size > 500) {
          composerIdleThreadIds.delete(composerIdleThreadIds.values().next().value);
        }
      }
    }
    // Update synthetic Recents immediately; it may be the only mounted row
    // for a thread whose native project section is collapsed.
    syncSyntheticThreadActiveState();
  }
  const nativeThreadWorkingCache = new Set();
  const projectClosedSuppressedThreadIds = new Set();
  const projectsSectionSuppressedThreadIds = new Set();
  let projectsSectionExpansionSuppressed = false;
  let reconciliationCache = null;
  let sidebarExpansionRestoreStarted = false;
  let sidebarExpansionRestoreInProgress = false;
  let sidebarExpansionRestoreTimer = 0;
  const sidebarExpansionRestoreClicks = new Map();
  const sidebarExpansionRestoreCancelledKeys = new Set();

  const SECTION_SPECS = [
    { key: 'threads', title: 'Recents', minVisibleCount: 5, synthetic: true },
    { key: 'projects', title: 'Projects', minVisibleCount: 3 },
    { key: 'tasks', title: 'Tasks', labels: ['Tasks', 'Chats'], minVisibleCount: 3 }
  ];

  function normalizeText(text) {
    return String(text || '').replace(/\s+/g, ' ').trim();
  }

  function createEmptySidebarExpansionState() {
    return { version: 1, sections: {}, projects: {} };
  }

  function readSidebarExpansionState() {
    const fallback = createEmptySidebarExpansionState();
    try {
      const parsed = JSON.parse(localStorage.getItem(SIDEBAR_EXPANSION_STORAGE_KEY) || 'null');
      if (!parsed || typeof parsed !== 'object') return fallback;
      const sections = parsed.sections && typeof parsed.sections === 'object'
        ? parsed.sections
        : {};
      const projects = parsed.projects && typeof parsed.projects === 'object'
        ? parsed.projects
        : {};
      return { version: 1, sections: { ...sections }, projects: { ...projects } };
    } catch {
      return fallback;
    }
  }

  function writeSidebarExpansionState(state) {
    try {
      localStorage.setItem(SIDEBAR_EXPANSION_STORAGE_KEY, JSON.stringify(state));
    } catch {}
  }

  function getStoredSidebarSectionExpansion(sectionKey) {
    const value = readSidebarExpansionState().sections[sectionKey];
    return typeof value === 'boolean' ? value : null;
  }

  function saveSidebarSectionExpansion(sectionKey, expanded) {
    if (!sectionKey || typeof expanded !== 'boolean') return;
    const state = readSidebarExpansionState();
    if (state.sections[sectionKey] === expanded) return;
    state.sections[sectionKey] = expanded;
    writeSidebarExpansionState(state);
  }

  function saveSidebarProjectExpansion(projectId, expanded) {
    const normalizedProjectId = normalizeProjectId(projectId);
    if (!normalizedProjectId || typeof expanded !== 'boolean') return;
    const state = readSidebarExpansionState();
    if (state.projects[normalizedProjectId] === expanded) return;
    state.projects[normalizedProjectId] = expanded;
    writeSidebarExpansionState(state);
  }

  function getSidebarSectionKeyForToggle(toggle) {
    if (!toggle) return '';
    if (toggle.closest('[' + SYNTHETIC_SECTION_ATTR + '="threads"]')) return 'threads';
    if (toggle.hasAttribute(DOTS_SECTION_TOGGLE_ATTR)) return 'dots';

    const section = toggle.closest('[data-app-action-sidebar-section]');
    const heading = normalizeText(
      section?.getAttribute('data-app-action-sidebar-section-heading')
      || toggle.querySelector('span')?.textContent
      || toggle.textContent
    ).toLowerCase();
    if (!heading) return '';
    if (heading === 'pinned') return 'pinned';
    if (heading === 'projects') return 'projects';
    if (heading === 'recents' || heading === 'tasks' || heading === 'chats') return 'tasks';
    return heading.replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
  }

  function getSidebarSectionToggleExpanded(toggle) {
    if (!toggle) return null;
    if (toggle.hasAttribute(DOTS_SECTION_TOGGLE_ATTR)) {
      const section = toggle.closest('[' + DOTS_SECTION_COLLAPSED_ATTR + ']');
      return section?.getAttribute(DOTS_SECTION_COLLAPSED_ATTR) === 'true' ? false : true;
    }
    const section = toggle.closest('[data-app-action-sidebar-section]');
    const collapsed = section?.getAttribute('data-app-action-sidebar-section-collapsed');
    if (collapsed === 'true') return false;
    if (collapsed === 'false') return true;
    const ariaExpanded = toggle.getAttribute('aria-expanded');
    return ariaExpanded === 'true' ? true : ariaExpanded === 'false' ? false : null;
  }

  function findSidebarSectionToggle(sectionKey) {
    const nativeToggle = Array.from(document.querySelectorAll('[data-app-action-sidebar-section-toggle]'))
      .find((toggle) => getSidebarSectionKeyForToggle(toggle) === sectionKey);
    if (nativeToggle) return nativeToggle;
    if (sectionKey === 'dots') return document.querySelector('[' + DOTS_SECTION_TOGGLE_ATTR + ']');
    return null;
  }

  function getPinnedSectionToggleTemplate() {
    return document.querySelector('[data-app-action-sidebar-section-heading="Pinned"] [data-app-action-sidebar-section-toggle]')
      || document.querySelector('[data-app-action-sidebar-section-heading="Projects"] [data-app-action-sidebar-section-toggle]');
  }

  function cloneSidebarSectionToggle(label) {
    const template = getPinnedSectionToggleTemplate();
    const toggle = template ? template.cloneNode(true) : document.createElement('button');
    toggle.type = 'button';
    toggle.removeAttribute('data-app-action-sidebar-section-toggle');
    toggle.removeAttribute('aria-describedby');
    toggle.removeAttribute('aria-disabled');
    toggle.removeAttribute('aria-roledescription');
    toggle.removeAttribute('data-state');

    if (template) {
      const computed = getComputedStyle(template);
      for (const property of ['font-family', 'font-size', 'font-weight', 'line-height']) {
        toggle.style.setProperty(property, computed.getPropertyValue(property));
      }
    }
    toggle.classList.add('text-sm', 'font-medium', 'text-tertiary', 'browser:leading-4.5');

    let labelSpan = toggle.querySelector('span');
    if (!labelSpan) {
      labelSpan = document.createElement('span');
      labelSpan.className = 'min-w-0 truncate';
      toggle.prepend(labelSpan);
    }
    labelSpan.textContent = label;
    toggle.setAttribute('aria-expanded', 'true');
    toggle.setAttribute('aria-label', 'Hide ' + label + ' list');
    toggle.title = 'Hide ' + label + ' list';

    const icon = toggle.querySelector('svg');
    if (icon) {
      icon.classList.remove('-rotate-90');
      icon.classList.add('opacity-100');
    }
    return toggle;
  }

  function syncDotsSectionToggle(toggle, collapsed) {
    if (!toggle) return;
    const nextLabel = (collapsed ? 'Show' : 'Hide') + ' Dots list';
    toggle.setAttribute('aria-expanded', collapsed ? 'false' : 'true');
    toggle.setAttribute('aria-label', nextLabel);
    toggle.title = nextLabel;
    const icon = toggle.querySelector('svg');
    if (icon) {
      icon.classList.toggle('-rotate-90', collapsed);
      icon.classList.add('opacity-100');
    }
  }

  function alignSidebarSectionLabels() {
    const toggles = Array.from(document.querySelectorAll(
      '[data-app-action-sidebar-section-toggle], [' + DOTS_SECTION_TOGGLE_ATTR + '], [' + THREADS_HEADER_ATTR + '] > button'
    ));
    // Synthetic headers have different wrappers. Align their label starts to
    // the native Projects label, keeping each disclosure icon beside its name.
    const referenceLabel = document.querySelector(
      '[data-app-action-sidebar-section-heading="Projects"] [data-app-action-sidebar-section-toggle] span'
    );
    if (referenceLabel) {
      const labelLeft = referenceLabel.getBoundingClientRect().left;
      for (const toggle of toggles) {
        if (toggle.hasAttribute('data-app-action-sidebar-section-toggle')) continue;
        toggle.style.position = 'relative';
        toggle.style.left = '0px';
        const label = toggle.querySelector('span');
        if (label) toggle.style.left = (labelLeft - label.getBoundingClientRect().left) + 'px';
      }
    }
  }

  function ensureDotsSectionToggle() {
    let section = document.querySelector('[data-codex-plus-dots-section]')
      || Array.from(document.querySelectorAll('[data-app-action-sidebar-section]')).find((candidate) => {
      const heading = normalizeText(candidate.getAttribute('data-app-action-sidebar-section-heading')).toLowerCase();
      return heading === 'dots' || heading === 'my dots';
    });
    if (!section) {
      const title = getSidebarSectionTitle(document, 'Dots') || getSidebarSectionTitle(document, 'My dots');
      section = getSectionShellFromTitle(title);
    }
    if (!section) {
      const dotButton = Array.from(document.querySelectorAll('nav[aria-label="Home"] button'))
        .find((candidate) => textOf(candidate).toLowerCase() === 'dot');
      const dotRow = dotButton?.closest('[role="listitem"]');
      const dotList = dotRow?.parentElement?.getAttribute('role') === 'list' ? dotRow.parentElement : null;
      const sectionList = dotList?.parentElement;
      const sectionTemplate = document.querySelector('[data-app-action-sidebar-section]');
      const headerTemplate = sectionTemplate?.querySelector('[data-app-action-sidebar-section-toggle]')?.closest('[class*="heading-"]');
      if (!dotList || !sectionList) return;

      section = document.createElement('section');
      section.className = sectionTemplate?.className || 'relative px-row-x';
      section.setAttribute('data-codex-plus-dots-section', 'true');

      const header = headerTemplate?.cloneNode(false) || document.createElement('div');
      if (!headerTemplate) header.className = 'flex min-h-[var(--height-token-row)] items-center ps-[var(--padding-row-x)]';
      sectionList.insertBefore(section, dotList);
      section.append(header);
    }
    if (!section) return;

    // Keep Codex's React-owned Dot row in its original list. Moving that list
    // under a synthetic section can make React discard the section on remount.
    if (section.hasAttribute('data-codex-plus-dots-section')) {
      const dotButton = Array.from(document.querySelectorAll('nav[aria-label="Home"] button'))
        .find((candidate) => textOf(candidate).toLowerCase() === 'dot');
      const dotList = dotButton?.closest('[role="listitem"]')?.parentElement;
      if (dotList?.getAttribute('role') === 'list' && dotList.parentElement) {
        if (section.parentElement !== dotList.parentElement || section.nextSibling !== dotList) {
          dotList.parentElement.insertBefore(section, dotList);
        }
        dotList.setAttribute(DOTS_SECTION_CONTENT_ATTR, 'true');
      }
    }

    const nativeToggle = section.querySelector('[data-app-action-sidebar-section-toggle]');
    if (nativeToggle) return;

    let header = section.querySelector('[class*="group/nav-section-title"], h2, h3') || section.firstElementChild;
    if (!header) return;
    let toggle = section.querySelector('[' + DOTS_SECTION_TOGGLE_ATTR + ']');
    if (!toggle) {
      toggle = cloneSidebarSectionToggle('Dots');
      toggle.setAttribute(DOTS_SECTION_TOGGLE_ATTR, 'true');
      header.replaceChildren(toggle);
      toggle.addEventListener('click', (event) => {
        event.preventDefault();
        event.stopPropagation();
        const expanded = section.getAttribute(DOTS_SECTION_COLLAPSED_ATTR) !== 'true';
        section.setAttribute(DOTS_SECTION_COLLAPSED_ATTR, expanded ? 'true' : 'false');
        toggle.setAttribute('aria-expanded', expanded ? 'false' : 'true');
        toggle.setAttribute('aria-label', (expanded ? 'Show' : 'Hide') + ' Dots list');
        toggle.title = (expanded ? 'Show' : 'Hide') + ' Dots list';
        syncDotsSectionToggle(toggle, expanded);
        saveSidebarSectionExpansion('dots', !expanded);
      });
    }

    for (const child of Array.from(section.children)) {
      if (child !== header && !child.contains(header)) child.setAttribute(DOTS_SECTION_CONTENT_ATTR, 'true');
    }
    if (!document.getElementById('codex-plus-dots-collapse-style')) {
      const style = document.createElement('style');
      style.id = 'codex-plus-dots-collapse-style';
      style.textContent = '[' + DOTS_SECTION_COLLAPSED_ATTR + '="true"] [' + DOTS_SECTION_CONTENT_ATTR + '], '
        + '[' + DOTS_SECTION_COLLAPSED_ATTR + '="true"] + [' + DOTS_SECTION_CONTENT_ATTR + '] { display: none !important; }';
      (document.head || document.documentElement).appendChild(style);
    }

    const storedExpanded = getStoredSidebarSectionExpansion('dots');
    if (storedExpanded !== null && section.getAttribute(DOTS_SECTION_COLLAPSED_ATTR) !== String(!storedExpanded)) {
      section.setAttribute(DOTS_SECTION_COLLAPSED_ATTR, storedExpanded ? 'false' : 'true');
    }
    const collapsed = section.getAttribute(DOTS_SECTION_COLLAPSED_ATTR) === 'true';
    syncDotsSectionToggle(toggle, collapsed);
  }

  function getSidebarProjectExpanded(projectRow) {
    if (!projectRow) return null;
    const ariaExpanded = projectRow.getAttribute('aria-expanded');
    if (ariaExpanded === 'true') return true;
    if (ariaExpanded === 'false') return false;
    const collapsed = projectRow.getAttribute('data-app-action-sidebar-project-collapsed');
    return collapsed === 'true' ? false : collapsed === 'false' ? true : null;
  }

  function findSidebarProjectRow(projectId) {
    const normalizedProjectId = normalizeProjectId(projectId);
    if (!normalizedProjectId) return null;
    return Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]'))
      .find((row) => normalizeProjectId(getProjectIdForRow(row)) === normalizedProjectId) || null;
  }

  function persistSidebarExpansionAfterNativeClick(target) {
    if (sidebarExpansionRestoreInProgress) return;
    const sectionToggle = target?.closest?.('[data-app-action-sidebar-section-toggle]');
    if (sectionToggle) {
      const sectionKey = getSidebarSectionKeyForToggle(sectionToggle);
      if (sectionKey) {
        sidebarExpansionRestoreCancelledKeys.add('section:' + sectionKey);
        window.setTimeout(() => {
          if (sidebarExpansionRestoreInProgress) return;
          const currentToggle = findSidebarSectionToggle(sectionKey) || sectionToggle;
          saveSidebarSectionExpansion(sectionKey, getSidebarSectionToggleExpanded(currentToggle));
        }, SIDEBAR_EXPANSION_PERSIST_DELAY_MS);
      }
      return;
    }

    const projectRow = target?.closest?.('[data-app-action-sidebar-project-row]');
    if (!projectRow || target.closest?.('button, a, [role="menuitem"]')) return;
    const projectId = getProjectIdForRow(projectRow);
    const normalizedProjectId = normalizeProjectId(projectId);
    if (!normalizedProjectId) return;
    sidebarExpansionRestoreCancelledKeys.add('project:' + normalizedProjectId);
    window.setTimeout(() => {
      if (sidebarExpansionRestoreInProgress) return;
      saveSidebarProjectExpansion(projectId, getSidebarProjectExpanded(findSidebarProjectRow(projectId) || projectRow));
    }, SIDEBAR_EXPANSION_PERSIST_DELAY_MS);
  }

  function installSidebarExpansionPersistence() {
    if (document.__codexPlusSidebarExpansionPersistenceInstalled) return;
    document.__codexPlusSidebarExpansionPersistenceInstalled = true;
    document.addEventListener('click', (event) => {
      persistSidebarExpansionAfterNativeClick(event.target);
    }, true);
  }

  function applyStoredSyntheticSectionExpansion(shell, sectionKey) {
    const storedExpanded = getStoredSidebarSectionExpansion(sectionKey);
    if (storedExpanded === null || !shell) return;
    shell.setAttribute(COLLAPSED_ATTR, storedExpanded ? 'false' : 'true');
  }

  function restoreSidebarExpansionState() {
    const state = readSidebarExpansionState();
    const pendingKeys = [];
    sidebarExpansionRestoreInProgress = true;
    try {
      for (const [sectionKey, desiredExpanded] of Object.entries(state.sections)) {
        if (typeof desiredExpanded !== 'boolean' || sidebarExpansionRestoreCancelledKeys.has('section:' + sectionKey)) continue;
        const toggle = findSidebarSectionToggle(sectionKey);
        if (!toggle) {
          pendingKeys.push('section:' + sectionKey);
          continue;
        }
        const currentExpanded = getSidebarSectionToggleExpanded(toggle);
        if (currentExpanded === null || currentExpanded === desiredExpanded) continue;
        const restoreKey = 'section:' + sectionKey;
        const previousClick = sidebarExpansionRestoreClicks.get(restoreKey);
        if (!previousClick || previousClick.element !== toggle) {
          sidebarExpansionRestoreClicks.set(restoreKey, { element: toggle, at: Date.now() });
          toggle.click();
        }
        pendingKeys.push(restoreKey);
      }

      for (const [projectId, desiredExpanded] of Object.entries(state.projects)) {
        if (typeof desiredExpanded !== 'boolean' || sidebarExpansionRestoreCancelledKeys.has('project:' + projectId)) continue;
        const projectRow = findSidebarProjectRow(projectId);
        if (!projectRow) {
          pendingKeys.push('project:' + projectId);
          continue;
        }
        const currentExpanded = getSidebarProjectExpanded(projectRow);
        if (currentExpanded === null || currentExpanded === desiredExpanded) continue;
        const restoreKey = 'project:' + projectId;
        const previousClick = sidebarExpansionRestoreClicks.get(restoreKey);
        if (!previousClick || previousClick.element !== projectRow) {
          sidebarExpansionRestoreClicks.set(restoreKey, { element: projectRow, at: Date.now() });
          projectRow.click();
        }
        pendingKeys.push(restoreKey);
      }
    } finally {
      sidebarExpansionRestoreInProgress = false;
    }
    return pendingKeys.length === 0;
  }

  function startSidebarExpansionRestore() {
    if (sidebarExpansionRestoreStarted) return;
    sidebarExpansionRestoreStarted = true;
    let attempt = 0;
    const run = () => {
      sidebarExpansionRestoreTimer = 0;
      if (restoreSidebarExpansionState() || attempt >= SIDEBAR_EXPANSION_RESTORE_DELAYS_MS.length - 1) return;
      attempt += 1;
      sidebarExpansionRestoreTimer = window.setTimeout(run, SIDEBAR_EXPANSION_RESTORE_DELAYS_MS[attempt]);
    };
    sidebarExpansionRestoreTimer = window.setTimeout(run, SIDEBAR_EXPANSION_RESTORE_DELAYS_MS[0]);
  }

  function getReconciliationValue(key, createValue) {
    if (!reconciliationCache) return createValue();
    if (!reconciliationCache.has(key)) {
      reconciliationCache.set(key, createValue());
    }
    return reconciliationCache.get(key);
  }

  function getReconciliationRowValue(key, row, createValue) {
    if (!reconciliationCache || !row) return createValue();
    let rowCache = reconciliationCache.get(key);
    if (!rowCache) {
      rowCache = new WeakMap();
      reconciliationCache.set(key, rowCache);
    }
    if (!rowCache.has(row)) rowCache.set(row, createValue());
    return rowCache.get(row);
  }

  function textOf(element) {
    // Sidebar labels are data. innerText forces layout after each preceding
    // row write, turning a single reconciliation into repeated full layouts.
    return normalizeText(element?.textContent ?? element?.innerText ?? '');
  }

  function getSidebarSectionTitle(scopeDoc, label) {
    // The toggle now includes visually hidden keyboard instructions.
    return Array.from(scopeDoc.querySelectorAll(SECTION_SELECTOR)).find((title) =>
      textOf(title.matches('[data-app-action-sidebar-section-toggle]') ? title.querySelector('span') || title : title) === label
    ) || null;
  }

  function getNativeRecentsSectionShell(scopeDoc) {
    const syntheticSectionSelector = '[' + SYNTHETIC_SECTION_ATTR + ']';
    const nativeSection = Array.from(scopeDoc.querySelectorAll('[data-app-action-sidebar-section]')).find((section) => {
      if (section.closest(syntheticSectionSelector)) return false;
      const heading = normalizeText(section.getAttribute('data-app-action-sidebar-section-heading'));
      return heading === 'Recents' || heading === 'Recents by Codex';
    });
    if (nativeSection) return nativeSection;

    const nativeTitle = Array.from(scopeDoc.querySelectorAll(SECTION_SELECTOR)).find((title) => {
      if (title.closest(syntheticSectionSelector)) return false;
      const label = textOf(title);
      return label === 'Recents' || label === 'Recents by Codex';
    });
    const shell = getSectionShellFromTitle(nativeTitle);
    return shell && !shell.closest(syntheticSectionSelector) ? shell : null;
  }

  function renameNativeRecentsHeading() {
    const syntheticSectionSelector = '[' + SYNTHETIC_SECTION_ATTR + ']';
    const nativeRecentsLabels = new Set(['Recents', 'Recents by Codex']);

    for (const element of Array.from(document.querySelectorAll('*'))) {
      if (element.closest(syntheticSectionSelector)) continue;
      if (element.children.length > 0 || !nativeRecentsLabels.has(textOf(element))) continue;

      element.textContent = 'Tasks';
      const sectionButton = element.closest('button');
      if (sectionButton) {
        const ariaLabel = sectionButton.getAttribute('aria-label');
        if (ariaLabel) sectionButton.setAttribute('aria-label', ariaLabel.replace(/Recents(?: by Codex)?/g, 'Tasks'));
      }
    }
  }

  function getSidebarSectionListByLabel(scopeDoc, labels) {
    const normalizedLabels = (Array.isArray(labels) ? labels : [labels]).map((label) => normalizeText(label)).filter(Boolean);
    if (normalizedLabels.length === 0) return null;

    return Array.from(scopeDoc.querySelectorAll('[role="list"]')).find((list) => {
      const ariaLabel = normalizeText(list.getAttribute('aria-label'));
      return ariaLabel && normalizedLabels.includes(ariaLabel);
    }) || null;
  }

  function getNonSyntheticSidebarSectionListByLabel(scopeDoc, labels) {
    const normalizedLabels = (Array.isArray(labels) ? labels : [labels]).map((label) => normalizeText(label)).filter(Boolean);
    if (normalizedLabels.length === 0) return null;

    return Array.from(scopeDoc.querySelectorAll('[role="list"]')).find((list) => {
      const ariaLabel = normalizeText(list.getAttribute('aria-label'));
      return ariaLabel && normalizedLabels.includes(ariaLabel) && !list.hasAttribute(SYNTHETIC_LIST_ATTR);
    }) || null;
  }

  function getSidebarSectionLists(scopeDoc, predicate) {
    return Array.from(scopeDoc.querySelectorAll('[role="list"]')).filter((list) => {
      const ariaLabel = normalizeText(list.getAttribute('aria-label'));
      return ariaLabel && predicate(ariaLabel, list);
    });
  }

  function getSectionShellFromTitle(title) {
    return title?.closest('[data-app-action-sidebar-section]')
      || title?.parentElement
      || null;
  }

  function getSidebarSectionList(title) {
    if (!title) return null;
    const sectionContainer = title.closest?.('[data-app-action-sidebar-section]')
      || title.closest?.('[class*="group/section"]')
      || title.parentElement?.parentElement;
    if (sectionContainer) {
      const list = sectionContainer.querySelector('[role="list"]');
      if (list && !list.hasAttribute(SYNTHETIC_LIST_ATTR)) return list;
    }

    const container = title?.parentElement?.children?.[1];
    if (!container) return null;

    const directList = container.firstElementChild?.firstElementChild;
    if (directList && directList.getAttribute('role') === 'list') {
      return directList;
    }

    const fallbackList = container.querySelector('[role="list"]');
    return fallbackList && fallbackList.getAttribute('role') === 'list' ? fallbackList : null;
  }

  function getSidebarObserverRoot() {
    return document.querySelector(SIDEBAR_ROOT_SELECTOR);
  }

  function resolveSidebarSectionList(spec) {
    if (spec.key === 'tasks') {
      const nativeTasksList = Array.from(document.querySelectorAll('[role="list"]')).find((list) => {
        if (list.hasAttribute(SYNTHETIC_LIST_ATTR)) return false;
        const parentSection = list.closest('[data-app-action-sidebar-section]');
        if (parentSection) {
          const toggle = parentSection.querySelector('[data-app-action-sidebar-section-toggle]');
          const sectionKey = getSidebarSectionKeyForToggle(toggle);
          if (sectionKey === 'tasks') return true;
          if (sectionKey === 'pinned' || sectionKey === 'projects') return false;
        }
        const shellText = normalizeText(list.parentElement?.parentElement?.innerText || '');
        return shellText.startsWith('Tasks ')
          || shellText.startsWith('Tasks\n');
      });
      if (nativeTasksList) return nativeTasksList;
    }

    const directList = getSidebarSectionListByLabel(document, spec.labels);
    if (directList) return directList;

    if (!spec.title) return null;
    const heading = getSidebarSectionTitle(document, spec.title);
    return getSidebarSectionList(heading);
  }

  function isNativeSidebarPagerRow(row) {
    if (!row || row.hasAttribute(PAGER_ATTR)) return false;
    if (getProjectIdForRow(row) || getThreadIdForRow(row)) return false;

    return Array.from(row.querySelectorAll('button')).some((button) => {
      const label = normalizeText(button.textContent);
      return label === 'Show more' || label === 'Show less';
    });
  }

  function getSidebarRows(sectionList) {
    return Array.from(sectionList?.children || []).filter((row) => {
      return row.getAttribute('role') === 'listitem'
        && !row.hasAttribute(PAGER_ATTR)
        && !isNativeSidebarPagerRow(row);
    });
  }

  function getNativeProjectPagerRow(sectionList) {
    return Array.from(sectionList?.children || [])
      .find((row) => row.getAttribute('role') === 'listitem' && isNativeSidebarPagerRow(row)) || null;
  }

  function getSidebarPagerRow(sectionList) {
    return Array.from(sectionList?.children || [])
      .find((row) => row.hasAttribute(PAGER_ATTR) || isNativeSidebarPagerRow(row)) || null;
  }

  function hideNativeProjectPagerRow(row) {
    if (!row) return;
    row.hidden = true;
    row.setAttribute('aria-hidden', 'true');
    row.style.setProperty('display', 'none', 'important');
    row.style.setProperty('visibility', 'hidden', 'important');
    row.style.setProperty('pointer-events', 'none', 'important');
  }

  function expandNativeProjectPager(sectionList) {
    const pagerRow = getNativeProjectPagerRow(sectionList);
    if (!pagerRow) return false;

    const showMoreButton = Array.from(pagerRow.querySelectorAll('button')).find((button) => {
      return normalizeText(button.textContent) === 'Show more'
        && !button.hidden
        && getComputedStyle(button).display !== 'none';
    });
    const canExpand = Boolean(
      showMoreButton
      && nativeProjectPagerExpansionAttempts < NATIVE_PROJECT_PAGER_MAX_EXPANSIONS
    );
    if (canExpand) {
      nativeProjectPagerExpansionAttempts += 1;
      showMoreButton.click();
    }
    hideNativeProjectPagerRow(pagerRow);
    return canExpand;
  }

  function normalizeProjectId(value) {
    return String(value || '').trim().replace(/\//g, '\\').replace(/\\+$/g, '').toLowerCase();
  }

  function normalizeThreadId(value) {
    return String(value || '').trim().toLowerCase().replace(/^(?:local|remote):/, '');
  }

  function normalizeThreadRelationId(value) {
    const raw = String(value || '').trim();
    const match = raw.match(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i);
    return normalizeThreadId(match ? match[0] : raw);
  }

  function addThreadRelationId(target, value, currentThreadId) {
    const candidate = typeof value === 'object' && value !== null
      ? value.id || value.threadId || value.conversationId
      : value;
    const threadId = normalizeThreadRelationId(candidate);
    if (threadId && threadId !== normalizeThreadRelationId(currentThreadId)) {
      target.add(threadId);
    }
  }

  function getThreadHistoryRelations(turnHistory, currentThreadId) {
    if (!turnHistory || typeof turnHistory !== 'object') {
      return { parentThreadId: '', createdThreadIds: [] };
    }

    const generation = turnHistory.history?.generation ?? null;
    const cached = threadHistoryRelationCache.get(turnHistory);
    if (cached && cached.generation === generation) return cached.relations;

    const parentIds = new Set();
    const createdThreadIds = new Set();
    const root = turnHistory.history?.entitiesByKey || turnHistory.history || turnHistory;
    const stack = [{ value: root, key: '' }];
    const seen = new WeakSet();
    let visited = 0;

    const addParentId = (value) => addThreadRelationId(parentIds, value, currentThreadId);
    const addCreatedThreadIdsFromFinalAnswer = (text) => {
      let insideCodeFence = false;
      let codeFenceMarker = '';
      let codeFenceLength = 0;
      for (const line of String(text || '').split(/\r?\n/)) {
        const fence = line.match(/^\s*(`{3,}|~{3,})/);
        if (fence) {
          const marker = fence[1][0];
          if (!insideCodeFence) {
            insideCodeFence = true;
            codeFenceMarker = marker;
            codeFenceLength = fence[1].length;
          } else if (marker === codeFenceMarker && fence[1].length >= codeFenceLength) {
            insideCodeFence = false;
            codeFenceMarker = '';
            codeFenceLength = 0;
          }
          continue;
        }
        if (insideCodeFence) continue;

        // Codex emits a standalone directive in the final answer after a
        // successful create_thread call. Ignore quoted prose and code samples
        // elsewhere in history so they cannot create false parent-child links.
        const createdThread = line.match(/^\s*::created-thread\{\s*(?:threadId|clientThreadId)\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s}]+))\s*\}\s*$/);
        if (createdThread) {
          addThreadRelationId(
            createdThreadIds,
            createdThread[1] || createdThread[2] || createdThread[3],
            currentThreadId
          );
        }
      }
    };
    const scanText = (value) => {
      if (typeof value !== 'string') return;

      const sourceTagPattern = /<(?:source_thread_id|parent_thread_id)\b[^>]*>\s*([^<\s]+)\s*<\/(?:source_thread_id|parent_thread_id)\s*>/gi;
      for (const match of value.matchAll(sourceTagPattern)) addParentId(match[1]);

      const sourceJsonPattern = /["'](?:source_thread_id|sourceThreadId|parent_thread_id|parentThreadId)["']\s*:\s*["']([^"']+)["']/gi;
      for (const match of value.matchAll(sourceJsonPattern)) addParentId(match[1]);

      // Do not infer relations from arbitrary message text: a
      // `::created-thread` marker can be quoted. Standalone final-answer
      // directives are handled separately above.
    };

    while (stack.length > 0 && visited < 50000) {
      const current = stack.pop();
      const value = current?.value;
      visited += 1;
      if (typeof value === 'string') {
        scanText(value);
        continue;
      }
      if (!value || typeof value !== 'object' || seen.has(value)) continue;
      seen.add(value);

      const itemType = String(value.type || '').toLowerCase();
      const itemPhase = String(value.phase || '').toLowerCase().replace(/[\s-]+/g, '_');
      if (
        (itemType === 'agentmessage' || itemType === 'assistantmessage')
        && (itemPhase === 'final_answer' || itemPhase === 'final')
        && typeof value.text === 'string'
      ) {
        addCreatedThreadIdsFromFinalAnswer(value.text);
      }

      if (value instanceof Map) {
        for (const [key, child] of value.entries()) {
          stack.push({ value: child, key: String(key || '') });
        }
        continue;
      }

      for (const [key, child] of Object.entries(value)) {
        const normalizedKey = String(key).replace(/[-_]/g, '').toLowerCase();
        if (normalizedKey === 'sourcethreadid' || normalizedKey === 'parentthreadid') {
          addParentId(child);
        }
        stack.push({ value: child, key });
      }
    }

    const relations = {
      parentThreadId: Array.from(parentIds)[0] || '',
      createdThreadIds: Array.from(createdThreadIds)
    };
    threadHistoryRelationCache.set(turnHistory, { generation, relations });
    return relations;
  }

  function getThreadRecordRelations(task, conversation) {
    const currentThreadId = normalizeThreadRelationId(conversation?.id || conversation?.conversationId);
    const directParentId = normalizeThreadRelationId(
      conversation?.parentThreadId
      || conversation?.parent_thread_id
      || conversation?.sourceThreadId
      || conversation?.source_thread_id
      || conversation?.parentThread?.id
      || task?.parentThreadId
      || task?.parent_thread_id
      || task?.sourceThreadId
      || task?.source_thread_id
      || task?.parentThread?.id
      || conversation?.forkedFromId
      || task?.forkedFromId
    );
    const historyRelations = getThreadHistoryRelations(conversation?.turnHistory || task?.turnHistory, currentThreadId);
    return {
      parentThreadId: directParentId || historyRelations.parentThreadId,
      createdThreadIds: historyRelations.createdThreadIds
    };
  }

  function getProjectIdForRow(row) {
    if (!row) return '';
    return getReconciliationRowValue('projectIdForRow', row, () => {
      const direct = row.getAttribute('data-app-action-sidebar-project-id');
      if (direct) return direct;
      const nested = row.querySelector('[data-app-action-sidebar-project-id]');
      return nested ? nested.getAttribute('data-app-action-sidebar-project-id') : '';
    });
  }

  function getThreadIdForRow(row) {
    if (!row) return '';
    return getReconciliationRowValue('threadIdForRow', row, () => {
      const control = row.hasAttribute('data-app-action-sidebar-thread-id')
        ? row : row.querySelector('[data-app-action-sidebar-thread-id]');
      const id = control?.getAttribute('data-app-action-sidebar-thread-id') || '';
      const persisted = control?.getAttribute('data-sidebar-archive-thread-id');
      return persisted && normalizeThreadId(id).startsWith('client-new-thread:') ? persisted : id;
    });
  }

  // Remote project rows keep their metadata in React props, not in the DOM.
  function getReactFiberForElement(element) {
    if (!element) return null;
    const fiberKey = Object.keys(element).find((key) => key.startsWith('__reactFiber$'));
    return fiberKey ? element[fiberKey] : null;
  }

  function getReactFiberCandidates(element) {
    const fibers = [];
    const seen = new Set();
    const add = (candidate) => {
      const fiber = getReactFiberForElement(candidate);
      if (fiber && !seen.has(fiber)) {
        seen.add(fiber);
        fibers.push(fiber);
      }
    };

    add(element);
    for (const descendant of Array.from(element?.querySelectorAll('*') || [])) {
      add(descendant);
    }
    return fibers;
  }

  function getReactThreadStatusState(row) {
    const threadId = normalizeThreadId(getThreadIdForRow(row));
    for (const fiber of getReactFiberCandidates(row)) {
      let currentFiber = fiber;
      let fiberDepth = 0;
      while (currentFiber && fiberDepth < 40) {
        const statusState = currentFiber.memoizedProps?.statusState;
        if (statusState && typeof statusState.type === 'string') {
          // A project list can render several thread rows below a shared
          // status-bearing component. Do not inherit that component's state
          // for every sibling: only accept the status owner whose data
          // attributes identify this exact thread.
          const statusThreadId = normalizeThreadId(
            currentFiber.memoizedProps?.dataAttributes?.['data-app-action-sidebar-thread-id']
          );
          if (threadId && statusThreadId === threadId) return statusState;
        }
        currentFiber = currentFiber.return;
        fiberDepth += 1;
      }
    }
    return null;
  }

  function getNativeThreadRows() {
    const rows = new Set();
    const candidates = document.querySelectorAll(
      '[data-app-action-sidebar-thread-row], [data-app-action-sidebar-thread-id]'
    );
    for (const candidate of Array.from(candidates)) {
      if (candidate.closest('[' + SYNTHETIC_ROW_ATTR + '="threads"]')) continue;
      // Project thread buttons can be nested inside one project-level
      // listitem. Prefer the actual thread row so every nested thread keeps
      // its own id, title, and unread state.
      const row = candidate.closest('[data-app-action-sidebar-thread-row]') || candidate;
      if (getThreadIdForRow(row)) {
        rows.add(row);
      }
    }
    return Array.from(rows);
  }

  function getNativeThreadRowsByThreadId() {
    const rows = new Map();
    for (const nativeRow of getNativeThreadRows()) {
      const threadId = normalizeThreadId(getThreadIdForRow(nativeRow));
      if (!threadId) continue;
      rows.set(threadId, nativeRow);
    }
    return rows;
  }

  function getNativeThreadTemplatesByThreadId() {
    const templates = new Map();
    for (const [threadId, nativeRow] of getNativeThreadRowsByThreadId()) {

      // Clone the thread's own listitem, not an unrelated first row. The
      // listitem preserves the exact native status rail for this thread while
      // keeping the synthetic row's outer structure intact.
      const template = nativeRow.closest?.('[role="listitem"]') || nativeRow;
      if (template.closest?.('[' + SYNTHETIC_ROW_ATTR + '="threads"]')) continue;
      templates.set(threadId, template);
    }
    return templates;
  }

  function getWorkingThreadIds() {
    const workingThreadIds = new Set();
    const liveStatusKnownThreadIds = new Set();
    const definitiveIdleThreadIds = new Set();
    refreshDirtyLiveThreadBindings();
    for (const record of liveCatalogCache?.records?.values?.() || []) {
      const threadId = normalizeThreadId(record?.id || record?.key);
      const liveStatus = getLiveThreadStatus(record);
      const statusType = liveStatus?.type;
      if (threadId && statusType) {
        liveStatusKnownThreadIds.add(threadId);
      }
      if (threadId && isWorkingThreadStatus(liveStatus)) {
        workingThreadIds.add(threadId);
      } else if (threadId && statusType && statusType !== 'notLoaded') {
        nativeThreadWorkingCache.delete(threadId);
      }
    }

    // Runtime status summaries can lag behind the thread execution manager.
    // Recents may be the only mounted row when Tasks/Projects is collapsed, so
    // use the manager's definitive state for the route's current conversation
    // as well as the native row status. In particular, an explicit idle answer
    // must clear a stale `active` or `loading` summary before it reaches the
    // synthetic Recents spinner.
    const activeThreadId = normalizeThreadId(getActiveThreadId());
    if (activeThreadId) {
      const scope = liveCatalogCache?.scope || getAppScopeFromSidebar();
      const manager = getThreadHydrationManager(scope);
      try {
        const executionState = manager?.getThreadExecutionState?.(activeThreadId) || null;
        if (typeof executionState?.inProgress === 'boolean') {
          if (executionState.inProgress) workingThreadIds.add(activeThreadId);
          else {
            definitiveIdleThreadIds.add(activeThreadId);
            workingThreadIds.delete(activeThreadId);
            nativeThreadWorkingCache.delete(activeThreadId);
          }
        } else if (typeof manager?.isConversationStreaming === 'function') {
          const streaming = manager.isConversationStreaming(activeThreadId);
          if (typeof streaming === 'boolean') {
            if (streaming) workingThreadIds.add(activeThreadId);
            else {
              definitiveIdleThreadIds.add(activeThreadId);
              workingThreadIds.delete(activeThreadId);
              nativeThreadWorkingCache.delete(activeThreadId);
            }
          }
        }
      } catch {
        // Keep the runtime-status fallback when this Codex build does not
        // expose readable execution state for the active conversation.
      }
    }

    for (const threadId of nativeThreadWorkingCache) {
      if (!liveStatusKnownThreadIds.has(threadId)) {
        workingThreadIds.add(threadId);
      }
    }

    for (const row of getNativeThreadRows()) {
      const threadId = normalizeThreadId(getThreadIdForRow(row));
      const statusState = getReactThreadStatusState(row);
      if (!threadId || !statusState?.type) continue;

      const hasUnread = Boolean(
        statusState.unread || Number(statusState.unreadCount || 0) > 0
      );
      if (hasUnread) {
        nativeThreadUnreadStateCache.add(threadId);
      } else if (statusState.unread === false || statusState.unreadCount !== undefined) {
        nativeThreadUnreadStateCache.delete(threadId);
      }

      if (statusState?.type === 'loading'
        && !liveStatusKnownThreadIds.has(threadId)
        && !definitiveIdleThreadIds.has(threadId)) {
        nativeThreadWorkingCache.add(threadId);
        workingThreadIds.add(threadId);
      } else {
        nativeThreadWorkingCache.delete(threadId);
      }
    }
    const immediateThreadId = normalizeThreadId(immediateComposerWorkingThreadId);
    if (immediateThreadId) workingThreadIds.add(immediateThreadId);
    for (const [clientThreadId, persistedThreadId] of clientThreadIdAliases) {
      if (!workingThreadIds.has(clientThreadId)) continue;
      workingThreadIds.delete(clientThreadId);
      workingThreadIds.add(persistedThreadId);
    }
    return workingThreadIds;
  }

  function collectActiveFlags(...values) {
    const flags = [];
    const add = (value) => {
      if (Array.isArray(value)) {
        flags.push(...value);
      } else if (value instanceof Set) {
        flags.push(...Array.from(value));
      }
    };
    const addDerived = (value) => {
      if (!value || typeof value !== 'object') return;
      // Newer Codex builds expose the facts below as booleans rather than as
      // an activeFlags array. Derive flags only from explicit `true` values;
      // unknown/null/false must never be presented as active.
      if (value.inProgress === true || value.isResponseInProgress === true) {
        flags.push('responseInProgress');
      }
      if (value.isStreaming === true || value.isConversationStreaming === true
        || value.streaming === true) {
        flags.push('streaming');
      }
      if (value.waitingOnUserInput === true || value.waitingForInput === true
        || value.waitingForUserInput === true || value.needsInput === true
        || value.requiresInput === true || value.requiresUserInput === true) {
        flags.push('waitingOnUserInput');
      }
      if (value.hasUnreadTurn === true || value.unread === true
        || Number(value.unreadCount) > 0) {
        flags.push('unreadTurn');
      }
    };
    const visit = (value, depth = 0) => {
      if (!value || depth > 2 || typeof value !== 'object') return;
      addDerived(value);
      for (const key of ['activeFlags', 'active_flags', 'flags']) add(value[key]);
      for (const key of ['threadRuntimeStatus', 'statusState', 'runtimeStatus', 'status', 'evidence', 'executionState', 'conversationState']) {
        if (value[key] && typeof value[key] === 'object') visit(value[key], depth + 1);
      }
    };
    values.forEach((value) => {
      if (Array.isArray(value) || value instanceof Set) add(value);
      else visit(value);
    });
    return Array.from(new Set(flags.map(normalizeText).filter(Boolean)));
  }

  function getSessionMonitorState() {
    const threadId = normalizeThreadId(getActiveThreadId());
    const nativeThreadRowStatusState = threadId ? getNativeThreadRowStatusState(threadId) : null;
    let activeFlags = [];
    if (!threadId) {
      return {
        known: false,
        threadId,
        conversationId: threadId,
        activeFlags,
        nativeThreadRowStatusState,
        source: 'manager-state-unavailable'
      };
    }

    const scope = getAppScopeFromSidebar();
    const manager = getThreadHydrationManager(scope);
    let conversationState = null;
    let runtimeStatusEvidence = null;
    if (!manager) {
      return {
        known: false,
        threadId,
        conversationId: threadId,
        activeFlags,
        nativeThreadRowStatusState,
        source: 'manager-state-unavailable'
      };
    }

    let executionState = null;
    let isStreaming = null;
    try {
      executionState = manager.getThreadExecutionState?.(threadId) || null;
      conversationState = manager.getConversation?.(threadId) || null;
      runtimeStatusEvidence = manager.getThreadRuntimeStatusEvidence?.(threadId) || null;
    } catch {
    }
    activeFlags.push(...collectActiveFlags(executionState, conversationState, runtimeStatusEvidence));
    activeFlags = Array.from(new Set(activeFlags.map(normalizeText).filter(Boolean)));
    try {
      if (typeof manager.isConversationStreaming === 'function') {
        isStreaming = manager.isConversationStreaming(threadId) === true;
      }
    } catch {
    }

    const executionKnown = typeof executionState?.inProgress === 'boolean';
    const streamingKnown = typeof isStreaming === 'boolean';
    if (!executionKnown && !streamingKnown) {
      return {
        known: false,
        threadId,
        conversationId: threadId,
        activeFlags,
        nativeThreadRowStatusState,
        source: 'manager-state-empty'
      };
    }

    return {
      known: true,
      threadId,
      conversationId: threadId,
      isResponseInProgress: executionKnown
        ? executionState.inProgress
        : isStreaming === true,
      executionInProgress: executionKnown ? executionState.inProgress : null,
      isStreaming: streamingKnown ? isStreaming : null,
      activeFlags,
      nativeThreadRowStatusState,
      source: executionKnown ? 'manager:getThreadExecutionState' : 'manager:isConversationStreaming'
    };
  }

  function getProjectWindowContext() {
    try {
      const parseParams = (params) => {
        const id = normalizeText(params.get('codexPlusProjectId'));
        const name = normalizeText(params.get('codexPlusProjectName'));
        return id && name ? { id, name } : null;
      };
      const direct = parseParams(new URLSearchParams(window.location.search));
      if (direct) {
        try {
          const pending = JSON.parse(localStorage.getItem('codexPlusPendingProjectWindows') || '[]');
          const matchIndex = pending.findIndex((entry) => (
            normalizeText(entry?.codexPlusProjectId) === direct.id
            && normalizeText(entry?.codexPlusProjectName) === direct.name
          ));
          if (matchIndex >= 0) {
            pending.splice(matchIndex, 1);
            localStorage.setItem('codexPlusPendingProjectWindows', JSON.stringify(pending));
          }
        } catch {}
        window.__CODEX_PLUS_PROJECT_WINDOW_CONTEXT = direct;
        return direct;
      }

      const startupRoute = new URLSearchParams(window.location.search).get('initialRoute') || '';
      let decodedRoute = startupRoute;
      try { decodedRoute = decodeURIComponent(startupRoute); } catch {}

      try {
        const pending = JSON.parse(localStorage.getItem('codexPlusPendingProjectWindows') || '[]');
        const matchIndex = pending.findIndex((entry) => {
          const route = normalizeText(entry?.startupPath);
          const createdAt = Number(entry?.createdAt || 0);
          const isNewWindowRequest = createdAt > 0
            && PAGE_START_TIME >= createdAt - 1000
            && PAGE_START_TIME - createdAt <= 60000;
          return route && (
            route === startupRoute
            || route === decodedRoute
            // Recent Codex builds accept the open-in-new-window message but
            // normalize its path back to the bare app URL. In that case the
            // shared Plus-session queue is the only remaining handoff.
            || (!startupRoute)
          ) && isNewWindowRequest;
        });
        if (matchIndex >= 0) {
          const match = pending[matchIndex];
          pending.splice(matchIndex, 1);
          localStorage.setItem('codexPlusPendingProjectWindows', JSON.stringify(pending));
          const pendingContext = parseParams(new URLSearchParams(
            'codexPlusProjectId=' + encodeURIComponent(match.codexPlusProjectId || '')
              + '&codexPlusProjectName=' + encodeURIComponent(match.codexPlusProjectName || '')
          ));
          if (pendingContext) {
            window.__CODEX_PLUS_PROJECT_WINDOW_CONTEXT = pendingContext;
            const homeUrl = new URL(window.location.href);
            homeUrl.searchParams.set('initialRoute', '/');
            window.history.replaceState(window.history.state, '', homeUrl.toString());
            return pendingContext;
          }
        }
      } catch {}

      if (!startupRoute) return null;

      const context = parseParams(new URLSearchParams(new URL(decodedRoute, window.location.origin).search));
      if (!context) return null;

      window.__CODEX_PLUS_PROJECT_WINDOW_CONTEXT = context;
      if (context && decodedRoute.startsWith('/')) {
        const homeUrl = new URL(window.location.href);
        homeUrl.searchParams.set('initialRoute', '/');
        window.history.replaceState(window.history.state, '', homeUrl.toString());
      }
      return context;
    } catch {
      return null;
    }
  }

  let projectWindowContext = null;
  let projectWindowMetadataInterval = null;
  function adoptProjectWindowContext(context) {
    if (!context?.id || !context?.name || projectWindowContext) return false;
    projectWindowContext = context;
    window.__CODEX_PLUS_PROJECT_WINDOW_CONTEXT = context;
    const reinforceProjectWindowMetadata = () => {
      const projectRow = findProjectRowById(projectWindowContext.id);
      const liveName = projectRow ? getProjectLabelForRow(projectRow) : '';
      if (liveName && liveName !== projectWindowContext.name) {
        projectWindowContext = { ...projectWindowContext, name: liveName };
        window.__CODEX_PLUS_PROJECT_WINDOW_CONTEXT = projectWindowContext;
        requestSidebarRefresh();
      }
      document.documentElement?.setAttribute(PROJECT_WINDOW_MARKER, projectWindowContext.id);
      const projectWindowTitle = 'Codex Plus Project: ' + projectWindowContext.name;
      if (document.title !== projectWindowTitle) document.title = projectWindowTitle;
    };
    reinforceProjectWindowMetadata();
    if (projectWindowMetadataInterval) window.clearInterval(projectWindowMetadataInterval);
    projectWindowMetadataInterval = window.setInterval(reinforceProjectWindowMetadata, 250);
    return true;
  }

  adoptProjectWindowContext(getProjectWindowContext());

  function tryClaimPendingProjectWindowContext() {
    if (projectWindowContext) return;
    if (adoptProjectWindowContext(getProjectWindowContext())) {
      requestSidebarRefresh();
    }
  }

  function getReactFiberFromSubtree(element) {
    const directFiber = getReactFiberForElement(element);
    if (directFiber) return directFiber;

    for (const descendant of Array.from(element?.querySelectorAll('*') || [])) {
      const fiber = getReactFiberForElement(descendant);
      if (fiber) return fiber;
    }
    return null;
  }

  const appScopeAdapters = new WeakMap();
  function adaptAppScope(candidate) {
    if (!candidate?.node) return null;
    if (typeof candidate.get === 'function' && typeof candidate.set === 'function') return candidate;

    // Current Codex exposes a scope entry through the React ref. Its family
    // members own the read handles; the entry itself no longer has get/set.
    // Account-scoped refs now inherit family bindings from the parent graph.
    let node = candidate.node;
    while (node.parent && node.familyBindings?.size === 0) node = node.parent;
    if (!(node.familyBindings?.size >= 100)) return null;
    let adapter = appScopeAdapters.get(node);
    if (!adapter) {
      adapter = {
        node,
        get(binding, key) {
          if (arguments.length > 1) {
            return node.familyBindings.get(binding)?.get(key)?.value?.get?.();
          }
          return node.store?.get(binding);
        },
        set(binding, key, value) {
          if (arguments.length > 2) {
            return node.familyBindings.get(binding)?.get(key)?.value?.set?.(value);
          }
          return node.store?.set(binding, key);
        }
      };
      appScopeAdapters.set(node, adapter);
    }
    return adapter;
  }

  function getAppScopeFromFiber(fiber) {
    let currentFiber = fiber;
    let fiberDepth = 0;
    while (currentFiber && fiberDepth < 128) {
      let hook = currentFiber.memoizedState;
      let hookDepth = 0;
      while (hook && hookDepth < 80) {
        const memoizedState = hook.memoizedState;
        const candidate = memoizedState?.current;
        const scope = adaptAppScope(candidate);
        if (scope) return scope;
        hook = hook.next;
        hookDepth += 1;
      }
      currentFiber = currentFiber.return;
      fiberDepth += 1;
    }
    return null;
  }

  function isUsableAppScope(scope) {
    return Boolean(
      (scope?.node?.store || scope?.node?.familyBindings)
      && typeof scope.get === 'function'
      && typeof scope.set === 'function'
    );
  }

  function getAppScopeFromSidebar() {
    // The live catalog already resolved this store while the app was mounted.
    // Re-walking every sidebar subtree on each synthetic-thread click can
    // compete with React's route transition and leave the renderer stuck.
    const cachedScope = typeof liveCatalogScope !== 'undefined'
      ? liveCatalogScope
      : null;
    if (isUsableAppScope(cachedScope)) return cachedScope;

    const candidates = [
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-thread-id]')),
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]')),
      // Collapsed sections unmount all rows, including on a new window's
      // first render. The sidebar and its section controls still retain the
      // app scope, so Recents must be able to discover it through them too.
      ...Array.from(document.querySelectorAll(SIDEBAR_ROOT_SELECTOR)),
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-section-toggle]'))
    ];

    for (const candidate of candidates) {
      const scope = getAppScopeFromFiber(getReactFiberFromSubtree(candidate));
      if (scope) {
        return scope;
      }
    }

    // Keep using the store once found; Codex can remove the sidebar subtree
    // when its navigation rail is collapsed.
    if (isUsableAppScope(cachedScope)) return cachedScope;

    // A profile can start with the sidebar collapsed before this payload has
    // discovered a store. In that case find the mounted app scope from any
    // React-owned element in the renderer, with a short retry interval while
    // the app is still mounting.
    const fallbackScanAt = typeof appScopeFallbackLastScanAt !== 'undefined'
      ? appScopeFallbackLastScanAt
      : 0;
    if (Date.now() - fallbackScanAt >= 2000) {
      if (typeof appScopeFallbackLastScanAt !== 'undefined') {
        appScopeFallbackLastScanAt = Date.now();
      }
      const seenFibers = new Set();
      for (const element of Array.from(document.querySelectorAll('*'))) {
        const fiber = getReactFiberForElement(element);
        if (!fiber || seenFibers.has(fiber)) continue;
        seenFibers.add(fiber);
        const scope = getAppScopeFromFiber(fiber);
        if (scope) {
          return scope;
        }
      }
    }
    return null;
  }

  function isUsableRouterNavigator(navigator) {
    return Boolean(navigator && typeof navigator.push === 'function');
  }

  function rememberRouterContext(context) {
    if (!context || !isUsableRouterNavigator(context.navigator)) return null;
    cachedRouterNavigator = context.navigator;
    cachedRouterContextFiber = context.fiber || null;
    return cachedRouterNavigator;
  }

  function getCachedRouterLocation() {
    const props = cachedRouterContextFiber?.memoizedProps;
    if (
      props?.location?.pathname
      && props.navigator === cachedRouterNavigator
      && isUsableRouterNavigator(props.navigator)
    ) {
      return props.location;
    }
    return null;
  }

  function getReactRouterNavigatorFromSidebar() {
    if (isUsableRouterNavigator(cachedRouterNavigator)) return cachedRouterNavigator;

    const candidates = [
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-thread-id]')),
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]'))
    ];

    const findRouterContext = (fiber) => {
      let currentFiber = fiber;
      let fiberDepth = 0;
      while (currentFiber && fiberDepth < 350) {
        const props = currentFiber.memoizedProps;
        const navigator = props?.navigator;
        if (
          props?.location
          && isUsableRouterNavigator(navigator)
        ) {
          return { fiber: currentFiber, navigator };
        }
        currentFiber = currentFiber.return;
        fiberDepth += 1;
      }
      return null;
    };

    for (const candidate of candidates) {
      const context = findRouterContext(getReactFiberFromSubtree(candidate));
      if (context) return rememberRouterContext(context);
    }

    // In newer builds the sidebar is rendered outside the router provider's
    // React ancestry. Fall back to the mounted document-wide router context;
    // otherwise a real synthetic-row click is reported as unavailable even
    // though Codex's navigator is live elsewhere in the same renderer.
    if (Date.now() - routerFallbackLastScanAt < ROUTER_CONTEXT_FALLBACK_INTERVAL_MS) {
      return null;
    }
    routerFallbackLastScanAt = Date.now();
    const seenFibers = new Set();
    for (const element of Array.from(document.querySelectorAll('*'))) {
      const fiber = getReactFiberForElement(element);
      if (!fiber || seenFibers.has(fiber)) continue;
      seenFibers.add(fiber);
      const context = findRouterContext(fiber);
      if (context) return rememberRouterContext(context);
    }
    return null;
  }

  function getReactRouterLocationFromSidebar() {
    const cachedLocation = getCachedRouterLocation();
    if (cachedLocation) return cachedLocation;

    const candidates = [
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-thread-id]')),
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]'))
    ];

    for (const candidate of candidates) {
      let currentFiber = getReactFiberFromSubtree(candidate);
      let fiberDepth = 0;
      while (currentFiber && fiberDepth < 350) {
        const props = currentFiber.memoizedProps;
        if (props?.location?.pathname && isUsableRouterNavigator(props.navigator)) {
          rememberRouterContext({ fiber: currentFiber, navigator: props.navigator });
          return props.location;
        }
        currentFiber = currentFiber.return;
        fiberDepth += 1;
      }
    }

    // The Router provider can be outside the sidebar's React ancestry on
    // newer Codex builds, even though it still owns the active route.
    if (Date.now() - routerFallbackLastScanAt < ROUTER_CONTEXT_FALLBACK_INTERVAL_MS) {
      return null;
    }
    routerFallbackLastScanAt = Date.now();
    const seenFibers = new Set();
    for (const element of Array.from(document.querySelectorAll('*'))) {
      const fiber = getReactFiberForElement(element);
      if (!fiber || seenFibers.has(fiber)) continue;
      seenFibers.add(fiber);
      let currentFiber = fiber;
      let fiberDepth = 0;
      while (currentFiber && fiberDepth < 350) {
        const props = currentFiber.memoizedProps;
        if (props?.location?.pathname && isUsableRouterNavigator(props.navigator)) {
          rememberRouterContext({ fiber: currentFiber, navigator: props.navigator });
          return props.location;
        }
        currentFiber = currentFiber.return;
        fiberDepth += 1;
      }
    }
    return null;
  }

  function normalizeLiveThreadKey(value) {
    return String(value || '').trim().toLowerCase();
  }

  function isLiveThreadCatalog(value) {
    return Boolean(
      value
      && Array.isArray(value.threadKeys)
      && Array.isArray(value.projectGroups)
      && value.threadRecencyAtByKey
      && typeof value.threadRecencyAtByKey.get === 'function'
    );
  }

  // Codex 26.721 moved the mounted scope's bindings from an enumerable Map to
  // a WeakMap and exposed the enumerable family members through
  // node.familyBindings instead. Keep a small adapter so the rest of the
  // reconciliation code can continue to scan and refresh either shape.
  function getLiveBindingSource(scope) {
    const cachedBindings = scope?.node?.cachedBindings;
    if (cachedBindings && typeof cachedBindings.entries === 'function') {
      return cachedBindings;
    }

    const familyBindings = scope?.node?.familyBindings;
    if (!familyBindings || typeof familyBindings.entries !== 'function') return null;

    if (
      liveFamilyBindingSourceScope !== scope
      || liveFamilyBindingSourceFamilies !== familyBindings
      || !liveFamilyBindingSource
    ) {
      liveFamilyBindingSourceScope = scope;
      liveFamilyBindingSourceFamilies = familyBindings;
      liveFamilyBindingSource = new Map();
      liveFamilyBindingAdapters = new WeakMap();
    }

    for (const [family, members] of familyBindings.entries()) {
      if (!members || typeof members.entries !== 'function') continue;
      let familyAdapters = liveFamilyBindingAdapters.get(family);
      if (!familyAdapters) {
        familyAdapters = new Map();
        liveFamilyBindingAdapters.set(family, familyAdapters);
      }
      for (const [key] of members.entries()) {
        if (familyAdapters.has(key)) continue;
        const binding = {
          __codexPlusFamilyBinding: true,
          family,
          key
        };
        familyAdapters.set(key, binding);
        liveFamilyBindingSource.set(binding, true);
      }
    }
    liveFamilyBindingSource.__codexPlusFamilyBindingSource = true;
    return liveFamilyBindingSource;
  }

  function readLiveBinding(scope, binding) {
    if (binding?.__codexPlusFamilyBinding) {
      return scope.get(binding.family, binding.key);
    }
    return scope.get(binding);
  }

  function getLiveThreadCatalogState(scope, forceScan = false) {
    const familyBindings = scope?.node?.familyBindings;
    if (
      !liveCatalogStateBinding
      && typeof scope?.node?.cachedBindings?.entries !== 'function'
    ) {
      // The current WeakMap-backed store cannot be enumerated safely. Avoid
      // even building its 8k+ family-member adapter when no catalog binding
      // has already been identified.
      return null;
    }
    if (
      !forceScan
      && liveCatalogStateLookupMissScope === scope
      && liveCatalogStateLookupMissFamilyBindings === familyBindings
      && liveCatalogStateLookupMissFamilyCount === Number(familyBindings?.size || 0)
    ) {
      return null;
    }

    const cachedBindings = getLiveBindingSource(scope);
    if (
      !cachedBindings
      || typeof cachedBindings.entries !== 'function'
      || typeof scope?.get !== 'function'
    ) {
      return null;
    }

    if (liveCatalogScope === scope && liveCatalogStateBinding) {
      try {
        const state = readLiveBinding(scope, liveCatalogStateBinding);
        if (isLiveThreadCatalog(state)) {
          return { state, cachedBindings };
        }
      } catch {
      }
      liveCatalogStateBinding = null;
    }

    // On current Codex builds cachedBindings is a WeakMap and familyBindings
    // can enumerate thousands of unrelated selectors. Calling scope.get on
    // each one merely to discover the sidebar catalog evaluates React store
    // snapshots; a partially initialized selector can throw inside Codex and
    // trip its page error boundary even when our try/catch handles the read.
    // Native sidebar rows remain available for Recents, so do not probe an
    // unknown family binding. Keep the enumerable legacy binding path below.
    if (cachedBindings.__codexPlusFamilyBindingSource === true) return null;

    for (const [binding] of cachedBindings.entries()) {
      let state = null;
      try {
        state = readLiveBinding(scope, binding);
      } catch {
        continue;
      }
      if (!isLiveThreadCatalog(state)) continue;

      liveCatalogScope = scope;
      liveCatalogStateBinding = binding;
      liveCatalogStateLookupMissScope = null;
      liveCatalogStateLookupMissFamilyBindings = null;
      liveCatalogStateLookupMissFamilyCount = 0;
      return { state, cachedBindings };
    }

    liveCatalogStateLookupMissScope = scope;
    liveCatalogStateLookupMissFamilyBindings = familyBindings;
    liveCatalogStateLookupMissFamilyCount = Number(familyBindings?.size || 0);
    return null;
  }

  function getLiveThreadRecordKey(task, conversation) {
    const explicitKey = normalizeLiveThreadKey(task?.key || conversation?.key);
    if (explicitKey) return explicitKey;

    const threadId = normalizeLiveThreadKey(conversation?.id || conversation?.conversationId);
    if (!threadId) return '';
    const hostId = normalizeLiveThreadKey(task?.kind || task?.hostId || conversation?.hostId || 'local') || 'local';
    return hostId + ':' + threadId;
  }

  const subscribedHydrationManagers = new WeakSet();

  function getTurnLatestTimestampMs(turn) {
    if (!turn || typeof turn !== 'object') return 0;
    let latest = Math.max(
      toTimestampMs(turn.turnStartedAtMs),
      toTimestampMs(turn.startedAtMs),
      toTimestampMs(turn.startedAt),
      toTimestampMs(turn.completedAtMs),
      toTimestampMs(turn.completedAt),
      toTimestampMs(turn.finalAssistantStartedAtMs),
      toTimestampMs(turn.firstTurnWorkItemStartedAtMs)
    );
    for (const mapObj of [
      turn.agentMessageCompletedAtMsById,
      turn.aeonAssistantMessageStartedAtMsById,
      turn.commandExecutionStartedAtMsById
    ]) {
      if (mapObj && typeof mapObj === 'object') {
        for (const val of Object.values(mapObj)) {
          latest = Math.max(latest, toTimestampMs(val));
        }
      }
    }
    if (Array.isArray(turn.items)) {
      for (const item of turn.items) {
        if (!item || typeof item !== 'object') continue;
        latest = Math.max(
          latest,
          toTimestampMs(item.completedAtMs),
          toTimestampMs(item.completedAt),
          toTimestampMs(item.startedAtMs),
          toTimestampMs(item.startedAt),
          toTimestampMs(item.updatedAt),
          toTimestampMs(item.createdAt)
        );
      }
    }
    return latest;
  }

  function getConversationTurnActivityTimestampMs(conversation) {
    if (!conversation || typeof conversation !== 'object') return 0;
    let latest = 0;
    if (Array.isArray(conversation.turns)) {
      for (const turn of conversation.turns) {
        latest = Math.max(latest, getTurnLatestTimestampMs(turn));
      }
    }
    const entitiesByKey = conversation.turnHistory?.history?.entitiesByKey;
    if (entitiesByKey && typeof entitiesByKey === 'object') {
      for (const turn of Object.values(entitiesByKey)) {
        latest = Math.max(latest, getTurnLatestTimestampMs(turn));
      }
    }
    return latest;
  }

  function addLiveThreadRecord(records, bindings, value, binding, unreadPriority) {
    const task = value?.task || value;
    const conversation = task?.conversation || (
      task?.id || task?.conversationId
        ? task
        : null
    );
    const conversationId = conversation?.id || conversation?.conversationId;
    if (!conversation || !conversationId) return;

    const key = getLiveThreadRecordKey(task, conversation);
    if (!key) return;

    const previous = records.get(key) || {};
    const relations = getThreadRecordRelations(task, conversation);
    const createdThreadIds = new Set([
      ...(Array.isArray(previous.createdThreadIds) ? previous.createdThreadIds : []),
      ...relations.createdThreadIds
    ].map(normalizeThreadRelationId).filter(Boolean));
    const nextStatus = conversation.threadRuntimeStatus || conversation.statusState || null;
    const previousStatus = previous.threadRuntimeStatus || null;
    const nextStatusKnown = Boolean(nextStatus && typeof nextStatus.type === 'string');
    const nextStatusPriority = nextStatusKnown ? Number(unreadPriority || 0) : -1;
    const previousStatusPriority = Number(previous.runtimeStatusPriority ?? -1);
    // Collection-backed records are more authoritative than the manager's
    // aggregate record. Once a source reports a terminal status, do not keep a
    // stale loading status alive just because another duplicate record still
    // has the old value.
    const shouldApplyStatus = nextStatusKnown
      && (!previousStatus || nextStatusPriority >= previousStatusPriority);
    const mergedStatus = shouldApplyStatus ? nextStatus : previousStatus;
    const turnActivityMs = getConversationTurnActivityTimestampMs(conversation);
    const nextUpdatedAt = Math.max(
      toTimestampMs(previous.updatedAt),
      toTimestampMs(conversation.updatedAt),
      toTimestampMs(conversation.updatedAtMs),
      turnActivityMs
    ) || conversation.updatedAt || previous.updatedAt || 0;
    // `updatedAt` and turn activity advance when a message or turn completes,
    // while `recencyAt` on local desktop hosts can remain at turn-start time.
    const nextRecencyAt = Math.max(
      toTimestampMs(previous.recencyAt),
      toTimestampMs(conversation.recencyAt),
      toTimestampMs(conversation.recencyAtMs),
      turnActivityMs
    ) || conversation.recencyAt || previous.recencyAt || 0;
    const nextCreatedAt = Math.min(
      Number(previous.createdAt || 0) || Number.MAX_SAFE_INTEGER,
      Number(conversation.createdAt || 0) || Number.MAX_SAFE_INTEGER
    );
    const currentUnread = conversation.hasUnreadTurn !== undefined
      ? Boolean(conversation.hasUnreadTurn)
      : conversation.unread !== undefined
        ? Boolean(conversation.unread)
        : null;
    const currentUnreadCount = conversation.unreadCount !== undefined
      ? Number(conversation.unreadCount)
      : null;
    const currentUnreadStateKnown = currentUnread !== null || Number.isFinite(currentUnreadCount);
    const currentUnreadPriority = currentUnreadStateKnown ? Number(unreadPriority || 0) : -1;
    const previousUnreadPriority = Number(previous.unreadStatePriority ?? -1);
    const shouldApplyUnreadState = currentUnreadStateKnown
      && (!previous.unreadStateKnown || currentUnreadPriority >= previousUnreadPriority);
    const unreadStateKnown = currentUnreadStateKnown || Boolean(previous.unreadStateKnown);
    const hasUnreadTurn = shouldApplyUnreadState
      ? currentUnread !== null
        ? currentUnread
        : currentUnreadCount > 0
      : Boolean(previous.hasUnreadTurn);
    const unreadCount = shouldApplyUnreadState
      ? Number.isFinite(currentUnreadCount)
        ? Math.max(0, currentUnreadCount)
        : currentUnread === false
          ? 0
          : Number(previous.unreadCount || 0)
      : Number(previous.unreadCount || 0);

    records.set(key, {
      ...previous,
      key,
      id: String(conversationId),
      parentThreadId: relations.parentThreadId || previous.parentThreadId || '',
      createdThreadIds: Array.from(createdThreadIds),
      title: normalizeText(conversation.title || conversation.name) || previous.title || '',
      cwd: normalizeText(conversation.cwd) || previous.cwd || '',
      gitInfo: conversation.gitInfo || previous.gitInfo || null,
      updatedAt: nextUpdatedAt,
      recencyAt: nextRecencyAt,
      createdAt: nextCreatedAt === Number.MAX_SAFE_INTEGER ? (conversation.createdAt || previous.createdAt || 0) : nextCreatedAt,
      source: normalizeText(conversation.source || task?.source) || previous.source || '',
      kind: normalizeText(task?.kind || task?.hostId || conversation.hostId) || previous.kind || '',
      unreadStateKnown,
      hasUnreadTurn,
      unreadCount,
      unreadStatePriority: shouldApplyUnreadState
        ? currentUnreadPriority
        : previousUnreadPriority,
      threadRuntimeStatus: mergedStatus,
      runtimeStatusPriority: shouldApplyStatus
        ? nextStatusPriority
        : previousStatusPriority
    });
    if (binding) {
      bindings.set(key, binding);
    }
  }

  function subscribeToHydrationManager(manager) {
    if (!manager || (typeof manager !== 'object' && typeof manager !== 'function')) return;
    if (subscribedHydrationManagers.has(manager)) return;
    subscribedHydrationManagers.add(manager);
    const notify = () => {
      if (typeof requestSidebarRefresh === 'function') {
        requestSidebarRefresh();
      }
    };
    for (const register of [
      manager.addConversationStateCallback,
      manager.addAnyConversationMetaCallback,
      manager.addTurnCompletedListener,
      manager.addThreadSummariesCallback
    ]) {
      if (typeof register !== 'function') continue;
      try {
        register.call(manager, notify);
      } catch {
      }
    }
  }

  function collectLiveManagerThreadValues(records, bindings, manager) {
    if (!manager || (typeof manager !== 'object' && typeof manager !== 'function')) return;
    subscribeToHydrationManager(manager);
    const threadStore = manager.threadStore && typeof manager.threadStore === 'object'
      ? manager.threadStore
      : null;
    for (const getter of [
      () => typeof manager.getRecentThreadSummaries === 'function' ? manager.getRecentThreadSummaries() : null,
      () => typeof manager.getThreadSummaries === 'function' ? manager.getThreadSummaries() : null,
      () => typeof manager.getRecentConversations === 'function' ? manager.getRecentConversations() : null,
      () => typeof manager.getCachedConversations === 'function' ? manager.getCachedConversations() : null,
      () => Array.isArray(threadStore?.threadSummaries) ? threadStore.threadSummaries : null,
      () => threadStore?.conversations instanceof Map ? Array.from(threadStore.conversations.values()) : null,
      () => threadStore?.threadsById instanceof Map ? Array.from(threadStore.threadsById.values()) : null
    ]) {
      try {
        const collection = getter();
        if (!Array.isArray(collection)) continue;
        for (const item of collection) {
          addLiveThreadRecord(records, bindings, item, null, 2);
        }
      } catch {
      }
    }
    if (typeof manager.getConversation === 'function' || typeof manager.getThreadSummary === 'function') {
      for (const row of getNativeThreadRows()) {
        const threadId = normalizeThreadId(getThreadIdForRow(row));
        if (!threadId) continue;
        try {
          const summary = typeof manager.getThreadSummary === 'function'
            ? manager.getThreadSummary(threadId)
            : null;
          if (summary) addLiveThreadRecord(records, bindings, summary, null, 2);
        } catch {
        }
        try {
          const conversation = typeof manager.getConversation === 'function'
            ? manager.getConversation(threadId)
            : null;
          if (conversation) addLiveThreadRecord(records, bindings, conversation, null, 2);
        } catch {
        }
      }
    }
  }

  function collectLiveThreadValue(records, bindings, value, binding) {
    if (Array.isArray(value)) {
      for (const item of value) {
        addLiveThreadRecord(records, bindings, item, binding, 2);
      }
      return;
    }

    for (const collection of [
      value?.recentConversations,
      value?.threadSummaries,
      value?.conversations instanceof Map ? Array.from(value.conversations.values()) : null
    ]) {
      if (!Array.isArray(collection)) continue;
      for (const item of collection) {
        addLiveThreadRecord(records, bindings, item, binding, 2);
      }
    }

    // The top-level manager record can lag behind the summaries after a thread
    // is opened. Keep it useful for runtime status, but let collection-backed
    // unread state win over a stale hasUnreadTurn=true value.
    addLiveThreadRecord(records, bindings, value, binding, 1);
  }

  function clearLiveCatalogSubscriptions() {
    for (const unsubscribe of liveCatalogSubscriptions) {
      try { unsubscribe(); } catch {}
    }
    liveCatalogSubscriptions = [];
    liveCatalogSubscriptionScope = null;
    dirtyLiveCatalogBindings.clear();
  }

  function refreshLiveThreadBinding(scope, binding) {
    if (!liveCatalogCache || liveCatalogCache.scope !== scope) return;
    for (const [key, sourceBinding] of Array.from(liveCatalogCache.bindings.entries())) {
      if (sourceBinding !== binding) continue;
      liveCatalogCache.bindings.delete(key);
      liveCatalogCache.records.delete(key);
    }

    try {
      const value = readLiveBinding(scope, binding);
      collectLiveThreadValue(
        liveCatalogCache.records,
        liveCatalogCache.bindings,
        value,
        binding
      );
      collectLiveArchiveManagers(
        value,
        liveCatalogCache.archiveManagers,
        liveCatalogCache.archiveManagerScanSeen
      );
    } catch {
    }
  }

  function subscribeToLiveThreadBindings(scope, cachedBindings) {
    if (!scope?.node?.store || typeof scope.node.store.sub !== 'function') return;
    if (
      liveCatalogSubscriptionScope === scope
      && liveCatalogSubscriptions.length === cachedBindings.size
    ) {
      return;
    }

    clearLiveCatalogSubscriptions();
    liveCatalogSubscriptionScope = scope;
    for (const [binding] of cachedBindings.entries()) {
      // Family-member bindings are readable through scope.get(family, key),
      // but are not accepted by the store subscription API. The normal DOM
      // observer and periodic refresh still reconcile these values.
      if (binding?.__codexPlusFamilyBinding) continue;
      try {
        const unsubscribe = scope.node.store.sub(binding, () => {
          dirtyLiveCatalogBindings.add(binding);
          requestSidebarRefresh();
        });
        if (typeof unsubscribe === 'function') {
          liveCatalogSubscriptions.push(unsubscribe);
        }
      } catch {
      }
    }
  }

  function refreshDirtyLiveThreadBindings() {
    if (
      !liveCatalogCache
      || !liveCatalogCache.scope
      || dirtyLiveCatalogBindings.size === 0
    ) {
      return;
    }
    for (const binding of dirtyLiveCatalogBindings) {
      refreshLiveThreadBinding(liveCatalogCache.scope, binding);
    }
    dirtyLiveCatalogBindings.clear();
  }

  function refreshLiveThreadBindings(catalog, forceScan) {
    const { state, cachedBindings, scope } = catalog;
    const threadKeys = Array.isArray(state.threadKeys)
      ? state.threadKeys.map(normalizeLiveThreadKey).filter(Boolean)
      : [];
    // Recency updates can reorder the same keys when a user opens an existing
    // thread. That is not a reason to reread every binding in a large renderer.
    const threadSignature = threadKeys.slice().sort().join('|');
    const elapsedSinceFullRefresh = Date.now() - liveCatalogLastRefreshMs;
    const familyBindingSource = cachedBindings.__codexPlusFamilyBindingSource === true;
    const shouldScan = Boolean(
      (forceScan && elapsedSinceFullRefresh >= LIVE_CATALOG_FORCE_REFRESH_MS)
      || !liveCatalogCache
      || liveCatalogCache.scope !== scope
      || liveCatalogThreadSignature !== threadSignature
      || (!familyBindingSource && liveCatalogCache.bindingCount !== cachedBindings.size)
    );

    if (shouldScan) {
      const records = new Map();
      const bindings = new Map();
      const archiveManagers = [];
      const archiveManagerScanSeen = new WeakSet();
      for (const [binding] of cachedBindings.entries()) {
        let value = null;
        try {
          value = readLiveBinding(scope, binding);
        } catch {
          continue;
        }
        collectLiveThreadValue(records, bindings, value, binding);
        collectLiveArchiveManagers(value, archiveManagers, archiveManagerScanSeen);
      }
      liveCatalogCache = {
        scope,
        records,
        bindings,
        archiveManagers,
        archiveManagerScanSeen,
        scannedBindings: familyBindingSource ? new Set(cachedBindings.keys()) : null,
        bindingCount: cachedBindings.size
      };
      liveCatalogThreadSignature = threadSignature;
      liveCatalogLastRefreshMs = Date.now();
      dirtyLiveCatalogBindings.clear();
      return;
    }

    if (
      familyBindingSource
      && liveCatalogCache.scannedBindings
      && liveCatalogCache.bindingCount !== cachedBindings.size
    ) {
      let scannedCount = 0;
      for (const [binding] of cachedBindings.entries()) {
        if (liveCatalogCache.scannedBindings.has(binding)) continue;
        liveCatalogCache.scannedBindings.add(binding);
        scannedCount += 1;
        let value = null;
        try {
          value = readLiveBinding(scope, binding);
        } catch {
          if (scannedCount >= 200) break;
          continue;
        }
        collectLiveThreadValue(liveCatalogCache.records, liveCatalogCache.bindings, value, binding);
        collectLiveArchiveManagers(
          value,
          liveCatalogCache.archiveManagers,
          liveCatalogCache.archiveManagerScanSeen
        );
        if (scannedCount >= 200) break;
      }
      liveCatalogCache.bindingCount = Math.min(
        cachedBindings.size,
        liveCatalogCache.bindingCount + scannedCount
      );
      liveCatalogThreadSignature = threadSignature;
      if (scannedCount >= 200) {
        window.setTimeout(() => requestSidebarRefresh(), SIDEBAR_REFRESH_DEBOUNCE_MS);
      }
      return;
    }

    if (dirtyLiveCatalogBindings.size > 0) {
      for (const binding of dirtyLiveCatalogBindings) {
        refreshLiveThreadBinding(scope, binding);
      }
      dirtyLiveCatalogBindings.clear();
      return;
    }

    if (elapsedSinceFullRefresh < LIVE_CATALOG_FULL_REFRESH_MS) return;

    for (const [key, binding] of liveCatalogCache.bindings.entries()) {
      let value = null;
      try {
        value = readLiveBinding(scope, binding);
      } catch {
        continue;
      }
      collectLiveThreadValue(liveCatalogCache.records, liveCatalogCache.bindings, value, binding);
    }
    liveCatalogLastRefreshMs = Date.now();
  }

  function getLiveSidebarCatalog(forceScan) {
    return getReconciliationValue('liveSidebarCatalog', () => {
    // During a synthetic existing-thread transition Codex temporarily swaps
    // the mounted binding graph. Reading every cached binding in that gap can
    // make the app store evaluate a stale selector (for example
    // `pinnedTargets`) and throw inside React's snapshot reader. Recents was
    // already built from the previous stable catalog, so keep that snapshot
    // until the route/composer mount has settled instead of touching the
    // transient store graph.
    const holdCatalog = shouldHoldSidebarCatalog();
    if (syntheticNavigationReveal && Date.now() >= syntheticNavigationReveal.expiresAt) {
      syntheticNavigationReveal = null;
    }
    if (syntheticNavigationReveal || holdCatalog) {
      // If startup has not produced a reusable catalog yet, return null as
      // well. The native-row fallback in getRecentThreadEntries can keep the
      // existing Recents DOM alive; touching the transient React binding
      // graph here is what produces the pinnedTargets snapshot exception.
      return lastLiveSidebarCatalog || null;
    }
    const scope = getAppScopeFromSidebar();
    const fallback = () => {
      return lastLiveSidebarCatalog && Date.now() - lastLiveSidebarCatalogAt < LIVE_CATALOG_GAP_GRACE_MS
        ? lastLiveSidebarCatalog
        : null;
    };
    if (!scope) return fallback();

    if (liveCatalogScope !== scope) {
      liveCatalogScope = scope;
      liveCatalogStateBinding = null;
      liveCatalogStateLookupMissScope = null;
      liveCatalogStateLookupMissFamilyBindings = null;
      liveCatalogStateLookupMissFamilyCount = 0;
      liveCatalogCache = null;
      liveCatalogThreadSignature = '';
      liveCatalogLastRefreshMs = 0;
    }

    const stateResult = getLiveThreadCatalogState(scope, Boolean(forceScan));
    const manager = getThreadHydrationManager(scope);
    if (!stateResult) {
      if (!manager) return fallback();
      const records = new Map();
      const bindings = new Map();
      const archiveManagers = [];
      const archiveManagerScanSeen = new WeakSet();
      collectLiveManagerThreadValues(records, bindings, manager);
      collectLiveArchiveManagers(manager, archiveManagers, archiveManagerScanSeen);
      if (manager.threadStore) {
        collectLiveArchiveManagers(manager.threadStore, archiveManagers, archiveManagerScanSeen);
      }
      const managerThreadKeys = Array.from(records.keys())
        .map(normalizeLiveThreadKey)
        .filter(Boolean);
      if (managerThreadKeys.length === 0) return fallback();
      liveCatalogCache = {
        scope,
        records,
        bindings,
        archiveManagers,
        archiveManagerScanSeen,
        scannedBindings: null,
        bindingCount: 0
      };
      const managerCatalog = {
        scope,
        state: {
          threadKeys: managerThreadKeys,
          projectGroups: [],
          threadRecencyAtByKey: new Map()
        },
        threadKeys: managerThreadKeys,
        records,
        archiveManagers,
        projectGroups: [],
        cachedBindings: new Map()
      };
      lastLiveSidebarCatalog = managerCatalog;
      lastLiveSidebarCatalogAt = Date.now();
      return managerCatalog;
    }

    subscribeToLiveThreadBindings(scope, stateResult.cachedBindings);

    const catalog = {
      scope,
      state: stateResult.state,
      cachedBindings: stateResult.cachedBindings
    };
    refreshLiveThreadBindings(catalog, Boolean(forceScan));
    if (manager && liveCatalogCache?.records && liveCatalogCache?.bindings) {
      collectLiveManagerThreadValues(liveCatalogCache.records, liveCatalogCache.bindings, manager);
    }
    const threadKeys = Array.from(new Set([
      ...(Array.isArray(stateResult.state.threadKeys)
        ? stateResult.state.threadKeys.map(normalizeLiveThreadKey).filter(Boolean)
        : []),
      ...Array.from(liveCatalogCache?.records?.keys?.() || [])
        .map(normalizeLiveThreadKey)
        .filter(Boolean)
    ]));
    const result = {
      scope,
      state: stateResult.state,
      // The state key list can lag behind binding-backed conversation records
      // while a thread changes read/status state. Keep both sources so a real
      // unread thread is still eligible for the synthetic Recents list.
      threadKeys,
      records: liveCatalogCache?.records || new Map(),
      archiveManagers: liveCatalogCache?.archiveManagers || [],
      projectGroups: Array.isArray(stateResult.state.projectGroups) ? stateResult.state.projectGroups : [],
      cachedBindings: stateResult.cachedBindings
    };
    if (result.threadKeys.length > 0 && result.records.size > 0) {
      lastLiveSidebarCatalog = result;
      lastLiveSidebarCatalogAt = Date.now();
    }
    return result;
    });
  }

  function getLiveThreadRecordById(catalog, threadId) {
    const normalizedThreadId = normalizeThreadId(threadId);
    if (!normalizedThreadId) return null;

    const matches = Array.from(catalog?.records?.entries?.() || [])
      .filter(([key, record]) => normalizeThreadId(record?.id || key) === normalizedThreadId);
    const match = matches.find(([, record]) => {
      return Boolean(record?.hasUnreadTurn)
        || Number(record?.unreadCount || 0) > 0
        || isWorkingThreadStatus(getLiveThreadStatus(record));
    }) || matches[0] || null;
    if (!match) return null;

    const [key, record] = match;
    const attentionState = catalog?.state?.threadAttentionStateByKey?.get?.(key);
    if (attentionState === undefined) return record;
    return {
      ...record,
      unreadStateKnown: true,
      hasUnreadTurn: attentionState === 'unread',
      unreadCount: attentionState === 'unread' ? Math.max(1, Number(record?.unreadCount || 0)) : 0
    };
  }

  function getLiveThreadBranchById(threadId) {
    const normalizedThreadId = normalizeThreadId(threadId);
    if (!normalizedThreadId) return '';

    const domRow = Array.from(document.querySelectorAll('[data-codex-plus-thread-branch]'))
      .find((row) => normalizeThreadId(
        row.getAttribute('data-codex-plus-thread-id')
        || row.getAttribute('data-app-action-sidebar-thread-id')
      ) === normalizedThreadId);
    const domBranch = normalizeText(domRow?.getAttribute('data-codex-plus-thread-branch'));
    if (domBranch && domBranch.toLowerCase() !== 'unknown') return domBranch;

    const nativeRow = getNativeThreadRows()
      .find((row) => normalizeThreadId(getThreadIdForRow(row)) === normalizedThreadId);
    const reactSummary = getReactThreadSummaryForRow(nativeRow)?.summary || null;
    const reactBranch = normalizeText(
      reactSummary?.branch
      || reactSummary?.branchName
      || reactSummary?.gitBranch
      || reactSummary?.gitInfo?.branch
    );
    if (reactBranch) return reactBranch;

    // The active composer may have a persisted ID while the native sidebar
    // still exposes a client-only row. The app-server list owns that ID.
    const listedBranch = normalizeText(threadListSnapshot.get(normalizedThreadId)?.gitInfo?.branch);
    if (listedBranch && listedBranch.toLowerCase() !== 'unknown') return listedBranch;

    const catalog = getLiveSidebarCatalog();
    if (!catalog) return '';

    const record = getLiveThreadRecordById(catalog, normalizedThreadId);
    const recordBranch = normalizeText(
      record?.branch || record?.branchName || record?.gitBranch || record?.gitInfo?.branch
    );
    if (recordBranch) return recordBranch;

    const match = Array.from(catalog.records?.entries?.() || []).find(([, candidate]) => {
      return normalizeThreadId(candidate?.id) === normalizedThreadId;
    });
    const projectGroup = match ? getProjectGroupForThreadKey(catalog, match[0]) : null;
    return normalizeText(projectGroup?.branch || projectGroup?.branchName);
  }

  function isManagedWorktreeThreadById(threadId) {
    const normalizedThreadId = normalizeThreadId(threadId);
    if (!normalizedThreadId) return false;
    const catalog = getLiveSidebarCatalog();
    const record = getLiveThreadRecordById(catalog, normalizedThreadId);
    const nativeRow = getNativeThreadRows()
      .find((row) => normalizeThreadId(getThreadIdForRow(row)) === normalizedThreadId);
    const reactInfo = getReactThreadSummaryForRow(nativeRow);
    const cwd = normalizeProjectId(record?.cwd || reactInfo?.summary?.cwd || reactInfo?.displayCwd);
    return /(?:^|\\)\.codex\\worktrees\\[^\\]+\\[^\\]+$/.test(cwd);
  }

  function getLiveThreadTimestampMsById(catalog, threadId) {
    const normalizedThreadId = normalizeThreadId(threadId);
    if (!normalizedThreadId) return 0;

    let newestTimestampMs = 0;

    // Check synthetic recentThreadEntries first: ensures exact timestamp consistency with Recents
    const recentEntries = getRecentThreadEntries();
    for (const entry of recentEntries || []) {
      if (normalizeThreadId(entry.id) === normalizedThreadId) {
        newestTimestampMs = Math.max(newestTimestampMs, Number(entry.lastModifiedMs || 0));
      }
    }

    for (const [key, record] of catalog?.records?.entries?.() || []) {
      if (normalizeThreadId(record?.id || key) !== normalizedThreadId) continue;
      newestTimestampMs = Math.max(
        newestTimestampMs,
        getLiveThreadTimestampMs(record, catalog)
      );
    }

    const recency = catalog?.state?.threadRecencyAtByKey;
    if (recency && typeof recency.get === 'function') {
      const candidates = [
        recency.get(threadId),
        recency.get(normalizedThreadId),
        recency.get('local:' + normalizedThreadId),
        recency.get('remote:' + normalizedThreadId)
      ];
      for (const cand of candidates) {
        newestTimestampMs = Math.max(newestTimestampMs, toTimestampMs(cand));
      }
    }

    const nativeRow = getNativeThreadRowsByThreadId().get(normalizedThreadId) || null;
    if (nativeRow) {
      const reactInfo = getReactThreadSummaryForRow(nativeRow);
      newestTimestampMs = Math.max(
        newestTimestampMs,
        toTimestampMs(reactInfo?.latestTimestampMs),
        toTimestampMs(reactInfo?.summary?.recencyAt),
        toTimestampMs(reactInfo?.summary?.updatedAt)
      );
    }

    const manager = getThreadHydrationManager(catalog?.scope || getAppScopeFromSidebar());
    if (manager) {
      try {
        const conversation = typeof manager.getConversation === 'function'
          ? manager.getConversation(normalizedThreadId)
          : null;
        if (conversation) {
          newestTimestampMs = Math.max(
            newestTimestampMs,
            toTimestampMs(conversation.recencyAt),
            toTimestampMs(conversation.updatedAt),
            getConversationTurnActivityTimestampMs(conversation)
          );
        }
      } catch {
      }
      try {
        const summary = typeof manager.getThreadSummary === 'function'
          ? manager.getThreadSummary(normalizedThreadId)
          : null;
        if (summary) {
          newestTimestampMs = Math.max(
            newestTimestampMs,
            toTimestampMs(summary.recencyAt),
            toTimestampMs(summary.updatedAt)
          );
        }
      } catch {
      }
    }

    return newestTimestampMs;
  }

  function getLiveThreadRecordKeyById(catalog, threadId) {
    const normalizedThreadId = normalizeThreadId(threadId);
    if (!normalizedThreadId) return '';
    const matches = Array.from(catalog?.records?.entries?.() || [])
      .filter(([, record]) => normalizeThreadId(record?.id) === normalizedThreadId);
    return matches[0]?.[0] || '';
  }

  function collectLiveReadManagers(value, managers, seen, depth = 0) {
    if (!value || (typeof value !== 'object' && typeof value !== 'function') || seen.has(value) || depth > 2) {
      return;
    }
    seen.add(value);

    if (typeof value.markConversationAsRead === 'function'
      || typeof value.setConversationUnreadState === 'function') {
      managers.push(value);
    }

    for (const key of [
      'manager',
      'conversationManager',
      'threadManager',
      'appServerManager',
      'localManager',
      'remoteManager',
      'durableManager',
      'client'
    ]) {
      try {
        collectLiveReadManagers(value[key], managers, seen, depth + 1);
      } catch {
      }
    }
  }

  function getLiveReadManagers(catalog) {
    const managers = [];
    const seen = new Set();
    for (const [binding] of catalog?.cachedBindings?.entries?.() || []) {
      try {
        collectLiveReadManagers(readLiveBinding(catalog.scope, binding), managers, seen);
      } catch {
      }
    }
    return managers;
  }

  function collectLiveArchiveManagers(value, managers, seen, depth = 0) {
    if (!value || (typeof value !== 'object' && typeof value !== 'function') || seen.has(value) || depth > 2) {
      return;
    }
    seen.add(value);

    if (
      typeof value.getSuppressedArchivedConversationIds === 'function'
      || typeof value.isConversationSuppressed === 'function'
      || typeof value.isConversationSuppressedAfterArchive === 'function'
      || value.archiveStateByConversationId instanceof Map
    ) {
      managers.push(value);
    }

    for (const key of [
      'manager',
      'conversationManager',
      'threadManager',
      'appServerManager',
      'threadStore',
      'localManager',
      'remoteManager',
      'durableManager',
      'client'
    ]) {
      try {
        collectLiveArchiveManagers(value[key], managers, seen, depth + 1);
      } catch {
      }
    }
  }

  function getSuppressedArchivedThreadIds(catalog) {
    return getReconciliationValue('suppressedArchivedThreadIds', () => {
      const archivedThreadIds = new Set();
      const managers = catalog?.archiveManagers || [];

      for (const manager of managers) {
        try {
          if (typeof manager.getSuppressedArchivedConversationIds === 'function') {
            for (const conversationId of manager.getSuppressedArchivedConversationIds() || []) {
              const threadId = normalizeThreadId(conversationId);
              if (threadId) archivedThreadIds.add(threadId);
            }
          }
        } catch {
        }

        try {
          if (manager.archiveStateByConversationId instanceof Map) {
            for (const [conversationId, archiveState] of manager.archiveStateByConversationId.entries()) {
              if (!archiveState?.archived) continue;
              const threadId = normalizeThreadId(conversationId);
              if (threadId) archivedThreadIds.add(threadId);
            }
          }
        } catch {
        }

        for (const record of catalog?.records?.values?.() || []) {
          const threadId = normalizeThreadId(record?.id);
          if (!threadId || archivedThreadIds.has(threadId)) continue;
          try {
            const isSuppressed = typeof manager.isConversationSuppressed === 'function'
              ? manager.isConversationSuppressed(threadId)
              : typeof manager.isConversationSuppressedAfterArchive === 'function'
                ? manager.isConversationSuppressedAfterArchive(threadId)
                : false;
            if (isSuppressed) archivedThreadIds.add(threadId);
          } catch {
          }
        }
      }

      return archivedThreadIds;
    });
  }

  function getManagerHostId(manager) {
    try {
      const value = typeof manager.getHostId === 'function'
        ? manager.getHostId()
        : manager.hostId;
      return normalizeLiveThreadKey(value);
    } catch {
      return '';
    }
  }

  async function markThreadReadInCodex(catalog, threadId, threadKey, managers) {
    const normalizedThreadId = normalizeThreadId(threadId);
    if (!normalizedThreadId) return false;
    const expectedHostId = normalizeLiveThreadKey(String(threadKey || '').split(':', 1)[0]);
    const orderedManagers = [
      ...managers.filter((manager) => {
        const hostId = getManagerHostId(manager);
        return !expectedHostId || !hostId || hostId === expectedHostId;
      }),
      ...managers.filter((manager) => !managers.some((candidate) => candidate === manager && (
        !expectedHostId || !getManagerHostId(candidate) || getManagerHostId(candidate) === expectedHostId
      )))
    ];
    const attempted = new Set();

    for (const manager of orderedManagers) {
      if (attempted.has(manager)) continue;
      attempted.add(manager);
      try {
        if (typeof manager.markConversationAsRead === 'function') {
          await Promise.resolve(manager.markConversationAsRead(normalizedThreadId));
          return true;
        }
        if (typeof manager.setConversationUnreadState === 'function') {
          await Promise.resolve(manager.setConversationUnreadState(normalizedThreadId, false));
          return true;
        }
      } catch {
      }
    }
    return false;
  }

  async function markAllRecentThreadsRead() {
    const catalog = getLiveSidebarCatalog(true);
    const entries = getRecentThreadEntries();
    if (!catalog || entries.length === 0) return 0;

    const managers = getLiveReadManagers(catalog);
    let markedCount = 0;
    for (const entry of entries) {
      const threadKey = getLiveThreadRecordKeyById(catalog, entry.id);
      if (await markThreadReadInCodex(catalog, entry.id, threadKey, managers)) {
        markedCount += 1;
      }
    }
    if (markedCount > 0) {
      requestSidebarRefresh();
      window.setTimeout(requestSidebarRefresh, 250);
    }
    return markedCount;
  }

  function getProjectGroupForThreadKey(catalog, threadKey) {
    const normalizedThreadKey = normalizeLiveThreadKey(threadKey);
    if (!normalizedThreadKey) return null;

    return (catalog?.projectGroups || []).find((group) => {
      return Array.isArray(group?.threadKeys)
        && group.threadKeys.some((candidate) => normalizeLiveThreadKey(candidate) === normalizedThreadKey);
    }) || null;
  }

  function getProjectTitleFromGroup(group) {
    return normalizeText(group?.label || group?.path || group?.projectId);
  }

  function getLiveThreadStatus(record) {
    const status = record?.threadRuntimeStatus;
    return status && typeof status.type === 'string' ? status : null;
  }

  function getThreadStatusType(status) {
    const value = typeof status === 'string'
      ? status
      : status?.type || status?.status || status?.state || '';
    return normalizeText(value)
      .replace(/([a-z0-9])([A-Z])/g, '$1_$2')
      .toLowerCase()
      .replace(/[\s-]+/g, '_');
  }

  function hasThreadStatusType(status) {
    const type = getThreadStatusType(status);
    if (type && !['unknown', 'not_loaded', 'notloaded'].includes(type)) return true;
    return Boolean(status && typeof status === 'object' && [
      'needsInput',
      'hasQuestion',
      'has_question',
      'question',
      'waitingOnUserInput',
      'waitingForInput',
      'waitingForUserInput',
      'requiresInput',
      'requiresUserInput',
      'waitingForReview',
      'waiting_for_review',
      'waitingForReading',
      'waiting_for_reading',
      'awaitingReview',
      'needsReview',
      'needs_review',
      'reviewRequired',
      'review_required'
    ].some((key) => status[key] === true));
  }

  function getAuthoritativeThreadStatus(liveStatus, nativeStatus, fallbackStatus) {
    return [liveStatus, nativeStatus, fallbackStatus].find(hasThreadStatusType) || null;
  }

  function isNeedsInputStatus(status) {
    if (!status || (typeof status !== 'object' && typeof status !== 'string')) return false;
    const type = getThreadStatusType(status);
    const activeFlags = typeof status === 'object' && Array.isArray(status.activeFlags)
      ? status.activeFlags.map((flag) => normalizeText(flag).toLowerCase().replace(/[\s_-]+/g, ''))
      : [];
    return Boolean(
      // Runtime summaries retain this flag even when the native project row
      // is unmounted. Read it directly instead of relying on its rendered badge.
      activeFlags.some((flag) => [
        'waitingonuserinput',
        'waitingforinput',
        'waitingforuserinput',
        'needsinput',
        'hasquestion',
        'questionrequired'
      ].includes(flag))
      || (typeof status === 'object' && (
        status.hasQuestion === true
        || status.has_question === true
        || status.question === true
      ))
      || status.needsInput === true
      || status.requiresInput === true
      || status.requiresUserInput === true
      || status.waitingOnUserInput === true
      || status.waitingForInput === true
      || status.waitingForUserInput === true
      || [
        'has_question',
        'question',
        'question_required',
        'waiting_for_approval',
        'awaiting_approval',
        'approval_required',
        'needs_input',
        'need_input',
        'input_required',
        'requires_input',
        'waiting_for_input',
        'waiting_for_user_input',
        'user_input_required'
      ].includes(type)
    );
  }

  function isWaitingForReviewStatus(status) {
    if (!status || (typeof status !== 'object' && typeof status !== 'string')) return false;
    const type = getThreadStatusType(status);
    return Boolean(
      typeof status === 'object' && (
        status.waitingForReview === true
        || status.waiting_for_review === true
        || status.waitingForReading === true
        || status.waiting_for_reading === true
        || status.needsReview === true
        || status.needs_review === true
        || status.reviewRequired === true
        || status.review_required === true
        || status.awaitingReview === true
      )
      || [
        'waiting_for_review',
        'waiting_for_reading',
        'awaiting_review',
        'pending_review',
        'needs_review',
        'review_required',
        'ready_for_review'
      ].includes(type)
    );
  }

  function getThreadReviewStatusLabel(status, row) {
    return getThreadStatusType(status) === 'waiting_for_reading'
      || /waiting\s+for\s+reading/i.test(normalizeText(row?.innerText))
      ? 'Waiting for reading'
      : 'Waiting for review';
  }

  function hasNeedsInputMarker(row) {
    if (!row) return false;
    const markerPattern = /(?:^|\s)(?:needs\s+input|input\s+required|waiting\s+for\s+input|has\s+a\s+question|question\s+required)(?:\s|$)/i;
    const attributes = ['aria-label', 'title', 'data-status', 'data-state'];
    for (const element of [row, ...Array.from(row.querySelectorAll('*'))]) {
      for (const attribute of attributes) {
        if (markerPattern.test(normalizeText(element.getAttribute(attribute)))) return true;
      }
      if (element.children.length === 0 && markerPattern.test(normalizeText(element.textContent))) {
        return true;
      }
    }
    return markerPattern.test(normalizeText(row.innerText));
  }

  function hasWaitingForReviewMarker(row) {
    if (!row) return false;
    const markerPattern = /(?:^|\s)(?:waiting\s+for\s+(?:review|reading)|awaiting\s+review|needs\s+review|ready\s+for\s+review|review\s+required)(?:\s|$)/i;
    const attributes = ['aria-label', 'title', 'data-status', 'data-state'];
    for (const element of [row, ...Array.from(row.querySelectorAll('*'))]) {
      for (const attribute of attributes) {
        if (markerPattern.test(normalizeText(element.getAttribute(attribute)))) return true;
      }
      if (element.children.length === 0 && markerPattern.test(normalizeText(element.textContent))) {
        return true;
      }
    }
    return markerPattern.test(normalizeText(row.innerText));
  }

  function isWorkingThreadStatus(status) {
    return [
      'loading',
      'active',
      'working',
      'running',
      'in_progress',
      'executing',
      'streaming'
    ].includes(getThreadStatusType(status));
  }

  function shouldHideThreadTimestamp(row) {
    if (!row || !isThreadSidebarRow(row)) return false;

    const working = row.getAttribute('data-codex-plus-thread-working') === 'true'
      || Boolean(row.querySelector('[' + THREAD_SPINNER_ATTR + '], .animate-spin'))
      || isWorkingThreadStatus(getReactThreadStatusState(row));
    const unread = row.getAttribute('data-codex-plus-thread-unread') === 'true'
      || Boolean(row.querySelector('[' + THREAD_UNREAD_INDICATOR_ATTR + ']'))
      || Boolean(getThreadUnreadIndicator(row))
      || getNativeThreadUnreadState(row) === true;
    const needsInput = row.getAttribute(THREAD_NEEDS_INPUT_ATTR) === 'true'
      || Boolean(getThreadNeedsInputIndicator(row));
    return working || unread || needsInput;
  }

  function getActiveThreadId() {
    // A synthetic click changes the route before Codex has reconciled the
    // cloned native row. During that gap the clone can still expose the
    // previous native thread's active attributes. Keep the clicked synthetic
    // row selected until the route/native state catches up.
    const pendingSyntheticThreadId = normalizeThreadId(syntheticNavigationReveal?.threadId);
    if (
      pendingSyntheticThreadId
      && Number(syntheticNavigationReveal?.expiresAt || 0) > Date.now()
    ) {
      return pendingSyntheticThreadId;
    }

    // Do not resolve the router context before checking the synthetic reveal.
    // The document-wide React-fiber fallback below is intentionally slow and
    // can block the renderer while an existing thread is mounting. A pending
    // synthetic navigation already has the authoritative id for this window.
    const pathname = String(getReactRouterLocationFromSidebar()?.pathname || '');
    const match = pathname.match(/^\/local\/([^/?#]+)/i);
    if (match) {
      try {
        return normalizeThreadId(decodeURIComponent(match[1]));
      } catch {
        return normalizeThreadId(match[1]);
      }
    }

    const activeRows = Array.from(document.querySelectorAll('[data-app-action-sidebar-thread-active="true"]'));
    const activeRow = activeRows.find((row) => {
      const syntheticRow = row.closest('[' + SYNTHETIC_ROW_ATTR + '="threads"]');
      // A native descendant can be restored inside a synthetic clone during
      // React reconciliation. Treat only the synthetic row itself as a
      // synthetic active marker; ignore that stale native descendant.
      return !syntheticRow || row === syntheticRow;
    })
      || activeRows[0];
    const activeId = normalizeThreadId(activeRow?.getAttribute('data-app-action-sidebar-thread-id'));
    if (activeId) return activeId;
    return '';
  }

  function getMainSurface() {
    return document.querySelector('main.main-surface') || document.querySelector('main');
  }

  function getThreadConversationElement() {
    return document.querySelector('[data-thread-find-target="conversation"]');
  }

  function createThreadSpinnerGraphic() {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('width', '24');
    svg.setAttribute('height', '24');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.setAttribute('fill', 'none');
    svg.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
    svg.setAttribute('class', 'icon-xs shrink-0');

    const fadedPath = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    fadedPath.setAttribute('opacity', '0.3');
    fadedPath.setAttribute('d', 'M18 12C18 8.68629 15.3137 6 12 6C8.68629 6 6 8.68629 6 12C6 15.3137 8.68629 18 12 18C15.3137 18 18 18 18 12ZM20 12C20 16.4183 16.4183 20 12 20C7.58172 20 4 16.4183 4 12C4 7.58172 7.58172 4 12 4C16.4183 4 20 7.58172 20 12Z');
    fadedPath.setAttribute('fill', 'currentColor');
    const activePath = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    activePath.setAttribute('d', 'M12 4C16.4183 4 20 7.58172 20 12C20 16.4183 16.4183 20 12 20C7.58172 20 4 16.4183 4 12H6C6 15.3137 8.68629 18 12 18C15.3137 18 18 15.3137 18 12C18 8.68629 15.3137 6 12 6V4Z');
    activePath.setAttribute('fill', 'currentColor');

    svg.appendChild(fadedPath);
    svg.appendChild(activePath);
    return svg;
  }

  function createThreadSpinner() {
    const overlay = document.createElement('div');
    overlay.setAttribute(THREAD_SPINNER_ATTR, 'true');
    overlay.className = 'flex shrink-0 items-center justify-end absolute right-0 top-0 z-10 flex h-full min-w-[52px] items-center justify-end gap-2 pr-1';
    positionSyntheticStatusIndicator(overlay);

    const slot = document.createElement('span');
    slot.className = 'flex h-5 min-w-5 items-center justify-center';
    const spinner = document.createElement('div');
    spinner.className = 'relative flex size-5 shrink-0 items-center justify-center text-token-foreground/70';
    const animated = document.createElement('div');
    animated.className = 'animate-spin inline-flex h-fit w-fit items-center justify-center leading-none contain-layout contain-paint contain-style';
    animated.style.animationDelay = '-540ms';
    animated.style.animationDuration = '2000ms';
    const svg = createThreadSpinnerGraphic();
    animated.appendChild(svg);
    spinner.appendChild(animated);
    slot.appendChild(spinner);
    overlay.appendChild(slot);
    return overlay;
  }

  function createThreadNavigationOverlay() {
    const overlay = document.createElement('div');
    overlay.setAttribute(THREAD_NAVIGATION_OVERLAY_ATTR, 'true');
    overlay.setAttribute('role', 'status');
    overlay.setAttribute('aria-label', 'Loading thread');
    overlay.className = 'pointer-events-none absolute inset-0 z-20 flex items-center justify-center text-token-foreground/80';

    const animated = document.createElement('div');
    animated.className = 'animate-spin inline-flex h-fit w-fit items-center justify-center leading-none contain-layout contain-paint contain-style';
    animated.style.animationDuration = '2000ms';
    const graphic = createThreadSpinnerGraphic();
    graphic.setAttribute('class', 'size-6 shrink-0');
    animated.appendChild(graphic);
    overlay.appendChild(animated);
    return overlay;
  }

  let threadNavigationState = null;
  let threadNavigationTimer = 0;
  let threadNavigationSequence = 0;
  let threadRenderRecoveryTimer = 0;
  let threadRenderRecoveryGeneration = 0;
  let threadRenderRecoveryInFlight = false;
  let threadRenderRecoveryQueued = false;
  const threadRenderRecoveryState = {
    phase: 'idle',
    threadId: '',
    attempts: 0,
    waitAttempts: 0,
    turnCount: 0,
    itemCount: 0,
    remountAttempted: false,
    lastError: '',
    updatedAt: 0
  };

  function clearThreadNavigationLoading(sequence) {
    if (!threadNavigationState || (sequence && threadNavigationState.sequence !== sequence)) return;
    if (threadNavigationTimer) {
      window.clearTimeout(threadNavigationTimer);
      threadNavigationTimer = 0;
    }
    threadNavigationState.overlay?.remove();
    threadNavigationState = null;
    window.__CODEX_PLUS_CONTEXT_BADGE?.clearStatus();
  }

  function isThreadNavigationReady(state) {
    if (normalizeThreadId(getActiveThreadId()) !== state.targetThreadId) return false;
    if (performance.now() - state.startedAt < THREAD_NAVIGATION_MIN_DISPLAY_MS) return false;

    const conversation = getThreadConversationElement();
    const conversationText = normalizeText(conversation?.innerText || '');
    if (conversation && conversation !== state.initialConversation) {
      return conversationText.length > 0;
    }
    if (conversationText && conversationText !== state.initialConversationText) return true;

    return !conversation && performance.now() - state.startedAt >= 350;
  }

  function checkThreadNavigationLoading(sequence) {
    if (!threadNavigationState || threadNavigationState.sequence !== sequence) return;

    const elapsed = performance.now() - threadNavigationState.startedAt;
    if (isThreadNavigationReady(threadNavigationState) || elapsed >= THREAD_NAVIGATION_TIMEOUT_MS) {
      clearThreadNavigationLoading(sequence);
      return;
    }

    threadNavigationTimer = window.setTimeout(() => checkThreadNavigationLoading(sequence), 50);
  }

  function startThreadNavigationLoading(threadId) {
    const targetThreadId = normalizeThreadId(threadId);
    if (!targetThreadId || targetThreadId === normalizeThreadId(getActiveThreadId())) return;
    if (threadNavigationState?.targetThreadId === targetThreadId) return;

    const mainSurface = getMainSurface();
    if (!mainSurface) return;

    clearThreadNavigationLoading();
    const overlay = createThreadNavigationOverlay();
    mainSurface.appendChild(overlay);
    const sequence = ++threadNavigationSequence;
    threadNavigationState = {
      sequence,
      targetThreadId,
      initialConversation: getThreadConversationElement(),
      initialConversationText: normalizeText(getThreadConversationElement()?.innerText || ''),
      startedAt: performance.now(),
      overlay
    };
    window.__CODEX_PLUS_CONTEXT_BADGE?.setStatus('- Loading thread');
    checkThreadNavigationLoading(sequence);
  }

  function updateThreadRenderRecoveryState(patch) {
    Object.assign(threadRenderRecoveryState, patch);
    threadRenderRecoveryState.updatedAt = Date.now();
  }

  function getThreadConversationViewId(root) {
    let fiber = getReactFiberFromSubtree(root);
    let depth = 0;
    while (fiber && depth < 40) {
      const conversationId = normalizeThreadId(fiber.memoizedProps?.conversationId);
      if (conversationId) return conversationId;
      fiber = fiber.return;
      depth += 1;
    }
    return '';
  }

  function getNativeThreadRowStatusState(threadId = getActiveThreadId()) {
    const normalizedThreadId = normalizeThreadId(threadId);
    const row = getNativeThreadRows().find((candidate) =>
      normalizeThreadId(getThreadIdForRow(candidate)) === normalizedThreadId);
    const statusState = row ? getReactThreadStatusState(row) : null;
    return {
      known: Boolean(statusState),
      threadId: normalizedThreadId,
      source: 'native-thread-row-react',
      statusState
    };
  }

  function hasVisibleRenderedThreadTurns(root) {
    if (!root) return false;
    const viewport = root.closest('.thread-scroll-container')
      || root.closest('[data-app-action-timeline-scroll]')
      || getMainSurface();
    if (!viewport) return false;
    const viewportRect = viewport.getBoundingClientRect();
    if (viewportRect.width <= 0 || viewportRect.height <= 0) return false;

    return Array.from(root.querySelectorAll('[data-turn-key]')).some((turn) => {
      const rect = turn.getBoundingClientRect();
      if (rect.width <= 0 || rect.height <= 0) return false;
      if (
        rect.bottom <= viewportRect.top
        || rect.top >= viewportRect.bottom
        || rect.right <= viewportRect.left
        || rect.left >= viewportRect.right
      ) {
        return false;
      }

      let current = turn;
      while (current && root.contains(current)) {
        const style = window.getComputedStyle(current);
        if (style.display === 'none' || style.visibility === 'hidden' || Number(style.opacity) === 0) {
          return false;
        }
        current = current.parentElement;
      }
      return true;
    });
  }

  function hasThreadComposerDraft() {
    const mainSurface = getMainSurface() || document;
    const editors = Array.from(mainSurface.querySelectorAll(
      '[contenteditable="true"], textarea, input:not([type="hidden"])'
    ));
    return editors.some((editor) => {
      if (editor.disabled || editor.readOnly) return false;
      const value = 'value' in editor
        ? editor.value
        : editor.innerText || editor.textContent || '';
      return Boolean(normalizeText(value));
    });
  }

  function notifyThreadRenderSnapshot(manager, threadId) {
    if (!manager || !threadId) return false;

    // A follower window can receive the canonical history but miss the
    // invalidation event that tells React to rebuild its virtualized entries.
    // Notify the store with an explicit history invalidation first; the
    // generic conversation callback does not invalidate that snapshot.
    try {
      const threadStore = manager.threadStore;
      if (typeof threadStore?.notifyConversationCallbacks === 'function') {
        threadStore.notifyConversationCallbacks(threadId, {
          historyInvalidation: true,
          includeAnyCallbacks: true
        });
        return true;
      }
    } catch {
    }

    try {
      if (typeof manager.notifyConversationUpdated === 'function') {
        manager.notifyConversationUpdated(threadId);
        return true;
      }
    } catch {
    }
    return false;
  }

  function getThreadRenderRecoveryRoute(threadId) {
    const location = getReactRouterLocationFromSidebar();
    const pathname = String(location?.pathname || '');
    if (!pathname || pathname === '/') return '';

    const routeContainsThread = pathname.split('/').some((segment) => {
      try {
        return normalizeThreadId(decodeURIComponent(segment)) === threadId;
      } catch {
        return normalizeThreadId(segment) === threadId;
      }
    });
    if (!routeContainsThread) return '';
    return pathname + String(location?.search || '') + String(location?.hash || '');
  }

  function requestThreadRenderRecoveryRemount(threadId, generation) {
    if (
      threadRenderRecoveryState.remountAttempted
      || generation !== threadRenderRecoveryGeneration
      || document.visibilityState !== 'visible'
      || document.hidden
      || normalizeThreadId(getActiveThreadId()) !== threadId
    ) {
      return false;
    }

    const root = getThreadConversationElement();
    if (
      !root
      || getThreadConversationViewId(root) !== threadId
      || hasVisibleRenderedThreadTurns(root)
    ) {
      return false;
    }

    const recoveryRoute = getThreadRenderRecoveryRoute(threadId);
    const navigator = getReactRouterNavigatorFromSidebar();
    if (!recoveryRoute || !navigator) return false;

    const manager = getThreadHydrationManager(getAppScopeFromSidebar());
    if (!manager) return false;
    if (hasThreadComposerDraft()) {
      updateThreadRenderRecoveryState({ phase: 'deferred-user-draft' });
      return true;
    }

    const activeRow = Array.from(document.querySelectorAll('[data-app-action-sidebar-thread-active="true"]'))
      .find((row) => normalizeThreadId(getThreadIdForRow(row)) === threadId);
    const rowWorking = activeRow?.getAttribute('data-codex-plus-thread-working') === 'true'
      || isWorkingThreadStatus(getReactThreadStatusState(activeRow));
    let executionState = null;
    let isStreaming = false;
    try {
      executionState = manager.getThreadExecutionState?.(threadId) || null;
      isStreaming = manager.isConversationStreaming?.(threadId) === true;
    } catch {
      isStreaming = true;
    }
    if (
      rowWorking
      || executionState?.inProgress === true
      || (isStreaming && executionState?.inProgress !== false)
    ) {
      updateThreadRenderRecoveryState({ phase: 'deferred-active-turn' });
      return true;
    }

    const navigate = typeof navigator.replace === 'function'
      ? navigator.replace.bind(navigator)
      : typeof navigator.push === 'function'
        ? navigator.push.bind(navigator)
        : null;
    if (!navigate) return false;

    updateThreadRenderRecoveryState({
      phase: 'remounting',
      remountAttempted: true,
      lastError: ''
    });
    try {
      // A history notification cannot revive a stale virtualizer when its
      // timeline is already complete. Bounce through the home route to force
      // React to mount this exact conversation view again.
      navigate('/');
    } catch (error) {
      updateThreadRenderRecoveryState({
        phase: 'error',
        lastError: String(error?.message || error || 'Thread view remount failed')
      });
      return true;
    }

    window.setTimeout(() => {
      if (threadRenderRecoveryState.threadId !== threadId) return;
      const currentPath = String(navigator.location?.pathname || getReactRouterLocationFromSidebar()?.pathname || '');
      if (currentPath !== '/') {
        updateThreadRenderRecoveryState({ phase: 'remount-aborted-route-changed' });
        return;
      }
      try {
        navigate(recoveryRoute);
        updateThreadRenderRecoveryState({
          phase: 'verifying-remount',
          attempts: 0,
          lastError: ''
        });
        scheduleThreadRenderRecovery(THREAD_RENDER_RECOVERY_RETRY_MS);
      } catch (error) {
        updateThreadRenderRecoveryState({
          phase: 'error',
          lastError: String(error?.message || error || 'Thread view restore failed')
        });
      }
    }, THREAD_RENDER_RECOVERY_REMOUNT_DELAY_MS);
    return true;
  }

  function scheduleThreadRenderRecovery(delayMs = 250, resetAttempts = false) {
    if (threadRenderRecoveryTimer) {
      window.clearTimeout(threadRenderRecoveryTimer);
      threadRenderRecoveryTimer = 0;
    }
    if (resetAttempts) {
      threadRenderRecoveryGeneration += 1;
      updateThreadRenderRecoveryState({
        phase: 'idle',
        attempts: 0,
        waitAttempts: 0,
        remountAttempted: false,
        lastError: ''
      });
    }
    const generation = threadRenderRecoveryGeneration;
    threadRenderRecoveryTimer = window.setTimeout(() => {
      threadRenderRecoveryTimer = 0;
      void recoverActiveThreadRendering(generation);
    }, Math.max(0, delayMs));
  }

  function scheduleThreadRenderRecoveryWait(threadId, generation) {
    if (
      generation !== threadRenderRecoveryGeneration
      || !threadId
      || threadRenderRecoveryState.waitAttempts >= THREAD_RENDER_RECOVERY_MAX_WAIT_ATTEMPTS
    ) {
      return false;
    }

    updateThreadRenderRecoveryState({
      phase: 'waiting-for-history',
      threadId,
      waitAttempts: threadRenderRecoveryState.waitAttempts + 1
    });
    scheduleThreadRenderRecovery(THREAD_RENDER_RECOVERY_RETRY_MS);
    return true;
  }

  async function recoverActiveThreadRendering(generation = threadRenderRecoveryGeneration) {
    if (generation !== threadRenderRecoveryGeneration) return;
    if (threadRenderRecoveryInFlight) {
      threadRenderRecoveryQueued = true;
      return;
    }

    threadRenderRecoveryInFlight = true;
    try {
      await recoverActiveThreadRenderingAttempt(generation);
    } catch (error) {
      if (generation === threadRenderRecoveryGeneration) {
        updateThreadRenderRecoveryState({
          phase: 'error',
          lastError: String(error?.message || error || 'Thread render recovery failed')
        });
      }
    } finally {
      threadRenderRecoveryInFlight = false;
      if (threadRenderRecoveryQueued) {
        threadRenderRecoveryQueued = false;
        scheduleThreadRenderRecovery(0);
      }
    }
  }

  async function recoverActiveThreadRenderingAttempt(generation) {
    if (generation !== threadRenderRecoveryGeneration) return;
    if (syntheticNavigationReveal && Date.now() < syntheticNavigationReveal.expiresAt) return;

    const threadId = normalizeThreadId(getActiveThreadId());
    if (!threadId) return;
    const root = getThreadConversationElement();
    if (!root || getThreadConversationViewId(root) !== threadId) {
      scheduleThreadRenderRecoveryWait(threadId, generation);
      return;
    }

    // A virtualizer can retain turn nodes outside the viewport after a stale
    // background measurement. Count only turns that intersect the real scroll
    // viewport, not nodes stranded in an off-screen virtual range.
    if (hasVisibleRenderedThreadTurns(root)) {
      updateThreadRenderRecoveryState({
        phase: 'recovered',
        threadId,
        attempts: 0,
        remountAttempted: false,
        lastError: ''
      });
      return;
    }

    const scope = getAppScopeFromSidebar();
    const manager = getThreadHydrationManager(scope);
    if (!manager || typeof manager.getConversation !== 'function') {
      scheduleThreadRenderRecoveryWait(threadId, generation);
      return;
    }
    const conversation = manager.getConversation(threadId);
    const historyMetrics = getConversationHistoryMetrics(conversation);
    if (historyMetrics.turnCount === 0 || historyMetrics.itemCount === 0) {
      scheduleThreadRenderRecoveryWait(threadId, generation);
      return;
    }

    if (threadRenderRecoveryState.threadId !== threadId) {
      updateThreadRenderRecoveryState({
        phase: 'idle',
        threadId,
        attempts: 0,
        waitAttempts: 0,
        remountAttempted: false,
        lastError: ''
      });
    }
    if (threadRenderRecoveryState.attempts >= THREAD_RENDER_RECOVERY_MAX_ATTEMPTS) {
      if (!requestThreadRenderRecoveryRemount(threadId, generation)) {
        updateThreadRenderRecoveryState({ phase: 'stalled' });
      }
      return;
    }

    const attempt = threadRenderRecoveryState.attempts + 1;
    updateThreadRenderRecoveryState({
      phase: 'refreshing',
      threadId,
      attempts: attempt,
      waitAttempts: 0,
      turnCount: historyMetrics.turnCount,
      itemCount: historyMetrics.itemCount,
      lastError: ''
    });

    try {
      // Finish any pending canonical-history read before waking the view.
      const canonicalHistory = conversation?.turnHistory?.kind === 'canonical'
        ? conversation.turnHistory.history
        : null;
      if (
        attempt === 1
        && canonicalHistory?.isComplete !== true
        && document.visibilityState === 'visible'
        && !document.hidden
        && typeof manager.getCompleteConversationTurns === 'function'
      ) {
        await withThreadPreloadTimeout(
          manager.getCompleteConversationTurns(threadId),
          'visible thread render recovery'
        );
      }
    } catch (error) {
      if (
        generation === threadRenderRecoveryGeneration
        && threadRenderRecoveryState.threadId === threadId
      ) {
        updateThreadRenderRecoveryState({
          lastError: String(error?.message || error || 'Thread render recovery failed')
        });
      }
    }

    if (
      generation !== threadRenderRecoveryGeneration
      || threadRenderRecoveryState.threadId !== threadId
      || normalizeThreadId(getActiveThreadId()) !== threadId
      || getThreadConversationViewId(getThreadConversationElement()) !== threadId
    ) {
      return;
    }

    try {
      // A background renderer can miss the conversation event or initial
      // virtualizer measurement even though the canonical history is ready.
      notifyThreadRenderSnapshot(manager, threadId);
      window.dispatchEvent(new Event('resize'));
    } catch (error) {
      updateThreadRenderRecoveryState({
        lastError: String(error?.message || error || 'Thread render refresh failed')
      });
    }

    threadRenderRecoveryTimer = window.setTimeout(() => {
      threadRenderRecoveryTimer = 0;
      if (
        generation !== threadRenderRecoveryGeneration
        || threadRenderRecoveryState.threadId !== threadId
      ) {
        return;
      }
      const currentRoot = getThreadConversationElement();
      if (
        normalizeThreadId(getActiveThreadId()) !== threadId
        || !currentRoot
        || getThreadConversationViewId(currentRoot) !== threadId
      ) {
        return;
      }
      if (hasVisibleRenderedThreadTurns(currentRoot)) {
        updateThreadRenderRecoveryState({ phase: 'recovered', lastError: '' });
        return;
      }

      if (threadRenderRecoveryState.attempts < THREAD_RENDER_RECOVERY_MAX_ATTEMPTS) {
        scheduleThreadRenderRecovery(THREAD_RENDER_RECOVERY_RETRY_MS);
        return;
      }

      if (!requestThreadRenderRecoveryRemount(threadId, generation)) {
        updateThreadRenderRecoveryState({ phase: 'stalled' });
      }
    }, THREAD_RENDER_RECOVERY_RETRY_MS);
  }

  function startThreadRenderRecoveryMonitor() {
    if (window.__CODEX_PLUS_THREAD_RENDER_RECOVERY_MONITOR) return;
    window.__CODEX_PLUS_THREAD_RENDER_RECOVERY_MONITOR = true;

    const handleWake = () => {
      if (document.visibilityState === 'visible' && !document.hidden) {
        scheduleThreadRenderRecovery(150, true);
      }
    };
    document.addEventListener('visibilitychange', handleWake);
    window.addEventListener('focus', handleWake);
    window.addEventListener('pageshow', handleWake);
    window.addEventListener('popstate', () => {
      if (syntheticNavigationReveal && Date.now() < syntheticNavigationReveal.expiresAt) return;
      scheduleThreadRenderRecovery(500, true);
    });
    window.setTimeout(() => scheduleThreadRenderRecovery(THREAD_PRELOAD_START_DELAY_MS), 0);
  }

  function getThreadNavigationRowFromEvent(event) {
    const target = event?.target;
    if (!(target instanceof Element)) return null;

    const row = target.closest('[data-app-action-sidebar-thread-id]');
    if (!row) return null;
    // Cloned native rows expose pin/archive controls inside the same wrapper.
    if (target.closest('button[aria-label]') && !target.closest('[data-thread-title-trigger="true"]')) return null;
    return row;
  }

  function handleThreadNavigationEvent(event) {
    const row = getThreadNavigationRowFromEvent(event);
    if (!row) return;

    const isSyntheticRow = Boolean(row.closest('[' + SYNTHETIC_ROW_ATTR + '="threads"]'));
    const threadId = normalizeThreadId(
      row.getAttribute('data-codex-plus-thread-id') || getThreadIdForRow(row)
    );
    if (!threadId) return;
    // Native navigation can swap the same app-store graph as synthetic
    // navigation. Guard the catalog in capture phase, before Codex's row
    // handler changes the route and cached bindings become unsafe to read.
    sidebarCatalogGuardUntil = Date.now() + SYNTHETIC_NAVIGATION_REVEAL_MAX_MS;
    if (!isSyntheticRow || event.type === 'pointerdown') return;
    if (
      startupThreadPreloadCompletedIds.has(threadId)
    ) {
      return;
    }
    startThreadNavigationLoading(threadId);
    // The native Codex route owns history loading for an existing thread. Do
    // not start Plus's manager lookup or render-recovery path from this
    // synthetic activation: the destination composer and virtualizer are
    // still mounting at this point, and a React-scope scan can block the
    // renderer long enough for Codex to enter its error boundary.
  }

  function startThreadNavigationLoadingMonitor() {
    if (window.__CODEX_PLUS_THREAD_NAVIGATION_LOADING_MONITOR) return;
    window.__CODEX_PLUS_THREAD_NAVIGATION_LOADING_MONITOR = true;
    document.addEventListener('pointerdown', handleThreadNavigationEvent, true);
    document.addEventListener('pointerup', handleThreadNavigationEvent, true);
    document.addEventListener('click', handleThreadNavigationEvent, true);
  }

  function getSyntheticThreadButton(row) {
    if (!row) return null;
    return row.matches?.('[data-app-action-sidebar-thread-row]')
      ? row
      : row.querySelector('[data-app-action-sidebar-thread-row]')
      || row.querySelector('[role="button"].group.relative')
      || row.querySelector('[data-app-action-sidebar-thread-title]')?.closest('[role="button"]')
      || row.querySelector('[role="button"]')
      || row;
  }

  function getSyntheticThreadActiveBackgroundTargets(row) {
    if (!row) return [];

    const targets = new Set([row]);
    const preferredButton = getSyntheticThreadButton(row);
    if (preferredButton) targets.add(preferredButton);

    // A cloned native row can contain more than one role=button element after
    // React restores its own thread metadata. Apply the owned active class to
    // every visible button so a stale nested native marker cannot hide the
    // selection background from the actual synthetic row.
    for (const candidate of Array.from(row.querySelectorAll('[role="button"]'))) {
      const rect = candidate.getBoundingClientRect();
      if (rect.width > 0 && rect.height > 0) targets.add(candidate);
    }

    return Array.from(targets).filter((target) => target?.classList);
  }

  function syncSyntheticThreadActiveBackground(row, active) {
    for (const target of getSyntheticThreadActiveBackgroundTargets(row)) {
      // Match the direct class Codex uses on a selected native thread. The
      // hover token is present on synthetic templates, but its plain utility
      // is not guaranteed to be emitted by the current Tailwind build, so it
      // cannot be the only persistent selection marker after the pointer
      // leaves the row.
      target.classList.toggle('bg-primary-ghost-hover', active);
      target.classList.toggle('bg-token-list-hover-background', active);
    }
  }

  function getNativeThreadUnreadIndicator(row) {
    if (!row) return null;
    const button = getSyntheticThreadButton(row);
    if (!button) return null;

    return Array.from(button.querySelectorAll('*')).find((candidate) => {
      if (candidate.hasAttribute(THREAD_UNREAD_INDICATOR_ATTR)) return false;
      if (!candidate.classList.contains('shrink-0') || !candidate.classList.contains('group-hover:hidden')) return false;
      return Boolean(candidate.querySelector('.icon-xs.relative.scale-50 .absolute.inset-0.rounded-full'));
    }) || null;
  }

  function getThreadUnreadIndicator(row) {
    if (!row) return null;

    const owned = row.querySelector('[' + THREAD_UNREAD_INDICATOR_ATTR + ']');
    if (owned) return owned;

    return getNativeThreadUnreadIndicator(row);
  }

  function getThreadNeedsInputIndicator(row) {
    return row?.querySelector('[' + THREAD_NEEDS_INPUT_INDICATOR_ATTR + ']') || null;
  }

  function keepSyntheticUnreadIndicatorVisible(indicator) {
    if (!indicator?.classList) return indicator;
    indicator.classList.remove('group-hover:hidden');
    indicator.classList.remove('group-has-[:focus-visible]:hidden');
    return indicator;
  }

  function positionSyntheticStatusIndicator(indicator) {
    if (!indicator?.style) return indicator;

    // Native unread indicators are normally absolutely positioned at the row
    // edge. A cloned indicator can lose that layout when it is moved into a
    // synthetic row, which makes the inline timestamp shift left. Keep the
    // dot out of the title flex row so timestamps share one right edge.
    indicator.style.position = 'absolute';
    indicator.style.top = '0px';
    // Synthetic Recents rows span the full sidebar width, while native Pinned
    // rows keep an 8px row inset and a 4px status-slot padding. Keep the
    // synthetic status rail 12px from the edge so its dot/spinner shares the
    // native Pinned horizontal position.
    indicator.style.right = '12px';
    indicator.style.left = 'auto';
    indicator.style.height = '100%';
    indicator.style.minWidth = '52px';
    indicator.style.display = 'flex';
    indicator.style.alignItems = 'center';
    indicator.style.justifyContent = 'flex-end';
    indicator.style.paddingRight = '4px';
    indicator.style.zIndex = '10';
    indicator.style.pointerEvents = 'none';
    return indicator;
  }

  function positionNativeThreadStatusSlot(row) {
    if (!row) return;

    for (const nativeRow of Array.from(row.querySelectorAll('[data-app-action-sidebar-thread-row]'))) {
      const statusSlot = Array.from(nativeRow.querySelectorAll('*')).find((candidate) => {
        return candidate.classList.contains('shrink-0')
          && candidate.classList.contains('group-hover:hidden');
      });
      if (!statusSlot || !statusSlot.parentElement) continue;

      // Native working/unread slots can reserve 24px even when their visible
      // child is hidden. Overlay the slot so that it cannot move the timestamp.
      const contentRow = statusSlot.parentElement;
      contentRow.style.position = 'relative';
      statusSlot.style.position = 'absolute';
      statusSlot.style.top = '0px';
      statusSlot.style.right = '0px';
      statusSlot.style.height = '100%';
    }
  }

  function installNativeThreadStatusSlotStyle() {
    const styleId = 'codex-plus-thread-status-slot-style';
    if (document.getElementById(styleId)) return;

    const style = document.createElement('style');
    style.id = styleId;
    style.textContent = '[data-app-action-sidebar-section-heading="Pinned"] [data-pinned-content-tab-drop-key]:not([data-codex-plus-local-pin]) { display: none !important; }'
      + '[data-app-action-sidebar-thread-row] [class~="shrink-0"][class~="group-hover:hidden"] {'
      + 'position: absolute !important; top: 0 !important; right: 0 !important; height: 100% !important;'
      + '}'
      + '[' + THREAD_TIMESTAMP_ATTR + '] [data-thread-title="true"] {'
      + 'box-sizing: border-box !important; padding-right: ' + THREAD_TIMESTAMP_GUTTER + ' !important;'
      + '}';
    (document.head || document.documentElement).appendChild(style);
  }

  function getNativeThreadUnreadState(row) {
    const statusState = getReactThreadStatusState(row);
    if (statusState && typeof statusState.type === 'string'
      && (statusState.unread !== undefined || statusState.unreadCount !== undefined)) {
      return Boolean(statusState.unread || Number(statusState.unreadCount || 0) > 0);
    }

    // Projects can render the unread dot before (or without) exposing the
    // matching React status props. The rendered native row is still the
    // source of truth in that case, and Recents must mirror what the user
    // can already see there.
    return getThreadUnreadIndicator(row) ? true : null;
  }

  function createThreadUnreadIndicator() {
    const indicator = document.createElement('div');
    indicator.className = 'flex shrink-0 items-center justify-end absolute right-0 top-0 z-10 flex h-full min-w-[52px] items-center justify-end gap-2 pr-1 group-hover:hidden group-has-[:focus-visible]:hidden';
    indicator.setAttribute(THREAD_UNREAD_INDICATOR_ATTR, 'true');
    indicator.setAttribute('aria-hidden', 'true');

    const slot = document.createElement('span');
    slot.className = 'flex h-5 min-w-5 items-center justify-center';
    const status = document.createElement('div');
    status.className = 'relative flex size-5 shrink-0 items-center justify-center text-token-description-foreground';
    const icon = document.createElement('span');
    icon.className = 'icon-xs relative scale-50';
    const dot = document.createElement('span');
    dot.className = 'absolute inset-0 rounded-full';
    // The native project row provides this token in some Codex surfaces, but
    // synthetic Recents can render outside that theme scope. Keep the dot
    // visible even when the custom property is unavailable.
    dot.style.backgroundColor = 'var(--vscode-textLink-foreground, #3794ff)';
    icon.appendChild(dot);
    status.appendChild(icon);
    slot.appendChild(status);
    indicator.appendChild(slot);
    return indicator;
  }

  function createThreadNeedsInputIndicator() {
    const indicator = document.createElement('span');
    indicator.setAttribute(THREAD_NEEDS_INPUT_INDICATOR_ATTR, 'true');
    indicator.setAttribute('role', 'status');
    indicator.setAttribute('aria-label', 'Needs input');
    indicator.setAttribute('title', 'Needs input');
    indicator.textContent = '?';
    indicator.className = 'inline-flex size-6 min-w-6 items-center justify-center rounded-full p-0 text-sm font-semibold leading-none';
    indicator.style.backgroundColor = 'var(--vscode-textLink-activeBackground, #dbeafe)';
    indicator.style.color = 'var(--vscode-textLink-foreground, #2563eb)';
    indicator.style.width = '1.5rem';
    indicator.style.minWidth = '1.5rem';
    indicator.style.height = '1.5rem';
    indicator.style.borderRadius = '50%';
    indicator.style.padding = '0';
    indicator.style.fontWeight = '600';
    indicator.style.lineHeight = '1.5rem';
    indicator.style.pointerEvents = 'none';
    return indicator;
  }

  function createThreadReviewIndicator(label) {
    const indicator = document.createElement('span');
    indicator.setAttribute(THREAD_REVIEW_INDICATOR_ATTR, 'true');
    indicator.setAttribute('role', 'status');
    indicator.setAttribute('aria-label', label);
    indicator.setAttribute('title', label);
    indicator.textContent = 'R';
    indicator.className = 'inline-flex size-6 min-w-6 items-center justify-center rounded-full p-0 text-xs font-semibold leading-none';
    indicator.style.backgroundColor = 'var(--vscode-badge-background, #ede9fe)';
    indicator.style.color = 'var(--vscode-badge-foreground, #6d28d9)';
    indicator.style.width = '1.5rem';
    indicator.style.minWidth = '1.5rem';
    indicator.style.height = '1.5rem';
    indicator.style.borderRadius = '50%';
    indicator.style.padding = '0';
    indicator.style.fontWeight = '600';
    indicator.style.lineHeight = '1.5rem';
    indicator.style.pointerEvents = 'none';
    return indicator;
  }

  function positionSyntheticNeedsInputIndicator(indicator) {
    if (!indicator?.style) return indicator;
    indicator.style.position = 'absolute';
    indicator.style.top = '50%';
    indicator.style.right = '12px';
    indicator.style.left = 'auto';
    indicator.style.transform = 'translateY(-50%)';
    indicator.style.width = '1.5rem';
    indicator.style.minWidth = '1.5rem';
    indicator.style.height = '1.5rem';
    indicator.style.borderRadius = '50%';
    indicator.style.padding = '0';
    indicator.style.display = 'inline-flex';
    indicator.style.alignItems = 'center';
    indicator.style.justifyContent = 'center';
    indicator.style.zIndex = '10';
    indicator.style.pointerEvents = 'none';
    return indicator;
  }

  function removeSyntheticWorkingIndicatorsForNeedsInput(row) {
    if (!row) return;
    for (const attribute of [
      THREAD_SPINNER_ATTR,
      THREAD_PRELOAD_SPINNER_ATTR,
      THREAD_PRELOAD_COMPLETE_ATTR
    ]) {
      for (const indicator of Array.from(row.querySelectorAll('[' + attribute + ']'))) {
        indicator.remove();
      }
    }
    removeSyntheticNativeWorkingIndicators(row);
  }

  function removeSyntheticNativeNeedsInputMarkers(row) {
    if (!row) return;
    const markerPattern = /^(?:needs\s+input|input\s+required|waiting\s+for\s+input)$/i;
    const attributes = ['aria-label', 'title', 'data-status', 'data-state'];
    for (const element of Array.from(row.querySelectorAll('*'))) {
      const hasMarkerAttribute = attributes.some((attribute) => {
        return markerPattern.test(normalizeText(element.getAttribute(attribute)));
      });
      const hasMarkerText = element.children.length === 0
        && markerPattern.test(normalizeText(element.textContent));
      if (hasMarkerAttribute || hasMarkerText) element.remove();
    }
  }

  function syncThreadNeedsInputIndicator(row, nativeRow, liveRecord, entryNeedsInput, entryStatus, entryWaitingForReview) {
    if (!row) return;

    const existing = getThreadNeedsInputIndicator(row);
    const nativeStatus = nativeRow ? getReactThreadStatusState(nativeRow) : null;
    const liveStatus = liveRecord?.threadRuntimeStatus || null;
    const fallbackStatus = entryStatus || null;
    const status = getAuthoritativeThreadStatus(liveStatus, nativeStatus, fallbackStatus);
    const hasCurrentStatus = hasThreadStatusType(status);
    const needsInput = hasCurrentStatus
      ? isNeedsInputStatus(status)
      : Boolean(entryNeedsInput === true || hasNeedsInputMarker(nativeRow));
    const waitingForReview = hasCurrentStatus
      ? isWaitingForReviewStatus(status)
      : Boolean(entryWaitingForReview || isWaitingForReviewStatus(fallbackStatus) || hasWaitingForReviewMarker(nativeRow));
    const statusType = getThreadStatusType(status)
      || (needsInput ? 'needs_input' : (waitingForReview ? 'waiting_for_review' : 'unknown'));
    row.setAttribute(THREAD_STATUS_ATTR, statusType);
    row.setAttribute(THREAD_NEEDS_INPUT_ATTR, needsInput ? 'true' : 'false');
    scheduleCodexTaskbarBadgeUpdate();

    const reviewIndicator = row.querySelector('[' + THREAD_REVIEW_INDICATOR_ATTR + ']');
    if (!waitingForReview || needsInput) {
      if (reviewIndicator) reviewIndicator.remove();
    } else {
      const unreadIndicator = getThreadUnreadIndicator(row);
      if (unreadIndicator) unreadIndicator.remove();
      const label = getThreadReviewStatusLabel(status || fallbackStatus, nativeRow);
      const button = getSyntheticThreadButton(row);
      if (button) {
        if (!reviewIndicator || reviewIndicator.getAttribute('aria-label') !== label) {
          const next = positionSyntheticNeedsInputIndicator(createThreadReviewIndicator(label));
          if (reviewIndicator) reviewIndicator.replaceWith(next);
          else button.appendChild(next);
        }
      }
    }

    if (!needsInput) {
      if (existing) existing.remove();
      syncThreadTimestampVisibility(row);
      return;
    }

    // A pending input request is the most actionable row state. Keep its
    // question badge in the same right-side rail, replacing the less useful
    // unread dot when both states are reported for the same thread.
    const unreadIndicator = getThreadUnreadIndicator(row);
    if (unreadIndicator) unreadIndicator.remove();

    const button = getSyntheticThreadButton(row);
    if (!button) {
      scheduleCodexTaskbarBadgeUpdate();
      return;
    }
    removeSyntheticWorkingIndicatorsForNeedsInput(row);
    const questionLabel = [
      'has_question',
      'question',
      'question_required'
    ].includes(getThreadStatusType(status))
      || (typeof status === 'object' && (status.hasQuestion === true || status.has_question === true))
      ? 'Has a question'
      : 'Needs input';
    const next = positionSyntheticNeedsInputIndicator(createThreadNeedsInputIndicator());
    next.setAttribute('aria-label', questionLabel);
    next.setAttribute('title', questionLabel);
    if (existing) {
      existing.replaceWith(next);
      syncThreadTimestampVisibility(row);
      return;
    }

    const mainContent = Array.from(button.children).find((candidate) => {
      return candidate.querySelector?.('[data-thread-title-trigger="true"]')
        || candidate.querySelector?.('[data-thread-title="true"]');
    });
    if (mainContent?.parentElement === button) {
      button.insertBefore(next, mainContent);
    } else {
      button.appendChild(next);
    }
    syncThreadTimestampVisibility(row);
  }

  function syncThreadUnreadIndicator(row, nativeRow, liveRecord, entryUnread, entryUnreadKnown) {
    if (!row) return;

    const existing = row.querySelector('[' + THREAD_UNREAD_INDICATOR_ATTR + ']');
    const threadId = normalizeThreadId(row.getAttribute('data-codex-plus-thread-id') || getThreadIdForRow(row));
    const nativeUnread = nativeRow ? getNativeThreadUnreadState(nativeRow) : null;
    // Synthetic Recents rows are cloned from native rows, which may already
    // contain Codex's unread dot. Remove that cloned dot so the Plus-owned
    // status rail below remains the only visible unread indicator.
    if (isSyntheticRecentRow(row)) {
      const clonedNativeIndicator = getNativeThreadUnreadIndicator(row);
      if (clonedNativeIndicator && !clonedNativeIndicator.hasAttribute(THREAD_UNREAD_INDICATOR_ATTR)) {
        clonedNativeIndicator.remove();
      }
    }
    const liveUnreadKnown = liveRecord?.unreadStateKnown === true;
    const liveUnread = liveUnreadKnown
      ? Boolean(liveRecord?.hasUnreadTurn || Number(liveRecord?.unreadCount || 0) > 0)
      : null;
    const catalogUnread = typeof entryUnread === 'boolean' && entryUnreadKnown !== false ? entryUnread : null;
    const activeThread = Boolean(threadId && threadId === normalizeThreadId(getActiveThreadId()));
    // The live conversation catalog is the current source of truth. The native
    // sidebar row can briefly retain an old unread flag while Codex reconciles
    // the opened thread, which otherwise makes the dot flicker back on.
    const authoritativeUnread = activeThread
      ? false
      : liveUnread !== null
        ? liveUnread
        : catalogUnread !== null
          ? catalogUnread
          : nativeUnread;
    if (threadId && nativeUnread !== null) {
      if (nativeUnread) {
        nativeThreadUnreadStateCache.add(threadId);
      } else {
        nativeThreadUnreadStateCache.delete(threadId);
      }
    }
    if (threadId && liveUnread !== null && nativeUnread === null) {
      if (liveUnread) {
        nativeThreadUnreadStateCache.add(threadId);
      } else {
        nativeThreadUnreadStateCache.delete(threadId);
      }
    }
    if (authoritativeUnread === false) {
      row.setAttribute('data-codex-plus-thread-unread', 'false');
      if (existing) existing.remove();
      if (threadId) {
        nativeThreadUnreadStateCache.delete(threadId);
      }
      syncThreadTimestampVisibility(row);
      scheduleCodexTaskbarBadgeUpdate();
      return;
    }
    const cachedUnread = Boolean(threadId && nativeThreadUnreadStateCache.has(threadId));
    const hasUnread = Boolean(authoritativeUnread === true || cachedUnread);
    row.setAttribute('data-codex-plus-thread-unread', hasUnread ? 'true' : 'false');
    if (!hasUnread) {
      if (existing) existing.remove();
      syncThreadTimestampVisibility(row);
      scheduleCodexTaskbarBadgeUpdate();
      return;
    }

    // Refreshes are frequent while the conversation catalog and native sidebar
    // reconcile. Keep the current node when the unread state is still true;
    // replacing it on every refresh causes the dot to visibly flicker.
    if (existing && hasUnread) {
      syncThreadTimestampVisibility(row);
      scheduleCodexTaskbarBadgeUpdate();
      return;
    }

    const button = getSyntheticThreadButton(row);
    if (!button) return;

    // Recreate only the unread dot. Do not copy the native status slot or its
    // decorative SVG into the synthetic Recents row.
    const next = positionSyntheticStatusIndicator(keepSyntheticUnreadIndicatorVisible(
      createThreadUnreadIndicator()
    ));
    next.setAttribute(THREAD_UNREAD_INDICATOR_ATTR, 'true');
    if (existing) {
      existing.replaceWith(next);
      syncThreadTimestampVisibility(row);
      return;
    }

    const mainContent = Array.from(button.children).find((candidate) => {
      return candidate.querySelector?.('[data-thread-title-trigger="true"]');
    });
    if (mainContent?.parentElement === button) {
      button.insertBefore(next, mainContent);
    } else {
      button.appendChild(next);
    }
    syncThreadTimestampVisibility(row);
    scheduleCodexTaskbarBadgeUpdate();
  }

  function syncThreadTimestampVisibility(row) {
    if (!row) return;
    const labelRow = row.hasAttribute('data-app-action-sidebar-project-row')
      ? row
      : (row.querySelector('[data-app-action-sidebar-project-row]') || row);
    if (!isThreadSidebarRow(labelRow)) return;

    const hidden = shouldHideThreadTimestamp(labelRow);
    // Pinned unread/working rows can arrive without timestamp metadata because
    // Codex already removed the label. They still need the original gutter so
    // the status dot cannot overlap the title.
    const hasTimestamp = Boolean(normalizeText(labelRow.getAttribute(THREAD_TIMESTAMP_ATTR))) || hidden;
    for (const timestampElement of Array.from(labelRow.querySelectorAll('[' + NATIVE_TIMESTAMP_ELEMENT_ATTR + ']'))) {
      timestampElement.hidden = hidden;
      timestampElement.setAttribute('aria-hidden', hidden ? 'true' : 'false');
      timestampElement.style.setProperty('display', hidden ? 'none' : '');
    }
    const titleElement = getThreadTitleElement(labelRow);
    if (titleElement) {
      // Hiding the label must not give the title the timestamp's space back:
      // the working/unread status rail still occupies that same right edge.
      titleElement.style.boxSizing = 'border-box';
      titleElement.style.paddingRight = hasTimestamp ? THREAD_TIMESTAMP_GUTTER : '';
    }
  }

  function syncThreadSpinner(row, working, nativeRow) {
    if (!row) return;
    const ownedSpinners = Array.from(row.querySelectorAll('[' + THREAD_SPINNER_ATTR + ']'));
    const existing = ownedSpinners.shift() || null;
    // Reconciliation can retain an older owned fallback while another window
    // refreshes the same working thread. Keep the row invariant explicit:
    // one working thread gets exactly one Plus-owned spinner.
    for (const duplicate of ownedSpinners) duplicate.remove();

    if (row.getAttribute(THREAD_NEEDS_INPUT_ATTR) === 'true') {
      if (existing) existing.remove();
      return;
    }

    // Native Codex rows already own their working indicator. Plus only needs
    // a fallback for synthetic Recents rows, whose source project row may be
    // collapsed and therefore not visible. Remove any fallback left by an
    // older payload, but never add a second indicator to a native row.
    if (nativeRow) {
      if (existing) existing.remove();
      return;
    }

    removeSyntheticNativeWorkingIndicators(row);
    if (!working) {
      if (existing) existing.remove();
      return;
    }
    if (existing) return;

    const button = getSyntheticThreadButton(row);
    if (!button) return;
    if (window.getComputedStyle(button).position === 'static') {
      button.classList.add('relative');
    }
    button.appendChild(createThreadSpinner());
  }

  function createThreadPreloadCompleteIndicator() {
    const indicator = createThreadSpinner();
    positionSyntheticPreloadIndicator(indicator);
    indicator.removeAttribute(THREAD_SPINNER_ATTR);
    indicator.setAttribute(THREAD_PRELOAD_COMPLETE_ATTR, 'true');
    indicator.setAttribute('role', 'status');
    indicator.setAttribute('aria-label', 'Thread preloaded');
    const animated = indicator.querySelector('.animate-spin');
    if (animated) {
      animated.classList.remove('animate-spin');
      animated.style.animation = 'none';
      const check = document.createElement('span');
      check.className = 'text-sm font-semibold leading-none text-token-success';
      // Keep the source ASCII-only so the installed PowerShell payload cannot
      // turn the completion mark into mojibake when it crosses the runtime boundary.
      check.textContent = String.fromCharCode(0x2713);
      const svg = animated.querySelector('svg');
      // Replace the spinner graphic in-place so the check uses the exact same
      // centered status slot. Leaving an empty SVG beside it shifts the check.
      if (svg) svg.replaceWith(check);
      else animated.appendChild(check);
    }
    return indicator;
  }

  function syncThreadPreloadIndicator(row, loading, completed) {
    if (!row) return;
    const spinner = row.querySelector('[' + THREAD_PRELOAD_SPINNER_ATTR + ']');
    const complete = row.querySelector('[' + THREAD_PRELOAD_COMPLETE_ATTR + ']');
    if (row.getAttribute(THREAD_NEEDS_INPUT_ATTR) === 'true') {
      if (spinner) spinner.remove();
      if (complete) complete.remove();
      return;
    }
    if (loading) {
      if (complete) complete.remove();
      if (spinner) return;
      const button = getSyntheticThreadButton(row);
      if (!button) return;
      if (window.getComputedStyle(button).position === 'static') button.classList.add('relative');
      const next = createThreadSpinner();
      positionSyntheticPreloadIndicator(next);
      next.removeAttribute(THREAD_SPINNER_ATTR);
      next.setAttribute(THREAD_PRELOAD_SPINNER_ATTR, 'true');
      next.setAttribute('role', 'status');
      next.setAttribute('aria-label', 'Preloading thread');
      button.appendChild(next);
      return;
    }
    if (spinner) spinner.remove();
    if (!completed || complete) return;
    const button = getSyntheticThreadButton(row);
    if (button) button.appendChild(createThreadPreloadCompleteIndicator());
  }

  function positionSyntheticPreloadIndicator(indicator) {
    if (!indicator?.style) return indicator;
    indicator.style.position = 'absolute';
    indicator.style.top = '0px';
    // Keep the preload status inside the button's reserved left padding.
    // A negative gutter offset is clipped when the sidebar is flush with the
    // viewport edge, which made the status disappear off-screen.
    indicator.style.left = '0px';
    indicator.style.right = 'auto';
    indicator.style.minWidth = '24px';
    indicator.style.paddingLeft = '4px';
    indicator.style.paddingRight = '0px';
    indicator.style.justifyContent = 'flex-start';
    indicator.style.zIndex = '20';
    indicator.style.pointerEvents = 'none';
    indicator.style.background = 'var(--background-token-primary, transparent)';
    return indicator;
  }

  function syncStartupThreadPreloadIndicators() {
    const workingThreadIds = getWorkingThreadIds();
    for (const row of Array.from(document.querySelectorAll('[' + SYNTHETIC_ROW_ATTR + '="threads"]'))) {
      const threadId = normalizeThreadId(row.getAttribute('data-codex-plus-thread-id'));
      const working = Boolean(threadId && workingThreadIds.has(threadId));
      syncThreadPreloadIndicator(
        row,
        !working && Boolean(threadId && startupThreadPreloadActiveIds.has(threadId)),
        !working && Boolean(threadId && startupThreadPreloadCompletedIds.has(threadId))
      );
    }
  }

  function syncSyntheticThreadActiveState() {
    const activeThreadId = getActiveThreadId();
    const workingThreadIds = getWorkingThreadIds();
    for (const row of getNativeThreadRows()) {
      const threadId = normalizeThreadId(getThreadIdForRow(row));
      const working = Boolean(threadId && workingThreadIds.has(threadId));
      const status = getReactThreadStatusState(row);
      const statusType = getThreadStatusType(status);
      row.setAttribute(THREAD_STATUS_ATTR, working
        ? 'working'
        : (isWorkingThreadStatus(status) ? 'idle' : (statusType || 'unknown')));
      row.setAttribute('data-codex-plus-thread-working', working ? 'true' : 'false');
      syncThreadSpinner(row, working, true);
      syncThreadTimestampVisibility(row);
    }

    for (const row of Array.from(document.querySelectorAll('[' + SYNTHETIC_ROW_ATTR + '="threads"]'))) {
      const threadId = normalizeThreadId(row.getAttribute('data-codex-plus-thread-id'));
      const active = Boolean(threadId && activeThreadId && threadId === activeThreadId);
      const working = Boolean(threadId && workingThreadIds.has(threadId));
      const needsInput = row.getAttribute(THREAD_NEEDS_INPUT_ATTR) === 'true';
      const currentStatusType = getThreadStatusType(row.getAttribute(THREAD_STATUS_ATTR));
      row.setAttribute(THREAD_STATUS_ATTR, needsInput
        ? 'needs_input'
        : working
          ? 'working'
          : (isWorkingThreadStatus(currentStatusType) ? 'idle' : (currentStatusType || 'unknown')));
      row.setAttribute('data-app-action-sidebar-thread-active', active ? 'true' : 'false');
      row.setAttribute('data-codex-plus-thread-working', working ? 'true' : 'false');
      if (active) {
        row.setAttribute('aria-current', 'page');
      } else {
        row.removeAttribute('aria-current');
      }

      syncSyntheticThreadActiveBackground(row, active);
      syncThreadSpinner(row, working, false);
      syncThreadTimestampVisibility(row);
    }
    reportTaskbarNeedsInput();
  }

  function withThreadPreloadTimeout(operation, phase) {
    let timeoutId = 0;
    const timeout = new Promise((resolve, reject) => {
      timeoutId = window.setTimeout(() => {
        reject(new Error('Thread preload timed out during ' + phase));
      }, THREAD_PRELOAD_TIMEOUT_MS);
    });
    return Promise.race([Promise.resolve(operation), timeout]).finally(() => {
      window.clearTimeout(timeoutId);
    });
  }

  function getConversationHistoryMetrics(conversation) {
    if (!conversation) {
      return { turnCount: 0, itemCount: 0 };
    }

    const legacyTurns = Array.isArray(conversation.turns) ? conversation.turns : [];
    if (legacyTurns.length > 0) {
      return {
        turnCount: legacyTurns.length,
        itemCount: legacyTurns.reduce((count, turn) => (
          count + (Array.isArray(turn?.items) ? turn.items.length : 0)
        ), 0)
      };
    }

    // Newer Codex builds keep loaded turns in canonical history while the
    // compatibility `conversation.turns` array remains empty. Count the
    // canonical entities as well so a real history load is not mistaken for
    // the empty conversation placeholder used by sidebar hydration.
    const history = conversation.turnHistory?.kind === 'canonical'
      ? conversation.turnHistory.history
      : null;
    const entitiesByKey = history?.entitiesByKey;
    const readCanonicalEntity = (entry) => {
      const entityKey = typeof entry === 'string'
        ? entry
        : entry?.value || entry?.key || '';
      if (!entityKey) return null;
      if (typeof entitiesByKey?.get === 'function') {
        return entitiesByKey.get(entityKey) || null;
      }
      return entitiesByKey?.[entityKey] || null;
    };
    const canonicalTurns = Array.isArray(history?.islands)
      ? history.islands.flatMap((island) => (
        Array.isArray(island?.entries)
          ? island.entries
            .map(readCanonicalEntity)
            .filter((turn) => turn && Array.isArray(turn.items))
          : []
      ))
      : [];
    return {
      turnCount: canonicalTurns.length,
      itemCount: canonicalTurns.reduce((count, turn) => count + turn.items.length, 0)
    };
  }

  function hasUsableConversationHistory(conversation) {
    const metrics = getConversationHistoryMetrics(conversation);
    return metrics.turnCount > 0 && metrics.itemCount > 0;
  }

  async function ensureThreadResumedForHistory(manager, threadId, fallbackConversation = null, forceResume = false) {
    let conversation = typeof manager?.getConversation === 'function'
      ? manager.getConversation(threadId)
      : fallbackConversation;
    const needsResume = typeof manager?.needsResume === 'function'
      ? manager.needsResume(threadId)
      : conversation?.resumeState === 'needs_resume';
    const resumeState = normalizeText(conversation?.resumeState).toLowerCase();
    const explicitlyResumed = resumeState === 'resumed'
      || conversation?.isResumed === true
      || conversation?.resumed === true;
    const shouldResume = forceResume || needsResume === true || !explicitlyResumed;
    const resumeConversation = typeof manager?.resumeConversationForUnavailableOwner === 'function'
      ? manager.resumeConversationForUnavailableOwner.bind(manager)
      : typeof manager?.maybeResumeConversation === 'function'
        ? manager.maybeResumeConversation.bind(manager)
        : null;
    if (
      !resumeConversation
      || !shouldResume
    ) {
      return conversation;
    }

    try {
      const conversationCwd = typeof manager.getConversationCwd === 'function'
        ? manager.getConversationCwd(threadId)
        : conversation?.cwd;
      const resumeOptions = {
        conversationId: threadId,
        model: null,
        serviceTier: null,
        reasoningEffort: null,
        workspaceRoots: [
          conversationCwd || '/'
        ],
        collaborationMode: conversation?.latestCollaborationMode ?? null
      };
      try {
        // Current Codex managers take the conversation id first and options
        // second. Older managers accepted the options object as their only
        // argument, so retain that fallback for compatibility.
        await withThreadPreloadTimeout(
          resumeConversation(threadId, resumeOptions),
          'thread navigation resume'
        );
      } catch (firstError) {
        try {
          await withThreadPreloadTimeout(
            resumeConversation(resumeOptions),
            'thread navigation resume compatibility'
          );
        } catch {
          throw firstError;
        }
      }
      conversation = typeof manager.getConversation === 'function'
        ? manager.getConversation(threadId)
        : conversation;
    } catch {
      // A thread can already be resumed by another Codex window. Continue
      // and let the history APIs report whether the store is usable.
    }
    return conversation;
  }

  async function hydrateThreadForNavigation(manager, threadId) {
    let existingConversation = typeof manager?.getConversation === 'function'
      ? manager.getConversation(threadId)
      : null;
    // A collapsed project may not have mounted its native thread row yet.
    // Hydrate through Codex's mounted manager without activating the native
    // summary (which would expand the source project). The caller starts this
    // work before routing but deliberately does not await it.
    // A registered conversation with an empty turns array is only a metadata
    // placeholder. The route may render that placeholder briefly; the
    // background history path below fills it before render recovery settles.
    if (existingConversation && hasUsableConversationHistory(existingConversation)) {
      return existingConversation;
    }
    if (typeof manager?.hydrateBackgroundThreads !== 'function') {
      return existingConversation || null;
    }

    await withThreadPreloadTimeout(
      manager.hydrateBackgroundThreads([threadId], { includeTurns: true }),
      'thread navigation hydration'
    );

    existingConversation = typeof manager.getConversation === 'function'
      ? manager.getConversation(threadId)
      : existingConversation;

    existingConversation = await ensureThreadResumedForHistory(
      manager,
      threadId,
      existingConversation
    );

    // `hydrateBackgroundThreads` intentionally preserves a resumed local
    // conversation as a metadata-only placeholder on recent builds. This
    // follow-up uses the manager's normal background-history path, which
    // applies canonical turns to the mounted store after the route changes.
    if (
      !hasUsableConversationHistory(existingConversation)
      && typeof manager.loadBackgroundThreadHistoryPage === 'function'
    ) {
      try {
        await withThreadPreloadTimeout(
          manager.loadBackgroundThreadHistoryPage(threadId),
          'thread navigation background history'
        );
      } catch {
        // Complete-history loading below may still succeed when another
        // window is already hydrating the same thread.
      }
    }

    // Newer Codex builds keep hydrated history in the normalized turn store
    // while leaving conversation.turns empty. Materialize the canonical turn
    // list in the mounted store. The caller wakes the view after this finishes
    // so the route can change without waiting for the complete history read.
    let completeTurns = null;
    let completeTurnsError = null;
    if (typeof manager.getCompleteConversationTurns === 'function') {
      try {
        completeTurns = await withThreadPreloadTimeout(
          manager.getCompleteConversationTurns(threadId),
          'thread navigation history'
        );
      } catch (error) {
        completeTurnsError = error;
      }
    }
    const hydratedConversation = typeof manager.getConversation === 'function'
      ? manager.getConversation(threadId)
      : null;
    const hasHydratedTurns = hasUsableConversationHistory(hydratedConversation);
    if (
      !hasHydratedTurns
      && (!Array.isArray(completeTurns) || completeTurns.length === 0)
    ) {
      throw completeTurnsError || new Error('Thread navigation hydration did not populate the conversation store');
    }
    return hydratedConversation;
  }

  function startThreadNavigationHydration(manager, threadId) {
    const normalizedThreadId = normalizeThreadId(threadId);
    if (!normalizedThreadId) return Promise.resolve(null);

    const pendingNavigation = threadNavigationHydrationPromises.get(normalizedThreadId);
    if (pendingNavigation) return pendingNavigation;

    // Reuse a startup preload if an older payload or a future compatibility
    // path has already started one. The route must still be allowed to render
    // while that promise finishes.
    const pendingPreload = startupThreadPreloadPromises.get(normalizedThreadId);
    if (pendingPreload) return pendingPreload;

    const hydration = Promise.resolve()
      .then(() => hydrateThreadForNavigation(manager, normalizedThreadId))
      .finally(() => threadNavigationHydrationPromises.delete(normalizedThreadId));
    threadNavigationHydrationPromises.set(normalizedThreadId, hydration);
    return hydration;
  }

  function updateStartupThreadPreloadState(patch) {
    Object.assign(startupThreadPreloadState, patch);
    startupThreadPreloadState.updatedAt = Date.now();
  }

  function updateStartupThreadPhase(threadId, phase) {
    startupThreadPreloadState.threadPhases[threadId] = phase;
    startupThreadPreloadState.updatedAt = Date.now();
  }

  function getThreadHydrationManager(scope, requireCompleteTurnApis = false) {
    if (!scope || (typeof scope !== 'object' && typeof scope !== 'function')) return null;
    const isHydrationCandidate = (candidate) => (
      candidate
      && typeof candidate.getConversation === 'function'
      && typeof candidate.hydrateBackgroundThreads === 'function'
      && (!requireCompleteTurnApis || (
        typeof candidate.getThreadWorkspaceState === 'function'
        && typeof candidate.getCompleteConversationTurns === 'function'
      ))
    );

    const cachedManager = threadHydrationManagerCache.get(scope);
    const cachedManagerHasBaseApis = Boolean(
      cachedManager
      && typeof cachedManager.getConversation === 'function'
      && typeof cachedManager.hydrateBackgroundThreads === 'function'
    );
    if (cachedManagerHasBaseApis && isHydrationCandidate(cachedManager)) return cachedManager;
    if (!cachedManagerHasBaseApis && cachedManager) {
      threadHydrationManagerCache.delete(scope);
    }

    // The current navigation path only needs the conversation store and the
    // canonical background hydration API. The workspace/complete-turn APIs
    // belonged to the older resume-based preload path and are not guaranteed
    // to exist on newer mounted managers. Startup preload can still request
    // those legacy APIs explicitly because it has a stricter completeness
    // contract.
    const resolveCandidate = (readCandidate) => {
      try {
        const candidate = readCandidate();
        return isHydrationCandidate(candidate) ? candidate : null;
      } catch {
        return null;
      }
    };

    // Older Codex builds expose manager signals through cachedBindings. Keep
    // this path alongside familyBindings so a release changing the scope
    // binding representation does not make Recents navigation disappear.
    const cachedBindings = scope?.node?.cachedBindings;
    if (cachedBindings && typeof cachedBindings.entries === 'function') {
      for (const [binding] of cachedBindings.entries()) {
        const candidate = resolveCandidate(() => scope.get(binding))
          || resolveCandidate(() => scope.get(binding, 'local'));
        if (candidate) {
          threadHydrationManagerCache.set(scope, candidate);
          return candidate;
        }
      }
    }

    const familyBindings = scope?.node?.familyBindings;
    if (familyBindings && typeof familyBindings.entries === 'function') {
      for (const [family, members] of familyBindings.entries()) {
        if (!members || typeof members.has !== 'function') continue;
        for (const preferredKey of ['local', 'codex', 'remote']) {
          if (!members.has(preferredKey)) continue;
          const candidate = resolveCandidate(() => scope.get(family, preferredKey));
          if (candidate) {
            threadHydrationManagerCache.set(scope, candidate);
            return candidate;
          }
        }
      }
      if (requireCompleteTurnApis || (cachedBindings && typeof cachedBindings.entries === 'function')) {
        for (const [family, members] of familyBindings.entries()) {
          for (const key of members?.keys?.() || []) {
            if (key === 'local' || key === 'codex' || key === 'remote') continue;
            const candidate = resolveCandidate(() => scope.get(family, key));
            if (candidate) {
              threadHydrationManagerCache.set(scope, candidate);
              return candidate;
            }
          }
        }
      }
    }
    return null;
  }

  async function preloadStartupThreads() {
    if (document.readyState !== 'complete') return;
    const list = document.querySelector('[' + SYNTHETIC_LIST_ATTR + '="threads"]');
    if (!list) return;
    const activeThreadId = getActiveThreadId();
    const workingThreadIds = getWorkingThreadIds();
    const threadIds = getSidebarRows(list)
      .filter((row) => !row.hidden)
      .map((row) => normalizeThreadId(row.getAttribute('data-codex-plus-thread-id')))
      .filter((threadId) => (
        threadId
        && threadId !== activeThreadId
        && !workingThreadIds.has(threadId)
        && !startupThreadPreloadCompletedIds.has(threadId)
        && !startupThreadPreloadFailedIds.has(threadId)
        && !startupThreadPreloadActiveIds.has(threadId)
        && !startupThreadPreloadPromises.has(threadId)
      ));
    if (!threadIds.length) return;
    startupThreadPreloadStarted = true;
    threadIds.forEach((threadId) => startupThreadPreloadActiveIds.add(threadId));
    updateStartupThreadPreloadState({
      phase: 'resolving-managers',
      batchSize: threadIds.length,
      completedCount: 0,
      failedCount: 0,
      lastError: '',
      threadPhases: Object.fromEntries(threadIds.map((threadId) => [threadId, 'queued'])),
      threadTurnCounts: {},
      threadItemCounts: {}
    });
    syncStartupThreadPreloadIndicators();
    window.__CODEX_PLUS_CONTEXT_BADGE?.setStatus('- Preloading ' + threadIds.length + ' threads');

    const scope = getAppScopeFromSidebar();
    const hydrationManager = getThreadHydrationManager(scope, true);
    if (
      !hydrationManager
      || typeof hydrationManager.hydrateBackgroundThreads !== 'function'
    ) {
      threadIds.forEach((threadId) => {
        startupThreadPreloadActiveIds.delete(threadId);
        updateStartupThreadPhase(threadId, 'unavailable');
      });
      syncStartupThreadPreloadIndicators();
      window.__CODEX_PLUS_CONTEXT_BADGE?.clearStatus();
      updateStartupThreadPreloadState({
        phase: 'unavailable',
        failedCount: threadIds.length,
        lastError: 'Thread preload managers are unavailable'
      });
      return;
    }

    updateStartupThreadPreloadState({ phase: 'preloading' });
    // Codex serializes thread/read work internally. Launching the whole batch
    // with Promise.all can stall every request until its deadline, while the
    // same reads complete quickly in sequence.
    for (const threadId of threadIds) {
      const existingPreload = startupThreadPreloadPromises.get(threadId);
      if (existingPreload) {
        await existingPreload;
        continue;
      }
      const preload = Promise.resolve().then(() => {
        updateStartupThreadPhase(threadId, 'hydrating-background');
        return withThreadPreloadTimeout(
          hydrationManager.hydrateBackgroundThreads([threadId], { includeTurns: true }),
          'background hydration'
        );
      }).then(async () => {
        const currentConversation = hydrationManager.getConversation(threadId);
        return ensureThreadResumedForHistory(
          hydrationManager,
          threadId,
          currentConversation
        );
      }).then(async () => {
        const currentConversation = hydrationManager.getConversation(threadId);
        if (
          !hasUsableConversationHistory(currentConversation)
          && typeof hydrationManager.loadBackgroundThreadHistoryPage === 'function'
        ) {
          updateStartupThreadPhase(threadId, 'loading-background-history');
          const loadBackgroundHistory = () => withThreadPreloadTimeout(
            hydrationManager.loadBackgroundThreadHistoryPage(threadId),
            'background history'
          );
          try {
            return await loadBackgroundHistory();
          } catch (firstError) {
            // Some Codex builds do not expose the resume requirement in
            // needsResume/resumeState until the first history request fails.
            // Retry the canonical path once after explicitly resuming so a
            // transient "must be resumed" response does not turn a usable
            // synthetic thread into a failed preload.
            await ensureThreadResumedForHistory(
              hydrationManager,
              threadId,
              hydrationManager.getConversation(threadId),
              true
            );
            try {
              return await loadBackgroundHistory();
            } catch {
              throw firstError;
            }
          }
        }
        return null;
      }).then(async () => {
        let hydratedConversation = hydrationManager.getConversation(threadId);
        let historyMetrics = getConversationHistoryMetrics(hydratedConversation);

        // The background page intentionally starts with a bounded canonical
        // slice. Finish the load before marking the row complete so a later
        // click cannot inherit a blank or partial placeholder.
        if (
          historyMetrics.turnCount > 0
          && typeof hydrationManager.getCompleteConversationTurns === 'function'
        ) {
          updateStartupThreadPhase(threadId, 'loading-complete-history');
          const getCompleteHistory = () => withThreadPreloadTimeout(
            hydrationManager.getCompleteConversationTurns(threadId),
            'complete background history'
          );
          try {
            await getCompleteHistory();
          } catch (firstError) {
            await ensureThreadResumedForHistory(
              hydrationManager,
              threadId,
              hydrationManager.getConversation(threadId),
              true
            );
            try {
              await getCompleteHistory();
            } catch {
              throw firstError;
            }
          }
          hydratedConversation = hydrationManager.getConversation(threadId);
          historyMetrics = getConversationHistoryMetrics(hydratedConversation);
        }

        if (historyMetrics.turnCount === 0 || historyMetrics.itemCount === 0) {
          throw new Error('Background hydration left only empty thread placeholders');
        }
        startupThreadPreloadState.threadTurnCounts[threadId] = historyMetrics.turnCount;
        startupThreadPreloadState.threadItemCounts[threadId] = historyMetrics.itemCount;
        startupThreadPreloadCompletedIds.add(threadId);
        updateStartupThreadPhase(threadId, 'complete');
        return hydratedConversation;
      }).catch((error) => {
        startupThreadPreloadPromises.delete(threadId);
        startupThreadPreloadFailedIds.add(threadId);
        updateStartupThreadPhase(threadId, 'failed');
        startupThreadPreloadState.lastError = String(error?.message || error || 'Thread preload failed');
        return null;
      }).finally(() => {
        startupThreadPreloadActiveIds.delete(threadId);
        syncStartupThreadPreloadIndicators();
        const remainingToLoad = startupThreadPreloadActiveIds.size;
        if (remainingToLoad > 0) {
          window.__CODEX_PLUS_CONTEXT_BADGE?.setStatus('- Preloading ' + remainingToLoad + ' threads');
        }
      });
      startupThreadPreloadPromises.set(threadId, preload);
      await preload;
    }
    const completedCount = threadIds.filter((threadId) => startupThreadPreloadCompletedIds.has(threadId)).length;
    const failedCount = threadIds.length - completedCount;
    updateStartupThreadPreloadState({
      phase: failedCount === 0 ? 'complete' : 'complete-with-errors',
      completedCount,
      failedCount
    });
    window.__CODEX_PLUS_CONTEXT_BADGE?.setStatus(
      completedCount === threadIds.length
        ? '- Threads preloaded'
        : '- Preloaded ' + completedCount + ' of ' + threadIds.length + ' threads'
    );
    window.setTimeout(() => window.__CODEX_PLUS_CONTEXT_BADGE?.clearStatus(), 2500);
  }

  let syntheticNavigationReveal = null;
  const nativeSidebarScrollIntoView = Element.prototype.scrollIntoView;
  Element.prototype.scrollIntoView = function (...args) {
    const reveal = syntheticNavigationReveal;
    // Codex's active-row effect also runs after direct router navigation and
    // again when ResizeObserver sees history/layout changes. Suppress only
    // its native duplicate of the task opened from Recents, before scrolling.
    const nativeRow = this.closest('[data-app-action-sidebar-thread-id]');
    if (
      reveal && Date.now() < reveal.expiresAt
      && this.closest(SIDEBAR_ROOT_SELECTOR)
      && !this.closest('[' + SYNTHETIC_ROW_ATTR + ']')
      && normalizeThreadId(nativeRow?.getAttribute('data-app-action-sidebar-thread-id')) === reveal.threadId
    ) return;
    return nativeSidebarScrollIntoView.apply(this, args);
  };
  for (const type of ['pointerdown', 'wheel', 'touchstart', 'keydown']) {
    document.addEventListener(type, (event) => {
      if (event.target instanceof Element && event.target.closest(SIDEBAR_ROOT_SELECTOR)) {
        syntheticNavigationReveal = null;
      }
    }, { capture: true, passive: true });
  }

  let releaseRecentTasksGuard = null;
  function preserveCollapsedTasksForNavigation() {
    releaseRecentTasksGuard?.();
    const toggle = findSidebarSectionToggle('tasks');
    if (getSidebarSectionToggleExpanded(toggle) !== false) return;

    let observer = null;
    let timer = 0;
    let lastClickedToggle = null;
    const release = () => {
      observer?.disconnect();
      window.clearTimeout(timer);
      document.removeEventListener('pointerdown', onIntent, true);
      document.removeEventListener('keydown', onIntent, true);
      if (releaseRecentTasksGuard === release) releaseRecentTasksGuard = null;
    };
    const onIntent = (event) => {
      if (event.type === 'keydown' && event.key !== 'Enter' && event.key !== ' ') return;
      const targetToggle = event.target?.closest?.('[data-app-action-sidebar-section-toggle]');
      if (targetToggle && getSidebarSectionKeyForToggle(targetToggle) === 'tasks') release();
    };
    const keepCollapsed = () => {
      const currentToggle = findSidebarSectionToggle('tasks');
      if (getSidebarSectionToggleExpanded(currentToggle) !== true) {
        lastClickedToggle = null;
        return;
      }
      if (lastClickedToggle === currentToggle) return;
      lastClickedToggle = currentToggle;
      currentToggle.click();
    };
    observer = new MutationObserver(keepCollapsed);
    observer.observe(document.querySelector(SIDEBAR_ROOT_SELECTOR) || document.body, {
      subtree: true, childList: true, attributes: true,
      attributeFilter: ['aria-expanded', 'data-app-action-sidebar-section-collapsed']
    });
    document.addEventListener('pointerdown', onIntent, true);
    document.addEventListener('keydown', onIntent, true);
    timer = window.setTimeout(release, THREAD_NAVIGATION_TIMEOUT_MS);
    releaseRecentTasksGuard = release;
  }

  async function navigateThreadThroughCodex(threadRow) {
    const threadId = normalizeThreadId(threadRow?.getAttribute('data-codex-plus-thread-id'));
    if (!threadId) return false;

    try {
      // Start the loading monitor before installing the pending id. Otherwise
      // getActiveThreadId() would see the destination as already active and
      // skip the transition overlay altogether.
      startThreadNavigationLoading(threadId);

      // Mark the transition before touching the native row. During an existing
      // thread remount Codex swaps the composer and binding graph; keeping Plus
      // on its last stable catalog prevents a stale snapshot read while the
      // native route is loading the destination.
      syntheticNavigationReveal = {
        threadId,
        expiresAt: Date.now() + SYNTHETIC_NAVIGATION_REVEAL_MAX_MS
      };
      sidebarCatalogGuardUntil = Date.now() + SYNTHETIC_NAVIGATION_REVEAL_MAX_MS;

      // Synthetic rows are clones and have no React ownership of their own.
      // Reuse the matching native row whenever it is mounted (including a
      // hidden row in a collapsed native section) so Codex's own click handler
      // performs the route change and history load. Calling router.push and
      // hydrating the manager here races the existing-thread remount and can
      // evaluate a stale `pinnedTargets` binding.
      let sourceRow = findRowByThreadId(threadId);
      if (!sourceRow) {
        sourceRow = findSourceRow(
          threadRow.getAttribute(SOURCE_LIST_ATTR) || '',
          threadRow.getAttribute(SOURCE_TEXT_ATTR) || ''
        );
      }
      if (sourceRow && dispatchRowClick(sourceRow)) {
        window.setTimeout(syncSyntheticThreadActiveState, 0);
        window.setTimeout(syncSyntheticThreadActiveState, 50);
        window.setTimeout(syncSyntheticThreadActiveState, 250);
        return true;
      }

      // The app-server list includes older chats that Codex has not mounted
      // in Tasks yet. Its thread id and host are authoritative, so use the
      // same in-memory route as a native row without touching the thread
      // store or forcing Tasks to expand and page through its history.
      const listedThread = threadListSnapshot.get(threadId);
      if (listedThread?.hostId === 'local') {
        const navigator = getReactRouterNavigatorFromSidebar();
        if (navigator) {
          navigator.push('/local/' + threadId);
          window.setTimeout(syncSyntheticThreadActiveState, 0);
          window.setTimeout(syncSyntheticThreadActiveState, 50);
          window.setTimeout(syncSyntheticThreadActiveState, 250);
          return true;
        }
      }

      // A collapsed native project can unmount its rows. Give the existing
      // source-row lookup a short, bounded chance to observe the row after
      // Codex's own section reconciliation, without opening a second router
      // or store path from the synthetic handler.
      const sourceListLabel = threadRow.getAttribute(SOURCE_LIST_ATTR) || '';
      if (sourceListLabel.startsWith('Scheduled tasks in ')) {
        expandSourceProject(sourceListLabel);
      }
      sourceRow = await waitForSourceRow(
        sourceListLabel,
        threadRow.getAttribute(SOURCE_TEXT_ATTR) || '',
        threadId
      );
      if (sourceRow && dispatchRowClick(sourceRow)) {
        window.setTimeout(syncSyntheticThreadActiveState, 0);
        window.setTimeout(syncSyntheticThreadActiveState, 50);
        window.setTimeout(syncSyntheticThreadActiveState, 250);
        return true;
      }

      syntheticNavigationReveal = null;
      return false;
    } catch {
      if (syntheticNavigationReveal?.threadId === threadId) syntheticNavigationReveal = null;
      return false;
    }
  }

  function getProjectGroupFromRow(row) {
    let fiber = getReactFiberForElement(row);
    let depth = 0;
    while (fiber && depth < 8) {
      const props = fiber.memoizedProps;
      if (props?.group && typeof props.group === 'object') {
        return props.group;
      }
      fiber = fiber.return;
      depth += 1;
    }
    return null;
  }

  function toTimestampMs(value) {
    if (!value) return 0;
    let timestamp = Number(value);
    if (!Number.isFinite(timestamp) && typeof value === 'string') {
      timestamp = Date.parse(value);
    }
    if (!Number.isFinite(timestamp) || timestamp <= 0) return 0;
    return timestamp < 1e12 ? Math.round(timestamp * 1000) : Math.round(timestamp);
  }

  function getProjectGroupTimestampMs(group) {
    const environment = group?.cloudEnvironment;
    return Math.max(
      // Local project groups expose these fields directly, while cloud
      // projects keep their modification metadata on cloudEnvironment.
      toTimestampMs(group?.projectUpdatedAt),
      toTimestampMs(group?.project_updated_at),
      toTimestampMs(group?.updatedAt),
      toTimestampMs(group?.updated_at),
      toTimestampMs(group?.modifiedAt),
      toTimestampMs(group?.modified_at),
      toTimestampMs(environment?.updated_at),
      toTimestampMs(environment?.modified_at),
      toTimestampMs(group?.projectCreatedAt),
      toTimestampMs(group?.project_created_at),
      toTimestampMs(group?.createdAt),
      toTimestampMs(group?.created_at),
      toTimestampMs(environment?.created_at)
    );
  }

  function getRemoteProjectTimestampMsForRow(row) {
    const group = getProjectGroupFromRow(row);
    return getProjectGroupTimestampMs(group);
  }

  function getDisplayedModifiedTimestampMs(row) {
    const label = normalizeText(textOf(getThreadTitleElement(row)) || textOf(row));
    const match = label.match(/\[(\d+)(m|h|d)\]$/i);
    if (!match) return 0;

    const amount = Number(match[1] || 0);
    const unitMs = match[2].toLowerCase() === 'm'
      ? 60000
      : (match[2].toLowerCase() === 'h' ? 3600000 : 86400000);
    return Math.max(0, Date.now() - amount * unitMs);
  }

  function getLiveThreadTimestampMs(record, catalog) {
    if (!record) return 0;

    const threadKey = normalizeLiveThreadKey(record.key);
    const normalizedId = normalizeThreadId(record.id || record.key);
    const recency = catalog?.state?.threadRecencyAtByKey;
    let recencyValue = 0;
    if (recency && typeof recency.get === 'function') {
      recencyValue = recency.get(threadKey)
        || recency.get(record.key)
        || (normalizedId ? recency.get('local:' + normalizedId) : 0)
        || (normalizedId ? recency.get('remote:' + normalizedId) : 0)
        || (normalizedId ? recency.get(normalizedId) : 0)
        || 0;
    }

    const liveRecencyMs = Math.max(
      toTimestampMs(record.recencyAt),
      toTimestampMs(recencyValue)
    );
    return Math.max(
      liveRecencyMs,
      toTimestampMs(record.updatedAt),
      getConversationTurnActivityTimestampMs(record),
      parseThreadTimestampMs(record.id)
    );
  }

  function getThreadTitleElement(row) {
    if (!row) return null;
    return getReconciliationRowValue('threadTitleElement', row, () => {
      if (row.hasAttribute('data-app-action-sidebar-project-row')) {
        const labelledBy = normalizeText(row.getAttribute('aria-labelledby'));
        for (const labelId of labelledBy.split(/\s+/).filter(Boolean)) {
          const labelledElement = row.ownerDocument.getElementById(labelId);
          if (labelledElement && row.contains(labelledElement)) return labelledElement;
        }
      }

      const titleElement = row.querySelector('[data-thread-title="true"], .text-fade-truncate');
      if (titleElement) return titleElement;

      // `data-app-action-sidebar-thread-title` lives on Codex's native row wrapper,
      // not on the element that lays out the title. Selecting it appends the
      // timestamp below the row instead of beside the title.
      return Array.from(row.querySelectorAll('[data-app-action-sidebar-thread-title]'))
        .find((candidate) => !candidate.hasAttribute('data-app-action-sidebar-thread-row')) || null;
    });
  }

  function stripThreadTimestampSuffix(label) {
    return normalizeText(label)
      .replace(/\s*>\s*New window/gi, '')
      .replace(/\s+\[[^\]]+\]$/, '')
      .replace(/\s*>\s*New window/gi, '')
      .trim();
  }

  function formatThreadModifiedTime(updatedMs) {
    const timestampMs = Number(updatedMs || 0);
    if (timestampMs <= 0) return '';

    const elapsedMs = Math.max(0, Date.now() - timestampMs);
    const elapsedMinutes = Math.floor(elapsedMs / 60000);
    if (elapsedMinutes < 1) return '0m';
    if (elapsedMinutes < 60) return elapsedMinutes + 'm';

    const elapsedHours = Math.floor(elapsedMinutes / 60);
    if (elapsedHours < 24) return elapsedHours + 'h';

    return Math.floor(elapsedHours / 24) + 'd';
  }

  function getThreadBaseLabel(row) {
    if (!row) return '';

    // Project rows can inherit a stale thread title from Codex's accessible
    // label (for example, "Project > New window"). The project label attribute
    // is the source of truth for these rows, so never use the rendered thread
    // text as their base label.
    if (row.hasAttribute('data-app-action-sidebar-project-row')) {
      const projectLabel = getProjectLabelForRow(row);
      if (projectLabel) {
        if (row.getAttribute(THREAD_BASE_LABEL_ATTR) !== projectLabel) {
          row.setAttribute(THREAD_BASE_LABEL_ATTR, projectLabel);
        }
        return projectLabel;
      }
    }

    // React updates the native title after the first placeholder render.
    if (!isSyntheticRecentRow(row)) {
      const control = row.hasAttribute('data-app-action-sidebar-thread-id')
        ? row : row.querySelector('[data-app-action-sidebar-thread-id]');
      const title = normalizeText(control?.getAttribute('data-app-action-sidebar-thread-title'));
      if (title && !isPlaceholderThreadTitle(title)) return title;
      const name = normalizeText(threadListSnapshot.get(normalizeThreadId(getThreadIdForRow(row)))?.name);
      if (name) return name;
    }
    const explicit = normalizeText(row.getAttribute(THREAD_BASE_LABEL_ATTR));
    if (explicit) return explicit;

    const current = normalizeText(textOf(getThreadTitleElement(row)) || textOf(row));
    const baseLabel = stripThreadTimestampSuffix(current);
    if (baseLabel) {
      row.setAttribute(THREAD_BASE_LABEL_ATTR, baseLabel);
    }
    return baseLabel;
  }

  function appendThreadTimestampToLabel(label, updatedMs) {
    const baseLabel = stripThreadTimestampSuffix(label);
    const timestampLabel = formatThreadModifiedTime(updatedMs);
    return timestampLabel ? (baseLabel + ' [' + timestampLabel + ']') : baseLabel;
  }

  function isInteractiveRowButtonHost(element) {
    return Boolean(
      element
      && (
        element.hasAttribute('data-interactive-row-button')
        || (element.tagName === 'BUTTON' && element.classList.contains('before:inset-0'))
      )
    );
  }

  function styleThreadTitleElement(element) {
    if (!element) return;
    element.classList.remove('text-token-description-foreground');
    element.classList.add('text-token-foreground', 'min-w-0', 'flex-1', 'overflow-hidden', 'text-ellipsis', 'whitespace-nowrap');
    element.style.minWidth = '0';
    element.style.maxWidth = '100%';
    element.style.overflow = 'hidden';
    element.style.textOverflow = 'ellipsis';
    element.style.whiteSpace = 'nowrap';

    // The timestamp is a sibling of the title. Constrain the title's flex
    // item explicitly so long LTR/RTL labels cannot paint over that sibling.
    const titleHost = element.parentElement;
    if (titleHost) {
      titleHost.classList.add('min-w-0', 'flex-1');
      titleHost.style.minWidth = '0';
      if (isInteractiveRowButtonHost(titleHost)) {
        // Codex 26.1209+ renders native thread rows with pointer-events-none on
        // the outer row and a full-row ::before hit target on
        // button[data-interactive-row-button]. Setting position: relative or
        // overflow: hidden on this button traps ::before inside the inner
        // button box, breaking row hover highlighting and clicks outside the
        // text span.
        titleHost.style.overflow = '';
        titleHost.style.position = '';
        titleHost.style.alignItems = 'center';
        titleHost.style.direction = 'ltr';
      } else {
        titleHost.style.overflow = 'hidden';
        // Keep the modified-time label on the visual right edge regardless of
        // the row's inherited bidi direction. Flex insertion order is not
        // stable here: an active native row can otherwise place the timestamp
        // on the left while an inactive row places it on the right.
        titleHost.style.position = 'relative';
      }
    }
  }

  function isThreadSidebarRow(row) {
    return Boolean(
      getThreadIdForRow(row)
      || row?.getAttribute(SYNTHETIC_ROW_ATTR) === 'threads'
    );
  }

  function isSyntheticRecentRow(row) {
    return row?.getAttribute(SYNTHETIC_ROW_ATTR) === 'threads';
  }

  function syncThreadToggleButton(button, collapsed, headingLabel = 'Threads') {
    if (!button) return;
    const normalizedHeadingLabel = normalizeText(headingLabel) || 'Threads';
    const nextLabel = collapsed ? 'Show ' + normalizedHeadingLabel + ' list' : 'Hide ' + normalizedHeadingLabel + ' list';
    const nextExpanded = collapsed ? 'false' : 'true';
    if (button.getAttribute(ACTION_ATTR) !== 'collapse-list') {
      button.setAttribute(ACTION_ATTR, 'collapse-list');
    }
    if (button.getAttribute('aria-label') !== nextLabel) {
      button.setAttribute('aria-label', nextLabel);
    }
    if (button.title !== nextLabel) button.title = nextLabel;
    if (button.getAttribute('aria-expanded') !== nextExpanded) {
      button.setAttribute('aria-expanded', nextExpanded);
    }
    if (button.hasAttribute('data-app-action-sidebar-section-toggle')) {
      button.removeAttribute('data-app-action-sidebar-section-toggle');
    }
    if (button.hasAttribute('aria-describedby')) {
      button.removeAttribute('aria-describedby');
    }
    if (button.hasAttribute('aria-disabled')) {
      button.removeAttribute('aria-disabled');
    }
    if (button.hasAttribute('aria-roledescription')) {
      button.removeAttribute('aria-roledescription');
    }
    if (button.hasAttribute('data-state')) {
      button.removeAttribute('data-state');
    }
    const icon = button.querySelector('svg');
    let labelSpan = button.querySelector('span');
    if (!labelSpan) {
      labelSpan = document.createElement('span');
      for (const child of Array.from(button.childNodes)) {
        if (child.nodeType === Node.TEXT_NODE) child.remove();
      }
      if (icon) button.insertBefore(labelSpan, icon);
      else button.appendChild(labelSpan);
    }
    if (normalizeText(labelSpan.textContent) !== normalizedHeadingLabel) {
      labelSpan.textContent = normalizedHeadingLabel;
    }
    if (icon) {
      if (icon.classList.contains('-rotate-90') !== collapsed) {
        icon.classList.toggle('-rotate-90', collapsed);
      }
      if (!icon.classList.contains('opacity-100')) {
        icon.classList.add('opacity-100');
      }
    }
  }

  function syncMarkAllReadButton(button) {
    if (!button) return;
    button.type = 'button';
    button.className = BUTTON_CLASS;
    button.setAttribute(ACTION_ATTR, MARK_ALL_READ_ACTION);
    button.setAttribute('aria-label', 'Mark all Recents threads as read');
    button.title = 'Mark all Recents threads as read';
    if (!button.__codexPlusMarkAllReadWired) {
      bindSingleActivation(button, async (event) => {
        event.preventDefault();
        event.stopPropagation();
        event.stopImmediatePropagation();
        if (button.disabled) return;

        const originalLabel = 'Mark all as read';
        button.disabled = true;
        button.setAttribute('aria-busy', 'true');
        button.textContent = 'Marking read…';
        try {
          await markAllRecentThreadsRead();
        } finally {
          button.disabled = false;
          button.removeAttribute('aria-busy');
          button.textContent = originalLabel;
          requestSidebarRefresh();
        }
      });
      button.__codexPlusMarkAllReadWired = true;
    }
    if (!button.disabled && button.textContent !== 'Mark all as read') {
      button.textContent = 'Mark all as read';
    }
  }

  function getRowTextSignature(row) {
    return stripThreadTimestampSuffix(normalizeText(row?.innerText || ''));
  }

  function getClickableElement(row) {
    if (!row) return null;
    const candidates = Array.from(row.querySelectorAll('button, a, [role="button"]'));
    const preferred = candidates.find((candidate) => {
      const role = normalizeText(candidate.getAttribute('role'));
      const ariaLabel = normalizeText(candidate.getAttribute('aria-label'));
      const className = String(candidate.className || '');
      if (ariaLabel) return false;
      if (className.includes('cursor-grab')) return false;
      return role === 'button' || candidate.tagName === 'BUTTON' || candidate.tagName === 'A';
    });
    return preferred || candidates.find((candidate) => !String(candidate.className || '').includes('cursor-grab')) || row;
  }

  function dispatchRowClick(row) {
    const target = getClickableElement(row);
    if (!target) return false;
    if (typeof target.focus === 'function') {
      try { target.focus(); } catch {}
    }
    if (typeof target.click === 'function') {
      target.click();
      return true;
    }
    for (const eventName of ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click']) {
      target.dispatchEvent(new MouseEvent(eventName, {
        bubbles: true,
        cancelable: true,
        view: window
      }));
    }
    return true;
  }

  function findRowByTextSignature(list, normalizedRowText) {
    return getSidebarRows(list).find((row) => getRowTextSignature(row) === normalizedRowText) || null;
  }

  function findSourceRowInList(list, normalizedRowText) {
    if (!list || !normalizedRowText) return null;

    let row = findRowByTextSignature(list, normalizedRowText);
    let attempts = 0;
    while (!row && attempts < 8) {
      const showMoreButton = Array.from(list.querySelectorAll('button')).find((button) => {
        return normalizeText(button.textContent) === 'Show more' && !button.hidden;
      });
      if (!showMoreButton) break;

      showMoreButton.click();
      attempts += 1;
      row = findRowByTextSignature(list, normalizedRowText);
    }

    return row;
  }

  function findSourceRow(listLabel, rowText) {
    const normalizedListLabel = normalizeText(listLabel);
    const normalizedRowText = normalizeText(rowText);
    if (!normalizedListLabel || !normalizedRowText) return null;

    const candidateLabels = normalizedListLabel === 'Tasks'
      ? ['Tasks', 'Threads', 'Chats']
      : [normalizedListLabel];

    const list = candidateLabels
      .map((label) => getNonSyntheticSidebarSectionListByLabel(document, label))
      .find(Boolean);
    if (!list) return null;

    return findSourceRowInList(list, normalizedRowText);
  }

  function getProjectLabelFromSourceList(listLabel) {
    const normalizedListLabel = normalizeText(listLabel);
    const prefix = 'Scheduled tasks in ';
    return normalizedListLabel.startsWith(prefix)
      ? normalizedListLabel.slice(prefix.length).trim()
      : '';
  }

  function findProjectRowByLabel(projectLabel) {
    const normalizedProjectLabel = normalizeText(projectLabel);
    if (!normalizedProjectLabel) return null;

    return Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]'))
      .find((row) => normalizeText(row.getAttribute('data-app-action-sidebar-project-label')) === normalizedProjectLabel)
      || null;
  }

  function findProjectRowById(projectId) {
    const normalizedProjectId = normalizeProjectId(projectId);
    if (!normalizedProjectId) return null;
    return Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]'))
      .find((row) => normalizeProjectId(getProjectIdForRow(row)) === normalizedProjectId) || null;
  }

  function getProjectsSectionToggle() {
    return Array.from(document.querySelectorAll('[data-app-action-sidebar-section-toggle]'))
      .find((toggle) => normalizeText(toggle.innerText || toggle.textContent) === 'Projects') || null;
  }

  function isProjectRowVisible(projectRow, projectShell) {
    if (!projectRow || !projectShell) return false;

    let current = projectRow;
    while (current) {
      if (current.hidden || current.getAttribute('aria-hidden') === 'true') return false;
      if (current === projectShell) break;
      current = current.parentElement;
    }

    return current === projectShell;
  }

  function syncProjectThreadVisibility() {
    const projectsToggle = getProjectsSectionToggle();
    const projectsSectionCollapsed = Boolean(
      projectsToggle && projectsToggle.getAttribute('aria-expanded') !== 'true'
    );
    const projectsSectionVisuallyCollapsed = projectsSectionCollapsed
      || projectsSectionExpansionSuppressed;
    document.documentElement?.toggleAttribute(
      PROJECTS_SECTION_COLLAPSED_ATTR,
      projectsSectionVisuallyCollapsed
    );

    const projectsSpec = SECTION_SPECS.find((spec) => spec.key === 'projects');
    const projectsList = projectsSpec ? resolveSidebarSectionList(projectsSpec) : null;
    projectsList?.toggleAttribute(PROJECTS_LIST_HIDDEN_ATTR, projectsSectionVisuallyCollapsed);

    for (const projectRow of Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]'))) {
      const projectId = normalizeProjectId(getProjectIdForRow(projectRow));
      const projectShell = projectRow.closest('[role="listitem"]');
      if (!projectShell) continue;
      const projectRowVisible = isProjectRowVisible(projectRow, projectShell);
      // Native collapse owns its child-list transition. Forcing display:none
      // merely because aria-expanded became false races React's measurement
      // and can trap the renderer in a resize/reconciliation loop. Plus only
      // hides the list for its own navigation suppression or a hidden parent.
      projectShell.toggleAttribute(
        PROJECT_THREADS_HIDDEN_ATTR,
        projectsSectionVisuallyCollapsed
          || !projectRowVisible
          || projectClosedSuppressedThreadIds.has(projectId)
          || projectsSectionSuppressedThreadIds.has(projectId)
      );
    }
  }

  function suppressProjectThreads(projectId) {
    const normalizedProjectId = normalizeProjectId(projectId);
    if (!normalizedProjectId) return;
    projectClosedSuppressedThreadIds.add(normalizedProjectId);
    syncProjectThreadVisibility();
  }

  function suppressProjectsSectionForNavigation(projectId) {
    const normalizedProjectId = normalizeProjectId(projectId);
    if (normalizedProjectId) projectsSectionSuppressedThreadIds.add(normalizedProjectId);
    projectsSectionExpansionSuppressed = true;
    syncProjectThreadVisibility();
  }

  function releaseProjectThreadSuppression(event) {
    const target = event?.target instanceof Element ? event.target : null;
    const projectRow = target?.closest('[data-app-action-sidebar-project-row]');
    if (!projectRow) return;
    if (event.type === 'keydown' && event.key !== 'Enter' && event.key !== ' ') return;

    const expanded = projectRow.getAttribute('aria-expanded') === 'true'
      || projectRow.getAttribute('data-app-action-sidebar-project-collapsed') === 'false';
    if (expanded) return;
    const projectId = normalizeProjectId(getProjectIdForRow(projectRow));
    const releasedClosedProject = projectClosedSuppressedThreadIds.delete(projectId);
    const releasedSectionProject = projectsSectionSuppressedThreadIds.delete(projectId);
    if (releasedClosedProject || releasedSectionProject) syncProjectThreadVisibility();
  }

  function releaseProjectsSectionSuppression(event) {
    const target = event?.target instanceof Element ? event.target : null;
    const sectionToggle = target?.closest('[data-app-action-sidebar-section-toggle]');
    if (!sectionToggle || normalizeText(sectionToggle.innerText || sectionToggle.textContent) !== 'Projects') return;
    if (event.type === 'keydown' && event.key !== 'Enter' && event.key !== ' ') return;
    if (sectionToggle.getAttribute('aria-expanded') === 'true') return;

    projectsSectionExpansionSuppressed = false;
    projectsSectionSuppressedThreadIds.clear();
    syncProjectThreadVisibility();
  }

  function stabilizeSuppressedProjectState(projectId, wasClosed) {
    const normalizedProjectId = normalizeProjectId(projectId);
    if (!normalizedProjectId || !wasClosed) return;

    let attempts = 0;
    let collapseClicks = 0;
    let previousExpanded = false;
    let lastClickedProjectRow = null;
    let observer = null;

    const checkAndCollapse = () => {
      if (!projectClosedSuppressedThreadIds.has(normalizedProjectId)) {
        observer?.disconnect();
        return;
      }
      syncProjectThreadVisibility();
      const projectRow = findProjectRowById(normalizedProjectId);
      if (projectRow) {
        const expanded = projectRow.getAttribute('aria-expanded') === 'true'
          || projectRow.getAttribute('data-app-action-sidebar-project-collapsed') === 'false';
        if (
          expanded
          && (!previousExpanded || projectRow !== lastClickedProjectRow)
          && collapseClicks < 4
          && typeof projectRow.click === 'function'
        ) {
          collapseClicks += 1;
          lastClickedProjectRow = projectRow;
          projectRow.click();
        }
        previousExpanded = expanded;
      }
    };

    const stabilize = () => {
      if (!projectClosedSuppressedThreadIds.has(normalizedProjectId)) return;
      checkAndCollapse();
      attempts += 1;
      if (attempts < 800) {
        window.setTimeout(stabilize, 50);
      } else {
        observer?.disconnect();
      }
    };

    try {
      observer = new MutationObserver(() => {
        checkAndCollapse();
      });
      const sidebarRoot = document.querySelector(SIDEBAR_ROOT_SELECTOR) || document.body;
      if (sidebarRoot) {
        observer.observe(sidebarRoot, {
          attributes: true,
          attributeFilter: ['aria-expanded', 'data-app-action-sidebar-project-collapsed', 'data-app-action-sidebar-project-id'],
          subtree: true
        });
      }
    } catch {}

    checkAndCollapse();
    window.setTimeout(stabilize, 0);
  }

  function stabilizeSuppressedProjectsSection(wasClosed) {
    if (!wasClosed) return;

    let attempts = 0;
    let collapseClicks = 0;
    let previousExpanded = false;
    let lastClickedToggle = null;
    let observer = null;

    const checkAndCollapse = () => {
      if (!projectsSectionExpansionSuppressed) {
        if (observer) {
          observer.disconnect();
          observer = null;
        }
        return;
      }
      syncProjectThreadVisibility();
      const projectsToggle = getProjectsSectionToggle();
      if (projectsToggle) {
        const expanded = projectsToggle.getAttribute('aria-expanded') === 'true';
        if (
          expanded
          && (!previousExpanded || projectsToggle !== lastClickedToggle)
          && collapseClicks < 4
          && typeof projectsToggle.click === 'function'
        ) {
          collapseClicks += 1;
          lastClickedToggle = projectsToggle;
          projectsToggle.click();
        }
        previousExpanded = expanded;
      }
    };

    const stabilize = () => {
      if (!projectsSectionExpansionSuppressed) {
        if (observer) {
          observer.disconnect();
          observer = null;
        }
        return;
      }
      checkAndCollapse();
      attempts += 1;
      if (attempts < 800) {
        window.setTimeout(stabilize, 50);
      } else if (observer) {
        observer.disconnect();
        observer = null;
      }
    };

    try {
      observer = new MutationObserver(() => {
        checkAndCollapse();
      });
      const sidebarRoot = document.querySelector(SIDEBAR_ROOT_SELECTOR) || document.body;
      if (sidebarRoot) {
        observer.observe(sidebarRoot, {
          attributes: true,
          attributeFilter: ['aria-expanded', 'data-app-action-sidebar-section-collapsed'],
          subtree: true
        });
      }
    } catch {}

    checkAndCollapse();
    window.setTimeout(stabilize, 0);
  }

  function installProjectThreadVisibilityGuard() {
    const styleId = 'codex-plus-project-thread-visibility';
    if (!document.getElementById(styleId)) {
      const style = document.createElement('style');
      style.id = styleId;
      style.textContent = [
        // Paging can retain native rows after React collapses a section.
        // Its persisted collapsed state must still hide those mounted lists.
        '[data-app-action-sidebar-section][data-app-action-sidebar-section-collapsed="true"] [role="list"],',
        '[' + PROJECT_THREADS_HIDDEN_ATTR + '] [data-app-action-sidebar-project-list-id],',
        '[' + PROJECT_THREADS_HIDDEN_ATTR + '] > div:has([data-app-action-sidebar-project-list-id]),',
        '[' + PROJECT_THREADS_HIDDEN_ATTR + '] > div:not(:has([data-app-action-sidebar-project-row])),',
        '[' + PROJECT_THREADS_HIDDEN_ATTR + '] > div.contents:not(:has([data-app-action-sidebar-project-row])),',
        '[' + PROJECT_THREADS_HIDDEN_ATTR + '] [role="list"],',
        '[' + PROJECT_THREADS_HIDDEN_ATTR + '] [data-app-action-sidebar-thread-id],',
        'html[' + PROJECTS_SECTION_COLLAPSED_ATTR + '] [data-app-action-sidebar-project-list-id],',
        'html[' + PROJECTS_SECTION_COLLAPSED_ATTR + '] section[data-app-action-sidebar-section-heading="Projects"] > div > div:not(.group\\/nav-section-title):not(:first-child),',
        'html[' + PROJECTS_SECTION_COLLAPSED_ATTR + '] section[data-app-action-sidebar-section-heading="Projects"] [data-sidebar-project-container-id],',
        'html[' + PROJECTS_SECTION_COLLAPSED_ATTR + '] section[data-app-action-sidebar-section-heading="Projects"] [data-app-action-sidebar-project-row],',
        'html[' + PROJECTS_SECTION_COLLAPSED_ATTR + '] section[data-app-action-sidebar-section-heading="Projects"] [role="list"],',
        '[' + PROJECTS_LIST_HIDDEN_ATTR + '] {',
        '  display: none !important;',
        '  visibility: hidden !important;',
        '  height: 0 !important;',
        '  max-height: 0 !important;',
        '  overflow: hidden !important;',
        '  opacity: 0 !important;',
        '  pointer-events: none !important;',
        '}',
        'html[' + PROJECTS_SECTION_COLLAPSED_ATTR + '] section[data-app-action-sidebar-section-heading="Projects"] .icon-disclosure,',
        'html[' + PROJECTS_SECTION_COLLAPSED_ATTR + '] section[data-app-action-sidebar-section-heading="Projects"] * {',
        '  transition: none !important;',
        '  animation: none !important;',
        '}',
        '[' + PROJECT_THREADS_HIDDEN_ATTR + '],',
        '[' + PROJECT_THREADS_HIDDEN_ATTR + '] * {',
        '  transition: none !important;',
        '  animation: none !important;',
        '}'
      ].join('\n');
      (document.head || document.documentElement).appendChild(style);
    }
    document.addEventListener('pointerdown', releaseProjectThreadSuppression, true);
    document.addEventListener('keydown', releaseProjectThreadSuppression, true);
    document.addEventListener('pointerdown', releaseProjectsSectionSuppression, true);
    document.addEventListener('keydown', releaseProjectsSectionSuppression, true);
  }

  function expandSourceProject(sourceListLabel) {
    const projectLabel = getProjectLabelFromSourceList(sourceListLabel);
    const projectRow = findProjectRowByLabel(projectLabel);
    if (!projectRow) return false;

    const expanded = projectRow.getAttribute('aria-expanded') === 'true'
      || projectRow.getAttribute('data-app-action-sidebar-project-collapsed') === 'false';
    if (!expanded) {
      if (typeof projectRow.click === 'function') {
        projectRow.click();
      } else {
        dispatchRowClick(projectRow);
      }
    }
    return true;
  }

  function waitForSourceRow(listLabel, rowText, threadId) {
    return new Promise((resolve) => {
      let attempts = 0;
      const poll = () => {
        const sourceRow = findSourceRow(listLabel, rowText) || findRowByThreadId(threadId);
        if (sourceRow || attempts >= 20) {
          resolve(sourceRow || null);
          return;
        }
        attempts += 1;
        window.setTimeout(poll, 50);
      };
      poll();
    });
  }

  function findRowByThreadId(threadId) {
    const normalizedThreadId = normalizeThreadId(threadId);
    if (!normalizedThreadId) return null;

    // Modern Codex renders the thread id on the native row but does not
    // always put its parent list behind an aria-labelled [role="list"]. The
    // section-list walk below consequently misses a mounted source row even
    // though the DOM already contains it. Resolve the native marker directly
    // first, while still excluding our synthetic clone.
    const directNativeRow = Array.from(document.querySelectorAll('[data-app-action-sidebar-thread-id]'))
      .filter((candidate) => !candidate.closest('[' + SYNTHETIC_ROW_ATTR + ']'))
      .map((candidate) => candidate.closest('[role="listitem"]') || candidate)
      .find((row) => normalizeThreadId(getThreadIdForRow(row)) === normalizedThreadId);
    if (directNativeRow) return directNativeRow;

    return getSidebarSectionLists(document, (label, list) => !list.hasAttribute(SYNTHETIC_LIST_ATTR))
      .flatMap((list) => getSidebarRows(list))
      .find((row) => normalizeThreadId(getThreadIdForRow(row)) === normalizedThreadId) || null;
  }

  function wireSyntheticThreadRow(row, sourceListLabel, sourceRowText, sourceProjectId) {
    if (!row) return;
    // Codex 26.721 can replace a synthetic row node during pointer-move
    // reconciliation while preserving its attributes. Use a node-local
    // marker for the listener guard so replacement nodes are rewired.
    if (row.__codexPlusThreadWired) {
      return;
    }
    row.setAttribute(SOURCE_LIST_ATTR, sourceListLabel);
    row.setAttribute(SOURCE_TEXT_ATTR, sourceRowText);
    if (sourceProjectId) row.setAttribute(SOURCE_PROJECT_ID_ATTR, sourceProjectId);

    const invokeSourceRow = (event) => {
      const stopSyntheticEvent = () => {
        event.preventDefault();
        event.stopPropagation();
        event.stopImmediatePropagation();
      };
      const childrenToggle = event.target?.closest?.('[' + THREAD_CHILDREN_TOGGLE_ATTR + ']');
      if (childrenToggle && row.contains(childrenToggle)) {
        stopSyntheticEvent();
        const pointerActivationKey = '__codexPlusThreadChildrenToggleAt';
        const lastPointerActivationAt = Number(childrenToggle[pointerActivationKey] || 0);
        if (event.type === 'click' && lastPointerActivationAt > 0 && performance.now() - lastPointerActivationAt < 500) {
          childrenToggle[pointerActivationKey] = 0;
          return;
        }
        if (event.type === 'pointerup') {
          childrenToggle[pointerActivationKey] = performance.now();
        }
        toggleRecentThreadChildren(row);
        return;
      }
      stopSyntheticEvent();
      // A real pointer activation emits both pointerup and click. The first
      // event starts direct navigation and marks the row pending; the second
      // event must still be swallowed or React will activate the cloned
      // source row as well.
      if (row.getAttribute(NAVIGATION_PENDING_ATTR) === 'true') {
        return;
      }
      row.setAttribute(NAVIGATION_PENDING_ATTR, 'true');
      navigateThreadThroughCodex(row)
        .then((handled) => {
          if (handled) return;
          // Never proxy a synthetic Recents click to the matching project row:
          // doing so changes the source project UI and defeats the point of the
          // synthetic view.  A direct navigation failure is safer as a no-op
          // than opening a different visible control.
          window.__CODEX_PLUS_CONTEXT_BADGE?.setStatus('- Thread navigation unavailable');
          window.setTimeout(() => window.__CODEX_PLUS_CONTEXT_BADGE?.clearStatus(), 3000);
        })
        .finally(() => row.removeAttribute(NAVIGATION_PENDING_ATTR));
    };

    row.addEventListener('click', invokeSourceRow, true);
    row.addEventListener('pointerup', invokeSourceRow, true);
    row.addEventListener('pointerenter', () => showSyntheticThreadHoverCard(row));
    row.addEventListener('pointerleave', () => hideSyntheticThreadHoverCard(row));
    row.__codexPlusThreadWired = true;
    row.setAttribute('data-codex-plus-thread-wired', 'true');
  }

  function getThreadTitleForRow(row) {
    return textOf(getThreadTitleElement(row)) || textOf(row);
  }

  function showSyntheticThreadHoverCard(row) {
    if (!row || row.getAttribute(SYNTHETIC_ROW_ATTR) !== 'threads') return;
    const titleElement = getThreadTitleElement(row);
    if (!titleElement || titleElement.scrollWidth <= titleElement.clientWidth) {
      hideSyntheticThreadHoverCard(row);
      return;
    }
    let card = document.getElementById('codex-plus-thread-hover-card');
    if (!card) {
      card = document.createElement('div');
      card.id = 'codex-plus-thread-hover-card';
      card.setAttribute('role', 'tooltip');
      card.style.cssText = 'position:fixed;z-index:2147483647;display:none;max-width:360px;padding:10px 12px;border:1px solid var(--border-token-subtle,rgba(128,128,128,.25));border-radius:10px;background:var(--background-token-primary,#fff);box-shadow:0 8px 24px rgba(0,0,0,.18);color:var(--text-token-primary,#222);font-size:13px;line-height:1.35;direction:auto;pointer-events:none;';
      document.body.appendChild(card);
    }
    card.textContent = '';
    const title = document.createElement('div');
    title.style.cssText = 'font-weight:600;overflow-wrap:anywhere;';
    title.textContent = getThreadBaseLabel(row) || getThreadTitleForRow(row);
    card.appendChild(title);
    const project = row.getAttribute(THREAD_PROJECT_TITLE_ATTR);
    const branch = row.getAttribute(THREAD_BRANCH_ATTR);
    if (project || branch) {
      const context = document.createElement('div');
      context.style.cssText = 'margin-top:6px;opacity:.72;overflow-wrap:anywhere;';
      context.textContent = [project, branch].filter(Boolean).join(' · ');
      card.appendChild(context);
    }
    const timestamp = row.getAttribute(THREAD_TIMESTAMP_ATTR);
    if (timestamp) {
      const meta = document.createElement('div');
      meta.style.cssText = 'margin-top:4px;opacity:.65;';
      meta.textContent = 'Modified ' + timestamp;
      card.appendChild(meta);
    }
    const rect = row.getBoundingClientRect();
    card.style.display = 'block';
    card.style.left = Math.min(window.innerWidth - 372, Math.max(8, rect.right - 360)) + 'px';
    card.style.top = Math.min(window.innerHeight - card.offsetHeight - 8, Math.max(8, rect.bottom + 6)) + 'px';
    row.__codexPlusHoverCard = card;
  }

  function hideSyntheticThreadHoverCard(row) {
    const card = row?.__codexPlusHoverCard || document.getElementById('codex-plus-thread-hover-card');
    if (card) card.style.display = 'none';
  }

  function getNativeThreadTitleMap() {
    for (const row of getNativeThreadRows()) {
      const threadId = normalizeThreadId(getThreadIdForRow(row));
      const title = getThreadBaseLabel(row) || stripThreadTimestampSuffix(getThreadTitleForRow(row));
      if (threadId && title) {
        nativeThreadTitleCache.set(threadId, title);
      }
    }
    return nativeThreadTitleCache;
  }

  function getReactThreadSummaryForRow(row) {
    const threadId = normalizeThreadId(getThreadIdForRow(row));
    if (!threadId) return null;

    const parseFiberTimestampMs = (value) => {
      if (!value) return 0;
      let ts = Number(value);
      if (!Number.isFinite(ts) && typeof value === 'string') {
        ts = Date.parse(value);
      }
      if (!Number.isFinite(ts) || ts <= 0) return 0;
      return ts < 1e12 ? Math.round(ts * 1000) : Math.round(ts);
    };

    const readHookTimestampMs = (fiber) => {
      let updatedAtMs = 0;
      let recencyAtMs = 0;
      const inspectCandidate = (candidate) => {
        if (!candidate || typeof candidate !== 'object') return;
        const candidateId = candidate.id || candidate.conversationId || candidate.threadId;
        if (candidateId && normalizeThreadId(candidateId) !== threadId) return;
        updatedAtMs = Math.max(
          updatedAtMs,
          parseFiberTimestampMs(candidate.updatedAtMs),
          parseFiberTimestampMs(candidate.updatedAt)
        );
        recencyAtMs = Math.max(
          recencyAtMs,
          parseFiberTimestampMs(candidate.recencyAtMs),
          parseFiberTimestampMs(candidate.recencyAt)
        );
      };
      let hook = fiber?.memoizedState;
      let hookDepth = 0;
      while (hook && hookDepth < 40) {
        const stateVal = hook.memoizedState;
        if (Array.isArray(stateVal)) {
          const limit = Math.min(stateVal.length, 160);
          for (let i = 0; i < limit; i += 1) {
            inspectCandidate(stateVal[i]);
          }
        } else if (stateVal && typeof stateVal === 'object') {
          inspectCandidate(stateVal);
        }
        hook = hook.next;
        hookDepth += 1;
      }
      return { updatedAtMs, recencyAtMs };
    };

    const visited = new Set();
    let fallback = null;
    let bestTimestampMs = 0;
    let bestRecencyMs = 0;
    let bestUpdatedMs = 0;
    for (const fiber of getReactFiberCandidates(row)) {
      let currentFiber = fiber;
      let fiberDepth = 0;
      while (currentFiber && fiberDepth < 80 && !visited.has(currentFiber)) {
        visited.add(currentFiber);
        const props = currentFiber.memoizedProps;
        const entry = props?.entry || props?.entryFallback || null;
        const summary = props?.threadSummary || props?.conversationSummary || entry?.summary || null;
        const summaryThreadId = normalizeThreadId(
          summary?.conversationId || summary?.id || summary?.threadId
        );
        const entryThreadId = normalizeThreadId(
          entry?.conversationId || entry?.id || entry?.key || props?.sidebarThreadKey || props?.threadKey
        );
        if ((summary && summaryThreadId === threadId)
          || (!summary && normalizeThreadId(props?.conversationId) === threadId)
          || entryThreadId === threadId) {
          const metaDateMs = parseFiberTimestampMs(
            props?.metaContent?.props?.dateString || props?.dateString
          );
          const hookTimestamps = readHookTimestampMs(currentFiber);
          bestRecencyMs = Math.max(
            bestRecencyMs,
            parseFiberTimestampMs(summary?.recencyAt),
            parseFiberTimestampMs(summary?.recencyAtMs),
            parseFiberTimestampMs(entry?.recencyAt),
            parseFiberTimestampMs(entry?.recencyAtMs),
            metaDateMs,
            hookTimestamps.recencyAtMs
          );
          bestUpdatedMs = Math.max(
            bestUpdatedMs,
            parseFiberTimestampMs(summary?.updatedAt),
            parseFiberTimestampMs(summary?.updatedAtMs),
            parseFiberTimestampMs(entry?.updatedAt),
            parseFiberTimestampMs(entry?.updatedAtMs),
            metaDateMs,
            hookTimestamps.updatedAtMs
          );
          bestTimestampMs = Math.max(bestTimestampMs, bestRecencyMs, bestUpdatedMs);
          const baseSummary = summary || fallback?.summary || null;
          const mergedSummary = baseSummary
            ? {
                ...baseSummary,
                recencyAt: Math.max(parseFiberTimestampMs(baseSummary.recencyAt), bestRecencyMs) || baseSummary.recencyAt,
                updatedAt: Math.max(parseFiberTimestampMs(baseSummary.updatedAt), bestUpdatedMs) || baseSummary.updatedAt
              }
            : (bestTimestampMs > 0
              ? {
                  conversationId: threadId,
                  recencyAt: bestRecencyMs || bestTimestampMs,
                  updatedAt: bestUpdatedMs || bestTimestampMs
                }
              : null);
          const info = {
            summary: mergedSummary,
            latestTimestampMs: bestTimestampMs,
            displayCwd: normalizeProjectId(props?.displayCwd || fallback?.displayCwd),
            projectId: normalizeText(
              props?.hoverCardProjectId
              || props?.projectId
              || summary?.projectId
              || summary?.project?.id
              || fallback?.projectId
            ),
            projectTitle: normalizeText(
              props?.hoverCardProjectLabel
              || props?.projectLabel
              || summary?.projectName
              || summary?.project?.name
              || fallback?.projectTitle
            ),
            isProjectless: props?.isProjectlessHoverCard === true || fallback?.isProjectless === true
          };
          fallback = info;
        }
        currentFiber = currentFiber.return;
        fiberDepth += 1;
      }
    }
    return fallback;
  }

  function getNativePinnedThreadIds() {
    // A folded Pinned section can unmount all its rows.
    const order = getBoundSidebarValue(getAppScopeFromSidebar(), 'app-server-pinned-thread-order-v1');
    const pinnedThreadIds = new Set(Array.isArray(order) ? order.map(normalizeThreadId) : []);
    const rows = new Set(getNativeThreadRows());
    for (const row of Array.from(document.querySelectorAll('[data-app-action-sidebar-thread-pinned="true"]'))) {
      if (!row.closest('[' + SYNTHETIC_ROW_ATTR + '="threads"]')) rows.add(row);
    }
    for (const row of rows) {
      const threadId = normalizeThreadId(getThreadIdForRow(row));
      if (!threadId) continue;
      const pinned = row.getAttribute('data-app-action-sidebar-thread-pinned') === 'true';
      if (pinned) pinnedThreadIds.add(threadId);
    }
    return pinnedThreadIds;
  }

  function getProjectLabelForRow(row) {
    if (!row) return '';
    return getReconciliationRowValue('projectLabelForRow', row, () => {
      const directLabel = normalizeText(row.getAttribute('data-app-action-sidebar-project-label'));
      if (directLabel) return stripThreadTimestampSuffix(directLabel);

      const explicitElem = row.querySelector('[data-app-action-sidebar-project-label]');
      const explicitAttr = normalizeText(explicitElem?.getAttribute('data-app-action-sidebar-project-label'));
      if (explicitAttr) return stripThreadTimestampSuffix(explicitAttr);

      const explicitText = stripThreadTimestampSuffix(normalizeText(textOf(explicitElem)));
      if (explicitText) {
        const cleaned = explicitText.replace(/\s*>\s*New window/gi, '').replace(/\s*\[\d+\s*[mhd]\]/gi, '').trim();
        if (cleaned) return cleaned;
        return explicitText;
      }

      const projectId = getProjectIdForRow(row);
      if (!projectId) return '';
      const normalized = String(projectId).replace(/\\+/g, '/').replace(/\/+$/g, '');
      const parts = normalized.split('/').filter(Boolean);
      return parts.length > 0 ? parts[parts.length - 1] : normalized;
    });
  }

  function isNativePinnedThreadRow(row) {
    const pinnedControl = row?.matches?.('[data-app-action-sidebar-thread-pinned="true"]')
      ? row
      : row?.querySelector?.('[data-app-action-sidebar-thread-pinned="true"]');
    return Boolean(
      pinnedControl
      && !row.closest('[' + SYNTHETIC_ROW_ATTR + '="threads"]')
    );
  }

  function getProjectTitleForThreadRow(row) {
    const explicit = normalizeText(row?.getAttribute(THREAD_PROJECT_TITLE_ATTR));
    if (explicit) return explicit;

    // Pinned rows keep their project context in the native hover-card props,
    // while the DOM row intentionally exposes only the thread metadata.
    for (const fiber of getReactFiberCandidates(row)) {
      let currentFiber = fiber;
      let fiberDepth = 0;
      while (currentFiber && fiberDepth < 24) {
        const props = currentFiber.memoizedProps;
        const projectTitle = normalizeText(
          props?.hoverCardProjectLabel
          || props?.projectLabel
          || props?.projectName
        );
        if (projectTitle && props?.isProjectlessHoverCard !== true) {
          row.setAttribute(THREAD_PROJECT_TITLE_ATTR, projectTitle);
          return projectTitle;
        }
        currentFiber = currentFiber.return;
        fiberDepth += 1;
      }
    }

    const threadId = normalizeThreadId(getThreadIdForRow(row));
    if (!threadId) return '';

    const projectGroups = getLiveProjectCatalogGroups();
    const projectGroup = (projectGroups || []).find((group) => {
      return Array.isArray(group?.threadKeys)
        && group.threadKeys.some((candidate) => normalizeThreadId(candidate) === threadId);
    });
    let projectTitle = getProjectTitleFromGroup(projectGroup);
    if (!projectTitle) {
      const projectTitleMap = getProjectTitleMap();
      const reactInfo = getReactThreadSummaryForRow(row);
      const summary = reactInfo?.summary || null;
      const cwd = normalizeProjectId(summary?.cwd || reactInfo?.displayCwd);
      projectTitle = getProjectTitleForPath(cwd, projectTitleMap);
    }
    if (projectTitle) row.setAttribute(THREAD_PROJECT_TITLE_ATTR, projectTitle);
    return projectTitle;
  }

  function formatProjectThreadLabel(title, projectTitle) {
    const normalizedTitle = normalizeText(title);
    const normalizedProjectTitle = normalizeText(projectTitle);
    if (!normalizedTitle || !normalizedProjectTitle) return normalizedTitle;
    const projectMarker = ' (' + normalizedProjectTitle + ')';
    // Reconciliation can call this more than once for the same row. Remove a
    // previously rendered marker before positioning it, so labels never become
    // `(project) (project)` after a refresh.
    const titleWithoutProjectMarker = normalizedTitle.split(projectMarker).join('').replace(/\s+/g, ' ').trim();

    return titleWithoutProjectMarker + ' (' + normalizedProjectTitle + ')';
  }

  function hasMixedHebrewEnglishText(text) {
    const value = normalizeText(text);
    return /[\u0590-\u05FF\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]/.test(value)
      && /[A-Za-z]/.test(value);
  }

  function stripThreadProjectMarker(label, projectTitle) {
    let value = normalizeText(label);
    const normalizedProjectTitle = normalizeText(projectTitle);
    if (normalizedProjectTitle) {
      value = value.split(' (' + normalizedProjectTitle + ')').join('');
    }
    return value
      .replace(/\s+\((?:en|he) (?:start|end) [^)]+\)/g, '')
      .replace(/\s+\(task\)$/, '')
      .replace(/\s+/g, ' ')
      .trim();
  }

  function formatThreadLabel(row, kind, projectTitle, updatedMs) {
    const title = getThreadBaseLabel(row);
    if (!title) return '';

    if (isNativePinnedThreadRow(row)) {
      const pinnedProjectTitle = normalizeText(projectTitle) || getProjectTitleForThreadRow(row);
      if (pinnedProjectTitle && hasMixedHebrewEnglishText(title)) {
        return formatProjectThreadLabel(title, pinnedProjectTitle);
      }
      if (pinnedProjectTitle) return title;
      if (row.getAttribute(THREAD_KIND_ATTR) === 'task' || kind === 'task') {
        return title + ' (task)';
      }
      return title;
    }

    return title;
  }

  function formatThreadLabelFromCatalog(entry) {
    const title = normalizeText(entry?.displayTitle || entry?.title);
    if (!title) return '';
    const projectTitle = normalizeText(entry?.projectTitle);
    if (projectTitle) {
      if (projectWindowContext) return title;
      return formatProjectThreadLabel(title, projectTitle);
    }
    if (entry?.kind === 'task') {
      return title + ' (task)';
    }
    return title;
  }

  function isPlaceholderTaskTitle(title) {
    const normalized = normalizeText(title).toLowerCase();
    return normalized === 'new task';
  }

  function isPlaceholderThreadTitle(title) {
    const normalized = normalizeText(title).toLowerCase();
    return normalized === 'codex chat'
      || normalized === 'new chat'
      || normalized === 'new task'
      || normalized === 'untitled';
  }

  function setThreadLabel(row, label, baseLabel, updatedMs, displayBaseLabel) {
    if (!row || !label) return;
    // Project list rows are shells that contain both the clickable project
    // header and all of that project's thread rows. Always scope title and
    // timestamp mutations to the header itself; otherwise the first child
    // thread title is selected and receives the project's timestamp again on
    // every sidebar reconciliation.
    const labelRow = row.hasAttribute('data-app-action-sidebar-project-row')
      ? row
      : (row.querySelector('[data-app-action-sidebar-project-row]') || row);
    const titleElement = getThreadTitleElement(labelRow);
    const nextBaseLabel = normalizeText(baseLabel || stripThreadTimestampSuffix(label || getThreadBaseLabel(row)));
    const projectTitle = normalizeText(row.getAttribute(THREAD_PROJECT_TITLE_ATTR));
    const requestedBaseLabel = normalizeText(displayBaseLabel || nextBaseLabel);
    const renderedBaseLabel = stripThreadProjectMarker(requestedBaseLabel, projectTitle);
    const isTasksList = titleElement?.closest('[role="list"]')?.getAttribute('aria-label') === 'Tasks';
    const isTaskThread = row.getAttribute(THREAD_KIND_ATTR) === 'task';
    const markerText = projectTitle
      ? '(' + projectTitle + ')'
      : (isTaskThread
        ? '(task)'
        : (/(^|\s)\(task\)(?:\s|$)/.test(normalizeText(label))
          || /(^|\s)\(task\)$/.test(requestedBaseLabel)
          || (isTasksList && isTaskThread) ? '(task)' : ''));
    const timestampMs = Number((updatedMs ?? getThreadTimestampMsForRow(row)) || 0);
    const nextTimestampLabel = formatThreadModifiedTime(timestampMs);
    const nextLabel = appendThreadTimestampToLabel(renderedBaseLabel, timestampMs);
    const hideTimestamp = shouldHideThreadTimestamp(labelRow);
    const renderedLabel = hideTimestamp ? renderedBaseLabel : nextLabel;
    const currentLabel = normalizeText(textOf(titleElement) || textOf(labelRow));
    const legacyTimestampSpan = labelRow.querySelector(LEGACY_TIMESTAMP_SUFFIX_SELECTOR);
    const hasProjectMarkerElement = Boolean(titleElement?.parentElement?.querySelector('[' + THREAD_PROJECT_MARKER_ATTR + ']'));

    if (renderedBaseLabel && row.getAttribute(THREAD_BASE_LABEL_ATTR) !== renderedBaseLabel) {
      row.setAttribute(THREAD_BASE_LABEL_ATTR, renderedBaseLabel);
    }
    if (row.getAttribute(THREAD_TIMESTAMP_ATTR) !== nextTimestampLabel) {
      row.setAttribute(THREAD_TIMESTAMP_ATTR, nextTimestampLabel);
    }
    if (row.getAttribute(THREAD_UPDATED_ATTR) !== String(timestampMs || 0)) {
      row.setAttribute(THREAD_UPDATED_ATTR, String(timestampMs || 0));
    }

    if (titleElement) {
      styleThreadTitleElement(titleElement);
      const titleHost = titleElement.parentElement;
      const timestampElements = Array.from(labelRow.querySelectorAll('[' + NATIVE_TIMESTAMP_ELEMENT_ATTR + ']'));
      let timestampElement = timestampElements.shift() || null;
      for (const duplicateTimestampElement of timestampElements) {
        duplicateTimestampElement.remove();
      }
      const timestampText = !hideTimestamp && nextTimestampLabel ? '[' + nextTimestampLabel + ']' : '';

      const interactiveHost = isInteractiveRowButtonHost(titleHost);

      if (timestampText && titleHost) {
        positionNativeThreadStatusSlot(row);
        if (!timestampElement) {
          timestampElement = row.ownerDocument.createElement('span');
          timestampElement.setAttribute(NATIVE_TIMESTAMP_ELEMENT_ATTR, 'true');
          timestampElement.className = 'ms-1 inline-flex shrink-0 items-center whitespace-nowrap text-xs text-token-text-tertiary';
        }
        if (interactiveHost) {
          // Keep the button unpositioned so its full-row ::before hit target
          // stays intact, and render the timestamp as a non-interactive flex
          // sibling on the visual right edge of the button.
          titleHost.classList.remove('pr-6');
          titleHost.style.paddingRight = '';
          timestampElement.style.position = 'static';
          timestampElement.style.top = '';
          timestampElement.style.transform = '';
          timestampElement.style.right = '';
          timestampElement.style.left = '';
          timestampElement.style.marginLeft = '4px';
          timestampElement.style.marginRight = '0';
          timestampElement.style.paddingLeft = '4px';
          timestampElement.style.backgroundColor = 'transparent';
          timestampElement.style.zIndex = '';
          timestampElement.style.pointerEvents = 'none';
          timestampElement.style.flexShrink = '0';
          titleElement.style.boxSizing = 'border-box';
          titleElement.style.paddingRight = '';
        } else {
          // Keep every thread timestamp clear of the native right-side status
          // rail. Recents already need this inset, and project-thread rows use
          // the same 52px rail even though their native template does not
          // reserve the space in the title host.
          titleHost.classList.toggle('pr-6', isThreadSidebarRow(row) && !isSyntheticRecentRow(row));
          titleHost.style.paddingRight = isThreadSidebarRow(row) ? '24px' : '';
          timestampElement.style.position = 'absolute';
          timestampElement.style.top = '50%';
          timestampElement.style.transform = 'translateY(-50%)';
          // Leave only a small edge inset in Recents. The title already reserves
          // space for the status rail, so a full 52px offset makes the timestamp
          // visibly drift too far left compared with Pinned and Tasks.
          timestampElement.style.right = isSyntheticRecentRow(row) ? '12px' : '0';
          timestampElement.style.left = 'auto';
          timestampElement.style.marginLeft = '0';
          timestampElement.style.marginRight = '0';
          timestampElement.style.paddingLeft = '4px';
          timestampElement.style.backgroundColor = 'transparent';
          timestampElement.style.zIndex = '1';
          timestampElement.style.pointerEvents = 'none';
          titleElement.style.boxSizing = 'border-box';
          titleElement.style.paddingRight = THREAD_TIMESTAMP_GUTTER;
        }
        if (timestampElement.parentElement !== titleHost) {
          titleHost.appendChild(timestampElement);
        }
        if (timestampElement.textContent !== timestampText) {
          timestampElement.textContent = timestampText;
        }
      } else if (timestampElement) {
        timestampElement.remove();
      }

      // Keep the original right-side title gutter even while the timestamp
      // element itself is hidden for a working or unread thread.
      titleElement.style.boxSizing = 'border-box';
      titleElement.style.paddingRight = (!interactiveHost && nextTimestampLabel) ? THREAD_TIMESTAMP_GUTTER : '';

      const existingMarkers = Array.from(titleHost?.querySelectorAll('[' + THREAD_PROJECT_MARKER_ATTR + ']') || []);
      const expectedTitle = normalizeText(renderedBaseLabel + (markerText ? ' ' + markerText : ''));
      const markerIsCurrent = markerText
        ? existingMarkers.length === 1 && existingMarkers[0].parentElement === titleElement
          && existingMarkers[0].textContent === markerText
        : existingMarkers.length === 0;
      if (normalizeText(titleElement.textContent) !== expectedTitle || !markerIsCurrent) {
        for (const existingMarker of existingMarkers) existingMarker.remove();
        titleElement.textContent = renderedBaseLabel;
        if (markerText && titleHost) {
          const markerElement = labelRow.ownerDocument.createElement('span');
          markerElement.setAttribute(THREAD_PROJECT_MARKER_ATTR, 'true');
          markerElement.className = 'whitespace-nowrap';
          titleElement.appendChild(labelRow.ownerDocument.createTextNode(' '));
          titleElement.appendChild(markerElement);
          markerElement.textContent = markerText;
          markerElement.style.direction = 'ltr';
          markerElement.style.unicodeBidi = 'isolate';
          markerElement.style.whiteSpace = 'nowrap';
          markerElement.style.display = 'inline';
        }
      }
      for (const timestampSpan of Array.from(labelRow.querySelectorAll(LEGACY_TIMESTAMP_SUFFIX_SELECTOR))) {
        timestampSpan.remove();
      }
      return;
    }

    if (currentLabel === renderedLabel && !legacyTimestampSpan && (!markerText || hasProjectMarkerElement)) return;

    const directTextNode = Array.from(labelRow.childNodes).find((node) => node.nodeType === Node.TEXT_NODE && normalizeText(node.nodeValue));
    if (directTextNode) {
      directTextNode.nodeValue = renderedLabel;
      if (legacyTimestampSpan) {
        for (const timestampSpan of Array.from(labelRow.querySelectorAll(LEGACY_TIMESTAMP_SUFFIX_SELECTOR))) {
          timestampSpan.remove();
        }
      }
      return;
    }

    labelRow.textContent = renderedLabel;
  }

  function parseThreadTimestampMs(threadId) {
    const value = normalizeThreadId(threadId);
    const uuidPart = value.includes(':') ? value.split(':').pop() : value;
    const hex = uuidPart.replace(/-/g, '');
    if (hex.length < 12 || !/^[0-9a-f]+$/i.test(hex)) return 0;

    try {
      return Number(BigInt('0x' + hex.slice(0, 12)));
    } catch {
      return 0;
    }
  }

  function getExplicitUpdatedTimestampMs(row) {
    if (!row) return 0;
    const direct = Number(row.getAttribute(THREAD_UPDATED_ATTR) || 0);
    const projectRow = row.querySelector('[data-app-action-sidebar-project-row]');
    const nested = Number(projectRow?.getAttribute(THREAD_UPDATED_ATTR) || 0);
    return nested || direct;
  }

  function getThreadTimestampMsForRow(row) {
    if (!row) return 0;
    return getReconciliationRowValue('threadTimestampForRow', row, () => {
      const threadId = getThreadIdForRow(row);
      const explicit = getExplicitUpdatedTimestampMs(row);
      // Recents already carries the activity date from thread/list, including
      // turns that completed while the native Tasks section was unmounted.
      if (isSyntheticRecentRow(row)) return explicit || parseThreadTimestampMs(threadId);
      const catalog = getLiveSidebarCatalog();
      const liveTimestamp = getLiveThreadTimestampMsById(catalog, threadId);
      const reactInfo = !isSyntheticRecentRow(row) ? getReactThreadSummaryForRow(row) : null;
      const reactTimestamp = Math.max(
        toTimestampMs(reactInfo?.latestTimestampMs),
        toTimestampMs(reactInfo?.summary?.recencyAt),
        toTimestampMs(reactInfo?.summary?.updatedAt)
      );
      return Math.max(
        explicit,
        liveTimestamp,
        reactTimestamp,
        parseThreadTimestampMs(threadId)
      );
    });
  }

  function getSidebarRowTimestampMs(row, sortKey) {
    if (sortKey === 'projects') {
      // The Projects list also contains the threads displayed inside each
      // expanded project. Use the project activity timestamp for project rows
      // and the thread timestamp for those nested thread rows.
      return getProjectIdForRow(row)
        ? getProjectTimestampMsForRow(row)
        : getThreadTimestampMsForRow(row);
    }
    return getThreadTimestampMsForRow(row);
  }

  function getSidebarRowSortLabel(row) {
    return getReconciliationRowValue('sidebarRowSortLabel', row, () => normalizeText(
      getThreadBaseLabel(row)
      || getProjectLabelForRow(row)
      || textOf(row)
    ));
  }

  function sortSidebarRows(sectionList, rows, sortKey) {
    rows.sort((left, right) => {
      const rightTimestamp = Number(getSidebarRowTimestampMs(right, sortKey) || 0);
      const leftTimestamp = Number(getSidebarRowTimestampMs(left, sortKey) || 0);
      if (rightTimestamp !== leftTimestamp) {
        return rightTimestamp - leftTimestamp;
      }

      const labelOrder = getSidebarRowSortLabel(left).localeCompare(getSidebarRowSortLabel(right));
      if (labelOrder !== 0) return labelOrder;

      const leftId = getProjectIdForRow(left) || getThreadIdForRow(left) || '';
      const rightId = getProjectIdForRow(right) || getThreadIdForRow(right) || '';
      return String(leftId).localeCompare(String(rightId));
    });

    const pager = getSidebarPagerRow(sectionList);
    const currentRows = getSidebarRows(sectionList);
    const sameOrder = currentRows.length === rows.length && currentRows.every((row, index) => row === rows[index]);
    if (!sameOrder && sectionList) {
      for (const row of rows) {
        sectionList.insertBefore(row, pager);
      }
    }

    return rows;
  }

  function sortSidebarRowsByRenderedTimestamp(sectionList, rows) {
    rows.sort((left, right) => {
      const rightTimestamp = getExplicitUpdatedTimestampMs(right);
      const leftTimestamp = getExplicitUpdatedTimestampMs(left);
      if (rightTimestamp !== leftTimestamp) {
        return rightTimestamp - leftTimestamp;
      }

      const labelOrder = getSidebarRowSortLabel(left).localeCompare(getSidebarRowSortLabel(right));
      if (labelOrder !== 0) return labelOrder;

      const leftId = getProjectIdForRow(left) || getThreadIdForRow(left) || '';
      const rightId = getProjectIdForRow(right) || getThreadIdForRow(right) || '';
      return String(leftId).localeCompare(String(rightId));
    });

    const pager = getSidebarPagerRow(sectionList);
    const currentRows = getSidebarRows(sectionList);
    const sameOrder = currentRows.length === rows.length && currentRows.every((row, index) => row === rows[index]);
    if (!sameOrder && sectionList) {
      for (const row of rows) {
        sectionList.insertBefore(row, pager);
      }
    }

    return rows;
  }

  function getRenderedTextStart(element) {
    if (!element) return null;

    const walker = element.ownerDocument.createTreeWalker(element, NodeFilter.SHOW_TEXT);
    let node = null;
    while ((node = walker.nextNode())) {
      if (!normalizeText(node.nodeValue)) continue;
      const range = element.ownerDocument.createRange();
      range.selectNodeContents(node);
      const rect = range.getBoundingClientRect();
      if (rect.width > 0 && rect.height > 0) return rect;
    }

    return element.getBoundingClientRect();
  }

  function alignProjectThreadList(list) {
    if (!list) return;

    try {
      const projectShell = list.closest('[data-sidebar-project-kind]')
        || list.closest('[role="listitem"]');
      const projectRow = projectShell?.querySelector('[data-app-action-sidebar-project-row]');
      const projectTitle = getThreadTitleElement(projectRow) || projectRow;
      const childRow = getSidebarRows(list).find((row) => {
        if (row.hidden || getComputedStyle(row).display === 'none') return false;
        return Boolean(getRenderedTextStart(getThreadTitleElement(row) || row));
      });
      const childTitle = getThreadTitleElement(childRow) || childRow;
      const projectTextRect = getRenderedTextStart(projectTitle);
      const childTextRect = getRenderedTextStart(childTitle);
      if (!projectTextRect || !childTextRect) return;

      const direction = getComputedStyle(list).direction;
      const currentPadding = Number.parseFloat(getComputedStyle(list).paddingInlineStart || '0');
      const adjustment = direction === 'rtl'
        ? childTextRect.right - projectTextRect.right
        : projectTextRect.left - childTextRect.left;
      const nextPadding = Math.max(0, Math.round((currentPadding + adjustment) * 100) / 100);
      if (Math.abs(currentPadding - nextPadding) > 0.5) {
        list.style.setProperty('padding-inline-start', nextPadding + 'px', 'important');
      }
    } catch {
      // A partially mounted project tree can disappear between the DOM reads;
      // let the next reconciliation pass retry without aborting the sidebar.
    }
  }

  function alignAllProjectThreadLists() {
    for (const list of getSidebarSectionLists(
      document,
      (label) => label.startsWith('Scheduled tasks in ')
    )) {
      alignProjectThreadList(list);
    }
  }

  function sortUnmanagedSidebarLists() {
    for (const list of Array.from(document.querySelectorAll('[role="list"]'))) {
      if (list.hasAttribute(SYNTHETIC_LIST_ATTR)) continue;

      const listLabel = normalizeText(list.getAttribute('aria-label'));
      if (listLabel.startsWith('Scheduled tasks in ')) {
        // Align child titles with the rendered project title, preserving the
        // native folder/icon inset when it exists and removing it when the
        // current Codex build does not render that leading affordance.
        alignProjectThreadList(list);
      }

      const rows = getSidebarRows(list);
      if (rows.length === 0) continue;

      const hasProjectRows = rows.some((row) => Boolean(getProjectIdForRow(row)));
      const hasThreadRows = rows.some((row) => Boolean(getThreadIdForRow(row)));
      if (!hasProjectRows && !hasThreadRows) continue;

      if (hasProjectRows) suppressProjectHoverCards(rows);

      for (const row of rows) {
        if (getThreadIdForRow(row) && !getProjectIdForRow(row)) {
          const timestampMs = getThreadTimestampMsForRow(row);
          if (timestampMs > 0) {
            const baseLabel = getThreadBaseLabel(row);
            const nextLabel = formatThreadLabel(row, 'threads', null, timestampMs);
            setThreadLabel(row, nextLabel, baseLabel, timestampMs, stripThreadTimestampSuffix(nextLabel));
          }
        }
      }

      sortSidebarRows(list, rows, hasProjectRows ? 'projects' : 'threads');
      if (hasProjectRows) sortSidebarRowsByRenderedTimestamp(list, rows);
    }
  }

  function suppressProjectHoverCards(rows) {
    for (const row of rows || []) {
      if (!getProjectIdForRow(row)) continue;
      for (const hoverCard of Array.from(row.querySelectorAll('[data-hover-card-open-immediately]'))) {
        hoverCard.removeAttribute('data-hover-card-open-immediately');
      }
      // Codex can mount the card before the next refresh; hide that local
      // card visually without deleting React-owned DOM.
      for (const card of Array.from(row.querySelectorAll('[role="tooltip"], [data-radix-popper-content-wrapper]'))) {
        card.style.setProperty('display', 'none', 'important');
      }
    }
    for (const card of Array.from(document.querySelectorAll('[role="tooltip"]'))) {
      if (card.querySelector('[class*="project-hover-card-row"]')) {
        card.style.setProperty('display', 'none', 'important');
      }
    }
  }

  function installProjectHoverGuard() {
    if (window.__CODEX_PLUS_PROJECT_HOVER_GUARD) return;
    const style = document.createElement('style');
    style.id = 'codex-plus-project-hover-suppression';
    style.textContent = [
      '[role="tooltip"]:has([class*="project-hover-card-row"]),',
      '[data-radix-popper-content-wrapper]:has([class*="project-hover-card-row"]) { display: none !important; }',
      '[data-app-action-sidebar-project-row]:hover { background-color: transparent !important; }'
    ].join('\n');
    (document.head || document.documentElement).appendChild(style);
    window.__CODEX_PLUS_PROJECT_HOVER_GUARD = true;
  }

  function getProjectTimestampMap() {
    return getReconciliationValue('projectTimestampMap', () => {
    const map = new Map();
    const catalog = getLiveSidebarCatalog();

    const updateProjectTimestamp = (projectId, timestampMs) => {
      if (!projectId || timestampMs <= 0) return;
      const current = Number(map.get(projectId) || 0);
      if (timestampMs > current) map.set(projectId, timestampMs);
    };

    for (const group of catalog?.projectGroups || []) {
      const projectId = normalizeProjectId(group?.projectId || group?.path);
      if (!projectId) continue;

      for (const threadKey of Array.isArray(group?.threadKeys) ? group.threadKeys : []) {
        const record = catalog.records.get(normalizeLiveThreadKey(threadKey));
        updateProjectTimestamp(projectId, getLiveThreadTimestampMs(record, catalog));
      }
    }

    // Use the newest assigned conversation from the complete app-server feed
    // as the project's date. Project metadata can change independently of its
    // conversations, so it must not override an observed chat activity date.
    const feedTimestampMap = new Map();
    for (const entry of getRecentThreadEntries()) {
      if (entry?.kind !== 'project' || entry.lastModifiedMs <= 0) continue;
      const projectId = normalizeProjectId(entry.projectId);
      const cwd = normalizeProjectId(entry.cwd);
      if (projectId) feedTimestampMap.set(projectId, Math.max(Number(feedTimestampMap.get(projectId) || 0), entry.lastModifiedMs));
      if (cwd) feedTimestampMap.set(cwd, Math.max(Number(feedTimestampMap.get(cwd) || 0), entry.lastModifiedMs));
    }
    for (const [projectId, timestampMs] of feedTimestampMap) map.set(projectId, timestampMs);

    return map;
    });
  }

  function getRecentProjectTimestampByTitle() {
    return getReconciliationValue('recentProjectTimestampByTitle', () => {
    const map = new Map();

    const addRelativeTimestamp = (title, amount, unit) => {
      const normalizedTitle = normalizeText(title).toLowerCase();
      if (!normalizedTitle) return;
      const unitMs = unit.toLowerCase() === 'm'
        ? 60000
        : (unit.toLowerCase() === 'h' ? 3600000 : 86400000);
      const timestampMs = Math.max(0, Date.now() - Number(amount || 0) * unitMs);
      map.set(normalizedTitle, Math.max(Number(map.get(normalizedTitle) || 0), timestampMs));
    };

    for (const list of getSidebarSectionLists(document, (label) => label === 'Recents')) {
      for (const row of getSidebarRows(list)) {
        const rowText = textOf(row);
        const projectMatch = rowText.match(/\(([^()]+)\)\s*\[(\d+)\s*(m|h|d)\]\s*$/i);
        if (projectMatch) {
          addRelativeTimestamp(projectMatch[1], projectMatch[2], projectMatch[3]);
        }
      }
    }

    for (const entry of getRecentThreadEntries()) {
      if (entry?.kind !== 'project' || entry.lastModifiedMs <= 0) continue;
      const title = normalizeText(entry.projectTitle).toLowerCase();
      if (!title) continue;
      const current = Number(map.get(title) || 0);
      if (entry.lastModifiedMs > current) map.set(title, entry.lastModifiedMs);
    }
    return map;
    });
  }

  function getProjectTimestampMsForRow(row) {
    if (!row) return 0;
    return getReconciliationRowValue('projectTimestampForRow', row, () => {
    const explicit = getExplicitUpdatedTimestampMs(row);
    const projectId = normalizeProjectId(getProjectIdForRow(row));
    let liveTimestamp = 0;
    if (projectId) {
      liveTimestamp = Number(getProjectTimestampMap().get(projectId) || 0);
    }
    const projectTitle = normalizeText(getProjectLabelForRow(row)).toLowerCase();
    if (liveTimestamp > 0) return liveTimestamp;
    const recentTitleTimestamp = projectTitle
      ? Number(getRecentProjectTimestampByTitle().get(projectTitle) || 0)
      : 0;

    if (recentTitleTimestamp > 0) return recentTitleTimestamp;

    // Once the complete history is loaded, a project without a conversation
    // has no chat activity date. Do not substitute its metadata update time.
    if (threadListSnapshot.size > 0) return 0;

    return Math.max(
      explicit,
      liveTimestamp,
      getRemoteProjectTimestampMsForRow(row),
      getDisplayedModifiedTimestampMs(row)
    );
    });
  }

  function countRecentRows(rows, getTimestampMs) {
    const cutoffMs = Date.now() - RECENT_WINDOW_MS;
    let count = 0;
    for (const row of rows) {
      const timestampMs = Number(getTimestampMs(row) || 0);
      if (timestampMs < cutoffMs) {
        break;
      }
      count += 1;
    }
    return count;
  }

  function getVisibleCount(rows, spec) {
    const minimum = Math.max(0, Number(spec.minVisibleCount) || 0);
    if (!rows.length) return minimum;

    if (spec.key === 'tasks') {
      return minimum;
    }

    return minimum;
  }

  function readLoaded(list) {
    return Number(list.getAttribute(STATE_ATTR) || '0');
  }

  function writeLoaded(list, value) {
    const nextValue = String(value);
    if (list.getAttribute(STATE_ATTR) !== nextValue) {
      list.setAttribute(STATE_ATTR, nextValue);
    }
  }

  function setVisible(row, visible) {
    const nextHidden = !visible;
    const nextAriaHidden = visible ? 'false' : 'true';
    const nextDisplay = visible ? (row.hasAttribute(THREAD_TREE_LAYOUT_ATTR) ? 'flex' : '') : 'none';
    const nextVisibility = visible ? '' : 'hidden';
    const nextPointerEvents = visible ? '' : 'none';
    if (row.hidden !== nextHidden) {
      row.hidden = nextHidden;
    }
    if (row.getAttribute('aria-hidden') !== nextAriaHidden) {
      row.setAttribute('aria-hidden', nextAriaHidden);
    }
    if (row.style.display !== nextDisplay) {
      row.style.setProperty('display', nextDisplay, 'important');
    }
    if (row.style.visibility !== nextVisibility) {
      row.style.setProperty('visibility', nextVisibility, 'important');
    }
    if (row.style.pointerEvents !== nextPointerEvents) {
      row.style.setProperty('pointer-events', nextPointerEvents, 'important');
    }
  }

  function isUnreadSyntheticThreadRow(row) {
    return Boolean(
      row?.hasAttribute(SYNTHETIC_ROW_ATTR)
      && row.querySelector('[' + THREAD_UNREAD_INDICATOR_ATTR + ']')
    );
  }

  function isWorkingSyntheticThreadRow(row) {
    return Boolean(
      row?.hasAttribute(SYNTHETIC_ROW_ATTR)
      && (
        row.getAttribute('data-codex-plus-thread-working') === 'true'
        || row.querySelector('[' + THREAD_SPINNER_ATTR + ']')
      )
    );
  }

  function isNeedsInputSyntheticThreadRow(row) {
    return Boolean(
      row?.hasAttribute(SYNTHETIC_ROW_ATTR)
      && row.getAttribute(THREAD_NEEDS_INPUT_ATTR) === 'true'
    );
  }

  function isWaitingForReviewSyntheticThreadRow(row) {
    return Boolean(
      row?.hasAttribute(SYNTHETIC_ROW_ATTR)
      && (
        isWaitingForReviewStatus(row.getAttribute(THREAD_STATUS_ATTR))
        || row.querySelector('[' + THREAD_REVIEW_INDICATOR_ATTR + ']')
      )
    );
  }

  function isAlwaysVisibleSyntheticThreadRow(row) {
    return isUnreadSyntheticThreadRow(row)
      || isWorkingSyntheticThreadRow(row)
      || isWaitingForReviewSyntheticThreadRow(row)
      || isNeedsInputSyntheticThreadRow(row);
  }

  function clearPagers(root) {
    for (const pager of Array.from(root.querySelectorAll('[' + PAGER_ATTR + ']'))) {
      pager.remove();
    }
  }

  function bindSingleActivation(button, handler) {
    if (!button) return;

    const pointerActivationKey = '__codexPlusLastPointerActivationAt';
    button.onclick = (event) => {
      const lastPointerActivationAt = Number(button[pointerActivationKey] || 0);
      button[pointerActivationKey] = 0;
      if (lastPointerActivationAt > 0 && performance.now() - lastPointerActivationAt < 500) {
        return;
      }
      handler(event);
    };
    button.onpointerup = (event) => {
      button[pointerActivationKey] = performance.now();
      handler(event);
    };
  }

  function removeSyntheticSection(sectionKey) {
    const shell = document.querySelector('[' + SYNTHETIC_SECTION_ATTR + '="' + sectionKey + '"]');
    if (shell) shell.remove();
  }

  function getLiveProjectCatalogGroups() {
    return getReconciliationValue('liveProjectCatalogGroups', collectLiveProjectCatalogGroups);
  }

  function collectLiveProjectCatalogGroups() {
    const groups = [];
    const liveCatalog = getLiveSidebarCatalog();
    if (Array.isArray(liveCatalog?.projectGroups)) {
      for (const group of liveCatalog.projectGroups) {
        groups.push({
          projectId: normalizeProjectId(group?.projectId || group?.path || ''),
          label: getProjectTitleFromGroup(group),
          path: normalizeProjectId(group?.path || ''),
          rootPaths: Array.isArray(group?.rootPaths) ? group.rootPaths.map(normalizeProjectId) : (group?.path ? [normalizeProjectId(group.path)] : []),
          threadKeys: Array.isArray(group?.threadKeys) ? group.threadKeys.map(normalizeLiveThreadKey) : []
        });
      }
    }

    const fiberCandidates = [
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-section-toggle], button')),
      document.querySelector('nav'),
      document.querySelector('[aria-label="Chat history"]'),
      document.querySelector(SIDEBAR_ROOT_SELECTOR)
    ].filter(Boolean);

    const seenProjectFibers = new Set();
    for (const el of fiberCandidates) {
      for (const fiber of getReactFiberCandidates(el)) {
        let f = fiber;
        let depth = 0;
        while (f && depth < 40) {
          // Toolbar buttons share most ancestors. Process each Fiber once,
          // while still walking above previously visited depth-limited paths.
          if (seenProjectFibers.has(f)) {
            f = f.return;
            depth++;
            continue;
          }
          seenProjectFibers.add(f);
          for (const key of ['projectGroups', 'codexProjectGroups', 'visibleThreadLists', 'items', 'projects']) {
            const val = f.memoizedProps?.[key];
            if (Array.isArray(val) && val.length > 0 && val[0]?.projectId && (val[0]?.label || val[0]?.name)) {
              for (const g of val) {
                const rowId = normalizeProjectId(g?.projectId || g?.path || '');
                const rowLabel = normalizeText(g?.label || g?.name || '');
                const groupKey = rowId || normalizeProjectId(g?.path) || normalizeProjectId(rowLabel);
                const existing = groups.find((item) => normalizeProjectId(item?.projectId || item?.path || item?.label) === groupKey);
                if (existing) {
                  if (Array.isArray(g?.threadKeys)) {
                    const combined = new Set([...existing.threadKeys, ...g.threadKeys.map(normalizeLiveThreadKey)]);
                    existing.threadKeys = Array.from(combined);
                  }
                  if (!existing.path && g?.path) existing.path = normalizeProjectId(g.path);
                  if (!existing.rootPaths?.length && g?.rootPaths) existing.rootPaths = g.rootPaths.map(normalizeProjectId);
                  if (!existing.label && rowLabel) existing.label = rowLabel;
                  if (!existing.projectId && rowId) existing.projectId = rowId;
                } else {
                  groups.push({
                    projectId: rowId,
                    label: rowLabel,
                    path: normalizeProjectId(g?.path || ''),
                    rootPaths: Array.isArray(g?.rootPaths) ? g.rootPaths.map(normalizeProjectId) : (g?.path ? [normalizeProjectId(g.path)] : []),
                    threadKeys: Array.isArray(g?.threadKeys) ? g.threadKeys.map(normalizeLiveThreadKey) : []
                  });
                }
              }
            }
          }
          let s = f.memoizedState;
          while (s) {
            if (s.memoizedState && typeof s.memoizedState === 'object') {
              for (const key of ['projectGroups', 'codexProjectGroups', 'visibleThreadLists', 'projects', 'groups']) {
                const val = s.memoizedState[key];
                if (Array.isArray(val) && val.length > 0 && val[0]?.projectId && (val[0]?.label || val[0]?.name)) {
                  for (const g of val) {
                    const rowId = normalizeProjectId(g?.projectId || g?.path || '');
                    const rowLabel = normalizeText(g?.label || g?.name || '');
                    const groupKey = rowId || normalizeProjectId(g?.path) || normalizeProjectId(rowLabel);
                    const existing = groups.find((item) => normalizeProjectId(item?.projectId || item?.path || item?.label) === groupKey);
                    if (existing) {
                      if (Array.isArray(g?.threadKeys)) {
                        const combined = new Set([...existing.threadKeys, ...g.threadKeys.map(normalizeLiveThreadKey)]);
                        existing.threadKeys = Array.from(combined);
                      }
                      if (!existing.path && g?.path) existing.path = normalizeProjectId(g.path);
                      if (!existing.rootPaths?.length && g?.rootPaths) existing.rootPaths = g.rootPaths.map(normalizeProjectId);
                      if (!existing.label && rowLabel) existing.label = rowLabel;
                      if (!existing.projectId && rowId) existing.projectId = rowId;
                    } else {
                      groups.push({
                        projectId: rowId,
                        label: rowLabel,
                        path: normalizeProjectId(g?.path || ''),
                        rootPaths: Array.isArray(g?.rootPaths) ? g.rootPaths.map(normalizeProjectId) : (g?.path ? [normalizeProjectId(g.path)] : []),
                        threadKeys: Array.isArray(g?.threadKeys) ? g.threadKeys.map(normalizeLiveThreadKey) : []
                      });
                    }
                  }
                }
              }
            }
            s = s.next;
          }
          f = f.return;
          depth++;
        }
      }
    }

    const projectsList = resolveSidebarSectionList({ key: 'projects', title: 'Projects' });
    const projectRows = [
      ...Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]')),
      ...(projectsList ? getSidebarRows(projectsList) : [])
    ];
    for (const row of projectRows) {
      const rowId = normalizeProjectId(getProjectIdForRow(row));
      const rowLabel = getProjectLabelForRow(row) || stripThreadTimestampSuffix(textOf(row));
      let fiberGroup = null;
      for (const fiber of getReactFiberCandidates(row)) {
        const p = fiber?.memoizedProps;
        const g = p?.project?.group || p?.group || p?.projectGroup;
        if (g) {
          fiberGroup = g;
          break;
        }
      }
      const domThreadKeys = [];
      for (const threadEl of Array.from(row.querySelectorAll('[data-app-action-sidebar-thread-id]'))) {
        const tid = threadEl.getAttribute('data-app-action-sidebar-thread-id');
        if (tid) domThreadKeys.push(tid);
      }
      if (rowLabel) {
        const schedList = getNonSyntheticSidebarSectionListByLabel(document, 'Scheduled tasks in ' + rowLabel);
        if (schedList) {
          for (const threadEl of Array.from(schedList.querySelectorAll('[data-app-action-sidebar-thread-id]'))) {
            const tid = threadEl.getAttribute('data-app-action-sidebar-thread-id');
            if (tid) domThreadKeys.push(tid);
          }
        }
      }
      const groupKey = rowId || normalizeProjectId(fiberGroup?.path) || normalizeProjectId(rowLabel);
      const existingGroup = groups.find((g) => normalizeProjectId(g?.projectId || g?.path || g?.label) === groupKey);
      if (existingGroup) {
        const combinedKeys = new Set([
          ...(Array.isArray(existingGroup.threadKeys) ? existingGroup.threadKeys : []),
          ...(Array.isArray(fiberGroup?.threadKeys) ? fiberGroup.threadKeys.map(normalizeLiveThreadKey) : []),
          ...domThreadKeys.map(normalizeLiveThreadKey)
        ]);
        existingGroup.threadKeys = Array.from(combinedKeys);
        if (!existingGroup.path && fiberGroup?.path) existingGroup.path = normalizeProjectId(fiberGroup.path);
        if (!existingGroup.rootPaths?.length && fiberGroup?.rootPaths) existingGroup.rootPaths = fiberGroup.rootPaths.map(normalizeProjectId);
        if (!existingGroup.label && (rowLabel || fiberGroup?.label)) existingGroup.label = rowLabel || fiberGroup?.label;
        if (!existingGroup.projectId && (rowId || fiberGroup?.projectId)) existingGroup.projectId = rowId || normalizeProjectId(fiberGroup?.projectId);
      } else {
        groups.push({
          projectId: rowId || normalizeProjectId(fiberGroup?.projectId || ''),
          label: rowLabel || fiberGroup?.label || '',
          path: normalizeProjectId(fiberGroup?.path || ''),
          rootPaths: Array.isArray(fiberGroup?.rootPaths) ? fiberGroup.rootPaths.map(normalizeProjectId) : (fiberGroup?.path ? [normalizeProjectId(fiberGroup.path)] : []),
          threadKeys: Array.from(new Set([
            ...(Array.isArray(fiberGroup?.threadKeys) ? fiberGroup.threadKeys.map(normalizeLiveThreadKey) : []),
            ...domThreadKeys.map(normalizeLiveThreadKey)
          ]))
        });
      }
    }
    return groups;
  }

  function getProjectTitleMap() {
    return getReconciliationValue('projectTitleMap', collectProjectTitleMap);
  }

  function collectProjectTitleMap() {
    const map = new Map();
    const groups = getLiveProjectCatalogGroups();
    for (const group of groups) {
      const title = getProjectTitleFromGroup(group);
      if (!title) continue;
      if (group.projectId) map.set(normalizeProjectId(group.projectId), title);
      if (group.path) map.set(normalizeProjectId(group.path), title);
      for (const root of Array.isArray(group.rootPaths) ? group.rootPaths : []) {
        if (root) map.set(normalizeProjectId(root), title);
      }
    }
    const projectsList = resolveSidebarSectionList({ key: 'projects', title: 'Projects' });
    for (const row of getSidebarRows(projectsList)) {
      const projectId = normalizeProjectId(getProjectIdForRow(row));
      const projectTitle = getProjectLabelForRow(row) || stripThreadTimestampSuffix(textOf(row));
      if (projectId && projectTitle && !map.has(projectId)) {
        map.set(projectId, projectTitle);
      }
    }
    return map;
  }

  function getProjectTitleForPath(cwd, projectTitleMap) {
    if (!cwd || !projectTitleMap) return '';
    const normalizedCwd = normalizeProjectId(cwd);
    if (projectTitleMap.has(normalizedCwd)) return projectTitleMap.get(normalizedCwd);
    for (const [pathKey, title] of projectTitleMap.entries()) {
      if (pathKey.includes('\\') || pathKey.includes('/')) {
        if (normalizedCwd === pathKey || normalizedCwd.startsWith(pathKey + '\\') || normalizedCwd.startsWith(pathKey + '/')) {
          return title;
        }
      }
    }
    return '';
  }

  function getManagedWorktreeProject(cwd, projectTitleMap) {
    // A Codex-managed worktree has a different cwd from its saved project.
    // Restrict this fallback to that layout and a unique saved-project label;
    // an ordinary Task in a project checkout must remain a Task.
    const worktreePath = normalizeProjectId(cwd);
    const match = worktreePath.match(/(?:^|\\)\.codex\\worktrees\\[^\\]+\\([^\\]+)$/);
    if (!match) return null;
    const worktreeName = normalizeText(match[1]).toLowerCase();
    const matches = Array.from(projectTitleMap.entries())
      .filter(([, title]) => normalizeText(title).toLowerCase() === worktreeName);
    return matches.length === 1
      ? { id: matches[0][0], title: matches[0][1] }
      : null;
  }

  function updateProjectThreadTimestamps() {
    const entries = getRecentThreadEntries();
    const byTitle = new Map(entries.map((entry) => [normalizeText(entry.title).toLowerCase(), entry]));

    const bySource = new Map();
    for (const entry of entries) {
      const sourceList = normalizeText(entry.sourceListLabel);
      const sourceText = normalizeText(entry.sourceRowText || entry.title);
      if (!sourceList || !sourceText) continue;
      bySource.set(sourceList + '\u0000' + sourceText, entry);
    }

    for (const list of getSidebarSectionLists(document, (label) => label.startsWith('Scheduled tasks in '))) {
      alignProjectThreadList(list);
      const sourceList = normalizeText(list.getAttribute('aria-label'));
      for (const row of getSidebarRows(list)) {
        const sourceText = normalizeText(getThreadBaseLabel(row) || textOf(row));
        const entry = bySource.get(sourceList + '\u0000' + sourceText)
          || byTitle.get(sourceText.toLowerCase());
        if (!entry) continue;
        setThreadLabel(row, sourceText, sourceText, entry.lastModifiedMs);
        positionNativeThreadStatusSlot(row);
      }
    }
  }

  function updateAllProjectTimestamps() {
    for (const row of Array.from(document.querySelectorAll('[data-app-action-sidebar-project-row]'))) {
      const timestampMs = getProjectTimestampMsForRow(row);
      if (timestampMs <= 0) continue;
      const baseLabel = getProjectLabelForRow(row) || getThreadBaseLabel(row);
      if (!baseLabel) continue;
      setThreadLabel(row, baseLabel, baseLabel, timestampMs);
    }
  }

  function removeSyntheticThreadActions(row) {
    if (!row) return;

    const actionContainers = new Set();
    for (const button of Array.from(row.querySelectorAll('button[aria-label]'))) {
      const label = normalizeText(button.getAttribute('aria-label')).toLowerCase();
      if (!label.includes('pin') && !label.includes('archive')) continue;

      const container = button.parentElement?.parentElement;
      if (container?.tagName === 'DIV') {
        actionContainers.add(container);
      } else {
        button.remove();
      }
    }

    for (const container of actionContainers) {
      container.remove();
    }

    const actionLayout = Array.from(row.querySelectorAll('div')).filter((element) => {
      const className = String(element.className || '');
      return className.includes('group-hover:min-w-12')
        || className.includes('group-has-[:focus-visible]:min-w-12');
    });
    for (const element of actionLayout) {
      const trailingSpacer = element.nextElementSibling;
      element.remove();
      if (trailingSpacer && String(trailingSpacer.className || '').includes('group-hover:hidden')) {
        trailingSpacer.remove();
      }
    }
  }

  function removeSyntheticNativeStatusIcons(row) {
    if (!row) return;

    // A previous generic template could leave Codex's cloud/environment icon
    // in an existing Recents row. It is a native source-row affordance, not a
    // Recents status indicator, so remove the whole trailing rail.
    for (const icon of Array.from(row.querySelectorAll('svg.icon-2xs'))) {
      const rail = icon.closest('[data-hover-card-open-immediately]') || icon;
      if (rail !== row) rail.remove();
    }
  }

  function sanitizeSyntheticThreadTemplate(row) {
    const nativeStateAttributes = [
      'data-app-action-sidebar-thread-id',
      'data-app-action-sidebar-thread-active',
      'data-app-action-sidebar-thread-kind',
      'data-app-action-sidebar-thread-host-id',
      'data-app-action-sidebar-thread-pinned',
      'aria-current',
      'aria-selected'
    ];

    for (const element of Array.from(row?.querySelectorAll('*') || [])) {
      for (const attribute of nativeStateAttributes) {
        element.removeAttribute(attribute);
      }
    }

    removeSyntheticNativeWorkingIndicators(row);

    const unreadIndicator = getThreadUnreadIndicator(row);
    if (unreadIndicator) unreadIndicator.remove();
    removeSyntheticNativeNeedsInputMarkers(row);
    removeSyntheticNativeStatusIcons(row);
    removeSyntheticThreadActions(row);
  }

  function removeSyntheticNativeWorkingIndicators(row) {
    if (!row) return;

    // Native status rails are safe in their source rows, but a cloned rail in
    // Recents has its own hover rules and can become a second, stale spinner.
    // Keep only indicators owned by this payload (working/preload/completed).
    const ownedSelector = [
      THREAD_SPINNER_ATTR,
      THREAD_PRELOAD_SPINNER_ATTR,
      THREAD_PRELOAD_COMPLETE_ATTR
    ].map((attribute) => '[' + attribute + ']').join(',');
    const button = getSyntheticThreadButton(row);
    const isSpinnerGraphic = (candidate) => {
      const svg = candidate?.matches?.('svg') ? candidate : candidate?.querySelector?.('svg');
      if (!svg) return false;
      const pathData = Array.from(svg.querySelectorAll('path'))
        .map((path) => normalizeText(path.getAttribute('d')));
      return pathData.some((value) => value.startsWith('M18 12C18 8.68629'))
        && pathData.some((value) => value.startsWith('M12 4C16.4183'));
    };
    const candidates = new Set([
      ...Array.from(row.querySelectorAll('.animate-spin')),
      ...Array.from(row.querySelectorAll('svg')).filter(isSpinnerGraphic)
    ]);
    for (const candidate of candidates) {
      if (candidate.closest(ownedSelector)) continue;

      // Remove the complete direct-child status rail when possible. Removing
      // only the animated descendant is insufficient after React changes the
      // native spinner classes: its sibling graphic can remain visible and a
      // Plus fallback then appears beside it in background windows.
      let nativeIndicator = candidate.closest('[data-hover-card-open-immediately]') || candidate;
      if (button?.contains(nativeIndicator)) {
        let directChild = nativeIndicator;
        while (directChild.parentElement && directChild.parentElement !== button) {
          directChild = directChild.parentElement;
        }
        if (
          directChild.parentElement === button
          && !directChild.querySelector?.('[data-thread-title], [data-thread-title-trigger]')
        ) {
          nativeIndicator = directChild;
        }
      }
      if (nativeIndicator !== row && nativeIndicator !== button) nativeIndicator.remove();
    }
  }

  function applySyntheticThreadIndent(row) {
    const button = row?.querySelector('[role="button"]');
    if (!button) return;

    // Recents use a fixed inset independent of native project-thread rows;
    // the preload indicator remains a top-layer overlay in the leading gutter.
    // A project-open template can carry its nested-row inset on an outer
    // wrapper rather than on the button, so normalize every inherited
    // left-indent class in the synthetic row before applying our own value.
    for (const element of [row, ...Array.from(row.querySelectorAll('*'))]) {
      if (element === button) continue;
      element.classList.remove('pl-2', 'pl-6');
      if (element.style.paddingLeft !== '0px') {
        element.style.paddingLeft = '0px';
      }
    }
    for (let ancestor = row.parentElement;
      ancestor
      && !ancestor.hasAttribute(SYNTHETIC_LIST_ATTR)
      && !ancestor.hasAttribute(SYNTHETIC_SECTION_ATTR);
      ancestor = ancestor.parentElement) {
      ancestor.classList.remove('pl-2', 'pl-6');
      if (ancestor.style.paddingLeft !== '0px') {
        ancestor.style.paddingLeft = '0px';
      }
    }

    // Project-thread templates also include an empty leading icon slot. It
    // adds a 16px slot plus the flex gap before the title, so remove that
    // native-only slot from Recents clones.
    const titleElement = row.querySelector('[data-thread-title]');
    const titleHost = titleElement?.parentElement;
    const titleRow = titleHost?.parentElement;
    if (titleElement) {
      // Keep the row wrapper's flex direction untouched. Hebrew/mixed titles
      // stay RTL so a following English project suffix lands at visual
      // left/end, while English-only titles keep their native LTR direction.
      const hasRtlTitleText = /[\u0590-\u05FF\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]/.test(titleElement.textContent || '');
      titleElement.style.direction = hasRtlTitleText ? 'rtl' : 'ltr';
      titleElement.style.textAlign = hasRtlTitleText ? 'right' : 'left';
      titleElement.style.unicodeBidi = hasRtlTitleText ? 'plaintext' : 'isolate';
      if (titleHost) {
        titleHost.style.paddingLeft = '24px';
        titleHost.style.paddingRight = '24px';
      }
    }
    for (const element of Array.from(titleRow?.children || [])) {
      if (
        element !== titleHost
        && element.classList.contains('w-4')
        && element.classList.contains('shrink-0')
      ) {
        element.remove();
      }
    }

    if (!button.classList.contains('pl-2')) button.classList.add('pl-2');
    button.style.paddingLeft = '8px';
    button.style.paddingRight = '4px';
  }

  function createSyntheticThreadRow(label, updatedMs, templateRow) {
    if (templateRow) {
      const row = templateRow.cloneNode(true);
      sanitizeSyntheticThreadTemplate(row);
      applySyntheticThreadIndent(row);
      row.removeAttribute('data-app-action-sidebar-thread-id');
      row.removeAttribute('data-app-action-sidebar-project-id');
      row.removeAttribute('aria-current');
      row.removeAttribute('aria-selected');
      row.setAttribute(SYNTHETIC_ROW_ATTR, 'threads');
      row.setAttribute(THREAD_UPDATED_ATTR, String(updatedMs || 0));
      for (const selected of Array.from(row.querySelectorAll('[aria-current], [aria-selected]'))) {
        selected.removeAttribute('aria-current');
        selected.removeAttribute('aria-selected');
      }
      setThreadLabel(row, label, stripThreadTimestampSuffix(label), updatedMs);
      return row;
    }

    const row = document.createElement('div');
    row.setAttribute('role', 'listitem');
    row.setAttribute(SYNTHETIC_ROW_ATTR, 'threads');
    row.setAttribute(THREAD_UPDATED_ATTR, String(updatedMs || 0));
    row.className = 'after:block after:h-px after:content-[\'\'] last:after:hidden';

    const button = document.createElement('div');
    button.setAttribute('role', 'button');
    button.setAttribute('tabindex', '0');
    button.setAttribute('aria-roledescription', 'sortable');
    button.className = 'group relative h-[var(--height-token-row)] cursor-interaction rounded-[var(--radius-token-row)] py-row-y text-sm hover:bg-token-list-hover-background focus-visible:outline focus-visible:outline-offset-[-2px] pr-1 pl-[var(--padding-row-cell-x,var(--padding-row-x))]';

    const outer = document.createElement('div');
    outer.className = 'flex h-full w-full items-center text-sm leading-4';

    const inner = document.createElement('div');
    inner.className = 'flex min-w-0 flex-1 self-stretch items-center gap-2 text-base leading-5 text-token-foreground';

    const title = document.createElement('span');
    title.setAttribute('data-thread-title', 'true');
    title.className = 'min-w-0 select-none text-fade-truncate flex-1 text-token-foreground';
    const isTaskLabel = /\s\(task\)$/.test(normalizeText(label));
    title.textContent = isTaskLabel ? normalizeText(label).replace(/\s+\(task\)$/, '') : label;

    inner.appendChild(title);
    if (isTaskLabel) {
      const taskMarker = document.createElement('span');
      taskMarker.setAttribute(THREAD_PROJECT_MARKER_ATTR, 'true');
      taskMarker.className = 'whitespace-nowrap';
      taskMarker.textContent = '(task)';
      taskMarker.style.direction = 'ltr';
      taskMarker.style.unicodeBidi = 'isolate';
      taskMarker.style.whiteSpace = 'nowrap';
      title.appendChild(document.createTextNode(' '));
      title.appendChild(taskMarker);
    }
    outer.appendChild(inner);
    button.appendChild(outer);
    row.appendChild(button);
    row.setAttribute(THREAD_BASE_LABEL_ATTR, stripThreadTimestampSuffix(label));
    row.setAttribute(THREAD_TIMESTAMP_ATTR, formatThreadModifiedTime(updatedMs) || '');
    return row;
  }

  function syncSyntheticThreadTreeLayout(row, entry) {
    if (!row) return;
    const action = Array.from(row.querySelectorAll('[role="button"]'))
      .find((candidate) => !candidate.hasAttribute(THREAD_CHILDREN_TOGGLE_ATTR));
    const depth = Math.max(0, Math.min(12, Number(entry?.depth) || 0));
    const childCount = Math.max(0, Number(entry?.childCount) || 0);
    const needsTreeLayout = depth > 0 || childCount > 0;
    let indent = row.querySelector('[' + THREAD_TREE_INDENT_ATTR + ']');
    let slot = row.querySelector('[' + THREAD_TREE_SLOT_ATTR + ']');

    if (!needsTreeLayout || !action?.parentElement) {
      indent?.remove();
      slot?.remove();
      const previous = threadTreeLayoutStyleCache.get(row);
      if (previous) {
        previous.container.style.display = previous.containerDisplay;
        previous.container.style.alignItems = previous.containerAlignItems;
        previous.container.style.minWidth = previous.containerMinWidth;
        previous.container.style.width = previous.containerWidth;
        previous.container.style.position = previous.containerPosition;
        previous.action.style.flex = previous.actionFlex;
        previous.action.style.minWidth = previous.actionMinWidth;
        threadTreeLayoutStyleCache.delete(row);
      }
      row.removeAttribute(THREAD_TREE_LAYOUT_ATTR);
      return;
    }

    const container = action.parentElement;
    if (!threadTreeLayoutStyleCache.has(row)) {
      threadTreeLayoutStyleCache.set(row, {
        container,
        containerDisplay: container.style.display,
        containerAlignItems: container.style.alignItems,
        containerMinWidth: container.style.minWidth,
        containerWidth: container.style.width,
        containerPosition: container.style.position,
        action,
        actionFlex: action.style.flex,
        actionMinWidth: action.style.minWidth
      });
    }
    row.setAttribute(THREAD_TREE_LAYOUT_ATTR, 'true');
    container.style.display = 'flex';
    container.style.alignItems = 'center';
    container.style.minWidth = '0';
    container.style.width = '100%';
    container.style.position = 'relative';
    action.style.flex = '1 1 0%';
    action.style.minWidth = '0';

    if (depth > 0) {
      if (!indent) {
        indent = row.ownerDocument.createElement('span');
        indent.setAttribute(THREAD_TREE_INDENT_ATTR, 'true');
        indent.setAttribute('aria-hidden', 'true');
      }
      const indentWidth = String(depth * 12) + 'px';
      indent.style.flex = '0 0 ' + indentWidth;
      indent.style.width = indentWidth;
      container.insertBefore(indent, action);
    } else {
      indent?.remove();
    }

    if (childCount > 0 || depth > 0) {
      if (!slot) {
        slot = row.ownerDocument.createElement('span');
        slot.setAttribute(THREAD_TREE_SLOT_ATTR, 'true');
      }
      const markerOffset = String(depth * 12) + 'px';
      slot.style.cssText = 'display:flex;position:absolute;left:' + markerOffset + ';top:50%;transform:translateY(-50%);z-index:1;width:16px;height:24px;align-items:center;justify-content:center;';
      let control = slot.querySelector('[' + THREAD_CHILDREN_TOGGLE_ATTR + ']');
      if (childCount > 0) {
        if (!control) {
          slot.textContent = '';
          control = row.ownerDocument.createElement('button');
          control.type = 'button';
          control.setAttribute(THREAD_CHILDREN_TOGGLE_ATTR, 'true');
          control.className = 'flex size-4 shrink-0 items-center justify-center rounded hover:bg-token-list-hover-background focus-visible:outline focus-visible:outline-2 focus-visible:outline-ring';
          control.style.cssText = 'display:flex;flex:0 0 16px;width:16px;height:16px;align-items:center;justify-content:center;padding:0;border:0;border-radius:4px;background:transparent;color:inherit;font-size:14px;line-height:1;cursor:pointer;';
          slot.appendChild(control);
        }
        const expanded = entry?.childrenExpanded === true;
        const noun = childCount === 1 ? 'child thread' : 'child threads';
        const label = (expanded ? 'Collapse ' : 'Expand ') + childCount + ' ' + noun;
        // Escape Unicode in the PowerShell payload source so legacy Windows
        // PowerShell code-page decoding cannot turn these glyphs into mojibake.
        control.textContent = expanded ? '\u2304' : '\u203A';
        control.setAttribute('aria-label', label);
        control.setAttribute('aria-expanded', expanded ? 'true' : 'false');
        control.title = label;
        slot.style.pointerEvents = 'auto';
        slot.removeAttribute('aria-hidden');
      } else {
        control?.remove();
        slot.textContent = '\u2022';
        slot.style.fontSize = '12px';
        slot.style.lineHeight = '1';
        slot.style.pointerEvents = 'none';
        slot.setAttribute('aria-hidden', 'true');
      }
      container.insertBefore(slot, action);
    } else {
      slot?.remove();
    }
  }

  function syncSyntheticThreadRows(listElement, threadRows) {
    if (!listElement) return;

    const nativeRowsByThreadId = getNativeThreadRowsByThreadId();
    const catalog = getLiveSidebarCatalog();

    const existingRows = new Map();
    for (const row of getSidebarRows(listElement)) {
      const threadId = normalizeThreadId(getThreadIdForRow(row) || row.getAttribute('data-codex-plus-thread-id'));
      if (threadId) {
        existingRows.set(threadId, row);
      }
    }

    const orderedRows = [];
    for (const entry of threadRows) {
      const threadId = normalizeThreadId(entry.row.getAttribute('data-codex-plus-thread-id'));
      let row = threadId ? existingRows.get(threadId) : null;
      if (!row) {
        row = entry.row;
      } else {
        const nextLabel = entry.label || getThreadTitleForRow(entry.row);
        setThreadLabel(row, nextLabel, stripThreadTimestampSuffix(nextLabel), entry.timestampMs);
        row.setAttribute(THREAD_UPDATED_ATTR, String(entry.timestampMs || 0));
        row.setAttribute(SYNTHETIC_ROW_ATTR, 'threads');
      }
      if (threadId) {
        row.setAttribute('data-app-action-sidebar-thread-id', threadId);
      }
      const parentThreadId = normalizeThreadRelationId(entry.parentThreadId);
      if (parentThreadId) {
        row.setAttribute(THREAD_PARENT_ATTR, parentThreadId);
      } else {
        row.removeAttribute(THREAD_PARENT_ATTR);
      }
      row.setAttribute(THREAD_TREE_ROOT_ATTR, normalizeThreadId(entry.rootId) || threadId);
      row.setAttribute(THREAD_TREE_DEPTH_ATTR, String(Math.max(0, Number(entry.depth) || 0)));
      row.setAttribute(THREAD_CHILD_COUNT_ATTR, String(Math.max(0, Number(entry.childCount) || 0)));
      row.setAttribute(THREAD_CHILDREN_EXPANDED_ATTR, entry.childrenExpanded ? 'true' : 'false');
      syncSyntheticThreadTreeLayout(row, entry);
      applySyntheticThreadIndent(row);
      removeSyntheticNativeStatusIcons(row);
      removeSyntheticThreadActions(row);
      syncThreadUnreadIndicator(
        row,
        nativeRowsByThreadId.get(threadId) || null,
        getLiveThreadRecordById(catalog, threadId),
        entry.unread,
        entry.unreadKnown
      );
      syncThreadNeedsInputIndicator(
        row,
        nativeRowsByThreadId.get(threadId) || null,
        getLiveThreadRecordById(catalog, threadId),
        entry.needsInput,
        entry.status,
        entry.waitingForReview
      );
      positionNativeThreadStatusSlot(row);
      wireSyntheticThreadRow(row, entry.row.getAttribute(SOURCE_LIST_ATTR) || 'Tasks', entry.row.getAttribute(SOURCE_TEXT_ATTR) || getThreadTitleForRow(entry.row));
      orderedRows.push(row);
      if (threadId) {
        existingRows.delete(threadId);
      }
    }

    for (const row of existingRows.values()) {
      row.remove();
    }

    const currentRows = getSidebarRows(listElement);
    const sameOrder = currentRows.length === orderedRows.length && currentRows.every((row, index) => row === orderedRows[index]);
    if (!sameOrder) {
      listElement.replaceChildren(...orderedRows);
    }
  }

  function getRecentThreadParentMap(records) {
    const recordsById = new Map();
    for (const record of records?.values?.() || []) {
      const id = normalizeThreadId(record?.id);
      if (!id) continue;
      const existing = recordsById.get(id) || { id, createdThreadIds: [] };
      const createdThreadIds = new Set([
        ...(Array.isArray(existing.createdThreadIds) ? existing.createdThreadIds : []),
        ...(Array.isArray(record.createdThreadIds) ? record.createdThreadIds : [])
      ].map(normalizeThreadRelationId).filter(Boolean));
      recordsById.set(id, {
        ...existing,
        ...record,
        id,
        parentThreadId: normalizeThreadRelationId(record.parentThreadId) || existing.parentThreadId || '',
        createdThreadIds: Array.from(createdThreadIds)
      });
    }

    const parentByChildId = new Map();
    for (const record of recordsById.values()) {
      const parentId = normalizeThreadRelationId(record.parentThreadId);
      if (parentId && parentId !== record.id) {
        parentByChildId.set(record.id, parentId);
      }
    }
    for (const record of recordsById.values()) {
      for (const childId of record.createdThreadIds || []) {
        const normalizedChildId = normalizeThreadRelationId(childId);
        if (
          normalizedChildId
          && normalizedChildId !== record.id
          && recordsById.has(normalizedChildId)
          && !parentByChildId.has(normalizedChildId)
        ) {
          parentByChildId.set(normalizedChildId, record.id);
        }
      }
    }
    return parentByChildId;
  }

  function readCollapsedRecentThreadIds() {
    try {
      const parsed = JSON.parse(window.localStorage.getItem(THREAD_CHILDREN_COLLAPSED_STORAGE_KEY) || '[]');
      return new Set((Array.isArray(parsed) ? parsed : []).map(normalizeThreadRelationId).filter(Boolean));
    } catch {
      return new Set();
    }
  }

  function saveCollapsedRecentThreadIds(threadIds) {
    try {
      window.localStorage.setItem(
        THREAD_CHILDREN_COLLAPSED_STORAGE_KEY,
        JSON.stringify(Array.from(threadIds).map(normalizeThreadRelationId).filter(Boolean).sort())
      );
    } catch {
    }
  }

  function toggleRecentThreadChildren(row) {
    const threadId = normalizeThreadRelationId(
      row?.getAttribute('data-codex-plus-thread-id') || getThreadIdForRow(row)
    );
    if (!threadId) return;
    const collapsedThreadIds = readCollapsedRecentThreadIds();
    if (collapsedThreadIds.has(threadId)) {
      collapsedThreadIds.delete(threadId);
    } else {
      collapsedThreadIds.add(threadId);
    }
    saveCollapsedRecentThreadIds(collapsedThreadIds);
    requestSidebarRefresh();
  }

  function flattenRecentThreadEntries(entries, collapsedThreadIds) {
    const entriesById = new Map();
    for (const entry of entries || []) {
      const id = normalizeThreadId(entry?.id);
      if (id && !entriesById.has(id)) entriesById.set(id, entry);
    }

    const parentById = new Map();
    for (const entry of entriesById.values()) {
      const id = normalizeThreadId(entry.id);
      const parentId = normalizeThreadId(entry.parentThreadId);
      if (parentId && parentId !== id && entriesById.has(parentId)) {
        parentById.set(id, parentId);
      }
    }

    // Break malformed/cyclic metadata deterministically so one bad link cannot
    // hide an entire Recents branch.
    for (const [id, initialParentId] of Array.from(parentById.entries())) {
      const seen = new Set([id]);
      let currentId = initialParentId;
      while (currentId && parentById.has(currentId)) {
        if (seen.has(currentId)) {
          parentById.delete(id);
          break;
        }
        seen.add(currentId);
        currentId = parentById.get(currentId);
      }
    }

    const childrenById = new Map();
    for (const [childId, parentId] of parentById.entries()) {
      const children = childrenById.get(parentId) || [];
      children.push(entriesById.get(childId));
      childrenById.set(parentId, children);
    }
    const compareRecentEntries = (left, right) => {
      return Number(right.lastModifiedMs || 0) - Number(left.lastModifiedMs || 0)
        || String(left.title || '').localeCompare(String(right.title || ''));
    };
    for (const children of childrenById.values()) children.sort(compareRecentEntries);

    const subtreeTimestampCache = new Map();
    const getSubtreeTimestamp = (entry, path = new Set()) => {
      const id = normalizeThreadId(entry?.id);
      if (!id || path.has(id)) return Number(entry?.lastModifiedMs || 0);
      if (subtreeTimestampCache.has(id)) return subtreeTimestampCache.get(id);
      const nextPath = new Set(path);
      nextPath.add(id);
      let latest = Number(entry.lastModifiedMs || 0);
      for (const child of childrenById.get(id) || []) {
        latest = Math.max(latest, getSubtreeTimestamp(child, nextPath));
      }
      subtreeTimestampCache.set(id, latest);
      return latest;
    };

    const roots = Array.from(entriesById.values())
      .filter((entry) => !parentById.has(normalizeThreadId(entry.id)))
      .sort((left, right) => getSubtreeTimestamp(right) - getSubtreeTimestamp(left) || compareRecentEntries(left, right));
    const flattened = [];
    const visited = new Set();
    const markDescendantsVisited = (parentId) => {
      const pending = [...(childrenById.get(parentId) || [])];
      while (pending.length > 0) {
        const descendant = pending.pop();
        const descendantId = normalizeThreadId(descendant?.id);
        if (!descendantId || visited.has(descendantId)) continue;
        visited.add(descendantId);
        pending.push(...(childrenById.get(descendantId) || []));
      }
    };
    const visit = (entry, depth, rootId) => {
      const id = normalizeThreadId(entry?.id);
      if (!id || visited.has(id)) return;
      visited.add(id);
      const children = childrenById.get(id) || [];
      const collapsed = children.length > 0 && collapsedThreadIds?.has(id);
      flattened.push({
        ...entry,
        parentThreadId: parentById.get(id) || '',
        depth,
        rootId,
        childCount: children.length,
        childrenExpanded: children.length > 0 && !collapsed
      });
      // Descendants of a collapsed branch are intentionally omitted. Mark
      // them visited too, or the fallback pass below will incorrectly add
      // them back as separate Recents roots.
      if (collapsed) {
        markDescendantsVisited(id);
        return;
      }
      for (const child of children) visit(child, depth + 1, rootId);
    };

    for (const root of roots) visit(root, 0, normalizeThreadId(root.id));
    for (const entry of Array.from(entriesById.values()).sort(compareRecentEntries)) {
      if (!visited.has(normalizeThreadId(entry.id))) {
        visit(entry, 0, normalizeThreadId(entry.id));
      }
    }
    return flattened;
  }

  function getNativeRecentThreadEntries(catalog) {
    const nativeRecentsShell = getNativeRecentsSectionShell(document);
    const nativeRecentsList = nativeRecentsShell?.querySelector('[role="list"]') || null;
    const candidateRows = [];
    const seenCandidateRows = new Set();
    for (const candidateRow of [
      ...(nativeRecentsList ? getSidebarRows(nativeRecentsList) : []),
      ...getNativeThreadRows()
    ]) {
      if (!candidateRow || seenCandidateRows.has(candidateRow)) continue;
      seenCandidateRows.add(candidateRow);
      candidateRows.push(candidateRow);
    }
    if (candidateRows.length === 0) return [];

    const projectTitleMap = getProjectTitleMap();
    const nativeThreadTitleMap = getNativeThreadTitleMap();
    const nativeThreadRowsByThreadId = getNativeThreadRowsByThreadId();
    const nativePinnedThreadIds = getNativePinnedThreadIds();
    const entriesByThreadId = new Map();
    const projectGroupByThreadId = new Map();
    const projectGroups = getLiveProjectCatalogGroups();
    for (const group of projectGroups) {
      for (const threadKey of Array.isArray(group?.threadKeys) ? group.threadKeys : []) {
        const threadId = normalizeThreadId(threadKey);
        if (threadId && !projectGroupByThreadId.has(threadId)) {
          projectGroupByThreadId.set(threadId, group);
        }
      }
    }

    for (const row of candidateRows) {
      const id = normalizeThreadId(getThreadIdForRow(row));
      if (!id || nativePinnedThreadIds.has(id)) continue;

      const nativeRow = nativeThreadRowsByThreadId.get(id) || row;
      const nativeProjectRow = nativeRow?.closest?.('[data-app-action-sidebar-project-row]') || null;
      const nativeProjectListLabel = normalizeText(
        nativeRow?.closest?.('[role="list"]')?.getAttribute('aria-label')
      );
      const nativeProjectTitleFromList = nativeProjectListLabel.match(/^(?:Scheduled tasks|Chats) in (.+)$/)?.[1] || '';
      const nativeProjectId = normalizeText(getProjectIdForRow(nativeProjectRow));

      const reactInfo = getReactThreadSummaryForRow(row);
      const summary = reactInfo?.summary || null;
      const liveRecord = getLiveThreadRecordById(catalog, id);
      const projectGroup = projectGroupByThreadId.get(id) || null;
      const cwd = normalizeProjectId(liveRecord?.cwd || summary?.cwd || reactInfo?.displayCwd);
      const hasNativeProjectMembership = Boolean(nativeProjectRow || nativeProjectTitleFromList);
      const worktreeProject = projectGroup || hasNativeProjectMembership
        ? null
        : (!reactInfo?.projectId && reactInfo?.isProjectless !== true ? getManagedWorktreeProject(cwd, projectTitleMap) : null);
      const nativeProjectIdFromList = nativeProjectTitleFromList
        ? Array.from(projectTitleMap.entries()).find(([, title]) => (
          normalizeText(title).toLowerCase() === nativeProjectTitleFromList.toLowerCase()
        ))?.[0] || ''
        : '';
      const projectId = normalizeText(
        projectGroup?.projectId
        || nativeProjectId
        || nativeProjectIdFromList
        || reactInfo?.projectId
        || summary?.projectId
        || summary?.project?.id
        || worktreeProject?.id
      );
      const nativeProjectTitle = normalizeText(
        getProjectLabelForRow(nativeProjectRow)
        || nativeProjectTitleFromList
        || getProjectTitleForThreadRow(nativeRow)
        || projectTitleMap.get(normalizeProjectId(nativeProjectId))
      );
      const projectTitle = normalizeText(
        getProjectTitleFromGroup(projectGroup)
        || nativeProjectTitle
        || reactInfo?.projectTitle
        || summary?.projectName
        || summary?.project?.name
        || projectTitleMap.get(projectId)
        || projectTitleMap.get(cwd)
        || getProjectTitleForPath(cwd, projectTitleMap)
        || worktreeProject?.title
      );

      const title = normalizeText(
        liveRecord?.title
        || nativeThreadTitleMap.get(id)
        || summary?.title
        || getThreadBaseLabel(row)
        || getThreadTitleForRow(row)
      );
      if (!title) continue;

      const isExplicitTask = Boolean(
        reactInfo?.isTask === true
        || summary?.isTask === true
        || liveRecord?.kind === 'task'
        || row.getAttribute(THREAD_KIND_ATTR) === 'task'
        || isPlaceholderTaskTitle(title)
      );
      const hasProject = Boolean(
        projectGroup
        || hasNativeProjectMembership
        || worktreeProject
        || projectTitle
        || (projectId && !reactInfo?.isProjectless)
      );
      const kind = hasProject ? 'project' : (isExplicitTask ? 'task' : 'thread');
      if (
        projectWindowContext
        && (
          kind !== 'project'
          || ![
            projectId,
            cwd,
            projectTitle
          ].some((value) => normalizeProjectId(value) === normalizeProjectId(projectWindowContext.id)
            || normalizeText(value).toLowerCase() === normalizeText(projectWindowContext.name).toLowerCase())
        )
      ) continue;

      const summaryRecencyMs = toTimestampMs(summary?.recencyAt);
      const lastModifiedMs = Math.max(
        liveRecord ? getLiveThreadTimestampMs(liveRecord, catalog) : 0,
        summaryRecencyMs,
        toTimestampMs(summary?.updatedAt),
        toTimestampMs(reactInfo?.latestTimestampMs),
        parseThreadTimestampMs(id)
      );
      if (lastModifiedMs <= 0) continue;

      const attentionState = catalog?.state?.threadAttentionStateByKey?.get?.(liveRecord?.key);
      const nativeUnread = getNativeThreadUnreadState(row);
      const liveUnreadKnown = liveRecord?.unreadStateKnown === true;
      const summaryUnreadKnown = typeof summary?.hasUnreadTurn === 'boolean';
      const unread = attentionState !== undefined
        ? attentionState === 'unread'
        : liveUnreadKnown
          ? Boolean(liveRecord?.hasUnreadTurn || Number(liveRecord?.unreadCount || 0) > 0)
          : summaryUnreadKnown
            ? summary.hasUnreadTurn
            : nativeUnread === true;
      const unreadKnown = attentionState !== undefined
        || liveUnreadKnown
        || summaryUnreadKnown
        || nativeUnread !== null;
      const status = getAuthoritativeThreadStatus(
        liveRecord?.threadRuntimeStatus,
        getReactThreadStatusState(row),
        summary?.threadRuntimeStatus || summary?.status || null
      );
      const entry = {
        id,
        title,
        displayTitle: title,
        cwd,
        projectTitle,
        projectId,
        branch: normalizeText(
          liveRecord?.branch
          || liveRecord?.branchName
          || liveRecord?.gitBranch
          || liveRecord?.gitInfo?.branch
          || summary?.gitInfo?.branch
          || projectGroup?.branch
          || projectGroup?.branchName
        ),
        parentThreadId: normalizeThreadRelationId(
          liveRecord?.parentThreadId
          || summary?.parentThreadId
          || summary?.forkedFromId
        ),
        status,
        needsInput: hasThreadStatusType(status)
          ? isNeedsInputStatus(status)
          : hasNeedsInputMarker(row),
        waitingForReview: isWaitingForReviewStatus(status),
        unread,
        unreadKnown,
        kind,
        lastModifiedMs,
        sourceListLabel: kind === 'project' ? ('Scheduled tasks in ' + projectTitle) : 'Tasks',
        sourceRowText: title
      };
      const existing = entriesByThreadId.get(id);
      if (
        !existing
        || (kind === 'project' && existing.kind !== 'project')
        || (kind === existing.kind && lastModifiedMs > existing.lastModifiedMs)
      ) {
        entriesByThreadId.set(id, entry);
      }
    }

    return Array.from(entriesByThreadId.values())
      .sort((left, right) => right.lastModifiedMs - left.lastModifiedMs);
  }

  function getBoundSidebarValue(scope, key) {
    for (const [family, members] of scope?.node?.familyBindings?.entries?.() || []) {
      if (!members?.has?.(key)) continue;
      try {
        const value = scope.get(family, key) ?? members.get(key)?.value?.value$?.get?.();
        if (value && typeof value === 'object' && !('status' in value)) return value;
      } catch {
      }
    }
    return null;
  }

  function getThreadListManagers(scope) {
    if (threadListScope === scope && threadListManager) return threadListManager;
    const managers = [];
    for (const [family, members] of scope?.node?.familyBindings?.entries?.() || []) {
      for (const hostId of ['local', 'durable']) {
        if (!members?.has?.(hostId)) continue;
        try {
          const manager = scope.get(family, hostId);
          if (typeof manager?.sendRequest !== 'function'
            || typeof manager?.supportsPaginatedThreadHistory !== 'function'
            || manager.supportsPaginatedThreadHistory() !== true) continue;
          if (!managers.some((entry) => entry.hostId === hostId)) managers.push({ hostId, manager });
        } catch {
        }
      }
      if (managers.length === 2) break;
    }
    threadListScope = scope;
    threadListManager = managers.length ? managers : null;
    return managers;
  }

  let localThreadIds = null;

  function filterPinnedThreads() {
    const pinned = document.querySelector('[data-app-action-sidebar-section-heading="Pinned"]');
    if (!pinned) return;
    for (const row of pinned.querySelectorAll('[data-pinned-content-tab-drop-key]')) {
      const key = row.getAttribute('data-pinned-content-tab-drop-key');
      const localId = key.match(/^codex:thread:local:(.+)$/)?.[1];
      const id = localId && normalizeThreadId(getThreadIdForRow(row) || localId);
      row.toggleAttribute('data-codex-plus-local-pin', Boolean(id && localThreadIds?.has(id)));
    }
  }

  function requestThreadListSnapshot() {
    const now = Date.now();
    if (threadListRequest || now - threadListUpdatedAt < THREAD_LIST_REFRESH_MS
      || now - threadListLastAttemptAt < THREAD_LIST_RETRY_MS) return;
    const scope = getAppScopeFromSidebar();
    if (!scope) return;
    const managers = getThreadListManagers(scope);
    if (!managers.length) return;
    threadListLastAttemptAt = now;

    const readHost = async ({ hostId, manager }) => {
      const records = new Map();
      const seenCursors = new Set();
      let cursor = '';
      for (let page = 0; page < 200; page++) {
        const params = cursor ? { limit: THREAD_LIST_PAGE_SIZE, cursor } : { limit: THREAD_LIST_PAGE_SIZE };
        const response = await manager.sendRequest('thread/list', params, { timeoutMs: 20000 });
        if (!Array.isArray(response?.data)) throw new Error('Invalid thread/list response');
        for (const thread of response.data) {
          const id = normalizeThreadId(thread?.id);
          if (id) records.set(id, { ...thread, hostId });
        }
        const nextCursor = normalizeText(response.nextCursor);
        if (!nextCursor) {
          if (hostId === 'local') localThreadIds = new Set(records.keys());
          break;
        }
        if (seenCursors.has(nextCursor)) break;
        seenCursors.add(nextCursor);
        cursor = nextCursor;
      }
      return records;
    };
    const publishHost = async (entry) => {
      const records = await readHost(entry);
      const next = new Map(Array.from(threadListSnapshot.entries())
        .filter(([, thread]) => thread.hostId !== entry.hostId));
      for (const [id, thread] of records) {
        const previous = next.get(id);
        if (!previous || toTimestampMs(thread.updatedAt) >= toTimestampMs(previous.updatedAt)) {
          next.set(id, thread);
        }
      }
      threadListSnapshot = next;
      threadListUpdatedAt = Date.now();
      requestSidebarRefresh();
    };
    threadListRequest = Promise.allSettled(managers.map(publishHost)).finally(() => {
      threadListRequest = null;
    });
  }

  function getAppServerRecentThreadEntries() {
    if (threadListSnapshot.size === 0) return [];
    const scope = getAppScopeFromSidebar();
    const assignments = getBoundSidebarValue(scope, 'thread-project-assignments') || {};
    const localProjects = getBoundSidebarValue(scope, 'local-projects') || {};
    const remoteProjects = getBoundSidebarValue(scope, 'remote-projects') || {};
    const projectTitleMap = getProjectTitleMap();
    const entries = [];
    for (const thread of threadListSnapshot.values()) {
      const id = normalizeThreadId(thread.id);
      const title = normalizeText(thread.name || thread.preview);
      const status = thread.threadRuntimeStatus || thread.status || null;
      const lastModifiedMs = Math.max(
        toTimestampMs(thread.updatedAt),
        toTimestampMs(thread.recencyAt),
        toTimestampMs(thread.createdAt)
      );
      if (!id || !title || lastModifiedMs <= 0 || thread.archived === true) continue;
      const projectId = normalizeText(assignments[id]?.projectId || thread.projectId);
      const projectKey = normalizeProjectId(projectId);
      const projectTitle = normalizeText(
        localProjects[projectId]?.name
        || remoteProjects[projectId]?.name
        || projectTitleMap.get(projectKey)
      );
      if (projectWindowContext && projectKey !== normalizeProjectId(projectWindowContext.id)) continue;
      const kind = projectId ? 'project' : 'task';
      entries.push({
        id,
        title,
        displayTitle: title,
        cwd: normalizeProjectId(thread.cwd),
        projectId,
        projectTitle,
        branch: normalizeText(thread.gitInfo?.branch),
        parentThreadId: normalizeThreadRelationId(thread.parentThreadId || thread.forkedFromId),
        status,
        needsInput: isNeedsInputStatus(status),
        waitingForReview: isWaitingForReviewStatus(status),
        unread: Boolean(thread.extra?.hasUnreadTurn),
        unreadKnown: typeof thread.extra?.hasUnreadTurn === 'boolean',
        kind,
        lastModifiedMs,
        sourceListLabel: kind === 'project' ? ('Scheduled tasks in ' + projectTitle) : 'Tasks',
        sourceRowText: title
      });
    }
    return entries;
  }

  function reconcileActiveClientThreadAlias(entriesByThreadId) {
    clientThreadIdAliases = new Map();
    const activeThreadId = normalizeThreadId(getActiveThreadId());
    const activeEntry = activeThreadId ? entriesByThreadId.get(activeThreadId) : null;
    if (!activeEntry) return;

    const activeTitle = normalizeText(activeEntry.title).toLowerCase();
    const activeCwd = normalizeProjectId(activeEntry.cwd);
    if (!activeTitle) return;

    // A new task can briefly exist under a client-only id while its persisted
    // thread/list row already has the same title. When the route identifies
    // that persisted row and the client-only row is the sole matching active
    // alias, keep one Recents row and transfer its working state to the
    // persisted id. Do not merge similarly named inactive or ambiguous tasks.
    const activeWorkingIds = getWorkingThreadIds();
    const aliases = Array.from(entriesByThreadId.values()).filter((entry) => {
      const clientThreadId = normalizeThreadId(entry?.id);
      if (!clientThreadId.startsWith('client-new-thread:')
        || clientThreadId === activeThreadId
        || !activeWorkingIds.has(clientThreadId)
        || normalizeText(entry.title).toLowerCase() !== activeTitle) return false;
      const clientCwd = normalizeProjectId(entry.cwd);
      return !activeCwd || !clientCwd || activeCwd === clientCwd;
    });
    if (aliases.length !== 1) return;

    const clientThreadId = normalizeThreadId(aliases[0].id);
    entriesByThreadId.delete(clientThreadId);
    clientThreadIdAliases.set(clientThreadId, activeThreadId);
  }

  function getRecentThreadEntries() {
    return getReconciliationValue('recentThreadEntries', () => {
    requestThreadListSnapshot();
    const catalog = getLiveSidebarCatalog();
    const nativeRecentEntries = getNativeRecentThreadEntries(catalog);
    const appServerEntries = getAppServerRecentThreadEntries();
    if (!catalog) {
      const pinned = getNativePinnedThreadIds();
      const byId = new Map(appServerEntries.filter((entry) => !pinned.has(entry.id)).map((entry) => [entry.id, entry]));
      for (const entry of nativeRecentEntries) {
        const previous = byId.get(entry.id);
        byId.set(entry.id, previous ? {
          ...previous,
          ...entry,
          status: entry.status || previous.status || null,
          needsInput: hasThreadStatusType(entry.status || previous.status)
            ? isNeedsInputStatus(entry.status || previous.status)
            : Boolean(previous.needsInput || entry.needsInput),
          waitingForReview: hasThreadStatusType(entry.status || previous.status)
            ? isWaitingForReviewStatus(entry.status || previous.status)
            : Boolean(previous.waitingForReview || entry.waitingForReview),
          unread: entry.unreadKnown ? entry.unread : previous.unread,
          unreadKnown: entry.unreadKnown || previous.unreadKnown,
          projectId: previous.projectId || entry.projectId,
          projectTitle: previous.projectTitle || entry.projectTitle,
          lastModifiedMs: previous.lastModifiedMs
        } : entry);
      }
      reconcileActiveClientThreadAlias(byId);
      const entries = Array.from(byId.values()).sort((left, right) => right.lastModifiedMs - left.lastModifiedMs);
      cachedTaskbarUnreadThreadIds = new Set(
        entries
          .filter((entry) => entry?.unread === true)
          .map((entry) => normalizeThreadId(entry.id))
          .filter(Boolean)
      );
      scheduleCodexTaskbarBadgeUpdate();
      return entries;
    }

    const parentThreadIdByChildId = getRecentThreadParentMap(catalog.records);
    const projectTitleMap = getProjectTitleMap();
    const nativeThreadTitleMap = getNativeThreadTitleMap();
    const nativeThreadRowsByThreadId = getNativeThreadRowsByThreadId();
    const nativePinnedThreadIds = getNativePinnedThreadIds();
    const suppressedArchivedThreadIds = getSuppressedArchivedThreadIds(catalog);
    const projectGroupByThreadId = new Map();
    const projectGroups = getLiveProjectCatalogGroups();
    for (const group of projectGroups) {
      for (const threadKey of Array.isArray(group?.threadKeys) ? group.threadKeys : []) {
        const threadId = normalizeThreadId(threadKey);
        if (threadId && !projectGroupByThreadId.has(threadId)) {
          projectGroupByThreadId.set(threadId, group);
        }
      }
    }
    const entriesByThreadId = new Map(appServerEntries.map((entry) => [entry.id, entry]));

    for (const threadKey of catalog.threadKeys) {
      const record = catalog.records.get(threadKey);
      if (!record) continue;

      const cwd = normalizeProjectId(record.cwd);
      const id = normalizeThreadId(record.id);
      const nativeRow = nativeThreadRowsByThreadId.get(id) || null;
      const nativeProjectRow = nativeRow?.closest?.('[data-app-action-sidebar-project-row]') || null;
      const nativeProjectListLabel = normalizeText(
        nativeRow?.closest?.('[role="list"]')?.getAttribute('aria-label')
      );
      const nativeProjectTitleFromList = nativeProjectListLabel.startsWith('Scheduled tasks in ')
        ? normalizeText(nativeProjectListLabel.slice('Scheduled tasks in '.length))
        : '';
      const nativeProjectId = normalizeText(getProjectIdForRow(nativeProjectRow));
      const nativeProjectTitle = normalizeText(
        getProjectLabelForRow(nativeProjectRow)
        || nativeProjectTitleFromList
        || getProjectTitleForThreadRow(nativeRow)
        || projectTitleMap.get(normalizeProjectId(nativeProjectId))
      );
      const nativeProjectIdFromList = nativeProjectTitleFromList
        ? Array.from(projectTitleMap.entries()).find(([, title]) => (
          normalizeText(title).toLowerCase() === nativeProjectTitleFromList.toLowerCase()
        ))?.[0] || ''
        : '';
      const projectGroup = projectGroupByThreadId.get(id) || getProjectGroupForThreadKey(catalog, threadKey);
      const hasNativeProjectMembership = Boolean(nativeProjectRow || nativeProjectTitleFromList);
      const worktreeProject = projectGroup || hasNativeProjectMembership
        ? null
        : getManagedWorktreeProject(cwd, projectTitleMap);
      // A task can use the same checkout as a project without belonging to it.
      // Check native Projects membership before falling back to task; it is
      // explicit ownership even when the live catalog's projectGroups lag.
      // A uniquely matched Codex-managed worktree is the other safe fallback;
      // an ordinary cwd is only a display-name hint.
      const projectTitle = getProjectTitleFromGroup(projectGroup)
        || nativeProjectTitle
        || worktreeProject?.title
        || projectTitleMap.get(cwd)
        || getProjectTitleForPath(cwd, projectTitleMap)
        || '';
      const kind = projectGroup || hasNativeProjectMembership || worktreeProject ? 'project' : 'task';
      const isPinned = nativePinnedThreadIds.has(id);
      if (isPinned) continue;
      if (suppressedArchivedThreadIds.has(id)) continue;
      const liveTitle = normalizeText(record.title);
      const nativeTitle = nativeThreadTitleMap.get(id) || '';
      const status = getAuthoritativeThreadStatus(
        record.threadRuntimeStatus,
        getReactThreadStatusState(nativeRow),
        null
      );
      const needsInput = hasThreadStatusType(status)
        ? isNeedsInputStatus(status)
        : hasNeedsInputMarker(nativeRow);
      const waitingForReview = isWaitingForReviewStatus(status);
      const attentionState = catalog.state?.threadAttentionStateByKey?.get?.(threadKey);
      const liveUnreadKnown = record.unreadStateKnown === true;
      const nativeUnread = getNativeThreadUnreadState(nativeRow);
      const unread = attentionState !== undefined
        ? attentionState === 'unread'
        : liveUnreadKnown
          ? Boolean(record.hasUnreadTurn || Number(record.unreadCount || 0) > 0)
          : nativeUnread === true;
      const unreadKnown = attentionState !== undefined || liveUnreadKnown || nativeUnread !== null;
      // Codex can keep the native project/task row at its placeholder title
      // while the opened conversation is already renamed. During that brief
      // running state the live catalog is the source of truth; once the run
      // settles, keep preferring the native rendered title as it catches up.
      const resolvedTitle = liveTitle && (
        isWorkingThreadStatus(record.threadRuntimeStatus)
        || !nativeTitle
        || isPlaceholderThreadTitle(nativeTitle)
      )
        ? liveTitle
        : nativeTitle;
      // Unloaded project threads can carry authoritative unread state before
      // Codex mounts their native title. Keep them visible immediately; the
      // native title cache replaces this fallback as soon as the row mounts.
      const title = resolvedTitle || (unread ? 'Unread thread' : '');
      const lastModifiedMs = getLiveThreadTimestampMs(record, catalog);
      if (!id || !title || !cwd || lastModifiedMs <= 0) continue;
      if (
        projectWindowContext
        && (
          kind !== 'project'
          || ![
            projectGroup?.projectId,
            nativeProjectId,
            nativeProjectIdFromList,
            worktreeProject?.id,
            cwd,
            projectTitle
          ].some((value) => normalizeProjectId(value) === normalizeProjectId(projectWindowContext.id)
            || normalizeText(value).toLowerCase() === normalizeText(projectWindowContext.name).toLowerCase())
        )
      ) continue;

      const entry = {
        id,
        title,
        displayTitle: title,
        cwd,
        projectTitle,
        projectId: normalizeText(projectGroup?.projectId || nativeProjectId || nativeProjectIdFromList || worktreeProject?.id),
        branch: normalizeText(record.branch || record.branchName || record.gitBranch || record.gitInfo?.branch || projectGroup?.branch || projectGroup?.branchName),
        parentThreadId: parentThreadIdByChildId.get(id) || '',
        status,
        needsInput,
        waitingForReview,
        unread,
        unreadKnown,
        kind,
        lastModifiedMs,
        sourceListLabel: kind === 'project' ? ('Scheduled tasks in ' + projectTitle) : 'Tasks',
        sourceRowText: title
      };
      const existing = entriesByThreadId.get(id);
      if (
        !existing
        || (kind === 'project' && existing.kind === 'task')
        || (kind === 'project' && existing.kind !== 'project')
        || (kind === existing.kind && lastModifiedMs > existing.lastModifiedMs)
      ) {
        entriesByThreadId.set(id, entry);
      }
    }

    for (const nativeEntry of nativeRecentEntries) {
      const id = normalizeThreadId(nativeEntry.id);
      if (!id) continue;
      const existing = entriesByThreadId.get(id);
      if (!existing) {
        entriesByThreadId.set(id, nativeEntry);
        continue;
      }
      const status = getAuthoritativeThreadStatus(nativeEntry.status, existing.status, null);
      const statusKnown = hasThreadStatusType(status);
      entriesByThreadId.set(id, {
        ...nativeEntry,
        ...existing,
        kind: existing.kind === 'project' || nativeEntry.kind === 'project' ? 'project' : 'task',
        isRealThread: existing.isRealThread ?? nativeEntry.isRealThread,
        projectTitle: existing.projectTitle || nativeEntry.projectTitle,
        projectId: existing.projectId || nativeEntry.projectId,
        branch: existing.branch || nativeEntry.branch,
        parentThreadId: existing.parentThreadId || nativeEntry.parentThreadId,
        status,
        needsInput: statusKnown
          ? isNeedsInputStatus(status)
          : Boolean(existing.needsInput || nativeEntry.needsInput),
        waitingForReview: statusKnown
          ? isWaitingForReviewStatus(status)
          : Boolean(existing.waitingForReview || nativeEntry.waitingForReview),
        unread: nativeEntry.unreadKnown ? nativeEntry.unread : existing.unread,
        unreadKnown: nativeEntry.unreadKnown || existing.unreadKnown,
        lastModifiedMs: Math.max(existing.lastModifiedMs, nativeEntry.lastModifiedMs)
      });
    }

    // The app-server updatedAt includes completed turns even while Tasks is
    // folded. Keep it authoritative after enriching native and catalog rows.
    for (const sourceEntry of appServerEntries) {
      const merged = entriesByThreadId.get(sourceEntry.id);
      if (merged) entriesByThreadId.set(sourceEntry.id, {
        ...merged,
        lastModifiedMs: sourceEntry.lastModifiedMs
      });
    }

    reconcileActiveClientThreadAlias(entriesByThreadId);

    const entries = Array.from(entriesByThreadId.values())
      .sort((left, right) => right.lastModifiedMs - left.lastModifiedMs);
    cachedTaskbarUnreadThreadIds = new Set(
      entries
        .filter((entry) => entry?.unread === true)
        .map((entry) => normalizeThreadId(entry.id))
        .filter(Boolean)
    );
    scheduleCodexTaskbarBadgeUpdate();
    return entries;
    });
  }

  function ensureSyntheticThreadsSection() {
    const projectsHeading = getSidebarSectionTitle(document, 'Projects');
    const projectsShell = getSectionShellFromTitle(projectsHeading);
    let shell = document.querySelector('[' + SYNTHETIC_SECTION_ATTR + '="threads"]');
    let listElement = shell?.querySelector('[' + SYNTHETIC_LIST_ATTR + ']') || null;
    const catalog = getLiveSidebarCatalog();
    const suppressedArchivedThreadIds = getSuppressedArchivedThreadIds(catalog);
    for (const row of getSidebarRows(listElement)) {
      const threadId = normalizeThreadId(getThreadIdForRow(row) || row.getAttribute('data-codex-plus-thread-id'));
      if (threadId && suppressedArchivedThreadIds.has(threadId)) row.remove();
    }

    if (!projectsShell || !projectsHeading) {
      // React can temporarily unmount the native Projects heading while a
      // running thread or section transition reconciles the sidebar. Keep an
      // already-rendered Recents section independent during that gap.
      if (shell && listElement && getSidebarRows(listElement).length > 0) {
        return listElement;
      }
      removeSyntheticSection('threads');
      return null;
    }

    const recentThreadEntries = getRecentThreadEntries();
    if (recentThreadEntries.length === 0 && !projectWindowContext) {
      // A collapsed Projects section can briefly leave the live catalog with
      // no mounted project entries. Do not erase known Recents rows; a later
      // catalog refresh will reconcile them in place.
      if (shell && listElement && getSidebarRows(listElement).length > 0) {
        return listElement;
      }
      removeSyntheticSection('threads');
      return null;
    }

    const nativeThreadTemplatesByThreadId = getNativeThreadTemplatesByThreadId();
    const existingRowsByThreadId = new Map();
    for (const row of getSidebarRows(listElement)) {
      const threadId = normalizeThreadId(getThreadIdForRow(row) || row.getAttribute('data-codex-plus-thread-id'));
      if (threadId) existingRowsByThreadId.set(threadId, row);
    }
    const collapsedThreadIds = readCollapsedRecentThreadIds();
    const hierarchicalEntries = flattenRecentThreadEntries(recentThreadEntries, collapsedThreadIds);
    syntheticRecentTotalCount = hierarchicalEntries.length;
    const seen = new Set();
    const threadRows = [];
    for (const entry of hierarchicalEntries.slice(0, syntheticRecentRenderLimit)) {
      const signature = [entry.id || '', entry.cwd || '', entry.title, entry.kind].join('|').toLowerCase();
      if (seen.has(signature)) continue;
      seen.add(signature);
      const label = formatThreadLabelFromCatalog(entry);
      const threadId = normalizeThreadId(entry.id);
      const existingRow = existingRowsByThreadId.get(threadId);
      const sourceRow = nativeThreadTemplatesByThreadId.get(threadId) || null;
      const existingRowHasMatchingSource = existingRow
        && existingRow.getAttribute(THREAD_SOURCE_TEMPLATE_ATTR) === (sourceRow ? threadId : 'fallback');
      const clone = existingRowHasMatchingSource
        ? existingRow
        : createSyntheticThreadRow(label, entry.lastModifiedMs, sourceRow);
      clone.setAttribute('data-codex-plus-thread-id', entry.id);
      clone.setAttribute(SYNTHETIC_ROW_ATTR, 'threads');
      clone.setAttribute(THREAD_UPDATED_ATTR, String(entry.lastModifiedMs));
      clone.setAttribute(THREAD_SOURCE_TEMPLATE_ATTR, sourceRow ? threadId : 'fallback');
      clone.setAttribute(THREAD_KIND_ATTR, entry.kind || 'task');
      clone.setAttribute(THREAD_STATUS_ATTR, getThreadStatusType(entry.status)
        || (entry.needsInput ? 'needs_input' : (entry.waitingForReview ? 'waiting_for_review' : 'unknown')));
      clone.setAttribute(THREAD_NEEDS_INPUT_ATTR, entry.needsInput ? 'true' : 'false');
      clone.setAttribute(THREAD_TREE_ROOT_ATTR, entry.rootId || entry.id);
      clone.setAttribute(THREAD_TREE_DEPTH_ATTR, String(entry.depth || 0));
      clone.setAttribute('data-codex-plus-thread-child-count', String(entry.childCount || 0));
      clone.setAttribute('data-codex-plus-thread-children-expanded', entry.childrenExpanded ? 'true' : 'false');
      if (entry.parentThreadId) {
        clone.setAttribute(THREAD_PARENT_ATTR, entry.parentThreadId);
      } else {
        clone.removeAttribute(THREAD_PARENT_ATTR);
      }
      if (entry.projectTitle) clone.setAttribute(THREAD_PROJECT_TITLE_ATTR, entry.projectTitle);
      if (entry.branch) clone.setAttribute(THREAD_BRANCH_ATTR, entry.branch);
      else clone.removeAttribute(THREAD_BRANCH_ATTR);
      // Reapply the display label for existing synthetic rows too. Otherwise
      // a row created before the project-title formatter was available keeps
      // its old bidi ordering indefinitely.
      setThreadLabel(clone, label, stripThreadTimestampSuffix(label), entry.lastModifiedMs);
      if (!existingRow) {
        wireSyntheticThreadRow(clone, entry.sourceListLabel || 'Tasks', entry.sourceRowText || entry.title, entry.projectId);
      }
      threadRows.push({
        row: clone,
        timestampMs: entry.lastModifiedMs,
        label,
        status: entry.status || null,
        needsInput: entry.needsInput === true,
        waitingForReview: entry.waitingForReview === true,
        parentThreadId: entry.parentThreadId,
        rootId: entry.rootId,
        depth: entry.depth,
        childCount: entry.childCount,
        childrenExpanded: entry.childrenExpanded
      });
    }

    if (!shell) {
      shell = document.createElement('div');
      shell.setAttribute(SYNTHETIC_SECTION_ATTR, 'threads');
    }

    let header = shell.querySelector('[' + THREADS_HEADER_ATTR + ']');
    let sectionContainer = shell.querySelector('[' + THREADS_CONTAINER_ATTR + ']');
    listElement = shell.querySelector('[' + SYNTHETIC_LIST_ATTR + ']');
    const threadsHeadingLabel = projectWindowContext
      ? formatProjectThreadLabel('Recents', projectWindowContext.name)
      : 'Recents';
    let headerButton = header?.matches?.('button')
      ? header
      : (header?.querySelector('button[data-app-action-sidebar-section-toggle]') || header?.querySelector('button') || null);

    if (!header || header.matches?.('button') || header.querySelector?.('button button') || !sectionContainer || !listElement) {
      shell.innerHTML = '';

      header = document.createElement('div');
      header.setAttribute(THREADS_HEADER_ATTR, 'threads');
      headerButton = cloneSidebarSectionToggle(threadsHeadingLabel);
      syncThreadToggleButton(headerButton, false, threadsHeadingLabel);
      header.appendChild(headerButton);

      shell.appendChild(header);

      sectionContainer = document.createElement('div');
      sectionContainer.setAttribute(THREADS_CONTAINER_ATTR, 'threads');
      const scroller = document.createElement('div');
      listElement = document.createElement('div');
      listElement.setAttribute('role', 'list');
      listElement.setAttribute('aria-label', 'Recents');
      listElement.setAttribute(SYNTHETIC_LIST_ATTR, 'threads');
      scroller.appendChild(listElement);
      sectionContainer.appendChild(scroller);
      shell.appendChild(sectionContainer);
    }

    applyStoredSyntheticSectionExpansion(shell, 'threads');

    header.style.display = 'flex';
    header.style.alignItems = 'center';
    header.style.gap = '4px';
    let headerActions = header.querySelector('[' + THREADS_HEADER_ACTIONS_ATTR + ']');
    if (!headerActions) {
      headerActions = document.createElement('div');
      headerActions.setAttribute(THREADS_HEADER_ACTIONS_ATTR, 'threads');
      headerActions.style.display = 'flex';
      headerActions.style.alignItems = 'center';
      headerActions.style.gap = '2px';
      headerActions.style.marginInlineStart = 'auto';
      header.appendChild(headerActions);
    }
    let markAllReadButton = headerActions.querySelector('[' + ACTION_ATTR + '="' + MARK_ALL_READ_ACTION + '"]');
    if (!markAllReadButton) {
      markAllReadButton = document.createElement('button');
      headerActions.appendChild(markAllReadButton);
    }
    for (const duplicate of Array.from(header.querySelectorAll('button'))) {
      if (duplicate === markAllReadButton) continue;
      const label = normalizeText(duplicate.getAttribute('aria-label') || duplicate.title || duplicate.textContent).toLowerCase();
      if (duplicate.getAttribute(ACTION_ATTR) === MARK_ALL_READ_ACTION || label.includes('mark all as read')) duplicate.remove();
    }
    syncMarkAllReadButton(markAllReadButton);

    sectionContainer.hidden = shell.getAttribute(COLLAPSED_ATTR) === 'true';
    // Late project-context adoption should update an already-rendered header.
    if (headerButton) {
      syncThreadToggleButton(headerButton, sectionContainer.hidden, threadsHeadingLabel);
    }

    writeLoaded(listElement, Math.max(0, readLoaded(listElement)));
    syncSyntheticThreadRows(listElement, threadRows);

    const collapseButton = shell.querySelector('[' + ACTION_ATTR + '="collapse-list"]');
    if (collapseButton && sectionContainer) {
      const collapsed = sectionContainer.hidden || shell.getAttribute(COLLAPSED_ATTR) === 'true';
      syncThreadToggleButton(collapseButton, collapsed, projectWindowContext ? formatProjectThreadLabel('Recents', projectWindowContext.name) : 'Recents');
      bindSingleActivation(collapseButton, (event) => {
        const nextCollapsed = !sectionContainer.hidden;
        sectionContainer.hidden = nextCollapsed;
        shell.setAttribute(COLLAPSED_ATTR, nextCollapsed ? 'true' : 'false');
        saveSidebarSectionExpansion('threads', !nextCollapsed);
        syncThreadToggleButton(collapseButton, nextCollapsed, projectWindowContext ? formatProjectThreadLabel('Recents', projectWindowContext.name) : 'Recents');
        event.preventDefault();
        event.stopPropagation();
        event.stopImmediatePropagation();
      });
    }

    if (shell.parentElement !== projectsShell.parentElement || shell.nextSibling !== projectsShell) {
      projectsShell.parentElement.insertBefore(shell, projectsShell);
    }

    // Recents is rendered immediately before the native Projects section. Keep
    // its heading on the same visual start edge and preserve the same section
    // spacing used by Projects before the following sidebar section.
    const projectHeadingStyle = getComputedStyle(projectsHeading);
    const projectShellStyle = getComputedStyle(projectsShell);
    const headingOffset = projectsHeading.getBoundingClientRect().left
      - projectsShell.getBoundingClientRect().left;
    shell.style.paddingInlineStart = Math.max(0, headingOffset) + 'px';
    shell.style.marginBottom = projectShellStyle.marginBottom;
    shell.style.paddingBottom = projectShellStyle.paddingBottom;
    if (projectHeadingStyle.marginBottom !== '0px') {
      header.style.marginBottom = projectHeadingStyle.marginBottom;
    }

    return listElement;
  }

  function renderSidebarSection(sectionList, visibleCount, sectionKey) {
    if (!sectionList) return;

    // Pager buttons render directly, outside apply(). Share the same catalog
    // and row caches for the whole render instead of rescanning React state
    // for every timestamp/sort comparison. Suppress our own DOM mutations as
    // apply() does, so revealing rows does not enqueue a second full refresh.
    const previousReconciliationCache = reconciliationCache;
    const wasObserving = observing;
    if (!reconciliationCache) reconciliationCache = new Map();
    if (wasObserving) disconnect();
    try {
      renderSidebarSectionRows(sectionList, visibleCount, sectionKey);
    } finally {
      reconciliationCache = previousReconciliationCache;
      if (wasObserving) observe();
    }
  }

  function renderSidebarSectionRows(sectionList, visibleCount, sectionKey) {
    const rows = getSidebarRows(sectionList);
    if (rows.length === 0) return;

    const isSyntheticRecents = sectionKey === 'threads' && sectionList.hasAttribute(SYNTHETIC_LIST_ATTR);
    if (!isSyntheticRecents) {
      sortSidebarRows(sectionList, rows, sectionKey === 'projects' ? 'projects' : 'threads');
    }

    for (const row of rows) {
      const timestampMs = getSidebarRowTimestampMs(row, sectionKey === 'projects' ? 'projects' : 'threads');
      const baseLabel = getThreadBaseLabel(row);
      const nextLabel = formatThreadLabel(row, sectionKey, null, timestampMs);
      setThreadLabel(row, nextLabel, baseLabel, timestampMs, stripThreadTimestampSuffix(nextLabel));
    }

    // Timestamp labels are normalized above; sort again so rows with a
    // timestamp that was only available from rendered/native markup are also
    // placed correctly in the Projects list.
    if (sectionKey === 'projects') {
      sortSidebarRows(sectionList, rows, 'projects');
      sortSidebarRowsByRenderedTimestamp(sectionList, rows);
    }

    let orderedRows = rows;
    let visibleRows = [];
    let hiddenRows = [];
    let loaded = 0;
    let firstUnloadedRow = null;
    let visibleTreeRoots = null;
    if (isSyntheticRecents) {
      const groupsByRoot = new Map();
      for (const row of rows) {
        const threadId = normalizeThreadId(getThreadIdForRow(row) || row.getAttribute('data-codex-plus-thread-id'));
        const rootId = normalizeThreadId(row.getAttribute(THREAD_TREE_ROOT_ATTR)) || threadId;
        if (!rootId) continue;
        let group = groupsByRoot.get(rootId);
        if (!group) {
          group = { rootId, rows: [] };
          groupsByRoot.set(rootId, group);
        }
        group.rows.push(row);
      }
      const groups = Array.from(groupsByRoot.values());
      const initialGroups = groups.slice(0, Math.min(groups.length, visibleCount));
      const initiallyHiddenGroups = groups.slice(initialGroups.length);
      const alwaysVisibleGroups = initiallyHiddenGroups.filter((group) => group.rows.some(isAlwaysVisibleSyntheticThreadRow));
      const alwaysVisibleRootIds = new Set(alwaysVisibleGroups.map((group) => group.rootId));
      const remainingHiddenGroups = initiallyHiddenGroups.filter((group) => !alwaysVisibleRootIds.has(group.rootId));
      const orderedGroups = [...initialGroups, ...alwaysVisibleGroups, ...remainingHiddenGroups];
      orderedRows = orderedGroups.flatMap((group) => group.rows);

      const existingPager = sectionList.querySelector('[' + PAGER_ATTR + '="' + sectionKey + '"]');
      if (!rows.every((row, index) => row === orderedRows[index])) {
        for (const row of orderedRows) sectionList.insertBefore(row, existingPager);
      }

      const loadedBudget = Math.max(0, Math.min(readLoaded(sectionList), remainingHiddenGroups.reduce((count, group) => count + group.rows.length, 0)));
      const loadedGroups = [];
      let loadedRowsCount = 0;
      for (const group of remainingHiddenGroups) {
        if (loadedRowsCount >= loadedBudget) break;
        loadedGroups.push(group);
        loadedRowsCount += group.rows.length;
      }
      visibleTreeRoots = new Set([
        ...initialGroups.map((group) => group.rootId),
        ...alwaysVisibleGroups.map((group) => group.rootId),
        ...loadedGroups.map((group) => group.rootId)
      ]);
      visibleRows = orderedRows.filter((row) => visibleTreeRoots.has(normalizeThreadId(row.getAttribute(THREAD_TREE_ROOT_ATTR))));
      hiddenRows = remainingHiddenGroups.flatMap((group) => group.rows);
      loaded = loadedRowsCount;
      firstUnloadedRow = remainingHiddenGroups.slice(loadedGroups.length)[0]?.rows[0] || null;
    } else {
      visibleRows = rows.slice(0, visibleCount);
      hiddenRows = rows.slice(visibleCount);
      loaded = Math.max(0, Math.min(readLoaded(sectionList), hiddenRows.length));
    }

    if (isSyntheticRecents) {
      for (const row of orderedRows) {
        const rootId = normalizeThreadId(row.getAttribute(THREAD_TREE_ROOT_ATTR));
        setVisible(row, visibleTreeRoots.has(rootId));
      }
    } else {
      for (const row of visibleRows) setVisible(row, true);
      for (let index = 0; index < hiddenRows.length; index++) setVisible(hiddenRows[index], index < loaded);
    }

    let pager = sectionList.querySelector('[' + PAGER_ATTR + '="' + sectionKey + '"]');
    const hasUnrenderedRecents = isSyntheticRecents
      && syntheticRecentRenderLimit < syntheticRecentTotalCount;
    if (!pager && (hiddenRows.length > 0 || hasUnrenderedRecents)) {
      pager = sectionList.ownerDocument.createElement('div');
      pager.setAttribute('role', 'listitem');
      pager.setAttribute(PAGER_ATTR, sectionKey);
      // Synthetic Recents rows keep their title content at the standard
      // thread inset. Match that inset so Show more is flush with the rows;
      // native project/task pagers retain their existing alignment.
      const pagerPadding = sectionKey === 'threads' ? 'pl-6' : 'pl-2';
      pager.className = 'flex gap-1 py-1 ' + pagerPadding + ' pr-0 after:block after:h-px after:content-[\'\'] last:after:hidden';

      const wrapper = sectionList.ownerDocument.createElement('div');
      wrapper.className = 'flex items-center gap-2';

      const button = sectionList.ownerDocument.createElement('button');
      button.type = 'button';
      button.className = BUTTON_CLASS;
      button.setAttribute(ACTION_ATTR, 'more');
      wrapper.appendChild(button);

      const collapseButton = sectionList.ownerDocument.createElement('button');
      collapseButton.type = 'button';
      collapseButton.className = BUTTON_CLASS;
      collapseButton.setAttribute(ACTION_ATTR, 'less');
      collapseButton.textContent = 'Show less';
      wrapper.appendChild(collapseButton);

      pager.appendChild(wrapper);
    }

    if (pager) {
      const showMoreButton = pager.querySelector('[' + ACTION_ATTR + '="more"]');
      const showLessButton = pager.querySelector('[' + ACTION_ATTR + '="less"]');
      bindSingleActivation(showMoreButton, (event) => {
        const current = readLoaded(sectionList);
        const increment = sectionKey === 'threads' ? 5 : PAGE_SIZE;
        const next = Math.min(hiddenRows.length, (current > 0 ? current : 0) + increment);
        writeLoaded(sectionList, next);
        renderSidebarSection(sectionList, visibleCount, sectionKey);
        if (sectionKey === 'threads'
          && next >= hiddenRows.length
          && syntheticRecentRenderLimit < syntheticRecentTotalCount) {
          syntheticRecentRenderLimit += SYNTHETIC_RECENT_RENDER_BATCH_SIZE;
          requestSidebarRefresh();
        }
        if (THREAD_PRELOAD_ENABLED && sectionKey === 'threads') {
          window.setTimeout(preloadStartupThreads, 0);
        }
        event.preventDefault();
        event.stopPropagation();
        event.stopImmediatePropagation();
      });

      bindSingleActivation(showLessButton, (event) => {
        writeLoaded(sectionList, 0);
        renderSidebarSection(sectionList, visibleCount, sectionKey);
        if (sectionKey === 'threads' && syntheticRecentRenderLimit > SYNTHETIC_RECENT_RENDER_BATCH_SIZE) {
          syntheticRecentRenderLimit = SYNTHETIC_RECENT_RENDER_BATCH_SIZE;
          requestSidebarRefresh();
        }
        event.preventDefault();
        event.stopPropagation();
        event.stopImmediatePropagation();
      });

      const hasAny = loaded > 0;
      const hasMore = loaded < hiddenRows.length || hasUnrenderedRecents;
      if (showMoreButton.textContent !== 'Show more') {
        showMoreButton.textContent = 'Show more';
      }
      if (showMoreButton.hidden !== !hasMore) {
        showMoreButton.hidden = !hasMore;
      }
      if (showLessButton.hidden !== !hasAny) {
        showLessButton.hidden = !hasAny;
      }
      const nextPagerHidden = !hasMore && !hasAny;
      if (pager.hidden !== nextPagerHidden) {
        pager.hidden = nextPagerHidden;
      }
      const nextPagerDisplay = nextPagerHidden ? 'none' : 'flex';
      if (pager.style.display !== nextPagerDisplay) {
        pager.style.setProperty('display', nextPagerDisplay, 'important');
      }

      // Keep the pager between the visible and hidden rows. Everything
      // before it is visible; everything after it remains hidden until the
      // user activates Show more.
      const beforeNode = sectionKey === 'projects'
        ? null
        : (isSyntheticRecents ? firstUnloadedRow : (hiddenRows[loaded] || null));
      if (pager.parentElement !== sectionList || pager.nextSibling !== beforeNode) {
        sectionList.insertBefore(pager, beforeNode);
      }
    } else {
      writeLoaded(sectionList, 0);
      const existing = sectionList.querySelector('[' + PAGER_ATTR + '="' + sectionKey + '"]');
      if (existing) existing.remove();
    }

    // Paging and other direct section renders can reveal an already-preloaded
    // synthetic row without going through the full sidebar apply pass. Reapply
    // the marker here so completed preload state survives Show more/less and
    // row visibility remounts.
    if (sectionKey === 'threads' && sectionList.hasAttribute(SYNTHETIC_LIST_ATTR)) {
      syncStartupThreadPreloadIndicators();
    }
  }

  function apply() {
    const wasObserving = observing;
    const previousReconciliationCache = reconciliationCache;
    reconciliationCache = new Map();
    if (wasObserving) disconnect();
    try {
      installNativeThreadStatusSlotStyle();
      renameNativeRecentsHeading();
      ensureDotsSectionToggle();
      syncProjectThreadVisibility();
      if (projectWindowContext) {
        document.documentElement?.setAttribute(PROJECT_WINDOW_MARKER, projectWindowContext.id);
        document.title = 'Codex Plus Project: ' + projectWindowContext.name;
      }
      for (const spec of SECTION_SPECS) {
        if (projectWindowContext && spec.key === 'projects') {
          const projectList = resolveSidebarSectionList(spec);
          const projectHeading = getSidebarSectionTitle(document, 'Projects');
          const projectShell = projectHeading?.parentElement || projectList?.parentElement;
          if (projectShell) projectShell.hidden = true;
          continue;
        }
        const list = spec.synthetic ? ensureSyntheticThreadsSection() : resolveSidebarSectionList(spec);
        if (!list) continue;

        // Working threads must be included in the initial Recents window just
        // like unread threads, including when the row became active since the
        // previous reconciliation.
        if (spec.key === 'threads') syncSyntheticThreadActiveState();

        if ((spec.key === 'projects' || spec.key === 'tasks') && expandNativeProjectPager(list)) {
          // The native Projects list is paged independently of our visibility
          // pager. Load its next page first, then let the observer reconcile
          // and sort the newly mounted rows with the complete project set.
          window.setTimeout(schedule, 0);
        }

        const rows = getSidebarRows(list);
        const visibleCount = Math.min(rows.length, getVisibleCount(rows, spec));
        writeLoaded(list, Math.max(0, Math.min(readLoaded(list), Math.max(0, rows.length - visibleCount))));
        renderSidebarSection(list, visibleCount, spec.key);
        if (spec.key === 'projects') suppressProjectHoverCards(getSidebarRows(list));
      }
      updateAllProjectTimestamps();
      updateProjectThreadTimestamps();
      sortUnmanagedSidebarLists();
      filterPinnedThreads();
      alignSidebarSectionLabels();
      // React may restore the native list style after the tree is painted.
      // Reapply the measured alignment after that late mount as well.
      alignAllProjectThreadLists();
      syncSyntheticThreadActiveState();
      syncStartupThreadPreloadIndicators();
      if (THREAD_PRELOAD_ENABLED) window.setTimeout(preloadStartupThreads, 0);
      syncSidebarNavFold();
      syncProjectThreadVisibility();
      scheduleCodexTaskbarBadgeUpdate();
    } finally {
      reconciliationCache = previousReconciliationCache;
      if (wasObserving) observe();
      scheduleCodexTaskbarBadgeUpdate();
    }
  }

  const SIDEBAR_NAV_FOLD_STORAGE_KEY = 'codex-plus-sidebar-nav-folded-v1';
  const SIDEBAR_NAV_FOLD_ROOT_ATTR = 'data-codex-plus-sidebar-nav-folded';
  const SIDEBAR_NAV_FOLD_HEADER_ATTR = 'data-codex-plus-sidebar-nav-fold-header';
  const SIDEBAR_NAV_FOLD_TOGGLE_ATTR = 'data-codex-plus-sidebar-nav-fold-toggle';
  const SIDEBAR_NAV_FOLD_ITEM_ATTR = 'data-codex-plus-sidebar-nav-fold-item';
  const SIDEBAR_NAV_FOLD_STYLE_ID = 'codex-plus-sidebar-nav-fold-style';

  function readSidebarNavFolded() {
    try {
      const saved = localStorage.getItem(SIDEBAR_NAV_FOLD_STORAGE_KEY);
      if (saved === 'false') return false;
      if (saved === 'true') return true;
    } catch {}
    return true;
  }

  function applySidebarNavFoldState(folded) {
    const isFolded = Boolean(folded);
    document.documentElement?.setAttribute(SIDEBAR_NAV_FOLD_ROOT_ATTR, isFolded ? 'true' : 'false');
    for (const button of Array.from(document.querySelectorAll('[' + SIDEBAR_NAV_FOLD_TOGGLE_ATTR + ']'))) {
      button.setAttribute('aria-expanded', isFolded ? 'false' : 'true');
      const chevron = button.querySelector('svg.icon-disclosure');
      if (chevron) {
        chevron.classList.toggle('-rotate-90', isFolded);
      }
    }
  }

  function setSidebarNavFolded(folded) {
    const isFolded = Boolean(folded);
    try {
      localStorage.setItem(SIDEBAR_NAV_FOLD_STORAGE_KEY, isFolded ? 'true' : 'false');
    } catch {}
    applySidebarNavFoldState(isFolded);
  }

  function ensureSidebarNavFoldStyle() {
    if (document.getElementById(SIDEBAR_NAV_FOLD_STYLE_ID)) return;
    const style = document.createElement('style');
    style.id = SIDEBAR_NAV_FOLD_STYLE_ID;
    style.textContent = 'html[' + SIDEBAR_NAV_FOLD_ROOT_ATTR + '="true"] [' + SIDEBAR_NAV_FOLD_ITEM_ATTR + '="true"] { display: none !important; }';
    (document.head || document.documentElement)?.appendChild(style);
  }

  function createSidebarNavFoldHeader() {
    const wrapper = document.createElement('div');
    wrapper.setAttribute(SIDEBAR_NAV_FOLD_HEADER_ATTR, 'true');
    wrapper.className = 'ps-[var(--padding-row-cell-x,var(--padding-row-x))] flex min-h-[var(--height-token-row)] items-center justify-between gap-2 pe-1.5';
    wrapper.innerHTML = ''
      + '<div class="min-w-0 flex-1 text-base font-medium text-tertiary browser:leading-4.5">'
      + '<div class="flex min-w-0 flex-1">'
      + '<button type="button" ' + SIDEBAR_NAV_FOLD_TOGGLE_ATTR + '="true" '
      + 'class="group/section-toggle -ms-1 flex min-w-0 flex-1 items-center gap-1 rounded-md py-0.5 ps-1 pe-1 text-start browser:h-9 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-0 focus-visible:outline-ring cursor-interaction" '
      + 'aria-expanded="false">'
      + '<span class="min-w-0 truncate">Navigation</span>'
      + '<svg width="20" height="21" viewBox="0 0 20 21" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true" '
      + 'class="icon-disclosure shrink-0 transition-transform group-hover/section-toggle:opacity-100 group-focus-visible/section-toggle:opacity-100 opacity-100 -rotate-90">'
      + '<path d="M15.2793 7.71101C15.539 7.45131 15.961 7.45131 16.2207 7.71101C16.4804 7.97071 16.4804 8.39272 16.2207 8.65242L10.4707 14.4024C10.211 14.6621 9.78902 14.6621 9.52932 14.4024L3.77932 8.65242L3.69436 8.54792C3.52385 8.28979 3.55205 7.93828 3.77932 7.71101C4.00659 7.48374 4.3581 7.45554 4.61623 7.62605L4.72073 7.71101L10 12.9903L15.2793 7.71101Z" fill="currentColor" stroke="currentColor" stroke-width="0.6"></path>'
      + '</svg>'
      + '</button>'
      + '</div>'
      + '</div>';
    const button = wrapper.querySelector('[' + SIDEBAR_NAV_FOLD_TOGGLE_ATTR + ']');
    button?.addEventListener('click', (event) => {
      event.preventDefault();
      event.stopPropagation();
      setSidebarNavFolded(!readSidebarNavFolded());
    });
    return wrapper;
  }

  function syncSidebarNavFold() {
    const nav = document.querySelector('nav[aria-label="Chat history"]');
    const scrollContainer = document.querySelector('[data-app-action-sidebar-scroll]');
    const headerNavList = nav
      ? Array.from(nav.querySelectorAll('[data-sidebar-nav-list]')).find((list) => !scrollContainer || !scrollContainer.contains(list)) || null
      : null;
    const scrollNavList = scrollContainer?.querySelector('[data-sidebar-nav-list]') || null;
    if (!headerNavList && !scrollNavList) return;

    ensureSidebarNavFoldStyle();

    const foldTargets = [];
    let newChatChild = null;
    if (headerNavList) {
      for (const child of Array.from(headerNavList.children)) {
        if (child.hasAttribute(SIDEBAR_NAV_FOLD_HEADER_ATTR)) continue;
        const label = normalizeText(child.textContent);
        if (!newChatChild && /^new\s+chat$/i.test(label)) {
          newChatChild = child;
          if (child.hasAttribute(SIDEBAR_NAV_FOLD_ITEM_ATTR)) {
            child.removeAttribute(SIDEBAR_NAV_FOLD_ITEM_ATTR);
          }
          continue;
        }
        foldTargets.push(child);
      }
    }

    let scrollFoldTarget = null;
    if (scrollNavList) {
      const scrollWrapper = scrollNavList.parentElement;
      scrollFoldTarget = (scrollWrapper && scrollWrapper !== scrollContainer && scrollWrapper.children.length === 1)
        ? scrollWrapper
        : scrollNavList;
      foldTargets.push(scrollFoldTarget);
    }

    if (foldTargets.length === 0) return;

    for (const target of foldTargets) {
      if (target.getAttribute(SIDEBAR_NAV_FOLD_ITEM_ATTR) !== 'true') {
        target.setAttribute(SIDEBAR_NAV_FOLD_ITEM_ATTR, 'true');
      }
    }

    const existingHeaders = Array.from(document.querySelectorAll('[' + SIDEBAR_NAV_FOLD_HEADER_ATTR + ']'));
    let header = existingHeaders.shift() || null;
    for (const duplicate of existingHeaders) duplicate.remove();
    if (!header) {
      header = createSidebarNavFoldHeader();
    }

    if (headerNavList && newChatChild) {
      if (header.parentElement !== headerNavList || header.previousElementSibling !== newChatChild) {
        newChatChild.insertAdjacentElement('afterend', header);
      }
    } else if (headerNavList) {
      if (header.parentElement !== headerNavList || header !== headerNavList.firstElementChild) {
        headerNavList.insertAdjacentElement('afterbegin', header);
      }
    } else if (scrollFoldTarget?.parentElement) {
      if (header.nextElementSibling !== scrollFoldTarget) {
        scrollFoldTarget.insertAdjacentElement('beforebegin', header);
      }
    }

    applySidebarNavFoldState(readSidebarNavFolded());
  }

  let pending = false;
  let applying = false;
  let scheduleTimer = 0;
  let lastUserActivityAt = 0;
  let observing = false;
  let observingRoot = null;
  const observe = () => {
    const root = getSidebarObserverRoot() || document.documentElement;
    if (!root || (observing && observingRoot === root)) return;
    if (observing) {
      observer.disconnect();
    }
    observer.observe(root, {
      childList: true,
      subtree: true
    });
    observing = true;
    observingRoot = root;
  };
  const disconnect = () => {
    if (!observing) return;
    observer.disconnect();
    observing = false;
    observingRoot = null;
  };
  const runScheduledApply = () => {
    scheduleTimer = 0;
    const activityAge = window.performance.now() - lastUserActivityAt;
    if (activityAge < USER_ACTIVITY_SETTLE_MS) {
      scheduleTimer = window.setTimeout(
        runScheduledApply,
        Math.max(25, USER_ACTIVITY_SETTLE_MS - activityAge)
      );
      return;
    }
    if (threadNavigationState) {
      scheduleTimer = window.setTimeout(runScheduledApply, SIDEBAR_NAVIGATION_REFRESH_RETRY_MS);
      return;
    }

    pending = false;
    applying = true;
    try {
      apply();
    } finally {
      applying = false;
    }
  };
  const schedule = () => {
    if (pending || applying) return;
    pending = true;
    scheduleTimer = window.setTimeout(runScheduledApply, SIDEBAR_REFRESH_DEBOUNCE_MS);
  };
  requestSidebarRefresh = schedule;

  const markUserActivity = () => {
    lastUserActivityAt = window.performance.now();
  };
  for (const eventType of ['beforeinput', 'keydown', 'wheel', 'touchmove', 'scroll']) {
    document.addEventListener(eventType, markUserActivity, { capture: true, passive: true });
  }

  window.setInterval(schedule, SIDEBAR_POLL_INTERVAL_MS);
  window.setInterval(tryClaimPendingProjectWindowContext, 250);

  const observer = new MutationObserver(schedule);
  const start = () => {
    disconnect();
    installProjectHoverGuard();
    installProjectThreadVisibilityGuard();
    installSidebarExpansionPersistence();
    try {
      applying = true;
      apply();
    } finally {
      applying = false;
      observe();
      // React can mount or reorder the Projects rows after the first apply,
      // especially while the startup catalog is hydrating. Reconcile a few
      // times during that settling window so the initial visible order is
      // determined by modification timestamps, not mount order.
      for (const delayMs of STARTUP_SORT_RETRY_DELAYS_MS) {
        window.setTimeout(schedule, delayMs);
        window.setTimeout(alignAllProjectThreadLists, delayMs);
        window.setTimeout(alignSidebarSectionLabels, delayMs);
      }
      startSidebarExpansionRestore();
    }
      if (THREAD_PRELOAD_ENABLED) {
        const beginStartupPreload = () => {
          window.setTimeout(preloadStartupThreads, THREAD_PRELOAD_START_DELAY_MS);
        };
        if (document.readyState === 'complete') {
          beginStartupPreload();
        } else {
          window.addEventListener('load', beginStartupPreload, { once: true });
        }
      }
  };

  window.__CODEX_PLUS_SIDEBAR_PAGING = {
    apply,
    observer,
    preload: startupThreadPreloadState,
    getSessionMonitorState,
    getNativeThreadRowStatusState,
    getTaskbarUnreadCount,
    getTaskbarUnreadDiagnostics,
    getTaskbarNeedsInputCount,
    getTaskbarWorkingDiagnostics,
    getTaskbarWorkingThreadCount,
    hasTaskbarNeedsInput,
    getThreadBranchById: getLiveThreadBranchById,
    isManagedWorktreeThreadById
  };
  window.addEventListener('codex-plus-active-thread-working', handleImmediateComposerWorkingState);
  if (window.__CODEX_PLUS_ACTIVE_THREAD_WORKING_STATE?.working === true) {
    handleImmediateComposerWorkingState({ detail: window.__CODEX_PLUS_ACTIVE_THREAD_WORKING_STATE });
  }
  // Seed the badge independently of the first full sidebar reconciliation.
  // Startup can temporarily fail to finish while Codex is hydrating a large
  // catalog, but the taskbar still needs the unread state immediately.
  scheduleCodexTaskbarBadgeUpdate();
  window.__CODEX_PLUS_THREAD_RENDER_RECOVERY = threadRenderRecoveryState;

  startThreadNavigationLoadingMonitor();
  startThreadRenderRecoveryMonitor();

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', start, { once: true });
  } else {
    start();
  }
})();
'@
}
