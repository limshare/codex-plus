$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$patchScript = Join-Path $repoRoot 'patch.ps1'
. $patchScript -SkipMain

$script:Output = @()

function Write-Host {
    param(
        [Parameter(Position = 0, ValueFromRemainingArguments = $true)]$Object,
        [ConsoleColor]$ForegroundColor
    )
    if ($null -ne $Object) {
        $script:Output += (($Object | ForEach-Object { "$_" }) -join ' ')
    }
}

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

function Assert-Equal {
    param($Expected, $Actual, [string]$Message)
    if ($Expected -ne $Actual) {
        throw "$Message Expected '$Expected', got '$Actual'."
    }
}

$statePath = Get-CodexPlusStatePath
Assert-True ($statePath.EndsWith('Codex Plus\state.json')) 'State path should be under the per-user Codex Plus folder.'
Assert-True ((Get-CodexPlusRuntimeRoot).EndsWith('Codex Plus\runtime')) 'Runtime root should be under LocalAppData.'
Assert-True (-not [bool](Get-Command -Name Get-CodexPlusWatcherTaskName -CommandType Function -ErrorAction SilentlyContinue)) 'Codex runtime patch should not expose watcher task helpers.'
Assert-True (-not [bool](Get-Command -Name Start-CodexPlusWatcher -CommandType Function -ErrorAction SilentlyContinue)) 'Codex runtime patch should not expose a background watcher.'
Assert-True ((Get-CodexPlusAgentUserDataDirectory -AgentKey 'codex-agent-test').EndsWith('Codex Plus\profile\agent-codex-agent-test')) 'Codex agent launches should use a distinct profile namespace.'
Assert-True (Test-CodexPlusAgentLauncherKey -LauncherKey 'codex-agent-test') 'Codex agent launcher keys should be recognized by runtime window management.'
Assert-True (-not (Test-CodexPlusAgentLauncherKey -LauncherKey 'shared')) 'The shared user launcher must not be treated as an agent launcher.'

$tmpRuntimeRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-runtime-copy-test-{0}" -f ([guid]::NewGuid()))
New-Item -ItemType Directory -Force -Path $tmpRuntimeRoot | Out-Null
$oldLocalAppData = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = Join-Path $tmpRuntimeRoot 'LocalAppData'
    $runtimeRoot = Install-CodexPlusRuntimeFiles -SourceRoot $repoRoot
    $requiredRuntimeFiles = @(
        'patch.ps1',
        'src/shared/logging.ps1',
        'src/shared/prompting.ps1',
        'src/shared/asar.ps1',
        'src/codex/detection.ps1',
        'src/codex/new-chat-button.ps1',
        'src/codex/new-window-button.ps1',
        'src/codex/rtl-payload.ps1',
        'src/codex/split-model-effort-selector.ps1',
        'src/codex/open-elsewhere-hider.ps1',
        'src/codex/project-selector-guard.ps1',
        'src/runtime/state.ps1',
        'src/runtime/files.ps1',
        'src/runtime/shortcuts.ps1',
        'src/runtime/launch.ps1',
        'src/runtime/global-manager.ps1',
        'src/runtime/patching.ps1',
        'src/ui/menu.ps1'
    )
    foreach ($requiredRuntimeFile in $requiredRuntimeFiles) {
        Assert-True (Test-Path -LiteralPath (Join-Path $runtimeRoot $requiredRuntimeFile)) "Runtime copy should include '$requiredRuntimeFile'."
    }
    Assert-True (Test-Path -LiteralPath (Get-CodexPlusManagerExecutablePath)) 'Runtime copy should include the versioned named manager executable.'

    $runtimeInstallerBody = (Get-Command -Name Install-CodexPlusRuntimeFiles -CommandType Function).ScriptBlock.ToString()
    Assert-True ($runtimeInstallerBody.Contains('stageRoot')) 'Runtime installation should stage files before replacing the active runtime.'
    Assert-True ($runtimeInstallerBody.Contains('Parser]::ParseFile')) 'Runtime installation should parse staged PowerShell files before commit.'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppData
    if (Test-Path -LiteralPath $tmpRuntimeRoot) {
        Remove-Item -LiteralPath $tmpRuntimeRoot -Recurse -Force
    }
}

$state = New-CodexPlusState -InstallInfo ([pscustomobject]@{
    PackageVersion = '1.2.3'
    InstallLocation = 'C:\Program Files\WindowsApps\OpenAI.Codex_fake'
    AppExe = 'C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\Codex.exe'
}) -Port 18317 -ShortcutBackups @(
    [pscustomobject]@{
        OriginalPath = 'C:\Users\Test\Desktop\Codex.lnk'
        BackupPath = 'C:\Users\Test\AppData\Local\Codex Plus\backups\shortcuts\abc.lnk'
    }
)
Assert-Equal 1 $state.Version 'Codex RTL state should have an explicit manifest version.'
Assert-True ($state.RuntimeRoot.EndsWith('Codex Plus\runtime')) 'Codex RTL state should persist the runtime root.'
Assert-True ($state.LauncherScriptPath.EndsWith('Codex Plus\runtime\launch-codex-plus.vbs')) 'Codex RTL state should persist the launcher script path.'
Assert-Equal 1 @($state.OwnedArtifacts).Count 'Codex RTL state should track owned artifacts explicitly.'
Assert-Equal 'C:\Users\Test\Desktop\Codex.lnk' $state.OwnedArtifacts[0] 'Owned artifacts should include tracked shortcut paths.'

$tmpUserDataRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-user-data-test-{0}" -f ([guid]::NewGuid()))
$oldLocalAppDataForUserData = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = $tmpUserDataRoot
    $launcherShortcutPath = 'C:\Users\Test\Desktop\Codex Plus.lnk'
    $launcherKey = Get-CodexLauncherIdentity -ShortcutPath $launcherShortcutPath
    Assert-True ($launcherKey -match '^[0-9a-f]{64}$') 'Launcher identity should be a stable SHA-256 hex string.'
    Assert-Equal $launcherKey (Get-CodexLauncherIdentity -ShortcutPath $launcherShortcutPath) 'Launcher identity should be stable for the same shortcut path.'
    Assert-Equal (Join-Path $tmpUserDataRoot 'Codex Plus\profile\shared') (Get-CodexPlusUserDataDirectory) 'Default Codex profile path should use the shared profile.'
    Assert-Equal (Join-Path $tmpUserDataRoot 'Codex Plus\profile\shared') (Get-CodexPlusUserDataDirectory -LauncherKey $launcherKey) 'Codex Plus windows should use one shared Electron profile.'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppDataForUserData
    if (Test-Path -LiteralPath $tmpUserDataRoot) {
        Remove-Item -LiteralPath $tmpUserDataRoot -Recurse -Force
    }
}

$launcherScript = New-CodexPlusLauncherScriptContent -PatchScriptPath (Join-Path (Get-CodexPlusRuntimeRoot) 'patch.ps1')
Assert-True ($launcherScript.Contains('powershell.exe')) 'VBS launcher should run PowerShell internally.'
Assert-True ($launcherScript.Contains('-Launch')) 'VBS launcher should call the explicit Codex launch entrypoint.'
Assert-True ($launcherScript.Contains('-ShowLaunchSplash')) 'VBS launcher should start the launch splash helper before Codex appears.'
Assert-True ($launcherScript.Contains('WScript.Arguments(0)')) 'VBS launcher should forward the shortcut-specific launcher identity.'
Assert-True ($launcherScript.Contains('For argumentIndex = 1 To WScript.Arguments.Count - 1')) 'VBS launcher should accept an installer-selected port regardless of shortcut argument position.'
Assert-True ($launcherScript.Contains('-PreferredPort')) 'VBS launcher should forward an installer-selected port to PowerShell.'
Assert-True ($launcherScript.Contains('CODEX_PLUS_REQUESTED_PORT')) 'VBS launcher should inherit an installer-selected port from the Desktop launch environment.'
Assert-True ($launcherScript.Contains('CLng(portFromEnvironment)')) 'VBS launcher should accept environment-selected ports above the signed 16-bit CInt range.'
Assert-True ($launcherScript.Contains('CLng(WScript.Arguments(argumentIndex))')) 'VBS launcher should accept argument-selected ports above the signed 16-bit CInt range.'
Assert-True (-not $launcherScript.Contains('CInt(')) 'VBS launcher should not truncate valid TCP ports to the signed 16-bit CInt range.'
Assert-True ($launcherScript.Contains('CODEX_PLUS_LAUNCHER_KEY')) 'VBS launcher should pass the launcher identity through the process environment.'
Assert-True ($launcherScript -match 'command = command & .* -LauncherKey') 'VBS launcher should pass the scoped launcher identity to the main launch command.'
Assert-True ($launcherScript.Contains('WScript.Arguments(0)')) 'VBS launcher should forward the shortcut-specific launcher identity.'
Assert-True ($launcherScript.Contains('CODEX_PLUS_LAUNCHER_KEY')) 'VBS launcher should pass the launcher identity through the process environment.'
Assert-True ($launcherScript.Contains('Scriptlet.TypeLib')) 'VBS launcher should create a fresh instance identity for each shortcut launch.'
Assert-True ($launcherScript.Contains('instanceKey = launcherKey & "-"')) 'VBS launcher should derive each instance identity from the shortcut identity.'
Assert-True (-not $launcherScript.Contains('dashboard-server.ps1')) 'VBS launcher should leave the dashboard under the global manager.'
Assert-True ($launcherScript.Contains('Chr(34)')) 'VBS launcher should build the quoted patch path using Chr(34).'
Assert-True ($launcherScript -match 'command = "powershell\.exe .* -File " & Chr\(34\) & ".*" & Chr\(34\) & " -Launch"') 'VBS launcher should concatenate the quoted patch path safely.'
Assert-True ($launcherScript.Contains(', 0, False')) 'VBS launcher should hide the window and not wait.'
Assert-Equal 0 ([regex]::Matches($launcherScript, '-StartCloseWatchdog').Count) 'VBS launcher should not create a per-window close watchdog.'

$tmpIconRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-icon-test-{0}" -f ([guid]::NewGuid()))
New-Item -ItemType Directory -Force -Path (Join-Path $tmpIconRoot 'app\resources') | Out-Null
$oldIconLocalAppData = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = Join-Path $tmpIconRoot 'LocalAppData'
    $fakeIcon = Join-Path $tmpIconRoot 'app\resources\icon.ico'
    Set-Content -LiteralPath $fakeIcon -Value 'ico' -Encoding ASCII
    $fakeInstallInfoForIcon = [pscustomobject]@{
        InstallLocation = $tmpIconRoot
        AppExe = Join-Path $tmpIconRoot 'app\Codex.exe'
    }
    Assert-Equal $fakeIcon (Get-CodexIconLocation -InstallInfo $fakeInstallInfoForIcon) 'Icon location should prefer app\resources\icon.ico.'

    $fakeInstallInfoFallback = [pscustomobject]@{
        InstallLocation = 'C:\Missing\OpenAI.Codex'
        AppExe = 'C:\Missing\OpenAI.Codex\app\Codex.exe'
    }
    Assert-Equal "$($fakeInstallInfoFallback.AppExe),0" (Get-CodexIconLocation -InstallInfo $fakeInstallInfoFallback) 'Icon location should fall back to Codex.exe,0 before shell icons.'
} finally {
    $env:LOCALAPPDATA = $oldIconLocalAppData
    if (Test-Path -LiteralPath $tmpIconRoot) { Remove-Item -LiteralPath $tmpIconRoot -Recurse -Force }
}
$installBody = (Get-Command -Name Install-CodexPlusPatch -CommandType Function).ScriptBlock.ToString()
Assert-True ($installBody.Contains('OwnedArtifacts')) 'Patch flow should persist owned artifacts explicitly.'
Assert-True ($installBody.Contains('Codex Plus')) 'Patch flow should create sibling Codex Plus shortcuts.'
Assert-True (-not $installBody.Contains('Install-CodexPlusProtocolHandler')) 'Patch flow should not register an independent Codex Plus launch protocol.'
Assert-True (-not $installBody.Contains('-AllowRestart')) 'Patch flow should not restart or kill an existing Codex process during install.'
Assert-True (-not $installBody.Contains('Start-CodexForRtl')) 'Patch flow should not launch Codex during install.'
Assert-True (-not $installBody.Contains('Invoke-CodexPlusInjection')) 'Patch flow should not inject Codex during install.'
$launchBody = (Get-Command -Name Launch-Codex -CommandType Function).ScriptBlock.ToString()
Assert-True ($launchBody.Contains('Start-CodexForRtl')) 'Codex launch should delegate to the approved-verb launch helper.'
Assert-True ($launchBody.Contains('Register-CodexPlusManagerInstance')) 'Codex launch should register with the independent manager before starting the app.'
Assert-True ($launchBody.Contains('Wait-CodexPlusManagerInstanceTarget')) 'Codex launch should verify that the manager survives until the renderer target appears.'
Assert-True ($launchBody.Contains('Wait-CodexPlusManagerInstanceInjection')) 'Codex launch should gate completion on renderer injection readiness.'
Assert-True ($launchBody.Contains('using one-shot launch injection')) 'Codex launch should fall back to one-shot injection when manager readiness is lost.'
Assert-True ($launchBody.Contains('Invoke-CodexPlusInjection -Port $port -LauncherKey $LauncherKey')) 'Codex launch should fall back to direct Plus injection when manager registration is unavailable.'
$activationBody = (Get-Command -Name Start-CodexPlusApplication -CommandType Function).ScriptBlock.ToString()
Assert-True ($activationBody.Contains('Invoke-CodexPlusAppxActivation')) 'Packaged Codex launches should use AppX activation instead of direct executable launch.'
Assert-True ($activationBody.Contains('appx-activation-failed')) 'Packaged launch failures should be written to the diagnostic log.'
$installInfoBody = (Get-Command -Name Get-CodexInstallInfo -CommandType Function).ScriptBlock.ToString()
Assert-True ($installInfoBody.Contains('AppUserModelId')) 'Codex package detection should expose the AppUserModelId needed for package activation.'
$agentLaunchBody = (Get-Command -Name Launch-CodexAgentWindow -CommandType Function).ScriptBlock.ToString()
Assert-True ($agentLaunchBody.Contains('Get-CodexPlusAvailablePort')) 'Codex agent launch should allocate a fresh debug port.'
Assert-True ($agentLaunchBody.Contains('Get-CodexPlusAgentUserDataDirectory')) 'Codex agent launch should allocate an isolated profile.'
Assert-True ($agentLaunchBody.Contains('-ManagerKey $agentKey')) 'Codex agent launch should register its manager instance under a unique key.'
Assert-True ($agentLaunchBody.Contains('Wait-CodexPlusManagerInstanceTarget')) 'Codex agent launch should wait for the renderer before returning.'
Assert-True ($agentLaunchBody.Contains('Wait-CodexPlusManagerInstanceInjection')) 'Codex agent launch should wait for RTL injection before returning.'
$sharedManagerIdentity = Get-CodexPlusManagerIdentity
$agentManagerIdentity = Get-CodexPlusManagerIdentity -ManagerKey 'codex-agent-identity-test'
Assert-True ($sharedManagerIdentity.PipeName -ne $agentManagerIdentity.PipeName) 'Each debug manager should resolve a manager-key-specific named pipe.'
Assert-True ($sharedManagerIdentity.MutexName -ne $agentManagerIdentity.MutexName) 'Each debug manager should resolve a manager-key-specific mutex.'
Assert-True ($agentLaunchBody.Contains('-StartMinimized')) 'Codex agent launch should start minimized.'
Assert-True ($agentLaunchBody.Contains('CodexPlusAgentLaunch_') -and $agentLaunchBody.Contains('WaitOne([TimeSpan]::FromMinutes(3))')) 'Codex agent launch should serialize port selection through startup readiness.'
Assert-True (-not [bool](Get-Command -Name Watch-CodexCloseToQuit -CommandType Function -ErrorAction SilentlyContinue)) 'The retired per-window polling watchdog should not be loaded.'
$devToolsBody = (Get-Command -Name Get-CodexDevToolsTargets -CommandType Function).ScriptBlock.ToString()
Assert-True ($devToolsBody.Contains('ForEach-Object { $_ }')) 'Codex DevTools target enumeration should flatten multiple page targets.'
Assert-True ($devToolsBody.Contains('Invoke-WebRequest')) 'Codex DevTools target enumeration should read the raw target-list response.'
Assert-True ($devToolsBody.Contains('ConvertFrom-Json')) 'Codex DevTools target enumeration should parse each target independently.'
$nativeNewWindowBody = (Get-Command -Name Open-CodexNativeNewWindow -CommandType Function).ScriptBlock.ToString()
$launchSource = Get-Content -Raw (Join-Path $repoRoot 'src\runtime\launch.ps1')
Assert-True ($launchSource.Contains('IsWindowMinimized')) 'Native window diagnostics should expose minimized state for agent-launch verification.'
Assert-True ($nativeNewWindowBody.Contains("{ '/' }")) 'Shortcut launches should open the same safe home route as the working in-app New window button.'
Assert-True (-not $nativeNewWindowBody.Contains('data-app-action-sidebar-thread-id')) 'Shortcut launches should not infer a native route from compound DOM thread keys.'
Assert-True (-not $nativeNewWindowBody.Contains('00000000-0000-0000-0000-000000000000')) 'Shortcut launches should not fabricate a conversation id.'
$splashIconBody = (Get-Command -Name Get-CodexLaunchSplashIcon -CommandType Function).ScriptBlock.ToString()
Assert-True ($splashIconBody.Contains('Get-CodexIconLocation')) 'Launch splash should reuse the same icon source as the desktop launcher.'
Assert-True ($splashIconBody.Contains('Add-Type -AssemblyName System.Drawing')) 'Launch splash icon loading should explicitly load System.Drawing before extracting icons.'
$splashIconSourceBody = (Get-Command -Name Get-CodexLaunchSplashIconSource -CommandType Function).ScriptBlock.ToString()
Assert-True ($splashIconSourceBody.Contains('CreateBitmapSourceFromHIcon')) 'Launch splash should convert the Codex icon into a clean WPF image source.'
Assert-True ($splashIconSourceBody.Contains('FormatConvertedBitmap')) 'Launch splash should normalize the icon bitmap before recoloring it.'
Assert-True ($splashIconSourceBody.Contains('$pixels[$i] = 255')) 'Launch splash should recolor visible icon pixels to white.'
Assert-True ($splashIconSourceBody.Contains('$whiteBitmap.Freeze()')) 'Launch splash bitmap source should be frozen before it is handed to the WPF image control.'
$splashBody = (Get-Command -Name Show-CodexLaunchSplash -CommandType Function).ScriptBlock.ToString()
Assert-True ($splashBody.Contains('[System.Windows.Window]::new()')) 'Launch splash should render through WPF for cleaner transparency.'
Assert-True ($splashBody.Contains('AllowsTransparency = $true')) 'Launch splash should use true alpha transparency instead of a color key.'
Assert-True ($splashBody.Contains('Background = [System.Windows.Media.Brushes]::Transparent')) 'Launch splash background should stay fully transparent.'
Assert-True ($splashBody.Contains('[System.Windows.Controls.Image]')) 'Launch splash should render the Codex icon directly.'
Assert-True ($splashBody.Contains('Text = ''Plus''')) 'Launch splash should add a Plus wordmark next to the icon.'
Assert-True ($splashBody.Contains('$image.Width = 36')) 'Launch splash should keep the icon at the original compact size.'
Assert-True ($splashBody.Contains('$text.FontSize = 28')) 'Launch splash should keep the Plus label at the original compact size.'
Assert-True ($splashBody.Contains('DoubleAnimation')) 'Launch splash should animate the icon while Codex is loading.'
Assert-True ($splashBody.Contains('RepeatBehavior]::Forever')) 'Launch splash icon animation should loop until the Codex window is visible.'
Assert-True ($splashBody.Contains('Wait-CodexPlusManagerInstanceInjection')) 'Launch splash should close itself when renderer injection becomes ready.'
$desktopProcessNames = @(Get-CodexDesktopProcessNames)
Assert-Equal 2 @($desktopProcessNames).Count 'Desktop process lookup should include the two supported Codex executable names by default.'
Assert-Equal 'ChatGPT.exe' $desktopProcessNames[0] 'Desktop process lookup should prefer ChatGPT.exe first by default.'
Assert-Equal 'Codex.exe' $desktopProcessNames[1] 'Desktop process lookup should keep Codex.exe as a fallback process name.'
$scopedDesktopProcessNames = @(Get-CodexDesktopProcessNames -PreferredExeName 'CustomCodex.exe')
Assert-Equal 3 @($scopedDesktopProcessNames).Count 'Desktop process lookup should prepend a custom installed executable name without dropping the defaults.'
Assert-Equal 'CustomCodex.exe' $scopedDesktopProcessNames[0] 'Desktop process lookup should query the installed executable name first when it differs from the defaults.'
Assert-Equal "Name = 'ChatGPT.exe' OR Name = 'Codex.exe'" (Get-CodexDesktopProcessNameFilter -Names @('ChatGPT.exe', 'Codex.exe')) 'Desktop process lookup should build a WMI filter that only asks for the supported process names.'
$desktopProcessBody = (Get-Command -Name Get-CodexDesktopProcesses -CommandType Function).ScriptBlock.ToString()
Assert-True ($desktopProcessBody.Contains('-Filter $nameFilter')) 'Desktop process lookup should narrow the WMI query to the expected process names.'
Assert-True ($desktopProcessBody.Contains('-OperationTimeoutSec 3')) 'Desktop process lookup should bound the WMI query so splash helpers cannot hang indefinitely.'
Assert-True ($desktopProcessBody.Contains('catch')) 'Desktop process lookup should fail closed when the WMI query stalls or errors.'
$sidebarPayload = Get-CodexSidebarPagingPayload
Assert-True ($sidebarPayload.Contains('appendThreadTimestampToLabel')) 'Sidebar payload should keep the inline modified-time formatter centralized.'
Assert-True ($sidebarPayload.Contains("return elapsedMinutes + 'm'")) 'Sidebar payload should format modified times with concise relative minute labels.'
Assert-True ($sidebarPayload.Contains('THREAD_BASE_LABEL_ATTR')) 'Sidebar payload should preserve the original row label before appending modified time.'
Assert-True ($sidebarPayload.Contains('getLiveSidebarCatalog')) 'Sidebar payload should read thread data from the live Codex app state.'
Assert-True ($sidebarPayload.Contains('cachedBindings')) 'Sidebar payload should discover the live Codex thread bindings structurally.'
Assert-True ($sidebarPayload.Contains('threadKeys')) 'Sidebar payload should use live thread keys for ordering.'
Assert-True ($sidebarPayload.Contains('Array.from(liveCatalogCache?.records?.keys?.() || [])')) 'Sidebar payload should include binding-backed threads when the live key list lags.'
Assert-True ($sidebarPayload.Contains('threadAttentionStateByKey')) 'Sidebar payload should use the authoritative attention map for unread state.'
Assert-True ($sidebarPayload.Contains("resolvedTitle || (unread ? 'Unread thread' : '')") -or $sidebarPayload.Contains("resolvedTitle || (isUnread ? 'Unread thread' : '')")) 'Unread unloaded threads should remain visible until their native title mounts.'
Assert-True ($sidebarPayload.Contains('isInteractiveRowButtonHost')) 'Sidebar payload should preserve full-row ::before hit targets on interactive row buttons.'
Assert-True ($sidebarPayload.Contains('syncSidebarNavFold')) 'Sidebar payload should fold Dot/Space/Code Review/Plugins/More under a collapsible Navigation heading.'
$newWindowPayload = Get-CodexNewWindowButtonPayload
Assert-True ($newWindowPayload.Contains('invokeNativeNewWindowMenuItem')) 'New window button payload should invoke the native ApplicationMenu New Window command.'
Assert-True ($sidebarPayload.Contains('projectGroups')) 'Sidebar payload should use live project groups for project ordering.'
Assert-True ($sidebarPayload.Contains('threadRecencyAtByKey')) 'Sidebar payload should use live thread recency for timestamp fallbacks.'
Assert-True ($sidebarPayload.Contains('conversation.updatedAt')) 'Sidebar payload should use live conversation update times.'
Assert-True ($sidebarPayload.Contains('conversation.recencyAt')) 'Sidebar payload should preserve Codex activity recency separately from metadata update time.'
Assert-True ($sidebarPayload.Contains('record.recencyAt')) 'Sidebar payload should read the live activity recency field when rendering timestamps.'
Assert-True ($sidebarPayload.Contains('getConversationTurnActivityTimestampMs(record)')) 'Sidebar timestamps should include the latest turn and message activity timestamps.'
Assert-True ($sidebarPayload.Contains('getLiveThreadTimestampMsById')) 'Native task timestamps should resolve the matching live thread record.'
Assert-True ($sidebarPayload.Contains('const liveTimestamp = getLiveThreadTimestampMsById(catalog, threadId);')) 'Native Tasks should use the same live update time source as synthetic Recents.'
Assert-True ($sidebarPayload.Contains('NATIVE_TIMESTAMP_ELEMENT_ATTR')) 'Sidebar payload should render timestamps as dedicated row elements.'
Assert-True ($sidebarPayload.Contains('inline-flex shrink-0 items-center whitespace-nowrap text-xs text-token-text-tertiary')) 'Sidebar payload should match the task timestamp flex styling.'
Assert-True ($sidebarPayload.Contains("timestampElement.style.position = 'absolute'")) 'Sidebar timestamps should be pinned to the visual right edge independently of bidi flex order.'
Assert-True ($sidebarPayload.Contains("timestampElement.style.top = '50%'")) 'Sidebar timestamps should be vertically centered within their row.'
Assert-True ($sidebarPayload.Contains("timestampElement.style.transform = 'translateY(-50%)'")) 'Sidebar timestamps should remain flush with the row text vertically.'
Assert-True ($sidebarPayload.Contains("timestampElement.style.right = isSyntheticRecentRow(row) ? '12px' : '0'")) 'Sidebar timestamps should use the tuned Recents edge inset.'
Assert-True ($sidebarPayload.Contains("timestampElement.style.backgroundColor = 'transparent'")) 'Sidebar timestamps should not paint a solid background over row hover states.'
Assert-True ($sidebarPayload.Contains("const THREAD_TIMESTAMP_GUTTER = '2.75rem'")) 'Sidebar titles should reserve the original right-side timestamp gutter.'
Assert-True ($sidebarPayload.Contains("titleElement.style.paddingRight = hasTimestamp ? THREAD_TIMESTAMP_GUTTER : ''")) 'Working or unread rows should preserve the timestamp gutter while its label is hidden.'
Assert-True ($sidebarPayload.Contains('const hasTimestamp = Boolean(normalizeText(labelRow.getAttribute(THREAD_TIMESTAMP_ATTR))) || hidden')) 'Pinned rows without timestamp metadata should still reserve space when working or unread.'
Assert-True ($sidebarPayload.Contains("titleElement.style.boxSizing = 'border-box'")) 'Sidebar title gutters should stay inside the measured title width.'
Assert-True ($sidebarPayload.Contains("titleHost.classList.toggle('pr-6'")) 'Sidebar payload should keep thread and task timestamps inset from the row edge.'
Assert-True ($sidebarPayload.Contains("titleHost.style.paddingRight = isThreadSidebarRow(row) ? '24px' : ''")) 'Project-thread timestamps should reserve the same right-side status inset as Recents.'
Assert-True ($sidebarPayload.Contains('ancestor.classList.remove(''pl-2'', ''pl-6'')')) 'Synthetic Recents rows should clear inherited project-thread indentation from their ancestors.'
Assert-True ($sidebarPayload.Contains('!ancestor.hasAttribute(SYNTHETIC_LIST_ATTR)')) 'Synthetic Recents indentation normalization should stop at the Recents list boundary.'
Assert-True ($sidebarPayload.Contains('THREAD_UNREAD_INDICATOR_ATTR')) 'Sidebar payload should identify owned unread indicators on synthetic rows.'
Assert-True ($sidebarPayload.Contains('syncThreadUnreadIndicator')) 'Sidebar payload should mirror unread indicators from matching native thread rows.'
Assert-True ($sidebarPayload.Contains('function getNativeThreadUnreadIndicator(row)')) 'Sidebar payload should locate the native unread dot cloned into a synthetic row.'
Assert-True ($sidebarPayload.Contains('if (isSyntheticRecentRow(row))')) 'Unread reconciliation should remove native dots copied into synthetic Recents rows.'
Assert-True ($sidebarPayload.Contains('clonedNativeIndicator.remove()')) 'Synthetic Recents should show only the Plus-owned unread indicator.'
Assert-True ($sidebarPayload.Contains('getTaskbarUnreadThreadIds')) 'Sidebar payload should derive the taskbar badge from deduplicated unread thread ids.'
Assert-True ($sidebarPayload.Contains('cachedTaskbarUnreadThreadIds')) 'Taskbar badge updates should reuse the unread catalog cached during sidebar reconciliation.'
Assert-True ($sidebarPayload.Contains('entry?.unread === true')) 'Taskbar unread state should use the live catalog unread decision.'
Assert-True ($sidebarPayload.Contains('...nativeThreadUnreadStateCache')) 'Taskbar unread state should reuse the native unread cache without rescanning React fibers from the badge timer.'
Assert-True (-not ($sidebarPayload.Contains('for (const row of getNativeThreadRows())')) -or $sidebarPayload.IndexOf('for (const row of getNativeThreadRows())') -gt $sidebarPayload.IndexOf('function getTaskbarUnreadThreadIds')) 'Taskbar badge updates should not scan every native row from the hot badge path.'
Assert-True ($sidebarPayload.Contains('window.setTimeout(updateCodexTaskbarBadge, 0)')) 'Taskbar badge updates should not depend on requestAnimationFrame while Codex is backgrounded.'
Assert-True ($sidebarPayload.Contains('getTaskbarUnreadCount')) 'Sidebar payload should expose the taskbar unread count for live diagnostics.'
Assert-True ($sidebarPayload.Contains('positionSyntheticStatusIndicator')) 'Synthetic status indicators should stay out of the title flex row so timestamps keep a shared edge.'
Assert-True ($sidebarPayload.Contains("indicator.style.position = 'absolute'")) 'Synthetic unread indicators should be absolutely positioned at the row edge.'
Assert-True ($sidebarPayload.Contains("var(--vscode-textLink-foreground, #3794ff)")) 'Synthetic unread dots should remain visible when the Codex theme token is unavailable.'
Assert-True ($sidebarPayload.Contains('positionNativeThreadStatusSlot')) 'Native status slots should not reserve flex width beside thread timestamps.'
Assert-True ($sidebarPayload.Contains('conversation.hasUnreadTurn !== undefined')) 'Synthetic unread state should honor an explicit live read state.'
Assert-True ($sidebarPayload.Contains('conversation.unreadCount !== undefined')) 'Synthetic unread state should honor an explicit live unread count.'
Assert-True (-not ($sidebarPayload.Contains('previous.hasUnreadTurn || conversation.hasUnreadTurn || conversation.unread'))) 'Synthetic unread state should not preserve a stale unread flag forever.'
Assert-True (-not ($sidebarPayload.Contains('Math.max(Number(previous.unreadCount || 0), Number(conversation.unreadCount || 0))'))) 'Synthetic unread state should not preserve a stale unread count forever.'
Assert-True ($sidebarPayload.Contains('isUnreadSyntheticThreadRow')) 'Sidebar payload should identify unread synthetic thread rows for visibility.'
Assert-True ($sidebarPayload.Contains('visibleTreeRoots')) 'Sidebar payload should keep entire conversation trees visible when expanding the Threads window.'
Assert-True ($sidebarPayload.Contains('remainingHiddenGroups')) 'Sidebar payload should keep non-unread conversation groups behind the Threads pager.'
Assert-True ($sidebarPayload.Contains('__codexPlusLastPointerActivationAt')) 'Sidebar pager activation should guard pointer and click events across re-renders.'
Assert-True (-not ($sidebarPayload.Contains('Get-CodexRecentThreadSnapshot'))) 'Sidebar payload should not call the removed state DB thread snapshot.'
Assert-True (-not ($sidebarPayload.Contains('PROJECT_TIMESTAMPS'))) 'Sidebar payload should not embed project timestamp snapshots.'
Assert-True ($sidebarPayload.Contains('titleElement.textContent = renderedBaseLabel')) 'Sidebar payload should reset the title text before rendering its inline metadata.'
Assert-True (-not ($sidebarPayload.Contains('data-codex-plus-thread-timestamp-suffix'))) 'Sidebar payload should render modified times inline instead of a separate suffix span.'
Assert-True ($sidebarPayload.Contains('pendingSyntheticThreadId')) 'Synthetic navigation should keep the clicked thread selected while native row reconciliation catches up.'
Assert-True ($sidebarPayload.Contains('function getSyntheticThreadActiveBackgroundTargets')) 'Synthetic thread selection should discover every visible button in a cloned row.'
Assert-True ($sidebarPayload.Contains('syncSyntheticThreadActiveBackground(row, active)')) 'Synthetic thread selection should apply its background to the synthetic wrapper and visible buttons.'
Assert-True ($sidebarPayload.Contains("target.classList.toggle('bg-primary-ghost-hover', active)")) 'Synthetic thread selection should use Codex''s persistent native selected background class.'

$roots = @(Get-CodexShortcutSearchRoots)
Assert-True ($roots -contains (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs')) 'Shortcut search should include user Start Menu programs.'
Assert-True ($roots -contains (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs')) 'Shortcut search should include all-users Start Menu programs.'
Assert-True ($roots -contains (Join-Path $env:USERPROFILE 'Desktop')) 'Shortcut search should include user Desktop.'
Assert-True ($roots -contains (Join-Path $env:PUBLIC 'Desktop')) 'Shortcut search should include public Desktop.'
Assert-True ($roots -contains (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar')) 'Shortcut search should include normal taskbar pinned shortcut folder.'

$fakeCodexShortcut = [pscustomobject]@{
    Path = 'C:\Users\Test\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Codex.lnk'
    Name = 'Codex.lnk'
    Exists = $true
    IsLink = $true
    IsWritable = $true
    TargetPath = 'C:\Program Files\WindowsApps\OpenAI.Codex_1.0.0.0_x64__2p2nqsd0c76g0\app\Codex.exe'
    Arguments = ''
}
$ambiguousShortcut = [pscustomobject]@{
    Path = 'C:\Users\Test\Desktop\Notes.lnk'
    Name = 'Notes.lnk'
    Exists = $true
    IsLink = $true
    IsWritable = $true
    TargetPath = 'C:\Windows\notepad.exe'
    Arguments = ''
}
$missingShortcut = [pscustomobject]@{
    Path = 'C:\Missing\Codex.lnk'
    Name = 'Codex.lnk'
    Exists = $false
    IsLink = $true
    IsWritable = $false
    TargetPath = ''
    Arguments = ''
}
$codexFolderOnlyShortcut = [pscustomobject]@{
    Path = 'C:\Users\Test\Documents\Codex\Notes.lnk'
    Name = 'Notes.lnk'
    Exists = $true
    IsLink = $true
    IsWritable = $true
    TargetPath = 'C:\Windows\notepad.exe'
    Arguments = ''
}
Assert-True (Test-CodexShortcutCandidate -Shortcut $fakeCodexShortcut) 'Writable Codex lnk shortcuts should be recognized as Codex shortcut candidates.'
Assert-True (-not (Test-CodexShortcutCandidate -Shortcut $ambiguousShortcut)) 'Ambiguous non-Codex shortcuts should not be recognized as Codex shortcut candidates.'
    Assert-True (Test-CodexShortcutSeedable -Shortcut $fakeCodexShortcut) 'Writable Codex lnk shortcuts should seed sibling Codex Plus shortcuts.'
    Assert-True (-not (Test-CodexShortcutSeedable -Shortcut $ambiguousShortcut)) 'Ambiguous non-Codex shortcuts should not seed sibling Codex Plus shortcuts.'
    Assert-True (-not (Test-CodexShortcutSeedable -Shortcut $missingShortcut)) 'Missing shortcuts should not seed sibling Codex Plus shortcuts.'
Assert-True (-not (Test-CodexShortcutSeedable -Shortcut $codexFolderOnlyShortcut)) 'A parent folder named Codex should not make an unrelated shortcut seedable.'
Assert-Equal 'C:\Users\Test\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Codex Plus.lnk' (Get-CodexSiblingRtlShortcutPath -ShortcutPath $fakeCodexShortcut.Path) 'Sibling Codex Plus path should be derived next to the source shortcut.'
Assert-Equal 'C:\Users\Test\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\OpenAI\Codex Plus.lnk' (Get-CodexSiblingRtlShortcutPath -ShortcutPath 'C:\Users\Test\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\OpenAI\Codex.lnk') 'Sibling Codex Plus path should stay inside nested Start Menu folders.'
Assert-Equal (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Codex Plus.lnk') (Get-CodexPlusShortcutPath) 'Canonical user Start Menu Codex Plus path should target the user Programs folder.'

$tmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-shortcut-test-{0}" -f ([guid]::NewGuid()))
New-Item -ItemType Directory -Force -Path $tmpRoot | Out-Null
$oldLocalAppData = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = Join-Path $tmpRoot 'LocalAppData'
    $sourceShortcutPath = Join-Path $tmpRoot 'Codex.lnk'
    Set-Content -LiteralPath $sourceShortcutPath -Value 'original shortcut bytes' -Encoding ASCII
    $realShortcut = [pscustomobject]@{
        Path = $sourceShortcutPath
        Name = 'Codex.lnk'
        Exists = $true
        IsLink = $true
        IsWritable = $true
        TargetPath = 'C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\Codex.exe'
        Arguments = ''
    }
    $rtlShortcutPath = Get-CodexSiblingRtlShortcutPath -ShortcutPath $sourceShortcutPath
    $realSpec = New-CodexLauncherShortcutSpec -ShortcutPath $sourceShortcutPath -InstallInfo ([pscustomobject]@{
        InstallLocation = $tmpRoot
        AppExe = Join-Path $tmpRoot 'Codex.exe'
    })
    Assert-Equal (Get-CodexLauncherIdentity -ShortcutPath $sourceShortcutPath) $realSpec.LauncherKey 'Shortcut spec should carry the launcher identity.'
    Assert-True ($realSpec.Arguments -match [regex]::Escape($realSpec.LauncherKey)) 'Shortcut spec should pass the launcher identity to the VBS launcher.'
    New-CodexParallelRtlShortcut -SourceShortcut $realShortcut -Spec $realSpec | Out-Null
    Assert-True (Test-Path -LiteralPath $rtlShortcutPath) 'Parallel Codex Plus shortcut should be created next to the source shortcut.'
    Assert-Equal 'original shortcut bytes' (Get-Content -LiteralPath $sourceShortcutPath -Raw).Trim() 'Creating a parallel Codex Plus shortcut should not modify the original Codex shortcut.'
    Assert-True (Test-CodexPlusOwnedShortcut -ShortcutPath $rtlShortcutPath) 'Created sibling Codex Plus shortcut should be Codex Plus-owned.'

    New-CodexParallelRtlShortcut -SourceShortcut $realShortcut -Spec $realSpec | Out-Null
    Assert-True (Test-Path -LiteralPath $rtlShortcutPath) 'Re-running patch should refresh an existing owned Codex Plus shortcut in place.'

    $foreignRoot = Join-Path $tmpRoot 'foreign'
    New-Item -ItemType Directory -Force -Path $foreignRoot | Out-Null
    $foreignSourceShortcutPath = Join-Path $foreignRoot 'Codex.lnk'
    Set-Content -LiteralPath $foreignSourceShortcutPath -Value 'foreign shortcut bytes' -Encoding ASCII
    $foreignRtlShortcutPath = Get-CodexSiblingRtlShortcutPath -ShortcutPath $foreignSourceShortcutPath
    Set-Content -LiteralPath $foreignRtlShortcutPath -Value 'not-owned' -Encoding ASCII
    $foreignShortcut = [pscustomobject]@{
        Path = $foreignSourceShortcutPath
        Name = 'Codex.lnk'
        Exists = $true
        IsLink = $true
        IsWritable = $true
        TargetPath = 'C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\Codex.exe'
        Arguments = ''
    }
    Assert-True (-not (Install-CodexParallelRtlShortcutIfPossible -SourceShortcut $foreignShortcut -Spec $realSpec)) 'Patch should not overwrite a non-owned sibling Codex Plus shortcut.'
    Assert-Equal 'not-owned' (Get-Content -LiteralPath $foreignRtlShortcutPath -Raw).Trim() 'Patch should leave a non-owned sibling Codex RTL shortcut untouched.'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppData
    if (Test-Path -LiteralPath $tmpRoot) {
        Remove-Item -LiteralPath $tmpRoot -Recurse -Force
    }
}

$tmpInstallRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-install-test-{0}" -f ([guid]::NewGuid()))
New-Item -ItemType Directory -Force -Path $tmpInstallRoot | Out-Null
$oldLocalAppData = $env:LOCALAPPDATA
$oldAppData = $env:APPDATA
$oldProgramData = $env:ProgramData
$oldUserProfile = $env:USERPROFILE
$oldPublic = $env:PUBLIC
try {
    $env:LOCALAPPDATA = Join-Path $tmpInstallRoot 'LocalAppData'
    $env:APPDATA = Join-Path $tmpInstallRoot 'AppData\Roaming'
    $env:ProgramData = Join-Path $tmpInstallRoot 'ProgramData'
    $env:USERPROFILE = Join-Path $tmpInstallRoot 'UserProfile'
    $env:PUBLIC = Join-Path $tmpInstallRoot 'Public'
    $script:Output = @()
    $script:StartedProcesses = @()
    $script:MockCodexProcesses = @()

    $fakeInstallRoot = Join-Path $tmpInstallRoot 'WindowsApps\OpenAI.Codex_fake'
    $fakeAppExe = Join-Path $fakeInstallRoot 'app\Codex.exe'
    $fakeIcon = Join-Path $fakeInstallRoot 'app\resources\icon.ico'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $fakeAppExe) | Out-Null
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $fakeIcon) | Out-Null
    Set-Content -LiteralPath $fakeAppExe -Value 'exe' -Encoding ASCII
    Set-Content -LiteralPath $fakeIcon -Value 'ico' -Encoding ASCII

    New-Item -ItemType Directory -Force -Path (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs') | Out-Null

    function Get-CodexInstallInfo {
        [pscustomobject]@{
            PackageFound = $true
            PackageVersion = '1.2.3'
            InstallLocation = $fakeInstallRoot
            AppExe = $fakeAppExe
        }
    }
    function Install-CodexPlusRuntimeFiles { param([string]$SourceRoot) return (Get-CodexPlusRuntimeRoot) }
    function Get-CodexShortcutInventory { @() }
    function Read-CodexPlusState { $null }
    function Save-CodexPlusState { param($State) $script:SavedState = $State }
    function Wait-CodexWindowTitleSync { param([int]$Port, [string]$LauncherKey, [int]$TimeoutSeconds = 15) $true }
    function Start-CodexForRtl {
        param($Inspection, [int]$Port, [switch]$AllowRestart)
        $script:StartedProcesses += 'rtl'
        'started'
    }
    function Invoke-CodexPlusInjection { param([int]$Port) $true }
    Install-CodexPlusPatch

    $fallbackStartMenuShortcut = Get-CodexPlusShortcutPath
    Assert-True (Test-Path -LiteralPath $fallbackStartMenuShortcut) 'Patch should always create a user Start Menu Codex Plus shortcut even when no seedable Codex shortcut exists there.'
    Assert-True (Test-CodexPlusOwnedShortcut -ShortcutPath $fallbackStartMenuShortcut) 'Fallback user Start Menu Codex Plus shortcut should be Codex Plus-owned.'
    Assert-True (@($script:SavedState.OwnedArtifacts) -contains $fallbackStartMenuShortcut) 'Saved state should track the fallback user Start Menu Codex Plus shortcut.'
    Assert-True (($script:Output -join "`n") -match 'Codex Plus launcher installed\.') 'Patch wording should start with a clear success summary.'
    Assert-True (($script:Output -join "`n") -match 'Created or refreshed 2 Codex Plus shortcut') 'Patch wording should count the fallback Start Menu Codex Plus shortcut creation.'
    Assert-True (($script:Output -join "`n") -match 'Skipped 0 candidate location') 'Patch wording should report skipped shortcut locations clearly.'
    Assert-True (($script:Output -join "`n") -match 'Launch Codex using a Codex Plus shortcut') 'Patch wording should tell the user how to start the patched app.'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppData
    $env:APPDATA = $oldAppData
    $env:ProgramData = $oldProgramData
    $env:USERPROFILE = $oldUserProfile
    $env:PUBLIC = $oldPublic
    if (Test-Path -LiteralPath $tmpInstallRoot) {
        Remove-Item -LiteralPath $tmpInstallRoot -Recurse -Force
    }
}

. $patchScript -SkipMain

$tmpRestoreRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-restore-test-{0}" -f ([guid]::NewGuid()))
New-Item -ItemType Directory -Force -Path $tmpRestoreRoot | Out-Null
$oldLocalAppData = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = Join-Path $tmpRestoreRoot 'LocalAppData'
    $script:Output = @()
    $script:StartedProcesses = @()
    $script:MockCodexProcesses = @(
        [pscustomobject]@{
            ProcessId = 321
            ExecutablePath = Join-Path $tmpRestoreRoot 'Codex.exe'
            CommandLine = '"C:\Fake\Codex.exe" --remote-debugging-port=18317 --remote-debugging-address=127.0.0.1'
        }
    )

    $launcherScriptPath = Get-CodexPlusLauncherScriptPath
    $launcherScriptDir = Split-Path -Parent $launcherScriptPath
    New-Item -ItemType Directory -Force -Path $launcherScriptDir | Out-Null
    Set-Content -LiteralPath $launcherScriptPath -Value 'launcher' -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $tmpRestoreRoot 'Codex.exe') -Value 'exe' -Encoding ASCII

    $originalShortcutPath = Join-Path $tmpRestoreRoot 'Desktop\Codex.lnk'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $originalShortcutPath) | Out-Null
    Set-Content -LiteralPath $originalShortcutPath -Value 'original codex shortcut bytes' -Encoding ASCII

    $ownedShortcutPath = Join-Path $tmpRestoreRoot 'Desktop\Codex Plus.lnk'
    $ownedShortcutDir = Split-Path -Parent $ownedShortcutPath
    New-Item -ItemType Directory -Force -Path $ownedShortcutDir | Out-Null
    $ownedShortcutSpec = New-CodexLauncherShortcutSpec -ShortcutPath $ownedShortcutPath -InstallInfo ([pscustomobject]@{
        InstallLocation = $tmpRestoreRoot
        AppExe = Join-Path $tmpRestoreRoot 'Codex.exe'
    })
    New-CodexLauncherShortcut -ShortcutPath $ownedShortcutPath -Spec $ownedShortcutSpec

    function Get-CodexDesktopProcesses { @($script:MockCodexProcesses) }
    function Stop-CodexDesktopProcesses { $script:MockCodexProcesses = @() }
    function Start-Process {
        param(
            [string]$FilePath,
            [object[]]$ArgumentList,
            [string]$WorkingDirectory
        )
        $script:StartedProcesses += [pscustomobject]@{
            FilePath = $FilePath
            ArgumentList = if ($PSBoundParameters.ContainsKey('ArgumentList')) { @($ArgumentList) } else { @() }
            HasArgumentList = $PSBoundParameters.ContainsKey('ArgumentList')
            WorkingDirectory = $WorkingDirectory
        }
    }

    $backupRoot = Join-Path $tmpRestoreRoot 'backups'
    New-Item -ItemType Directory -Force -Path $backupRoot | Out-Null

    $goodBackupPath = Join-Path $backupRoot 'good.lnk'
    Set-Content -LiteralPath $goodBackupPath -Value 'original good shortcut bytes' -Encoding ASCII
    $goodOriginalPath = Join-Path $tmpRestoreRoot 'Restored\Codex.lnk'

    $badBackupPath = Join-Path $backupRoot 'bad.lnk'
    Set-Content -LiteralPath $badBackupPath -Value 'original bad shortcut bytes' -Encoding ASCII
    $badParentPath = Join-Path $tmpRestoreRoot 'blocked-parent'
    Set-Content -LiteralPath $badParentPath -Value 'not a directory' -Encoding ASCII
    $badOriginalPath = Join-Path $badParentPath 'Codex.lnk'

    $state = [pscustomobject]@{
        Version = 1
        Port = 18317
        PackageVersion = '1.2.3'
        InstallLocation = $tmpRestoreRoot
        AppExe = Join-Path $tmpRestoreRoot 'Codex.exe'
        RuntimeRoot = Get-CodexPlusRuntimeRoot
        LauncherScriptPath = $launcherScriptPath
        ShortcutBackups = @(
            [pscustomobject]@{
                OriginalPath = $goodOriginalPath
                BackupPath = $goodBackupPath
            },
            [pscustomobject]@{
                OriginalPath = $badOriginalPath
                BackupPath = $badBackupPath
            }
        )
        OwnedArtifacts = @($ownedShortcutPath)
        UpdatedAt = [DateTimeOffset]::Now.ToString('o')
    }
    Save-CodexPlusState -State $state

    Restore-CodexPlusPatch

    Assert-Equal 'original codex shortcut bytes' (Get-Content -LiteralPath $originalShortcutPath -Raw).Trim() 'Restore patch should leave the original Codex shortcut untouched.'
    Assert-Equal 'original good shortcut bytes' (Get-Content -LiteralPath $goodOriginalPath -Raw).Trim() 'Restore patch should restore backups that can be copied successfully.'
    Assert-True (-not (Test-Path -LiteralPath $ownedShortcutPath)) 'Restore patch should still remove owned shortcuts after one backup restore fails.'
    Assert-True (-not (Test-Path -LiteralPath $launcherScriptPath)) 'Restore patch should still remove the launcher script after one backup restore fails.'
    Assert-True (-not (Test-Path -LiteralPath (Get-CodexPlusStatePath))) 'Restore patch should still remove the state file after one backup restore fails.'
    Assert-Equal 1 @($script:StartedProcesses).Count 'Restore should restart Codex normally when the patched RTL session is currently running.'
    Assert-Equal (Join-Path $tmpRestoreRoot 'Codex.exe') $script:StartedProcesses[0].FilePath 'Restore restart should use the normal Codex executable path.'
    Assert-True (-not $script:StartedProcesses[0].HasArgumentList) 'Restore restart should omit normal-launch ArgumentList entirely.'
    Assert-Equal 0 @($script:StartedProcesses[0].ArgumentList).Count 'Restore restart should not reuse RTL debug arguments.'
    Assert-True (($script:Output -join "`n") -match 'Codex Plus runtime removed\.') 'Restore wording should start with a clear success summary.'
    Assert-True (($script:Output -join "`n") -match 'Restored 1 shortcut backup') 'Restore wording should clearly count restored shortcut backups.'
    Assert-True (($script:Output -join "`n") -match 'Removed 1 owned Codex Plus shortcut') 'Restore wording should clearly count removed owned shortcuts.'
    Assert-True (($script:Output -join "`n") -match 'Restarted Codex in normal mode\.') 'Restore wording should mention the automatic normal restart on its own line.'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppData
    if (Test-Path -LiteralPath $tmpRestoreRoot) {
        Remove-Item -LiteralPath $tmpRestoreRoot -Recurse -Force
    }
}

$tmpRestoreNoRestartRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-restore-no-restart-test-{0}" -f ([guid]::NewGuid()))
New-Item -ItemType Directory -Force -Path $tmpRestoreNoRestartRoot | Out-Null
$oldLocalAppData = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = Join-Path $tmpRestoreNoRestartRoot 'LocalAppData'
    $script:Output = @()
    $script:StartedProcesses = @()
    $script:MockCodexProcesses = @(
        [pscustomobject]@{
            ProcessId = 654
            ExecutablePath = Join-Path $tmpRestoreNoRestartRoot 'Codex.exe'
            CommandLine = '"C:\Fake\Codex.exe"'
        }
    )

    $launcherScriptPath = Get-CodexPlusLauncherScriptPath
    $launcherScriptDir = Split-Path -Parent $launcherScriptPath
    New-Item -ItemType Directory -Force -Path $launcherScriptDir | Out-Null
    Set-Content -LiteralPath $launcherScriptPath -Value 'launcher' -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $tmpRestoreNoRestartRoot 'Codex.exe') -Value 'exe' -Encoding ASCII

    $ownedShortcutPath = Join-Path $tmpRestoreNoRestartRoot 'Desktop\Codex Plus.lnk'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ownedShortcutPath) | Out-Null
    $ownedShortcutSpec = New-CodexLauncherShortcutSpec -ShortcutPath $ownedShortcutPath -InstallInfo ([pscustomobject]@{
        InstallLocation = $tmpRestoreNoRestartRoot
        AppExe = Join-Path $tmpRestoreNoRestartRoot 'Codex.exe'
    })
    New-CodexLauncherShortcut -ShortcutPath $ownedShortcutPath -Spec $ownedShortcutSpec

    function Get-CodexDesktopProcesses { @($script:MockCodexProcesses) }
    function Stop-CodexDesktopProcesses { $script:MockCodexProcesses = @() }
    function Start-Process {
        param(
            [string]$FilePath,
            [object[]]$ArgumentList,
            [string]$WorkingDirectory
        )
        $script:StartedProcesses += [pscustomobject]@{
            FilePath = $FilePath
            ArgumentList = if ($PSBoundParameters.ContainsKey('ArgumentList')) { @($ArgumentList) } else { @() }
            HasArgumentList = $PSBoundParameters.ContainsKey('ArgumentList')
            WorkingDirectory = $WorkingDirectory
        }
    }

    Save-CodexPlusState -State ([pscustomobject]@{
        Version = 1
        Port = 18317
        PackageVersion = '1.2.3'
        InstallLocation = $tmpRestoreNoRestartRoot
        AppExe = Join-Path $tmpRestoreNoRestartRoot 'Codex.exe'
        RuntimeRoot = Get-CodexPlusRuntimeRoot
        LauncherScriptPath = $launcherScriptPath
        ShortcutBackups = @()
        OwnedArtifacts = @($ownedShortcutPath)
        UpdatedAt = [DateTimeOffset]::Now.ToString('o')
    })

    Restore-CodexPlusPatch

    Assert-Equal 0 @($script:StartedProcesses).Count 'Restore should not restart Codex when the current session is not the RTL-patched one.'
    Assert-True (($script:Output -join "`n") -match 'Codex Plus runtime removed\.') 'Restore wording should still start with a clear success summary when no restart happens.'
    Assert-True (($script:Output -join "`n") -match 'Restored 0 shortcut backup') 'Restore wording should report zero restored backups when none existed.'
    Assert-True (($script:Output -join "`n") -match 'Removed 1 owned Codex Plus shortcut') 'Restore wording should still report removed owned shortcuts when no restart happens.'
    Assert-True (($script:Output -join "`n") -match 'Restart Codex normally if it is still open\.') 'Restore wording should explain the manual normal restart when no patched RTL session was restarted automatically.'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppData
    if (Test-Path -LiteralPath $tmpRestoreNoRestartRoot) {
        Remove-Item -LiteralPath $tmpRestoreNoRestartRoot -Recurse -Force
    }
}

$args = New-CodexPlusLaunchArguments -Port 18317
Assert-True ($args -contains '--remote-debugging-port=18317') 'Launch args should enable CDP on the chosen port.'
Assert-True ($args -contains '--remote-debugging-address=127.0.0.1') 'Launch args should bind CDP to loopback only.'
$argsWithOrdinal = New-CodexPlusLaunchArguments -Port 18317 -WindowTitleOrdinal 2
Assert-True ($argsWithOrdinal -contains '--codex-plus-window-title-ordinal=2') 'Launch args should carry the taskbar title ordinal when one is assigned.'
$agentArgs = New-CodexPlusLaunchArguments -Port 18318 -LauncherKey 'codex-agent-test' -UserDataDirectory 'C:\Temp\codex-agent-profile'
Assert-True ($agentArgs -contains '--remote-debugging-port=18318') 'Agent launch args should use the requested fresh port.'
Assert-True ($agentArgs -contains '--user-data-dir=C:\Temp\codex-agent-profile') 'Agent launch args should use the isolated profile override.'

$tmpScopedArgsRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-launch-args-test-{0}" -f ([guid]::NewGuid()))
$oldLocalAppDataForLaunchArgs = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = Join-Path $tmpScopedArgsRoot 'LocalAppData'
    $launcherKey = Get-CodexLauncherIdentity -ShortcutPath 'C:\Users\Test\Desktop\Codex Plus.lnk'
    $scopedArgs = New-CodexPlusLaunchArguments -Port 18317 -LauncherKey $launcherKey
    Assert-True ($scopedArgs -contains "--user-data-dir=$(Get-CodexPlusUserDataDirectory -LauncherKey $launcherKey)") 'Shared Codex Plus launch args should include the shared user data directory.'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppDataForLaunchArgs
    if (Test-Path -LiteralPath $tmpScopedArgsRoot) {
        Remove-Item -LiteralPath $tmpScopedArgsRoot -Recurse -Force
    }
}

$managedProfileRoot = Normalize-CodexPlusMatchPath -Path (Join-Path (Get-CodexPlusStateRoot) 'profile')
$windowOrdinalProcess = [pscustomobject]@{
    ProcessId = 700
    CommandLine = ('"C:\Fake\Codex.exe" --user-data-dir="{0}\instance-a" --codex-plus-window-title-ordinal=3' -f $managedProfileRoot)
}
Assert-Equal 3 (Get-CodexProcessWindowTitleOrdinal -Process $windowOrdinalProcess) 'Managed process metadata should surface the assigned taskbar title ordinal.'
Assert-True (Test-CodexProcessIsCodexPlusManaged -Process $windowOrdinalProcess) 'Managed Codex Plus processes should be recognized from the profile root.'
Assert-Equal '1.Codex' (Get-CodexDesiredWindowTitle -Ordinal 1) 'Desired taskbar titles should prefix Codex with the ordinal.'
Assert-Equal 'codex-plus' (Get-CodexDesiredWindowTitle -ProjectName 'codex-plus') 'The first project window should initially use only the project name.'
Assert-Equal '2.codex-plus' (Get-CodexDesiredWindowTitle -Ordinal 2 -ProjectName 'codex-plus') 'Project windows should use the project name after the unique ordinal.'
Assert-Equal '1.Agent thread' (Get-CodexDesiredWindowTitle -Ordinal 1 -AgentTitle 'Agent thread') 'Agent windows should use the originating thread title instead of generic Codex text.'
$middleDot = [char]0x00B7
Assert-Equal ('2.Agent thread {0} codex-plus' -f $middleDot) (Get-CodexDesiredWindowTitle -Ordinal 2 -ProjectName 'codex-plus' -AgentTitle 'Agent thread') 'Agent project windows should retain both the thread and project labels.'
$fixedNow = [DateTimeOffset]::Parse('2026-07-31T00:00:00Z')
$sixDayReset = $fixedNow.AddDays(6).ToUnixTimeSeconds()
$hourReset = $fixedNow.AddHours(3).AddMinutes(20).ToUnixTimeSeconds()
$minuteReset = $fixedNow.AddMinutes(12).AddSeconds(10).ToUnixTimeSeconds()
$sevenDayReset = $fixedNow.AddDays(7).ToUnixTimeSeconds()
Assert-Equal ('Plus Codex - 67% used {0} resets in 7 days, 0% passed' -f $middleDot) (Format-CodexUsageWindowTitle -UsedPercent 67 -ResetsAt $sevenDayReset -Now $fixedNow) 'Primary title should show usage, reset countdown, and elapsed time after the reset countdown.'
Assert-Equal ('Plus Codex - 67% used {0} resets in 4 days, 50% passed' -f $middleDot) (Format-CodexUsageWindowTitle -UsedPercent 67 -ResetsAt $sevenDayReset -Now $fixedNow.AddDays(3.5)) 'Primary title should show elapsed time at the midpoint of the seven-day window.'
Assert-Equal ('Plus Codex - 67% used {0} resets in 6 days, 14% passed' -f $middleDot) (Format-CodexUsageWindowTitle -UsedPercent 67 -ResetsAt $sixDayReset -Now $fixedNow) 'Primary title should calculate elapsed time from a seven-day window start.'
Assert-Equal ('Plus Codex - 67% used {0} resets in 4 hours, 98% passed' -f $middleDot) (Format-CodexUsageWindowTitle -UsedPercent 67 -ResetsAt $hourReset -Now $fixedNow) 'Primary title should show hours when the reset is less than a day away.'
Assert-Equal ('Plus Codex - 67% used {0} resets in 13 minutes, 99% passed' -f $middleDot) (Format-CodexUsageWindowTitle -UsedPercent 67 -ResetsAt $minuteReset -Now $fixedNow) 'Primary title should round elapsed time down before the reset boundary.'
Assert-Equal ('Plus Codex - 67% used {0} resets now, 100% passed' -f $middleDot) (Format-CodexUsageWindowTitle -UsedPercent 67 -ResetsAt $minuteReset -Now $fixedNow.AddMinutes(13.5)) 'Primary title should clamp elapsed time at the reset boundary.'
$fiveHourReset = $fixedNow.AddHours(5).ToUnixTimeSeconds()
Assert-Equal ('Plus Codex - 20% used {0} resets in 3 hours, 50% passed' -f $middleDot) (Format-CodexUsageWindowTitle -UsedPercent 20 -ResetsAt $fiveHourReset -WindowMinutes 300 -Now $fixedNow.AddHours(2.5)) 'Five-hour title should calculate elapsed time from its actual window duration.'
$weeklyWindow = [pscustomobject]@{ used_percent = 32; window_minutes = 10080; resets_at = $sevenDayReset }
$fiveHourWindow = [pscustomobject]@{ used_percent = 5; window_minutes = 300; resets_at = $fiveHourReset }
Assert-Equal ('Plus Codex - 32% used {0} resets in 7 days, 0% passed' -f $middleDot) (Format-CodexUsageWindowsTitle -PrimaryWindow $weeklyWindow -Now $fixedNow) 'Weekly-only mode should preserve the original single-window title.'
Assert-Equal ('Plus Codex - 5h: 5% used {0} resets in 5 hours, 0% passed | Weekly: 32% used {0} resets in 7 days, 0% passed' -f $middleDot, $middleDot) (Format-CodexUsageWindowsTitle -PrimaryWindow $weeklyWindow -SecondaryWindow $fiveHourWindow -Now $fixedNow) 'Five-hour mode should show both windows in duration order even when the API order is reversed.'

$script:MockCodexProcesses = @(
    [pscustomobject]@{
        ProcessId = 701
        ExecutablePath = 'C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\Codex.exe'
        CommandLine = ('"C:\Fake\Codex.exe" --user-data-dir="{0}\instance-a" --codex-plus-window-title-ordinal=1' -f $managedProfileRoot)
    },
    [pscustomobject]@{
        ProcessId = 702
        ExecutablePath = 'C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\Codex.exe'
        CommandLine = ('"C:\Fake\Codex.exe" --user-data-dir="{0}\instance-b" --codex-plus-window-title-ordinal=4' -f $managedProfileRoot)
    }
)
function Get-CodexDesktopProcesses { @($script:MockCodexProcesses) }
Assert-Equal 5 (Get-CodexNextWindowTitleOrdinal) 'Next taskbar title ordinal should advance beyond the highest opened window instead of filling a gap.'

$script:CodexPlusWindowTitleOrdinals = @{
    '701:1001' = 2
}
$stableProcess = [pscustomobject]@{ ProcessId = 701 }
$stablePrimaryHandle = [IntPtr]1000
Assert-Equal 2 (Get-CodexWindowTitleOrdinal -Process $stableProcess -WindowHandle ([IntPtr]1001) -PrimaryWindowHandle $stablePrimaryHandle -ProcessOrdinal 1) 'A window should keep its assigned taskbar ordinal when its native title changes.'
Assert-Equal 5 (Get-CodexWindowTitleOrdinal -Process $stableProcess -WindowHandle ([IntPtr]1002) -PrimaryWindowHandle $stablePrimaryHandle -ProcessOrdinal 1) 'A new window should receive the next ordinal after the highest opened window.'
Assert-Equal 2 $script:CodexPlusWindowTitleOrdinals['701:1001'] 'The stable taskbar ordinal map should preserve the original window assignment.'
$script:CodexPlusWindowTitleOrdinals['701:1003'] = 3
Assert-Equal 6 (Get-CodexNextWindowTitleOrdinal) 'Next taskbar title ordinal should advance to 6 after opening the fifth window.'

$script:DirectStartProcessCalls = @()
function Start-Process {
    param(
        [string]$FilePath,
        [object[]]$ArgumentList,
        [string]$WorkingDirectory
    )
    if ($PSBoundParameters.ContainsKey('ArgumentList') -and @($ArgumentList).Count -eq 0) {
        throw 'ArgumentList should be omitted when no normal-launch arguments are needed.'
    }
    $script:DirectStartProcessCalls += [pscustomobject]@{
        FilePath = $FilePath
        ArgumentList = if ($PSBoundParameters.ContainsKey('ArgumentList')) { @($ArgumentList) } else { @() }
        HasArgumentList = $PSBoundParameters.ContainsKey('ArgumentList')
        WorkingDirectory = $WorkingDirectory
    }
}
Start-CodexNormally -AppExe 'C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\Codex.exe'
Assert-Equal 1 @($script:DirectStartProcessCalls).Count 'Normal launch should invoke Start-Process once.'
Assert-True (-not $script:DirectStartProcessCalls[0].HasArgumentList) 'Normal launch should omit ArgumentList entirely.'
Assert-Equal 'C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\Codex.exe' $script:DirectStartProcessCalls[0].FilePath 'Normal launch should use the Codex executable path.'
Assert-Equal 'C:\Program Files\WindowsApps\OpenAI.Codex_fake\app' $script:DirectStartProcessCalls[0].WorkingDirectory 'Normal launch should use the executable parent directory as the working directory.'

$tmpScopedLaunchRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-scoped-launch-test-{0}" -f ([guid]::NewGuid()))
New-Item -ItemType Directory -Force -Path $tmpScopedLaunchRoot | Out-Null
$oldLocalAppDataForScopedLaunch = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = Join-Path $tmpScopedLaunchRoot 'LocalAppData'
    $script:StartedProcesses = @()
    $script:StoppedProcesses = @()
    $script:ManagerRegistrations = @()

    $mockAppExe = Join-Path $tmpScopedLaunchRoot 'Codex.exe'
    Set-Content -LiteralPath $mockAppExe -Value 'exe' -Encoding ASCII

    $launcherKeyA = Get-CodexLauncherIdentity -ShortcutPath 'C:\Users\Test\Desktop\Scoped A.lnk'
    $launcherKeyB = Get-CodexLauncherIdentity -ShortcutPath 'C:\Users\Test\Desktop\Scoped B.lnk'
    $sharedProfile = Get-CodexPlusUserDataDirectory -LauncherKey $launcherKeyA
    $profileA = $sharedProfile
    $profileB = $sharedProfile

    $script:MockCodexProcesses = @(
        [pscustomobject]@{
            ProcessId = 111
            ExecutablePath = $mockAppExe
            CommandLine = ('"{0}" --remote-debugging-port=18420 --remote-debugging-address=127.0.0.1 --user-data-dir="{1}"' -f $mockAppExe, $profileA)
        },
        [pscustomobject]@{
            ProcessId = 222
            ExecutablePath = $mockAppExe
            CommandLine = ('"{0}" --remote-debugging-port=18421 --remote-debugging-address=127.0.0.1 --user-data-dir="{1}"' -f $mockAppExe, $profileB)
        }
    )

    function Get-CodexInstallInfo {
        [pscustomobject]@{
            PackageFound = $true
            AppExe = $mockAppExe
        }
    }

    function Get-CodexDesktopProcesses {
        @($script:MockCodexProcesses)
    }

    function Stop-Process {
        [CmdletBinding()]
        param(
            [int]$Id,
            [switch]$Force
        )

        $script:StoppedProcesses += $Id
        $script:MockCodexProcesses = @($script:MockCodexProcesses | Where-Object { $_.ProcessId -ne $Id })
    }

    function Start-CodexWithRtlDebug {
        param(
            [string]$AppExe,
            [int]$Port,
            [string]$LauncherKey,
            [int]$WindowTitleOrdinal = 0
        )

        $script:StartedProcesses += [pscustomobject]@{
            AppExe = $AppExe
            Port = $Port
            LauncherKey = $LauncherKey
            WindowTitleOrdinal = $WindowTitleOrdinal
        }
    }

    function Register-CodexPlusManagerInstance {
        param([string]$LauncherKey, [int]$Port, [string]$UserDataDirectory)
        $script:ManagerRegistrations += [pscustomobject]@{ LauncherKey=$LauncherKey; Port=$Port; UserDataDirectory=$UserDataDirectory }
        [pscustomobject]@{
            ok=$true
            instances=@([pscustomobject]@{ launcher_key=(Get-CodexPlusSharedManagerKey); port=$Port })
        }
    }

    function Wait-CodexPlusManagerInstanceTarget {
        param([string]$LauncherKey, [int]$Port, [int]$TimeoutMilliseconds = 12000)
        return $true
    }

    function Wait-CodexPlusManagerInstanceInjection {
        param([string]$LauncherKey, [int]$Port, [int]$TimeoutMilliseconds = 30000)
        return $true
    }

    function Read-CodexPlusState {
        [pscustomobject]@{
            Port = 18317
        }
    }

    Assert-Equal 18420 (Get-CodexPlusLaunchPort -PreferredPort 18317 -LauncherKey $launcherKeyA) 'Shared-profile launch should detect the matching current session port.'
    Launch-Codex -LauncherKey $launcherKeyA -PreferredPort 38306
    Assert-Equal 0 @($script:StartedProcesses).Count 'Shared-profile launch should not start a second Codex process.'
    Assert-Equal 0 @($script:StoppedProcesses).Count 'Shared-profile launch should leave the already-running matching session open.'
    Assert-Equal 18420 @($script:ManagerRegistrations)[0].Port 'Shared-profile launch should resolve the live port before registering, even when the shortcut supplies a different preferred port.'
    Assert-Equal $sharedProfile @($script:ManagerRegistrations)[0].UserDataDirectory 'Manager registration should include the shared profile.'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppDataForScopedLaunch
    if (Test-Path -LiteralPath $tmpScopedLaunchRoot) {
        Remove-Item -LiteralPath $tmpScopedLaunchRoot -Recurse -Force
    }
}

$pageTarget = [pscustomobject]@{
    type = 'page'
    url = 'app://codex/webview/index.html'
    title = 'Codex'
    webSocketDebuggerUrl = 'ws://127.0.0.1:18317/devtools/page/1'
}
$devtoolsTarget = [pscustomobject]@{
    type = 'other'
    url = 'devtools://devtools/bundled/inspector.html'
    title = 'DevTools'
    webSocketDebuggerUrl = 'ws://127.0.0.1:18317/devtools/page/2'
}
$remoteTarget = [pscustomobject]@{
    type = 'page'
    url = 'https://example.com/'
    title = 'Example'
    webSocketDebuggerUrl = 'ws://127.0.0.1:18317/devtools/page/3'
}
$codexTitledRemoteTarget = [pscustomobject]@{
    type = 'page'
    url = 'https://docs.example.com/'
    title = 'Codex Documentation'
    webSocketDebuggerUrl = 'ws://127.0.0.1:18317/devtools/page/4'
}
Assert-True (Test-CodexDevToolsTarget -Target $pageTarget) 'Codex app page targets should be accepted.'
Assert-True (-not (Test-CodexDevToolsTarget -Target $devtoolsTarget)) 'Non-page DevTools targets should be rejected.'
Assert-True (-not (Test-CodexDevToolsTarget -Target $remoteTarget)) 'Unrelated web page targets should be rejected.'
Assert-True (-not (Test-CodexDevToolsTarget -Target $codexTitledRemoteTarget)) 'Non-app pages should be rejected even when their title contains Codex.'

$payload = Get-CodexPlusPayload
Assert-True ($payload.Contains('window.__CODEX_RTL_FIX_CODEX')) 'Payload should be idempotent.'
Assert-True ($payload.Contains('classifyDirection')) 'Payload should classify text direction.'
Assert-True ($payload.Contains('RTL_RE')) 'Payload should detect RTL codepoints.'
Assert-True ($payload.Contains('unicodeBidi')) 'Payload should use bidi-safe rendering.'
Assert-True ($payload.Contains('data-codex-rtl-fix')) 'Payload should mark only tool-owned changes.'
Assert-True ($payload.Contains('removeAttribute(''dir'')') -or $payload.Contains('removeAttribute("dir")')) 'Payload should clean stale broad dir attributes.'
Assert-True (-not ($payload -match "querySelectorAll\('\[data-thread-find-target=.*setAttribute\('dir', 'rtl'")) 'Payload should not force the conversation root to RTL.'
Assert-True (-not ($payload.Contains('numberCount > 0 && rtlCount > 0'))) 'Payload should not classify RTL text as mixed-LTR just because it contains numbers.'
Assert-True ($payload.Contains('function getMeaningfulText')) 'Payload should strip diagnostic prefixes before classifying block direction.'
Assert-True ($payload.Contains('function applyBlockDirection')) 'Payload should apply block direction through one helper.'
Assert-True ($payload.Contains("const SIDEBAR_ROOT_SELECTOR = '[data-app-action-sidebar-scroll]'")) 'Payload should identify the sidebar before applying title bidi direction.'
Assert-True ($payload.Contains("if (title.matches('div[data-app-action-sidebar-project-row]')) continue")) 'Payload should not apply title bidi direction to the project flex-row wrapper.'
Assert-True ($payload.Contains('const sidebarDirection = classifyDirection(text)')) 'Sidebar titles should derive direction from their actual content.'
Assert-True ($payload.Contains("const sidebarUnicodeBidi = sidebarDirection === 'rtl' ? 'plaintext' : 'isolate'")) 'Sidebar titles should use plaintext bidi only for Hebrew or mixed content.'
Assert-True ($payload.Contains('setOwnedDirection(title, sidebarDirection, sidebarDirection, sidebarUnicodeBidi, true)')) 'Sidebar titles should keep English-only labels LTR while placing mixed-language project suffixes at the visual end.'
Assert-True ($payload.Contains('function processInlineTechnicalIslands')) 'Payload should isolate inline technical fragments explicitly.'
Assert-True ($payload.Contains('REQUEST_CARD_SELECTOR')) 'Payload should target native request cards.'
Assert-True ($payload.Contains('[data-codex-composer-request-navigation]')) 'Request cards should prefer the stable native navigation marker.'
Assert-True ($payload.Contains('REQUEST_CARD_FALLBACK_SELECTOR')) 'Request cards should retain a class-based fallback for older Codex versions.'
Assert-True ($payload.Contains('REQUEST_CARD_QUESTION_SELECTOR')) 'Request cards should expose a dedicated question selector.'
Assert-True ($payload.Contains('''[role="radio"], [role="checkbox"]''')) 'Request cards should support both single-select and multi-select choices.'
Assert-True ($payload.Contains('data-codex-rtl-request-card')) 'Request cards should mark tool-owned layout direction separately from text direction.'
Assert-True ($payload.Contains('const requestCardOriginalState = new WeakMap()')) 'Request cards should preserve native direction and inline styles before applying RTL layout.'
Assert-True ($payload.Contains('function getRequestCards')) 'Request-card discovery should filter broad fallback matches to the outer card.'
Assert-True ($payload.Contains('candidate.parentElement?.closest(REQUEST_CARD_FALLBACK_SELECTOR)')) 'Request-card fallback discovery should reject nested request-card utility classes.'
Assert-True ($payload.Contains('function cleanupRequestCardDirection')) 'Request cards should clean only Codex Plus-owned RTL layout state.'
Assert-True ($payload.Contains('requestCardOriginalState.delete(card)')) 'Request-card cleanup should restore native state and discard the saved snapshot.'
Assert-True ($payload.Contains('function applyRequestCardDirection')) 'Request cards should apply layout direction from the active question.'
Assert-True ($payload.Contains('function processRequestCardLeafText')) 'Request cards should isolate leaf text such as English badges, progress, and actions.'
Assert-True ($payload.Contains('processRequestCardLeafText(option)')) 'Request-card choices should isolate text without changing the option flex direction.'
Assert-True ($payload.Contains('processRequestCardLeafText(card, REQUEST_CARD_OPTION_SELECTOR)')) 'Request-card controls should be processed without reclassifying option layout wrappers.'
Assert-True ($payload.Contains('applyBlockDirection(textElement, classifyDirection(textElement), { forceLtr: true })')) 'Request-card leaf text should preserve explicit LTR islands inside RTL layout.'
Assert-True ($payload.Contains('REQUEST_CARD_ACTION_ICON_SELECTOR')) 'RTL request cards should target the advancing-choice arrow for mirroring.'
Assert-True ($payload.Contains("'  transform: none !important;'")) 'RTL request cards should point the advancing-choice arrow toward the mirrored action edge.'
Assert-True ($payload.Contains('function processRequestCards')) 'Payload should process request-card layout and text direction together.'
Assert-True ($payload.Contains('processRequestCards()')) 'Payload should apply RTL handling to request cards.'
Assert-True ($payload.Contains('TOOLTIP_SELECTOR')) 'Payload should target visible tooltips.'
Assert-True ($payload.Contains('function processTooltips')) 'Payload should process tooltip text direction.'
Assert-True ($payload.Contains('processTooltips()')) 'Payload should apply RTL handling to visible tooltips.'
Assert-True ($payload.Contains('function processLists')) 'Payload should process list structure explicitly.'
Assert-True ($payload.Contains('function processBlockquotes')) 'Payload should process blockquote structure explicitly.'
Assert-True ($payload.Contains('function processTables')) 'Payload should process markdown tables explicitly.'
Assert-True ($payload.Contains('processTables(bubble)')) 'Payload should patch tables inside user bubbles.'
Assert-True ($payload.Contains('processTables(root)')) 'Payload should patch tables inside conversation roots.'
Assert-True ($payload.Contains("applyBlockDirection(cell, direction, { forceLtr: tableDirection === 'rtl' })")) 'Payload should align table cells with the detected table direction.'
Assert-True ($payload.Contains('function applyTableAlignment')) 'Payload should align every cell in an RTL table to the right edge.'
Assert-True ($payload.Contains('data-codex-rtl-table-align')) 'Table alignment should be marked as tool-owned for cleanup.'
Assert-True ($payload.Contains("element.style.textAlign = 'right'")) 'RTL table cells should use explicit right alignment.'
Assert-True ($payload.Contains('applyTableAlignment(cell, tableDirection, direction)')) 'Table alignment should preserve each cell direction while aligning it.'
Assert-True ($payload.Contains('[data-thread-find-target="conversation"]')) 'Payload should keep the existing conversation-root targeting.'
Assert-True ($payload.Contains('span[data-thread-title="true"]')) 'Payload should target verified sidebar thread title spans.'
Assert-True ($payload.Contains('data-app-action-sidebar-project-row')) 'Payload should target verified sidebar project rows.'
Assert-True ($payload.Contains('data-app-action-sidebar-project-label')) 'Payload should target verified sidebar project labels.'
Assert-True ($payload.Contains('app-shell-header-context-menu-surface')) 'Payload should target the app header title surface.'
Assert-True ($payload.Contains('[data-app-shell-page-header] button')) 'Payload should target the session title button in the message-area header.'
Assert-True ($payload.Contains('[data-user-message-bubble="true"]')) 'Payload should target verified user message bubbles directly.'
Assert-True ($payload.Contains('div.ProseMirror')) 'Payload should target ProseMirror composers and edit boxes.'
Assert-True ($payload.Contains('textarea')) 'Payload should target standard textareas for auto direction.'
Assert-True ($payload.Contains('[contenteditable="true"]')) 'Payload should keep quoted contenteditable composer support.'
Assert-True ($payload.Contains('[contenteditable=true]')) 'Payload should keep unquoted contenteditable composer support.'
Assert-True ($payload.Contains('ol, ul')) 'Payload should handle ordered and unordered list containers explicitly.'
Assert-True ($payload.Contains('input[type="checkbox"]')) 'Payload should account for task-list checkbox markers.'
Assert-True ($payload.Contains('data-codex-rtl-fix-style')) 'Payload should inject a dedicated stylesheet for technical inline fragments.'
Assert-True ($payload.Contains('unicode-bidi: isolate')) 'Payload stylesheet should isolate inline technical fragments safely.'
Assert-True (-not ($payload.Contains('unicode-bidi: plaintext !important;'))) 'RTL list items should not let plaintext choose an English-first base direction.'
Assert-True (-not ($payload.Contains('unicode-bidi: isolate-override !important'))) 'Payload should avoid isolate-override because it flips Hebrew in mixed technical surfaces.'
Assert-True ($payload.Contains('border-left: 0 !important')) 'RTL blockquote styling should explicitly remove Codex left quote border.'
Assert-True ($payload.Contains('border-right: 0.25rem solid currentColor !important')) 'RTL blockquote styling should explicitly add the quote border on the right.'
Assert-True ($payload.Contains('padding-left: 0 !important')) 'RTL blockquote styling should explicitly clear left padding.'
Assert-True ($payload.Contains('padding-right: 1rem !important')) 'RTL blockquote styling should explicitly add right padding.'
foreach ($tableSelector in @('table', 'thead', 'tbody', 'tr', 'th', 'td')) {
    Assert-True ($payload.Contains("'$tableSelector'") -or $payload.Contains('"$tableSelector"')) "Payload skip selector should shield '$tableSelector' elements."
}
$textSelectorsOnly = ($payload -split 'const SKIP_SELECTOR')[0]
Assert-True (-not $textSelectorsOnly.Contains("'td'")) 'Payload text block targeting should not include table cells.'
Assert-True (-not $textSelectorsOnly.Contains("'th'")) 'Payload text block targeting should not include table headers.'
Assert-True ($payload.Contains('MutationObserver')) 'Payload should reapply after React DOM changes.'
Assert-True ($payload.Contains('records.every(mutationIsInsideComposer)')) 'Composer mutations should not rescan the full conversation on every keystroke.'
Assert-True ($payload.Contains('characterData: true')) 'RTL observation should react to message text changes.'
Assert-True ($payload.Contains('observer.observe(document, {')) 'RTL observation should survive document-element replacement during cached-thread navigation.'
Assert-True ($payload.Contains('attributes: true')) 'RTL observation should react when Codex assigns markdown direction after mounting.'
Assert-True ($payload.Contains("attributeFilter: ['dir']")) 'RTL observation should limit attribute tracking to native direction changes.'
Assert-True ($payload.Contains('pendingSince')) 'RTL observation should recover when a navigation interrupts a pending debounce timer.'
Assert-True ($payload.Contains('scheduleGeneration')) 'RTL observation should invalidate stale debounce callbacks during engine replacement.'
Assert-True ($payload.Contains('applyingSince')) 'RTL observation should recover when a navigation interrupts an active reconciliation pass.'
Assert-True ($payload.Contains('hasUnownedRtlConversationContent')) 'RTL observation should detect cached conversations that mount without a mutation callback.'
Assert-True ($payload.Contains('startReconciliationFallback')) 'RTL observation should install a bounded fallback for cached-thread content.'
Assert-True ($payload.Contains('window.setInterval(reconcileUnownedConversationContent, 1000)')) 'RTL reconciliation fallback should poll at a low frequency.'

$splitSelectorPayload = Get-CodexSplitModelEffortSelectorPayload
Assert-True ($splitSelectorPayload.Contains('data-codex-plus-model-button')) 'Split selector should expose a dedicated model button.'
Assert-True ($splitSelectorPayload.Contains('data-codex-plus-effort-button')) 'Split selector should expose a dedicated effort button.'
Assert-True ($splitSelectorPayload.Contains('data-codex-plus-model-menu')) 'Split selector should expose an in-app model menu.'
Assert-True ($splitSelectorPayload.Contains('data-codex-plus-effort-menu')) 'Split selector should expose an in-app effort menu.'
Assert-True ($splitSelectorPayload.Contains('document.body.append(modelMenu, effortMenu)')) 'Split selector menus should escape the transformed composer surface.'
Assert-True (-not ($splitSelectorPayload.Contains('<select'))) 'Split selector should not use a native select picker.'
Assert-True ($splitSelectorPayload.Contains('data-codex-plus-speed-button')) 'Split selector should expose a dedicated speed button.'
Assert-True (-not ($splitSelectorPayload.Contains('data-codex-plus-speed-select'))) 'Speed control should not render a select dropdown.'
Assert-True ($splitSelectorPayload.Contains('serviceTierOptions')) 'Split selector should derive speed options from Codex service tier state.'
Assert-True ($splitSelectorPayload.Contains('onSelectServiceTier(nextTier.nativeValue)')) 'Split selector should use Codex native service tier callback values.'
Assert-True ($splitSelectorPayload.Contains('serviceTierDescription')) 'Speed control should expose the native service tier description.'
Assert-True ($splitSelectorPayload.Contains('speedButton.title = selectedServiceTier.description')) 'Speed control should show the service tier description on hover.'
Assert-True ($splitSelectorPayload.Contains('LIGHTNING_EMPTY')) 'Split selector should render an empty lightning icon for standard speed.'
Assert-True ($splitSelectorPayload.Contains('LIGHTNING_FULL')) 'Split selector should render a full lightning icon for fast speed.'
Assert-True ($splitSelectorPayload.Contains('data-codex-plus-speed-active')) 'Speed control should expose an active-state marker.'
Assert-True ($splitSelectorPayload.Contains('stroke="#facc15"')) 'Fast speed should use a yellow lightning-shaped border.'
Assert-True ($splitSelectorPayload.Contains('supportedReasoningEfforts')) 'Split selector should derive effort options from the selected live model.'
Assert-True ($splitSelectorPayload.Contains('function getLiveSelector()')) 'Split selector should resolve the active trigger and controller together across composer replacements.'
Assert-True ($splitSelectorPayload.Contains('!nativeTrigger.hasAttribute(NATIVE_HIDDEN_ATTR)')) 'Split selector should prefer a newly mounted native trigger over the hidden trigger from the previous chat.'
Assert-True ($splitSelectorPayload.Contains('[role="tabpanel"][data-tab-id^="sidechat:"]')) 'Split selector should recognize the active Sidechat tabpanel.'
Assert-True ($splitSelectorPayload.Contains('nativeTrigger === hiddenNativeTrigger')) 'Split selector should retain an owned Sidechat trigger even while Plus hides it.'
Assert-True ($splitSelectorPayload.Contains('nativeTrigger.closest(''[role="dialog"], [aria-modal="true"]'')')) 'Split selector should prefer the Sidechat dialog controller while it is open.'
Assert-True ($splitSelectorPayload.Contains('const currentTrigger = activeNativeTrigger || hiddenNativeTrigger')) 'Split selector should keep trigger selection stable across React replacements.'
Assert-True ($splitSelectorPayload.Contains('findToolbar(nativeTrigger) === currentToolbar')) 'Split selector should prefer a replacement trigger from the currently owned toolbar.'
Assert-True ($splitSelectorPayload.Contains('SELECTOR_RECOVERY_GRACE_MS')) 'Split selector should keep its surface alive during a short composer remount gap.'
Assert-True ($splitSelectorPayload.Contains('SELECTOR_RECOVERY_POLL_MS')) 'Split selector should poll only while a composer replacement is in flight.'
Assert-True ($splitSelectorPayload.Contains('SELECTOR_RECOVERY_WINDOW_MS')) 'Split selector recovery should have a bounded polling window.'
Assert-True ($splitSelectorPayload.Contains('if (selectorRecoveryInterval != null) return;')) 'Repeated recovery requests must not extend the polling window indefinitely.'
Assert-True (-not $splitSelectorPayload.Contains('window.setInterval(recoverSelectorSurfaceIfNeeded, SELECTOR_RECOVERY_POLL_MS)')) 'Split selector must not scan the active composer every 120 ms for the lifetime of the page.'
Assert-True ($splitSelectorPayload.Contains('if (modelLabelNode.textContent !== modelText)')) 'Split selector should not replace unchanged model labels and retrigger its own observer.'
Assert-True ($splitSelectorPayload.Contains('if (effortLabelNode.textContent !== effortText)')) 'Split selector should not replace unchanged effort labels and retrigger its own observer.'
Assert-True ($splitSelectorPayload.Contains('if (speedIcon.dataset.iconKind !== selectedServiceTier.iconKind)')) 'Split selector should not rebuild an unchanged speed icon.'
Assert-True ($splitSelectorPayload.Contains('nativeTrigger.getClientRects().length')) 'Split selector should ignore detached or zero-layout native triggers during existing-thread remounts.'
Assert-True ($splitSelectorPayload.Contains('scheduleSelectorRecovery')) 'Split selector should defer teardown until a missing native trigger is confirmed.'
Assert-True ($splitSelectorPayload.Contains('function isSurfaceAttachedTo')) 'Split selector should verify that its host remains attached to the live toolbar after a composer remount.'
Assert-True ($splitSelectorPayload.Contains('function recoverSelectorSurfaceIfNeeded')) 'Split selector should repair a detached or zero-layout surface during an existing-thread transition.'
Assert-True ($splitSelectorPayload.Contains('if (previousTrigger) restoreTrigger(previousTrigger, previousState)')) 'Split selector should hide the replacement before restoring the previous native trigger.'
Assert-True ($splitSelectorPayload.Contains('const liveSelector = getLiveSelector()')) 'Split selector rendering should use the active trigger/controller pair instead of the first DOM match.'
Assert-True ($splitSelectorPayload.Contains('function getLiveController')) 'Split selector should resolve the current React controller across re-renders.'
Assert-True ($splitSelectorPayload.Contains('getLiveController }')) 'Split selector should expose the active controller to companion payloads.'
Assert-True ($splitSelectorPayload.Contains('const latest = getLiveController()')) 'Split selector actions should use the current React controller.'
Assert-True ($splitSelectorPayload.Contains('selectModelAndEffort(latest, model.model || model.id, nextEffort)')) 'Split selector should use Codex native model and effort callback arguments.'
Assert-True ($splitSelectorPayload.Contains('Array.isArray(props.powerSelections)')) 'Split selector should recognize the new Codex power-selection state.'
Assert-True ($splitSelectorPayload.Contains('selectModelAndEffort(latest, latest.model || selectedModelValue, value)')) 'Split selector should use the model callback for effort selection.'
Assert-True (-not $splitSelectorPayload.Contains('onSelectReasoningEffort')) 'Split selector should not retain the removed legacy effort callback fallback.'
Assert-True (-not $splitSelectorPayload.Contains('onCommitPower(selection, selection)')) 'Split selector should not call the warning/commit hook as a selection fallback.'
Assert-True ($splitSelectorPayload.Contains('function scheduleAfterSelection()')) 'Split selector should reconcile after asynchronous Codex selection updates.'
Assert-True ($splitSelectorPayload.Contains('for (const delay of [0, 120, 400, 800, 1600])')) 'Split selector should allow the new Codex controller enough time to commit a selection.'
Assert-True ($splitSelectorPayload.Contains('const CHEVRON')) 'Split selector should render a native-style chevron for each button.'
Assert-True ($splitSelectorPayload.Contains('function getOpaqueSurfaceBackground')) 'Split selector should resolve an opaque composer surface background.'
Assert-True ($splitSelectorPayload.Contains('applyOpaqueSurfaceBackground')) 'Split selector buttons should receive an opaque background even when a Codex token is translucent.'
Assert-True ($splitSelectorPayload.Contains("style.setProperty('background-color', background, 'important')")) 'Split selector should force the resolved opaque background on its controls.'
Assert-True ($splitSelectorPayload.Contains('window.setInterval(schedule, 2000)')) 'Split selector should periodically reconcile native Codex state without polling twice per second.'
Assert-True ($splitSelectorPayload.Contains('nativeTriggerCount > 1')) 'Split selector recovery polling should activate only when old and new composer triggers overlap.'
Assert-True ($splitSelectorPayload.Contains('records.some(mutationTouchesSelector)')) 'Split selector should ignore mutations outside the model selector surface.'
Assert-True ($splitSelectorPayload.Contains('hideNativeTrigger')) 'Split selector should hide the original Codex model and effort trigger.'
Assert-True ($splitSelectorPayload.Contains('data-codex-plus-native-selector-hidden')) 'Split selector should mark the hidden native trigger for runtime verification.'
Assert-True ($splitSelectorPayload.Contains('role="listbox"')) 'Split selector should expose an in-app listbox menu.'
Assert-True ($splitSelectorPayload.Contains('toggleMenu(event.currentTarget, modelMenu)')) 'Model button should open its owned menu rather than the first stale DOM match.'
Assert-True ($splitSelectorPayload.Contains('toggleMenu(event.currentTarget, effortMenu)')) 'Effort button should open its owned menu rather than the first stale DOM match.'
Assert-True (-not $splitSelectorPayload.Contains("toggleMenu(event.currentTarget, document.querySelector('[data-codex-plus-model-menu]'))")) 'Model button should not target a stale menu from a previous chat.'

$projectSelectorGuardPayload = Get-CodexProjectSelectorGuardPayload
Assert-True ($projectSelectorGuardPayload.Contains('data-composer-navigation-target="workspace-project"')) 'Project selector guard should target the native composer project control.'
Assert-True ($projectSelectorGuardPayload.Contains('__CODEX_PLUS_PROJECT_WINDOW_CONTEXT')) 'Project selector guard should use the current project-window context.'
Assert-True ($projectSelectorGuardPayload.Contains('onPointerDown')) 'Project selector guard should open the native project menu through its React control.'
Assert-True ($projectSelectorGuardPayload.Contains('[role="option"],[cmdk-item]')) 'Project selector guard should support Codex project pickers rendered as command-menu options.'
Assert-True ($projectSelectorGuardPayload.Contains('button.click()')) 'Project selector guard should fall back to the native DOM click when React props expose no menu opener.'
Assert-True ($projectSelectorGuardPayload.Contains("dispatchEvent(new MouseEvent('click'")) 'Project selector guard should select the current project through the native menu item.'
Assert-True ($projectSelectorGuardPayload.Contains('data-codex-plus-project-selector-locked')) 'Project selector guard should publish a locked-state marker.'
Assert-True ($projectSelectorGuardPayload.Contains('pointer-events: none')) 'Project selector guard should make the current project control non-clickable.'
Assert-True ($projectSelectorGuardPayload.Contains('aria-label="Choose project"')) 'Project selector guard should identify the empty project state.'
Assert-True ($projectSelectorGuardPayload.Contains('content: "Task"')) 'Project selector guard should visually label the empty project state as Task.'
Assert-True ($projectSelectorGuardPayload.Contains('font-size: 0 !important')) 'Project selector guard should hide the native Choose project text without changing the DOM text.'
Assert-True ($projectSelectorGuardPayload.Contains("installStyle();`n    const context = projectWindowContext();")) 'Project selector guard should keep the Task label style active outside project windows.'
Assert-True ($projectSelectorGuardPayload.Contains('data-clear-project-button')) 'Project selector guard should target the project clear control.'
Assert-True ($projectSelectorGuardPayload.Contains('projectClearedByUser')) 'Project selector guard should remember when the user clears the project to return to a task.'
Assert-True ($projectSelectorGuardPayload.Contains('projectClearedByUser = true')) 'Project selector guard should allow the user to clear the project and keep the composer in Task mode.'
Assert-True ($projectSelectorGuardPayload.Contains('records.some(mutationTouchesGuard)')) 'Project selector guard should ignore unrelated composer and conversation mutations.'
Assert-True (-not ($projectSelectorGuardPayload.Contains('PROJECT_WINDOW_CLEAR_SELECTOR'))) 'Project selector guard should not hide the project clear X.'

$sidebarPagingPayload = Get-CodexSidebarPagingPayload
Assert-True ($sidebarPagingPayload.Contains("key: 'threads'")) 'Sidebar paging should define the synthetic Threads section.'
Assert-True ($sidebarPagingPayload.Contains("title: 'Recents'")) 'Sidebar paging should render a Recents heading.'
Assert-True ($sidebarPagingPayload.Contains('renameNativeRecentsHeading')) 'Sidebar paging should rename Codex''s native Recents heading to Tasks.'
Assert-True ($sidebarPagingPayload.Contains('element.closest(syntheticSectionSelector)')) 'Native Recents relabeling should skip the synthetic Recents section.'
Assert-True ($sidebarPagingPayload.Contains("minVisibleCount: 3")) 'Sidebar paging should keep at least three thread rows visible by default.'
Assert-True ($sidebarPagingPayload.Contains('getProjectTimestampMsForRow')) 'Sidebar paging should resolve project timestamps from live state.'
Assert-True ($sidebarPagingPayload.Contains('getProjectGroupTimestampMs')) 'Sidebar paging should centralize project metadata timestamp resolution.'
Assert-True ($sidebarPagingPayload.Contains('projectUpdatedAt')) 'Sidebar paging should read local project modification metadata.'
Assert-True ($sidebarPagingPayload.Contains('projectCreatedAt')) 'Sidebar paging should retain a local project creation fallback.'
Assert-True ($sidebarPagingPayload.Contains('isNativeSidebarPagerRow')) 'Sidebar paging should keep Codex''s native project pager out of the sortable row set.'
Assert-True ($sidebarPagingPayload.Contains('expandNativeProjectPager')) 'Sidebar paging should expand the native project list before sorting newly mounted projects.'
Assert-True ($sidebarPagingPayload.Contains('NATIVE_PROJECT_PAGER_MAX_EXPANSIONS')) 'Native project pagination should have a bounded expansion guard.'
Assert-True ($sidebarPagingPayload.Contains('sortSidebarRowsByRenderedTimestamp')) 'Sidebar paging should perform a final sort from the timestamps rendered on each project row.'
Assert-True ($sidebarPagingPayload.Contains('STARTUP_SORT_RETRY_DELAYS_MS')) 'Sidebar paging should retry project sorting while startup rows settle.'
Assert-True ($sidebarPagingPayload.Contains('window.setTimeout(schedule, delayMs)')) 'Startup project sorting retries should use the normal debounced reconciliation path.'
Assert-True ($sidebarPagingPayload.Contains('getReconciliationValue')) 'Sidebar paging should reuse expensive live catalog projections during one reconciliation.'
Assert-True ($sidebarPagingPayload.Contains("getReconciliationValue('recentThreadEntries'")) 'Sidebar paging should compute recent thread entries only once per reconciliation.'
Assert-True ($sidebarPagingPayload.Contains('getReconciliationRowValue')) 'Sidebar paging should cache repeated row metadata lookups during sorting and rendering.'
Assert-True ($sidebarPagingPayload.Contains('existingRowsByThreadId')) 'Synthetic Recents should index existing rows before rebuilding the live catalog view.'
Assert-True ($sidebarPagingPayload.Contains('createSyntheticThreadRow(label, entry.lastModifiedMs, sourceRow)')) 'Synthetic Recents should clone a native row only when the source template does not already match.'
Assert-True ($sidebarPagingPayload.Contains('getNativeThreadTemplatesByThreadId')) 'Synthetic Recents should index native source rows by their own thread id.'
Assert-True ($sidebarPagingPayload.Contains('nativeThreadTemplatesByThreadId.get(threadId)')) 'Synthetic Recents should clone the matching native thread instead of the first available row.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_SOURCE_TEMPLATE_ATTR')) 'Synthetic Recents should remember which native thread supplied each cloned row.'
Assert-True ($sidebarPagingPayload.Contains('existingRowHasMatchingSource')) 'Synthetic Recents should rebuild rows that were created from an old or unrelated template.'
Assert-True ($sidebarPagingPayload.Contains('removeSyntheticNativeStatusIcons')) 'Synthetic Recents should remove stale native cloud status icons from existing rows.'
Assert-True ($sidebarPagingPayload.Contains("getReconciliationValue('liveSidebarCatalog'")) 'Sidebar paging should reuse one live catalog snapshot throughout a reconciliation.'
Assert-True ($sidebarPagingPayload.Contains('dirtyLiveCatalogBindings.add(binding)')) 'Live store subscriptions should invalidate only the binding that changed.'
Assert-True ($sidebarPagingPayload.Contains('refreshLiveThreadBinding(scope, binding)')) 'Sidebar refreshes should update dirty bindings incrementally instead of rescanning the entire store.'
Assert-True ($sidebarPagingPayload.Contains('LIVE_CATALOG_FULL_REFRESH_MS = 30000')) 'Full live catalog scans should be a low-frequency safety fallback.'
Assert-True ($sidebarPagingPayload.Contains('getRemoteProjectTimestampMsForRow')) 'Sidebar paging should fall back to remote project timestamps from React props.'
Assert-True ($sidebarPagingPayload.Contains('cloudEnvironment')) 'Sidebar paging should read the remote project cloud environment metadata.'
Assert-True ($sidebarPagingPayload.Contains("const titleElement = row.querySelector('[data-thread-title=""true""], .text-fade-truncate');")) 'Sidebar timestamps should target the inline title element, not the native row wrapper.'
Assert-True ($sidebarPagingPayload.Contains('timestampElement.parentElement !== titleHost')) 'Sidebar timestamps should be moved into the title flex row when a stale node already exists.'
Assert-True ($sidebarPagingPayload.Contains('sectionList.insertBefore(row, pager)')) 'Sidebar sorting should reorder the actual DOM rows before the pager.'
Assert-True ($sidebarPagingPayload.Contains('sortUnmanagedSidebarLists')) 'Sidebar sorting should cover lists outside the primary Projects and Tasks sections.'
Assert-True ($sidebarPagingPayload.Contains('hover:bg-token-list-hover-background')) 'Synthetic Threads fallback rows should keep hover styling.'
Assert-True ($sidebarPagingPayload.Contains('[data-app-action-sidebar-project-row]:hover { background-color: transparent !important; }')) 'Project names should not show a hover background.'
Assert-True ($sidebarPagingPayload.Contains('[data-radix-popper-content-wrapper]:has([class*="project-hover-card-row"])')) 'Project hover cards should remain suppressed across their popper wrapper.'
Assert-True ($sidebarPagingPayload.Contains('displayTitle')) 'Synthetic Threads labels should come from the live catalog display title.'
Assert-True ($sidebarPagingPayload.Contains("return title + ' (task)'")) 'Synthetic task threads should show a task suffix after the title.'
Assert-True ($sidebarPagingPayload.Contains("formatProjectThreadLabel('Recents', projectWindowContext.name)")) 'Project Recents headings should format mixed RTL/LTR project names.'
Assert-True ($sidebarPagingPayload.Contains('markerElement.setAttribute(THREAD_PROJECT_MARKER_ATTR')) 'Mixed RTL/LTR synthetic labels should use a separate marker span.'
Assert-True ($sidebarPagingPayload.Contains("return titleWithoutProjectMarker + ' (' + normalizedProjectTitle + ')'")) 'Hebrew-only project labels should remain at the logical title end.'
Assert-True ($sidebarPagingPayload.Contains('function isNativePinnedThreadRow(row)')) 'Pinned thread formatting should identify native pinned rows.'
Assert-True ($sidebarPagingPayload.Contains('row?.querySelector?.(''[data-app-action-sidebar-thread-pinned="true"]'')')) 'Pinned thread formatting should inspect the nested native thread control.'
Assert-True ($sidebarPagingPayload.Contains('function getProjectTitleForThreadRow(row)')) 'Pinned thread formatting should resolve project titles from the live catalog.'
Assert-True ($sidebarPagingPayload.Contains('props?.hoverCardProjectLabel')) 'Pinned thread formatting should read project labels from native hover-card props.'
Assert-True ($sidebarPagingPayload.Contains('props?.isProjectlessHoverCard !== true')) 'Pinned thread formatting should not label projectless threads as projects.'
Assert-True ($sidebarPagingPayload.Contains('if (pinnedProjectTitle && hasMixedHebrewEnglishText(title))')) 'Pinned project threads should format project names only for mixed RTL/LTR titles.'
Assert-True ($sidebarPagingPayload.Contains("return title + ' (task)'")) 'Pinned task threads should show a task suffix after the title.'
Assert-True ($sidebarPagingPayload.Contains('function setThreadLabel(row, label, baseLabel, updatedMs, displayBaseLabel)')) 'Thread labels should separate the stable base label from the displayed project suffix.'
Assert-True ($sidebarPagingPayload.Contains('const requestedBaseLabel = normalizeText(displayBaseLabel || nextBaseLabel);')) 'Pinned project labels should preserve the stable base label before formatting.'
Assert-True ($sidebarPagingPayload.Contains('const renderedBaseLabel = stripThreadProjectMarker(requestedBaseLabel, projectTitle);')) 'Existing project thread rows should format their project suffix at the shared render point.'
Assert-True ($sidebarPagingPayload.Contains('titleWithoutProjectMarker')) 'Project label formatting should avoid duplicating an existing project marker.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_PROJECT_MARKER_ATTR')) 'Project and task markers should use a dedicated span attribute.'
Assert-True ($sidebarPagingPayload.Contains('titleElement.appendChild(markerElement)')) 'Project and task markers should be appended inside the title text.'
Assert-True ($sidebarPagingPayload.Contains("markerElement.style.display = 'inline'")) 'Project and task markers should remain inline with the title text.'
Assert-True (-not $sidebarPagingPayload.Contains("markerElement.style.position = 'absolute'")) 'Project and task markers should not be positioned at the line edge.'
Assert-True ($sidebarPagingPayload.Contains("markerElement.className = 'whitespace-nowrap'")) 'Project and task markers should inherit the title font and color.'
Assert-True ($sidebarPagingPayload.Contains("titleElement.appendChild(labelRow.ownerDocument.createTextNode(' '))")) 'Project and task markers should have a visible space before them.'
Assert-True ($sidebarPagingPayload.Contains("? '(task)'")) 'Task markers should use the task label.'
Assert-True ($sidebarPagingPayload.Contains('(task)')) 'Task markers should use a dedicated `(task)` span.'
Assert-True ($sidebarPagingPayload.Contains('.replace(/\s+\(task\)$')) 'Task suffixes should be removed from the base text before rendering the marker span.'
Assert-True ($sidebarPagingPayload.Contains('normalizeText(label)')) 'Task markers should be detected from the full synthetic label.'
Assert-True ($sidebarPagingPayload.Contains('const isTaskLabel = /\s\(task\)$/')) 'Synthetic task rows should create their task marker span during construction.'
Assert-True ($sidebarPagingPayload.Contains('(!markerText || hasProjectMarkerElement)')) 'Existing rows should not skip marker-span reconciliation.'
Assert-True ($sidebarPagingPayload.Contains("getAttribute('aria-label') === 'Tasks'")) 'Native Tasks rows should receive a dedicated task marker span.'
Assert-True ($sidebarPagingPayload.Contains('const THREAD_KIND_ATTR')) 'Synthetic rows should retain whether they represent a project or task.'
Assert-True ($sidebarPagingPayload.Contains("clone.setAttribute(THREAD_KIND_ATTR, entry.kind || 'task')")) 'Synthetic task rows should retain their task kind for marker rendering.'
Assert-True ($sidebarPagingPayload.Contains('|| projectTitleMap.get(cwd)')) 'Synthetic tasks should resolve a project name from their working directory.'
Assert-True ($sidebarPagingPayload.Contains("const projectTitle = normalizeText(entry?.projectTitle);")) 'Synthetic tasks should use their actual project name when available.'
Assert-True ($sidebarPagingPayload.Contains('function hasMixedHebrewEnglishText(text)')) 'Project markers should be limited to mixed Hebrew/English titles.'
Assert-True ($sidebarPagingPayload.Contains('return formatProjectThreadLabel(title, projectTitle);')) 'English-only project threads and project tasks should show the real project name.'
Assert-True ($sidebarPagingPayload.Contains('Reapply the display label for existing synthetic rows too')) 'Existing synthetic rows should receive the updated project label.'
Assert-True ($sidebarPagingPayload.Contains('const baseLabel = getThreadBaseLabel(row);')) 'Pinned thread relabeling should preserve the original title across refreshes.'
Assert-True ($sidebarPagingPayload.Contains('getNativePinnedThreadIds')) 'Synthetic Recents should read pinned state from native thread rows.'
Assert-True ($sidebarPagingPayload.Contains('[data-app-action-sidebar-thread-pinned="true"]')) 'Pinned detection should query Codex''s explicit pinned marker.'
Assert-True ($sidebarPagingPayload.Contains('const isPinned = nativePinnedThreadIds.has(id);')) 'Synthetic Recents should resolve native pinned state for each thread.'
Assert-True ($sidebarPagingPayload.Contains('if (isPinned) continue;')) 'Pinned threads should be excluded from synthetic Recents.'
Assert-True ($sidebarPagingPayload.Contains('getSuppressedArchivedThreadIds')) 'Synthetic Recents should read Codex archive suppression state.'
Assert-True ($sidebarPagingPayload.Contains('getSuppressedArchivedConversationIds')) 'Archived-thread detection should use Codex''s canonical suppressed conversation list.'
Assert-True ($sidebarPagingPayload.Contains('if (suppressedArchivedThreadIds.has(id)) continue;')) 'Archived threads should be excluded from synthetic Recents.'
Assert-True ($sidebarPagingPayload.Contains('if (threadId && suppressedArchivedThreadIds.has(threadId)) row.remove();')) 'The final archived row should be removed even while empty-catalog gap protection is active.'
Assert-True ($sidebarPagingPayload.Contains('const entriesByThreadId = new Map();')) 'Synthetic Recents should deduplicate catalog records by thread id.'
Assert-True ($sidebarPagingPayload.Contains("kind === 'project' && existing.kind === 'task'")) 'Project classification should win when one thread is reported as both project and task.'
Assert-True ($sidebarPagingPayload.Contains('Array.from(entriesByThreadId.values())')) 'Synthetic Recents should render the deduplicated thread entries.'
Assert-True ($sidebarPagingPayload.Contains('projectGroupByThreadId')) 'Synthetic Recents should index project ownership by normalized thread id before classifying entries.'
Assert-True ($sidebarPagingPayload.Contains('projectGroupByThreadId.get(id) || getProjectGroupForThreadKey')) 'Synthetic Recents should prefer the normalized project ownership index.'
Assert-True ($sidebarPagingPayload.Contains('|| projectTitleMap.get(cwd)')) 'Synthetic tasks should show the project name resolved from their working directory.'
Assert-True ($sidebarPagingPayload.Contains('function getManagedWorktreeProject(cwd, projectTitleMap)')) 'Codex-managed worktrees should resolve to a uniquely matching saved project.'
Assert-True ($sidebarPagingPayload.Contains('function isManagedWorktreeThreadById(threadId)')) 'Sidebar paging should identify a managed worktree for the active thread.'
Assert-True ($sidebarPagingPayload.Contains("else clone.removeAttribute(THREAD_BRANCH_ATTR);")) 'Synthetic rows should drop a stale branch when the current thread has no catalog branch value.'
Assert-True ($sidebarPagingPayload.Contains("if (domBranch && domBranch.toLowerCase() !== 'unknown') return domBranch;")) 'Sidebar branch lookup should skip an unknown placeholder and continue to stronger sources.'
Assert-True ($sidebarPagingPayload.Contains("const kind = projectGroup || hasNativeProjectMembership || worktreeProject ? 'project' : 'task';")) 'Ordinary tasks should remain tasks while managed worktrees can inherit project ownership.'
Assert-True ($sidebarPagingPayload.Contains("kind: existing.kind === 'project' || nativeEntry.kind === 'project' ? 'project' : 'task'")) 'Native project ownership should not be lost when merging a stale task catalog entry.'
Assert-True ($sidebarPagingPayload.Contains("if (projectWindowContext) return title")) 'Project-window thread labels should omit the project suffix without adding a task suffix.'
Assert-True ($sidebarPagingPayload.Contains('getProjectWindowContext')) 'Sidebar paging should detect project-window context.'
Assert-True ($sidebarPagingPayload.Contains('codexPlusProjectId')) 'Sidebar paging should read the project id from the startup URL.'
Assert-True ($sidebarPagingPayload.Contains('PAGE_START_TIME')) 'Project windows should distinguish the newly created page from the existing main page.'
Assert-True ($sidebarPagingPayload.Contains('tryClaimPendingProjectWindowContext')) 'Project windows should retry the shared context claim after startup.'
Assert-True ($sidebarPagingPayload.Contains('adoptProjectWindowContext')) 'Project windows should apply project metadata when the handoff becomes visible.'
Assert-True ($sidebarPagingPayload.Contains("kind !== 'project'")) 'Project windows should exclude projectless task threads.'
Assert-True ($sidebarPagingPayload.Contains('normalizeText(value).toLowerCase() === normalizeText(projectWindowContext.name).toLowerCase()')) 'Project windows should filter threads to the selected project, including managed worktrees.'
Assert-True ($sidebarPagingPayload.Contains("get('initialRoute')")) 'Sidebar paging should read encoded startup routes.'
Assert-True ($sidebarPagingPayload.Contains("homeUrl.searchParams.set('initialRoute', '/')")) 'Project windows should normalize their carrier route back to the home route.'
Assert-True ($sidebarPagingPayload.Contains('__CODEX_PLUS_PROJECT_WINDOW_CONTEXT')) 'Project context should remain available to the menu action after route normalization.'
Assert-True ($sidebarPagingPayload.Contains('reinforceProjectWindowMetadata')) 'Project-window metadata should remain visible to native title synchronization.'
Assert-True ($sidebarPagingPayload.Contains('codexPlusPendingProjectWindows')) 'Project windows should claim queued context from the shared Plus session.'
Assert-True ($sidebarPagingPayload.Contains("formatProjectThreadLabel('Recents', projectWindowContext.name)")) 'Project windows should name the synthetic section Recents with the project name.'
Assert-True ($sidebarPagingPayload.Contains("spec.key === 'projects'")) 'Project windows should hide the native Projects section.'
Assert-True ($sidebarPagingPayload.Contains("recentThreadEntries.length === 0 && !projectWindowContext")) 'Project windows should keep their named Threads section when the project has no threads.'
Assert-True ($sidebarPagingPayload.Contains('data-codex-plus-thread-id')) 'Synthetic Threads rows should retain the source thread id for click proxying.'
Assert-True ($sidebarPagingPayload.Contains('const entries = Array.from(entriesByThreadId.values())')) 'Synthetic Threads should mirror the full live thread catalog without a recent-items cap.'
Assert-True ($sidebarPagingPayload.Contains('data-app-action-sidebar-thread-title')) 'Synthetic Threads should target the live Codex thread title element.'
Assert-True ($sidebarPagingPayload.Contains("data-codex-plus-sidebar-synthetic-section")) 'Sidebar paging should mark synthetic sections explicitly.'
Assert-True ($sidebarPagingPayload.Contains("data-codex-plus-sidebar-synthetic-list")) 'Synthetic Threads should mark their list so source lookups can skip it.'
Assert-True ($sidebarPagingPayload.Contains("data-codex-plus-source-list-label")) 'Synthetic Threads rows should preserve their source list label for click proxying.'
Assert-True ($sidebarPagingPayload.Contains('entry.sourceRowText || entry.title')) 'Synthetic thread labels should not replace the native source title used for click proxying.'
Assert-True ($sidebarPagingPayload.Contains('isPlaceholderThreadTitle')) 'Synthetic thread labels should recognize stale New chat/New task placeholders.'
Assert-True ($sidebarPagingPayload.Contains('isWorkingThreadStatus(record.threadRuntimeStatus)')) 'Synthetic thread labels should prefer the live conversation title while a thread is running.'
Assert-True ($sidebarPagingPayload.Contains('syncThreadToggleButton(headerButton, sectionContainer.hidden, threadsHeadingLabel);')) 'Project-window headers should resync their visible title after late context adoption.'
Assert-True ($sidebarPagingPayload.Contains('SIDEBAR_EXPANSION_STORAGE_KEY')) 'Sidebar expansion state should use a dedicated persistent storage key.'
Assert-True ($sidebarPagingPayload.Contains('getSidebarSectionKeyForToggle')) 'Sidebar expansion persistence should identify every native section toggle, including Pinned.'
Assert-True ($sidebarPagingPayload.Contains("if (heading === 'pinned') return 'pinned';")) 'Pinned should have its own persisted expansion state.'
Assert-True ($sidebarPagingPayload.Contains('saveSidebarProjectExpansion')) 'Project folder expansion state should be persisted per project.'
Assert-True ($sidebarPagingPayload.Contains('restoreSidebarExpansionState')) 'Sidebar expansion state should be restored during startup.'
Assert-True ($sidebarPagingPayload.Contains('startSidebarExpansionRestore')) 'Sidebar expansion restoration should retry while native sections mount.'
Assert-True ($sidebarPagingPayload.Contains("applyStoredSyntheticSectionExpansion(shell, 'threads')")) 'Synthetic Recents expansion state should be restored before it is shown.'
Assert-True ($sidebarPagingPayload.Contains("saveSidebarSectionExpansion('threads', !nextCollapsed)")) 'Synthetic Recents toggles should persist their expansion state.'
Assert-True ($sidebarPagingPayload.Contains('Mark all as read')) 'Recents should expose a mark-all-as-read action.'
Assert-True ($sidebarPagingPayload.Contains('markConversationAsRead')) 'Mark-all-as-read should call Codex''s canonical conversation read API.'
Assert-True ($sidebarPagingPayload.Contains('setConversationUnreadState')) 'Mark-all-as-read should retain Codex''s mounted manager fallback.'
Assert-True ($sidebarPagingPayload.Contains('markAllRecentThreadsRead')) 'Recents should mark every rendered recent thread through Codex state.'
Assert-True ($sidebarPagingPayload.Contains('aria-busy')) 'Mark-all-as-read should expose its in-progress state accessibly.'
Assert-True ($sidebarPagingPayload.Contains('findSourceRowInList')) 'Synthetic Threads should auto-expand paged lists before proxying clicks.'
Assert-True ($sidebarPagingPayload.Contains('data-codex-plus-thread-navigation-pending')) 'Synthetic Threads should suppress duplicate navigation while a collapsed source section is being opened.'
Assert-True ($sidebarPagingPayload.Contains('A real pointer activation emits both pointerup and click.')) 'Synthetic Threads should document the duplicate pointer/click activation guard.'
Assert-True ($sidebarPagingPayload.Contains("      stopSyntheticEvent();`n      // A real pointer activation emits both pointerup and click.")) 'Synthetic Threads should stop duplicate click propagation before checking navigation pending state.'
Assert-True ($sidebarPagingPayload.Contains('getAppScopeFromSidebar')) 'Synthetic Threads should locate Codex''s mounted React app scope for direct navigation.'
Assert-True (-not $sidebarPagingPayload.Contains('getInternalNavigationModules')) 'Synthetic navigation should not wait for Codex private module imports.'
Assert-True (-not $sidebarPagingPayload.Contains('await import(')) 'Synthetic navigation and preloading should use mounted managers instead of importing the private app bundle.'
Assert-True (-not $sidebarPagingPayload.Contains('manager.activateThreadSummary(threadId)')) 'Synthetic Threads should not activate the native summary and expand its source project.'
Assert-True ($sidebarPagingPayload.Contains('if (!projectClosedSuppressedThreadIds.has(normalizedProjectId)) return;')) 'A direct user project expansion should cancel the synthetic-navigation collapse stabilizer.'
Assert-True ($sidebarPagingPayload.Contains('data-codex-plus-project-threads-hidden')) 'Closed source projects should expose a stable project-thread visibility marker.'
Assert-True (-not $sidebarPagingPayload.Contains("          || !expanded`n          || projectClosedSuppressedThreadIds.has(projectId)")) 'Ordinary native project collapse should not be overridden with display:none while React is reconciling it.'
Assert-True ($sidebarPagingPayload.Contains('[data-app-action-sidebar-project-list-id]')) 'The project-thread visibility guard should target the complete native child-thread list.'
Assert-True ($sidebarPagingPayload.Contains('div.contents:not(:has([data-app-action-sidebar-project-row]))')) 'The project-thread visibility guard should hide unlabelled modern child thread containers.'
Assert-True ($sidebarPagingPayload.Contains('section[data-app-action-sidebar-section-heading="Projects"]')) 'The Projects-section visibility guard should target modern Projects section descendants.'
Assert-True ($sidebarPagingPayload.Contains('waitForSourceRow')) 'Synthetic navigation should wait for an unmounted source project row to appear.'
Assert-True ($sidebarPagingPayload.Contains('function isProjectRowVisible(projectRow, projectShell)')) 'Project child threads should track whether their owning project row is visibly mounted.'
Assert-True ($sidebarPagingPayload.Contains('|| !projectRowVisible')) 'A hidden project row must not leave standalone child threads visible in the Projects section.'
Assert-True (-not $sidebarPagingPayload.Contains('projectThreadVisibilityObserver')) 'Project visibility should reconcile through the debounced sidebar observer instead of a competing synchronous observer.'
Assert-True (-not $sidebarPagingPayload.Contains('window.setInterval(alignAllProjectThreadLists, 1000)')) 'Project-thread alignment should not continuously force layout while projects are open or closing.'
Assert-True (-not $sidebarPagingPayload.Contains("    alignAllProjectThreadLists();`n  }`n`n  function suppressProjectThreads")) 'Visibility reconciliation should not synchronously measure layout during native project collapse.'
Assert-True ($sidebarPagingPayload.Contains('PROJECTS_SECTION_COLLAPSED_ATTR')) 'Project threads should also stay hidden while the Projects section is collapsed.'
Assert-True ($sidebarPagingPayload.Contains('data-codex-plus-projects-list-hidden')) 'A navigation-suppressed Projects list should remain hidden before React paints it.'
Assert-True ($sidebarPagingPayload.Contains('projectsSectionSuppressedThreadIds.clear()')) 'A direct user Projects-section expansion should release navigation-only thread suppression.'
Assert-True ($sidebarPagingPayload.Contains('getReactRouterNavigatorFromSidebar')) 'Active-thread recovery should locate Codex''s mounted React Router navigator.'
Assert-True ($sidebarPagingPayload.Contains('cachedRouterNavigator')) 'Synthetic navigation should reuse the mounted router instead of rescanning React on every existing-thread click.'
Assert-True ($sidebarPagingPayload.Contains('ROUTER_CONTEXT_FALLBACK_INTERVAL_MS')) 'Synthetic navigation router fallback scans should be throttled while the renderer is mounting.'
Assert-True ($sidebarPagingPayload.Contains('document.querySelectorAll(''*'')')) 'Synthetic navigation should fall back to the mounted document-wide router provider when the sidebar is outside its React ancestry.'
Assert-True ($sidebarPagingPayload.Contains('const seenFibers = new Set()')) 'Synthetic navigation should avoid rescanning duplicate React fibers during router fallback discovery.'
Assert-True ($sidebarPagingPayload.Contains('The Router provider can be outside the sidebar''s React ancestry')) 'Synthetic active-state detection should use the document-wide router location fallback.'
Assert-True ($sidebarPagingPayload.Contains('const sourceRow = findRowByThreadId(threadId)') -or $sidebarPagingPayload.Contains('let sourceRow = findRowByThreadId(threadId)')) 'Synthetic Threads should resolve the matching native row before activation.'
Assert-True ($sidebarPagingPayload.Contains('dispatchRowClick(sourceRow)')) 'Synthetic Threads should delegate existing-thread activation to Codex''s native row handler.'
$loadingMonitorIndex = $sidebarPagingPayload.LastIndexOf('startThreadNavigationLoading(threadId);')
$syntheticRevealIndex = $sidebarPagingPayload.IndexOf('syntheticNavigationReveal = {')
Assert-True ($loadingMonitorIndex -ge 0 -and $syntheticRevealIndex -gt $loadingMonitorIndex) 'Synthetic navigation should start its loading monitor before the pending id masks the previous active thread.'
Assert-True ($sidebarPagingPayload.Contains('waitForSourceRow')) 'Synthetic Threads should allow a collapsed native section to remount its source row before giving up.'
Assert-True ($sidebarPagingPayload.Contains('sidebarCatalogGuardUntil')) 'Synthetic navigation should hold the last stable catalog while the native existing-thread route remounts.'
Assert-True ($sidebarPagingPayload.Contains('SYNTHETIC_NAVIGATION_REVEAL_MAX_MS')) 'Synthetic navigation should bound its catalog guard.'
Assert-True (-not $sidebarPagingPayload.Contains("routerNavigator.push('/local/' + threadId)")) 'Synthetic Threads should not push a competing route while Codex is remounting an existing thread.'
Assert-True (-not $sidebarPagingPayload.Contains('const hydrationPromise = startThreadNavigationHydration(manager, threadId)')) 'Synthetic Threads should not hydrate the manager from its cloned row click handler.'
Assert-True ($sidebarPagingPayload.Contains("typeof candidate.hydrateBackgroundThreads === 'function'")) 'Synthetic navigation should resolve managers through the canonical hydration API.'
Assert-True ($sidebarPagingPayload.Contains("typeof candidate.getThreadWorkspaceState === 'function'")) 'Startup preload should retain its complete-turn manager contract.'
Assert-True ($sidebarPagingPayload.Contains('getThreadHydrationManager(scope, true)')) 'Startup preload should opt into the stricter complete-turn manager contract.'
Assert-True ($sidebarPagingPayload.Contains('requireCompleteTurnApis = false')) 'Synthetic navigation should default to the lightweight manager contract.'
Assert-True ($sidebarPagingPayload.Contains('const cachedBindings = scope?.node?.cachedBindings')) 'Synthetic navigation should support legacy cached manager bindings.'
Assert-True ($sidebarPagingPayload.Contains("scope.get(binding, 'local')")) 'Synthetic navigation should resolve legacy manager bindings on the local host.'
Assert-True ($sidebarPagingPayload.Contains('function getConversationHistoryMetrics(conversation)')) 'Synthetic navigation should inspect both legacy and canonical conversation history.'
Assert-True ($sidebarPagingPayload.Contains('function hasUsableConversationHistory(conversation)')) 'Synthetic navigation should distinguish loaded history from an empty conversation placeholder.'
Assert-True ($sidebarPagingPayload.Contains('existingConversation && hasUsableConversationHistory(existingConversation)')) 'Synthetic navigation should bypass hydration only when the registered conversation has usable history.'
Assert-True ($sidebarPagingPayload.Contains('manager.loadBackgroundThreadHistoryPage(threadId)')) 'Synthetic navigation should apply Codex''s background history page before routing an empty placeholder.'
Assert-True ($sidebarPagingPayload.Contains("'thread navigation background history'")) 'Synthetic navigation background history should use a bounded phase label.'
Assert-True (-not $sidebarPagingPayload.Contains('if (existingConversation && Array.isArray(existingConversation.turns))')) 'Synthetic navigation should not treat an empty turns array as loaded history.'
Assert-True ($sidebarPagingPayload.Contains('manager.resumeConversationForUnavailableOwner.bind(manager)')) 'Synthetic navigation should resume threads before loading history.'
Assert-True ($sidebarPagingPayload.Contains('resumeConversation(threadId, resumeOptions)')) 'Synthetic thread preload should pass the conversation id to current resume APIs.'
Assert-True ($sidebarPagingPayload.Contains('typeof manager?.maybeResumeConversation === ''function''')) 'Synthetic navigation should retain compatibility with older resume APIs.'
Assert-True ($sidebarPagingPayload.Contains("'thread navigation resume'")) 'Synthetic navigation resume should use a bounded phase label.'
Assert-True ($sidebarPagingPayload.Contains('completeTurnsError')) 'Synthetic navigation should tolerate a concurrent resume when hydrated turns are already available.'
Assert-True ($sidebarPagingPayload.Contains('manager.getCompleteConversationTurns(threadId)')) 'Synthetic navigation should materialize normalized turn history in the background.'
Assert-True ($sidebarPagingPayload.Contains("'thread navigation history'")) 'Synthetic navigation history materialization should use a bounded phase label.'
Assert-True ($sidebarPagingPayload.Contains('hydrateThreadForNavigation')) 'Synthetic navigation should retain full conversation hydration for the background render path.'
Assert-True ($sidebarPagingPayload.Contains('startThreadNavigationHydration')) 'Synthetic navigation should start history hydration without blocking the route.'
Assert-True (-not ($sidebarPagingPayload.Contains('await hydrateThreadForNavigation(manager, threadId)'))) 'Synthetic navigation should not wait for full history before changing the route.'
Assert-True ($sidebarPagingPayload.Contains('Thread navigation unavailable')) 'Synthetic navigation should report a failure if no matching native row is mounted.'
Assert-True ($sidebarPagingPayload.Contains('getReactThreadStatusState')) 'Synthetic Threads should read thread status from the native row React fiber.'
Assert-True ($sidebarPagingPayload.Contains('getReactFiberCandidates')) 'Synthetic Threads should inspect all live React fibers in a native row.'
Assert-True ($sidebarPagingPayload.Contains('getNativeThreadRows')) 'Synthetic Threads should discover native rows from the live sidebar DOM.'
Assert-True ($sidebarPagingPayload.Contains('data-codex-plus-thread-navigation-overlay')) 'Thread navigation should expose a dedicated main-surface loading overlay.'
Assert-True ($sidebarPagingPayload.Contains("setStatus('- Loading thread')")) 'Thread loading should publish its status to the badge.'
Assert-True ($sidebarPagingPayload.Contains('function getThreadConversationViewId(root)')) 'Render recovery should verify the conversation component is bound to the active thread.'
Assert-True ($sidebarPagingPayload.Contains('function hasVisibleRenderedThreadTurns(root)')) 'Render recovery should require virtualized turns to intersect the actual scroll viewport.'
Assert-True ($sidebarPagingPayload.Contains('rect.bottom <= viewportRect.top')) 'Render recovery should reject turns stranded outside the viewport.'
Assert-True ($sidebarPagingPayload.Contains("document.visibilityState !== 'visible'")) 'Route remount fallback should wait for a visible Codex window.'
Assert-True ($sidebarPagingPayload.Contains('|| document.hidden')) 'Route remount fallback should also reject hidden documents.'
Assert-True ($sidebarPagingPayload.Contains('function notifyThreadRenderSnapshot(manager, threadId)')) 'Render recovery should expose a targeted snapshot invalidation path for follower windows.'
Assert-True ($sidebarPagingPayload.Contains('historyInvalidation: true')) 'Follower render recovery should invalidate the canonical history snapshot that React may have missed.'
Assert-True ($sidebarPagingPayload.Contains('includeAnyCallbacks: true')) 'Follower render recovery should notify both conversation-specific and any-conversation subscribers.'
Assert-True ($sidebarPagingPayload.Contains('notifyThreadRenderSnapshot(manager, threadId)')) 'Render recovery should use the targeted history snapshot wake before remeasuring the virtualizer.'
Assert-True ($sidebarPagingPayload.Contains('historyMetrics.turnCount === 0 || historyMetrics.itemCount === 0')) 'Render recovery should leave genuinely empty or still-loading conversations to Codex.'
Assert-True ($sidebarPagingPayload.Contains('canonicalHistory?.isComplete !== true')) 'Render recovery should not reload canonical history that is already complete.'
Assert-True ($sidebarPagingPayload.Contains('manager.notifyConversationUpdated(threadId)')) 'Render recovery should retain a generic conversation callback fallback without changing session data.'
Assert-True ($sidebarPagingPayload.Contains("window.dispatchEvent(new Event('resize'))")) 'Render recovery should remeasure the virtualized message list after a window wake.'
Assert-True ($sidebarPagingPayload.Contains('function hasThreadComposerDraft()')) 'Render recovery should preserve unsent composer text before remounting a view.'
Assert-True ($sidebarPagingPayload.Contains('manager.getThreadExecutionState?.(threadId)')) 'Render recovery should not remount a thread with an active turn.'
Assert-True ($sidebarPagingPayload.Contains('function requestThreadRenderRecoveryRemount(threadId, generation)')) 'Render recovery should have a bounded route-remount fallback for stale virtualizers.'
Assert-True ($sidebarPagingPayload.Contains('threadRenderRecoveryState.remountAttempted')) 'Render recovery should attempt the route remount only once per wake cycle.'
Assert-True ($sidebarPagingPayload.Contains("navigate('/')")) 'Render recovery should unmount the stale thread view before restoring its exact route.'
Assert-True (-not $sidebarPagingPayload.Contains('window.location.reload')) 'Thread recovery should not reload the renderer or discard unrelated view state.'
Assert-True ($sidebarPagingPayload.Contains("document.addEventListener('visibilitychange', handleWake)")) 'Render recovery should retry when a background window becomes visible.'
Assert-True ($sidebarPagingPayload.Contains("window.addEventListener('focus', handleWake)")) 'Render recovery should also respond to native window focus.'
Assert-True ($sidebarPagingPayload.Contains('generation !== threadRenderRecoveryGeneration')) 'Render recovery should ignore stale async completions after a window wake or thread switch.'
Assert-True ($sidebarPagingPayload.Contains('threadRenderRecoveryQueued = true')) 'Render recovery should queue a wake that overlaps an in-flight history read.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_RENDER_RECOVERY_MAX_ATTEMPTS = 3')) 'Render recovery should be bounded to avoid repeated work in a broken renderer.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_RENDER_RECOVERY_MAX_WAIT_ATTEMPTS = 12')) 'Render recovery should retry briefly while a follower history is still arriving.'
Assert-True ($sidebarPagingPayload.Contains('function scheduleThreadRenderRecoveryWait(threadId, generation)')) 'Render recovery should keep polling a newly navigated thread until its canonical history is ready.'
Assert-True ($sidebarPagingPayload.Contains("phase: 'waiting-for-history'")) 'Render recovery should expose a distinct waiting state while history hydration is in flight.'
Assert-True ($sidebarPagingPayload.Contains('window.__CODEX_PLUS_THREAD_RENDER_RECOVERY = threadRenderRecoveryState')) 'Render recovery should expose lightweight diagnostics for live verification.'
Assert-True (-not $sidebarPagingPayload.Contains('warmStartupThreadNavigation')) 'Startup should not import Codex private modules while the app module graph is still evaluating.'
Assert-True ($sidebarPagingPayload.Contains("window.addEventListener('load', beginStartupPreload")) 'Startup preloading should wait for the full app load event.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_PRELOAD_START_DELAY_MS = 500')) 'Startup preloading should leave a short settling interval after full load.'
Assert-True ($sidebarPagingPayload.Contains('startupThreadPreloadPromises')) 'Synthetic thread preload state should remain available for diagnostics.'
Assert-True ($sidebarPagingPayload.Contains('const THREAD_PRELOAD_ENABLED = false;')) 'Synthetic Recents should avoid competing full-history startup reads.'
Assert-True ($sidebarPagingPayload.Contains('if (THREAD_PRELOAD_ENABLED) window.setTimeout(preloadStartupThreads, 0);')) 'Synthetic thread preloading should remain explicitly gated for compatibility.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_PRELOAD_SPINNER_ATTR')) 'Synthetic threads should show a loading indicator during preload.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_PRELOAD_COMPLETE_ATTR')) 'Synthetic threads should retain a completed indicator after preload.'
Assert-True ($sidebarPagingPayload.Contains('!working && Boolean(threadId && startupThreadPreloadActiveIds.has(threadId))')) 'Synthetic threads should hide the preload spinner while the real thread is working.'
Assert-True ($sidebarPagingPayload.Contains('!working && Boolean(threadId && startupThreadPreloadCompletedIds.has(threadId))')) 'Synthetic threads should hide a stale preload completion mark while the real thread is working.'
Assert-True ($sidebarPagingPayload.Contains('positionSyntheticPreloadIndicator')) 'Preload indicators should be positioned on the left side of synthetic threads.'
Assert-True ($sidebarPagingPayload.Contains("indicator.style.left = '0px'")) 'Preload indicators should remain inside the visible row bounds.'
Assert-True ($sidebarPagingPayload.Contains("button.classList.add('pl-2')")) 'Synthetic thread rows should match the project-thread text inset without moving the preload indicator.'
Assert-True ($sidebarPagingPayload.Contains("button.style.paddingLeft = '8px'")) 'Synthetic thread rows should apply the small project-thread text inset explicitly.'
Assert-True ($sidebarPagingPayload.Contains("element.classList.contains('w-4')")) 'Synthetic thread rows should remove the inherited project-thread icon slot.'
Assert-True ($sidebarPagingPayload.Contains('const hasRtlTitleText = /[\u0590-\u05FF')) 'Synthetic Recents titles should detect Hebrew content before choosing direction.'
Assert-True ($sidebarPagingPayload.Contains("titleElement.style.direction = hasRtlTitleText ? 'rtl' : 'ltr'")) 'Synthetic Recents titles should keep English-only labels LTR.'
Assert-True ($sidebarPagingPayload.Contains("titleElement.style.textAlign = hasRtlTitleText ? 'right' : 'left'")) 'Synthetic Recents titles should align according to their content direction.'
Assert-True ($sidebarPagingPayload.Contains("titleElement.style.unicodeBidi = hasRtlTitleText ? 'plaintext' : 'isolate'")) 'Synthetic Recents titles should place mixed-language project suffixes at the visual end.'
Assert-True ($sidebarPagingPayload.Contains("titleHost.style.paddingLeft = '24px'")) 'Synthetic Recents titles should reserve a fixed left inset for status indicators.'
Assert-True ($sidebarPagingPayload.Contains('applySyntheticThreadIndent(row);')) 'Synthetic thread rows should normalize the inset when existing rows are reused.'
Assert-True ($sidebarPagingPayload.Contains("aria-label', 'Preloading thread'")) 'Preload loading indicators should be accessible.'
Assert-True ($sidebarPagingPayload.Contains("aria-label', 'Thread preloaded'")) 'Preload completion indicators should be accessible.'
Assert-True ($sidebarPagingPayload.Contains('if (svg) svg.replaceWith(check)')) 'The preload check should replace the spinner graphic in the same centered slot.'
Assert-True (-not $sidebarPagingPayload.Contains('if (svg) svg.replaceChildren()')) 'The preload check should not retain an empty spinner SVG that shifts it toward the title.'
Assert-True ($sidebarPagingPayload.Contains('startupThreadPreloadCompletedIds.add(threadId)')) 'Each thread should transition to the completed indicator after preload.'
Assert-True ($sidebarPagingPayload.Contains("hydrationManager.hydrateBackgroundThreads([threadId], { includeTurns: true })")) 'Startup preloading should hydrate complete turns through Codex''s canonical background path.'
Assert-True ($sidebarPagingPayload.Contains('hydrationManager.loadBackgroundThreadHistoryPage(threadId)')) 'Startup preloading should apply background history when canonical hydration returns a metadata-only placeholder.'
Assert-True ($sidebarPagingPayload.Contains('Some Codex builds do not expose the resume requirement')) 'Startup preloading should retry history after an implicit resume requirement.'
Assert-True ($sidebarPagingPayload.Contains('ensureThreadResumedForHistory')) 'Startup preloading should resume conversations before retrying history.'
Assert-True ($sidebarPagingPayload.Contains('hydrationManager.getCompleteConversationTurns(threadId)')) 'Startup preloading should finish canonical history before marking a thread complete.'
Assert-True ($sidebarPagingPayload.Contains("'complete background history'")) 'Startup complete-history loading should use a bounded phase label.'
Assert-True (-not $sidebarPagingPayload.Contains('installThreadPreloadReadCache')) 'Startup preloading should not monkey-patch readThread and risk a self-referential hydration wait.'
Assert-True (-not $sidebarPagingPayload.Contains('startupThreadOriginalReadThread')) 'Startup preloading should leave Codex''s readThread method intact.'
Assert-True ($sidebarPagingPayload.Contains('startupThreadPreloadCompletedIds.has(threadId)')) 'Only fully hydrated synthetic preloads should bypass the redundant thread-loading overlay.'
Assert-True (-not $sidebarPagingPayload.Contains('getThreadResumeFunction')) 'Startup preloading should not depend on a private resume helper.'
Assert-True ($sidebarPagingPayload.Contains('getThreadHydrationManager')) 'Startup preloading should resolve the full app-server manager required for conversation hydration.'
Assert-True ($sidebarPagingPayload.Contains("typeof candidate.hydrateBackgroundThreads === 'function'")) 'The preload manager should expose Codex''s canonical background hydration path.'
Assert-True ($sidebarPagingPayload.Contains('typeof candidate.getThreadWorkspaceState')) 'The preload manager should be distinguished from the lightweight sidebar conversation manager.'
Assert-True ($sidebarPagingPayload.Contains('let historyMetrics = getConversationHistoryMetrics(hydratedConversation)')) 'Preload completion should validate the conversation store consumed by the thread view.'
Assert-True ($sidebarPagingPayload.Contains('historyMetrics.itemCount === 0')) 'Preload completion should reject empty placeholder turns.'
Assert-True ($sidebarPagingPayload.Contains('getConversationHistoryMetrics(hydratedConversation)')) 'Preload completion should validate canonical history when the compatibility turns array is empty.'
Assert-True ($sidebarPagingPayload.Contains('threadTurnCounts')) 'Live preload diagnostics should report hydrated turn counts.'
Assert-True ($sidebarPagingPayload.Contains('threadItemCounts')) 'Live preload diagnostics should report hydrated item counts.'
Assert-True (-not $sidebarPagingPayload.Contains('THREAD_PRELOAD_MIN_DISPLAY_MS')) 'Preload completion should not wait on renderer timers that may be throttled in background windows.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_PRELOAD_TIMEOUT_MS = 15000')) 'Thread preloading should have a finite deadline.'
Assert-True ($sidebarPagingPayload.Contains('withThreadPreloadTimeout')) 'Background hydration operations should be bounded so their indicators cannot remain forever.'
Assert-True ($sidebarPagingPayload.Contains('preload: startupThreadPreloadState')) 'Live preload phase diagnostics should be exposed for verification.'
Assert-True ($sidebarPagingPayload.Contains('startupThreadPreloadFailedIds')) 'Failed preload attempts should not be retried on every sidebar refresh.'
Assert-True ($sidebarPagingPayload.Contains('threadId !== activeThreadId')) 'Startup preloading should skip the task that is already open.'
Assert-True ($sidebarPagingPayload.Contains('!workingThreadIds.has(threadId)')) 'Startup preloading should skip tasks that are currently working.'
Assert-True ($sidebarPagingPayload.Contains('syncStartupThreadPreloadIndicators')) 'Preload indicators should survive synthetic row rerenders.'
Assert-True ($sidebarPagingPayload.Contains("if (sectionKey === 'threads' && sectionList.hasAttribute(SYNTHETIC_LIST_ATTR))")) 'Synthetic section renders should restore completed preload indicators after paging.'
Assert-True ($sidebarPagingPayload.Contains("if (THREAD_PRELOAD_ENABLED && sectionKey === 'threads')")) 'Show more should preload newly revealed synthetic threads.'
Assert-True ($sidebarPagingPayload.Contains('!startupThreadPreloadCompletedIds.has(threadId)')) 'Incremental preloading should skip threads whose canonical history is already ready.'
Assert-True ($sidebarPagingPayload.Contains('!startupThreadPreloadActiveIds.has(threadId)')) 'Incremental preloading should not duplicate an active preload.'
Assert-True ($sidebarPagingPayload.Contains('for (const threadId of threadIds)')) 'Startup thread reads should run sequentially because Codex serializes thread/read work.'
Assert-True (-not $sidebarPagingPayload.Contains('Promise.all(threadIds.map')) 'Startup thread reads should not be launched as a competing parallel batch.'
Assert-True ($sidebarPagingPayload.Contains("if (THREAD_PRELOAD_ENABLED && sectionKey === 'threads')")) 'The Threads Show more action should hydrate newly revealed rows.'
Assert-True ($sidebarPagingPayload.Contains("(isSyntheticRecents ? firstUnloadedRow : (hiddenRows[loaded] || null))")) 'Sidebar Show more pagers should remain between visible and hidden conversation groups.'
Assert-True ($sidebarPagingPayload.Contains("const pagerPadding = sectionKey === 'threads' ? 'pl-6' : 'pl-2';")) 'Synthetic Recents Show more should align with the thread title inset.'
Assert-True ($sidebarPagingPayload.Contains('function getSidebarPagerRow(sectionList)')) 'Sidebar sorting should resolve both Plus-owned and native Show more rows as the paging boundary.'
Assert-True ($sidebarPagingPayload.Contains('row.hasAttribute(PAGER_ATTR) || isNativeSidebarPagerRow(row)')) 'Native project thread Show more rows should stay after the project threads during sorting.'
Assert-True ($sidebarPagingPayload.Contains("listLabel.startsWith('Scheduled tasks in ')")) 'Project thread lists should be identified independently from Tasks and Recents.'
Assert-True ($sidebarPagingPayload.Contains('function getRenderedTextStart(element)')) 'Project thread alignment should measure the rendered project title instead of assuming a fixed inset.'
Assert-True ($sidebarPagingPayload.Contains('function alignProjectThreadList(list)')) 'Project thread lists should align their titles with the project title.'
Assert-True ($sidebarPagingPayload.Contains('function alignAllProjectThreadLists()')) 'Project thread alignment should cover every mounted project list.'
Assert-True ($sidebarPagingPayload.Contains('window.setTimeout(alignAllProjectThreadLists, delayMs)')) 'Project thread alignment should be reapplied after late native mounts.'
Assert-True ($sidebarPagingPayload.Contains('list.style.setProperty(''padding-inline-start'', nextPadding + ''px'', ''important'')')) 'Project thread lists should apply the measured native title inset.'
Assert-True ($sidebarPagingPayload.Contains("row.hasAttribute('data-app-action-sidebar-project-row')")) 'Project title updates should preserve the native folder row structure.'
Assert-True ($sidebarPagingPayload.Contains('row.ownerDocument.getElementById(labelId)')) 'Project title updates should target the native aria-labelledby element instead of replacing the full row.'
Assert-True ($sidebarPagingPayload.Contains('projectTextRect.left - childTextRect.left')) 'Project thread alignment should compare the rendered title text positions, not their row containers.'
Assert-True ($sidebarPagingPayload.Contains("const labelRow = row.hasAttribute('data-app-action-sidebar-project-row')")) 'Project timestamp updates should target the project header instead of its first child thread.'
Assert-True ($sidebarPagingPayload.Contains("row.querySelector('[data-app-action-sidebar-project-row]') || row")) 'Project shell rows should resolve their nested clickable header before changing labels.'
Assert-True ($sidebarPagingPayload.Contains('for (const duplicateTimestampElement of timestampElements)')) 'Native timestamp rendering should remove duplicate elements left by earlier reconciliations.'
Assert-True ($sidebarPagingPayload.Contains('createThreadNavigationOverlay')) 'Thread navigation should render the spinner in the main conversation area.'
Assert-True ($sidebarPagingPayload.Contains('startThreadNavigationLoadingMonitor')) 'Thread navigation should monitor native and synthetic thread activation.'
Assert-True ($sidebarPagingPayload.Contains('isThreadNavigationReady')) 'Thread navigation should remove the spinner after the target conversation renders.'
Assert-True ($sidebarPagingPayload.Contains('conversationText.length > 0')) 'Thread navigation should keep the spinner visible while the replacement conversation is still empty.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_NAVIGATION_MIN_DISPLAY_MS')) 'Thread navigation should keep the spinner visible long enough to be noticed.'
Assert-True ($sidebarPagingPayload.Contains('SIDEBAR_POLL_INTERVAL_MS = 30000')) 'Sidebar fallback polling should stay infrequent because live store subscriptions drive normal updates.'
Assert-True ($sidebarPagingPayload.Contains('USER_ACTIVITY_SETTLE_MS = 500')) 'Sidebar reconciliation should wait until typing and scrolling have settled.'
Assert-True ($sidebarPagingPayload.Contains("['beforeinput', 'keydown', 'wheel', 'touchmove', 'scroll']")) 'Sidebar reconciliation should track the user interactions that are sensitive to main-thread jank.'
Assert-True ($sidebarPagingPayload.Contains('activityAge < USER_ACTIVITY_SETTLE_MS')) 'A scheduled sidebar refresh should defer while the user is actively typing or scrolling.'
Assert-True ($sidebarPagingPayload.Contains('if (threadNavigationState)')) 'Sidebar reconciliation should wait until an in-progress thread navigation has rendered.'
Assert-True ($sidebarPagingPayload.Contains('SIDEBAR_NAVIGATION_REFRESH_RETRY_MS')) 'Deferred sidebar reconciliation should retry after navigation without blocking the conversation render.'
Assert-True ($sidebarPagingPayload.Contains('authoritativeUnread')) 'Synthetic unread state should prefer the current native or live read state over stale indicators.'
Assert-True ($sidebarPagingPayload.Contains('const catalogUnread = typeof entryUnread === ''boolean'' ? entryUnread : null;')) 'Synthetic Recents should retain the unread decision made while building each live catalog entry.'
Assert-True ($sidebarPagingPayload.Contains('catalogUnread !== null')) 'Synthetic Recents should prefer the entry unread decision when syncing its indicator.'
Assert-True ($sidebarPagingPayload.Contains('unread: isUnread')) 'Recent thread entries should carry unread state into row synchronization.'
Assert-True ($sidebarPagingPayload.Contains('getLiveThreadRecordById(catalog, threadId),')) 'Synthetic Recents should resolve the live record before passing entry state to its indicator synchronizer.'
Assert-True ($sidebarPagingPayload.Contains('entry.unread')) 'Synthetic Recents should pass the entry unread state to its indicator synchronizer.'
Assert-True ($sidebarPagingPayload.Contains('unreadStateKnown')) 'Live thread records should preserve whether unread state was explicitly reported.'
Assert-True ($sidebarPagingPayload.Contains('if (authoritativeUnread === false)')) 'Synthetic unread indicators should be removed when the source thread is explicitly read.'
Assert-True ($sidebarPagingPayload.Contains('getWorkingThreadIds')) 'Synthetic Threads should collect working native thread ids from React state.'
Assert-True ($sidebarPagingPayload.Contains('function getTaskbarWorkingDiagnostics')) 'Taskbar working state should expose renderer-side diagnostics.'
Assert-True ($sidebarPagingPayload.Contains('execution_in_progress')) 'Taskbar working diagnostics should record the execution state used for the decision.'
Assert-True ($sidebarPagingPayload.Contains('working_diagnostics: workingDiagnostics')) 'Taskbar reports should carry working diagnostics into the manager log.'
Assert-True ($sidebarPagingPayload.Contains('getLiveSidebarCatalog(true)')) 'Synthetic Threads should force-refresh live working state when source lists are collapsed.'
Assert-True ($sidebarPagingPayload.Contains("statusState?.type === 'loading'")) 'Synthetic Threads should use Codex''s loading status for the working spinner.'
Assert-True ($sidebarPagingPayload.Contains('runtimeStatusPriority')) 'Synthetic Threads should resolve duplicate runtime records by source priority.'
Assert-True ($sidebarPagingPayload.Contains('Once a source reports a terminal status')) 'Synthetic Threads should not preserve a stale loading status after completion.'
Assert-True ($sidebarPagingPayload.Contains('data-codex-plus-thread-working')) 'Synthetic Threads should publish working state separately from active selection state.'
Assert-True ($sidebarPagingPayload.Contains('shouldHideThreadTimestamp')) 'Thread timestamps should be hidden while a thread is working or unread.'
Assert-True ($sidebarPagingPayload.Contains("data-codex-plus-thread-unread")) 'Synthetic Threads should publish unread state for timestamp visibility.'
Assert-True ($sidebarPagingPayload.Contains('getThreadUnreadIndicator(row)')) 'Native unread indicators should also trigger timestamp hiding.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_NEEDS_INPUT_INDICATOR_ATTR')) 'Synthetic Recents should expose a dedicated Needs input indicator.'
Assert-True ($sidebarPagingPayload.Contains('THREAD_NEEDS_INPUT_ATTR')) 'Synthetic Recents should publish Needs input state on the matching thread row.'
Assert-True ($sidebarPagingPayload.Contains('function isNeedsInputStatus')) 'Synthetic Recents should recognize runtime states that require user input.'
Assert-True ($sidebarPagingPayload.Contains('function hasNeedsInputMarker')) 'Synthetic Recents should detect the native Needs input marker.'
Assert-True ($sidebarPagingPayload.Contains('function createThreadNeedsInputIndicator')) 'Synthetic Recents should render a question-mark input indicator.'
Assert-True ($sidebarPagingPayload.Contains("indicator.textContent = '?'")) 'The Needs input indicator should display a question mark.'
Assert-True ($sidebarPagingPayload.Contains('var(--vscode-textLink-activeBackground, #dbeafe)')) 'The Needs input indicator should use a blue background.'
Assert-True ($sidebarPagingPayload.Contains("indicator.style.width = '1.5rem'")) 'The Needs input indicator should use a compact circular size.'
Assert-True ($sidebarPagingPayload.Contains("indicator.style.borderRadius = '50%'")) 'The Needs input indicator should have a circular background.'
Assert-True ($sidebarPagingPayload.Contains("indicator.style.justifyContent = 'center'")) 'The question mark should be centered inside its circle.'
Assert-True ($sidebarPagingPayload.Contains('function positionSyntheticNeedsInputIndicator')) 'The Needs input indicator should use compact badge positioning.'
Assert-True ($sidebarPagingPayload.Contains("indicator.style.top = '50%'") -and $sidebarPagingPayload.Contains("indicator.style.right = '12px'") -and $sidebarPagingPayload.Contains("indicator.style.transform = 'translateY(-50%)'")) 'The sidebar Needs input badge should remain in its existing right-side position.'
Assert-True ($sidebarPagingPayload.Contains('function removeSyntheticWorkingIndicatorsForNeedsInput')) 'Needs input should remove the rotating working and preload indicators.'
Assert-True ($sidebarPagingPayload.Contains("row.getAttribute(THREAD_NEEDS_INPUT_ATTR) === 'true'")) 'Working and preload indicators should yield to the Needs input question mark.'
Assert-True ($sidebarPagingPayload.Contains('function syncThreadNeedsInputIndicator')) 'Synthetic Recents should synchronize Needs input state by matching thread id.'
Assert-True ($sidebarPagingPayload.Contains('entry.needsInput')) 'Synthetic Recents should retain Needs input state when the Projects source row is collapsed.'
Assert-True ($sidebarPagingPayload.Contains('function getTaskbarNeedsInputCount')) 'The injected sidebar payload should expose the Needs input count to the native taskbar bridge.'
Assert-True ($sidebarPagingPayload.Contains('hasTaskbarNeedsInput')) 'The injected sidebar payload should expose whether any thread needs input.'
Assert-True ($sidebarPagingPayload.Contains('removeSyntheticNativeNeedsInputMarkers')) 'Synthetic Recents should replace the native Needs input label with its compact question badge.'
Assert-True ($sidebarPagingPayload.Contains("timestampElement.style.setProperty('display', hidden ? 'none' : '')")) 'Working or unread thread timestamps should be hidden without losing their timestamp metadata.'
Assert-True ($sidebarPagingPayload.Contains("box-sizing: border-box !important; padding-right: ' + THREAD_TIMESTAMP_GUTTER + ' !important;")) 'Thread timestamp metadata should enforce the preserved title gutter even when Codex CSS rerenders.'
Assert-True ($sidebarPagingPayload.Contains('data-codex-plus-thread-spinner')) 'Synthetic Threads should render a loading spinner for working threads.'
Assert-True ($sidebarPagingPayload.Contains('animate-spin')) 'Synthetic Threads should use Codex''s animated spinner styling.'
Assert-True ($sidebarPagingPayload.Contains('never add a second indicator to a native row')) 'Native project threads should keep Codex''s sole working indicator.'
Assert-True ($sidebarPagingPayload.Contains('if (nativeRow) {')) 'Native project thread rows should use the native-only spinner path.'
Assert-True ($sidebarPagingPayload.Contains('removeSyntheticNativeWorkingIndicators')) 'Synthetic Recents should remove cloned native working indicators before syncing their own spinner.'
Assert-True ($sidebarPagingPayload.Contains("removeSyntheticNativeWorkingIndicators(row);`n    if (!working)")) 'Synthetic spinner cleanup should run only after the native-row guard.'
Assert-True ($sidebarPagingPayload.Contains('candidate.closest(ownedSelector)')) 'Synthetic spinner cleanup should preserve Plus-owned working and preload indicators.'
Assert-True ($sidebarPagingPayload.Contains("...Array.from(row.querySelectorAll('svg')).filter(isSpinnerGraphic)")) 'Synthetic spinner cleanup should recognize native spinner graphics even when React changes their animation classes.'
Assert-True ($sidebarPagingPayload.Contains("value.startsWith('M18 12C18 8.68629')")) 'Synthetic spinner cleanup should identify the native faded spinner ring by its stable SVG path.'
Assert-True ($sidebarPagingPayload.Contains('directChild.parentElement === button')) 'Synthetic spinner cleanup should remove the complete native status rail from the cloned row.'
Assert-True ($sidebarPagingPayload.Contains('const ownedSpinners = Array.from(row.querySelectorAll')) 'Synthetic working rows should enumerate Plus-owned spinners before syncing.'
Assert-True ($sidebarPagingPayload.Contains('for (const duplicate of ownedSpinners) duplicate.remove();')) 'Synthetic working rows should retain at most one Plus-owned spinner after cross-window reconciliation.'
Assert-True ($sidebarPagingPayload.Contains('window.setInterval(schedule, SIDEBAR_POLL_INTERVAL_MS)')) 'Synthetic Threads should retain a low-frequency fallback poll while source lists are collapsed.'
Assert-True ($sidebarPagingPayload.Contains('getSyntheticThreadButton')) 'Synthetic Threads should anchor the spinner to the inner thread row.'
Assert-True ($sidebarPagingPayload.Contains('syncThreadSpinner')) 'Synthetic Threads should synchronize native and synthetic working-row spinners.'
Assert-True ($sidebarPagingPayload.Contains('threadRuntimeStatus')) 'Synthetic Threads should read live runtime status when a project source row is collapsed.'
Assert-True ($sidebarPagingPayload.Contains("status?.type === 'loading' || status?.type === 'active'")) 'Synthetic Threads should treat Codex active runtime state as working when a project source row is collapsed.'
Assert-True ($sidebarPagingPayload.Contains('hasUnreadTurn')) 'Synthetic Threads should read live unread state when a project source row is collapsed.'
Assert-True ($sidebarPagingPayload.Contains('recentConversations')) 'Synthetic Threads should collect unread state from Codex''s nested conversation manager.'
Assert-True ($sidebarPagingPayload.Contains('conversations instanceof Map')) 'Synthetic Threads should collect live conversations from Codex''s conversation map.'
Assert-True (-not ($sidebarPagingPayload.Contains('nativeThreadUnreadIndicatorCache'))) 'Synthetic Threads should not copy native unread indicator markup into Recents.'
Assert-True ($sidebarPagingPayload.Contains('nativeThreadUnreadStateCache')) 'Synthetic Threads should retain native unread state across collapsed project rows.'
Assert-True ($sidebarPagingPayload.Contains("statusThreadId === threadId")) 'Native unread state should only come from the React status owner for the same thread.'
Assert-True ($sidebarPagingPayload.Contains('Do not copy the native status slot')) 'Synthetic Threads should render only the synthetic unread dot.'
Assert-True ($sidebarPagingPayload.Contains("candidate.closest('[data-app-action-sidebar-thread-row]') || candidate")) 'Nested project threads should preserve their own native row instead of collapsing to the project list item.'
Assert-True ($sidebarPagingPayload.Contains('unreadStatePriority')) 'Synthetic unread state should retain the source priority used to resolve duplicate thread records.'
Assert-True ($sidebarPagingPayload.Contains('currentUnreadPriority')) 'Synthetic unread state should compare collection-backed and manager-backed duplicate records.'
Assert-True ($sidebarPagingPayload.Contains('collection-backed')) 'Synthetic unread state should prefer current thread collections over stale manager records.'
Assert-True ($sidebarPagingPayload.Contains('stale hasUnreadTurn=true')) 'Synthetic unread state should identify stale manager unread flags.'
Assert-True ($sidebarPagingPayload.Contains('subscribeToLiveThreadBindings')) 'Synthetic unread state should subscribe to Codex live thread binding changes.'
Assert-True ($sidebarPagingPayload.Contains('store.sub')) 'Synthetic unread state should use Codex store subscriptions for cross-view updates.'
Assert-True ($sidebarPagingPayload.Contains('requestSidebarRefresh = schedule')) 'Codex live thread changes should schedule a synthetic sidebar refresh.'
Assert-True ($sidebarPagingPayload.Contains('var(--vscode-textLink-foreground, #3794ff)')) 'Synthetic unread indicators should use Codex''s blue unread color with a visible fallback.'
Assert-True ($sidebarPagingPayload.Contains('absolute right-0 top-0')) 'Synthetic unread indicators should use the native right-side status slot.'
Assert-True ($sidebarPagingPayload.Contains("indicator.style.right = '12px'")) 'Synthetic unread and working indicators should align with native Pinned status slots.'
Assert-True ($sidebarPagingPayload.Contains('keepSyntheticUnreadIndicatorVisible')) 'Synthetic unread indicators should remain visible while hovering a thread.'
Assert-True ($sidebarPagingPayload.Contains('nativeThreadWorkingCache')) 'Synthetic Threads should retain native working state across collapsed project rows.'
Assert-True ($sidebarPagingPayload.Contains('getNativeThreadTitleMap')) 'Synthetic Threads should prefer titles from the live native sidebar rows.'
Assert-True ($sidebarPagingPayload.Contains('nativeThreadTitleCache')) 'Synthetic Threads should retain verified native titles across project-list remounts.'
Assert-True ($sidebarPagingPayload.Contains('getProjectGroupForThreadKey')) 'Synthetic Threads should preserve project origin from live project groups.'
Assert-True ($sidebarPagingPayload.Contains('removeSyntheticThreadActions')) 'Synthetic Threads should omit native pin and archive hover actions.'
Assert-True ($sidebarPagingPayload.Contains('group-hover:min-w-12')) 'Synthetic Threads should remove the native hover action layout that shifts timestamps.'
Assert-True (-not $sidebarPagingPayload.Contains('projectThreadVisibilityObserver')) 'Project-thread hiding should not install a second synchronous subtree observer.'
Assert-True ($sidebarPagingPayload.Contains("replace(/^(?:local|remote):/, '')")) 'Synthetic Threads should match state database thread ids with native host-prefixed sidebar ids.'
Assert-True (-not ($sidebarPagingPayload.Contains('sourceRow.hidden || sourceRow.getClientRects().length === 0'))) 'Synthetic Threads should click source rows even when their native row is hidden or has no layout rect.'
Assert-True ($sidebarPagingPayload.Contains('data-codex-plus-sidebar-action')) 'Synthetic Threads should expose a dedicated collapse action for the header toggle.'
Assert-True ($sidebarPagingPayload.Contains("title?.closest('[data-app-action-sidebar-section]')")) 'Synthetic Recents should be inserted outside the native Projects section so the toggles remain independent.'
Assert-True ($sidebarPagingPayload.Contains('already-rendered Recents section independent during that gap')) 'Synthetic Recents should survive a transient Projects-heading unmount.'
Assert-True ($sidebarPagingPayload.Contains('Do not erase known Recents rows')) 'Synthetic Recents should survive a temporary empty live catalog while projects are collapsed or threads are running.'
Assert-True ($sidebarPagingPayload.Contains('group/section-toggle')) 'Synthetic Threads should reuse the project-style section toggle button.'
Assert-True ($sidebarPagingPayload.Contains('aria-expanded')) 'Synthetic Threads toggle should publish its open/closed state.'
Assert-True (-not ($sidebarPagingPayload.Contains('data-codex-plus-thread-timestamp-suffix'))) 'Sidebar paging should keep modified times inline instead of a separate suffix span.'

$payloadBundle = Get-CodexPlusPayloadBundle
Assert-True (-not ($payloadBundle.Contains('__CODEX_PLUS_WINDOW_TITLE'))) 'Injected payload bundle should not rewrite the webview title for taskbar labeling.'
Assert-True ($payloadBundle.Contains('__CODEX_RTL_SHARED_HELPERS')) 'Injected payload bundle should include the shared bidi helper payload.'
Assert-True (-not ($payloadBundle.Contains('__CODEX_PLUS_VAZIR_FONT__'))) 'Injected payload bundle should not contain the removed Vazirmatn placeholder.'
Assert-True (-not ($payloadBundle.Contains('data:font/woff2;base64,'))) 'Injected payload bundle should not embed a configurable font.'
Assert-True ($payloadBundle.Contains('data-codex-plus-new-chat-button')) 'Injected payload bundle should include the dedicated composer new-chat payload.'
Assert-True ($payloadBundle.Contains('__CODEX_PLUS_SPLIT_MODEL_EFFORT_SELECTOR')) 'Injected payload bundle should include the split model and effort selectors.'
Assert-True ($payloadBundle.Contains('__CODEX_PLUS_PROJECT_SELECTOR_GUARD')) 'Injected payload bundle should include the project selector guard.'
$openElsewherePayload = Get-CodexOpenElsewhereHiderPayload
Assert-True ($payloadBundle.Contains('restoreNativeOpenElsewhereState')) 'Injected payload bundle should restore the native open-in-another-app notice.'
Assert-True (-not ($openElsewherePayload.Contains('display: none !important'))) 'Open-in-another-app handling should not hide the native composer lock notice.'
Assert-True (-not ($openElsewherePayload.Contains("setAttribute(FORCED_COMPOSER_MARKER, 'true')"))) 'Open-in-another-app handling should not force a composer visible when the native app has not mounted one.'
Assert-True ($openElsewherePayload.Contains('showOriginalThreadComposer')) 'Writer conflicts should mount the original thread composer through the native React tree.'
Assert-True ($openElsewherePayload.Contains("runtime?.hostId !== 'local'")) 'Writer override should remain scoped to local threads.'
Assert-True ($openElsewherePayload.Contains('state.providerBlock || state.hasReadOnlyAccess || runtime.isReadOnlySubagentRoute')) 'Writer override should preserve independent composer restrictions.'
Assert-True ($payloadBundle.Contains('__CODEX_PLUS_PAYLOAD_VERSION')) 'Injected payload bundle should expose a lightweight payload version for diagnostics.'
$newChatPayload = Get-CodexNewChatButtonPayload
Assert-True ($newChatPayload.Contains('data-codex-plus-new-chat-button')) 'Composer footer should expose a dedicated new-chat action.'
Assert-True ($newChatPayload.Contains('data-codex-plus-commit-push-button')) 'Composer utility row should expose a dedicated commit-or-push action.'
Assert-True ($newChatPayload.Contains("const COMMIT_PUSH_LABEL = 'Commit or push'")) 'Commit-or-push action should use the native panel label.'
Assert-True ($newChatPayload.Contains('findVisibleCommitPushButton')) 'Commit-or-push action should proxy the visible native summary-panel button.'
Assert-True ($newChatPayload.Contains('triggerCommitOrPush')) 'Commit-or-push action should open the panel and invoke the native action.'
Assert-True ($newChatPayload.Contains('installCommitPushButton')) 'Commit-or-push action should be installed in the composer utility row.'
Assert-True ($newChatPayload.Contains('wirePersistentCommitPushButton')) 'Persistent composer rows should keep the commit-or-push action active.'
Assert-True ($newChatPayload.Contains('normalizeText(currentProjectName())')) 'Commit-or-push action should remain scoped to project composers.'
Assert-True ($newChatPayload.Contains("button.style.marginInlineStart = 'auto'")) 'Commit-or-push action should align itself to the right edge of the composer utility row.'
Assert-True ($newChatPayload.Contains('isCommitPushButtonAvailable')) 'Commit-or-push action should read the native disabled state before allowing activation.'
Assert-True ($newChatPayload.Contains('button.disabled = disabled')) 'Composer commit-or-push action should mirror the native disabled state.'
Assert-True ($newChatPayload.Contains("attributeFilter: ['disabled', 'aria-disabled', 'class']")) 'Commit-or-push availability should react to native state mutations.'
Assert-True ($newChatPayload.Contains('observeNativeCommitPushButton')) 'Commit-or-push availability should observe the native action instead of polling it.'
Assert-True ($newChatPayload.Contains('syncCommitPushAvailability')) 'Commit-or-push availability should synchronize composer copies after native mutations.'
Assert-True ($newChatPayload.Contains('div.col-start-1.row-start-2')) 'New chat button should still locate the composer access cell to hide the native control.'
Assert-True ($newChatPayload.Contains('findComposerAccessRow')) 'New chat button should locate the composer access row before hiding the native control.'
Assert-True ($newChatPayload.Contains('findComposerUtilityBarRow')) 'Composer new-chat button should locate the utility row before inserting the action.'
Assert-True ($newChatPayload.Contains('findComposerUtilityBarAnchor')) 'Composer new-chat button should identify the main chip anchor before placement.'
Assert-True ($newChatPayload.Contains("normalizeText(candidate.textContent) === 'main'")) 'Composer new-chat button should anchor itself after the main branch chip.'
Assert-True ($newChatPayload.Contains('hideNativeComposerNewChatButton')) 'Composer access row should hide the native + new-chat control when present.'
Assert-True ($newChatPayload.Contains('nativeButton.hidden = true')) 'Native + new-chat control should be hidden once the icon button is installed.'
Assert-True ($newChatPayload.Contains('createNewChatIcon')) 'Composer new-chat button should reuse the native icon styling.'
Assert-True ($newChatPayload.Contains("icon.setAttribute('width', '16')")) 'Composer new-chat icon should normalize the cloned SVG width.'
Assert-True ($newChatPayload.Contains("icon.setAttribute('height', '16')")) 'Composer new-chat icon should normalize the cloned SVG height.'
Assert-True ($newChatPayload.Contains("icon.style.setProperty('width', '16px', 'important')")) 'Composer new-chat icon should keep its compact width despite native size classes.'
Assert-True ($newChatPayload.Contains("icon.style.setProperty('height', '16px', 'important')")) 'Composer new-chat icon should keep its compact height despite native size classes.'
Assert-True ($newChatPayload.Contains("icon.style.setProperty('position', 'static', 'important')")) 'Composer new-chat icon should participate in the utility-row flex layout.'
Assert-True ($newChatPayload.Contains("icon.classList.remove('absolute', 'inset-0', 'size-full')")) 'Composer new-chat icon should remove sidebar-only absolute positioning classes.'
Assert-True ($newChatPayload.Contains("button.setAttribute('dir', 'ltr')")) 'Composer new-chat button should keep the English icon-label order in RTL layouts.'
Assert-True ($newChatPayload.Contains("button.style.direction = 'ltr'")) 'Composer new-chat button should render icon before label in RTL layouts.'
Assert-True ($newChatPayload.Contains('button.appendChild(icon)')) 'Composer new-chat button should render the icon before the label.'
Assert-True ($newChatPayload.Contains("button.title = 'Start a new chat'")) 'Composer new-chat button should present a descriptive tooltip.'
Assert-True ($newChatPayload.Contains("label.textContent = 'New chat'")) 'Composer new-chat button should render the visible label.'
Assert-True ($newChatPayload.Contains('text-token-text-primary')) 'Composer new-chat button should appear as an enabled, colored action.'
Assert-True ($newChatPayload.Contains('placeNewChatButton')) 'Composer new-chat button should centralize placement after the main chip.'
Assert-True ($newChatPayload.Contains('row.insertBefore(button, anchor.nextSibling)')) 'Composer new-chat button should be inserted after the main branch chip.'
Assert-True ($newChatPayload.Contains('triggerNewChat')) 'Composer new-chat button should proxy the native sidebar new-chat action.'
Assert-True ($newChatPayload.Contains('captureCurrentChatContext')) 'Composer new-chat button should snapshot the current project and selector state before opening a blank chat.'
Assert-True ($newChatPayload.Contains('currentComposerProjectName()')) 'New-chat context should capture the project from the live composer instead of a stale sidebar row.'
Assert-True ($newChatPayload.Contains('restorePendingNewChatContext')) 'Composer new-chat button should replay the saved chat context after the native new chat opens.'
Assert-True ($newChatPayload.Contains('// A native new-chat navigation can mount the chooser options in a')) 'Composer new-chat restoration should retry after late chooser mutations.'
Assert-True ($newChatPayload.Contains('data-codex-plus-persistent-composer-utility-bar')) 'Composer context row should expose a dedicated marker after the native row is removed.'
Assert-True ($newChatPayload.Contains('const fallbackBar = createFallbackUtilityBar()')) 'Composer context should build a fresh utility row from live state when the native row is gone.'
Assert-True (-not $newChatPayload.Contains('UTILITY_BAR_STORAGE_KEY')) 'Composer utility rows should not use session storage snapshots.'
Assert-True ($newChatPayload.Contains('data-codex-plus-task-utility-bar')) 'Task composer rows should expose a dedicated compact layout marker.'
Assert-True ($newChatPayload.Contains('data-codex-plus-task-utility-hidden')) 'Task composer rows should mark controls hidden only by the task layout.'
Assert-True ($newChatPayload.Contains('function isTaskUtilityContext')) 'Task composer rows should detect projectless threads from the Tasks list.'
Assert-True ($newChatPayload.Contains('function applyTaskUtilityBarMode')) 'Task composer rows should centralize the compact layout behavior.'
Assert-True ($newChatPayload.Contains('row.insertBefore(newChatChild, projectChild.nextSibling)')) 'Task composer rows should place New chat immediately after Task.'
Assert-True (-not $newChatPayload.Contains('createPersistentUtilityBarSnapshot')) 'Composer context should not serialize native utility rows.'
Assert-True ($newChatPayload.Contains('stylePersistentUtilityBar')) 'Persistent composer rows should normalize their detached surface styling.'
Assert-True ($newChatPayload.Contains('function styleComposerUtilityBarSurface')) 'Native and persistent composer rows should share one utility-bar surface style contract.'
Assert-True ($newChatPayload.Contains('function styleComposerUtilityBarRow')) 'Native and persistent composer rows should share the in-chat row geometry.'
Assert-True ($newChatPayload.Contains('IMAGE_PREVIEW_STYLE_ID')) 'Composer image previews should have a dedicated style marker.'
Assert-True ($newChatPayload.Contains('[data-codex-composer-root] img { background-color: #fff !important; }')) 'Composer image previews should use a white background.'
Assert-True ($newChatPayload.Contains('[data-codex-composer-root] :has(> img)')) 'The image preview tile wrapper should use the same white background.'
Assert-True ($newChatPayload.Contains("surface.style.backgroundImage = 'none'")) 'Composer utility bars should not inherit a stale theme background image.'
Assert-True ($newChatPayload.Contains("surface.style.boxSizing = 'border-box'")) 'Composer utility bars should keep their shared surface geometry stable.'
Assert-True ($newChatPayload.Contains("row.style.padding = '8px 16px'")) 'Blank-chat utility rows should use the same padding as persistent in-chat rows.'
Assert-True ($newChatPayload.Contains("row.style.gap = '4px'")) 'Blank-chat utility rows should use the same control gap as persistent in-chat rows.'
Assert-True ($newChatPayload.Contains("row.style.borderBottom = '0px'")) 'Blank-chat utility rows should join the composer body without a divider.'
Assert-True ($newChatPayload.Contains("const PERSISTENT_UTILITY_BAR_BACKGROUND = '#f1f1f1'")) 'Composer utility rows should use the stronger Antigravity-style light gray surface.'
Assert-True ($newChatPayload.Contains('function styleNativeUtilityBar')) 'Native composer utility rows should receive the same surface styling as persistent rows.'
Assert-True ($newChatPayload.Contains("surface.style.background = PERSISTENT_UTILITY_BAR_BACKGROUND")) 'Native composer utility rows should keep a visible light gray background.'
Assert-True ($newChatPayload.Contains('const row = findComposerUtilityBarRow(root)')) 'Native composer styling should target the visible utility row as well as its rail.'
Assert-True ($newChatPayload.Contains("homeUtilityBar.style.setProperty('padding', '0px', 'important')")) 'Blank-chat utility wrapper should not inset the native row away from the composer frame.'
Assert-True ($newChatPayload.Contains('rail.closest(''[class*="_ComposerHomeUtilityBar_"]'')')) 'Blank-chat utility styling should target the stable home utility wrapper after renderer reparenting.'
Assert-True ($newChatPayload.Contains("rail.style.margin = '0px'")) 'Blank-chat utility rail should share the composer frame width without overlapping the body.'
Assert-True ($newChatPayload.Contains('data-composer-rail-placement="above"')) 'Above-composer rails should retain their native placement marker.'
Assert-True ($newChatPayload.Contains('const isUtilityRail = Boolean(rail.querySelector(UTILITY_BAR_SCROLL_SELECTOR))')) 'Native composer styling should identify the visible utility rail by its scroll area.'
Assert-True ($newChatPayload.Contains('const isGoalRail = rail.getAttribute(''data-composer-rail-placement'') === ''above'' && !isUtilityRail')) 'Only a non-utility above-composer rail should be treated as a goal rail.'
Assert-True ($newChatPayload.Contains("rail.style.setProperty('border', '0px', 'important')")) 'Goal rails should not draw a border around the goal line.'
Assert-True ($newChatPayload.Contains("rail.style.removeProperty('height')")) 'Goal rails should not inherit the compact utility-bar height.'
Assert-True ($newChatPayload.Contains("rail.style.removeProperty('min-height')")) 'Goal rails should be allowed to grow to the full queued-message list height.'
Assert-True ($newChatPayload.Contains('data-composer-rail-placement="above"]:not(:has')) 'Goal-rail CSS should be scoped separately from the utility rail.'
Assert-True ($newChatPayload.Contains('data-composer-rail-placement="above"]:not(:has('' + UTILITY_BAR_SCROLL_SELECTOR + '')) { visibility: visible !important;')) 'Queued follow-up messages should remain visible before the utility rail finishes bootstrapping.'
Assert-True (-not $newChatPayload.Contains('data-composer-rail-placement="above"]:not(:has('' + UTILITY_BAR_SCROLL_SELECTOR + '')) { visibility: hidden !important;')) 'Bootstrap styling must not hide queued follow-up messages.'
Assert-True ($newChatPayload.Contains('padding-bottom: 0 !important; pointer-events: auto !important; z-index: 1 !important;')) 'Queued follow-up rails should attach directly to the composer and remain above non-interactive footer layers.'
Assert-True ($newChatPayload.Contains("rail.style.setProperty('padding-bottom', '0px', 'important')")) 'Queued follow-up rails should remove the native detached bottom padding inline.'
Assert-True ($newChatPayload.Contains("button.style.setProperty('pointer-events', 'auto', 'important')")) 'Queued follow-up actions such as Steer should keep an explicit interactive hit target.'
Assert-True ($newChatPayload.Contains('[data-composer-rail-item] { border: 0 !important; background: transparent !important; border-radius: 0 !important; }')) 'Queued-message items should use the flat composer surface without a second card outline.'
Assert-True ($newChatPayload.Contains("item.style.setProperty('border', '0px', 'important')")) 'Queued-message items should remove every visible border inline as well as through CSS.'
Assert-True ($newChatPayload.Contains("item.style.setProperty('box-shadow', 'none', 'important')")) 'Queued-message items should not replace the removed border with a shadow outline.'
Assert-True ($newChatPayload.Contains(')) * { border-color: transparent !important; }')) 'Queued-message descendants should not reintroduce native border colors through their border classes.'
Assert-True ($newChatPayload.Contains('data-above-composer-portal]:has([data-composer-rail][data-composer-rail-placement="above"])')) 'The above-composer portal should not draw a second queue outline.'
Assert-True ($newChatPayload.Contains('[data-codex-composer-root] [data-above-composer-portal]')) 'Queue outline removal should not depend on a transient utility-bar scope marker.'
Assert-True ($newChatPayload.Contains('data-composer-rail-placement="above"]:not(:has') -and $newChatPayload.Contains('::after { content: none !important; display: none !important; border: 0 !important; }')) 'Goal rails should suppress the native pseudo-element that paints the queue outline.'
Assert-True ($newChatPayload.Contains("goalPortal.style.setProperty('border', '0px', 'important')")) 'Goal portal wrappers should remove their native border inline.'
Assert-True ($newChatPayload.Contains('[data-composer-rail]:has('' + UTILITY_BAR_SCROLL_SELECTOR + '') [class*="_content_"]')) 'Utility content sizing should not constrain the queued-message rail.'
Assert-True ($newChatPayload.Contains("rail.style.border = '1px solid rgba(0, 0, 0, 0.12)'")) 'Non-goal utility rails should retain the continuous outer frame.'
Assert-True ($newChatPayload.Contains("rail.style.borderBottom = '0px'")) 'Non-goal utility rails should join the composer body without a lower divider.'
Assert-True ($newChatPayload.Contains("const NATIVE_UTILITY_BAR_HEIGHT = '47.4px'")) 'Blank-chat utility rail should use the compact in-chat header height.'
Assert-True ($newChatPayload.Contains("rail.style.setProperty('height', NATIVE_UTILITY_BAR_HEIGHT, 'important')")) 'Blank-chat utility rail height should remain stable after renderer layout passes.'
Assert-True ($newChatPayload.Contains("rail.style.transition = 'none'")) 'Blank-chat utility rail should not animate into position during renderer layout passes.'
Assert-True ($newChatPayload.Contains('transition: none !important')) 'Blank-chat utility geometry should disable native layout transitions on replaced nodes.'
Assert-True ($newChatPayload.Contains('installNativeUtilityBarBootstrapStyle')) 'Blank-chat utility styling should install a prepaint bootstrap guard.'
Assert-True ($newChatPayload.Contains('visibility: hidden !important')) 'Blank-chat utility rail should stay hidden until its final geometry is applied.'
Assert-True ($newChatPayload.Contains('NATIVE_UTILITY_BAR_BOOTSTRAP_READY_ATTR')) 'Blank-chat utility bootstrap should reveal the rail only after styling is complete.'
Assert-True ($newChatPayload.Contains("scrollArea.style.margin = '0px'")) 'Blank-chat utility scroll area should not reintroduce an inline inset.'
Assert-True ($newChatPayload.Contains('function ensureNativeUtilityBarStyle')) 'Blank-chat utility geometry should survive native row replacement.'
Assert-True ($newChatPayload.Contains('NATIVE_UTILITY_BAR_SCOPE_ATTR')) 'Blank-chat utility CSS should be scoped to the active composer.'
Assert-True ($newChatPayload.Contains('function findHomeComposerDock')) 'Home composers should have a dedicated bottom dock instead of scrolling with the page.'
Assert-True ($newChatPayload.Contains('function ensureHomeComposerDock')) 'Home composer positioning should be reapplied after native remounts.'
Assert-True ($newChatPayload.Contains('data-composer-placement') -and $newChatPayload.Contains("position: 'absolute'")) 'The home composer dock should be fixed to the home pane bottom.'
Assert-True ($newChatPayload.Contains('// The native utility row can mount a moment after the composer root')) 'Blank-chat utility geometry should be reapplied after the late-mounted row is found.'
Assert-True ($newChatPayload.Contains('function styleFlatComposerSurface')) 'Composer surface styling should be owned by a dedicated helper.'
Assert-True ($newChatPayload.Contains('const surface = findComposerContentHost(root)')) 'Composer framing should target the composer surface rather than above-composer portals.'
Assert-True ($newChatPayload.Contains("surface.style.border = '1px solid rgba(0, 0, 0, 0.12)'")) 'Composer surface should retain a visible outer frame.'
Assert-True ($newChatPayload.Contains("surface.style.borderTop = '0px'")) 'Composer body should not draw a second horizontal divider under the utility rail.'
Assert-True ($newChatPayload.Contains("root.style.transition = 'none'")) 'Composer root should not animate when its utility rail is mounted.'
Assert-True ($newChatPayload.Contains("surface.style.borderRadius = containsUtilityHeader ? '32px 32px 0px 0px' : '0px'")) 'Only a host containing the utility header should round its top corners; the body below a sibling rail must have continuous square side borders.'
Assert-True ($newChatPayload.Contains("layoutRoot.style.borderRadius = '0px'")) 'Composer layout root should have square corners.'
Assert-True ($newChatPayload.Contains("layoutRoot.style.border = '0px'")) 'Composer layout root should not draw a border between the utility row and composer.'
Assert-True ($newChatPayload.Contains("layoutBody.style.borderRadius = '0px'")) 'Composer surface should have square corners.'
Assert-True ($newChatPayload.Contains("layoutBody.style.boxShadow = 'none'")) 'Composer surface should not draw a border between the utility row and composer.'
Assert-True ($newChatPayload.Contains("layoutRoot.style.gap = '0px'")) 'Composer utility row and input should touch without a layout gap.'
Assert-True ($newChatPayload.Contains("surface.style.gap = '0px'")) 'Composer content host should not insert an outer gap between the utility row and composer body.'
Assert-True ($newChatPayload.Contains('styleComposerUtilityBarRow(bar)')) 'Persistent composer rows should match the rounded top of the blank-chat composer.'
Assert-True ($newChatPayload.Contains('PERSISTENT_UTILITY_BAR_BACKGROUND')) 'Persistent composer rows should use an explicit solid surface background.'
Assert-True ($newChatPayload.Contains("bar.style.opacity = '1'")) 'Persistent composer rows should remain fully opaque.'
Assert-True ($newChatPayload.Contains('installPersistentComposerUtilityBar')) 'Composer context should install the live-state utility row above existing conversation composers.'
Assert-True ($newChatPayload.Contains('button[title="Switch branch"]')) 'Persistent composer branch should read the live existing-thread branch control.'
Assert-True ($newChatPayload.Contains('data-codex-plus-branch-value')) 'Persistent composer snapshots should mark the exact branch value for live updates.'
Assert-True ($newChatPayload.Contains("'detached worktree'")) 'A managed worktree without a branch should have a descriptive branch label.'
Assert-True ($newChatPayload.IndexOf('const switchBranchButton = threadRoot?.querySelector') -lt $newChatPayload.IndexOf('getThreadBranchById?.(conversationId)')) 'The active composer branch control should take precedence over cached thread metadata.'
Assert-True ($newChatPayload.Contains('isManagedWorktreeThreadById?.(conversationId || activeNativeThreadId)')) 'Detached-worktree labeling should use the active thread rather than a stale project.'
Assert-True ($newChatPayload.Contains('syncPersistentBranchLabels')) 'Persistent composer branch should refresh after existing-thread metadata appears.'
Assert-True ($newChatPayload.Contains('wirePersistentNewChatButton')) 'Composer context persistence should keep the copied new-chat control active.'
Assert-True ($newChatPayload.Contains("button.style.pointerEvents = 'auto'")) 'Copied new-chat control should remain clickable in the informational row.'
Assert-True ($newChatPayload.Contains('button.removeAttribute(''tabindex'')')) 'Copied new-chat control should stay keyboard-activatable in the informational row.'
Assert-True ($newChatPayload.Contains("candidate.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']'")) 'Installed buttons should ignore the informational copy when detecting live controls.'
Assert-True ($newChatPayload.Contains('findVisibleButtonByLabel')) 'Composer new-chat button should locate the visible panel toggles before restoring them.'
Assert-True ($newChatPayload.Contains('isToggleOpen')) 'Composer new-chat button should read open/closed toggle state before restoring panels.'
Assert-True ($newChatPayload.Contains('findBrowserWebview')) 'Composer new-chat button should locate the live browser webview before capturing its URL.'
Assert-True ($newChatPayload.Contains('isBrowserWebviewOpen')) 'Composer new-chat button should detect when the browser webview is actually open.'
Assert-True ($newChatPayload.Contains('findBrowserUrlInput')) 'Composer new-chat button should capture the browser URL input when the browser panel is open.'
Assert-True ($newChatPayload.Contains('pressBrowserAddressEnter')) 'Composer new-chat button should submit the browser address bar when it needs to reopen the webview.'
Assert-True ($newChatPayload.Contains('findBrowserTabButton')) 'Composer new-chat button should find the browser tab before reactivating it.'
Assert-True ($newChatPayload.Contains('readBrowserUrl')) 'Composer new-chat button should normalize the live browser URL before restoring it.'
Assert-True ($newChatPayload.Contains('Browser options')) 'Composer new-chat button should recognize the browser panel controls in the side panel.'
Assert-True ($newChatPayload.Contains('sidePanelOpen')) 'Composer new-chat button should persist the side panel open state with the pending context.'
Assert-True ($newChatPayload.Contains('browserPanelOpen')) 'Composer new-chat button should persist the browser panel open state with the pending context.'
Assert-True ($newChatPayload.Contains('browserSrc')) 'Composer new-chat button should persist the browser webview src for the next chat.'
Assert-True ($newChatPayload.Contains('sidePanelToggleAttemptedAt')) 'Composer new-chat button should avoid repeatedly toggling the side panel while it settles.'
Assert-True ($newChatPayload.Contains('browserPanelToggleAttemptedAt')) 'Composer new-chat button should avoid repeatedly toggling the browser panel while it settles.'
Assert-True ($newChatPayload.Contains('browserSrcAttemptedAt')) 'Composer new-chat button should avoid repeatedly resetting the browser src while it settles.'
Assert-True ($newChatPayload.Contains('restoreSidePanelState')) 'Composer new-chat button should replay the side panel after the new chat opens.'
Assert-True ($newChatPayload.Contains('restoreBrowserPanelState')) 'Composer new-chat button should replay the browser panel after the new chat opens.'
Assert-True ($newChatPayload.Contains('isPendingNewChatContextSatisfied')) 'Composer new-chat button should wait for panel and browser restoration before clearing context.'
Assert-True ($newChatPayload.Contains('currentProjectName')) 'Composer new-chat button should read the current project from the live composer surface.'
Assert-True ($newChatPayload.Contains('activeSyntheticThread')) 'Composer project detection should inspect the active synthetic thread before cached selection state.'
Assert-True ($newChatPayload.Contains('function isBlankComposer()')) 'Composer project detection should distinguish a blank/new chat from an existing thread.'
Assert-True ($newChatPayload.Contains('if (isBlankComposer()) return;')) 'Blank/new chats should not reselect the active sidebar thread project.'
Assert-True ($newChatPayload.Contains("if (!button.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']')) continue;")) 'Persistent project label syncing should not mutate the live React-owned project button.'
Assert-True ($newChatPayload.Contains('// The live composer is authoritative after the user chooses a project.')) 'Composer project detection should prefer the live project selection over stale sidebar context.'
Assert-True ($newChatPayload.Contains('setTimeout(() => selectComposerProject(projectName), 120)')) 'Existing project threads should actively restore the composer project selection.'
Assert-True ($newChatPayload.Contains('findCurrentProjectButton() || findProjectChooserButton()')) 'Existing threads should open the Choose project control when no selected-project button exists.'
Assert-True ($newChatPayload.Contains('projectSelectionInFlight')) 'Project restoration should prevent duplicate chooser attempts while the option is loading.'
Assert-True ($newChatPayload.Contains('chooseProjectOption.expiresAt')) 'Project restoration should poll for a delayed option instead of clicking the chooser repeatedly.'
Assert-True ($newChatPayload.Contains('cancelPendingProjectRestoreForUser')) 'Manual project selection should cancel the pending new-chat project restore.'
Assert-True ($newChatPayload.Contains('handleUserProjectSelectionIntent')) 'New-chat project restoration should observe user project-control gestures.'
Assert-True ($newChatPayload.Contains('event?.isTrusted === false')) 'Programmatic project restoration events should not cancel the saved project context.'
Assert-True ($newChatPayload.Contains("['pointerdown', 'click', 'keydown']")) 'Project switching should cancel restoration before pointer and keyboard activation.'
Assert-True ($newChatPayload.Contains("pending.projectName = ''")) 'Manual project switching should clear only the pending project target.'
Assert-True ($newChatPayload.Contains('// A blank composer is the source of truth for the new chat.')) 'Blank new chats should not fall through to stale sidebar project context during restoration.'
Assert-True ($newChatPayload.Contains('when the live composer has not mounted a selected project yet.')) 'Project restoration should treat every blank composer without a selected project as unassigned, even while the chooser is mounting.'
Assert-True ($newChatPayload.Contains('function currentComposerProjectName()')) 'New-chat restoration should read completion from the live composer project control.'
Assert-True ($newChatPayload.Contains('Only the live composer selection can prove')) 'New-chat restoration should not treat a stale sidebar project as proof that restoration completed.'
Assert-True ($newChatPayload.Contains('Restore the project last')) 'New-chat restoration should apply the project after model and effort remounts.'
Assert-True ($newChatPayload.Contains('let restoring = false')) 'New-chat restoration should complete all pending context repairs before deciding whether to stop.'
Assert-True ($newChatPayload.Contains('PROJECT_CONFIRMATION_STABLE_MS')) 'New-chat restoration should keep retry context alive while the composer finishes remounting.'
Assert-True ($newChatPayload.Contains('pending.projectMatchedAt')) 'New-chat restoration should require the project selection to remain stable before clearing pending context.'
Assert-True ($newChatPayload.Contains('activateProjectOption')) 'Project restoration should dispatch a bubbling native option event after repeated portal remounts.'
Assert-True ($newChatPayload.Contains('bubbles: true')) 'Project option activation should bubble through the native React command menu.'
Assert-True ($newChatPayload.Contains('Start new chat in ')) 'New chat should prefer the project-scoped native action when a project is selected.'
Assert-True ($newChatPayload.Contains('project-scoped new-chat')) 'New chat should avoid creating a projectless Task before restoring the selected project.'
Assert-True ($newChatPayload.Contains('button[aria-label="Choose project"]')) 'Persistent composer project labels should include the blank chooser state.'
Assert-True ($newChatPayload.Contains("!button.closest('[' + PERSISTENT_UTILITY_BAR_ATTR + ']')")) 'Project selection should not click the persistent informational utility-bar copy.'
Assert-True ($newChatPayload.Contains("getComputedStyle(button).pointerEvents !== 'none'")) 'Project selection should ignore non-interactive copied chooser buttons.'
Assert-True ($newChatPayload.Contains('readProjectButtonName')) 'Composer new-chat button should normalize project button labels before restoring them.'
Assert-True ($newChatPayload.Contains('findProjectChooserButton')) 'Composer new-chat button should find the blank-chat project chooser before restoring a project.'
Assert-True ($newChatPayload.Contains('getProjectOption')) 'Composer new-chat button should select the matching project from the chooser menu.'
Assert-True ($newChatPayload.Contains('item.textContent || item.innerText')) 'Silent project restoration should match hidden options through stable text content.'
Assert-True ($newChatPayload.Contains('SILENT_PROJECT_RESTORE_ATTR')) 'Composer project restoration should expose a scoped silent-selection marker.'
Assert-True ($newChatPayload.Contains('SILENT_PROJECT_RESTORE_STYLE_ID')) 'Composer project restoration should install a dedicated silent-selection style.'
Assert-True ($newChatPayload.Contains('setSilentProjectRestore(true)')) 'Composer project restoration should hide the chooser while mounting its options.'
Assert-True ($newChatPayload.Contains('visibility: hidden !important')) 'Composer project restoration should keep the chooser invisible during automatic selection.'
Assert-True ($newChatPayload.Contains('pointer-events: none !important')) 'Composer project restoration should keep the hidden chooser out of pointer interaction.'
Assert-True ($newChatPayload.Contains('The renderer only exposes the project selection callback')) 'Composer project restoration should document why the hidden chooser mount is required.'
Assert-True ($newChatPayload.Contains('button[aria-label="Choose project"]')) 'Composer new-chat button should target the blank-chat project chooser.'
Assert-True ($newChatPayload.Contains('data-composer-navigation-target="workspace-project"')) 'Composer new-chat button should use the composer project navigation target when restoring a project.'
Assert-True ($newChatPayload.Contains('role="option"')) 'Composer new-chat button should search project menu options by their rendered labels.'
Assert-True ($newChatPayload.Contains('window.__CODEX_PLUS_NEW_CHAT_BUTTON_PENDING_CONTEXT')) 'Composer new-chat button should persist the pending restore context on the window.'
Assert-True ($newChatPayload.Contains('PENDING_CONTEXT_STORAGE_KEY')) 'Composer new-chat context should survive navigation through session storage.'
Assert-True ($newChatPayload.Contains('sessionStorage.setItem(PENDING_CONTEXT_STORAGE_KEY')) 'Composer new-chat context should be saved before the native navigation.'
Assert-True ($newChatPayload.Contains('sessionStorage.getItem(PENDING_CONTEXT_STORAGE_KEY)')) 'Composer new-chat context should be restored after navigation.'
Assert-True ($newChatPayload.Contains('modelSelectionAttemptedAt')) 'Composer new-chat button should avoid hammering the model selector while it is re-rendering.'
Assert-True ($newChatPayload.Contains('effortSelectionAttemptedAt')) 'Composer new-chat button should avoid hammering the effort selector while it is re-rendering.'
Assert-True ($newChatPayload.Contains('onSelectModel')) 'Composer new-chat button should restore the original model through the live selector controller.'
Assert-True ($newChatPayload.Contains('onSelectReasoningEffort')) 'Composer new-chat button should restore the original effort through the live selector controller.'
Assert-True ($newChatPayload.Contains('window.setInterval(restorePendingNewChatContext, RESTORE_POLL_INTERVAL_MS)')) 'Composer new-chat button should keep retrying restoration until the new chat settles.'
Assert-True ($newChatPayload.Contains('RESTORE_TIMEOUT_MS')) 'Composer new-chat button should abandon stale restore work after a bounded timeout.'
$newWindowPayload = Get-CodexNewWindowButtonPayload
$activeNewWindowPayload = [regex]::Replace($newWindowPayload, '/\*[\s\S]*?\*/', '')
Assert-True ($newWindowPayload.Contains('data-codex-plus-shared-window-button')) 'New window payload should expose a dedicated shared-window marker.'
Assert-True ($newWindowPayload.Contains('Usage Dashboard disabled')) 'New window payload should document that the dashboard UI is disabled.'
Assert-True (-not ($activeNewWindowPayload.Contains('data-codex-plus-usage-dashboard-button'))) 'New window payload should not expose an active dashboard marker.'
Assert-True (-not ($newWindowPayload.Contains('data-codex-plus-new-chat-button'))) 'New window payload should not own the composer new-chat control.'
Assert-True (-not ($newWindowPayload.Contains('Composer utility bar'))) 'New window payload should stay focused on the window controls.'
Assert-True (-not ($newWindowPayload.Contains('installComposerNewChatButtons'))) 'New window payload should not install composer-specific controls.'
Assert-True (-not ($activeNewWindowPayload.Contains("dashboardButton.textContent = 'Usage Dashboard'"))) 'New window payload should not create the dashboard button.'
Assert-True (-not ($activeNewWindowPayload.Contains("http://127.0.0.1:3000/"))) 'New window payload should not expose the disabled local dashboard URL.'
Assert-True ($newWindowPayload.Contains('records.some(mutationTouchesInstallSurface)')) 'Window controls should ignore mutations outside their header and sidebar surfaces.'
Assert-True ($newWindowPayload.Contains('hasInstalledButtons()')) 'New window payload should recover when its installed flag is stale but the DOM buttons are missing.'
Assert-True ($newWindowPayload.Contains('open-in-new-window')) 'New window payload should use Codex''s supported open-in-new-window message.'
Assert-True ($newWindowPayload.Contains('data-codex-plus-project-window-button')) 'New window payload should add a project-row new-window action.'
Assert-True ($newWindowPayload.Contains('codexPlusProjectId')) 'New window payload should carry the project id.'
Assert-True ($newWindowPayload.Contains('codexPlusProjectName')) 'New window payload should carry the project name.'
Assert-True ($newWindowPayload.Contains('[role="menubar"][aria-label="Application menu"]')) 'Top-menu controls should target the native application menubar.'
Assert-True ($newWindowPayload.Contains("document.querySelector(MENU_GROUP_SELECTOR)")) 'Top-menu controls should work when the menubar is outside the header tint wrapper.'
Assert-True ($newWindowPayload.Contains('Codex validates this native route')) 'New-window requests should use a route accepted by the native validator.'
Assert-True ($newWindowPayload.Contains("replace(/^local:/i, '')")) 'Project new-window requests should remove native local key prefixes before building a route.'
Assert-True ($newWindowPayload.Contains('const validThreadId = /^[0-9a-f]{8}-')) 'Project new-window requests should validate conversation ids before building a route.'
Assert-True ($newWindowPayload.Contains("return validThreadId ? '/local/'")) 'Project new-window requests should use a valid local conversation route or fall back to home.'
Assert-True (-not ($newWindowPayload.Contains('00000000-0000-0000-0000-000000000000'))) 'Project new-window requests should not fabricate a conversation id.'
Assert-True ($newWindowPayload.Contains("const path = context?.id && context?.name ? getProjectStartupPath(context) : '/';")) 'Project new-window payload should use the native bridge home route only when no project context exists.'
Assert-True ($newWindowPayload.Contains('createdAt: Date.now()')) 'Project new-window payload should timestamp the handoff for the newly created page.'
Assert-True ($newWindowPayload.Contains('codexPlusPendingProjectWindows')) 'Project context should be queued through the shared Plus session.'
Assert-True ($newWindowPayload.Contains('try { launchSharedWindow(null); }')) 'Menu new-window action should always open a non-project window.'
Assert-True ($newWindowPayload.Contains('launchSharedWindow(projectContextFromRow(row))')) 'Project-row new-window action should carry the selected project context.'
Assert-True ($newWindowPayload.Contains('__CODEX_PLUS_PROJECT_WINDOW_CLICK_GUARD')) 'Project new-window actions should survive native row rerenders through delegated click handling.'
Assert-True ($newWindowPayload.Contains("setStatus('- Launching '")) 'New-window launch should publish its status to the badge.'
Assert-True (-not ($newWindowPayload.Contains('New Plus'))) 'New window payload should not expose the removed independent Plus button.'
$launchSource = Get-Content -Raw (Join-Path $repoRoot 'src\runtime\launch.ps1')
$managerSource = Get-Content -Raw (Join-Path $repoRoot 'src\runtime\global-manager.ps1')
$managerTokens = $null
$managerParseErrors = $null
$managerAst = [System.Management.Automation.Language.Parser]::ParseInput($managerSource, [ref]$managerTokens, [ref]$managerParseErrors)
$activeDashboardStartCommands = @($managerAst.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Start-ManagerDashboard'
}, $true))
$autoContinuePayload = Get-CodexAutoContinuePayload
Assert-True ($managerSource.Contains('$elapsedBoundary = $windowStart.AddSeconds')) 'Usage title should refresh at the next elapsed-percentage boundary for each rate-limit window.'
Assert-True ($managerSource.Contains('Usage Dashboard disabled')) 'Global manager should document that the dashboard server is disabled.'
Assert-True ($managerParseErrors.Count -eq 0) 'Global manager should remain valid PowerShell after disabling the dashboard server.'
Assert-True ($activeDashboardStartCommands.Count -eq 0) 'Global manager should not contain an active dashboard server start command.'
$dashboardSource = Get-Content -Raw (Join-Path $repoRoot 'src\runtime\dashboard-server.ps1')
Assert-True ($launchSource.Contains('Get-Content -LiteralPath $indexPath -Encoding UTF8')) 'Session display names should be read as UTF-8 so Hebrew names remain intact.'
Assert-True ($launchSource.Contains('function Get-CodexSessionIdFromPath')) 'Session monitoring should distinguish the conversation id from an appended task id in rollout filenames.'
Assert-True ($launchSource.Contains('function Get-CodexSessionDiagnostic')) 'Premature-session alerts should reconstruct diagnostic context from the full JSONL session.'
Assert-True ($launchSource.Contains('function Test-CodexReasoningRecord')) 'Premature-session monitoring should recognize active reasoning records.'
Assert-True ($launchSource.Contains('function Test-CodexGoalContinuationSequence')) 'Premature-session monitoring should recognize goal continuation sequences.'
Assert-True ($launchSource.Contains('$script:CodexPlusPrematureSessionMonitoringEnabled = $false')) 'Session-file premature monitoring should remain disabled while the UI guard is active.'
Assert-True ($launchSource.Contains('if (-not $script:CodexPlusPrematureSessionMonitoringEnabled) { return }')) 'Session-file monitoring should remain available as a guarded future fallback.'
Assert-True ($launchSource.Contains('function Get-CodexPlusSessionRuntimeState')) 'Premature-session monitoring should query the live Codex Plus execution state.'
Assert-True ($launchSource.Contains('__CODEX_PLUS_SESSION_MONITOR_STATE')) 'Runtime session-state probes should use the injected live-state API.'
Assert-True ($launchSource.Contains("app://-/index.html")) 'Runtime session-state probes should target the real Codex page, not an overlay.'
Assert-True ($launchSource.Contains('function Test-CodexAutomaticContinuationError')) 'Session monitoring should identify model-capacity errors for automatic continuation.'
Assert-True ($autoContinuePayload.Contains("manager.sendRequest('thread/resume'")) 'Automatic continuation should resume the existing thread through the active Codex app-server.'
Assert-True ($autoContinuePayload.Contains("manager.sendRequest('turn/start'")) 'Automatic continuation should submit a new turn through the active Codex app-server.'
Assert-True ($autoContinuePayload.Contains('codex-plus-auto-continue')) 'Automatic continuation should be triggered by a hidden runtime event.'
Assert-True ($autoContinuePayload.Contains('CAPACITY_ERROR_PATTERN')) 'Capacity errors shown in the UI should be recognized by the auto-retry payload.'
Assert-True ($autoContinuePayload.Contains('CAPACITY_FLAG_PATTERN')) 'Capacity auto-retry should also use the live runtime flags exposed by the session alert.'
Assert-True ($autoContinuePayload.Contains('__CODEX_PLUS_SESSION_MONITOR_STATE')) 'Capacity auto-retry should read the live session-monitor state.'
Assert-True ($autoContinuePayload.Contains('activeFlags')) 'Capacity auto-retry should use activeFlags from the runtime state.'
Assert-True ($autoContinuePayload.Contains("/^retry$/i")) 'The auto-retry payload should target the visible Retry control.'
Assert-True ($autoContinuePayload.Contains('match.button.click()')) 'The auto-retry payload should activate the matching Retry control.'
Assert-True ($autoContinuePayload.Contains('CAPACITY_RETRY_INTERVAL_MS')) 'The auto-retry payload should rescan for a late-mounted capacity banner.'
Assert-True ($autoContinuePayload.Contains('CAPACITY_RETRY_DELAY_MS = 60000')) 'Capacity auto-retry should wait one minute between repeated attempts.'
Assert-True ($autoContinuePayload.Contains('CAPACITY_COUNTDOWN_ATTR')) 'Capacity auto-retry should render a countdown status beside the error banner.'
Assert-True ($autoContinuePayload.Contains('Automatic retry in ')) 'Capacity auto-retry should show the remaining countdown to the user.'
Assert-True (-not $autoContinuePayload.Contains('…')) 'Capacity retry countdown should use ASCII punctuation compatible with the injected runtime encoding.'
Assert-True ($autoContinuePayload.Contains('nextRetryAt')) 'Capacity auto-retry should track the next scheduled attempt.'
Assert-True ($autoContinuePayload.Contains('removeCapacityCountdown')) 'Capacity auto-retry should remove the countdown when the error banner disappears.'
Assert-True ($autoContinuePayload.Contains('__CODEX_PLUS_AUTO_CONTINUE_CAN_HANDLE_ERROR')) 'Codex Plus should expose a manager-availability probe for automatic continuation.'
Assert-True ($autoContinuePayload.Contains('__CODEX_PLUS_AUTO_CONTINUE_PREFERS_ERROR')) 'Codex Plus should prefer the window that already owns the errored thread.'
Assert-True ($autoContinuePayload.Contains('data-app-action-sidebar-thread-active="true"')) 'Automatic continuation should give highest priority to the window actively showing the errored thread.'
Assert-True ($autoContinuePayload.Contains('if (activeThreadId === threadId) return 2')) 'Automatic continuation should rank an active matching thread above a merely known conversation.'
Assert-True ($autoContinuePayload.Contains('detail?.attempt')) 'Scheduled usage-limit retries should use a reset-specific attempt token.'
Assert-True ($autoContinuePayload.Contains('codex-plus-auto-continue-status')) 'Automatic continuation should publish a separate status event.'
Assert-True ($autoContinuePayload.Contains('thread-resume-failed')) 'Automatic continuation should report thread-resume failures.'
Assert-True ($autoContinuePayload.Contains('turn-start-failed')) 'Automatic continuation should report turn-start failures.'
Assert-True ($autoContinuePayload.Contains('__CODEX_PLUS_AUTO_CONTINUE_LAST_PROMISE')) 'The manager should be able to await the continuation result.'
Assert-True (-not $autoContinuePayload.Contains('MutationObserver')) 'Automatic continuation should not watch DOM mutations.'
Assert-True (-not $autoContinuePayload.Contains('textarea,[contenteditable')) 'Automatic continuation should not write to the composer.'
Assert-True (-not $autoContinuePayload.Contains('tryContinue')) 'The legacy DOM/composer auto-continue trigger should be removed.'
Assert-True ($managerSource.Contains('__CODEX_PLUS_AUTO_CONTINUE_CAN_HANDLE_ERROR')) 'The global manager should target a loaded Codex Plus page for automatic continuation.'
Assert-True ($managerSource.Contains('$fallbackTarget')) 'Automatic continuation should dispatch to one target only.'
Assert-True ($managerSource.Contains('CodexPlusAutoContinuationAttempted')) 'Automatic continuation attempts should be deduplicated by the single global manager.'
Assert-True ($managerSource.Contains('auto-continue-started')) 'Successful automatic continuation should be logged.'
Assert-True ($managerSource.Contains('auto-continue-failed')) 'Failed automatic continuation should be logged.'
Assert-True ($managerSource.Contains('Show-CodexAutoContinueAlert')) 'Automatic continuation should show a distinct status alert.'
Assert-True ($managerSource.Contains('Test-CodexAutomaticContinuationError -Alert $alert')) 'Capacity errors should be handled before any premature-session alert is shown.'
Assert-True ($managerSource.Contains('session-alert-deferred-active-runtime')) 'Premature-session alerts should wait while the live turn state is still active.'
Assert-True ($managerSource.Contains('Test-CodexUsageLimitError -Alert $alert')) 'Usage-limit errors should bypass the red premature-session error path.'
Assert-True ($managerSource.Contains("-Kind 'usage-limit-continue'")) 'Usage-limit errors should schedule a one-shot continuation for the reset boundary.'
Assert-True ($managerSource.Contains('function Find-CodexAutoContinueTarget')) 'Scheduled continuation should resolve one preferred or fallback Codex target at execution time.'
Assert-True ($managerSource.Contains('session-advanced-before-reset')) 'Scheduled continuation should be skipped if the session advances before the reset.'
$capacityCodeAlert = [pscustomobject]@{ error_code = 'server_overloaded'; error_message = 'Please try a different model.' }
$capacityMessageAlert = [pscustomobject]@{ error_code = ''; error_message = 'Selected model is at capacity. Please try a different model.' }
$capacityFlagAlert = [pscustomobject]@{ error_code = ''; error_message = ''; active_flags = @('modelAtCapacity') }
$otherErrorAlert = [pscustomobject]@{ error_code = 'internal_server_error'; error_message = 'Something went wrong.' }
Assert-True (Test-CodexAutomaticContinuationError -Alert $capacityCodeAlert) 'server_overloaded should trigger automatic continuation.'
Assert-True (Test-CodexAutomaticContinuationError -Alert $capacityMessageAlert) 'Capacity error text should trigger automatic continuation.'
Assert-True (Test-CodexAutomaticContinuationError -Alert $capacityFlagAlert) 'A capacity active flag should trigger automatic continuation when error text is unavailable.'
Assert-True (-not (Test-CodexAutomaticContinuationError -Alert $otherErrorAlert)) 'Unrelated shell errors should keep the normal alert path.'
$usageLimitAlert = [pscustomobject]@{ error_code = 'usage_limit_exceeded'; error_message = 'Try again later.' }
Assert-True (Test-CodexUsageLimitError -Alert $usageLimitAlert) 'usage_limit_exceeded should use the scheduled continuation path.'
Assert-True (-not (Test-CodexUsageLimitError -Alert $otherErrorAlert)) 'Other shell errors should not be treated as usage-limit resets.'
$fiveHourExhausted = [pscustomobject]@{ used_percent = 100; window_minutes = 300; resets_at = $fiveHourReset }
$weeklyAvailable = [pscustomobject]@{ used_percent = 74; window_minutes = 10080; resets_at = $sevenDayReset }
$fiveHourPlan = Get-CodexUsageLimitContinuationPlan -RateLimitCache ([pscustomobject]@{ primary=$fiveHourExhausted; secondary=$weeklyAvailable }) -Now $fixedNow
Assert-Equal $fiveHourReset $fiveHourPlan.reset_at 'A five-hour usage limit should continue at the five-hour reset.'
Assert-Equal '5-hour' $fiveHourPlan.window_label 'A five-hour usage limit should identify its reset window in the white notice.'
$weeklyExhausted = [pscustomobject]@{ used_percent = 100; window_minutes = 10080; resets_at = $sevenDayReset }
$bothExhaustedPlan = Get-CodexUsageLimitContinuationPlan -RateLimitCache ([pscustomobject]@{ primary=$fiveHourExhausted; secondary=$weeklyExhausted }) -Now $fixedNow
Assert-Equal $sevenDayReset $bothExhaustedPlan.reset_at 'When both limits are exhausted, continuation should wait for the later weekly reset.'
Assert-Equal 'weekly' $bothExhaustedPlan.window_label 'The later weekly reset should be identified in the notice.'
$reportedResetPlan = Get-CodexUsageLimitContinuationPlan -RateLimitCache $null -ErrorMessage 'Please try again at 1:33 PM.' -Now ([DateTimeOffset]::Parse('2026-09-05T10:20:49Z'))
Assert-Equal 'error-message' $reportedResetPlan.source 'The reported retry time should be used when structured rate-limit data is unavailable.'
Assert-Equal 'Sep 5, 1:33 PM' (Format-CodexUsageLimitResetTime -ResetsAt $reportedResetPlan.reset_at) 'The fallback retry time should preserve the local reset reported by Codex.'
$tmpSessionIndexRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-session-index-utf8-{0}" -f ([guid]::NewGuid()))
$oldUserProfileForSessionIndex = $env:USERPROFILE
try {
    New-Item -ItemType Directory -Force -Path (Join-Path $tmpSessionIndexRoot '.codex') | Out-Null
    $sessionIdForNameTest = '019fc830-9d8b-7cf2-a813-9960cb9b1b95'
    $sessionNameForEncodingTest = ([char]0x05D4) + ([char]0x05EA) + ([char]0x05D0) + ([char]0x05DD) + ' ' +
        ([char]0x05EA) + ([char]0x05D5) + ([char]0x05DB) + ([char]0x05DF) + ' ' +
        ([char]0x05DC) + ([char]0x05DE) + ([char]0x05E1) + ([char]0x05DA) + ' ' +
        ([char]0x05E8) + ([char]0x05D7) + ([char]0x05D1)
    $sessionIndexPathForNameTest = Join-Path $tmpSessionIndexRoot '.codex\session_index.jsonl'
    @{ id=$sessionIdForNameTest; thread_name=$sessionNameForEncodingTest } | ConvertTo-Json -Compress |
        Set-Content -LiteralPath $sessionIndexPathForNameTest -Encoding UTF8
    $env:USERPROFILE = $tmpSessionIndexRoot
    Assert-Equal $sessionNameForEncodingTest (Get-CodexSessionDisplayName -SessionId $sessionIdForNameTest) 'Session display name lookup should preserve Hebrew UTF-8 text.'
    $fallbackSessionId = '019fc832-9d8b-7cf2-a813-9960cb9b1b95'
    $fallbackSessionPath = Join-Path $tmpSessionIndexRoot "rollout-2026-09-05T12-31-54-${fallbackSessionId}.jsonl"
    @(
        (@{ type='session_meta'; payload=@{ id=$fallbackSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='response_item'; payload=@{ type='message'; role='user'; content=@(@{ type='input_text'; text='Fix the missing session title in the watchdog alert' }) } } | ConvertTo-Json -Depth 8 -Compress)
    ) | Set-Content -LiteralPath $fallbackSessionPath -Encoding UTF8
    Assert-Equal 'Fix the missing session title in the watchdog alert' (Get-CodexSessionDisplayName -SessionId $fallbackSessionId -Path $fallbackSessionPath) 'Unindexed sessions should use the first real user request as a display-name fallback.'
    @{ id=$fallbackSessionId; thread_name='Indexed session title' } | ConvertTo-Json -Compress |
        Add-Content -LiteralPath $sessionIndexPathForNameTest -Encoding UTF8
    Assert-Equal 'Indexed session title' (Get-CodexSessionDisplayName -SessionId $fallbackSessionId -Path $fallbackSessionPath) 'A later session-index title should replace the prompt fallback.'
    $taskIdForNameTest = '019fc831-7bc2-75ba-9b18-729b91f81b03'
    $pairedRolloutPath = Join-Path $tmpSessionIndexRoot "rollout-2026-09-05T12-31-53-${sessionIdForNameTest}_${taskIdForNameTest}.jsonl"
    Assert-Equal $sessionIdForNameTest (Get-CodexSessionIdFromPath -Path $pairedRolloutPath) 'Rollout filenames with an appended task id should resolve the conversation id used by the session index.'
    $singleRolloutPath = Join-Path $tmpSessionIndexRoot "rollout-2026-09-05T12-31-53-${sessionIdForNameTest}.jsonl"
    Assert-Equal $sessionIdForNameTest (Get-CodexSessionIdFromPath -Path $singleRolloutPath) 'Legacy rollout filenames should continue to resolve their single session id.'
} finally {
    $env:USERPROFILE = $oldUserProfileForSessionIndex
    if (Test-Path -LiteralPath $tmpSessionIndexRoot) { Remove-Item -LiteralPath $tmpSessionIndexRoot -Recurse -Force }
}
$tmpDiagnosticPath = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-session-diagnostic-{0}.jsonl" -f ([guid]::NewGuid()))
try {
    @(
        (@{ type='session_meta'; payload=@{ id='session-diagnostic-id'; cwd='C:\Users\Noam\Documents\code\rest worktree\rest' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp='2026-08-03T15:17:32.000Z'; payload=@{ type='task_started'; turn_id='turn-diagnostic-id' } } | ConvertTo-Json -Compress)
        (@{ type='response_item'; timestamp='2026-08-03T15:17:33.000Z'; payload=@{ type='reasoning'; id='record-diagnostic-id' } } | ConvertTo-Json -Compress)
    ) | Set-Content -LiteralPath $tmpDiagnosticPath -Encoding UTF8
    $diagnostic = Get-CodexSessionDiagnostic -Path $tmpDiagnosticPath
    Assert-Equal 'rest' $diagnostic.project 'Session diagnostics should derive the project from cwd.'
    Assert-Equal 'C:\Users\Noam\Documents\code\rest worktree\rest' $diagnostic.cwd 'Session diagnostics should retain cwd.'
    Assert-Equal 'turn-diagnostic-id' $diagnostic.turn 'Session diagnostics should retain the most recent turn id.'
    Assert-Equal 3 $diagnostic.record_line 'Session diagnostics should report the physical JSONL line number.'
    Assert-Equal 'record-diagnostic-id' $diagnostic.record_id 'Session diagnostics should report the last record id.'
    Assert-Equal 'reasoning' $diagnostic.last_type 'Session diagnostics should report the last payload type.'
} finally {
    if (Test-Path -LiteralPath $tmpDiagnosticPath) { Remove-Item -LiteralPath $tmpDiagnosticPath -Force }
}
$tmpPrematureSessionRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-premature-session-{0}" -f ([guid]::NewGuid()))
$oldUserProfileForPrematureSession = $env:USERPROFILE
$oldPrematureMonitoringEnabled = $script:CodexPlusPrematureSessionMonitoringEnabled
try {
    New-Item -ItemType Directory -Force -Path (Join-Path $tmpPrematureSessionRoot '.codex\sessions\2026\08\08') | Out-Null
    $prematureSessionId = '019fe0b7-f7ad-78e3-81aa-f6e581da20bc'
    $prematureSessionPath = Join-Path $tmpPrematureSessionRoot ".codex\sessions\2026\08\08\rollout-2026-08-08T12-33-00-$prematureSessionId.jsonl"
    $staleTimestamp = [DateTime]::UtcNow.AddMinutes(-3).ToString('o')
    @(
        (@{ type='session_meta'; payload=@{ id=$prematureSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='token_count'; turn_id='turn-premature-id' } } | ConvertTo-Json -Compress)
    ) | Set-Content -LiteralPath $prematureSessionPath -Encoding UTF8
    $env:USERPROFILE = $tmpPrematureSessionRoot
    $script:CodexPlusPrematureSessionMonitoringEnabled = $true
    $script:CodexPlusPrematurePending = [hashtable]::Synchronized(@{})
    $script:CodexPlusPrematureAlerted = @{}
    Update-CodexPrematureSessionState -Paths @($prematureSessionPath)
    $prematurePending = $script:CodexPlusPrematurePending[$prematureSessionPath]
    Assert-True ($null -ne $prematurePending) 'Stale sessions should be retained as pending watchdog candidates.'
    Assert-True ($prematurePending.PSObject.Properties.Name -contains 'payload_name') 'Pending watchdog state should define payload_name before diagnostic enrichment.'
    Assert-Equal $prematureSessionId $prematurePending.name 'An unindexed pending session should initially fall back to its id when no user prompt is available.'
    $prematureSessionIndexPath = Join-Path $tmpPrematureSessionRoot '.codex\session_index.jsonl'
    @{ id=$prematureSessionId; thread_name='Late indexed watchdog title' } | ConvertTo-Json -Compress |
        Set-Content -LiteralPath $prematureSessionIndexPath -Encoding UTF8
    $prematureAlerts = @(Get-CodexPrematureSessionAlerts)
    Assert-Equal 1 $prematureAlerts.Count 'A stale non-terminal session should produce one watchdog alert.'
    Assert-Equal 'token_count' $prematureAlerts[0].last_type 'Watchdog alerts should retain the latest session event type.'
    Assert-Equal 'Late indexed watchdog title' $prematureAlerts[0].name 'The watchdog should refresh a session title that was indexed after pending state was created.'

$interruptedSessionId = '019fe0b7-f7ad-78e3-81aa-f6e581da20be'
$interruptedSessionPath = Join-Path $tmpPrematureSessionRoot ".codex\sessions\2026\08\08\rollout-2026-08-08T12-37-00-$interruptedSessionId.jsonl"
(
    (@{ type='session_meta'; payload=@{ id=$interruptedSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress),
    (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='turn_aborted'; turn_id='turn-interrupted-id' } } | ConvertTo-Json -Compress)
) | Set-Content -LiteralPath $interruptedSessionPath -Encoding UTF8
Update-CodexPrematureSessionState -Paths @($interruptedSessionPath)
$interruptedAlerts = @(Get-CodexPrematureSessionAlerts | Where-Object { $_.path -eq $interruptedSessionPath })
Assert-Equal 0 $interruptedAlerts.Count 'A user-aborted session should not produce a watchdog alert.'

    $goalContinuationSessionId = '019fe0b7-f7ad-78e3-81aa-f6e581da20bf'
    $goalContinuationSessionPath = Join-Path $tmpPrematureSessionRoot ".codex\sessions\2026\08\08\rollout-2026-08-08T12-36-00-$goalContinuationSessionId.jsonl"
    @(
        (@{ type='session_meta'; payload=@{ id=$goalContinuationSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='thread_goal_updated'; threadId=$goalContinuationSessionId; goal=@{ status='active' } } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='task_started'; turn_id='turn-goal-continuation-id' } } | ConvertTo-Json -Compress)
        (@{ type='response_item'; timestamp=$staleTimestamp; payload=@{ type='message'; content=@(@{ type='input_text'; text='<codex_internal_context source="goal">Continue working toward the active thread goal.</codex_internal_context>' } ) }; internal_chat_message_metadata_passthrough=@{ turn_id='turn-goal-continuation-id' } } | ConvertTo-Json -Depth 8 -Compress)
    ) | Set-Content -LiteralPath $goalContinuationSessionPath -Encoding UTF8
    Update-CodexPrematureSessionState -Paths @($goalContinuationSessionPath)
    Assert-True ($null -eq $script:CodexPlusPrematurePending[$goalContinuationSessionPath]) 'Goal continuation sequences should not become watchdog candidates.'
    Assert-Equal 0 @(Get-CodexPrematureSessionAlerts | Where-Object { $_.path -eq $goalContinuationSessionPath }).Count 'Goal continuation sequences should not trigger a premature-session alert.'

    $reasoningSessionId = '019fe0b7-f7ad-78e3-81aa-f6e581da20be'
    $reasoningSessionPath = Join-Path $tmpPrematureSessionRoot ".codex\sessions\2026\08\08\rollout-2026-08-08T12-35-00-$reasoningSessionId.jsonl"
    @(
        (@{ type='session_meta'; payload=@{ id=$reasoningSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='response_item'; timestamp=$staleTimestamp; payload=@{ type='reasoning'; id='reasoning-record-id'; turn_id='turn-reasoning-id' } } | ConvertTo-Json -Compress)
    ) | Set-Content -LiteralPath $reasoningSessionPath -Encoding UTF8
    Update-CodexPrematureSessionState -Paths @($reasoningSessionPath)
    Assert-True ($null -eq $script:CodexPlusPrematurePending[$reasoningSessionPath]) 'A trailing response_item reasoning record should not become a watchdog candidate.'
    Assert-Equal 0 @(Get-CodexPrematureSessionAlerts | Where-Object { $_.path -eq $reasoningSessionPath }).Count 'A trailing response_item reasoning record should not trigger a watchdog alert.'

    $completedSessionId = '019fe0b7-f7ad-78e3-81aa-f6e581da20bd'
    $completedSessionPath = Join-Path $tmpPrematureSessionRoot ".codex\sessions\2026\08\08\rollout-2026-08-08T12-34-00-$completedSessionId.jsonl"
    @(
        (@{ type='session_meta'; payload=@{ id=$completedSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='task_complete'; turn_id='turn-completed-id' } } | ConvertTo-Json -Compress)
        (@{ type='session_meta'; payload=@{ id=$completedSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='session_meta'; payload=@{ id=$completedSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
    ) | Set-Content -LiteralPath $completedSessionPath -Encoding UTF8
    Update-CodexPrematureSessionState -Paths @($completedSessionPath)
    Assert-True ($null -eq $script:CodexPlusPrematurePending[$completedSessionPath]) 'Trailing session metadata must not revive a completed session as a watchdog candidate.'
    Assert-Equal 0 @($script:CodexPlusPrematurePending.Keys | Where-Object { $_ -eq $completedSessionPath }).Count 'Completed sessions with trailing metadata should remain absent from pending watchdog state.'

    $lateItemSessionId = '019fe0b7-f7ad-78e3-81aa-f6e581da20ba'
    $lateItemSessionPath = Join-Path $tmpPrematureSessionRoot ".codex\sessions\2026\08\08\rollout-2026-08-08T12-39-00-$lateItemSessionId.jsonl"
    @(
        (@{ type='session_meta'; payload=@{ id=$lateItemSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='task_started'; turn_id='turn-late-item-id' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='task_complete'; turn_id='turn-late-item-id' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='item_completed'; turn_id='turn-late-item-id'; item=@{ type='CommandExecution'; id='late-command-id' } } } | ConvertTo-Json -Depth 8 -Compress)
    ) | Set-Content -LiteralPath $lateItemSessionPath -Encoding UTF8
    Update-CodexPrematureSessionState -Paths @($lateItemSessionPath)
    Assert-True ($null -eq $script:CodexPlusPrematurePending[$lateItemSessionPath]) 'A delayed item completion after task_complete must not revive a completed session.'
    $lateItemDiagnostic = Get-CodexSessionDiagnostic -Path $lateItemSessionPath
    Assert-True $lateItemDiagnostic.active_turn_terminal 'Session diagnostics should retain terminal state when a late item follows task_complete.'
    Assert-Equal 'late-command-id' $lateItemDiagnostic.record_id 'Session diagnostics should report nested item ids.'
    Assert-Equal 0 @(Get-CodexPrematureSessionAlerts | Where-Object { $_.path -eq $lateItemSessionPath }).Count 'A delayed item completion after task_complete must not trigger a watchdog alert.'

    $finalItemSessionId = '019fe0b7-f7ad-78e3-81aa-f6e581da20bb'
    $finalItemSessionPath = Join-Path $tmpPrematureSessionRoot ".codex\sessions\2026\08\08\rollout-2026-08-08T12-40-00-$finalItemSessionId.jsonl"
    @(
        (@{ type='session_meta'; payload=@{ id=$finalItemSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='task_started'; turn_id='turn-final-item-id' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='item_completed'; turn_id='turn-final-item-id'; item=@{ type='AgentMessage'; id='final-message-id'; phase='final_answer' } } } | ConvertTo-Json -Depth 8 -Compress)
    ) | Set-Content -LiteralPath $finalItemSessionPath -Encoding UTF8
    Update-CodexPrematureSessionState -Paths @($finalItemSessionPath)
    Assert-True ($null -eq $script:CodexPlusPrematurePending[$finalItemSessionPath]) 'A final AgentMessage item_completed must be treated as a terminal event.'
    $finalItemDiagnostic = Get-CodexSessionDiagnostic -Path $finalItemSessionPath
    Assert-True $finalItemDiagnostic.active_turn_terminal 'Final item_completed diagnostics should mark the turn terminal.'
    Assert-Equal 0 @(Get-CodexPrematureSessionAlerts | Where-Object { $_.path -eq $finalItemSessionPath }).Count 'A final item_completed must not trigger a watchdog alert.'

    $intermediateItemSessionId = '019fe0b7-f7ad-78e3-81aa-f6e581da20bc'
    $intermediateItemSessionPath = Join-Path $tmpPrematureSessionRoot ".codex\sessions\2026\08\08\rollout-2026-08-08T12-41-00-$intermediateItemSessionId.jsonl"
    @(
        (@{ type='session_meta'; payload=@{ id=$intermediateItemSessionId; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='task_started'; turn_id='turn-intermediate-item-id' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$staleTimestamp; payload=@{ type='item_completed'; turn_id='turn-intermediate-item-id'; item=@{ type='CommandExecution'; id='intermediate-command-id' } } } | ConvertTo-Json -Depth 8 -Compress)
    ) | Set-Content -LiteralPath $intermediateItemSessionPath -Encoding UTF8
    Update-CodexPrematureSessionState -Paths @($intermediateItemSessionPath)
    Assert-True ($null -ne $script:CodexPlusPrematurePending[$intermediateItemSessionPath]) 'An intermediate CommandExecution item_completed must not be treated as a terminal event.'
    Assert-Equal 1 @(Get-CodexPrematureSessionAlerts | Where-Object { $_.path -eq $intermediateItemSessionPath }).Count 'An intermediate item_completed should remain eligible for a watchdog alert.'

    $rateLimitSessionIdA = '019fe0b7-f7ad-78e3-81aa-f6e581da20bd'
    $rateLimitSessionPathA = Join-Path $tmpPrematureSessionRoot ".codex\sessions\2026\08\08\rollout-2026-08-08T12-42-00-$rateLimitSessionIdA.jsonl"
    $rateLimitSessionIdB = '019fe0b7-f7ad-78e3-81aa-f6e581da20be'
    $rateLimitSessionPathB = Join-Path $tmpPrematureSessionRoot ".codex\sessions\2026\08\08\rollout-2026-08-08T12-42-05-$rateLimitSessionIdB.jsonl"
    $rateLimitErrTs = ([DateTime]::UtcNow.AddMinutes(-1)).ToString('o')
    $rateLimitItemTs = ([DateTime]::UtcNow.AddSeconds(-40)).ToString('o')
    @(
        (@{ type='session_meta'; payload=@{ id=$rateLimitSessionIdA; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$rateLimitErrTs; payload=@{ type='task_started'; turn_id='turn-rl-a' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$rateLimitErrTs; payload=@{ type='task_complete'; turn_id='turn-rl-a'; error=@{ message='You hit your usage limit. Try again at 2:41 PM.'; codex_error_info='usage_limit_exceeded' } } } | ConvertTo-Json -Depth 8 -Compress)
        (@{ type='event_msg'; timestamp=$rateLimitItemTs; payload=@{ type='item_completed'; turn_id='turn-rl-a'; item=@{ type='CommandExecution'; id='rl-item-a' } } } | ConvertTo-Json -Depth 8 -Compress)
    ) | Set-Content -LiteralPath $rateLimitSessionPathA -Encoding UTF8
    @(
        (@{ type='session_meta'; payload=@{ id=$rateLimitSessionIdB; cwd='C:\Users\Noam\Documents\code\codex-plus' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$rateLimitErrTs; payload=@{ type='task_started'; turn_id='turn-rl-b' } } | ConvertTo-Json -Compress)
        (@{ type='event_msg'; timestamp=$rateLimitErrTs; payload=@{ type='task_complete'; turn_id='turn-rl-b'; error=@{ message='Your rate limit resets on 2:41 PM.'; codex_error_info='usage_limit_exceeded' } } } | ConvertTo-Json -Depth 8 -Compress)
    ) | Set-Content -LiteralPath $rateLimitSessionPathB -Encoding UTF8

    Update-CodexPrematureSessionState -Paths @($rateLimitSessionPathA, $rateLimitSessionPathB)
    Assert-True ($null -ne $script:CodexPlusPrematurePending[$rateLimitSessionPathA]) 'An errored task_complete followed by item_completed must stay pending for usage-limit auto-continue.'
    Assert-True ($null -ne $script:CodexPlusPrematurePending[$rateLimitSessionPathB]) 'Multiple concurrent usage-limit sessions must all be tracked.'
    $rlDiagA = Get-CodexSessionDiagnostic -Path $rateLimitSessionPathA
    Assert-True (-not $rlDiagA.active_turn_terminal) 'Errored task_complete followed by item_completed must not be marked cleanly terminal.'
    Assert-True $rlDiagA.shell_error 'Errored task_complete followed by item_completed must preserve shell_error.'
    Assert-Equal 'usage_limit_exceeded' $rlDiagA.error_code 'Errored task_complete followed by item_completed must preserve error_code.'
    $rlAlerts = @(Get-CodexPrematureSessionAlerts | Where-Object { $_.path -in @($rateLimitSessionPathA, $rateLimitSessionPathB) })
    Assert-Equal 2 $rlAlerts.Count 'Both concurrent usage-limit sessions should produce alerts.'
    Assert-True (Test-CodexUsageLimitError -Alert $rlAlerts[0]) 'Usage-limit alert A should be classified as a usage limit error.'
    Assert-True (Test-CodexUsageLimitError -Alert $rlAlerts[1]) 'Usage-limit alert B should be classified as a usage limit error.'

    $resetsOnPlan = Get-CodexUsageLimitContinuationPlan -RateLimitCache $null -ErrorMessage 'Your rate limit resets on 2:41 PM.' -Now ([DateTimeOffset]::Parse('2026-09-05T10:20:49Z'))
    Assert-Equal 'error-message' $resetsOnPlan.source 'resets on <time> phrasing should be parsed as a fallback reset time.'
    $staleErrorPlan = Get-CodexUsageLimitContinuationPlan -RateLimitCache $null -ErrorMessage 'Try again at 1:33 PM.' -Now ([DateTimeOffset]::Parse('2026-09-06T11:20:49Z')) -ErrorTimestamp ([DateTime]::Parse('2026-09-05T10:20:49Z').ToUniversalTime())
    Assert-True ($null -eq $staleErrorPlan) 'A stale usage-limit error whose reset time already passed must not be scheduled for the next day.'
    Assert-True ($autoContinuePayload.Contains('attemptStorageKey')) 'Auto-continue should key sessionStorage attempts per attempt token so concurrent threads do not collide.'

    $script:CodexPlusPrematureSessionMonitoringEnabled = $false
    $script:CodexPlusAutoContinuePending.Clear()
    $script:CodexPlusAutoContinueAlerted.Clear()
    Update-CodexAutoContinueSessionState -Paths @($rateLimitSessionPathA, $intermediateItemSessionPath)
    Assert-True ($null -ne $script:CodexPlusAutoContinuePending[$rateLimitSessionPathA]) 'Auto-continue monitoring must still track usage-limit sessions when premature monitoring is disabled.'
    Assert-True ($null -eq $script:CodexPlusAutoContinuePending[$intermediateItemSessionPath]) 'Auto-continue monitoring must not track orphaned non-error sessions when premature monitoring is disabled.'
    $acAlerts = @(Get-CodexAutoContinueSessionAlerts | Where-Object { $_.path -eq $rateLimitSessionPathA })
    Assert-Equal 1 $acAlerts.Count 'Get-CodexAutoContinueSessionAlerts should return usage-limit alerts even when premature monitoring is disabled.'
    Assert-True ($managerSource.Contains('Update-CodexAutoContinueSessionState')) 'Global manager should invoke Update-CodexAutoContinueSessionState independently of premature monitoring.'
    Assert-True ($managerSource.Contains('Get-CodexAutoContinueSessionAlerts')) 'Global manager should process Get-CodexAutoContinueSessionAlerts in Publish-PrematureAlert.'
} finally {
    $env:USERPROFILE = $oldUserProfileForPrematureSession
    $script:CodexPlusPrematureSessionMonitoringEnabled = $oldPrematureMonitoringEnabled
    if (Test-Path -LiteralPath $tmpPrematureSessionRoot) { Remove-Item -LiteralPath $tmpPrematureSessionRoot -Recurse -Force }
}
Assert-True (-not $launchSource.Contains('[int]$PollMilliseconds = 250')) 'The retired 250ms close-watchdog poll should be removed.'
Assert-True ($managerSource.Contains('[Threading.WaitHandle]::WaitAny')) 'The manager event loop should block on event handles and scheduled one-shot work.'
Assert-True ($managerSource.Contains('-MessageData $shared')) 'File and process event handlers should receive the shared synchronized state explicitly.'
Assert-True ($managerSource.Contains('[Collections.Concurrent.ConcurrentQueue[object]]')) 'Event callbacks should publish into one thread-safe queue.'
Assert-True ($managerSource.Contains('Target.setDiscoverTargets')) 'Each managed instance should maintain browser-level CDP target discovery.'
Assert-True (-not $managerSource.Contains('Target.setAutoAttach')) 'Target discovery must not occupy the debugger session used by Codex browser annotations.'
Assert-True ($managerSource.Contains("[string]`$message.method -like 'Target.*'")) 'New page target discovery should still trigger event-driven runtime injection.'
Assert-True ($managerSource.Contains("DelayMilliseconds 250 -Kind 'close-check'")) 'Native window destruction should use one event-triggered grace check.'
Assert-True ($managerSource.Contains("'native-window-event'")) 'Native window events should drive close handling.'
Assert-True (-not $managerSource.Contains('PollMilliseconds')) 'The global manager should not expose a recurring polling interval.'
Assert-True ($dashboardSource.Contains('$listener.GetContext()')) 'The dashboard should block until an HTTP request arrives.'
Assert-True (-not $dashboardSource.Contains('.Wait($PollMilliseconds)')) 'The dashboard should not wake on a polling timer.'
Assert-True ($launchSource.Contains('ShowWindow(IntPtr hWnd, int command)')) 'Native window handling should expose the Windows maximize operation.'
Assert-True ($launchSource.Contains('MaximizeWindow(IntPtr hWnd)')) 'Native window handling should maximize only the managed window handle.'
Assert-True ($launchSource.Contains('MinimizeWindow(IntPtr hWnd)')) 'Native window handling should expose the programmatic Codex minimize operation.'
Assert-True ($launchSource.Contains('function Set-CodexNativeWindowMinimized')) 'The Plus runtime should have a managed-window minimize helper.'
Assert-True ($launchSource.Contains('MarkProgrammaticWindow')) 'Programmatic Codex windows should carry a native state marker.'
Assert-True ($launchSource.Contains('IsProgrammaticWindow')) 'Native window maximization should recognize programmatic Codex windows.'
Assert-True ($launchSource.Contains('ClearProgrammaticWindow')) 'Programmatic window markers should be consumed after the initial state is applied.'
Assert-True ($launchSource.Contains('MarkWindowLayoutHandled')) 'Native window layout state should persist across manager refresh workers.'
Assert-True ($launchSource.Contains('IsWindowLayoutHandled')) 'Window maximization should honor persisted native layout state.'
Assert-True ($launchSource.Contains('GetWindow(IntPtr hWnd, uint command)')) 'Native window discovery should inspect the owner of each top-level handle.'
Assert-True ($launchSource.Contains('const uint GW_OWNER = 4')) 'Native window discovery should use the Win32 owner relationship to distinguish app windows from popups.'
Assert-True ($launchSource.Contains('GetWindow(hWnd, GW_OWNER) == IntPtr.Zero')) 'Native window discovery should exclude owned select and menu popup windows.'
Assert-True ($launchSource.Contains('function Maximize-CodexPlusWindows')) 'The Plus runtime should have a managed-window maximize helper.'
Assert-True ($launchSource.Contains('function Set-CodexNativeWindowTitleForProcessWindow')) 'Native window titles should have an immediate process-window path.'
Assert-True ($launchSource.Contains('WM_SETICON')) 'Native window handling should use a per-window Windows icon.'
Assert-True ($launchSource.Contains('SendMessage')) 'Agent windows should receive their taskbar icon through the native window message API.'
Assert-True ($launchSource.Contains('Get-CodexPlusAgentTaskbarIconHandle')) 'Agent taskbar icons should use a cached generated icon.'
Assert-True ($launchSource.Contains('Get-CodexLaunchSplashIcon')) 'Agent taskbar icons should reuse the same base icon as user-launched windows.'
Assert-True ($launchSource.Contains('SHA256')) 'Agent taskbar colors should be deterministic per agent seed.'
Assert-True ($launchSource.Contains('$agentSeed = $LauncherKey')) 'All windows from one agent should share the launcher-key color seed.'
Assert-True ($managerSource.Contains('$agentSeed = [string]$Instance.Key')) 'The global manager should seed every agent window from the stable instance key.'
Assert-True ($launchSource.Contains('DrawIcon')) 'Agent taskbar icons should draw the user icon before adding the ownership dot.'
Assert-True ($launchSource.Contains('ColorTranslator')) 'Agent taskbar icons should use a visible accent palette.'
Assert-True ($launchSource.Contains('CreateIconIndirect')) 'Agent taskbar icons should use a native independent icon with a transparency mask.'
Assert-True ($launchSource.Contains('$dx = $px + 0.5 - $iconCanvasCenter')) 'Agent taskbar color dots should use symmetric pixel-center coverage.'
Assert-True ($launchSource.Contains('$iconCanvasCenter = $iconDimension / 2.0')) 'Agent taskbar color dots should use the actual native icon canvas center.'
Assert-True ($launchSource.Contains('$iconDimension * 0.20')) 'Agent taskbar color dots should remain small.'
Assert-True (-not $launchSource.Contains('$dotRing')) 'Agent taskbar color dots should not have a white border.'
Assert-True ($launchSource.Contains('GetWindowIcon')) 'Agent taskbar icons should start from the live window icon used by Codex.'
Assert-True ($launchSource.Contains('GetCachedIcon')) 'Agent taskbar icon handles should be shared across manager refresh runspaces.'
Assert-True ($launchSource.Contains('[switch]$NeedsInput')) 'Native taskbar icon generation should accept the Needs input state.'
Assert-True ($launchSource.Contains('codex-plus-needs-input.png')) 'Needs input taskbar icons should use the dedicated needs-input asset.'
Assert-True ($launchSource.Contains('codex-plus-working-gear.png')) 'Working taskbar icons should use the dedicated gear asset.'
Assert-True ($launchSource.Contains('-Working:$effectiveWorking')) 'Agent working artwork should be baked into the main HICON.'
$taskbarOverlayFunction = [regex]::Match($launchSource, '(?s)function Set-CodexNativeWindowTaskbarOverlay\s*\{.*?\n\}')
Assert-True ($taskbarOverlayFunction.Success -and -not $taskbarOverlayFunction.Value.Contains('$Working')) 'Windows taskbar overlays should be reserved for unread counts, never agent working artwork.'
Assert-True (-not $launchSource.Contains('DrawArc')) 'Working taskbar icons should not add a cyan processing arc.'
Assert-True (-not $launchSource.Contains('$workingRing')) 'Working taskbar icons should use the gear artwork without a separate ring.'
Assert-True ($launchSource.Contains('DrawIcon($baseIcon')) 'Working taskbar icons should dynamically compose the gear over the Codex artwork.'
Assert-True ($launchSource.Contains('$iconDimension * 0.50')) 'Working taskbar gear should be compact in the dynamic composition.'
Assert-True ($launchSource.Contains('$gearDestinationRect = [System.Drawing.Rectangle]::new(0, 0, $gearSize, $gearSize)')) 'Working taskbar gear should be cropped to content and placed flush at the upper-left corner.'
Assert-True ($launchSource.Contains('-NeedsInput:$NeedsInput')) 'The custom needs-input badge should be baked into both native taskbar icon sizes.'
Assert-True ($launchSource.Contains('SetWindowIcons($WindowHandle, $baseSmallIconHandle, $baseIconHandle)')) 'Native window icons should explicitly return to the base icon after processing completes.'
Assert-True ($launchSource.Contains("Write-ManagerLog -Event 'taskbar-native-icon-change'")) 'Taskbar logging should capture the native icon handles immediately around each icon change.'
Assert-True ($launchSource.Contains("Write-ManagerLog -Event 'taskbar-icon-updated-in-place'")) 'Taskbar logging should capture in-place icon updates without replacing the taskbar button.'
Assert-True ($launchSource.Contains('[guid]::NewGuid().ToString(''N'')')) 'Taskbar icon resources should use a fresh path so Explorer does not reuse a cached icon.'
Assert-True ($launchSource.Contains("Get-CodexPlusAgentTaskbarIconHandle -AgentSeed `$normalizedSeed -InitializeOnly")) 'Native taskbar icon handling should initialize before the first state reconciliation reads the current icon.'
Assert-True ($launchSource.Contains('Get-CodexPlusTaskbarIconResource -IconHandle $baseIconHandle')) 'The taskbar relaunch icon resource should be reset to the base icon after processing completes.'
Assert-True ($launchSource.Contains('SetWindowIcons($WindowHandle, $smallIconHandle, $iconHandle)')) 'The main taskbar icon should be updated through the existing native window handle.'
Assert-True (-not $launchSource.Contains('DeleteTab(hwnd)') -and -not $launchSource.Contains('AddTab(hwnd)')) 'Updating a taskbar icon should not remove and re-add its button, which changes its position.'
Assert-True ($launchSource.Contains('GetSystemMetricsForDpi') -and $launchSource.Contains('SetWindowIcons')) 'Window icons should use distinct DPI-aware small and large bitmaps.'
Assert-True ($launchSource.Contains('Set-CodexNativeWindowTaskbarOverlay')) 'Unread badges should use native taskbar overlays.'
Assert-True ($launchSource.Contains('AgentTitle')) 'Native window title reconciliation should accept the originating agent thread title.'
Assert-True ($launchSource.Contains('-AgentWindow:$isAgentLauncher')) 'Window reconciliation should pass Agent ownership into taskbar decoration.'
Assert-True ($managerSource.Contains('Assign the native title')) 'Native titles should be assigned immediately when a real window appears.'
Assert-True ($managerSource.Contains('Set-CodexNativeWindowTaskbarIcon')) 'The global manager should decorate Agent windows in the native event path.'
Assert-True ($managerSource.Contains('Start-TaskbarNeedsInputScan')) 'The global manager should scan injected pages for Needs input state.'
Assert-True ($managerSource.Contains("'taskbar-needs-input-scan-complete'")) 'The global manager should reconcile completed Needs input scans.'
Assert-True ($managerSource.Contains('TaskbarWindowStates')) 'The global manager should retain per-window taskbar icon state.'
Assert-True ($managerSource.Contains('Maximize-CodexPlusWindows -Port $Instance.Port -LauncherKey $Instance.Key')) 'The global manager should maximize newly event-discovered Plus windows.'
Assert-True ($launchSource.Contains('$script:CodexPlusKnownWindowHandles')) 'Window maximization should retain per-handle state.'
Assert-True ($launchSource.Contains('$script:CodexPlusWindowTitleOrdinals')) 'Native title ordinals should be retained per native window handle.'
Assert-True ($launchSource.Contains('The native title is not an identity')) 'Native title reconciliation should not rediscover ordinals from mutable title text.'
Assert-True ($launchSource.Contains('$currentWindowHandleKeys')) 'Window maximization should distinguish closed windows from minimized windows.'
$maximizeBody = (Get-Command -Name Maximize-CodexPlusWindows -CommandType Function).ScriptBlock.ToString()
Assert-True ($maximizeBody.Contains('Test-CodexProcessHasRtlDebugPort -Process $_ -Port $Port')) 'Window maximization should target only the process that owns the watched launch port.'
$nativeNewWindowBody = (Get-Command -Name Open-CodexNativeNewWindow -CommandType Function).ScriptBlock.ToString()
Assert-True ($nativeNewWindowBody.Contains('$existingWindowKeys')) 'Programmatic Codex launches should capture pre-existing native windows before opening a new one.'
Assert-True ($nativeNewWindowBody.Contains('Set-CodexNativeWindowMinimized')) 'Programmatic Codex launches should minimize only the newly created native window.'
Assert-True ($nativeNewWindowBody.Contains('Set-CodexNativeWindowProgrammatic')) 'Programmatic Codex launches should mark the newly created native window before manager refreshes.'
Assert-True ($nativeNewWindowBody.Contains('AddSeconds(3)')) 'Programmatic Codex minimize handling should wait briefly for the native window to appear.'
Assert-True ($nativeNewWindowBody.Contains('$responseText = @($response | Where-Object { $_ -is [string]')) 'Native window bridge parsing should ignore PowerShell task-result noise before the JSON response.'
Assert-True ($launchSource.Contains('A newly opened project target exposes its project context')) 'Native titles should be synchronized after each newly injected target.'
Assert-True ($launchSource.Contains('Retry briefly so') -and $launchSource.Contains('native taskbar title observes the project name')) 'Native titles should be retried after a new project target adopts its context.'
Assert-True ($managerSource.Contains('@(100,500,1000,2000)')) 'Native title settling should use bounded event-triggered retries.'
Assert-True ($launchSource.Contains('Update-CodexWindowTitles -Port $Port -LauncherKey $LauncherKey')) 'Native title retries should stay scoped to the launched Codex Plus instance.'
Assert-True ($launchSource.Contains('__CODEX_PLUS_USAGE_WINDOW_TITLE')) 'Native title synchronization should publish the same usage title to the app header.'
Assert-True ($launchSource.Contains('Get-CodexPrematureSessionAlerts')) 'Runtime should monitor stale sessions for missing terminal events.'
Assert-True ($launchSource.Contains('Update-CodexPrematureSessionState')) 'Task monitor should update pending state only for changed session paths.'
Assert-True ($managerSource.Contains('Refresh-PrematureSessionWatchdog')) 'Runtime should retain the watchdog implementation for direct diagnostics.'
Assert-True (-not $managerSource.Contains("Set-ManagerTask -Key 'session-scan'")) 'Global manager should not schedule recurring session scans.'
Assert-True ($launchSource.Contains('CodexPlusPrematurePending')) 'Task monitor should retain changed files until they finish or become inactive.'
Assert-True ($launchSource.Contains('ConvertTo-CodexUtcDateTime -Value $last[0].timestamp')) 'Premature-session activity should prefer the latest JSONL record timestamp over file mtime.'
Assert-True ($launchSource.Contains('$diagnostic.record_timestamp')) 'Premature-session alerts should re-read the latest JSONL timestamp before alerting.'
Assert-True ($launchSource.Contains('$script:CodexPlusChangedSessionPaths')) 'Session monitor should track changed session paths from the file watcher.'
Assert-True ($launchSource.Contains('-Tail 12')) 'Task monitor should read enough recent records to recognize goal continuation sequences.'
Assert-True ($managerSource.Contains('SourceEventArgs.FullPath')) 'The global session watcher should pass the changed file path through the shared queue.'
Assert-True ($launchSource.Contains('$script:CodexPlusUsageChangedPaths')) 'Usage refresh should reuse changed session paths.'
Assert-True ($launchSource.Contains('Get-CodexLatestRateLimitSummary -Paths')) 'Usage monitor should read rate-limit data from changed sessions.'
Assert-True ($launchSource.Contains('Get-Content -LiteralPath $latest.FullName -Tail 10')) 'Usage monitor should inspect only the last ten records of the newest changed session.'
Assert-True ($managerSource.Contains('codex-plus-session-alert')) 'Runtime manager should publish premature-session alerts to Codex pages.'
Assert-True ($managerSource.Contains('$payload = Get-CodexPlusPayloadBundle')) 'Runtime manager should build a fresh payload for every event-triggered target injection.'
Assert-True ($managerSource.Contains('param($Shared, [string]$LauncherKey, [int]$Port, [string]$TargetId, [string]$TargetUrl, [string]$PatchScript')) 'Target injection workers should receive the patch path and load the payload themselves.'
Assert-True (-not $managerSource.Contains('CodexPlusTargetInjectionPayload')) 'Runtime manager should not retain the injection payload in process memory.'
Assert-True ($managerSource.Contains('authoritative fallback for renderer readiness')) 'Top-level target fallback should remain an authoritative fallback.'
Assert-True ($managerSource.Contains('$usageFileCache = @{}')) 'Usage refresh should retain a bounded per-file cache between notifications.'
Assert-True ($managerSource.Contains('writes only re-read the changed file')) 'Usage refresh should avoid scanning every recent session on each file notification.'
Assert-True ($managerSource.Contains('$rateLimitLines = @($tailLines | Where-Object')) 'Usage refresh should parse JSON only for tail records that can contain rate-limit data.'
Assert-True ($managerSource.Contains("'usage-fallback'")) 'Usage refresh should retain an infrequent full-scan fallback for missed notifications.'
Assert-True ($launchSource.Contains('System.Windows.Forms')) 'Premature-session alerts should use a native Windows form.'
Assert-True ($launchSource.Contains("$button.Text = 'Dismiss'")) 'Windows session alert should provide a dismiss button.'
Assert-True ($launchSource.Contains('ShowDialog')) 'Windows session alert should remain open until dismissed.'
$contextBadgePayload = Get-CodexContextBadgePayload
$openElsewherePayload = Get-CodexOpenElsewhereHiderPayload
Assert-True ($openElsewherePayload.Contains('document.querySelectorAll(''[role="alert"]'')')) 'Open-in-another-app detection should scan only native alerts before inspecting React.'
Assert-True ($openElsewherePayload.Contains("childList: true") -and -not $openElsewherePayload.Contains("attributeFilter: ['aria-hidden', 'class', 'hidden', 'style']")) 'Open-in-another-app hiding should not observe the attributes it changes.'
Assert-True ($openElsewherePayload.Contains('window.setTimeout(apply, 100)')) 'Open-in-another-app handling should debounce DOM rescans.'
Assert-True ($contextBadgePayload.Contains('data-codex-plus-auto-continue-alert')) 'Automatic continuation should render a distinct alert.'
Assert-True ($contextBadgePayload.Contains('#166534')) 'Successful automatic continuation should use a green alert.'
Assert-True ($contextBadgePayload.Contains('codex-plus-usage-limit-scheduled')) 'Usage-limit scheduling should render a dedicated informational notice.'
Assert-True ($contextBadgePayload.Contains('data-codex-plus-usage-limit-alert')) 'The usage-limit notice should be independently dismissible.'
Assert-True ($contextBadgePayload.Contains("background:'#fff', color:'#111827'")) 'The usage-limit notice should use a white informational style instead of the red error style.'
Assert-True ($launchSource.Contains('$form.BackColor = [Drawing.Color]::White')) 'The native fallback usage-limit notice should also use a white background.'
Assert-True ($contextBadgePayload.Contains('readWindowTitle')) 'Context badge should read the current window title context.'
Assert-True ($contextBadgePayload.Contains('generic') -and $contextBadgePayload.Contains('ChatGPT')) 'Context badge should ignore the generic ChatGPT window title outside project windows.'
Assert-True ($contextBadgePayload.Contains('__CODEX_PLUS_PROJECT_WINDOW_CONTEXT')) 'Context badge should include the project title in project windows.'
Assert-True ($contextBadgePayload.Contains('readUsageText')) 'Context badge should read the usage title published by the launcher.'
Assert-True ($contextBadgePayload.Contains("title ? 'Plus (' + title + ')' : 'Plus'")) 'Context badge should display only Plus normally and wrap project names in parentheses.'
Assert-True ($contextBadgePayload.Contains('data-codex-plus-working-chat-title')) 'Working conversations should expose an owned chat-title marker.'
Assert-True ($contextBadgePayload.Contains('data-codex-plus-working-chat-title-spinner')) 'Working chat titles should own their spinner element.'
Assert-True ($contextBadgePayload.Contains('data-user-message-bubble="true"')) 'Working chat titles should read the latest rendered user message.'
Assert-True ($contextBadgePayload.Contains('function readLatestUserMessageText')) 'Working chat titles should resolve the latest user message from the conversation.'
Assert-True ($contextBadgePayload.Contains('function findChatTitleButton')) 'Working chat titles should target the message-area header title button.'
Assert-True ($contextBadgePayload.Contains('function syncWorkingChatTitle')) 'Working chat titles should synchronize while the response is active.'
Assert-True ($contextBadgePayload.Contains('function restoreWorkingChatTitle')) 'Working chat titles should restore the native title after completion.'
Assert-True ($contextBadgePayload.Contains('codex-plus-chat-title-spin')) 'Working chat titles should render a rotating circle.'
Assert-True ($contextBadgePayload.Contains('isResponseInProgress === true')) 'Working chat titles should follow the live response state.'
Assert-True (-not $contextBadgePayload.Contains('codex-plus-context-badge-hide-style')) 'Context badge should not install a global hide style.'
Assert-True (-not $contextBadgePayload.Contains("style.setProperty('display', 'none', 'important')")) 'Context badge should remain visible while preserving its runtime state.'
Assert-True (-not $contextBadgePayload.Contains('codex-plus-open-elsewhere-hide-style')) 'Open-in-another-app alerts should not be hidden by the context badge.'
Assert-True (-not $contextBadgePayload.Contains('data-codex-plus-hide-open-alert')) 'Open-in-another-app alerts should remain visible so users can resolve the composer lock.'
Assert-True (-not $contextBadgePayload.Contains('installOpenElsewhereAlertHider')) 'Context badge should not call the removed open-in-another-app alert hider.'
Assert-True ($contextBadgePayload.Contains('codex-plus-usage-updated')) 'Context badge should refresh when the launcher updates the usage title.'
Assert-True ($contextBadgePayload.Contains('data-codex-plus-session-alert')) 'Codex UI should render a premature-session alert.'
Assert-True ($contextBadgePayload.Contains('isResponseInProgress')) 'Session alert state should read the live React execution state instead of the Stop button.'
Assert-True ($contextBadgePayload.Contains('isComposerSubmitControl')) 'Composer state should prioritize the semantic submit/stop control Fiber.'
Assert-True ($contextBadgePayload.Contains('userStopRequested')) 'Composer response guard should remember a user-initiated Stop or Escape.'
Assert-True ($contextBadgePayload.Contains('function isComposerStopControl')) 'Composer response guard should distinguish Stop/Cancel/Interrupt from Send.'
Assert-True ($contextBadgePayload.Contains('handleComposerStopIntent')) 'Composer response guard should observe user stop intent before the response state settles.'
Assert-True ($contextBadgePayload.Contains('intentionally incomplete turn')) 'Composer response guard should suppress alerts for intentionally aborted turns.'
Assert-True ($contextBadgePayload.Contains('readSessionMonitorState')) 'Session alert state should expose a live composer runtime-state probe.'
Assert-True (-not $contextBadgePayload.Contains('data-codex-plus-session-monitor-state')) 'Codex UI should not render a session diagnostics row below the composer.'
Assert-True (-not $contextBadgePayload.Contains('feedbackDiagnostics')) 'Session alerts should not include composer debug data.'
Assert-True (-not $contextBadgePayload.Contains('statusRows')) 'Session alerts should not render session diagnostic rows.'
Assert-True ($contextBadgePayload.Contains('Codex may have stopped before the response completed.')) 'Composer response alerts should show a short user-facing message.'
Assert-True ($contextBadgePayload.Contains('alert.append(title, details, dismiss)')) 'Session alerts should provide only a short message and a dismiss action.'
Assert-True ($launchSource.Contains('Codex Plus session alert')) 'Native premature-session alerts should use a compact alert window.'
Assert-True ($launchSource.Contains('shell_error = [bool]$Alert.shell_error')) 'Premature-session UI payloads should expose only the error category.'
Assert-True ($contextBadgePayload.Contains('getClientRects().length')) 'Live composer selection should ignore detached or hidden composer roots.'
Assert-True ($contextBadgePayload.Contains('getSessionMonitorState')) 'Session alert state should prefer the app-server execution state when available.'
$sidebarPayload = Get-CodexSidebarPagingPayload
Assert-True ($sidebarPayload.Contains('getThreadExecutionState')) 'Sidebar runtime state should read the authoritative thread execution state.'
Assert-True ($sidebarPayload.Contains('isConversationStreaming')) 'Sidebar runtime state should retain the streaming state as a secondary live signal.'
Assert-True ($sidebarPayload.Contains('activeFlags')) 'Sidebar runtime state should include active flags as diagnostic context.'
Assert-True ($sidebarPayload.Contains('collectActiveFlags')) 'Sidebar runtime state should normalize active flags from all supported status shapes.'
Assert-True ($sidebarPayload.Contains('getThreadRuntimeStatusEvidence')) 'Sidebar runtime state should include runtime status evidence when available.'
Assert-True ($sidebarPayload.Contains('getLiveThreadStatus')) 'Sidebar runtime state should read active flags from the live thread status.'
Assert-True ($sidebarPayload.Contains('addDerived')) 'Sidebar runtime state should derive flags from explicit runtime booleans.'
Assert-True ($sidebarPayload.Contains('responseInProgress')) 'Sidebar runtime state should expose an explicit in-progress flag.'
Assert-True ($sidebarPayload.Contains('waitingOnUserInput')) 'Sidebar runtime state should expose an explicit waiting-for-input flag.'
Assert-True ($contextBadgePayload.Contains('Dismiss')) 'Premature-session alert should provide a dismiss button.'
Assert-True (-not $contextBadgePayload.Contains('COMPOSER_STOP_BUTTON_SELECTOR')) 'Composer response guard should not use the native Stop button as its source of truth.'
Assert-True ($contextBadgePayload.Contains('findLatestFeedbackPair')) 'Composer stop guard should check the latest assistant message for Like/Dislike controls.'
Assert-True ($contextBadgePayload.Contains('composerResponseGuard')) 'Composer response guard should keep UI-only state separate from session-file monitoring.'
Assert-True ($contextBadgePayload.Contains('COMPOSER_FEEDBACK_GRACE_MS = 10000')) 'Composer response guard should wait for feedback controls to mount before alerting.'
Assert-True ($contextBadgePayload.Contains('COMPOSER_FEEDBACK_POLL_MS = 500')) 'Composer response guard should poll for late-mounted feedback controls.'
Assert-True ($contextBadgePayload.Contains('findFeedbackPairInScope')) 'Composer response guard should inspect feedback controls in the latest reply container.'
Assert-True ($contextBadgePayload.Contains('data-local-conversation-final-assistant')) 'Composer response guard should support the current assistant-message container.'
Assert-True ($contextBadgePayload.Contains('data-response-annotation-conversation')) 'Composer response guard should support current response annotation containers.'
Assert-True ($contextBadgePayload.Contains('rate\s+response')) 'Composer response guard should accept the native Rate response menu as feedback controls.'
Assert-True ($contextBadgePayload.Contains('activeRows[0]')) 'Composer response guard should resolve selected synthetic sessions as well as native sidebar rows.'
Assert-True ($contextBadgePayload.Contains('button, [role="button"]')) 'Composer response guard should inspect semantic role buttons as well as button elements.'
Assert-True ($contextBadgePayload.Contains('feedbackTimer')) 'Composer response guard should defer and cancel the post-response feedback check.'
Assert-True ($contextBadgePayload.Contains('isResponseExecutionFinished')) 'Composer response alert should require all execution indicators to be settled.'
Assert-True ($contextBadgePayload.Contains('hasActiveExecutionFlag')) 'Composer response alert should block while active execution flags remain.'
Assert-True ($contextBadgePayload.Contains('displayState.executionInProgress === false')) 'Composer response alert should require manager execution to be explicitly finished.'
Assert-True ($contextBadgePayload.Contains("maxHeight:'calc(100vh - 32px)'")) 'Session alert should stay within the viewport height.'
Assert-True ($contextBadgePayload.Contains('threadId')) 'Composer response guard should bind the delayed check to the originating thread.'
Assert-True ($contextBadgePayload.Contains('settledThreadId')) 'Composer response guard should skip the delayed check after a thread change.'
Assert-True ($contextBadgePayload.Contains('startComposerResponseGuard')) 'Composer response guard should be installed as an event-driven observer.'
Assert-True (-not $contextBadgePayload.Contains('startComposerResponseGuard();')) 'Session alerts should be owned by the global per-session monitor so background sessions are covered.'
Assert-True ($contextBadgePayload.Contains('setStatus(nextStatus)')) 'Context badge should expose a live status setter.'
Assert-True ($contextBadgePayload.Contains('records.some(mutationTouchesBadgeSource)')) 'Context badge should ignore unrelated composer and conversation mutations.'
Assert-True ($contextBadgePayload.Contains("codex-plus-page-health-notice")) 'Context badge should surface page-health incidents and recovery in the UI.'
Assert-True ($contextBadgePayload.Contains('data-codex-plus-page-health-alert')) 'Page-health UI notices should remain visible until the user dismisses them.'
Assert-True ($contextBadgePayload.Contains('recovery-failed')) 'Page-health UI should distinguish a failed recovery from an active recovery attempt.'
Assert-True ($contextBadgePayload.Contains('diagnostic_stage')) 'Page-health UI should show the diagnostic stage that was captured before recovery.'
Assert-True ($contextBadgePayload.Contains('page_health') -or $contextBadgePayload.Contains('renderer_diagnostics')) 'Page-health UI notices should expose renderer diagnostics.'
Assert-True ($contextBadgePayload.Contains('recovery-observed') -or $contextBadgePayload.Contains('recovered')) 'Page-health UI notices should show successful recovery.'
Assert-True ($contextBadgePayload.Contains('Codex found a page error (window kept open)')) 'Page-health UI should explain that a responsive snag page is kept open.'
Assert-True ($contextBadgePayload.Contains('Codex found a page error (window kept open)')) 'Page-health UI should distinguish an application page error from a renderer problem.'
Assert-True ($contextBadgePayload.Contains('Codex pages:')) 'Page-health UI should show total CDP targets separately from Codex page targets.'
Assert-True ($contextBadgePayload.Contains('Snag marker found:')) 'Page-health UI should show whether the primary snag marker was found.'
Assert-True ($contextBadgePayload.Contains('Retry marker found:')) 'Page-health UI should show whether the retry marker was found.'
Assert-True ($contextBadgePayload.Contains('Snag marker visible:')) 'Page-health UI should show whether the primary snag marker was visible.'
Assert-True ($contextBadgePayload.Contains('Retry marker visible:')) 'Page-health UI should show whether the retry marker was visible.'
Assert-True ($contextBadgePayload.Contains('Captured body length:')) 'Page-health UI should distinguish the body length from the short captured preview.'
Assert-True ($contextBadgePayload.Contains('Snag match context:')) 'Page-health UI should show bounded evidence around the matched snag text.'
Assert-True ($contextBadgePayload.Contains('target=')) 'Page-health UI should identify the exact target behind the per-target result.'
$sharedPayload = Get-CodexPlusSharedPayload
Assert-True ($sharedPayload.Contains('ensureHelpers')) 'Shared bidi payload should expose the helpers on a shared window namespace.'
Assert-True ($sharedPayload.Contains('classifyDirection')) 'Shared bidi payload should own the direction classifier used by multiple surfaces.'
Assert-True ($sharedPayload.Contains('lastStrongDirection')) 'Shared bidi payload should detect the final strong script in mixed prose.'
Assert-True ($sharedPayload.Contains('proseDirection')) 'Shared bidi payload should expose prose direction detection.'
Assert-True (-not ($sharedPayload.Contains('if (scope.__CODEX_RTL_SHARED_HELPERS) return scope.__CODEX_RTL_SHARED_HELPERS'))) 'Shared bidi helpers should refresh when a newer payload is injected into an existing window.'
Assert-True ($sharedPayload.Contains('hasMixedTerminalLtrTail')) 'Shared bidi payload should detect terminal Latin runs in RTL prose.'
Assert-True (-not $sharedPayload.Contains('segmentText')) 'Shared bidi payload should not expose a text-segmentation path that can rewrite message text.'
Assert-True ($sharedPayload.Contains('tableDirectionFromCells')) 'Shared bidi payload should expose RTL table direction detection.'
$rtlPayload = Get-CodexPlusPayload
Assert-True (-not $rtlPayload.Contains('data-codex-rtl-math-island')) 'RTL payload should not wrap or replace math text nodes.'
Assert-True ($rtlPayload.Contains('unicode-bidi: isolate !important;')) 'RTL prose should use an isolated bidi context so an English prefix cannot change the block base direction.'
Assert-True ($rtlPayload.Contains('unicode-bidi: normal !important;')) 'Unowned prose should retain normal bidi behavior until its content direction is classified.'
Assert-True ($rtlPayload.Contains("setOwnedDirection(element, 'rtl', 'rtl', 'isolate', false)")) 'RTL message blocks should use isolate instead of plaintext.'
Assert-True ($rtlPayload.Contains("document.head.querySelector('style[' + INLINE_STYLE_ID + ']') || document.createElement('style')")) 'RTL style updates should replace stale inline CSS during payload reinjection.'
Assert-True ($rtlPayload.Contains('ensureMixedLtrTail')) 'RTL prose should isolate a terminal Latin run without changing message text.'
Assert-True ($rtlPayload.Contains('data-codex-rtl-ltr-tail')) 'Mixed RTL/LTR message blocks should mark their isolated terminal Latin run.'
Assert-True ($rtlPayload.Contains('const punctuationMatch = /[.!?,;:)\]}]+$/u.exec(fullTail);')) 'Mixed RTL/LTR message blocks should keep terminal punctuation outside the LTR word span.'
Assert-True ($rtlPayload.Contains('\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069')) 'Mixed RTL/LTR message blocks should tolerate trailing bidi formatting marks after punctuation.'
Assert-True ($rtlPayload.Contains('data-codex-rtl-ltr-tail-container')) 'Markdown bdi tails should carry an RTL punctuation container.'
Assert-True ($rtlPayload.Contains('createTreeWalker')) 'RTL prose should locate terminal text without flattening the message DOM.'
Assert-True ($rtlPayload.Contains('/[A-Za-z]/u.test(current.textContent)')) 'RTL prose should locate a Latin tail when Markdown splits terminal punctuation into a separate text node.'
Assert-True ($rtlPayload.Contains("if (wordText.length < (tail.textContent || '').length)")) 'RTL prose should not create an empty text node when Markdown already split the word from punctuation.'
Assert-True ($rtlPayload.Contains('runRtlSelfCheck')) 'RTL payload should run an automatic startup self-check.'
Assert-True ($rtlPayload.Contains('__CODEX_RTL_FIX_CODEX_SELF_CHECK')) 'RTL payload should publish the startup self-check result.'
Assert-True ($rtlPayload.Contains('itemBidiIsolate')) 'RTL self-check should verify that list items keep an isolated RTL bidi context.'
Assert-True ($rtlPayload.Contains('punctuationAfterTail')) 'RTL self-check should verify terminal punctuation placement.'
Assert-True ($rtlPayload.Contains('periodRect.right <= wordRect.left + 0.5')) 'RTL self-check should require punctuation at the visual left/end of the Latin tail.'
Assert-True ($rtlPayload -match '<ol class="list-decimal"><li>[^<]*Recents[^<]*<bdi>Projects\.?</bdi></li></ol>') 'RTL startup self-check should exercise the real ordered-list message structure and marker.'
Assert-True ($rtlPayload.Contains('version: RTL_PAYLOAD_VERSION')) 'RTL payload should publish its version so stale engines can be replaced.'
Assert-True ($rtlPayload.Contains('existingEngine.stop?.()')) 'RTL payload should stop a stale engine before installing its replacement.'
Assert-True (-not $rtlPayload.Contains('replaceChild(fragment')) 'RTL payload should preserve original text nodes.'
Assert-True ($rtlPayload.Contains('data-codex-rtl-table-direction')) 'RTL payload should flip RTL table column order.'
Assert-True ($rtlPayload.Contains('[data-markdown-image-preview-trigger="true"] img')) 'Chat markdown image previews should have a dedicated white background.'
Assert-True ($rtlPayload.Contains('[role="dialog"][aria-label="Image preview"] [data-testid="image-preview-dismiss-area"]')) 'Opened image previews should paint their canvas white.'
Assert-True (-not $rtlPayload.Contains('codex-plus-rtl-settings-v1')) 'RTL payload should not persist removed widget settings.'
Assert-True (-not $rtlPayload.Contains('codex-plus-rtl-widget')) 'RTL payload should not create the removed settings widget.'
Assert-True (-not $rtlPayload.Contains('Digit2')) 'RTL payload should not override Persian Shift+2 input.'
$fontAssetPath = Join-Path $repoRoot 'src\runtime\assets\Vazirmatn-Variable.woff2'
Assert-True (-not (Test-Path -LiteralPath $fontAssetPath)) 'The removed Vazirmatn font asset should not be shipped.'
$planPayload = Get-CodexPlusPayloadPlan
Assert-True ($planPayload.Contains('__CODEX_RTL_SHARED_HELPERS')) 'Plan payload should consume the shared bidi helpers instead of redefining its own classifier.'
Assert-True ($planPayload.Contains("textAlign !== 'start'")) 'Plan payload should keep the plan surface aligned to the natural block start edge.'
Assert-True ($planPayload.Contains('hasNestedTextBlock')) 'Plan payload should avoid flattening nested mixed-direction blocks.'
Assert-True ($planPayload.Contains('records.some(mutationTouchesPlan)')) 'Plan RTL should ignore mutations outside the Plan panel.'
$sidebarPayload = Get-CodexSidebarPagingPayload
Assert-True ($sidebarPayload.Contains('getNativeThreadRowStatusState')) 'Sidebar runtime state should expose native thread-row React statusState.'
Assert-True ($sidebarPayload.Contains('nativeThreadRowStatusState')) 'Sidebar runtime state should attach native row status to the session monitor state.'
Assert-True ($sidebarPayload.Contains('Recent Codex builds accept the open-in-new-window message')) 'Project handoff should document the normalized new-window route fallback.'
Assert-True ($sidebarPayload.Contains('|| (!startupRoute)')) 'Project handoff should consume a recent queued context when the native window strips the route.'

$nodeCommand = Get-Command -Name node -ErrorAction SilentlyContinue
if ($nodeCommand) {
    $payloadTempPath = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-rtl-payload-{0}.js" -f ([guid]::NewGuid().ToString('N')))
    $runnerTempPath = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-rtl-runner-{0}.js" -f ([guid]::NewGuid().ToString('N')))
    $sidebarPayloadTempPath = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-sidebar-payload-{0}.js" -f ([guid]::NewGuid().ToString('N')))
    try {
        Set-Content -LiteralPath $payloadTempPath -Value ($sharedPayload + "`n" + $payload) -Encoding UTF8
        Set-Content -LiteralPath $sidebarPayloadTempPath -Value $sidebarPagingPayload -Encoding UTF8
        Set-Content -LiteralPath $runnerTempPath -Encoding UTF8 -Value @'
const fs = require('fs');
const vm = require('vm');
const payload = fs.readFileSync(process.argv[2], 'utf8');

const context = {
  console,
  window: { setTimeout: (fn) => fn() },
  document: {
    readyState: 'loading',
    addEventListener: () => {},
    querySelectorAll: () => [],
    head: {
      querySelector: () => null,
      appendChild: () => {}
    },
    createElement: () => ({
      setAttribute: () => {},
      style: {},
      textContent: ''
    })
  },
  MutationObserver: function MutationObserver() {
    return {
      observe: () => {},
      disconnect: () => {}
    };
  }
};

vm.runInNewContext(payload, context);
const classify = context.window.__CODEX_RTL_FIX_CODEX.classifyDirection;
const helpers = context.window.__CODEX_RTL_SHARED_HELPERS;
const cases = [
  ['rtl', '\u05e2\u05d1\u05e8\u05d9\u05ea \u05e2\u05dd \u05de\u05e1\u05e4\u05e8 \u05e4\u05e0\u05d9\u05de\u05d9 123 \u05d1\u05d0\u05de\u05e6\u05e2 \u05d4\u05de\u05e9\u05e4\u05d8'],
  ['rtl', 'A03. Hebrew then English: \u05e9\u05dc\u05d5\u05dd LoginActivity update README'],
  ['rtl', '50 \u05d5\u05e8\u05d9\u05d0\u05e6\u05d9\u05d5\u05ea \u05e7\u05e6\u05e8\u05d5\u05ea \u05d1\u05de\u05d9\u05d5\u05d7\u05d3'],
  ['rtl', '\u05db\u05d5\u05ea\u05e8\u05ea \u05e2\u05dd inline code \u05d5-English'],
  ['rtl', 'H05. Compare dir="rtl" \u05de\u05d5\u05dc dir="auto" \u05d1\u05ea\u05d5\u05da \u05de\u05e9\u05e4\u05d8 \u05e2\u05d1\u05e8\u05d9.'],
  ['rtl', 'Please review \u05e9\u05dc\u05d5\u05dd world'],
  ['ltr', 'English only ID-1234']
];

for (const [expected, input] of cases) {
  const actual = classify(input);
  if (actual !== expected) {
    throw new Error(`${input}: expected ${expected}, got ${actual}`);
  }
}

const proseCases = [
  ['rtl', '\u05e0\u05d5\u05e1\u05e3 \u05de\u05e8\u05d5\u05d5\u05d7 \u05ea\u05d7\u05ea Projects.'],
  ['rtl', '\u05e0\u05d5\u05e1\u05e3 \u05de\u05e8\u05d5\u05d5\u05d7 \u05ea\u05d7\u05ea \u05e4\u05e8\u05d5\u05d9\u05e7\u05d8.'],
  ['rtl', 'Please review \u05e9\u05dc\u05d5\u05dd world.']
];
for (const [expected, input] of proseCases) {
  const actual = helpers.proseDirection(input);
  if (actual !== expected) {
    throw new Error(`${input}: expected prose direction ${expected}, got ${actual}`);
  }
}
if (!helpers.hasMixedTerminalLtrTail(proseCases[0][1]) || helpers.hasMixedTerminalLtrTail(proseCases[1][1])) {
  throw new Error('Terminal Latin tail detection did not distinguish mixed RTL prose from Hebrew-ending prose');
}

if (helpers.segmentText) {
  throw new Error('Text segmentation must not be exposed by the conservative RTL payload');
}
if (helpers.tableDirectionFromCells(['rtl', 'ltr'], ['rtl']) !== 'rtl') {
  throw new Error('RTL table header/first-column detection failed');
}
if (helpers.tableDirectionFromCells(['ltr', 'ltr'], ['ltr']) !== null) {
  throw new Error('LTR table detection incorrectly requested a flip');
}
'@
        $oldErrorActionPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $nodeOutput = & $nodeCommand.Path $runnerTempPath $payloadTempPath 2>&1 | ForEach-Object { "$_" }
            $nodeExitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $oldErrorActionPreference
        }
        if ($nodeExitCode -ne 0) {
            throw "Payload classifier behavior check failed:`n$($nodeOutput | Out-String)"
        }

        $sidebarSyntaxOutput = & $nodeCommand.Path --check $sidebarPayloadTempPath 2>&1 | ForEach-Object { "$_" }
        $sidebarSyntaxExitCode = $LASTEXITCODE
        if ($sidebarSyntaxExitCode -ne 0) {
            throw "Sidebar payload syntax check failed:`n$($sidebarSyntaxOutput | Out-String)"
        }
    } finally {
        foreach ($tempPath in @($payloadTempPath, $runnerTempPath, $sidebarPayloadTempPath)) {
            if (Test-Path -LiteralPath $tempPath) {
                Remove-Item -LiteralPath $tempPath -Force
            }
        }
    }
}

$cdpBody = (Get-Command -Name Invoke-CodexPlusInjectionForTarget -CommandType Function).ScriptBlock.ToString()
Assert-True ($cdpBody.Contains('Page.addScriptToEvaluateOnNewDocument')) 'Injection should install the payload for future documents.'
Assert-True ($cdpBody.Contains('Runtime.evaluate')) 'Injection should also evaluate the payload in the current document.'

$injectionSource = Get-Content -Raw (Join-Path $repoRoot 'src\runtime\launch.ps1')
Assert-True ($injectionSource.Contains('CodexPlusInjectedTargetIds.ContainsKey')) 'Injection should remember targets that already received the payload.'
Assert-True ($injectionSource.Contains('continue')) 'Injection should skip targets that already received the payload.'

$cdpCommandBody = (Get-Command -Name Invoke-CodexCdpCommand -CommandType Function).ScriptBlock.ToString()
Assert-True ($cdpCommandBody.Contains('while (-not $result.EndOfMessage)')) 'CDP command responses should keep reading until EndOfMessage.'
Assert-True ($cdpCommandBody.Contains('WebSocketMessageType]::Close')) 'CDP command responses should reject close frames while reading.'

# Silent-failure guards: a payload that throws or never registers must fail the
# injection instead of being reported as complete.
Assert-True ($cdpBody.Contains('Get-CodexCdpResponseFailure')) 'Injection must inspect every DevTools response for failures.'
Assert-True ($cdpBody.Contains('__CODEX_PLUS_PAYLOAD_VERSION')) 'Injection must verify that the payload registered itself in the page.'
$syntaxErrorResponse = '{"id":2,"result":{"result":{"type":"object","subtype":"error"},"exceptionDetails":{"text":"Uncaught","lineNumber":12,"columnNumber":4,"exception":{"description":"SyntaxError: Identifier ''x'' has already been declared"}}}}'
$syntaxFailure = Get-CodexCdpResponseFailure -ResponseText $syntaxErrorResponse
Assert-True ($syntaxFailure -like '*SyntaxError*' -and $syntaxFailure -like '*line 13*') 'A payload SyntaxError must be reported with its description and line.'
Assert-True ($null -eq (Get-CodexCdpResponseFailure -ResponseText '{"id":2,"result":{"result":{"type":"undefined"}}}')) 'A clean Runtime.evaluate response must not be reported as a failure.'
Assert-True ($null -ne (Get-CodexCdpResponseFailure -ResponseText '{"id":1,"error":{"message":"boom"}}')) 'A DevTools protocol error must be reported as a failure.'
Assert-True ($null -ne (Get-CodexCdpResponseFailure -ResponseText '')) 'An empty DevTools response must be reported as a failure.'
if (Get-Command -Name node -ErrorAction SilentlyContinue) {
    & (Join-Path $repoRoot 'tools\test-payload-syntax.ps1') -Quiet
}
Write-Host 'codex-runtime-rtl.tests.ps1 passed'
