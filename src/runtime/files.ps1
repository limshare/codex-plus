function Get-CodexPlusLauncherScriptPath {
    Join-Path (Get-CodexPlusRuntimeRoot) 'launch-codex-plus.vbs'
}

function Get-CodexUsageDashboardServerScriptPath {
    Join-Path (Get-CodexPlusRuntimeRoot) 'dashboard-server.ps1'
}

function Get-CodexPlusManagerExecutablePath {
    Join-Path (Get-CodexPlusRuntimeRoot) ("src\runtime\manager-host\{0}\ChatGPT Codex Plus Manager.exe" -f (Get-CodexPlusRuntimeVersion))
}

function Get-CodexPlusFileSha256 {
    param([Parameter(Mandatory)][string]$Path)

    $hashCommand = Get-Command -Name Get-FileHash -ErrorAction SilentlyContinue
    if ($hashCommand) {
        return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
    }

    # The bundled/restricted PowerShell host does not always load the Utility
    # module. Keep runtime staging deterministic without depending on the
    # optional Get-FileHash cmdlet.
    $algorithm = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString(
            $algorithm.ComputeHash([System.IO.File]::ReadAllBytes($Path))
        )).Replace('-', '')
    } finally {
        $algorithm.Dispose()
    }
}

function Install-CodexPlusRuntimeFiles {
    param([Parameter(Mandatory)][string]$SourceRoot)

    $runtimeRoot = Get-CodexPlusRuntimeRoot
    $items = @(
        'patch.ps1',
        'src/runtime/ChatGPT Codex Plus Manager.exe',
        'src/runtime/assets/codex-plus.ico',
        'src/runtime/assets/codex-plus-needs-input.png',
        'src/runtime/assets/codex-plus-working.png',
        'src/runtime/assets/codex-plus-working-gear.png',
        'src/runtime/dashboard-server.ps1',
        'src/runtime/dashboard/index.html',
        'src/runtime/global-manager.ps1',
        'src/runtime/update-recovery.ps1',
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
        'src/codex/open-elsewhere-hider.ps1',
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
        'src/runtime/updater.ps1',
        'runtime-manifest.json',
        'src/ui/menu.ps1'
    )

    # Stage and validate every managed file before touching the active runtime.
    # A failed download, copy, or parse therefore leaves the previous runtime
    # untouched. There is no rollback after the validated commit starts.
    $stageRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('codex-plus-runtime-stage-' + [guid]::NewGuid().ToString('N'))
    $commitStarted = $false
    try {
        foreach ($item in $items) {
            $source = Join-Path $SourceRoot $item
            if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
                throw "Runtime source file not found: $source"
            }
            $staged = Join-Path $stageRoot $item
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $staged) | Out-Null
            Copy-Item -LiteralPath $source -Destination $staged -Force
        }

        foreach ($item in $items) {
            $staged = Join-Path $stageRoot $item
            if (-not (Test-Path -LiteralPath $staged -PathType Leaf)) {
                throw "Staged runtime file is missing: $staged"
            }
            $file = Get-Item -LiteralPath $staged -ErrorAction Stop
            if ($file.Length -le 0) {
                throw "Staged runtime file is empty: $staged"
            }
            if ([IO.Path]::GetExtension($item) -ieq '.ps1') {
                $tokens = $null
                $errors = $null
                [System.Management.Automation.Language.Parser]::ParseFile($staged, [ref]$tokens, [ref]$errors) | Out-Null
                if (@($errors).Count -gt 0) {
                    throw "Staged runtime PowerShell file failed validation: $item"
                }
            }
        }

        New-Item -ItemType Directory -Force -Path $runtimeRoot | Out-Null
        $commitStarted = $true
        foreach ($item in $items) {
            $staged = Join-Path $stageRoot $item
            $destination = if ($item -eq 'src/runtime/ChatGPT Codex Plus Manager.exe') {
                Get-CodexPlusManagerExecutablePath
            } else {
                Join-Path $runtimeRoot $item
            }
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
            if (Test-Path -LiteralPath $destination -PathType Leaf) {
                $existing = Get-Item -LiteralPath $destination -ErrorAction Stop
                $incoming = Get-Item -LiteralPath $staged -ErrorAction Stop
                if ($existing.Length -eq $incoming.Length -and
                    (Get-CodexPlusFileSha256 -Path $existing.FullName) -eq
                    (Get-CodexPlusFileSha256 -Path $incoming.FullName)) {
                    continue
                }
            }
            Copy-Item -LiteralPath $staged -Destination $destination -Force
        }
        foreach ($obsoleteItem in @('src/runtime/project-order.ps1', 'src/codex/new-session-button.ps1')) {
            $obsoletePath = Join-Path $runtimeRoot $obsoleteItem
            if (Test-Path -LiteralPath $obsoletePath) {
                Remove-Item -LiteralPath $obsoletePath -Force
            }
        }

        return $runtimeRoot
    } catch {
        if (-not $commitStarted) {
            throw "Codex Plus runtime staging/validation failed; existing runtime was kept. $($_.Exception.Message)"
        }
        throw
    } finally {
        if (Test-Path -LiteralPath $stageRoot) {
            Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function New-CodexPlusLauncherScriptContent {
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
replyLanguage = ""
For argumentIndex = 1 To WScript.Arguments.Count - 1
    argumentValue = LCase(WScript.Arguments(argumentIndex))
    If Left(argumentValue, 15) = "reply-language=" Then
        candidateLanguage = Mid(argumentValue, 16)
        If candidateLanguage = "hebrew" Or candidateLanguage = "off" Then
            replyLanguage = candidateLanguage
        End If
    End If
Next
noUpdate = False
For argumentIndex = 1 To WScript.Arguments.Count - 1
    argumentValue = LCase(WScript.Arguments(argumentIndex))
    If argumentValue = "--no-update" Or argumentValue = "-noupdate" Or argumentValue = "/noupdate" Then
        noUpdate = True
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
command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File " & Chr(34) & "$escapedPatchScriptPath" & Chr(34) & " -Launch"
launchSplashCommand = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Chr(34) & "$escapedPatchScriptPath" & Chr(34) & " -ShowLaunchSplash"
If preferredPort > 0 Then
    command = command & " -PreferredPort " & CStr(preferredPort)
    launchSplashCommand = launchSplashCommand & " -PreferredPort " & CStr(preferredPort)
End If
If instanceKey <> "" Then
    command = command & " -LauncherKey " & Chr(34) & instanceKey & Chr(34)
    launchSplashCommand = launchSplashCommand & " -LauncherKey " & Chr(34) & instanceKey & Chr(34)
End If
If replyLanguage <> "" Then
    command = command & " -ReplyLanguage " & replyLanguage
    launchSplashCommand = launchSplashCommand & " -ReplyLanguage " & replyLanguage
End If
If noUpdate Or shell.Environment("Process")("CODEX_PLUS_NO_UPDATE") = "1" Then
    command = command & " -NoUpdate"
End If
shell.Run launchSplashCommand, 0, False
shell.Run command, 7, False
"@
}

function Install-CodexPlusLauncherScript {
    param([Parameter(Mandatory)][string]$PatchScriptPath)

    $launcherPath = Get-CodexPlusLauncherScriptPath
    $launcherDir = Split-Path -Parent $launcherPath
    if (-not (Test-Path -LiteralPath $launcherDir)) {
        New-Item -ItemType Directory -Force -Path $launcherDir | Out-Null
    }
    New-CodexPlusLauncherScriptContent -PatchScriptPath $PatchScriptPath |
        Set-Content -LiteralPath $launcherPath -Encoding ASCII
    return $launcherPath
}

function Get-CodexPlusPatchScriptPath {
    if ($script:CodexPlusPatchScriptPath) { return $script:CodexPlusPatchScriptPath }
    if ($PSCommandPath) { return $PSCommandPath }
    return (Join-Path (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))) 'patch.ps1')
}
