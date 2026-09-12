$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'patch.ps1') -SkipMain

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

$oldLocalAppData = $env:LOCALAPPDATA
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('codex-plus-agent-language-' + [guid]::NewGuid().ToString('N'))
try {
    $env:LOCALAPPDATA = $testRoot
    $configPath = Set-CodexPlusAgentLanguageConfig -Enabled $true
    $enabled = @(Get-Content -LiteralPath $configPath -Raw) -join ''
    Assert-True ($enabled -match 'developer_instructions') 'Enabled agent language should write developer_instructions.'
    Assert-True ($enabled -match '[\u0590-\u05ff]') 'Enabled agent language should preserve the Hebrew instruction.'

    Set-CodexPlusAgentLanguageConfig -Enabled $false | Out-Null
    $disabled = @(Get-Content -LiteralPath $configPath -Raw) -join ''
    Assert-True (-not $disabled.Contains('developer_instructions')) 'Disabled agent language should remove the managed instruction.'

    Assert-True (Resolve-CodexPlusAgentLanguageEnabled -Requested '' -State $null) 'Agent language should default to on without state.'
    Assert-True (-not (Resolve-CodexPlusAgentLanguageEnabled -Requested 'off' -State $null)) 'The off launch flag should disable agent language.'
    Assert-True (Resolve-CodexPlusAgentLanguageEnabled -Requested 'on' -State ([pscustomobject]@{HebrewReplyEnabled = $false})) 'The on launch flag should override saved state.'
    Assert-True (-not (Get-CodexPlusAgentLanguageEnabled -State ([pscustomobject]@{AgentLanguageEnabled = $false}))) 'Legacy saved state should remain readable.'

    $launcher = New-CodexRtlLauncherScriptContent -PatchScriptPath 'C:\Codex Plus\patch.ps1'
    Assert-True ($launcher.Contains('candidateReply = "off"')) 'The launcher should accept a Hebrew reply override argument.'
    Assert-True ($launcher.Contains('hebrew-reply=')) 'The launcher should recognize the Hebrew reply override argument.'
    Assert-True ($launcher.Contains('-HebrewReply')) 'The launcher should forward the Hebrew reply override to PowerShell.'

    $installer = Get-Content -Raw (Join-Path $repoRoot 'install.ps1')
    Assert-True ($installer.Contains("'src/runtime/agent-language.ps1'")) 'The online installer should stage the agent-language module.'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppData
    if (Test-Path -LiteralPath $testRoot) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force
    }
}

Write-Host 'agent-language.tests.ps1 passed'
