$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$tokens = $null
$errors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'src/runtime/global-manager.ps1'), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw ($errors | Out-String) }
foreach ($name in @('Receive-ManagerTaskbarReport', 'Update-ManagerTaskbarReportedState')) {
    $definition = $ast.Find({ param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
    . ([scriptblock]::Create($definition.Extent.Text))
}
function Set-ManagerTaskbarNeedsInputState {
    param($Instance, [bool]$NeedsInput, [int]$NeedsInputCount)
    $Instance.NeedsInput = $NeedsInput
    $Instance.Count = $NeedsInputCount
}
function Assert($Condition, $Message) { if (-not $Condition) { throw $Message } }
$instance = @{ KnownTargetUrls=@{ first='app://-/index.html'; second='app://-/index.html' }; TaskbarTargetStates=@{} }
Assert (Receive-ManagerTaskbarReport $instance first ([pscustomobject]@{needs_input=$true;needs_input_count=1})) 'Valid report was rejected'
Assert $instance.NeedsInput 'Input report must turn the icon on'
[void](Receive-ManagerTaskbarReport $instance second ([pscustomobject]@{needs_input=$false;needs_input_count=0}))
Assert $instance.NeedsInput 'An idle second window must not clear a pending first window'
Assert (-not (Receive-ManagerTaskbarReport $instance unknown ([pscustomobject]@{needs_input=$true;needs_input_count=2}))) 'Unknown target accepted'
Assert (-not (Receive-ManagerTaskbarReport $instance first ([pscustomobject]@{needs_input=$false;needs_input_count=1}))) 'Contradictory report accepted'
Assert (-not (Receive-ManagerTaskbarReport $instance first ([pscustomobject]@{needs_input='false';needs_input_count=0}))) 'String boolean accepted'
Assert (-not (Receive-ManagerTaskbarReport $instance first ([pscustomobject]@{needs_input=$true;needs_input_count=-1}))) 'Negative count accepted'
Assert $instance.NeedsInput 'Invalid reports changed the cached state'
[void](Receive-ManagerTaskbarReport $instance first ([pscustomobject]@{needs_input=$false;needs_input_count=0}))
Assert (-not $instance.NeedsInput) 'Resolving the last request must clear the icon'
[void](Receive-ManagerTaskbarReport $instance second ([pscustomobject]@{needs_input=$true;needs_input_count=2}))
$instance.TaskbarTargetStates.Remove('second')
Update-ManagerTaskbarReportedState $instance
Assert (-not $instance.NeedsInput) 'Removing a closed target must clear its pending state'
Write-Output 'Taskbar report validation, aggregation and clearing passed.'

. (Join-Path $repoRoot 'patch.ps1') -SkipMain
$icon = Get-CodexPlusAgentTaskbarIconHandle -AgentSeed 'invalid-owner-regression' -BaseIconHandle ([IntPtr]1) -NeedsInput -NoAgentAccent -OverlayOnly
Assert ($icon -ne [IntPtr]::Zero) 'A stale HICON must recover using the packaged base icon'
$bitmap = [Drawing.Icon]::FromHandle($icon).ToBitmap()
try {
    $bluePixels = 0
    for ($y=0; $y -lt [int]($bitmap.Height/2); $y++) {
        for ($x=0; $x -lt [int]($bitmap.Width/2); $x++) {
            $pixel = $bitmap.GetPixel($x,$y)
            if ($pixel.B -gt $pixel.R + 60 -and $pixel.A -gt 128) { $bluePixels++ }
        }
    }
    Assert ($bluePixels -gt 10) 'The separate native overlay must contain a visible blue question badge'
} finally { $bitmap.Dispose() }
Write-Output 'Stale native icon recovery and badge pixel checks passed.'

foreach ($size in @(16,24,32,48,64)) {
    $sizedIcon = Get-CodexPlusAgentTaskbarIconHandle -AgentSeed 'dpi-regression' -NeedsInput -NoAgentAccent -IconSize $size
    $nativeSize = [Drawing.Icon]::FromHandle($sizedIcon).Size
    Assert ($nativeSize.Width -eq $size -and $nativeSize.Height -eq $size) "Incorrect raster size for $size px taskbar icon"
    $again = Get-CodexPlusAgentTaskbarIconHandle -AgentSeed 'dpi-regression' -NeedsInput -NoAgentAccent -IconSize $size
    Assert ($sizedIcon -eq $again) 'Icon cache must be stable within a DPI/size variant'
}
Write-Output 'Separate native icon sizes and size-aware cache checks passed.'
