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
function Remove-ManagerInstance { param($Key, [switch]$StopProcesses) $script:removed++; $script:stopProcesses = [bool]$StopProcesses }
function Write-ManagerLog { param($Event, $Fields) $script:events += [string]$Event; $script:lastAction = $Fields.action }
function Add-ProcessToManagerJob {}
function Test-CodexProcessHasVisibleWindow { $false }
function Get-ManagerProcessDiagnostics { @() }
function Get-ManagerProcessTreeDiagnostics { @() }
function Get-CodexDevToolsTargets { @() }
function Get-ManagerCdpDiagnostics { @{} }
$instance = @{ Key='shared'; Port=1; HasSeenWindow=$true; HasSeenTarget=$true; SeenProcessIds=@{}; VisibleWindowObservationCount=2; LastVisibleWindowObservationAt=[DateTime]::MinValue; StartupDeadline=[DateTime]::UtcNow.AddMinutes(-5) }
$script:visible = $false
$script:minimized = $true
$script:events = @()
$script:removed = 0
$script:stopProcesses = $false
Test-ManagerInstanceClosed $instance
if ($script:lastAction -ne 'keep-minimized-window') { throw 'Previously visible shared window with empty CDP targets must survive minimization.' }
Resolve-ManagerOrphanProcesses -Instance $instance -CdpSnapshot @{} -Reason test
if ($script:removed -or $script:events -contains 'orphan-cleanup-started') { throw 'Minimized windows must bypass orphan cleanup.' }
$script:minimized = $false
Resolve-ManagerOrphanProcesses -Instance $instance -CdpSnapshot @{} -Reason test
if ($script:removed -ne 1 -or -not $script:stopProcesses) { throw 'Orphaned processes should be cleaned automatically with the instance-scoped stop switch.' }
if ($script:events -notcontains 'orphan-cleanup-started' -or $script:events -notcontains 'orphan-cleanup-complete') { throw 'Automatic orphan cleanup should log start and completion events.' }
function Get-CodexTopLevelWindowHandles { throw 'Native query failed' }
if (-not (Test-ManagerInstanceHasOpenWindow $instance)) { throw 'Native query failures must preserve processes.' }
Write-Host 'manager-minimized-window.tests.ps1 passed'
