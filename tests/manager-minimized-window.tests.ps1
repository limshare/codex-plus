$ErrorActionPreference = 'Stop'
$source = Get-Content -Raw (Join-Path $PSScriptRoot '../src/runtime/global-manager.ps1')
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseInput($source, [ref]$null, [ref]$parseErrors)
if ($parseErrors.Count) { throw $parseErrors }
foreach ($name in @('Test-ManagerInstanceHasOpenWindow', 'Resolve-ManagerOrphanProcesses', 'Test-ManagerInstanceClosed')) {
    $node = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true)
    Invoke-Expression $node.Extent.Text
}
function Get-ManagerMatchingProcesses { @([pscustomobject]@{ ProcessId = 12345 }) }
function Get-CodexVisibleWindowHandles { if ($script:visible) { 101 } }
function Get-CodexTopLevelWindowHandles { 101 }
function Test-CodexNativeWindowMinimized { $script:minimized }
function Invoke-ManagerOrphanProcessPrompt { $script:prompts++; $script:minimized = $script:minimizeDuringPrompt; @{ decision = 'kill'; prompt_id = 'test' } }
function Remove-ManagerInstance { $script:removed++ }
function Write-ManagerLog { param($Event, $Fields) $script:lastAction = $Fields.action }
function Add-ProcessToManagerJob {}
function Test-CodexProcessHasVisibleWindow { $false }
function Get-ManagerProcessDiagnostics { @() }
function Get-ManagerProcessTreeDiagnostics { @() }
function Get-CodexDevToolsTargets { @() }
function Get-ManagerCdpDiagnostics { @{} }
$instance = @{ Key='shared'; Port=1; HasSeenWindow=$true; HasSeenTarget=$true; SeenProcessIds=@{}; VisibleWindowObservationCount=2; LastVisibleWindowObservationAt=[DateTime]::MinValue; StartupDeadline=[DateTime]::UtcNow.AddMinutes(-5) }
$script:visible = $false
$script:minimized = $true
$script:prompts = 0
$script:removed = 0
Test-ManagerInstanceClosed $instance
if ($script:lastAction -ne 'keep-minimized-window') { throw 'Previously visible shared window with empty CDP targets must survive minimization.' }
Resolve-ManagerOrphanProcesses -Instance $instance -CdpSnapshot @{} -Reason test
if ($script:prompts -or $script:removed) { throw 'Minimized windows must bypass orphan prompts and cleanup.' }
$script:minimized = $false
$script:minimizeDuringPrompt = $true
Resolve-ManagerOrphanProcesses -Instance $instance -CdpSnapshot @{} -Reason test
if ($script:prompts -ne 1 -or $script:removed) { throw 'A window minimized during confirmation must survive even a Yes response.' }
$script:minimized = $false
$script:minimizeDuringPrompt = $false
Resolve-ManagerOrphanProcesses -Instance $instance -CdpSnapshot @{} -Reason test
if ($script:removed -ne 1) { throw 'Confirmed processes with no open windows should still be eligible for cleanup.' }
function Get-CodexTopLevelWindowHandles { throw 'Native query failed' }
if (-not (Test-ManagerInstanceHasOpenWindow $instance)) { throw 'Native query failures must preserve processes.' }
Write-Host 'manager-minimized-window.tests.ps1 passed'
