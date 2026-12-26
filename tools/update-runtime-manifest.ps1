param([string]$OutputPath = '')

$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($OutputPath)) { $OutputPath = Join-Path $repoRoot 'runtime-manifest.json' }
. (Join-Path $repoRoot 'src\codex\rtl-payload.ps1')
$runtimeVersion = Get-CodexPlusRtlPayloadVersion
$files = @(
    'patch.ps1', 'src/runtime/ChatGPT Codex Plus Manager.exe', 'src/runtime/assets/codex-plus.ico',
    'src/runtime/assets/codex-plus-needs-input.png',
    'src/runtime/assets/codex-plus-working.png',
    'src/runtime/assets/codex-plus-working-gear.png',
    'src/runtime/dashboard-server.ps1', 'src/runtime/dashboard/index.html', 'src/runtime/global-manager.ps1',
    'src/runtime/update-recovery.ps1',
    'src/shared/logging.ps1', 'src/shared/prompting.ps1', 'src/shared/asar.ps1', 'src/codex/rtl-shared.ps1',
    'src/codex/detection.ps1', 'src/codex/new-chat-button.ps1', 'src/codex/new-window-button.ps1',
    'src/codex/rtl-payload.ps1', 'src/codex/rtl-payload-Plan.ps1', 'src/codex/payload-bundle.ps1',
    'src/codex/activity-onboarding-hider.ps1', 'src/codex/open-elsewhere-hider.ps1', 'src/codex/context-badge.ps1', 'src/codex/split-model-effort-selector.ps1',
    'src/codex/project-selector-guard.ps1', 'src/codex/sidebar-paging.ps1', 'src/codex/auto-continue.ps1',
    'src/runtime/state.ps1', 'src/runtime/agent-language.ps1', 'src/runtime/files.ps1', 'src/runtime/launch.ps1',
    'src/runtime/patching.ps1', 'src/runtime/updater.ps1', 'src/ui/menu.ps1'
)
$algorithm = [Security.Cryptography.SHA256]::Create()
try {
    $entries = foreach ($relative in $files) {
        $source = Join-Path $repoRoot ($relative.Replace('/', '\'))
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Manifest source file not found: $source" }
        $hash = ([BitConverter]::ToString($algorithm.ComputeHash([IO.File]::ReadAllBytes($source)))).Replace('-', '').ToLowerInvariant()
        $target = if ($relative -eq 'src/runtime/ChatGPT Codex Plus Manager.exe') {
            "src/runtime/manager-host/$runtimeVersion/ChatGPT Codex Plus Manager.exe"
        } else { $relative }
        [ordered]@{ path = $relative; target = $target; size = (Get-Item -LiteralPath $source).Length; sha256 = $hash }
    }
} finally { $algorithm.Dispose() }
[ordered]@{ schema = 1; runtime = 'codex-plus'; files = @($entries) } |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $OutputPath -Encoding UTF8
Write-Output $OutputPath
