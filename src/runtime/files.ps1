function Get-CodexPlusLauncherScriptPath {
    Join-Path (Get-CodexRtlRuntimeRoot) 'launch-codex-plus.vbs'
}

function Get-CodexUsageDashboardServerScriptPath {
    Join-Path (Get-CodexRtlRuntimeRoot) 'dashboard-server.ps1'
}

function Install-CodexRtlRuntimeFiles {
    param([Parameter(Mandatory)][string]$SourceRoot)

    $runtimeRoot = Get-CodexRtlRuntimeRoot
    $items = @(
        'patch.ps1',
        'src/runtime/assets/codex-plus.ico',
        'src/runtime/dashboard-server.ps1',
        'src/runtime/dashboard/index.html',
        'src/runtime/global-manager.ps1',
        'src/shared/logging.ps1',
        'src/shared/prompting.ps1',
        'src/shared/asar.ps1',
        'src/codex/rtl-shared.ps1',
        'src/codex/detection.ps1',
        'src/codex/new-chat-button.ps1',
        'src/codex/new-window-button.ps1',
        'src/codex/rtl-payload.ps1',
        'src/codex/rtl-payload-Plan.ps1',
        'src/codex/payload-bundle.ps1',
        'src/codex/activity-onboarding-hider.ps1',
        'src/codex/context-badge.ps1',
        'src/codex/split-model-effort-selector.ps1',
        'src/codex/project-selector-guard.ps1',
        'src/codex/sidebar-paging.ps1',
        'src/codex/auto-continue.ps1',
        'src/runtime/state.ps1',
        'src/runtime/agent-language.ps1',
        'src/runtime/gpu.ps1',
        'src/runtime/files.ps1',
        'src/runtime/shortcuts.ps1',
        'src/runtime/launch.ps1',
        'src/runtime/patching.ps1',
        'src/ui/menu.ps1'
    )

    foreach ($item in $items) {
        $source = Join-Path $SourceRoot $item
        if (-not (Test-Path -LiteralPath $source)) {
            throw "Runtime source file not found: $source"
        }
        $destination = Join-Path $runtimeRoot $item
        $destinationDir = Split-Path -Parent $destination
        if (-not (Test-Path -LiteralPath $destinationDir)) {
            New-Item -ItemType Directory -Force -Path $destinationDir | Out-Null
        }
        $sourceFullPath = [System.IO.Path]::GetFullPath($source)
        $destinationFullPath = [System.IO.Path]::GetFullPath($destination)
        if ($sourceFullPath -ine $destinationFullPath) {
            Copy-Item -LiteralPath $source -Destination $destination -Force
        }
    }

    foreach ($obsoleteItem in @('src/runtime/project-order.ps1', 'src/codex/new-session-button.ps1')) {
        $obsoletePath = Join-Path $runtimeRoot $obsoleteItem
        if (Test-Path -LiteralPath $obsoletePath) {
            Remove-Item -LiteralPath $obsoletePath -Force
        }
    }

    return $runtimeRoot
}

function New-CodexRtlLauncherScriptContent {
    param([Parameter(Mandatory)][string]$PatchScriptPath)

    $escapedPatchScriptPath = $PatchScriptPath.Replace('"', '""')
@"
Set shell = CreateObject("WScript.Shell")
launcherKey = ""
desktopLaunch = False
If WScript.Arguments.Count > 0 Then
    launcherKey = WScript.Arguments(0)
End If
If WScript.Arguments.Count > 1 Then
    desktopLaunch = (LCase(WScript.Arguments(1)) = "desktop")
End If
hebrewReply = ""
For argumentIndex = 1 To WScript.Arguments.Count - 1
    argumentValue = LCase(WScript.Arguments(argumentIndex))
    If Left(argumentValue, 13) = "hebrew-reply=" Then
        candidateReply = Mid(argumentValue, 14)
        If candidateReply = "on" Or candidateReply = "off" Then
            hebrewReply = candidateReply
        End If
    End If
Next
preferredPort = 0
portFromEnvironment = shell.Environment("Process")("CODEX_PLUS_REQUESTED_PORT")
If portFromEnvironment <> "" Then
    On Error Resume Next
    preferredPort = CLng(portFromEnvironment)
    On Error GoTo 0
End If
For argumentIndex = 1 To WScript.Arguments.Count - 1
    If IsNumeric(WScript.Arguments(argumentIndex)) Then
        On Error Resume Next
        preferredPort = CLng(WScript.Arguments(argumentIndex))
        On Error GoTo 0
        Exit For
    End If
Next
If launcherKey <> "" Then
    instanceKey = launcherKey & "-" & Replace(Replace(CreateObject("Scriptlet.TypeLib").Guid, "{", ""), "}", "")
    shell.Environment("Process")("CODEX_PLUS_LAUNCHER_KEY") = instanceKey
Else
    instanceKey = ""
End If
If desktopLaunch Then
    shell.Environment("Process")("CODEX_PLUS_DESKTOP_LAUNCH") = "1"
End If
command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File " & Chr(34) & "$escapedPatchScriptPath" & Chr(34) & " -LaunchCodexRtl"
launchSplashCommand = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Chr(34) & "$escapedPatchScriptPath" & Chr(34) & " -ShowLaunchSplash"
If preferredPort > 0 Then
    command = command & " -PreferredPort " & CStr(preferredPort)
    launchSplashCommand = launchSplashCommand & " -PreferredPort " & CStr(preferredPort)
End If
If instanceKey <> "" Then
    command = command & " -LauncherKey " & Chr(34) & instanceKey & Chr(34)
    launchSplashCommand = launchSplashCommand & " -LauncherKey " & Chr(34) & instanceKey & Chr(34)
End If
If hebrewReply <> "" Then
    command = command & " -HebrewReply " & hebrewReply
    launchSplashCommand = launchSplashCommand & " -HebrewReply " & hebrewReply
End If
shell.Run launchSplashCommand, 0, False
shell.Run command, 7, False
"@
}

function Install-CodexRtlLauncherScript {
    param([Parameter(Mandatory)][string]$PatchScriptPath)

    $launcherPath = Get-CodexPlusLauncherScriptPath
    $launcherDir = Split-Path -Parent $launcherPath
    if (-not (Test-Path -LiteralPath $launcherDir)) {
        New-Item -ItemType Directory -Force -Path $launcherDir | Out-Null
    }
    New-CodexRtlLauncherScriptContent -PatchScriptPath $PatchScriptPath |
        Set-Content -LiteralPath $launcherPath -Encoding ASCII
    return $launcherPath
}

function Get-CodexRtlPatchScriptPath {
    if ($script:CodexRtlPatchScriptPath) { return $script:CodexRtlPatchScriptPath }
    if ($PSCommandPath) { return $PSCommandPath }
    return (Join-Path (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))) 'patch.ps1')
}
