$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$patchScript = Join-Path $repoRoot 'patch.ps1'
. $patchScript -SkipMain

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

$managerSource = Get-Content -Raw (Join-Path $repoRoot 'src\runtime\global-manager.ps1')
$managerTokens = $null
$managerParseErrors = $null
$managerAst = [System.Management.Automation.Language.Parser]::ParseInput($managerSource, [ref]$managerTokens, [ref]$managerParseErrors)
$activeDashboardStartCommands = @($managerAst.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Start-ManagerDashboard'
}, $true))
$launcherSource = New-CodexPlusLauncherScriptContent -PatchScriptPath (Join-Path (Get-CodexPlusRuntimeRoot) 'patch.ps1')
$dashboardSource = Get-Content -Raw (Join-Path $repoRoot 'src\runtime\dashboard-server.ps1')
$launchSource = Get-Content -Raw (Join-Path $repoRoot 'src\runtime\launch.ps1')

Assert-True ($managerSource.Contains('[hashtable]::Synchronized')) 'Manager should share event state explicitly across PowerShell event scopes.'
Assert-True ($managerSource.Contains('-MessageData $shared')) 'Manager event subscriptions should use MessageData.'
Assert-True ($managerSource.Contains('[Collections.Concurrent.ConcurrentQueue[object]]')) 'Manager should serialize callback work through a concurrent queue.'
Assert-True ($managerSource.Contains('[Threading.AutoResetEvent]')) 'Manager should wake its coordinator through an event handle.'
Assert-True ($managerSource.Contains('[Threading.WaitHandle]::WaitAny')) 'Manager should block instead of polling.'
Assert-True ($managerSource.Contains('[Threading.WaitHandle]::WaitAny(@($pipeWait.AsyncWaitHandle, $shared.Signal), $timeout)')) 'Manager commands should take priority over noisy native window events.'
Assert-True ($managerSource.Contains('$processedEventCount -lt 256')) 'Manager event draining should be bounded so pipe commands remain responsive.'
Assert-True ($managerSource.Contains('Target.setDiscoverTargets')) 'Manager should subscribe to browser-level CDP target events.'
Assert-True ($managerSource.Contains('[string]$message.method -eq ''Inspector.detached''')) 'Manager should observe CDP inspector detach events.'
Assert-True ($managerSource.Contains("`$disconnectReason = 'remote-close'")) 'CDP worker should preserve a clean remote websocket close reason.'
Assert-True ($managerSource.Contains('$disconnectPublished')) 'CDP worker should publish a disconnect event when the websocket closes cleanly.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'cdp-target'")) 'Manager should log each CDP target lifecycle event.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'close-check'")) 'Manager should log close-check snapshots and decisions.'
Assert-True ($managerSource.Contains("New-Item -ItemType File -Force -Path $LogPath")) 'Manager should create a fresh current log after rotation.'
Assert-True ($managerSource.Contains('manager.log.old')) 'Manager should retain the previous diagnostic session log.'
Assert-True ($managerSource.Contains('SafeManagerKey')) 'Debug managers should isolate their named pipe, mutex, health, and log files by manager key.'
Assert-True ($managerSource.Contains('manager_key = $identity.ManagerKey')) 'Manager status should expose the exact manager identity.'
Assert-True ($managerSource.Contains('Rotate-CodexPlusManagerLog')) 'Manager should rotate logs instead of deleting the previous session.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'manager-heartbeat'")) 'Manager should emit periodic lifecycle heartbeats.'
Assert-True ($managerSource.Contains('function Get-ManagerProcessDiagnostics')) 'Manager should snapshot matching desktop processes for lifecycle diagnostics.'
Assert-True ($managerSource.Contains('function Test-ManagerProcessMatchesInstance')) 'Manager diagnostics must match processes by the registered profile, not only by launcher identity.'
Assert-True ($managerSource.Contains('Get-ManagerMatchingProcesses -Instance $Instance')) 'Manager lifecycle checks should use the instance-specific process matcher.'
Assert-True ($managerSource.Contains('function Get-ManagerCdpDiagnostics')) 'Manager should snapshot CDP endpoint and target health.'
Assert-True ($managerSource.Contains('process_diagnostics=$allProcessDiagnostics')) 'Close checks should record process diagnostics alongside window counts.'
Assert-True ($managerSource.Contains('cdp_snapshot=$cdpSnapshot')) 'Close checks should record CDP endpoint diagnostics alongside window counts.'
Assert-True ($managerSource.Contains('Get-CodexTopLevelWindowHandles')) 'Close checks should retain native-window diagnostics.'
Assert-True ($managerSource.Contains('Test-CodexNativeWindowMinimized')) 'Close checks should distinguish minimized windows from closed windows.'
Assert-True ($managerSource.Contains("action='keep-minimized-window'")) 'A startup minimized window must not be treated as an orphaned process.'
Assert-True ($managerSource.Contains('if ($hasMinimizedWindow -and $matching.Count -gt 0)')) 'Every minimized window must block orphan cleanup, including shared windows after startup.'
Assert-True ($managerSource.Contains('minimized_window_handles')) 'Close-check diagnostics should record native minimized-window handles.'
Assert-True ($launchSource.Contains('$isAgentLauncher = Test-CodexPlusAgentLauncherKey')) 'Window reconciliation should resolve agent-launch behavior once per refresh.'
Assert-True ($launchSource.Contains('if (-not $script:CodexPlusKnownWindowHandles.ContainsKey($handleKey))')) 'Agent windows should only be minimized when first discovered.'
Assert-True ($launchSource.Contains('Test-CodexNativeWindowMinimized -WindowHandle ([IntPtr]$windowHandleValue)')) 'Minimized agent handles should remain known across refreshes.'
Assert-True ($managerSource.Contains('Hidden Chromium utility windows are diagnostic artifacts')) 'Hidden utility windows must not block orphan cleanup after startup.'
Assert-True ($managerSource.Contains("action='keep-hidden-startup-window'")) 'Hidden startup windows with a live renderer target must be preserved.'
Assert-True ($managerSource.Contains('$hasMainWindowHandle')) 'Startup preservation must stop once the main window handle is gone.'
Assert-True (-not $managerSource.Contains('action=''keep-hidden-top-level-window''')) 'Hidden native windows after startup must not be treated as evidence of a live Codex window.'
Assert-True ($managerSource.Contains('[object[]]$ProcessDiagnostics = @()')) 'Orphan cleanup must tolerate an already-exited process with no diagnostics.'
Assert-True ($managerSource.Contains('VisibleWindowObservationCount')) 'Window visibility must be confirmed across consecutive observations.'
Assert-True ($managerSource.Contains('if ($Instance.VisibleWindowObservationCount -ge 2)')) 'Minimized agent startup must not be mistaken for a user-visible window.'
Assert-True ($managerSource.Contains('LastVisibleWindowObservationAt')) 'Visible-window observations must not be double-counted within one startup event.'
Assert-True ($managerSource.Contains('function Resolve-ManagerOrphanProcesses')) 'Orphan cleanup should re-check windows before terminating processes.'
Assert-True (-not $managerSource.Contains('Invoke-ManagerOrphanProcessPrompt')) 'Orphan cleanup must not require a user approval dialog.'
Assert-True (-not $managerSource.Contains('System.Windows.Forms.MessageBox')) 'Orphan cleanup must not open a native approval dialog.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'orphan-cleanup-started'")) 'Manager should log before cleaning orphaned processes.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'orphan-cleanup-complete'")) 'Manager should log the result of orphan cleanup.'
Assert-True ($managerSource.Contains('automatic=$true')) 'Orphan cleanup should be explicitly automatic.'
Assert-True ($managerSource.Contains('Remove-ManagerInstance -Key $Instance.Key -StopProcesses')) 'Orphan cleanup should terminate only the instance-owned process tree.'
Assert-True ($managerSource.Contains('window-reappeared-before-cleanup')) 'A window that reappears during orphan cleanup must prevent process termination.'
Assert-True ($managerSource.Contains('keep-visible-no-devtools-targets')) 'A visible window should be preserved even when CDP has no targets.'
Assert-True ($managerSource.Contains('window-reappeared-before-cleanup')) 'A window that reappears during orphan cleanup should prevent process termination.'
Assert-True ($managerSource.Contains('browser_process_count')) 'Heartbeats should summarize the live browser process and native window state.'
Assert-True ($managerSource.Contains('manager-health.json')) 'Manager should persist a durable health heartbeat for post-crash startup diagnosis.'
Assert-True ($managerSource.Contains('manager_generation')) 'Manager logs should correlate events to one manager generation.'
Assert-True ($managerSource.Contains('startup_reason')) 'Manager startup should classify the previous manager state.'
Assert-True ($managerSource.Contains('previous-manager-disappeared')) 'Manager startup should identify a previous manager that disappeared without a clean stop.'
Assert-True ($managerSource.Contains('heartbeat_sequence')) 'Manager health records should be monotonic within one generation.'
Assert-True ($managerSource.Contains("event = 'manager-fatal'")) 'Manager fatal errors should be persisted with lifecycle context.'
Assert-True ($managerSource.Contains('process_tree')) 'Lifecycle diagnostics should include the full ChatGPT process tree.'
Assert-True ($managerSource.Contains('windows-diagnostics-snapshot')) 'Manager should correlate recent Windows WER diagnostics with its lifecycle.'
Assert-True ($managerSource.Contains('Get-ManagerCrashpadReportsSnapshot')) 'Manager should include recent Crashpad report metadata in diagnostics.'
Assert-True ($managerSource.Contains('Win32_PowerManagementEvent')) 'Manager should record power suspend and resume events.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'power-event'")) 'Power transitions should be written to the manager log.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'job-process-assignment'")) 'Manager should log Job Object process assignments.'
Assert-True ($managerSource.Contains("function Get-CodexPlusRuntimeVersion")) 'Runtime should expose an explicit diagnostic version.'
Assert-True ($managerSource.Contains('runtime_version=$runtimeVersion')) 'Manager startup log should expose the runtime version.'
Assert-True ($managerSource.Contains('runtime_version = $runtimeVersion')) 'Manager status should expose the loaded runtime version.'
Assert-True ($managerSource.Contains('$responseText = @($response | Where-Object { $_ -is [string] } | Select-Object -Last 1)')) 'CDP worker responses should ignore PowerShell task-result noise before JSON parsing.'
Assert-True ($managerSource.Contains('port=$Port')) 'Page-health worker messages should carry the instance port for fallback resolution.'
Assert-True ($managerSource.Contains('$portMatches = @($instances.Values | Where-Object { [int]$_.Port -eq $messagePort })')) 'Page-health events should resolve an instance by port when the runspace loses its launcher key.'
Assert-True ($managerSource.Contains("'native-title'")) 'Native window events should have an immediate title-assignment task.'
Assert-True ($managerSource.Contains('Set-ManagerNativeWindowTitle')) 'The manager should assign the ordinal as soon as a visible native window appears.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'taskbar-state-reported'")) 'Manager logs each accepted renderer taskbar report with its source diagnostics.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'taskbar-scan-state'")) 'Manager logs fallback taskbar scans with per-target diagnostics.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'taskbar-window-update'")) 'Manager logs the native taskbar icon application result.'
Assert-True ($managerSource.Contains('window_handles=$windowHandles')) 'Taskbar status logs should record which native windows received the state.'
Assert-True ($managerSource.Contains('[string]$status.runtime_version -eq $runtimeVersion')) 'Launchers should replace a manager that still has an older runtime loaded.'
Assert-True ($managerSource.Contains('runtime_fingerprint = $runtimeFingerprint')) 'Manager status should expose the runtime fingerprint used by launchers.'
Assert-True ($managerSource.Contains('runtime_fingerprint=$runtimeFingerprint')) 'Manager startup log should expose the runtime fingerprint.'
Assert-True ($managerSource.Contains('Get-ManagedFileSha256')) 'Manager fingerprints should work when Get-FileHash is unavailable in a restricted runspace.'
Assert-True ($managerSource.Contains('Start-CdpTargetInjection')) 'Manager should inject Plus when a CDP target lifecycle event identifies a page.'
Assert-True ($managerSource.Contains('Reconcile-CdpTargets')) 'Manager should reconcile targets once after a lifecycle event when Codex omits a top-level target event.'
Assert-True ($managerSource.Contains('target-reconcile')) 'Target reconciliation should be event-triggered rather than timer-driven.'
Assert-True ($managerSource.Contains('@(100,500,1000,2000)')) 'Target reconciliation should use bounded event-triggered retries.'
Assert-True ($managerSource.Contains('eventType -eq 32770 -or $eventType -eq 32771')) 'Native window show/hide events should trigger target reconciliation for late-created content pages.'
Assert-True ($managerSource.Contains('$payload = Get-CodexPlusPayloadBundle')) 'Target injection payload should be rebuilt for each target from the current runtime files.'
Assert-True (-not $managerSource.Contains('CodexPlusTargetInjectionPayload')) 'Target injection payload should not be cached in the manager process.'
Assert-True ($managerSource.Contains('[string]$TargetUrl, [string]$PatchScript')) 'Target injection workers should load the current payload from the patch file.'
Assert-True ($managerSource.Contains('$InjectedTargetIds[$TargetId] = $true')) 'Injection workers should publish readiness directly after a successful renderer injection.'
Assert-True ($managerSource.Contains('$InjectingTargetIds.Remove($TargetId)')) 'Injection workers should always clear their in-flight target marker.'
Assert-True ($managerSource.Contains('Async.IsCompleted')) 'Injection completion handling should not synchronously block on a still-finishing worker.'
Assert-True ($managerSource.Contains('webSocketDebuggerUrl = "ws://127.0.0.1:$Port/devtools/page/$TargetId"')) 'Event-driven target injection should address the exact target without enumerating targets.'
Assert-True (-not $managerSource.Contains('Target.setAutoAttach')) 'Manager must not attach a debugger to browser pages because Codex annotations own that debugger session.'
Assert-True ($managerSource.Contains("[string]`$message.method -like 'Target.*'")) 'Target discovery events should still drive injection for newly created windows.'
Assert-True ($launchSource.Contains('SetWinEventHook')) 'Runtime should expose the native Windows event hook.'
Assert-True ($launchSource.Contains('EVENT_OBJECT_DESTROY') -or $launchSource.Contains('EventObjectDestroy')) 'Native window monitoring should listen for object destruction.'
Assert-True ($launchSource.Contains('GetTopLevelWindows')) 'Runtime should enumerate native top-level windows even when they are hidden.'
Assert-True ($launchSource.Contains('function Get-CodexProcessDiagnosticSnapshot')) 'Runtime should expose process and native-window diagnostics.'
Assert-True ($managerSource.Contains("'native-window-event'")) 'Native window events should enter the manager queue.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'native-window-hook-started'")) 'Manager should log native hook startup.'
Assert-True ($managerSource.Contains('Win32_ProcessStartTrace')) 'Manager should subscribe to process lifecycle indications.'
Assert-True (-not $managerSource.Contains('WITHIN 1')) 'Manager should not fall back to intrinsic WMI polling when process trace events are unavailable.'
Assert-True ($managerSource.Contains("fallback='persistent-cdp-lifecycle'")) 'Persistent CDP events should own lifecycle when native process traces are unavailable.'
Assert-True ($managerSource.Contains('''-File'', (''"{0}"'' -f $scriptPath)')) 'Manager bootstrap should quote the installed runtime path, which contains a space.'
Assert-True ($managerSource.Contains('function Wait-CodexPlusManagerStatus')) 'Manager bootstrap should retry a briefly busy health handshake.'
Assert-True ($managerSource.Contains('Wait-CodexPlusManagerStatus -TimeoutMilliseconds 1000')) 'A concurrent launcher should not kill a healthy manager after one short pipe timeout.'
Assert-True ($managerSource.Contains('-TimeoutMilliseconds 5000') -and $managerSource.Contains('-ConnectTimeoutMilliseconds 250')) 'A manager found during bootstrap should receive a longer bounded retry before replacement.'
Assert-True ($managerSource.Contains('StartupTimeoutMilliseconds = 30000')) 'Manager bootstrap should allow a fresh runtime enough time to become ready.'
Assert-True ($managerSource.Contains('TimeoutMilliseconds = 30000')) 'Renderer target startup should tolerate a fresh-port launch settling.'
Assert-True ($managerSource.Contains('function Resolve-CodexPlusManagerKey')) 'Launch waits should map shortcut launcher keys to the owning shared or agent manager.'
Assert-True ((Resolve-CodexPlusManagerKey -LauncherKey 'shortcut-specific-key') -eq 'shared') 'Regular shortcut launcher keys should wait on the shared manager.'
Assert-True ((Resolve-CodexPlusManagerKey -LauncherKey 'codex-agent-test') -eq 'codex-agent-test') 'Agent launcher keys should wait on their isolated manager.'
Assert-True ($managerSource.Contains('function Wait-CodexPlusManagerInstanceTarget')) 'Launch recovery should wait for the manager to observe the exact renderer target.'
Assert-True ($managerSource.Contains('function Wait-CodexPlusManagerInstanceInjection')) 'Launch recovery should wait for renderer injection readiness.'
Assert-True ($managerSource.Contains('injection_ready')) 'Manager status and health should expose injection readiness.'
Assert-True ($managerSource.Contains('injection_target_count')) 'Manager health should expose the number of injected targets.'
Assert-True ($managerSource.Contains('last_error')) 'Manager health should expose the latest instance error.'
Assert-True (-not $managerSource.Contains('PollMilliseconds')) 'Manager should not expose a recurring poll interval.'
Assert-True ($managerSource.Contains('$script:CodexPlusGlobalUsageAuthority = $true')) 'Only the manager should be authoritative for the shared usage cache.'
Assert-True ($managerSource.Contains('CancelAfter(3000)')) 'CDP startup handshakes should be bounded on fresh ports.'
Assert-True ($managerSource.Contains('FileSystemWatcher can report the write before the token_count')) 'Usage refresh should tolerate an early file notification.'
Assert-True ($managerSource.Contains("Set-ManagerTask -Key 'usage-retry' -DelayMilliseconds 500")) 'Usage refresh should retry after an early file notification.'
Assert-True ($managerSource.Contains('primary = $candidate.RateLimits.primary')) 'Usage refresh should cache the primary rate-limit window.'
Assert-True ($managerSource.Contains('secondary = $candidate.RateLimits.secondary')) 'Usage refresh should cache the secondary rate-limit window when present.'
Assert-True ($managerSource.Contains('RecordTimestamp') -and $managerSource.Contains('$candidate.RecordTimestamp -gt $bestCandidate.RecordTimestamp')) 'Usage refresh should select the newest rate-limit record timestamp across recent sessions.'
Assert-True ($managerSource.Contains("Set-ManagerTask -Key `$taskKey -DelayMilliseconds `$delay -Kind 'usage-limit-continue'")) 'Usage-limit errors should become a single manager-owned reset task.'
Assert-True ($managerSource.Contains("'usage-limit-continue' { Invoke-CodexUsageLimitContinuation")) 'The manager scheduler should dispatch the deferred continuation.'
Assert-True ($managerSource.Contains('$bestPreference')) 'Auto-continue target selection should prefer the window actively showing the session.'
Assert-True ($managerSource.Contains('return $fallbackTarget')) 'Auto-continue should fall back to one capable Codex window when the session is not open.'
Assert-True ($managerSource.Contains('Get-CodexSessionDiagnostic -Path')) 'Deferred usage-limit continuation should revalidate the session before sending continue.'
Assert-True ($managerSource.Contains('Refresh-ManagerInstance -Instance $instance -PublishUsage')) 'Usage changes and time boundaries should request a live header publication.'
Assert-True ($managerSource.Contains('UsagePublishPending')) 'A usage publication should remain pending when an instance refresh is already running.'
Assert-True ($managerSource.Contains('Update-CodexWindowTitles -Port $Instance.Port -LauncherKey $Instance.Key')) 'The usage refresh worker should publish the cached title to live Codex pages.'
Assert-True ($managerSource.Contains('$instance.CdpStarting -and $instance.CdpAsync')) 'Manager should not duplicate an in-flight persistent CDP connection.'
Assert-True ($managerSource.Contains("`$method -eq 'Target.targetInfoChanged'")) 'CDP target-info events should be deduplicated instead of creating a title-refresh feedback loop.'
Assert-True ($managerSource.Contains('$targetInfoState = @{}')) 'The persistent CDP worker should keep a lightweight target identity cache.'
Assert-True ($managerSource.Contains('metadata-only notifications before they enter the')) 'Metadata-only CDP target changes should be filtered before reaching the manager queue.'
Assert-True ($managerSource.Contains('Do this before logging or scheduling')) 'Duplicate CDP target changes should be discarded before manager file IO and task scheduling.'
Assert-True ($managerSource.Contains('TitleSettleCandidates = [hashtable]::Synchronized(@{})')) 'Native title settling should retain per-window follow-up state.'
Assert-True ($managerSource.Contains('same candidate after every refresh creates a hot')) 'Native title settling should not requeue one candidate forever.'
Assert-True (-not $managerSource.Contains("Set-ManagerTask -Key 'session-scan' -DelayMilliseconds 30000")) 'Session diagnostics should not run as a blocking manager timer.'
Assert-True (-not $launcherSource.Contains('-StartCloseWatchdog')) 'Launcher should not create one watchdog per window.'
Assert-True (-not $launcherSource.Contains('dashboard-server.ps1')) 'Launcher should not create one dashboard server per window.'
Assert-True ($managerSource.Contains('Usage Dashboard disabled')) 'Global manager should document that the dashboard server is disabled.'
Assert-True ($managerParseErrors.Count -eq 0) 'Global manager should remain valid PowerShell after disabling the dashboard server.'
Assert-True ($activeDashboardStartCommands.Count -eq 0) 'Global manager should not contain an active dashboard server start command.'
Assert-True ($dashboardSource.Contains('$listener.GetContext()')) 'Dashboard should block on incoming HTTP requests.'
Assert-True ($launchSource.Contains('$cancellation.CancelAfter([Math]::Max(250, $TimeoutMilliseconds))')) 'One-shot CDP commands should be bounded so one target cannot freeze the global manager.'
Assert-True ($managerSource.Contains('$pageHealthWorkerTimeoutMilliseconds')) 'Page-health workers should have a manager-owned hard timeout.'
Assert-True ($managerSource.Contains("'page-health-watchdog'")) 'Page-health workers should have a watchdog task.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'page-health-scan-timeout'")) 'A timed-out page-health worker should persist a diagnostic event.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'page-health-target-started'")) 'Page-health diagnostics should identify the target being probed when a scan stalls.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'page-health-target-result'")) 'Page-health diagnostics should record per-target response status and duration.'
Assert-True ($managerSource.Contains('PageHealthScanRunId')) 'Page-health messages should be correlated to a scan generation.'
Assert-True ($managerSource.Contains('PageHealthScanTimeoutCount')) 'Manager health should expose repeated page-health timeouts.'
Assert-True ($managerSource.Contains('PageHealthSnagStates')) 'Page-health snag state should be tracked independently for each target.'
Assert-True ($managerSource.Contains('page_health_active_snags')) 'Manager health should expose the currently active snag targets.'
Assert-True ($managerSource.Contains('function Record-PageHealthIncident')) 'Page-health failures should be recorded before recovery is attempted.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'page-health-recovery-attempt'")) 'Recovery attempts should retain their incident identity and outcome.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'page-health-recovery-observed'")) 'A successful follow-up scan should be linked to the incident that preceded it.'
Assert-True ($managerSource.Contains('page_health_last_incident')) 'Durable manager health should retain the last page-health incident after recovery.'
Assert-True ($managerSource.Contains('function Publish-CodexPageHealthNotice')) 'Page-health incidents should be published to live Codex pages.'
Assert-True ($managerSource.Contains("codex-plus-page-health-notice")) 'Manager page-health notices should use a dedicated UI event.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'page-health-ui-notice-published'")) 'UI notice delivery should be observable in the manager log.'
Assert-True ($managerSource.Contains('Publish-CodexPageHealthNoticeToTarget')) 'Newly injected replacement pages should receive the retained page-health notice.'
Assert-True ($managerSource.Contains('target_scope=if ([string]::IsNullOrWhiteSpace($TargetId)')) 'Page-health UI notice delivery should record whether it was scoped to one target.'
Assert-True ($managerSource.Contains('-TargetId $TargetId')) 'Page-health UI notices should target the affected page instead of broadcasting to every page.'
Assert-True ($managerSource.Contains('document_ready_state')) 'Page-health probes should record document readiness without adding a second polling loop.'
Assert-True ($managerSource.Contains('renderer-stuck-before-document')) 'Page-health should distinguish a renderer that never creates a document.'
Assert-True ($managerSource.Contains('page-health-scan-worker-timeout-before-target')) 'A scan worker timeout without target evidence should not be labeled as a renderer stuck before document creation.'
Assert-True ($managerSource.Contains('scan_progress = $incident.scan_progress')) 'Page-health notices should expose the scan phase and the last observed target result.'
Assert-True ($managerSource.Contains('$ScanProgress.phase = ''enumerating-targets''')) 'Page-health workers should record when target enumeration begins.'
Assert-True ($managerSource.Contains('reload-acknowledged')) 'Reload recovery should distinguish command acknowledgement from document recovery.'
Assert-True ($managerSource.Contains("page-health-recovery-check")) 'Reload recovery should use one delayed bounded verification pass.'
Assert-True ($managerSource.Contains('page-health-reload-skipped')) 'Reload recovery should log cooldown skips instead of retrying in a hot loop.'
Assert-True ($managerSource.Contains('page-health-native-notice')) 'Page-health incidents should have a native title fallback when the renderer cannot paint UI.'
Assert-True ($managerSource.Contains('page_health_last_recovery_failure')) 'Manager health should retain a failed recovery diagnosis.'
Assert-True ($managerSource.Contains('$targetStatus = ''responsive-snag''')) 'A responsive ChatGPT snag page should be classified as application content, not an unresponsive renderer.'
Assert-True ($managerSource.Contains('text_length')) 'Snag diagnostics should record the full normalized body length separately from the short text preview.'
Assert-True ($managerSource.Contains('match_context')) 'Snag diagnostics should record a bounded context around the matched error markers.'
Assert-True ($managerSource.Contains('snag_marker_found')) 'Snag diagnostics should record the individual primary error marker result.'
Assert-True ($managerSource.Contains('retry_marker_found')) 'Snag diagnostics should record the individual retry marker result.'
Assert-True ($managerSource.Contains('snag_marker_visible')) 'Snag diagnostics should distinguish text present in the body from text visible in the viewport.'
Assert-True ($managerSource.Contains('retry_marker_visible')) 'Snag diagnostics should distinguish the visible retry marker from a hidden copy.'
Assert-True ($managerSource.Contains('document.createTreeWalker')) 'Visible snag detection should use one bounded DOM text walk instead of a polling loop.'
Assert-True ($managerSource.Contains('function Invoke-PageHealthSnagRetry')) 'Responsive snag pages should click the visible retry control through their exact CDP target.'
Assert-True ($managerSource.Contains('function Test-PageHealthSuspendedOrResuming')) 'Page-health scans and watchdog should defer during system suspend and post-resume grace.'
Assert-True ($managerSource.Contains('$pageHealthPowerResumeGraceMilliseconds')) 'Power resume handling should define a bounded grace window before resuming page-health scans.'
Assert-True ($managerSource.Contains('$managerState.PowerSuspended = $true')) 'Power suspend events should pause page-health scanning to prevent false scan-timeout incidents.'
Assert-True ($managerSource.Contains('-DelayMilliseconds 10000 -Kind ''page-health-scan''')) 'Snag recovery should recheck after each bounded retry.'
Assert-True ($managerSource.Contains('retry_attempts = 1')) 'Snag recovery should track retry attempts per affected target.'
Assert-True ($managerSource.Contains('if ($retryAttempts -lt 3)')) 'Snag recovery should stop retrying after three attempts.'
Assert-True ($managerSource.Contains('function Open-PageHealthReplacementWindow')) 'A persistent snag should open a replacement window through the native bridge.'
Assert-True ($managerSource.Contains("-Path '/'")) 'The replacement window should open on the home route.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'page-health-snag-repeat'")) 'Repeated snag observations should retain per-target recovery state while the same target remains open.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'page-health-snag-cleared'")) 'A target that returns to a non-snag state should clear only its own active snag state.'
Assert-True ($managerSource.Contains('if ($Reason -ne ''snag-page'')')) 'Responsive snag incidents should not paint a native error title on every window.'
Assert-True (-not $managerSource.Contains('Replace-ManagerSnaggedWindow')) 'Snag recovery must not close the original responsive Codex window.'
Assert-True ($launchSource.Contains('cpu_time_seconds')) 'Process diagnostics should include CPU evidence for a stuck renderer.'
Assert-True ($launchSource.Contains('working_set_bytes')) 'Process diagnostics should include renderer memory evidence.'
Assert-True ($launchSource.Contains('thread_count')) 'Process diagnostics should include renderer thread evidence.'
Assert-True ($managerSource.Contains('process_tree_diagnostics = $processTreeDiagnostics')) 'Page-health timeout diagnostics should include renderer process-tree evidence.'
Assert-True ($managerSource.Contains('cpu_time_seconds = if ($live)')) 'Process-tree diagnostics should include renderer CPU evidence.'
Assert-True ($managerSource.Contains('New-CodexPlusJobObject')) 'Manager should create Job Object for each registered instance.'
Assert-True ($managerSource.Contains('Stop-CodexPlusJobObject')) 'Manager should terminate Job Object on instance removal.'
Assert-True (-not $launchSource.Contains('JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE')) 'Manager Job Objects must not kill live Codex windows when the manager handle closes.'
Assert-True ($launchSource.Contains('CreateManagedJob')) 'Manager Job Objects should be explicitly terminated only when orphan cleanup confirms a kill.'
Assert-True ($managerSource.Contains('manager-refresh-requested')) 'Manager refreshes should record the initiating client process.'
Assert-True ($managerSource.Contains('$runtimeScriptPath = Join-Path (Get-CodexPlusRuntimeRoot) ''patch.ps1''')) 'Manager discovery should recognize the installed runtime when a launcher runs from the repository.'
Assert-True ($managerSource.Contains('$normalizedScriptPaths')) 'Manager discovery should match either the checked-in or installed runtime script path.'
Assert-True ($managerSource.Contains("Write-ManagerLog -Event 'instance-registration-reused'")) 'Manager should log when a shared registration reuses a healthy instance.'
Assert-True ($managerSource.Contains('$existingProcessAlive')) 'Manager should preserve a shared instance while one of its assigned processes is alive.'
Assert-True ($managerSource.Contains('$withinStartupWindow')) 'Manager should preserve a concurrent shared registration while its first process is still starting.'
Assert-True ($managerSource.Contains('ownership is ambiguous')) 'Legacy managers without an explicit key must be left untouched because their window ownership is ambiguous.'
Assert-True ($managerSource.Contains('$matchesManagerKey = $hasRequestedManagerKey')) 'Stale-manager recovery must require an exact explicit manager key.'
Assert-True (-not $managerSource.Contains('$hasRequestedManagerKey -or -not $hasAnyManagerKey')) 'Shared stale-manager recovery must not classify an unkeyed legacy process as shared.'
Assert-True ($managerSource.Contains("instance-unregister-kept-live-window")) 'Unregister must preserve a live associated process/window until the normal close check observes it closed.'
Assert-True ($managerSource.Contains('$seenLiveProcessIds')) 'Unregister protection should revalidate previously observed process IDs.'
Assert-True (-not $managerSource.Contains('Stop-CodexAlertProcesses')) 'Manager instance cleanup must not terminate alert dialogs belonging to another manager or window.'

$managerProcess = $null
$contractKey = 'codex-plus-manager-contract-test'
try {
    $managerProcess = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList @(
        '-NoProfile','-ExecutionPolicy','Bypass','-File',$patchScript,'-SkipMain','-StartGlobalManager','-ManagerKey',$contractKey
    )
    $ready = $false
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    do {
        try {
            $status = Send-CodexPlusManagerCommand -Command @{ action='status' } -ConnectTimeoutMilliseconds 150 -ManagerKey $contractKey
            $ready = [bool]$status.ok
        } catch { }
        if (-not $ready) { Start-Sleep -Milliseconds 75 }
    } while (-not $ready -and [DateTime]::UtcNow -lt $deadline)
    Assert-True $ready 'Manager pipe should become ready.'
    $initialStatus = $status

    $registration = Send-CodexPlusManagerCommand -ManagerKey $contractKey -Command @{
        action='register'
        launcher_key=$contractKey
        port=29991
        user_data_dir=(Join-Path $env:TEMP 'codex-plus-manager-contract')
    }
    $matchingRegistration = @($registration.instances | Where-Object { $_.launcher_key -eq $contractKey })
    Assert-True ($registration.ok -and $matchingRegistration.Count -eq 1) 'Manager should register one exact instance identity.'
    Assert-True ($registration.instance_count -ge ([int]$initialStatus.instance_count + 1)) 'Manager status should include the new instance without discarding existing instances.'
    Assert-True ($matchingRegistration[0].launcher_key -eq $contractKey) 'Manager status should return the registered launcher key.'

    $unregistered = Send-CodexPlusManagerCommand -Command @{ action='unregister'; launcher_key=$contractKey } -ManagerKey $contractKey
    $matchingAfterUnregister = @($unregistered.instances | Where-Object { $_.launcher_key -eq $contractKey })
    Assert-True ($unregistered.ok -and $matchingAfterUnregister.Count -eq 0) 'Manager should unregister the exact requested identity.'

    if ([int]$initialStatus.instance_count -eq 0) {
        Wait-Process -Id $managerProcess.Id -Timeout 10 -ErrorAction SilentlyContinue
        Assert-True (-not [bool](Get-Process -Id $managerProcess.Id -ErrorAction SilentlyContinue)) 'Manager should exit five seconds after its final managed instance is removed.'
    }
} finally {
    try { Send-CodexPlusManagerCommand -Command @{ action='unregister'; launcher_key=$contractKey } -ConnectTimeoutMilliseconds 100 -ManagerKey $contractKey | Out-Null } catch { }
    if ($managerProcess -and (Get-Process -Id $managerProcess.Id -ErrorAction SilentlyContinue)) {
        Stop-Process -Id $managerProcess.Id -Force -ErrorAction SilentlyContinue
    }
}

Write-Host 'global-manager.tests.ps1 passed'
