function Get-CodexPlusDefaultPort {
    18317
}

function Get-CodexLaunchSplashIcon {
    try {
        Add-Type -AssemblyName System.Drawing

        $installInfo = Get-CodexInstallInfo
        $iconLocation = Get-CodexIconLocation -InstallInfo $installInfo
        if ([string]::IsNullOrWhiteSpace($iconLocation)) {
            return $null
        }

        $iconPath = $iconLocation
        $iconIndex = 0
        if ($iconLocation -match '^(.*),\s*(-?\d+)$') {
            $iconPath = $matches[1]
            $iconIndex = [int]$matches[2]
        }
        $iconPath = $iconPath.Trim().Trim('"')
        if (-not (Test-Path -LiteralPath $iconPath)) {
            return $null
        }

        if ([System.IO.Path]::GetExtension($iconPath).Equals('.ico', [System.StringComparison]::OrdinalIgnoreCase)) {
            $stream = [System.IO.File]::OpenRead($iconPath)
            try {
                return [System.Drawing.Icon]::new($stream)
            } finally {
                $stream.Close()
            }
        }

        if ($iconIndex -eq 0) {
            $associatedIcon = [System.Drawing.Icon]::ExtractAssociatedIcon($iconPath)
            if ($associatedIcon) {
                return $associatedIcon
            }
        }

        return [System.Drawing.Icon]::ExtractAssociatedIcon($iconPath)
    } catch {
        return $null
    }
}

function Get-CodexLaunchSplashIconSource {
    try {
        Add-Type -AssemblyName PresentationCore
        Add-Type -AssemblyName PresentationFramework
        Add-Type -AssemblyName WindowsBase
    } catch {
        return $null
    }

    $icon = Get-CodexLaunchSplashIcon
    if (-not $icon) {
        return $null
    }

    try {
        $bitmapSource = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon(
            $icon.Handle,
            [System.Windows.Int32Rect]::Empty,
            [System.Windows.Media.Imaging.BitmapSizeOptions]::FromWidthAndHeight(36, 36)
        )
        $formattedBitmap = [System.Windows.Media.Imaging.FormatConvertedBitmap]::new()
        $formattedBitmap.BeginInit()
        $formattedBitmap.Source = $bitmapSource
        $formattedBitmap.DestinationFormat = [System.Windows.Media.PixelFormats]::Bgra32
        $formattedBitmap.EndInit()

        $width = $formattedBitmap.PixelWidth
        $height = $formattedBitmap.PixelHeight
        $stride = $width * 4
        $pixels = New-Object byte[] ($stride * $height)
        $formattedBitmap.CopyPixels($pixels, $stride, 0)

        for ($i = 0; $i -lt $pixels.Length; $i += 4) {
            $alpha = $pixels[$i + 3]
            if ($alpha -gt 0) {
                $pixels[$i] = 255
                $pixels[$i + 1] = 255
                $pixels[$i + 2] = 255
            }
        }

        $whiteBitmap = [System.Windows.Media.Imaging.BitmapSource]::Create(
            $width,
            $height,
            $formattedBitmap.DpiX,
            $formattedBitmap.DpiY,
            [System.Windows.Media.PixelFormats]::Bgra32,
            $null,
            $pixels,
            $stride
        )
        $whiteBitmap.Freeze()
        return $whiteBitmap
    } catch {
        return $null
    } finally {
        $icon.Dispose()
    }
}

function Show-CodexLaunchSplash {
    param(
        [AllowEmptyString()][string]$LauncherKey,
        [int]$PreferredPort = 0,
        [int]$TimeoutSeconds = 20
    )

    try {
        Add-Type -AssemblyName PresentationCore
        Add-Type -AssemblyName PresentationFramework
        Add-Type -AssemblyName WindowsBase
    } catch {
        return $false
    }

    $window = [System.Windows.Window]::new()
    $window.Title = 'Codex Plus'
    $window.WindowStyle = [System.Windows.WindowStyle]::None
    $window.ResizeMode = [System.Windows.ResizeMode]::NoResize
    $window.AllowsTransparency = $true
    $window.Background = [System.Windows.Media.Brushes]::Transparent
    $window.ShowInTaskbar = $false
    $window.Topmost = $true
    $window.SizeToContent = [System.Windows.SizeToContent]::WidthAndHeight
    $window.WindowStartupLocation = [System.Windows.WindowStartupLocation]::CenterScreen
    $window.ShowActivated = $true

    $stack = [System.Windows.Controls.StackPanel]::new()
    $stack.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $stack.Margin = [System.Windows.Thickness]::new(20, 18, 20, 18)
    $stack.SnapsToDevicePixels = $true

    $image = [System.Windows.Controls.Image]::new()
    $image.Width = 36
    $image.Height = 36
    $image.Margin = [System.Windows.Thickness]::new(0, 0, 12, 0)
    $image.Source = Get-CodexLaunchSplashIconSource

    $rotation = [System.Windows.Media.RotateTransform]::new()
    $image.RenderTransformOrigin = [System.Windows.Point]::new(0.5, 0.5)
    $image.RenderTransform = $rotation
    $spin = [System.Windows.Media.Animation.DoubleAnimation]::new(0, 360, [System.Windows.Duration]::new([TimeSpan]::FromSeconds(1.2)))
    $spin.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
    $rotation.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $spin)

    $text = [System.Windows.Controls.TextBlock]::new()
    $text.Text = 'Plus'
    $text.FontFamily = [System.Windows.Media.FontFamily]::new('Segoe UI Semibold')
    $text.FontSize = 28
    $text.FontWeight = [System.Windows.FontWeights]::SemiBold
    $text.Foreground = [System.Windows.Media.Brushes]::White
    $text.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $text.TextOptions_TextFormattingMode = [System.Windows.Media.TextFormattingMode]::Display
    $text.TextOptions_TextRenderingMode = [System.Windows.Media.TextRenderingMode]::ClearType

    $stack.Children.Add($image) | Out-Null
    $stack.Children.Add($text) | Out-Null
    $window.Content = $stack
    $window.Show()
    $window.Activate() | Out-Null

    $dispatcherFrame = [System.Windows.Threading.DispatcherFrame]::new()
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    while ($window.IsVisible -and ([DateTime]::UtcNow -lt $deadline)) {
        [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke(
            [System.Windows.Threading.DispatcherPriority]::Background,
            [action]{}
        )

        $injectionReady = $false
        try {
            $state = Read-CodexPlusState
            $statePreferredPort = if ($state -and $state.Port) { [int]$state.Port } else { 0 }
            $port = if ($PreferredPort -gt 0) {
                $PreferredPort
            } else {
                Get-CodexPlusLaunchPort -PreferredPort $statePreferredPort -LauncherKey $LauncherKey
            }
            if ($port -gt 0) {
                $injectionReady = Wait-CodexPlusManagerInstanceInjection -LauncherKey $LauncherKey -Port $port -TimeoutMilliseconds 250
            }
        } catch {
        }

        if ($injectionReady) {
            break
        }

        Start-Sleep -Milliseconds 150
    }

    try {
        $window.Close()
    } catch {
    }

    return $injectionReady
}

function Test-TcpPortAvailable {
    param([Parameter(Mandatory)][int]$Port)

    $listener = $null
    try {
        $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Parse('127.0.0.1'), $Port)
        $listener.Start()
        return $true
    } catch {
        return $false
    } finally {
        if ($listener) { $listener.Stop() }
    }
}

function Get-CodexPlusAvailablePort {
    param([int]$StartPort = 0)

    $start = if ($StartPort -gt 0) { $StartPort } else { Get-CodexPlusDefaultPort }
    for ($port = $start; $port -lt ($start + 50); $port++) {
        if (Test-TcpPortAvailable -Port $port) { return $port }
    }
    return $start
}

function New-CodexPlusLaunchArguments {
    param(
        [Parameter(Mandatory)][int]$Port,
        [AllowEmptyString()][string]$LauncherKey,
        [int]$DashboardProcessId,
        [int]$WindowTitleOrdinal = 0,
        [AllowEmptyString()][string]$UserDataDirectory
    )

    $args = @(
        "--remote-debugging-port=$Port",
        '--remote-debugging-address=127.0.0.1'
    )
    $userDataDir = if ([string]::IsNullOrWhiteSpace($UserDataDirectory)) {
        Get-CodexPlusUserDataDirectory -LauncherKey $LauncherKey
    } else {
        $UserDataDirectory
    }
    if ($userDataDir) {
        $args += "--user-data-dir=$userDataDir"
    }
    if ($WindowTitleOrdinal -gt 0) {
        $args += "--codex-plus-window-title-ordinal=$WindowTitleOrdinal"
    }
    return $args
}

function Join-CodexPlusProcessArguments {
    param([string[]]$Arguments)

    $quoted = @()
    foreach ($argument in @($Arguments)) {
        if ($argument -match '[\s"]') {
            $quoted += ('"{0}"' -f $argument.Replace('"', '\"'))
        } else {
            $quoted += $argument
        }
    }
    return ($quoted -join ' ')
}

function Get-CodexPlusAppUserModelIdForExecutable {
    param([AllowEmptyString()][string]$AppExe)

    if ([string]::IsNullOrWhiteSpace($AppExe)) { return $null }
    try {
        $installInfo = Get-CodexInstallInfo
        if ($installInfo.AppExe -and
            ([System.IO.Path]::GetFullPath($installInfo.AppExe) -ieq [System.IO.Path]::GetFullPath($AppExe))) {
            return [string]$installInfo.AppUserModelId
        }
    } catch {
    }
    return $null
}

function Invoke-CodexPlusAppxActivation {
    param(
        [Parameter(Mandatory)][string]$AppUserModelId,
        [string[]]$Arguments = @()
    )

    if (-not ('CodexPlusApplicationActivation' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public enum CodexPlusActivateOptions {
    None = 0,
    DesignMode = 1,
    NoErrorUI = 2,
    NoSplashScreen = 4
}

[ComImport]
[Guid("2e941141-7f97-4756-ba1d-9decde894a3d")]
[InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface CodexPlusIApplicationActivationManager {
    int ActivateApplication(
        [MarshalAs(UnmanagedType.LPWStr)] string appUserModelId,
        [MarshalAs(UnmanagedType.LPWStr)] string arguments,
        CodexPlusActivateOptions options,
        out uint processId);
}

[ComImport]
[Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C")]
public class CodexPlusApplicationActivationManager {
}

public static class CodexPlusApplicationActivation {
    public static uint Activate(string appUserModelId, string arguments) {
        var manager = (CodexPlusIApplicationActivationManager)new CodexPlusApplicationActivationManager();
        try {
            uint processId;
            int result = manager.ActivateApplication(
                appUserModelId,
                arguments ?? string.Empty,
                CodexPlusActivateOptions.NoSplashScreen,
                out processId);
            if (result < 0) Marshal.ThrowExceptionForHR(result);
            return processId;
        } finally {
            Marshal.FinalReleaseComObject(manager);
        }
    }
}
'@ -ErrorAction Stop
    }

    $argumentString = Join-CodexPlusProcessArguments -Arguments $Arguments
    return [int][CodexPlusApplicationActivation]::Activate($AppUserModelId, $argumentString)
}

function Start-CodexPlusApplication {
    param(
        [Parameter(Mandatory)][string]$AppExe,
        [string[]]$Arguments = @(),
        [string]$WorkingDirectory
    )

    $appUserModelId = Get-CodexPlusAppUserModelIdForExecutable -AppExe $AppExe
    if ($appUserModelId) {
        $argumentString = Join-CodexPlusProcessArguments -Arguments $Arguments
        try {
            $processId = Invoke-CodexPlusAppxActivation -AppUserModelId $appUserModelId -Arguments $Arguments
            if (Get-Command -Name Write-CodexPlusManagerClientLog -CommandType Function -ErrorAction SilentlyContinue) {
                Write-CodexPlusManagerClientLog -Event 'appx-activation-succeeded' -Fields @{
                    app_user_model_id=$appUserModelId
                    app_exe=$AppExe
                    arguments=$argumentString
                    process_id=$processId
                }
            } elseif (Get-Command -Name Write-LogToFile -CommandType Function -ErrorAction SilentlyContinue) {
                Write-LogToFile 'INFO' ("appx-activation-succeeded; app_user_model_id=$appUserModelId; process_id=$processId")
            }
            if ($processId -gt 0) {
                return Get-Process -Id $processId -ErrorAction SilentlyContinue
            }
            return $null
        } catch {
            $message = $_.Exception.Message
            if (Get-Command -Name Write-CodexPlusManagerClientLog -CommandType Function -ErrorAction SilentlyContinue) {
                Write-CodexPlusManagerClientLog -Event 'appx-activation-failed' -Fields @{
                    app_user_model_id=$appUserModelId
                    app_exe=$AppExe
                    arguments=$argumentString
                    error=$message
                }
            } elseif (Get-Command -Name Write-LogToFile -CommandType Function -ErrorAction SilentlyContinue) {
                Write-LogToFile 'ERROR' ("appx-activation-failed; app_user_model_id=$appUserModelId; error=$message")
            }
            throw
        }
    }

    if (-not $WorkingDirectory) {
        $WorkingDirectory = Split-Path -Parent $AppExe
    }
    if (@($Arguments).Count -gt 0) {
        Start-Process `
            -FilePath $AppExe `
            -ArgumentList $Arguments `
            -WorkingDirectory $WorkingDirectory `
            -WindowStyle Normal `
            -PassThru `
            -ErrorAction Stop
    } else {
        Start-Process -FilePath $AppExe -WorkingDirectory $WorkingDirectory
    }
}

function Test-CodexProcessHasRtlDebugPort {
    param(
        [Parameter(Mandatory)]$Process,
        [Parameter(Mandatory)][int]$Port
    )

    return [bool]($Process.CommandLine -match [regex]::Escape("--remote-debugging-port=$Port") -and
        $Process.CommandLine -match [regex]::Escape('--remote-debugging-address=127.0.0.1'))
}

function Get-CodexProcessRtlDebugPort {
    param([Parameter(Mandatory)]$Process)

    $match = [regex]::Match([string]$Process.CommandLine, '--remote-debugging-port=(\d+)')
    if ($match.Success) {
        return [int]$match.Groups[1].Value
    }
    return 0
}

function Test-CodexProcessIsBrowserProcess {
    param([Parameter(Mandatory)]$Process)

    return -not ([string]$Process.CommandLine -match '(^|\s)--type=')
}

function Normalize-CodexPlusMatchPath {
    param([AllowEmptyString()][string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    $normalized = $Path.Trim().Trim('"').Replace('\\', '\')
    try {
        return [System.IO.Path]::GetFullPath($normalized).TrimEnd('\').ToLowerInvariant()
    } catch {
        return $normalized.TrimEnd('\').ToLowerInvariant()
    }
}

function Get-CodexProcessUserDataDirectory {
    param([Parameter(Mandatory)]$Process)

    $commandLine = [string]$Process.CommandLine
    $match = [regex]::Match($commandLine, '(?:"--user-data-dir=([^"]+)"|--user-data-dir=(?:"([^"]+)"|([^\s]+)))')
    if (-not $match.Success) { return '' }
    $value = if ($match.Groups[1].Success) {
        $match.Groups[1].Value
    } elseif ($match.Groups[2].Success) {
        $match.Groups[2].Value
    } else {
        $match.Groups[3].Value
    }
    return (Normalize-CodexPlusMatchPath -Path $value)
}

function Get-CodexProcessWindowTitleOrdinal {
    param([Parameter(Mandatory)]$Process)

    $match = [regex]::Match([string]$Process.CommandLine, '--codex-plus-window-title-ordinal=(\d+)')
    if ($match.Success) {
        return [int]$match.Groups[1].Value
    }
    return 0
}

function Test-CodexProcessIsCodexPlusManaged {
    param([Parameter(Mandatory)]$Process)

    $profileRoot = Normalize-CodexPlusMatchPath -Path (Join-Path (Get-CodexPlusStateRoot) 'profile')
    $processUserDataDir = Get-CodexProcessUserDataDirectory -Process $Process
    if (-not $profileRoot -or -not $processUserDataDir) {
        return $false
    }

    return ($processUserDataDir -eq $profileRoot -or $processUserDataDir.StartsWith("$profileRoot\", [System.StringComparison]::OrdinalIgnoreCase))
}

function Get-CodexNextWindowTitleOrdinal {
    param([int[]]$ReservedOrdinals = @())

    $managedBrowserProcesses = @(
        Get-CodexDesktopProcesses | Where-Object {
            (Test-CodexProcessIsBrowserProcess -Process $_) -and
            (Test-CodexProcessIsCodexPlusManaged -Process $_)
        }
    )
    $maxOrdinal = 0
    foreach ($reserved in @($ReservedOrdinals)) {
        $maxOrdinal = [Math]::Max($maxOrdinal, [int]$reserved)
    }
    if ($script:CodexPlusWindowTitleOrdinals) {
        foreach ($ord in @($script:CodexPlusWindowTitleOrdinals.Values)) {
            $maxOrdinal = [Math]::Max($maxOrdinal, [int]$ord)
        }
    }

    foreach ($process in $managedBrowserProcesses) {
        $windowHandles = @()
        try {
            # Inspect all top-level windows, including hidden/minimized ones.
            # The next ordinal is monotonic and must not be recovered from
            # the lowest currently unused number after a window closes.
            $windowHandles = @(Get-CodexTopLevelWindowHandles -ProcessId $process.ProcessId)
            foreach ($windowHandle in $windowHandles) {
                $windowTitle = Get-CodexNativeWindowTitle -WindowHandle $windowHandle
                $titleMatch = [regex]::Match([string]$windowTitle, '^(\d+)\..+$')
                if ($titleMatch.Success) {
                    $windowOrdinal = [int]$titleMatch.Groups[1].Value
                    if ($windowOrdinal -gt 0) {
                        $maxOrdinal = [Math]::Max($maxOrdinal, $windowOrdinal)
                    }
                }
            }
        } catch {
        }

        if ($windowHandles.Count -eq 0) {
            $ordinal = Get-CodexProcessWindowTitleOrdinal -Process $process
            if ($ordinal -gt 0) {
                $maxOrdinal = [Math]::Max($maxOrdinal, $ordinal)
            }
        }
    }

    return [Math]::Max(1, $maxOrdinal + 1)
}

function Get-CodexWindowTitleOrdinal {
    param(
        [Parameter(Mandatory)]$Process,
        [Parameter(Mandatory)][IntPtr]$WindowHandle,
        [Parameter(Mandatory)][IntPtr]$PrimaryWindowHandle,
        [int]$ProcessOrdinal = 0
    )

    if (-not $script:CodexPlusWindowTitleOrdinals) {
        $script:CodexPlusWindowTitleOrdinals = @{}
    }
    if (-not $script:CodexPlusWindowOrdinalCandidates) {
        $script:CodexPlusWindowOrdinalCandidates = @{}
    }

    $handleKey = '{0}:{1}' -f $Process.ProcessId, [int64]$WindowHandle
    if ($script:CodexPlusWindowTitleOrdinals.ContainsKey($handleKey)) {
        return [int]$script:CodexPlusWindowTitleOrdinals[$handleKey]
    }

    $reservedOrdinals = @($script:CodexPlusWindowTitleOrdinals.Values | ForEach-Object { [int]$_ })

    if ($WindowHandle -ne [IntPtr]::Zero) {
        if ($WindowHandle -eq $PrimaryWindowHandle -and $ProcessOrdinal -gt 0 -and $ProcessOrdinal -notin $reservedOrdinals) {
            $script:CodexPlusWindowTitleOrdinals[$handleKey] = [int]$ProcessOrdinal
            return [int]$ProcessOrdinal
        }

        try {
            $existingTitle = Get-CodexNativeWindowTitle -WindowHandle $WindowHandle
            $titleMatch = [regex]::Match([string]$existingTitle, '^(\d+)\..+$')
            if ($titleMatch.Success) {
                $existingOrdinal = [int]$titleMatch.Groups[1].Value
                if ($existingOrdinal -gt 0 -and $existingOrdinal -notin $reservedOrdinals) {
                    $script:CodexPlusWindowTitleOrdinals[$handleKey] = [int]$existingOrdinal
                    return [int]$existingOrdinal
                }
            }
        } catch {
        }
    }

    $ordinal = if ($WindowHandle -eq $PrimaryWindowHandle -and $ProcessOrdinal -gt 0 -and $ProcessOrdinal -notin $reservedOrdinals) {
        $ProcessOrdinal
    } else {
        Get-CodexNextWindowTitleOrdinal -ReservedOrdinals $reservedOrdinals
    }

    $script:CodexPlusWindowTitleOrdinals[$handleKey] = [int]$ordinal
    return [int]$ordinal
}


function Format-CodexUsageWindowDetail {
    param(
        [Parameter(Mandatory)][double]$UsedPercent,
        [Parameter(Mandatory)][long]$ResetsAt,
        [int]$WindowMinutes = 10080,
        [DateTimeOffset]$Now = [DateTimeOffset]::UtcNow
    )

    $resetAt = [DateTimeOffset]::FromUnixTimeSeconds($ResetsAt)
    $effectiveWindowMinutes = if ($WindowMinutes -gt 0) { $WindowMinutes } else { 10080 }
    $windowStart = $resetAt.AddMinutes(-$effectiveWindowMinutes)
    $windowDuration = ($resetAt - $windowStart).TotalSeconds
    $elapsedSeconds = [Math]::Max(0, [Math]::Min($windowDuration, ($Now - $windowStart).TotalSeconds))
    # Round down so the percentage reaches 100 only once the reset time has arrived.
    $elapsedPercent = [Math]::Floor(($elapsedSeconds / $windowDuration) * 100)
    $remaining = $resetAt - $Now
    if ($remaining.TotalSeconds -le 0) {
        return ('{0}% used {1} resets now, {2}% passed' -f $UsedPercent.ToString('0.##', [Globalization.CultureInfo]::InvariantCulture), [char]0x00B7, $elapsedPercent)
    }

    if ($remaining.TotalDays -ge 1) {
        $value = [Math]::Max(1, [int][Math]::Round($remaining.TotalDays, 0, [MidpointRounding]::AwayFromZero))
        $unit = if ($value -eq 1) { 'day' } else { 'days' }
    } elseif ($remaining.TotalHours -ge 1) {
        $value = [Math]::Max(1, [int][Math]::Ceiling($remaining.TotalHours))
        $unit = if ($value -eq 1) { 'hour' } else { 'hours' }
    } else {
        $value = [Math]::Max(1, [int][Math]::Ceiling($remaining.TotalMinutes))
        $unit = if ($value -eq 1) { 'minute' } else { 'minutes' }
    }

    return ('{0}% used {1} resets in {2} {3}, {4}% passed' -f
        $UsedPercent.ToString('0.##', [Globalization.CultureInfo]::InvariantCulture),
        [char]0x00B7,
        $value,
        $unit,
        $elapsedPercent)
}

function Format-CodexUsageWindowTitle {
    param(
        [Parameter(Mandatory)][double]$UsedPercent,
        [Parameter(Mandatory)][long]$ResetsAt,
        [int]$WindowMinutes = 10080,
        [DateTimeOffset]$Now = [DateTimeOffset]::UtcNow
    )

    $detail = Format-CodexUsageWindowDetail -UsedPercent $UsedPercent -ResetsAt $ResetsAt -WindowMinutes $WindowMinutes -Now $Now
    return "Plus Codex - $detail"
}

function Format-CodexUsageWindowsTitle {
    param(
        $PrimaryWindow,
        $SecondaryWindow,
        [DateTimeOffset]$Now = [DateTimeOffset]::UtcNow
    )

    $windows = @(@($PrimaryWindow, $SecondaryWindow) | Where-Object {
        $_ -and $null -ne $_.used_percent -and $null -ne $_.resets_at
    })
    if ($windows.Count -eq 0) { return 'Plus Codex' }

    if ($windows.Count -eq 1) {
        $windowMinutes = if ($null -ne $windows[0].window_minutes) { [int]$windows[0].window_minutes } else { 10080 }
        return Format-CodexUsageWindowTitle -UsedPercent ([double]$windows[0].used_percent) -ResetsAt ([long]$windows[0].resets_at) -WindowMinutes $windowMinutes -Now $Now
    }

    $details = @($windows | Sort-Object @{ Expression = {
        if ($null -ne $_.window_minutes) { [int]$_.window_minutes } else { [int]::MaxValue }
    } } | ForEach-Object {
        $windowMinutes = if ($null -ne $_.window_minutes) { [int]$_.window_minutes } else { 10080 }
        $label = if ($windowMinutes -eq 300) {
            '5h'
        } elseif ($windowMinutes -eq 10080) {
            'Weekly'
        } else {
            "${windowMinutes}m"
        }
        $detail = Format-CodexUsageWindowDetail -UsedPercent ([double]$_.used_percent) -ResetsAt ([long]$_.resets_at) -WindowMinutes $windowMinutes -Now $Now
        "${label}: $detail"
    })
    return 'Plus Codex - ' + ($details -join ' | ')
}

$script:CodexPlusRateLimitTitleCache = $null
$script:CodexPlusUsageChangedPaths = @()
$script:CodexPlusPrematureAlerted = @{}
$script:CodexPlusAutoContinuationAttempted = @{}
$script:CodexPlusPrematurePending = [hashtable]::Synchronized(@{})
$script:CodexPlusAutoContinueAlerted = @{}
$script:CodexPlusAutoContinuePending = [hashtable]::Synchronized(@{})
$script:CodexPlusChangedSessionPaths = [hashtable]::Synchronized(@{})
# The UI composer/feedback guard is the active path. Keep the JSONL/session
# watchdog implementation below intact as a reusable future fallback, but do
# not read session files for premature-stop alerts until it is explicitly re-enabled.
$script:CodexPlusPrematureSessionMonitoringEnabled = $false

function Get-CodexSessionPromptPreview {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    try {
        foreach ($line in @(Get-Content -LiteralPath $Path -Encoding UTF8 -TotalCount 200 -ErrorAction Stop)) {
            try { $record = $line | ConvertFrom-Json -ErrorAction Stop } catch { continue }
            if ($record.type -ne 'response_item' -or
                $record.payload.type -ne 'message' -or
                $record.payload.role -ne 'user') { continue }

            $text = @($record.payload.content | ForEach-Object {
                if ($_.text) { [string]$_.text }
            }) -join "`n"
            if ([string]::IsNullOrWhiteSpace($text)) { continue }

            # Codex writes the recommended-plugin and runtime instruction
            # blocks as synthetic user messages before the user's request.
            # They are context, not a useful session name.
            if ($text -match '(?is)^\s*<recommended_plugins>') { continue }
            if ($text -match '(?is)^\s*<permissions instructions>') { continue }
            if ($text -match '(?is)^\s*<collaboration_mode>') { continue }
            if ($text -match '(?is)^\s*<apps_instructions>') { continue }
            if ($text -match '(?is)^\s*<plugins_instructions>') { continue }

            $preview = ($text -replace '\s+', ' ').Trim()
            if (-not $preview) { continue }
            if ($preview.Length -gt 160) {
                return $preview.Substring(0, 159).TrimEnd() + '…'
            }
            return $preview
        }
    } catch { }
    return ''
}

function Get-CodexSessionDisplayName {
    param(
        [Parameter(Mandatory)][string]$SessionId,
        [string]$Path = ''
    )

    if (-not $script:CodexPlusSessionDisplayNameCache) {
        $script:CodexPlusSessionDisplayNameCache = @{}
    }
    $indexPath = Join-Path $env:USERPROFILE '.codex\session_index.jsonl'
    $indexStamp = if (Test-Path -LiteralPath $indexPath -PathType Leaf) {
        try { (Get-Item -LiteralPath $indexPath -ErrorAction Stop).LastWriteTimeUtc.Ticks } catch { 0L }
    } else { 0L }
    $pathStamp = if ($Path -and (Test-Path -LiteralPath $Path -PathType Leaf)) {
        try { (Get-Item -LiteralPath $Path -ErrorAction Stop).LastWriteTimeUtc.Ticks } catch { 0L }
    } else { 0L }
    $cacheKey = '{0}|{1}' -f $SessionId, $Path
    $cached = $script:CodexPlusSessionDisplayNameCache[$cacheKey]
    if ($cached -and
        [int64]$cached.index_stamp -eq [int64]$indexStamp -and
        ([string]$cached.source -eq 'index' -or
            [int64]$cached.path_stamp -eq [int64]$pathStamp)) {
        return [string]$cached.name
    }

    $candidateIds = [Collections.Generic.List[string]]::new()
    if ($SessionId) { $candidateIds.Add($SessionId) }
    if ($Path) {
        $baseName = [System.IO.Path]::GetFileNameWithoutExtension($Path)
        $uuidPattern = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
        foreach ($match in [regex]::Matches($baseName, $uuidPattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
            if ($match.Value -and -not $candidateIds.Contains($match.Value)) {
                $candidateIds.Add($match.Value)
            }
        }
    }

    if (Test-Path -LiteralPath $indexPath -PathType Leaf) {
        $indexedName = ''
        foreach ($line in @(Get-Content -LiteralPath $indexPath -Encoding UTF8 -ErrorAction SilentlyContinue)) {
            try { $entry = $line | ConvertFrom-Json } catch { continue }
            if ($candidateIds -contains ([string]$entry.id) -and $entry.thread_name) {
                # Keep the last entry for a session in case Codex updates its
                # generated title after the watchdog first sees the file.
                $indexedName = [string]$entry.thread_name
            }
        }
        if ($indexedName) {
            $script:CodexPlusSessionDisplayNameCache[$cacheKey] = [pscustomobject]@{
                name = $indexedName
                index_stamp = $indexStamp
                path_stamp = $pathStamp
                source = 'index'
            }
            return $indexedName
        }
    }

    $promptPreview = if ($Path) { Get-CodexSessionPromptPreview -Path $Path } else { '' }
    $resolvedName = if ($promptPreview) { $promptPreview } else { $SessionId }
    $script:CodexPlusSessionDisplayNameCache[$cacheKey] = [pscustomobject]@{
        name = $resolvedName
        index_stamp = $indexStamp
        path_stamp = $pathStamp
        source = 'path'
    }
    return $resolvedName
}

function Get-CodexSessionIdFromPath {
    param([Parameter(Mandatory)][string]$Path)

    $baseName = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    $uuidPattern = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
    $pairedMatch = [regex]::Match($baseName, "(?<session>$uuidPattern)_$uuidPattern$", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if ($pairedMatch.Success) { return [string]$pairedMatch.Groups['session'].Value }
    $singleMatch = [regex]::Match($baseName, "(?<session>$uuidPattern)$", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if ($singleMatch.Success) { return [string]$singleMatch.Groups['session'].Value }
    return $baseName
}

function ConvertTo-CodexUtcDateTime {
    param($Value)

    if ($null -eq $Value) { return $null }
    try {
        # PowerShell 7's ConvertFrom-Json promotes ISO timestamps to DateTime
        # values. Preserve the UTC kind instead of converting that value to a
        # culture-formatted string and parsing it back in the user's locale.
        if ($Value -is [DateTimeOffset]) { return ([DateTimeOffset]$Value).UtcDateTime }
        if ($Value -is [DateTime]) {
            $date = [DateTime]$Value
            if ($date.Kind -eq [DateTimeKind]::Unspecified) {
                return [DateTime]::SpecifyKind($date, [DateTimeKind]::Utc)
            }
            return $date.ToUniversalTime()
        }

        $text = [string]$Value
        if ([string]::IsNullOrWhiteSpace($text)) { return $null }
        $styles = [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal
        $parsedOffset = [DateTimeOffset]::MinValue
        if ([DateTimeOffset]::TryParse($text, [Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$parsedOffset)) {
            return $parsedOffset.UtcDateTime
        }
        $parsedDate = [DateTime]::MinValue
        if ([DateTime]::TryParse($text, [Globalization.CultureInfo]::CurrentCulture, $styles, [ref]$parsedDate)) {
            return $parsedDate.ToUniversalTime()
        }
    } catch {
    }
    return $null
}

function Test-CodexTerminalPayload {
    param([Parameter(Mandatory)]$Payload)
    if ($Payload.type -in @('task_complete', 'turn_aborted')) { return $true }
    return (
        $Payload.type -eq 'item_completed' -and
        $Payload.item -and
        $Payload.item.type -eq 'AgentMessage' -and
        $Payload.item.phase -eq 'final_answer'
    )
}

function Get-CodexSessionDiagnostic {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $file = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if (-not $file) { return $null }
    $sessionId = Get-CodexSessionIdFromPath -Path $file.FullName
    $cwd = ''
    $turnId = ''
    $last = $null
    $lineNumber = 0
    $latestTaskStartedTurnId = ''
    $latestTaskHasTerminalEvent = $false
    $latestTaskError = $null
    try {
        foreach ($line in Get-Content -LiteralPath $Path -Encoding UTF8 -ErrorAction Stop) {
            $lineNumber++
            try { $record = $line | ConvertFrom-Json -ErrorAction Stop } catch { continue }
            $payload = if ($record.payload -is [pscustomobject]) { $record.payload } elseif ($record.event_msg -is [pscustomobject]) { $record.event_msg } else { $null }
            if ($record.session_id) { $sessionId = [string]$record.session_id }
            if ($payload -and $payload.session_id) { $sessionId = [string]$payload.session_id }
            if ($record.cwd) { $cwd = [string]$record.cwd }
            if ($payload -and $payload.cwd) { $cwd = [string]$payload.cwd }
            if ($record.turn_id) { $turnId = [string]$record.turn_id }
            if ($payload -and $payload.turn_id) { $turnId = [string]$payload.turn_id }
            $payloadType = if ($payload -and $payload.type) { [string]$payload.type } else { '' }
            $recordType = if ($record.type) { [string]$record.type } else { '' }
            $recordTimestamp = ConvertTo-CodexUtcDateTime -Value $record.timestamp
            $formattedTimestamp = if ($recordTimestamp) { $recordTimestamp.ToString('o') } elseif ($record.timestamp) { [string]$record.timestamp } else { '' }
            if ($payloadType -eq 'task_started') {
                $latestTaskStartedTurnId = if ($payload.turn_id) { [string]$payload.turn_id } else { '' }
                $latestTaskHasTerminalEvent = $false
                $latestTaskError = $null
            } elseif ($payload -and (Test-CodexShellError -Payload $payload)) {
                $terminalTurnId = if ($payload.turn_id) { [string]$payload.turn_id } else { '' }
                if (-not $latestTaskStartedTurnId -or -not $terminalTurnId -or $terminalTurnId -eq $latestTaskStartedTurnId) {
                    $latestTaskHasTerminalEvent = $false
                    $latestTaskError = [pscustomobject]@{
                        line = $lineNumber
                        timestamp = $formattedTimestamp
                        record_type = $recordType
                        payload_type = $payloadType
                        payload_name = if ($payload.name) { [string]$payload.name } else { '' }
                        record_id = if ($payload.id) { [string]$payload.id } elseif ($record.id) { [string]$record.id } else { '' }
                        error_message = if ($payload.error -and $payload.error.message) { [string]$payload.error.message } else { '' }
                        error_code = if ($payload.error -and $payload.error.codex_error_info) { [string]$payload.error.codex_error_info } else { '' }
                    }
                }
            } elseif ($payload -and (Test-CodexTerminalPayload -Payload $payload)) {
                $terminalTurnId = if ($payload.turn_id) { [string]$payload.turn_id } else { '' }
                if (-not $latestTaskStartedTurnId -or -not $terminalTurnId -or $terminalTurnId -eq $latestTaskStartedTurnId) {
                    if ($payloadType -ne 'item_completed' -or -not $latestTaskError) {
                        $latestTaskHasTerminalEvent = $true
                        $latestTaskError = $null
                    }
                }
            }
            if ($recordType -in @('session_meta') -or $payloadType -eq 'thread_settings_applied') { continue }
            $last = [pscustomobject]@{
                line = $lineNumber
                timestamp = $formattedTimestamp
                record_type = $recordType
                payload_type = $payloadType
                payload_name = if ($payload -and $payload.name) { [string]$payload.name } else { '' }
                record_id = if ($payload -and $payload.id) { [string]$payload.id } elseif ($payload -and $payload.item -and $payload.item.id) { [string]$payload.item.id } elseif ($record.id) { [string]$record.id } else { '' }
                error_message = if ($payload -and $payload.error -and $payload.error.message) { [string]$payload.error.message } else { '' }
                error_code = if ($payload -and $payload.error -and $payload.error.codex_error_info) { [string]$payload.error.codex_error_info } else { '' }
            }
        }
    } catch { return $null }
    if (-not $last) { return $null }
    $effective = if ($latestTaskError) { $latestTaskError } else { $last }
    [pscustomobject]@{
        session = $sessionId
        cwd = $cwd
        project = if ($cwd) { Split-Path -Leaf $cwd } else { 'unknown' }
        turn = $turnId
        last_type = if ($effective.payload_type) { $effective.payload_type } else { $effective.record_type }
        record_line = $effective.line
        record_timestamp = $effective.timestamp
        record_id = $effective.record_id
        record_type = if ($effective.record_type) { $effective.record_type } else { $effective.payload_type }
        payload_name = $effective.payload_name
        error_message = $effective.error_message
        error_code = $effective.error_code
        shell_error = [bool]($effective.error_message -or $effective.error_code)
        active_turn_terminal = $latestTaskHasTerminalEvent
    }
}

function Test-CodexUserInputRequest {
    param([Parameter(Mandatory)]$Payload)
    return (($Payload.type -eq 'function_call' -and $Payload.name -eq 'request_user_input') -or $Payload.type -eq 'request_user_input')
}

function Test-CodexShellError {
    param([Parameter(Mandatory)]$Payload)
    return ($Payload.type -eq 'task_complete' -and $null -ne $Payload.error)
}

function Test-CodexAutomaticContinuationError {
    param([Parameter(Mandatory)]$Alert)
    $code = [string]$Alert.error_code
    $message = [string]$Alert.error_message
    $flags = @($Alert.active_flags) + @($Alert.activeFlags) | ForEach-Object { [string]$_ }
    $capacityFlag = @($flags | Where-Object {
        $_ -match '(?i)(?:model[\s_-]*(?:at[\s_-]*)?capacity|server[\s_-]*(?:overload|busy)|overload(?:ed)?|model[\s_-]*unavailable)'
    }).Count -gt 0
    return (
        $code -match '(?i)server[_-]?overloaded' -or
        $message -match '(?i)selected model is at capacity' -or
        $capacityFlag
    )
}

function Test-CodexUsageLimitError {
    param([Parameter(Mandatory)]$Alert)
    return ([string]$Alert.error_code -match '^(?i:usage[_-]?limit[_-]?exceeded)$')
}

function Get-CodexUsageLimitContinuationPlan {
    param(
        $RateLimitCache,
        [string]$ErrorMessage = '',
        [DateTimeOffset]$Now = [DateTimeOffset]::UtcNow,
        [Nullable[DateTime]]$ErrorTimestamp = $null
    )

    $exhaustedWindows = @(@($RateLimitCache.primary, $RateLimitCache.secondary) | Where-Object {
        $_ -and
        $null -ne $_.used_percent -and [double]$_.used_percent -ge 100 -and
        $null -ne $_.resets_at -and [long]$_.resets_at -gt $Now.ToUnixTimeSeconds()
    })
    if ($exhaustedWindows.Count -gt 0) {
        # If both windows are exhausted, the later reset is the first point at
        # which neither account-wide limit can reject the continuation.
        $window = @($exhaustedWindows | Sort-Object { [long]$_.resets_at } -Descending | Select-Object -First 1)[0]
        $windowMinutes = if ($null -ne $window.window_minutes) { [int]$window.window_minutes } else { 10080 }
        $windowLabel = if ($windowMinutes -eq 300) { '5-hour' } elseif ($windowMinutes -eq 10080) { 'weekly' } else { "$windowMinutes-minute" }
        return [pscustomobject]@{
            reset_at = [long]$window.resets_at
            window_minutes = $windowMinutes
            window_label = $windowLabel
            source = 'rate-limit-cache'
        }
    }

    $retryMatch = [regex]::Match($ErrorMessage, '(?i)(?:try again at|resets (?:on|at))\s+(?<time>\d{1,2}:\d{2}\s*(?:AM|PM))')
    if (-not $retryMatch.Success) { return $null }
    $parsedTime = [DateTime]::MinValue
    if (-not [DateTime]::TryParseExact(
        $retryMatch.Groups['time'].Value.ToUpperInvariant(),
        'h:mm tt',
        [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::AllowWhiteSpaces,
        [ref]$parsedTime
    )) { return $null }

    $anchorLocal = if ($null -ne $ErrorTimestamp) {
        ([DateTimeOffset]([DateTime]::SpecifyKind(([DateTime]$ErrorTimestamp).ToUniversalTime(), [DateTimeKind]::Utc))).ToLocalTime()
    } else {
        $Now.ToLocalTime()
    }
    $localReset = [DateTime]::new($anchorLocal.Year, $anchorLocal.Month, $anchorLocal.Day, $parsedTime.Hour, $parsedTime.Minute, 0, [DateTimeKind]::Unspecified)
    if ($localReset -le $anchorLocal.DateTime) { $localReset = $localReset.AddDays(1) }
    $resetOffset = [TimeZoneInfo]::Local.GetUtcOffset($localReset)
    $resetAt = [DateTimeOffset]::new($localReset, $resetOffset)
    if ($resetAt -le $Now) { return $null }
    return [pscustomobject]@{
        reset_at = $resetAt.ToUnixTimeSeconds()
        window_minutes = 0
        window_label = 'reported'
        source = 'error-message'
    }
}

function Format-CodexUsageLimitResetTime {
    param([Parameter(Mandatory)][long]$ResetsAt)
    return [DateTimeOffset]::FromUnixTimeSeconds($ResetsAt).ToLocalTime().ToString('MMM d, h:mm tt', [Globalization.CultureInfo]::InvariantCulture)
}

function Test-CodexReasoningRecord {
    param(
        [Parameter(Mandatory)]$Record,
        [Parameter(Mandatory)]$Payload
    )
    return ($Record.type -eq 'response_item' -and $Payload.type -eq 'reasoning')
}

function Test-CodexGoalContinuationSequence {
    param([Parameter(Mandatory)][object[]]$Records)
    $usable = @($Records | Where-Object {
        $_ -and $_.type -ne 'session_meta' -and $_.payload -and $_.payload.type -ne 'thread_settings_applied'
    })
    if ($usable.Count -eq 0) { return $false }

    $taskStartedIndex = -1
    for ($index = 0; $index -lt $usable.Count; $index++) {
        if ($usable[$index].type -eq 'event_msg' -and $usable[$index].payload.type -eq 'task_started') {
            $taskStartedIndex = $index
        }
    }
    if ($taskStartedIndex -lt 0) { return $false }

    # A terminal event after this task start means the continuation already
    # ended, so it should not suppress a later diagnostic.
    for ($index = $taskStartedIndex + 1; $index -lt $usable.Count; $index++) {
        if ($usable[$index].type -eq 'event_msg' -and (Test-CodexTerminalPayload -Payload $usable[$index].payload)) {
            return $false
        }
    }

    $lastTerminalBeforeTask = -1
    for ($index = 0; $index -lt $taskStartedIndex; $index++) {
        if ($usable[$index].type -eq 'event_msg' -and (Test-CodexTerminalPayload -Payload $usable[$index].payload)) {
            $lastTerminalBeforeTask = $index
        }
    }

    $goalUpdatedIndex = -1
    for ($index = $lastTerminalBeforeTask + 1; $index -lt $taskStartedIndex; $index++) {
        if ($usable[$index].type -eq 'event_msg' -and $usable[$index].payload.type -eq 'thread_goal_updated') {
            $goalUpdatedIndex = $index
        }
    }
    if ($goalUpdatedIndex -lt 0) { return $false }

    $taskTurnId = [string]$usable[$taskStartedIndex].payload.turn_id
    for ($index = $taskStartedIndex + 1; $index -lt $usable.Count; $index++) {
        $record = $usable[$index]
        if ($record.type -ne 'response_item' -or $record.payload.type -ne 'message') { continue }
        $content = @($record.payload.content | ForEach-Object {
            if ($_.text) { [string]$_.text }
        }) -join "`n"
        if ($content -notmatch '<codex_internal_context\s+source="goal">') { continue }
        $contextTurnId = [string]$record.internal_chat_message_metadata_passthrough.turn_id
        if ($taskTurnId -and $contextTurnId -and $taskTurnId -ne $contextTurnId) { continue }
        return $true
    }
    return $false
}

function Get-CodexFastTailLines {
    param(
        [Parameter(Mandatory)][string]$Path,
        [int]$MaxLines = 10,
        [int]$MaxBytes = 131072
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @() }
    try {
        $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $length = $fs.Length
            if ($length -eq 0) { return @() }
            $readBytes = [Math]::Min($length, [long]$MaxBytes)
            $fs.Seek(-$readBytes, [System.IO.SeekOrigin]::End) | Out-Null
            $buffer = New-Object byte[] $readBytes
            $actualRead = $fs.Read($buffer, 0, [int]$readBytes)
            $text = [System.Text.Encoding]::UTF8.GetString($buffer, 0, $actualRead)
            $allLines = $text -split "\r?\n"
            if ($readBytes -lt $length -and $allLines.Count -gt 1) {
                $allLines = $allLines[1..($allLines.Count - 1)]
            }
            $nonEmpty = @($allLines | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            if ($nonEmpty.Count -le $MaxLines) {
                return $nonEmpty
            }
            return @($nonEmpty[($nonEmpty.Count - $MaxLines)..($nonEmpty.Count - 1)])
        } finally {
            $fs.Dispose()
        }
    } catch {
        return @()
    }
}

function Update-CodexSessionWatchdogState {
    param(
        [Parameter(Mandatory)][string[]]$Paths,
        [switch]$AutoContinueOnly
    )
    $pendingMap = if ($AutoContinueOnly) { $script:CodexPlusAutoContinuePending } else { $script:CodexPlusPrematurePending }
    $sessionsRoot = Join-Path $env:USERPROFILE '.codex\sessions'
    if (-not (Test-Path -LiteralPath $sessionsRoot -PathType Container)) { return @() }
    foreach ($path in @($Paths | Select-Object -Unique)) {
        if (-not $path.StartsWith($sessionsRoot, [StringComparison]::OrdinalIgnoreCase)) { continue }
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $pendingMap.Remove($path); continue }
        $file = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
        if (-not $file -or $file.Extension -ne '.jsonl') { continue }
        $rawRecords = if ($file.Length -gt 65536) {
            Get-CodexFastTailLines -Path $file.FullName -MaxLines 12
        } else {
            Get-Content -LiteralPath $file.FullName -Tail 12 -ErrorAction SilentlyContinue
        }
        $sessionRecords = @($rawRecords | ForEach-Object { try { $_ | ConvertFrom-Json } catch { $null } })
        $last = @($sessionRecords | Where-Object { $_ -and $_.type -ne 'session_meta' -and $_.payload -and $_.payload.type -ne 'thread_settings_applied' } | Select-Object -Last 1)
        if ($last.Count -eq 0) { continue }
        $payload = $last[0].payload
        if (-not $payload) { continue }
        $tailHasTerminal = $false
        $tailTaskStartedTurnId = ''
        $tailShellErrorRecord = $null
        foreach ($record in $sessionRecords) {
            $recordPayload = if ($record -and $record.payload) { $record.payload } elseif ($record -and $record.event_msg) { $record.event_msg } else { $null }
            if (-not $recordPayload) { continue }
            if ($record.type -eq 'event_msg' -and $recordPayload.type -eq 'task_started') {
                $tailTaskStartedTurnId = if ($recordPayload.turn_id) { [string]$recordPayload.turn_id } else { '' }
                $tailHasTerminal = $false
                $tailShellErrorRecord = $null
            } elseif (Test-CodexShellError -Payload $recordPayload) {
                $recordTurnId = if ($recordPayload.turn_id) { [string]$recordPayload.turn_id } else { '' }
                if (-not $tailTaskStartedTurnId -or -not $recordTurnId -or $recordTurnId -eq $tailTaskStartedTurnId) {
                    $tailShellErrorRecord = $record
                    $tailHasTerminal = $false
                }
            } elseif (Test-CodexTerminalPayload -Payload $recordPayload) {
                $terminalTurnId = if ($recordPayload.turn_id) { [string]$recordPayload.turn_id } else { '' }
                if (-not $tailTaskStartedTurnId -or -not $terminalTurnId -or $terminalTurnId -eq $tailTaskStartedTurnId) {
                    if ($recordPayload.type -ne 'item_completed' -or -not $tailShellErrorRecord) {
                        $tailHasTerminal = $true
                        $tailShellErrorRecord = $null
                    }
                }
            }
        }
        $sessionId = Get-CodexSessionIdFromPath -Path $file.FullName
        if ($tailShellErrorRecord) {
            $errPayload = if ($tailShellErrorRecord.payload) { $tailShellErrorRecord.payload } else { $tailShellErrorRecord.event_msg }
            $errCandidate = [pscustomobject]@{
                error_message = [string]$errPayload.error.message
                error_code = [string]$errPayload.error.codex_error_info
            }
            if ($AutoContinueOnly -and -not (Test-CodexUsageLimitError -Alert $errCandidate) -and -not (Test-CodexAutomaticContinuationError -Alert $errCandidate)) {
                $pendingMap.Remove($path)
                continue
            }
            $errProject = if ($errPayload.cwd) { Split-Path -Leaf ([string]$errPayload.cwd) } elseif ($payload.cwd) { Split-Path -Leaf ([string]$payload.cwd) } else { 'unknown' }
            $errActivity = ConvertTo-CodexUtcDateTime -Value $tailShellErrorRecord.timestamp
            $errTimestamp = if ($errActivity) { $errActivity.ToString('o') } elseif ($tailShellErrorRecord.timestamp) { [string]$tailShellErrorRecord.timestamp } else { '' }
            $errLastActivity = if ($errActivity) { $errActivity } else { $file.LastWriteTimeUtc }
            $pendingMap[$path] = [pscustomobject]@{
                name = Get-CodexSessionDisplayName -SessionId $sessionId -Path $file.FullName
                session = $sessionId
                turn = if ($errPayload.turn_id) { [string]$errPayload.turn_id } else { '' }
                project = $errProject
                cwd = if ($errPayload.cwd) { [string]$errPayload.cwd } elseif ($payload.cwd) { [string]$payload.cwd } else { '' }
                path = $file.FullName
                last_type = [string]$errPayload.type
                record_line = 0
                record_timestamp = $errTimestamp
                record_id = if ($errPayload.id) { [string]$errPayload.id } else { '' }
                record_type = 'event_msg'
                payload_name = if ($errPayload.name) { [string]$errPayload.name } else { '' }
                error_message = $errCandidate.error_message
                error_code = $errCandidate.error_code
                shell_error = $true
                last_activity = $errLastActivity
            }
            continue
        }
        if ($AutoContinueOnly) {
            $pendingMap.Remove($path)
            continue
        }
        if ($tailHasTerminal) {
            # A late item_completed record may follow task_complete in the
            # bounded tail. Treat the visible terminal event as authoritative;
            # the full diagnostic reader remains the final guard before any
            # alert is shown.
            $pendingMap.Remove($path)
            continue
        }
        # This path runs for every FileSystemWatcher notification. The full
        # diagnostic reader is intentionally reserved for the bounded alert
        # decision below; reading an entire growing session file here would
        # turn normal token streaming into a CPU-bound manager loop. The alert
        # path still revalidates active_turn_terminal before showing anything.
        if (Test-CodexGoalContinuationSequence -Records $sessionRecords) {
            # Goal continuations can spend several minutes reconnecting before
            # the first assistant event is appended. That is expected waiting,
            # not evidence that the session stopped early.
            $pendingMap.Remove($path)
            continue
        }
        $project = if ($payload.cwd) { Split-Path -Leaf ([string]$payload.cwd) } else { 'unknown' }
        $recordActivity = ConvertTo-CodexUtcDateTime -Value $last[0].timestamp
        $recordTimestamp = if ($recordActivity) { $recordActivity.ToString('o') } elseif ($last[0].timestamp) { [string]$last[0].timestamp } else { '' }
        $lastActivity = if ($recordActivity) { $recordActivity } else { $file.LastWriteTimeUtc }
        if (Test-CodexReasoningRecord -Record $last[0] -Payload $payload) {
            $pendingMap.Remove($path)
            continue
        }
        if ((Test-CodexTerminalPayload -Payload $payload) -or (Test-CodexUserInputRequest -Payload $payload)) {
            $pendingMap.Remove($path)
            continue
        }
        $hasStartedTurn = @($sessionRecords | Where-Object { $_.type -eq 'event_msg' -and $_.payload.type -eq 'task_started' }).Count -gt 0
        $pendingMap[$path] = [pscustomobject]@{
            name = Get-CodexSessionDisplayName -SessionId $sessionId -Path $file.FullName
            session = $sessionId
            turn = if ($payload.turn_id) { [string]$payload.turn_id } else { '' }
            project = $project
            cwd = if ($payload.cwd) { [string]$payload.cwd } else { '' }
            path = $file.FullName
            last_type = [string]$payload.type
            record_line = 0
            record_timestamp = $recordTimestamp
            record_id = if ($payload.id) { [string]$payload.id } else { '' }
            record_type = 'event_msg'
            payload_name = if ($payload.name) { [string]$payload.name } else { '' }
            error_message = ''
            error_code = ''
            shell_error = $false
            orphaned_turn = $hasStartedTurn
            last_activity = $lastActivity
        }
    }
}

function Update-CodexPrematureSessionState {
    param([Parameter(Mandatory)][string[]]$Paths)
    if (-not $script:CodexPlusPrematureSessionMonitoringEnabled) { return }
    Update-CodexSessionWatchdogState -Paths $Paths
}

function Update-CodexAutoContinueSessionState {
    param([Parameter(Mandatory)][string[]]$Paths)
    Update-CodexSessionWatchdogState -Paths $Paths -AutoContinueOnly
}

function Get-CodexSessionWatchdogAlerts {
    param([switch]$AutoContinueOnly)
    $pendingMap = if ($AutoContinueOnly) { $script:CodexPlusAutoContinuePending } else { $script:CodexPlusPrematurePending }
    $alertedMap = if ($AutoContinueOnly) { $script:CodexPlusAutoContinueAlerted } else { $script:CodexPlusPrematureAlerted }
    $now = [DateTime]::UtcNow
    $alerts = @()
    foreach ($path in @($pendingMap.Keys)) {
        $pending = $pendingMap[$path]
        if (-not $pending) { continue }
        $diagnostic = Get-CodexSessionDiagnostic -Path $path
        if (-not $diagnostic) { continue }
        if ($diagnostic.active_turn_terminal) {
            $pendingMap.Remove($path)
            continue
        }
        if ($diagnostic.record_type -eq 'response_item' -and $diagnostic.last_type -eq 'reasoning') {
            $pendingMap.Remove($path)
            continue
        }
        $recordActivity = ConvertTo-CodexUtcDateTime -Value $diagnostic.record_timestamp
        $displayName = Get-CodexSessionDisplayName -SessionId ([string]$diagnostic.session) -Path $path
        if ($displayName) {
            $pending | Add-Member -NotePropertyName name -NotePropertyValue $displayName -Force
        }
        if ($recordActivity -and $recordActivity -gt $pending.last_activity) {
            Update-CodexSessionWatchdogState -Paths @($path) -AutoContinueOnly:$AutoContinueOnly
            continue
        }
        $ageSeconds = [int]($now - $pending.last_activity).TotalSeconds
        if (-not $diagnostic.shell_error -and $ageSeconds -lt 120) { continue }
        if ($diagnostic.shell_error) {
            if ($AutoContinueOnly -and -not (Test-CodexUsageLimitError -Alert $diagnostic) -and -not (Test-CodexAutomaticContinuationError -Alert $diagnostic)) {
                $pendingMap.Remove($path)
                continue
            }
            foreach ($property in @('session','cwd','project','turn','last_type','record_line','record_timestamp','record_id','record_type','payload_name','error_message','error_code','shell_error')) {
                $pending | Add-Member -NotePropertyName $property -NotePropertyValue $diagnostic.$property -Force
            }
            $pending | Add-Member -NotePropertyName age_seconds -NotePropertyValue 0 -Force
            $key = "$path|$($pending.last_activity.Ticks)|shell-error"
            if (-not $alertedMap.ContainsKey($key)) { $alertedMap[$key] = $true; $alerts += $pending }
            continue
        }
        if ($AutoContinueOnly) {
            $pendingMap.Remove($path)
            continue
        }
        if ($diagnostic.last_type -in @('task_complete', 'turn_aborted') -or (Test-CodexUserInputRequest -Payload ([pscustomobject]@{ type = $diagnostic.last_type; name = $diagnostic.payload_name }))) {
            $pendingMap.Remove($path)
            continue
        }
        foreach ($property in @('session','cwd','project','turn','last_type','record_line','record_timestamp','record_id','record_type','payload_name')) {
            $pending | Add-Member -NotePropertyName $property -NotePropertyValue $diagnostic.$property -Force
        }
        $orphanedTurn = [bool]$pending.orphaned_turn
        $key = "$path|$($pending.last_activity.Ticks)|orphaned"
        if ($alertedMap.ContainsKey($key)) { continue }
        $alertedMap[$key] = $true
        $pending | Add-Member -NotePropertyName age_seconds -NotePropertyValue $ageSeconds -Force
        $pending | Add-Member -NotePropertyName orphaned_turn -NotePropertyValue $orphanedTurn -Force
        $alerts += $pending
    }
    return $alerts
}

function Get-CodexPrematureSessionAlerts {
    if (-not $script:CodexPlusPrematureSessionMonitoringEnabled) { return @() }
    return (Get-CodexSessionWatchdogAlerts)
}

function Get-CodexAutoContinueSessionAlerts {
    return (Get-CodexSessionWatchdogAlerts -AutoContinueOnly)
}

function Show-CodexPrematureSessionAlert {
    param([Parameter(Mandatory)]$Alert)
    $message = if ($Alert.shell_error) {
        'A shell error occurred.'
    } else {
        'Codex may have stopped before the session completed.'
    }
    $popupScript = @'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$form = New-Object Windows.Forms.Form
$form.Text = 'Codex Plus session alert'
$form.Size = New-Object Drawing.Size(440, 190)
$form.StartPosition = 'CenterScreen'
$form.TopMost = $true
$form.MinimizeBox = $false
$form.MaximizeBox = $false
$form.FormBorderStyle = 'FixedDialog'
$label = New-Object Windows.Forms.Label
$label.Text = __CODEX_MESSAGE__
$label.Dock = 'Fill'
$label.Padding = New-Object Windows.Forms.Padding(18)
$label.Font = New-Object Drawing.Font('Segoe UI', 10)
$label.AutoSize = $false
$label.Height = 100
$label.Anchor = 'Top,Left,Right'
$form.Controls.Add($label)
$button = New-Object Windows.Forms.Button
$button.Text = 'Dismiss'
$button.Width = 100
$button.Height = 32
$button.Left = 310
$button.Top = 105
$button.Add_Click({ $form.Close() })
$form.Controls.Add($button)
$form.AcceptButton = $button
[void]$form.ShowDialog()
'@
    $popupScript = $popupScript.Replace('__CODEX_MESSAGE__', ($message | ConvertTo-Json -Compress))
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($popupScript))
    try {
        $alertProc = Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-EncodedCommand',$encoded) -PassThru -ErrorAction SilentlyContinue
        if ($alertProc) {
            if (-not $script:CodexPlusActiveAlertProcesses) { $script:CodexPlusActiveAlertProcesses = [Collections.ArrayList]::new() }
            [void]$script:CodexPlusActiveAlertProcesses.Add([int]$alertProc.Id)
        }
    } catch { }
    $script:CodexPlusPrematureAlertPayload = (@{
        shell_error = [bool]$Alert.shell_error
        message = $message
    } | ConvertTo-Json -Compress)
}

function Show-CodexAutoContinueAlert {
    param(
        [Parameter(Mandatory)][ValidateSet('started','failed')][string]$Status,
        [Parameter(Mandatory)][string]$Message,
        [string]$Session = ''
    )
    $title = if ($Status -eq 'started') { 'Auto-continue started' } else { 'Auto-continue failed' }
    $background = if ($Status -eq 'started') { '#166534' } else { '#92400e' }
    $fullMessage = @"
$Message

Session: $Session
"@
    $popupScript = @'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$form = New-Object Windows.Forms.Form
$form.Text = 'Codex Plus auto-continue'
$form.Size = New-Object Drawing.Size(560, 240)
$form.StartPosition = 'CenterScreen'
$form.TopMost = $true
$form.MinimizeBox = $false
$form.MaximizeBox = $false
$form.FormBorderStyle = 'FixedDialog'
$form.BackColor = [Drawing.ColorTranslator]::FromHtml('__CODEX_BACKGROUND__')
$label = New-Object Windows.Forms.Label
$label.Text = __CODEX_MESSAGE__
$label.Dock = 'Fill'
$label.Padding = New-Object Windows.Forms.Padding(18)
$label.Font = New-Object Drawing.Font('Segoe UI', 10)
$label.ForeColor = [Drawing.Color]::White
$label.AutoSize = $false
$label.Height = 145
$form.Controls.Add($label)
$button = New-Object Windows.Forms.Button
$button.Text = 'Dismiss'
$button.Width = 100
$button.Height = 32
$button.Left = 430
$button.Top = 155
$button.Add_Click({ $form.Close() })
$form.Controls.Add($button)
$form.AcceptButton = $button
[void]$form.ShowDialog()
'@
    $popupScript = $popupScript.Replace('__CODEX_BACKGROUND__', $background)
    $popupScript = $popupScript.Replace('__CODEX_MESSAGE__', ($fullMessage | ConvertTo-Json -Compress))
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($popupScript))
    try {
        $alertProc = Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-EncodedCommand',$encoded) -PassThru -ErrorAction SilentlyContinue
        if ($alertProc) {
            if (-not $script:CodexPlusActiveAlertProcesses) { $script:CodexPlusActiveAlertProcesses = [Collections.ArrayList]::new() }
            [void]$script:CodexPlusActiveAlertProcesses.Add([int]$alertProc.Id)
        }
    } catch { }
}

function Show-CodexUsageLimitScheduledAlert {
    param(
        [Parameter(Mandatory)]$Alert,
        [Parameter(Mandatory)][string]$Message
    )
    $fullMessage = @"
Usage limit reached
$Message

Name: $($Alert.name)
Session: $($Alert.session)
"@
    $popupScript = @'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$form = New-Object Windows.Forms.Form
$form.Text = 'Codex Plus usage limit'
$form.Size = New-Object Drawing.Size(620, 250)
$form.StartPosition = 'CenterScreen'
$form.TopMost = $true
$form.MinimizeBox = $false
$form.MaximizeBox = $false
$form.FormBorderStyle = 'FixedDialog'
$form.BackColor = [Drawing.Color]::White
$label = New-Object Windows.Forms.Label
$label.Text = __CODEX_MESSAGE__
$label.Dock = 'Fill'
$label.Padding = New-Object Windows.Forms.Padding(18)
$label.Font = New-Object Drawing.Font('Segoe UI', 10)
$label.ForeColor = [Drawing.Color]::FromArgb(17, 24, 39)
$label.AutoSize = $false
$label.Height = 155
$form.Controls.Add($label)
$button = New-Object Windows.Forms.Button
$button.Text = 'Dismiss'
$button.Width = 100
$button.Height = 32
$button.Left = 490
$button.Top = 165
$button.Add_Click({ $form.Close() })
$form.Controls.Add($button)
$form.AcceptButton = $button
[void]$form.ShowDialog()
'@
    $popupScript = $popupScript.Replace('__CODEX_MESSAGE__', ($fullMessage | ConvertTo-Json -Compress))
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($popupScript))
    try {
        $alertProc = Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-EncodedCommand',$encoded) -PassThru -ErrorAction SilentlyContinue
        if ($alertProc) {
            if (-not $script:CodexPlusActiveAlertProcesses) { $script:CodexPlusActiveAlertProcesses = [Collections.ArrayList]::new() }
            [void]$script:CodexPlusActiveAlertProcesses.Add([int]$alertProc.Id)
        }
    } catch { }
}

function Stop-CodexAlertProcesses {
    if ($script:CodexPlusActiveAlertProcesses) {
        foreach ($pidVal in @($script:CodexPlusActiveAlertProcesses)) {
            try { Stop-Process -Id $pidVal -Force -ErrorAction SilentlyContinue } catch { }
        }
        $script:CodexPlusActiveAlertProcesses.Clear()
    }
    try {
        $staleAlerts = @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
            Where-Object {
                $_.CommandLine -match '-EncodedCommand' -and
                $_.CommandLine.Length -gt 100
            })
        foreach ($p in $staleAlerts) {
            try {
                if ($p.CommandLine -match '-EncodedCommand\s+([A-Za-z0-9+/=]+)') {
                    $bytes = [Convert]::FromBase64String($matches[1])
                    $decoded = [Text.Encoding]::Unicode.GetString($bytes)
                    if ($decoded -match "Text\s*=\s*'Codex Plus (session monitor|auto-continue)'") {
                        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
                    }
                }
            } catch { }
        }
    } catch { }
}

function Get-CodexLatestRateLimitSummary {
    param([string[]]$Paths = @())
    $sessionsRoot = Join-Path $env:USERPROFILE '.codex\sessions'
    $latest = if (@($Paths).Count -gt 0) {
        @($Paths | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | ForEach-Object { Get-Item -LiteralPath $_ -ErrorAction SilentlyContinue } |
            Where-Object { $_.Extension -eq '.jsonl' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
    } else {
        Get-ChildItem -LiteralPath $sessionsRoot -Recurse -Filter '*.jsonl' -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
    }
    if (-not $latest) { return $null }

    $rateLimits = $null
    # Usage refreshes inspect only the newest changed session and its last
    # ten JSONL records. Keep the previous usage cache when no token_count is
    # present in that bounded window.
    $tailLines = if ($latest.Length -gt 65536) {
        Get-CodexFastTailLines -Path $latest.FullName -MaxLines 10
    } else {
        Get-Content -LiteralPath $latest.FullName -Tail 10 -ErrorAction SilentlyContinue
    }
    foreach ($line in $tailLines) {
        try { $obj = $line | ConvertFrom-Json } catch { continue }
        $payload = if ($obj.payload -is [pscustomobject]) { $obj.payload } elseif ($obj.event_msg -is [pscustomobject]) { $obj.event_msg } else { $null }
        if ($payload -and $payload.rate_limits -and $payload.rate_limits.primary) {
            $rateLimits = $payload.rate_limits
        }
    }
    return $rateLimits
}

function Get-CodexUsageWindowTitle {
    $now = [DateTimeOffset]::UtcNow
    $cache = $script:CodexPlusRateLimitTitleCache
    if ($script:CodexPlusGlobalUsageAuthority) {
        return Format-CodexUsageWindowsTitle -PrimaryWindow $cache.primary -SecondaryWindow $cache.secondary -Now $now
    }
    if ($cache -and ($now - $cache.fetched_at).TotalSeconds -lt 30) {
        return Format-CodexUsageWindowsTitle -PrimaryWindow $cache.primary -SecondaryWindow $cache.secondary -Now $now
    }

    try {
        $changedPaths = @($script:CodexPlusUsageChangedPaths)
        $script:CodexPlusUsageChangedPaths = @()
        $rateLimits = Get-CodexLatestRateLimitSummary -Paths $changedPaths
        $cache = [pscustomobject]@{
            fetched_at = $now
            primary = if ($rateLimits) { $rateLimits.primary } else { $null }
            secondary = if ($rateLimits) { $rateLimits.secondary } else { $null }
        }
        $script:CodexPlusRateLimitTitleCache = $cache
    } catch {
        if (-not $cache) {
            $script:CodexPlusRateLimitTitleCache = [pscustomobject]@{
                fetched_at = $now
                primary = $null
                secondary = $null
            }
            return 'Plus Codex'
        }
        $cache.fetched_at = $now
        $script:CodexPlusRateLimitTitleCache = $cache
    }

    return Format-CodexUsageWindowsTitle -PrimaryWindow $cache.primary -SecondaryWindow $cache.secondary -Now $now
}

function Get-CodexDesiredWindowTitle {
    param(
        [int]$Ordinal = 0,
        [AllowEmptyString()][string]$ProjectName = '',
        [AllowEmptyString()][string]$AgentTitle = ''
    )

    $agentLabel = ([string]$AgentTitle -replace '\s+', ' ').Trim()
    if ($agentLabel.Length -gt 96) {
        $agentLabel = $agentLabel.Substring(0, 93) + '...'
    }

    if ($agentLabel) {
        if (-not [string]::IsNullOrWhiteSpace($ProjectName)) {
            $agentLabel = '{0} {1} {2}' -f $agentLabel, [char]0x00B7, $ProjectName
        }
        if ($Ordinal -gt 0) {
            return "$Ordinal.$agentLabel"
        }
        return $agentLabel
    }

    if (-not [string]::IsNullOrWhiteSpace($ProjectName)) {
        if ($Ordinal -gt 0) {
            return "$Ordinal.$ProjectName"
        }
        return $ProjectName
    }

    if ($Ordinal -gt 0) {
        return "$Ordinal.Codex"
    }

    return 'Codex'
}

function Set-CodexNativeWindowTitle {
    param(
        [Parameter(Mandatory)][IntPtr]$WindowHandle,
        [Parameter(Mandatory)][string]$Title
    )

    if ($WindowHandle -eq [IntPtr]::Zero -or [string]::IsNullOrWhiteSpace($Title)) {
        return $false
    }

    if (-not ('CodexPlusNativeWindowTitle' -as [type])) {
        Add-Type @'
using System;
using System.Runtime.InteropServices;

public static class CodexPlusNativeWindowTitle {
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool SetWindowText(IntPtr hWnd, string lpString);
}
'@
    }

    return [CodexPlusNativeWindowTitle]::SetWindowText($WindowHandle, $Title)
}

function Get-CodexPlusAgentTaskbarIconHandle {
    param(
        [AllowEmptyString()][string]$AgentSeed = 'codex-agent',
        [IntPtr]$BaseIconHandle = [IntPtr]::Zero,
        [switch]$InitializeOnly,
        [switch]$NeedsInput,
        [switch]$Working,
        [switch]$NoAgentAccent,
        [ValidateRange(16,256)][int]$IconSize = 32
    )

    # Keep generated HICONs alive for the lifetime of the launcher/manager.
    # WM_SETICON stores the handle on the native window, so it must remain
    # valid while the Codex window is alive. The seed selects a stable color.
    if (-not $script:CodexPlusAgentTaskbarIconHandles) { $script:CodexPlusAgentTaskbarIconHandles = @{} }
    $seed = ([string]$AgentSeed).Trim()
    if (-not $seed) { $seed = 'codex-agent' }
    $iconTheme = 'light'
    try {
        if ((Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name SystemUsesLightTheme -ErrorAction Stop) -eq 0) { $iconTheme = 'dark' }
    } catch { }
    $cacheKey = $seed
    if ($NoAgentAccent) { $cacheKey = '{0}|base' -f $cacheKey }
    if ($NeedsInput) { $cacheKey = '{0}|needs-input-variant7' -f $cacheKey }
    if ($Working) { $cacheKey = '{0}|working-variant1' -f $cacheKey }
    $cacheKey = '{0}|{1}' -f $cacheKey, $iconTheme
    $cacheKey = '{0}|size-{1}' -f $cacheKey, $IconSize
    if ($script:CodexPlusAgentTaskbarIconHandles.ContainsKey($cacheKey)) {
        return [IntPtr]$script:CodexPlusAgentTaskbarIconHandles[$cacheKey]
    }

    try {
        Add-Type -AssemblyName System.Drawing

        if (-not ('CodexPlusNativeTaskbarIcon' -as [type])) {
            Add-Type @'
using System;
using System.Runtime.InteropServices;

public static class CodexPlusNativeTaskbarIcon {
    private const uint WM_SETICON = 0x0080;
    private const uint WM_GETICON = 0x007F;
    private static readonly System.Collections.Concurrent.ConcurrentDictionary<string, IntPtr> CachedIcons = new System.Collections.Concurrent.ConcurrentDictionary<string, IntPtr>();

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SendMessage(IntPtr hwnd, uint message, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll")] private static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("user32.dll")] private static extern int GetSystemMetricsForDpi(int index, uint dpi);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, EntryPoint = "PrivateExtractIconsW")]
    private static extern uint PrivateExtractIcons(string file, int index, int width, int height, IntPtr[] icons, uint[] ids, uint count, uint flags);

    public static int GetWindowIconSize(IntPtr hwnd, bool large) {
        uint dpi = GetDpiForWindow(hwnd);
        if (dpi == 0) dpi = 96;
        return Math.Max(16, GetSystemMetricsForDpi(large ? 11 : 49, dpi));
    }

    public static IntPtr LoadIconAtSize(string path, int index, int size) {
        string key = "source|" + path + "|" + index + "|" + size;
        IntPtr cached = GetCachedIcon(key);
        if (cached != IntPtr.Zero) return cached;
        var icons = new IntPtr[1];
        var ids = new uint[1];
        if (PrivateExtractIcons(path, index, size, size, icons, ids, 1, 0) != 1) return IntPtr.Zero;
        CacheIcon(key, icons[0]);
        return icons[0];
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct ICONINFO {
        public bool fIcon;
        public uint xHotspot;
        public uint yHotspot;
        public IntPtr hbmMask;
        public IntPtr hbmColor;
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr CreateIconIndirect(ref ICONINFO iconInfo);

    [DllImport("gdi32.dll")]
    private static extern bool DeleteObject(IntPtr objectHandle);

    public static IntPtr CreateIndependentIcon(IntPtr colorBitmap, IntPtr maskBitmap) {
        if (colorBitmap == IntPtr.Zero || maskBitmap == IntPtr.Zero) return IntPtr.Zero;
        var iconInfo = new ICONINFO {
            fIcon = true,
            xHotspot = 0,
            yHotspot = 0,
            hbmMask = maskBitmap,
            hbmColor = colorBitmap
        };
        var icon = CreateIconIndirect(ref iconInfo);
        DeleteObject(maskBitmap);
        DeleteObject(colorBitmap);
        return icon;
    }

    public static IntPtr GetWindowIcon(IntPtr hwnd) {
        return GetWindowIcon(hwnd, true);
    }

    public static IntPtr GetWindowIcon(IntPtr hwnd, bool large) {
        if (hwnd == IntPtr.Zero) return IntPtr.Zero;
        var icon = SendMessage(hwnd, WM_GETICON, new IntPtr(large ? 1 : 0), IntPtr.Zero);
        if (icon == IntPtr.Zero) icon = SendMessage(hwnd, WM_GETICON, new IntPtr(large ? 0 : 2), IntPtr.Zero);
        return icon;
    }

    public static IntPtr GetCachedIcon(string seed) {
        if (String.IsNullOrEmpty(seed)) return IntPtr.Zero;
        IntPtr icon;
        return CachedIcons.TryGetValue(seed, out icon) ? icon : IntPtr.Zero;
    }

    public static void CacheIcon(string seed, IntPtr icon) {
        if (!String.IsNullOrEmpty(seed) && icon != IntPtr.Zero) CachedIcons[seed] = icon;
    }

    private const uint SWP_NOSIZE = 0x0001;
    private const uint SWP_NOMOVE = 0x0002;
    private const uint SWP_NOZORDER = 0x0004;
    private const uint SWP_NOACTIVATE = 0x0010;
    private const uint SWP_FRAMECHANGED = 0x0020;
    private const uint SWP_REFRESH = 0x0037;

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SetWindowPos(IntPtr hwnd, IntPtr insertAfter, int x, int y, int cx, int cy, uint flags);

    public static bool RefreshWindowFrame(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return false;
        return SetWindowPos(hwnd, IntPtr.Zero, 0, 0, 0, 0, SWP_REFRESH);
    }

    public static bool ClearWindowIcons(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return false;
        SendMessage(hwnd, WM_SETICON, IntPtr.Zero, IntPtr.Zero);
        SendMessage(hwnd, WM_SETICON, new IntPtr(1), IntPtr.Zero);
        SetWindowPos(hwnd, IntPtr.Zero, 0, 0, 0, 0, SWP_REFRESH);
        return true;
    }

    public static bool SetWindowIcon(IntPtr hwnd, IntPtr icon) {
        return SetWindowIcons(hwnd, icon, icon);
    }

    public static bool SetWindowIcons(IntPtr hwnd, IntPtr small, IntPtr large) {
        if (hwnd == IntPtr.Zero) return false;
        if (small == IntPtr.Zero && large == IntPtr.Zero) {
            return ClearWindowIcons(hwnd);
        }
        SendMessage(hwnd, WM_SETICON, IntPtr.Zero, small);
        SendMessage(hwnd, WM_SETICON, new IntPtr(1), large);
        SetWindowPos(hwnd, IntPtr.Zero, 0, 0, 0, 0, SWP_REFRESH);
        return true;
    }
}
'@
        }

        if ($InitializeOnly) { return [IntPtr]::Zero }

        $nativeCachedIcon = [CodexPlusNativeTaskbarIcon]::GetCachedIcon($cacheKey)
        if ($nativeCachedIcon -ne [IntPtr]::Zero) {
            $script:CodexPlusAgentTaskbarIconHandles[$cacheKey] = $nativeCachedIcon
            return $nativeCachedIcon
        }

        $baseIcon = $null
        $baseIconOwned = $false
        # Use Codex's theme-aware application artwork, as the packaged/pinned
        # button does. The EXE/launcher resource has different padding and colors.
        # Scaling ICON_SMALL2 into ICON_BIG also shrinks/blurs secondary buttons.
        try {
            $installInfo = Get-CodexInstallInfo
            $iconLocation = Join-Path (Split-Path -Parent $installInfo.AppExe) "resources\chatgpt-app-$iconTheme.ico"
            if (-not (Test-Path -LiteralPath $iconLocation)) { $iconLocation = Get-CodexIconLocation -InstallInfo $installInfo }
            $iconPath = $iconLocation
            $iconIndex = 0
            if ($iconLocation -match '^(.*),\s*(-?\d+)$') { $iconPath=$matches[1]; $iconIndex=[int]$matches[2] }
            $sourceIcon = [CodexPlusNativeTaskbarIcon]::LoadIconAtSize($iconPath.Trim('"'), $iconIndex, $IconSize)
            if ($sourceIcon -ne [IntPtr]::Zero) { $baseIcon = [System.Drawing.Icon]::FromHandle($sourceIcon) }
        } catch { }
        if (-not $baseIcon -and $BaseIconHandle -ne [IntPtr]::Zero) {
            try {
                $baseIcon = [System.Drawing.Icon]::FromHandle($BaseIconHandle)
                # FromHandle accepts a dangling HICON after a manager refresh.
                # Validate it before drawing; fall back to the packaged icon
                # when its previous owner has already exited.
                $probeBitmap = $baseIcon.ToBitmap()
                $probeBitmap.Dispose()
            } catch { $baseIcon = $null }
        }
        try {
            if (-not $baseIcon) {
                $installInfo = Get-CodexInstallInfo
                if ($installInfo.AppExe -and (Test-Path -LiteralPath $installInfo.AppExe)) {
                    $baseIcon = [System.Drawing.Icon]::ExtractAssociatedIcon($installInfo.AppExe)
                    $baseIconOwned = [bool]$baseIcon
                }
            }
        } catch {
        }
        if (-not $baseIcon) {
            $baseIcon = Get-CodexLaunchSplashIcon
            $baseIconOwned = [bool]$baseIcon
        }
        if (-not $baseIcon) {
            $baseIcon = [System.Drawing.SystemIcons]::Application
        }
        $iconDimension = $IconSize
        $bitmap = [System.Drawing.Bitmap]::new($iconDimension, $iconDimension, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        $needsInputImage = $null
        $workingGearImage = $null
        $dotFill = $null
        $iconHandle = [IntPtr]::Zero
        $hash = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($seed))
        $palette = @('#F97316', '#06B6D4', '#22C55E', '#EAB308', '#EC4899', '#8B5CF6', '#EF4444', '#3B82F6')
        $accent = [System.Drawing.ColorTranslator]::FromHtml($palette[[int]$hash[0] % $palette.Count])
        if (-not $NoAgentAccent) {
            $dotFill = [System.Drawing.SolidBrush]::new($accent)
        }
        try {
            $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $graphics.Clear([System.Drawing.Color]::Transparent)
            if ($NeedsInput) {
                $needsInputImagePath = Join-Path (Get-CodexPlusRuntimeRoot) 'src\runtime\assets\codex-plus-needs-input.png'
                if (-not (Test-Path -LiteralPath $needsInputImagePath)) { throw "Needs-input taskbar icon asset is missing: $needsInputImagePath" }
                $needsInputImage = [System.Drawing.Image]::FromFile($needsInputImagePath)
                $graphics.DrawImage($needsInputImage, [System.Drawing.Rectangle]::new(0, 0, $iconDimension, $iconDimension))
            } elseif ($Working) {
                $graphics.DrawIcon($baseIcon, [System.Drawing.Rectangle]::new(0, 0, $iconDimension, $iconDimension))
                $workingGearPath = Join-Path (Get-CodexPlusRuntimeRoot) 'src\runtime\assets\codex-plus-working-gear.png'
                if (-not (Test-Path -LiteralPath $workingGearPath)) { throw "Working gear taskbar asset is missing: $workingGearPath" }
                $workingGearImage = [System.Drawing.Image]::FromFile($workingGearPath)
                $gearLeft = $workingGearImage.Width
                $gearTop = $workingGearImage.Height
                $gearRight = -1
                $gearBottom = -1
                for ($gearScanY = 0; $gearScanY -lt $workingGearImage.Height; $gearScanY++) {
                    for ($gearScanX = 0; $gearScanX -lt $workingGearImage.Width; $gearScanX++) {
                        if ($workingGearImage.GetPixel($gearScanX, $gearScanY).A -le 8) { continue }
                        $gearLeft = [Math]::Min($gearLeft, $gearScanX)
                        $gearTop = [Math]::Min($gearTop, $gearScanY)
                        $gearRight = [Math]::Max($gearRight, $gearScanX)
                        $gearBottom = [Math]::Max($gearBottom, $gearScanY)
                    }
                }
                if ($gearRight -lt $gearLeft -or $gearBottom -lt $gearTop) { throw 'Working gear artwork is empty.' }
                # Compose the transparent green gear over the live, theme-aware
                # Codex artwork so the working icon stays dynamic and DPI-aware.
                # Crop transparent padding, then place a compact gear flush
                # against the upper-left icon corner inside the main HICON.
                $gearSize = [Math]::Max(8, [int][Math]::Round($iconDimension * 0.50))
                $gearSourceRect = [System.Drawing.Rectangle]::new($gearLeft, $gearTop, $gearRight - $gearLeft + 1, $gearBottom - $gearTop + 1)
                $gearDestinationRect = [System.Drawing.Rectangle]::new(0, 0, $gearSize, $gearSize)
                $graphics.DrawImage($workingGearImage, $gearDestinationRect, $gearSourceRect, [System.Drawing.GraphicsUnit]::Pixel)
            } else {
                $graphics.DrawIcon($baseIcon, [System.Drawing.Rectangle]::new(0, 0, $iconDimension, $iconDimension))
            }
            if (-not $NeedsInput -and -not $Working -and -not $NoAgentAccent) {
                $dotDiameter = [Math]::Max(5, [int][Math]::Round($iconDimension * 0.20))
                # Center the dot in the actual native icon canvas. The icon can
                # be 32x32, 40x40, or another shell-selected size, so do not use
                # a fixed rasterization offset.
                $iconCanvasCenter = $iconDimension / 2.0
                $dotX = $iconCanvasCenter - ($dotDiameter / 2.0)
                $dotY = $iconCanvasCenter - ($dotDiameter / 2.0)
                # Explicit symmetric pixel coverage avoids GDI+ ellipse sampling
                # bias. Pixel centers are x+0.5/y+0.5 in canvas coordinates.
                $graphics.Flush()
                $dotRadius = $dotDiameter / 2.0
                for ($py = [int][Math]::Floor($dotY - 1); $py -le [Math]::Ceiling($dotY + $dotDiameter); $py++) {
                    for ($px = [int][Math]::Floor($dotX - 1); $px -le [Math]::Ceiling($dotX + $dotDiameter); $px++) {
                        if ($px -lt 0 -or $py -lt 0 -or $px -ge $iconDimension -or $py -ge $iconDimension) { continue }
                        $dx = $px + 0.5 - $iconCanvasCenter
                        $dy = $py + 0.5 - $iconCanvasCenter
                        $coverage = [Math]::Min(1.0, [Math]::Max(0.0, $dotRadius + 0.5 - [Math]::Sqrt($dx * $dx + $dy * $dy)))
                        if ($coverage -le 0) { continue }
                        $under = $bitmap.GetPixel($px, $py)
                        $underWeight = ($under.A / 255.0) * (1.0 - $coverage)
                        $alpha = $coverage + $underWeight
                        $red = [int][Math]::Round(($accent.R * $coverage + $under.R * $underWeight) / $alpha)
                        $green = [int][Math]::Round(($accent.G * $coverage + $under.G * $underWeight) / $alpha)
                        $blue = [int][Math]::Round(($accent.B * $coverage + $under.B * $underWeight) / $alpha)
                        $bitmap.SetPixel($px, $py, [System.Drawing.Color]::FromArgb([int][Math]::Round(255 * $alpha), $red, $green, $blue))
                    }
                }
            }

            # CreateIconIndirect returns an independent native HICON. This
            # avoids both GDI+ transparent-pixel noise and a handle lifetime
            # tied to a managed Icon object in a refresh runspace.
            $colorBitmapHandle = $bitmap.GetHbitmap([System.Drawing.Color]::Transparent)
            $maskBitmap = [System.Drawing.Bitmap]::new($iconDimension, $iconDimension, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $maskGraphics = [System.Drawing.Graphics]::FromImage($maskBitmap)
            try {
                $maskGraphics.Clear([System.Drawing.Color]::Black)
                $maskBitmapHandle = $maskBitmap.GetHbitmap()
            } finally {
                $maskGraphics.Dispose()
                $maskBitmap.Dispose()
            }
            $iconHandle = [CodexPlusNativeTaskbarIcon]::CreateIndependentIcon($colorBitmapHandle, $maskBitmapHandle)
            [CodexPlusNativeTaskbarIcon]::CacheIcon($cacheKey, $iconHandle)
            $script:CodexPlusAgentTaskbarIconHandles[$cacheKey] = $iconHandle
        } finally {
            if ($needsInputImage) { $needsInputImage.Dispose() }
            if ($workingGearImage) { $workingGearImage.Dispose() }
            if ($dotFill) { $dotFill.Dispose() }
            $graphics.Dispose()
            $bitmap.Dispose()
            if ($baseIconOwned -and $baseIcon -is [System.IDisposable]) {
                $baseIcon.Dispose()
            }
        }
        return [IntPtr]$iconHandle
    } catch {
        return [IntPtr]::Zero
    }
}

function Get-CodexPlusUnreadTaskbarOverlayIconHandle {
    param(
        [ValidateRange(0,99)][int]$UnreadCount,
        [ValidateRange(16,256)][int]$IconSize = 16
    )

    if (-not $script:CodexPlusTaskbarOverlayIconHandles) { $script:CodexPlusTaskbarOverlayIconHandles = @{} }
    $count = [Math]::Min(99, [Math]::Max(0, $UnreadCount))
    $cacheKey = 'unread-overlay-{0}|size-{1}' -f $count, $IconSize
    if ($script:CodexPlusTaskbarOverlayIconHandles.ContainsKey($cacheKey)) {
        return [IntPtr]$script:CodexPlusTaskbarOverlayIconHandles[$cacheKey]
    }

    try {
        Add-Type -AssemblyName System.Drawing
        if (-not ('CodexPlusTaskbarOverlayNative' -as [type])) {
            Add-Type @'
using System;
using System.Runtime.InteropServices;

[ComImport]
[Guid("56FDF344-FD6D-11D0-958A-006097C9A090")]
[ClassInterface(ClassInterfaceType.None)]
public class CodexPlusTaskbarListClass { }

[ComImport]
[Guid("EA1AFB91-9E28-4B86-90E9-9E9F8A5EEFAF")]
[InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface CodexPlusTaskbarList3 {
    [PreserveSig] int HrInit();
    [PreserveSig] int AddTab(IntPtr hwnd);
    [PreserveSig] int DeleteTab(IntPtr hwnd);
    [PreserveSig] int ActivateTab(IntPtr hwnd);
    [PreserveSig] int SetActiveAlt(IntPtr hwnd);
    [PreserveSig] int MarkFullscreenWindow(IntPtr hwnd, [MarshalAs(UnmanagedType.Bool)] bool fullscreen);
    [PreserveSig] int SetProgressValue(IntPtr hwnd, ulong completed, ulong total);
    [PreserveSig] int SetProgressState(IntPtr hwnd, uint state);
    [PreserveSig] int RegisterTab(IntPtr hwndTab, IntPtr hwndMDI);
    [PreserveSig] int UnregisterTab(IntPtr hwndTab);
    [PreserveSig] int SetTabOrder(IntPtr hwndTab, IntPtr hwndInsertBefore);
    [PreserveSig] int SetTabActive(IntPtr hwndTab, IntPtr hwndMDI, uint reserved);
    [PreserveSig] int ThumbBarAddButtons(IntPtr hwnd, uint buttonCount, IntPtr buttons);
    [PreserveSig] int ThumbBarUpdateButtons(IntPtr hwnd, uint buttonCount, IntPtr buttons);
    [PreserveSig] int ThumbBarSetImageList(IntPtr hwnd, IntPtr imageList);
    [PreserveSig] int SetOverlayIcon(IntPtr hwnd, IntPtr icon, [MarshalAs(UnmanagedType.LPWStr)] string description);
    [PreserveSig] int SetThumbnailTooltip(IntPtr hwnd, [MarshalAs(UnmanagedType.LPWStr)] string tooltip);
    [PreserveSig] int SetThumbnailClip(IntPtr hwnd, IntPtr rect);
}

public static class CodexPlusTaskbarOverlayNative {
    public static int SetOverlayIcon(IntPtr hwnd, IntPtr icon, string description) {
        var taskbar = (CodexPlusTaskbarList3)new CodexPlusTaskbarListClass();
        try {
            var init = taskbar.HrInit();
            if (init != 0) return init;
            return taskbar.SetOverlayIcon(hwnd, icon, description);
        } finally {
            Marshal.ReleaseComObject(taskbar);
        }
    }

}
'@
        }

        $bitmap = [System.Drawing.Bitmap]::new($IconSize, $IconSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        $background = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(245, 38, 37, 45))
        $foreground = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::White)
        $fontSize = if ($count -lt 10) { [float](30.0 * ($IconSize / 40.0)) } else { [float](20.0 * ($IconSize / 40.0)) }
        $font = [System.Drawing.Font]::new('Segoe UI', $fontSize, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $format = [System.Drawing.StringFormat]::new()
        $iconHandle = [IntPtr]::Zero
        try {
            $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
            $graphics.Clear([System.Drawing.Color]::Transparent)
            $badgeRect = [System.Drawing.RectangleF]::new(0.5, 0.5, [float]($IconSize - 1.0), [float]($IconSize - 1.0))
            $graphics.FillEllipse($background, $badgeRect)
            $format.Alignment = [System.Drawing.StringAlignment]::Center
            $format.LineAlignment = [System.Drawing.StringAlignment]::Center
            $graphics.DrawString([string]$count, $font, $foreground, $badgeRect, $format)

            $colorBitmapHandle = $bitmap.GetHbitmap([System.Drawing.Color]::Transparent)
            $maskBitmap = [System.Drawing.Bitmap]::new($IconSize, $IconSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $maskGraphics = [System.Drawing.Graphics]::FromImage($maskBitmap)
            try {
                $maskGraphics.Clear([System.Drawing.Color]::Black)
                $maskBitmapHandle = $maskBitmap.GetHbitmap()
            } finally {
                $maskGraphics.Dispose()
                $maskBitmap.Dispose()
            }
            $iconHandle = [CodexPlusNativeTaskbarIcon]::CreateIndependentIcon($colorBitmapHandle, $maskBitmapHandle)
            if ($iconHandle -ne [IntPtr]::Zero) {
                $script:CodexPlusTaskbarOverlayIconHandles[$cacheKey] = $iconHandle
            }
            return $iconHandle
        } finally {
            $format.Dispose()
            $font.Dispose()
            $foreground.Dispose()
            $background.Dispose()
            $graphics.Dispose()
            $bitmap.Dispose()
        }
    } catch {
        return [IntPtr]::Zero
    }
}

function Get-CodexPlusWorkingTaskbarOverlayIconHandle {
    param(
        [ValidateRange(0,99)][int]$UnreadCount = 0,
        [ValidateRange(16,256)][int]$IconSize = 16
    )

    if (-not $script:CodexPlusTaskbarOverlayIconHandles) { $script:CodexPlusTaskbarOverlayIconHandles = @{} }
    $count = [Math]::Min(99, [Math]::Max(0, $UnreadCount))
    $cacheKey = 'working-overlay-{0}|size-{1}' -f $count, $IconSize
    if ($script:CodexPlusTaskbarOverlayIconHandles.ContainsKey($cacheKey)) {
        return [IntPtr]$script:CodexPlusTaskbarOverlayIconHandles[$cacheKey]
    }

    try {
        Add-Type -AssemblyName System.Drawing
        $bitmap = [System.Drawing.Bitmap]::new($IconSize, $IconSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        try {
            $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
            $graphics.Clear([System.Drawing.Color]::Transparent)

            if ($count -gt 0) {
                $background = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(245, 38, 37, 45))
                $foreground = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::White)
                $fontSize = if ($count -lt 10) { [float](30.0 * ($IconSize / 40.0)) } else { [float](20.0 * ($IconSize / 40.0)) }
                $font = [System.Drawing.Font]::new('Segoe UI', $fontSize, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
                $format = [System.Drawing.StringFormat]::new()
                try {
                    $badgeRect = [System.Drawing.RectangleF]::new(0.5, 0.5, [float]($IconSize - 1.0), [float]($IconSize - 1.0))
                    $graphics.FillEllipse($background, $badgeRect)
                    $format.Alignment = [System.Drawing.StringAlignment]::Center
                    $format.LineAlignment = [System.Drawing.StringAlignment]::Center
                    $graphics.DrawString([string]$count, $font, $foreground, $badgeRect, $format)
                } finally {
                    $format.Dispose()
                    $font.Dispose()
                    $foreground.Dispose()
                    $background.Dispose()
                }
            }

            $tealBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 16, 185, 129))
            try {
                $tealSize = [Math]::Max(4, [int][Math]::Round($IconSize * 0.375))
                $graphics.FillEllipse($tealBrush, 1, 1, $tealSize, $tealSize)
            } finally {
                $tealBrush.Dispose()
            }

            $colorBitmapHandle = $bitmap.GetHbitmap([System.Drawing.Color]::Transparent)
            $maskBitmap = [System.Drawing.Bitmap]::new($IconSize, $IconSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $maskGraphics = [System.Drawing.Graphics]::FromImage($maskBitmap)
            try {
                $maskGraphics.Clear([System.Drawing.Color]::Black)
                $maskBitmapHandle = $maskBitmap.GetHbitmap()
            } finally {
                $maskGraphics.Dispose()
                $maskBitmap.Dispose()
            }
            $iconHandle = [CodexPlusNativeTaskbarIcon]::CreateIndependentIcon($colorBitmapHandle, $maskBitmapHandle)
            if ($iconHandle -ne [IntPtr]::Zero) {
                $script:CodexPlusTaskbarOverlayIconHandles[$cacheKey] = $iconHandle
            }
            return $iconHandle
        } finally {
            $graphics.Dispose()
            $bitmap.Dispose()
        }
    } catch {
        return [IntPtr]::Zero
    }
}

function Get-CodexPlusTaskbarAppUserModelId {
    param(
        [switch]$AgentWindow,
        [AllowEmptyString()][string]$AgentSeed = ''
    )

    if (-not $AgentWindow) {
        # Keep the runtime identity separate from the static desktop pin.
        return 'OpenAI.Codex.Plus'
    }

    # Give each agent task its own Shell group so its colored icon is not
    # hidden by the shared Codex taskbar button.
    $safeAgentSeed = [regex]::Replace(([string]$AgentSeed).Trim(), '[^A-Za-z0-9._-]', '_')
    if (-not $safeAgentSeed) { $safeAgentSeed = 'codex-agent' }
    return 'OpenAI.Codex.Plus.Agent.{0}' -f $safeAgentSeed
}

function Get-CodexPlusTaskbarIconResource {
    param([Parameter(Mandatory)][IntPtr]$IconHandle)

    if ($IconHandle -eq [IntPtr]::Zero) { return $null }
    try {
        Add-Type -AssemblyName System.Drawing
        $icon = [System.Drawing.Icon]::FromHandle($IconHandle)
        $bitmap = $icon.ToBitmap()
        $iconWidth = [int]$bitmap.Width
        $iconHeight = [int]$bitmap.Height
        $pngStream = [IO.MemoryStream]::new()
        try {
            $bitmap.Save($pngStream, [System.Drawing.Imaging.ImageFormat]::Png)
            $pngBytes = $pngStream.ToArray()
        } finally {
            $pngStream.Dispose()
            $bitmap.Dispose()
        }

        # Icon.Save() can serialize the source artwork for an HICON created by
        # CreateIconIndirect instead of the icon's rendered pixels. The taskbar
        # relaunch resource must preserve the current working/needs-input image,
        # so package the rendered PNG in a single-image ICO container.
        $bytes = [byte[]]::new(22 + $pngBytes.Length)
        [BitConverter]::GetBytes([uint16]1).CopyTo($bytes, 2) # image type: ICO
        [BitConverter]::GetBytes([uint16]1).CopyTo($bytes, 4) # one image
        $bytes[6] = if ($iconWidth -ge 256) { 0 } else { [byte]$iconWidth }
        $bytes[7] = if ($iconHeight -ge 256) { 0 } else { [byte]$iconHeight }
        [BitConverter]::GetBytes([uint16]1).CopyTo($bytes, 10) # planes
        [BitConverter]::GetBytes([uint16]32).CopyTo($bytes, 12) # bits per pixel
        [BitConverter]::GetBytes([uint32]$pngBytes.Length).CopyTo($bytes, 14)
        [BitConverter]::GetBytes([uint32]22).CopyTo($bytes, 18)
        [Buffer]::BlockCopy($pngBytes, 0, $bytes, 22, $pngBytes.Length)
        $algorithm = [Security.Cryptography.SHA256]::Create()
        try {
            $hash = ([BitConverter]::ToString($algorithm.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
        } finally {
            $algorithm.Dispose()
        }
        $iconRoot = Join-Path $env:LOCALAPPDATA 'Codex Plus\taskbar-icons'
        if (-not (Test-Path -LiteralPath $iconRoot -PathType Container)) {
            [void](New-Item -ItemType Directory -Path $iconRoot -Force)
        }
        # Always publish a fresh resource path. Windows Explorer can retain a
        # Shell icon cache entry for a stable AppUserModelId even after the
        # window HICON has changed, so reusing the hash-based path can keep the
        # old working artwork visible in the taskbar.
        $resourceToken = [guid]::NewGuid().ToString('N')
        $iconPath = Join-Path $iconRoot ('{0}-{1}.ico' -f $hash, $resourceToken)
        [IO.File]::WriteAllBytes($iconPath, $bytes)
        return ('{0},0' -f $iconPath)
    } catch {
        return $null
    }
}

function Set-CodexNativeWindowTaskbarIdentity {
    param(
        [Parameter(Mandatory)][IntPtr]$WindowHandle,
        [Parameter(Mandatory)][string]$AppUserModelId,
        [Parameter(Mandatory)][string]$IconResource
    )

    if ($WindowHandle -eq [IntPtr]::Zero -or
        [string]::IsNullOrWhiteSpace($AppUserModelId) -or
        [string]::IsNullOrWhiteSpace($IconResource)) { return $false }
    if (-not ('CodexPlusTaskbarWindowProperties' -as [type])) {
        Add-Type @'
using System;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential)]
public struct CodexPlusPropertyKey {
    public Guid FormatId;
    public uint PropertyId;
}

[StructLayout(LayoutKind.Explicit, Size = 24)]
public struct CodexPlusPropVariant {
    [FieldOffset(0)] public ushort VariantType;
    [FieldOffset(8)] public IntPtr StringValue;
}

[ComImport]
[Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99")]
[InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface CodexPlusPropertyStore {
    [PreserveSig] int GetCount(out uint count);
    [PreserveSig] int GetAt(uint index, out CodexPlusPropertyKey key);
    [PreserveSig] int GetValue(ref CodexPlusPropertyKey key, out CodexPlusPropVariant value);
    [PreserveSig] int SetValue(ref CodexPlusPropertyKey key, ref CodexPlusPropVariant value);
    [PreserveSig] int Commit();
}

public static class CodexPlusTaskbarWindowProperties {
    private static readonly Guid PropertyStoreIid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
    private static readonly Guid AppUserModelFmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");

    [DllImport("shell32.dll", PreserveSig = true)]
    private static extern int SHGetPropertyStoreForWindow(IntPtr hwnd, ref Guid riid, out CodexPlusPropertyStore propertyStore);
    [DllImport("ole32.dll")]
    private static extern int PropVariantClear(ref CodexPlusPropVariant value);

    private static int SetString(CodexPlusPropertyStore store, uint propertyId, string text) {
        var key = new CodexPlusPropertyKey { FormatId = AppUserModelFmtid, PropertyId = propertyId };
        var value = new CodexPlusPropVariant { VariantType = 31, StringValue = Marshal.StringToCoTaskMemUni(text) };
        try { return store.SetValue(ref key, ref value); }
        finally { PropVariantClear(ref value); }
    }

    public static string ReadString(IntPtr hwnd, uint propertyId) {
        var iid = PropertyStoreIid;
        CodexPlusPropertyStore store;
        Marshal.ThrowExceptionForHR(SHGetPropertyStoreForWindow(hwnd, ref iid, out store));
        try {
            var key = new CodexPlusPropertyKey { FormatId = AppUserModelFmtid, PropertyId = propertyId };
            CodexPlusPropVariant value;
            Marshal.ThrowExceptionForHR(store.GetValue(ref key, out value));
            try { return value.VariantType == 31 ? Marshal.PtrToStringUni(value.StringValue) : null; }
            finally { PropVariantClear(ref value); }
        } finally { Marshal.ReleaseComObject(store); }
    }

    public static int SetTaskbarIdentity(IntPtr hwnd, string appUserModelId, string iconResource, string relaunchCommand) {
        var iid = PropertyStoreIid;
        CodexPlusPropertyStore store;
        var result = SHGetPropertyStoreForWindow(hwnd, ref iid, out store);
        if (result < 0) return result;
        try {
            // Supply the complete relaunch identity before assigning the group.
            // An icon resource alone does not describe a relaunchable application.
            result = SetString(store, 2, relaunchCommand);
            if (result < 0) return result;
            result = SetString(store, 4, "Codex Plus");
            if (result < 0) return result;
            result = SetString(store, 3, iconResource);
            if (result < 0) return result;
            result = SetString(store, 5, appUserModelId);
            if (result < 0) return result;
            return store.Commit();
        } finally { Marshal.ReleaseComObject(store); }
    }
}
'@
    }

    try {
        $relaunchCommand = '"{0}" "{1}" "shared"' -f (Join-Path $env:SystemRoot 'System32\wscript.exe'), (Join-Path (Get-CodexPlusRuntimeRoot) 'launch-codex-plus.vbs')
        $result = [CodexPlusTaskbarWindowProperties]::SetTaskbarIdentity($WindowHandle, $AppUserModelId, $IconResource, $relaunchCommand)
        $observedResource = [CodexPlusTaskbarWindowProperties]::ReadString($WindowHandle, 3)
        $observedIdentity = [CodexPlusTaskbarWindowProperties]::ReadString($WindowHandle, 5)
        $verified = $result -eq 0 -and $observedResource -eq $IconResource -and $observedIdentity -eq $AppUserModelId
        if (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue) {
            Write-ManagerLog -Event 'taskbar-identity-readback' -Fields @{
                window_handle=$WindowHandle; hresult=$result; verified=[bool]$verified
                requested_resource=$IconResource; observed_resource=$observedResource
                requested_identity=$AppUserModelId; observed_identity=$observedIdentity
                shell_visual_verified=$false
            }
        }
        return $verified
    } catch {
        if (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue) {
            Write-ManagerLog -Event 'taskbar-identity-error' -Fields @{ window_handle=$WindowHandle; error=$_.Exception.Message }
        }
        return $false
    }
}

function Set-CodexNativeWindowTaskbarOverlay {
    param(
        [Parameter(Mandatory)][IntPtr]$WindowHandle,
        [ValidateRange(0,100000)][int]$UnreadCount = 0,
        [hashtable]$StateMap = $null
    )

    if ($WindowHandle -eq [IntPtr]::Zero) { return $false }
    if (-not $StateMap) {
        if (-not $script:CodexPlusNativeTaskbarOverlayWindowStates) { $script:CodexPlusNativeTaskbarOverlayWindowStates = @{} }
        $StateMap = $script:CodexPlusNativeTaskbarOverlayWindowStates
    }
    if (-not ('CodexPlusNativeTaskbarIcon' -as [type])) {
        Get-CodexPlusAgentTaskbarIconHandle -InitializeOnly | Out-Null
    }
    if (-not ('CodexPlusTaskbarOverlayNative' -as [type])) {
        Get-CodexPlusUnreadTaskbarOverlayIconHandle -UnreadCount 1 | Out-Null
    }

    $count = [Math]::Min(99, [Math]::Max(0, $UnreadCount))
    $stateKey = 'overlay:{0}' -f [string][int64]$WindowHandle
    $desiredState = if ($count -gt 0) { 'unread-{0}' -f $count } else { 'clear' }
    if ($StateMap.ContainsKey($stateKey) -and [string]$StateMap[$stateKey] -eq $desiredState) { return $false }

    $smallSize = [CodexPlusNativeTaskbarIcon]::GetWindowIconSize($WindowHandle, $false)
    $iconHandle = if ($count -gt 0) {
        Get-CodexPlusUnreadTaskbarOverlayIconHandle -UnreadCount $count -IconSize $smallSize
    } else {
        [IntPtr]::Zero
    }
    if ($count -gt 0 -and $iconHandle -eq [IntPtr]::Zero) { return $false }
    $description = if ($count -eq 1) { '1 unread thread' } elseif ($count -gt 1) { '{0} unread threads' -f $count } else { 'No unread threads' }
    try {
        $result = [CodexPlusTaskbarOverlayNative]::SetOverlayIcon($WindowHandle, $iconHandle, $description)
        if (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue) {
            Write-ManagerLog -Event 'taskbar-overlay-applied' -Fields @{
                window_handle=$WindowHandle; previous_state=$StateMap[$stateKey]; state=$desiredState
                working=$false; unread_count=$count; icon_handle=[int64]$iconHandle
                hresult=$result; applied=($result -eq 0); shell_visual_verified=$false
            }
        }
        if ($result -ne 0) { return $false }
        $StateMap[$stateKey] = $desiredState
        return $true
    } catch {
        return $false
    }
}

function Write-CodexNativeTaskbarIconChangeLog {
    param(
        [Parameter(Mandatory)][IntPtr]$WindowHandle,
        [Parameter(Mandatory)][string]$State,
        [Parameter(Mandatory)][string]$Reason,
        [Parameter(Mandatory)][IntPtr]$RequestedSmallIcon,
        [Parameter(Mandatory)][IntPtr]$RequestedLargeIcon,
        [Parameter(Mandatory)][IntPtr]$PreviousSmallIcon,
        [Parameter(Mandatory)][IntPtr]$PreviousLargeIcon,
        [Parameter(Mandatory)][IntPtr]$ObservedSmallIcon,
        [Parameter(Mandatory)][IntPtr]$ObservedLargeIcon,
        [Parameter(Mandatory)][bool]$Applied
    )

    if (-not (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue)) { return }
    Write-ManagerLog -Event 'taskbar-native-icon-change' -Fields @{
        window_handle=$WindowHandle
        state=$State
        reason=$Reason
        applied=$Applied
        previous_small_icon=[int64]$PreviousSmallIcon
        previous_large_icon=[int64]$PreviousLargeIcon
        requested_small_icon=[int64]$RequestedSmallIcon
        requested_large_icon=[int64]$RequestedLargeIcon
        observed_small_icon=[int64]$ObservedSmallIcon
        observed_large_icon=[int64]$ObservedLargeIcon
        observed_matches_requested=([bool]($ObservedSmallIcon -eq $RequestedSmallIcon -and $ObservedLargeIcon -eq $RequestedLargeIcon))
    }
}

function Write-CodexTaskbarIconUpdateLog {
    param(
        [Parameter(Mandatory)][IntPtr]$WindowHandle,
        [Parameter(Mandatory)][string]$State,
        [AllowEmptyString()][string]$IconResource = '',
        [Parameter(Mandatory)][bool]$IdentityApplied,
        [Parameter(Mandatory)][bool]$IconNotificationSent
    )

    if (-not (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue)) { return }
    Write-ManagerLog -Event 'taskbar-icon-updated-in-place' -Fields @{
        window_handle=$WindowHandle
        state=$State
        icon_resource=$IconResource
        identity_applied=$IdentityApplied
        icon_notification_sent=$IconNotificationSent
        fresh_icon_resource=([bool]($IconResource -match '-[0-9a-f]{32}\.ico,0$'))
    }
}

function Set-CodexNativeWindowTaskbarIcon {
    param(
        [Parameter(Mandatory)][IntPtr]$WindowHandle,
        [switch]$AgentWindow,
        [AllowEmptyString()][string]$AgentSeed = 'codex-agent',
        [switch]$NeedsInput,
        [switch]$ClearNeedsInput,
        [switch]$Working,
        [switch]$ClearWorking,
        [ValidateRange(0,100000)][int]$UnreadCount = 0,
        [switch]$ClearUnread,
        [hashtable]$StateMap = $null
    )

    if ($WindowHandle -eq [IntPtr]::Zero) {
        return $false
    }

    if (-not $StateMap) {
        if (-not $script:CodexPlusNativeTaskbarWindowStates) { $script:CodexPlusNativeTaskbarWindowStates = @{} }
        $StateMap = $script:CodexPlusNativeTaskbarWindowStates
    }
    $normalizedSeed = ([string]$AgentSeed).Trim()
    if (-not $normalizedSeed) { $normalizedSeed = 'codex-agent' }
    # The manager can receive the first renderer state before any native icon
    # helper has initialized the C# type in its runspace. Initialize it before
    # every branch that reads the current window icon or its DPI sizes.
    if (-not ('CodexPlusNativeTaskbarIcon' -as [type])) {
        Get-CodexPlusAgentTaskbarIconHandle -AgentSeed $normalizedSeed -InitializeOnly | Out-Null
    }
    $stateKey = [string][int64]$WindowHandle
    $hasTrackedState = $StateMap.ContainsKey($stateKey)
    $previousTaskbarState = if ($hasTrackedState) { [string]$StateMap[$stateKey] } else { '' }
    $overlayStateKey = 'overlay:{0}' -f $stateKey
    $hasTrackedOverlayState = $StateMap.ContainsKey($overlayStateKey)
    $previousUnreadCount = 0
    if ($hasTrackedOverlayState -and [string]$StateMap[$overlayStateKey] -match '^(?:working-)?unread-(\d+)$') {
        $previousUnreadCount = [Math]::Max(0, [int]$matches[1])
    }
    $effectiveUnreadCount = if ($UnreadCount -gt 0) {
        [Math]::Min(99, $UnreadCount)
    } elseif ($ClearUnread) {
        0
    } else {
        $previousUnreadCount
    }
    $overlayApplied = $false
    if (-not $AgentWindow -and
        -not $NeedsInput -and -not $ClearNeedsInput -and -not $Working -and -not $ClearWorking -and -not $hasTrackedState) {
        # A title-only refresh can arrive before the manager has an
        # authoritative taskbar state. Leave the window's current icon alone.
        if ($UnreadCount -gt 0 -or $ClearUnread) {
            $overlayApplied = Set-CodexNativeWindowTaskbarOverlay `
                -WindowHandle $WindowHandle `
                -UnreadCount $effectiveUnreadCount `
                -StateMap $StateMap
        }
        if ($overlayApplied -and (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue)) {
            Write-ManagerLog -Event 'taskbar-icon-changed' -Fields @{
                window_handle=$WindowHandle
                agent_window=[bool]$AgentWindow
                previous_state=$previousTaskbarState
                state=$previousTaskbarState
                icon_applied=$false
                overlay_applied=$true
                identity_applied=$false
                icon_notification_sent=$false
                unread_count=[int]$effectiveUnreadCount
                needs_input=$false
                working=$false
            }
        }
        return $overlayApplied
    }
    $previousNeedsInput = $hasTrackedState -and ([string]$StateMap[$stateKey] -match 'needs-input')
    $effectiveNeedsInput = if ($NeedsInput) {
        $true
    } elseif ($ClearNeedsInput) {
        $false
    } else {
        $previousNeedsInput
    }
    $previousWorking = $hasTrackedState -and ([string]$StateMap[$stateKey] -match 'working')
    $effectiveWorking = if ($Working) {
        $true
    } elseif ($ClearWorking) {
        $false
    } else {
        $previousWorking
    }
    if ($effectiveNeedsInput) { $effectiveWorking = $false }
    $baseDesiredState = if ($AgentWindow) {
        if ($effectiveNeedsInput) { 'agent-needs-input' } elseif ($effectiveWorking) { 'agent-working' } else { 'agent' }
    } elseif ($effectiveNeedsInput) {
        'needs-input'
    } elseif ($effectiveWorking) {
        'working'
    } else {
        'base'
    }
    $desiredState = $baseDesiredState
    $iconStateChanged = -not $hasTrackedState -or ([string]$StateMap[$stateKey] -ne $desiredState)
    $noAgentAccent = -not [bool]$AgentWindow
    $applied = $false
    $taskbarIconNotificationSent = $false
    $taskbarIdentityApplied = $false
    $iconResource = ''
    if (-not $AgentWindow -and $desiredState -eq 'base') {
        # Apply the base icon explicitly instead of clearing WM_SETICON. The
        # taskbar can retain the previous RelaunchIconResource after a working
        # icon was applied, so merely clearing the native window icon leaves a
        # stale processing icon in the shell.
        $largeSize = [CodexPlusNativeTaskbarIcon]::GetWindowIconSize($WindowHandle, $true)
        $smallSize = [CodexPlusNativeTaskbarIcon]::GetWindowIconSize($WindowHandle, $false)
        $baseIconHandles = @{}
        foreach ($size in @($smallSize, $largeSize) | Select-Object -Unique) {
            $baseIconHandles[$size] = Get-CodexPlusAgentTaskbarIconHandle `
                -AgentSeed $normalizedSeed `
                -NoAgentAccent `
                -IconSize $size
        }
        $baseIconHandle = [IntPtr]$baseIconHandles[$largeSize]
        $baseSmallIconHandle = [IntPtr]$baseIconHandles[$smallSize]
        if ($baseIconHandle -eq [IntPtr]::Zero -or $baseSmallIconHandle -eq [IntPtr]::Zero) {
            return $false
        }

        $previousLargeIcon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($WindowHandle, $true)
        $previousSmallIcon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($WindowHandle, $false)
        if ($previousLargeIcon -ne $baseIconHandle -or $previousSmallIcon -ne $baseSmallIconHandle) {
            $applied = [CodexPlusNativeTaskbarIcon]::SetWindowIcons($WindowHandle, $baseSmallIconHandle, $baseIconHandle)
            $observedLargeIcon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($WindowHandle, $true)
            $observedSmallIcon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($WindowHandle, $false)
            Write-CodexNativeTaskbarIconChangeLog `
                -WindowHandle $WindowHandle `
                -State $desiredState `
                -Reason 'base-icon-set' `
                -RequestedSmallIcon $baseSmallIconHandle `
                -RequestedLargeIcon $baseIconHandle `
                -PreviousSmallIcon $previousSmallIcon `
                -PreviousLargeIcon $previousLargeIcon `
                -ObservedSmallIcon $observedSmallIcon `
                -ObservedLargeIcon $observedLargeIcon `
                -Applied ([bool]$applied)
        }
        $taskbarIconUpdateNeeded = $applied
        if ($taskbarIconUpdateNeeded) {
            $appUserModelId = Get-CodexPlusTaskbarAppUserModelId
            $iconResource = Get-CodexPlusTaskbarIconResource -IconHandle $baseIconHandle
            if ($appUserModelId -and $iconResource) {
                $taskbarIdentityApplied = Set-CodexNativeWindowTaskbarIdentity `
                    -WindowHandle $WindowHandle `
                    -AppUserModelId $appUserModelId `
                    -IconResource $iconResource
            }
        }
    } else {
        if (-not ('CodexPlusNativeTaskbarIcon' -as [type])) {
            Get-CodexPlusAgentTaskbarIconHandle -AgentSeed $normalizedSeed -InitializeOnly | Out-Null
        }
        $largeSize = [CodexPlusNativeTaskbarIcon]::GetWindowIconSize($WindowHandle, $true)
        $smallSize = [CodexPlusNativeTaskbarIcon]::GetWindowIconSize($WindowHandle, $false)
        $iconHandles = @{}
        foreach ($size in @($smallSize, $largeSize) | Select-Object -Unique) {
            $iconHandles[$size] = Get-CodexPlusAgentTaskbarIconHandle `
                -AgentSeed $normalizedSeed `
                -NoAgentAccent:$noAgentAccent `
                -NeedsInput:$effectiveNeedsInput `
                -Working:$effectiveWorking `
                -IconSize $size
        }
        $iconHandle = [IntPtr]$iconHandles[$largeSize]
        $smallIconHandle = [IntPtr]$iconHandles[$smallSize]
        if ($iconHandle -eq [IntPtr]::Zero -or $smallIconHandle -eq [IntPtr]::Zero) {
            return $false
        }

        # Electron can replace WM_SETICON after our last update. The cached state
        # alone is not proof that the window still has the requested native icon.
        $previousLargeIcon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($WindowHandle, $true)
        $previousSmallIcon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($WindowHandle, $false)
        if ($previousLargeIcon -ne $iconHandle -or $previousSmallIcon -ne $smallIconHandle) {
            $applied = [CodexPlusNativeTaskbarIcon]::SetWindowIcons($WindowHandle, $smallIconHandle, $iconHandle)
            $observedLargeIcon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($WindowHandle, $true)
            $observedSmallIcon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($WindowHandle, $false)
            Write-CodexNativeTaskbarIconChangeLog `
                -WindowHandle $WindowHandle `
                -State $desiredState `
                -Reason 'state-icon-set' `
                -RequestedSmallIcon $smallIconHandle `
                -RequestedLargeIcon $iconHandle `
                -PreviousSmallIcon $previousSmallIcon `
                -PreviousLargeIcon $previousLargeIcon `
                -ObservedSmallIcon $observedSmallIcon `
                -ObservedLargeIcon $observedLargeIcon `
                -Applied ([bool]$applied)
        }
        # Agent working state is composed into the main taskbar HICON above.
        # Keep the Shell overlay API reserved for unread-count badges.
        $taskbarIconUpdateNeeded = $applied -or $iconStateChanged
        if ($taskbarIconUpdateNeeded) {
            $appUserModelId = Get-CodexPlusTaskbarAppUserModelId -AgentWindow:$AgentWindow -AgentSeed $normalizedSeed
            $iconResource = Get-CodexPlusTaskbarIconResource -IconHandle $iconHandle
            if ($appUserModelId -and $iconResource) {
                $taskbarIdentityApplied = Set-CodexNativeWindowTaskbarIdentity `
                    -WindowHandle $WindowHandle `
                    -AppUserModelId $appUserModelId `
                    -IconResource $iconResource
            }
        }
    }
    if ($taskbarIconUpdateNeeded) {
        # The first WM_SETICON is sent before the relaunch resource changes.
        # Shell can resolve that notification against the previous resource.
        # Publish a native icon notification after the property store has been
        # updated, for both working and idle states. The taskbar button itself
        # stays registered, so Explorer keeps its existing position.
        $finalSmallIcon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($WindowHandle, $false)
        $finalLargeIcon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($WindowHandle, $true)
        # Re-send WM_SETICON after updating the Shell properties. Never remove
        # and re-add the taskbar button; that makes Explorer move its position.
        $taskbarIconNotificationSent = [CodexPlusNativeTaskbarIcon]::SetWindowIcons($WindowHandle, $finalSmallIcon, $finalLargeIcon)
        if (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue) {
            Write-ManagerLog -Event 'taskbar-post-identity-icon-notification' -Fields @{
                window_handle=$WindowHandle
                state=$desiredState
                applied=[bool]$taskbarIconNotificationSent
                small_icon=[int64]$finalSmallIcon
                large_icon=[int64]$finalLargeIcon
            }
        }
        Write-CodexTaskbarIconUpdateLog `
            -WindowHandle $WindowHandle `
            -State $desiredState `
            -IconResource $iconResource `
            -IdentityApplied ([bool]$taskbarIdentityApplied) `
            -IconNotificationSent ([bool]$taskbarIconNotificationSent)
    }
    if ($UnreadCount -gt 0 -or $ClearUnread -or $iconStateChanged) {
        $overlayApplied = Set-CodexNativeWindowTaskbarOverlay `
            -WindowHandle $WindowHandle `
            -UnreadCount $effectiveUnreadCount `
            -StateMap $StateMap
    }
    $StateMap[$stateKey] = $desiredState
    $taskbarChanged = $applied -or $overlayApplied -or $taskbarIconNotificationSent -or $taskbarIdentityApplied -or $iconStateChanged
    if ($taskbarChanged -and (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue)) {
        Write-ManagerLog -Event 'taskbar-icon-changed' -Fields @{
            window_handle=$WindowHandle
            agent_window=[bool]$AgentWindow
            previous_state=$previousTaskbarState
            state=$desiredState
            icon_applied=[bool]$applied
            overlay_applied=[bool]$overlayApplied
            identity_applied=[bool]$taskbarIdentityApplied
            icon_notification_sent=[bool]$taskbarIconNotificationSent
            icon_resource=$iconResource
            unread_count=[int]$effectiveUnreadCount
            needs_input=[bool]$effectiveNeedsInput
            working=[bool]$effectiveWorking
        }
    }
    return ($applied -or $overlayApplied -or $taskbarIconNotificationSent -or $taskbarIdentityApplied)
}

function Set-CodexNativeWindowTitleForProcessWindow {
    param(
        [Parameter(Mandatory)]$Process,
        [Parameter(Mandatory)][IntPtr]$WindowHandle,
        [Parameter(Mandatory)][IntPtr]$PrimaryWindowHandle,
        [int]$ProcessOrdinal = 0,
        [switch]$AgentWindow,
        [switch]$NeedsInput,
        [switch]$ClearNeedsInput,
        [switch]$Working,
        [switch]$ClearWorking,
        [ValidateRange(0,100000)][int]$UnreadCount = 0,
        [switch]$ClearUnread,
        [hashtable]$StateMap = $null,
        [AllowEmptyString()][string]$AgentTitle = '',
        [AllowEmptyString()][string]$AgentSeed = 'codex-agent'
    )

    if ($WindowHandle -eq [IntPtr]::Zero) {
        return $false
    }

    if (-not $script:CodexPlusWindowTitleOrdinals) {
        $script:CodexPlusWindowTitleOrdinals = @{}
    }

    $windowOrdinal = Get-CodexWindowTitleOrdinal `
        -Process $Process `
        -WindowHandle $WindowHandle `
        -PrimaryWindowHandle $PrimaryWindowHandle `
        -ProcessOrdinal $ProcessOrdinal
    $desiredTitle = Get-CodexDesiredWindowTitle -Ordinal $windowOrdinal -AgentTitle $AgentTitle
    Set-CodexNativeWindowTaskbarIcon `
        -WindowHandle $WindowHandle `
        -AgentWindow:$AgentWindow `
        -NeedsInput:$NeedsInput `
        -ClearNeedsInput:$ClearNeedsInput `
        -Working:$Working `
        -ClearWorking:$ClearWorking `
        -UnreadCount $UnreadCount `
        -ClearUnread:$ClearUnread `
        -StateMap $StateMap `
        -AgentSeed $AgentSeed | Out-Null
    if ((Get-CodexNativeWindowTitle -WindowHandle $WindowHandle) -eq $desiredTitle) {
        return $false
    }

    return Set-CodexNativeWindowTitle -WindowHandle $WindowHandle -Title $desiredTitle
}

function Get-CodexNativeWindowTitle {
    param([Parameter(Mandatory)][IntPtr]$WindowHandle)

    if (-not ('CodexPlusNativeWindows' -as [type])) {
        Add-Type @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class CodexPlusNativeWindows {
    private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumWindowsProc callback, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool EnumDesktopWindows(IntPtr hDesktop, EnumWindowsProc callback, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr OpenDesktop(string lpszDesktop, uint dwFlags, bool fInherit, uint dwDesiredAccess);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool CloseDesktop(IntPtr hDesktop);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);

    [DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool IsIconic(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern IntPtr GetWindow(IntPtr hWnd, uint command);

    [DllImport("user32.dll")]
    private static extern bool IsZoomed(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool ShowWindow(IntPtr hWnd, int command);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool SetProp(IntPtr hWnd, string lpString, IntPtr hData);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr GetProp(IntPtr hWnd, string lpString);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr RemoveProp(IntPtr hWnd, string lpString);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int count);

    private static bool IsUnownedWindowForProcess(IntPtr hWnd, int processId) {
        uint ownerProcessId;
        GetWindowThreadProcessId(hWnd, out ownerProcessId);
        const uint GW_OWNER = 4;
        return ownerProcessId == (uint)processId && GetWindow(hWnd, GW_OWNER) == IntPtr.Zero;
    }

    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
    private static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT {
        public int Left, Top, Right, Bottom;
    }

    private static bool IsApplicationTopLevelWindow(IntPtr hWnd, int processId) {
        if (!IsUnownedWindowForProcess(hWnd, processId)) {
            return false;
        }
        var sbClass = new StringBuilder(256);
        GetClassName(hWnd, sbClass, sbClass.Capacity);
        string className = sbClass.ToString();
        if (className == "UAC Input Indicator" || className == "Touch Tooltip Window") {
            return false;
        }
        return true;
    }

    private static bool IsApplicationVisibleWindow(IntPtr hWnd, int processId) {
        if (!IsApplicationTopLevelWindow(hWnd, processId) || !IsWindowVisible(hWnd)) {
            return false;
        }
        // Minimized application windows still own taskbar buttons. Windows
        // gives them a tiny/off-screen rectangle, which must not exclude them.
        if (IsIconic(hWnd)) return true;
        RECT r;
        if (GetWindowRect(hWnd, out r)) {
            int w = r.Right - r.Left;
            int h = r.Bottom - r.Top;
            if (w <= 100 || h <= 100) {
                return false;
            }
        }
        return true;
    }

    public static IntPtr[] GetTopLevelWindows(int processId) {
        var handles = new List<IntPtr>();
        EnumWindowsProc proc = (hWnd, lParam) => {
            if (IsApplicationTopLevelWindow(hWnd, processId)) {
                if (!handles.Contains(hWnd)) {
                    handles.Add(hWnd);
                }
            }
            return true;
        };
        EnumWindows(proc, IntPtr.Zero);
        try {
            const uint DESKTOP_READOBJECTS = 0x0001;
            const uint DESKTOP_ENUMERATE = 0x0040;
            IntPtr hDesk = OpenDesktop("Default", 0, false, DESKTOP_READOBJECTS | DESKTOP_ENUMERATE);
            if (hDesk != IntPtr.Zero) {
                try {
                    EnumDesktopWindows(hDesk, proc, IntPtr.Zero);
                } finally {
                    CloseDesktop(hDesk);
                }
            }
        } catch { }
        return handles.ToArray();
    }

    public static IntPtr[] GetVisibleTopLevelWindows(int processId) {
        var handles = new List<IntPtr>();
        EnumWindowsProc proc = (hWnd, lParam) => {
            // Chromium renders native select/menu surfaces as visible owned
            // top-level popup windows. They share the Codex process, but they
            // are not application windows and must never be maximized or
            // treated as evidence that a Codex window is still open.
            if (IsApplicationVisibleWindow(hWnd, processId)) {
                if (!handles.Contains(hWnd)) {
                    handles.Add(hWnd);
                }
            }
            return true;
        };
        EnumWindows(proc, IntPtr.Zero);
        try {
            const uint DESKTOP_READOBJECTS = 0x0001;
            const uint DESKTOP_ENUMERATE = 0x0040;
            IntPtr hDesk = OpenDesktop("Default", 0, false, DESKTOP_READOBJECTS | DESKTOP_ENUMERATE);
            if (hDesk != IntPtr.Zero) {
                try {
                    EnumDesktopWindows(hDesk, proc, IntPtr.Zero);
                } finally {
                    CloseDesktop(hDesk);
                }
            }
        } catch { }
        return handles.ToArray();
    }

    public static string GetWindowTitle(IntPtr hWnd) {
        var text = new StringBuilder(512);
        GetWindowText(hWnd, text, text.Capacity);
        return text.ToString();
    }

    public static bool MaximizeWindow(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero || IsZoomed(hWnd)) {
            return false;
        }
        return ShowWindow(hWnd, 3);
    }

    public static bool MinimizeWindow(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero || IsIconic(hWnd)) {
            return false;
        }
        return ShowWindow(hWnd, 6);
    }

    public static bool IsWindowMinimized(IntPtr hWnd) {
        return hWnd != IntPtr.Zero && IsIconic(hWnd);
    }

    public static bool MarkProgrammaticWindow(IntPtr hWnd) {
        return hWnd != IntPtr.Zero && SetProp(hWnd, "CodexPlusProgrammaticWindow", new IntPtr(1));
    }

    public static bool IsProgrammaticWindow(IntPtr hWnd) {
        return hWnd != IntPtr.Zero && GetProp(hWnd, "CodexPlusProgrammaticWindow") != IntPtr.Zero;
    }

    public static bool ClearProgrammaticWindow(IntPtr hWnd) {
        return hWnd != IntPtr.Zero && RemoveProp(hWnd, "CodexPlusProgrammaticWindow") != IntPtr.Zero;
    }

    public static bool MarkWindowLayoutHandled(IntPtr hWnd) {
        return hWnd != IntPtr.Zero && SetProp(hWnd, "CodexPlusWindowLayoutHandled", new IntPtr(1));
    }

    public static bool IsWindowLayoutHandled(IntPtr hWnd) {
        return hWnd != IntPtr.Zero && GetProp(hWnd, "CodexPlusWindowLayoutHandled") != IntPtr.Zero;
    }
}

'@
    }

    return [CodexPlusNativeWindows]::GetWindowTitle($WindowHandle)
}

function New-CodexPlusJobObject {
    if (-not ('CodexPlusJobObject' -as [type])) {
        Add-Type @'
using System;
using System.Runtime.InteropServices;

public static class CodexPlusJobObject {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern IntPtr CreateJobObject(IntPtr lpJobAttributes, string lpName);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool SetInformationJobObject(IntPtr hJob, int JobObjectInfoClass, IntPtr lpJobObjectInfo, uint cbJobObjectInfoLength);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool AssignProcessToJobObject(IntPtr hJob, IntPtr hProcess);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool TerminateJobObject(IntPtr hJob, uint uExitCode);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool CloseHandle(IntPtr hObject);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

    private const int JobObjectExtendedLimitInformation = 9;
    private const uint PROCESS_SET_QUOTA = 0x0100;
    private const uint PROCESS_TERMINATE = 0x0001;

    [StructLayout(LayoutKind.Sequential)]
    struct JOBOBJECT_BASIC_LIMIT_INFORMATION {
        public long PerProcessUserTimeLimit;
        public long PerJobUserTimeLimit;
        public uint LimitFlags;
        public UIntPtr MinimumWorkingSetSize;
        public UIntPtr MaximumWorkingSetSize;
        public uint ActiveProcessLimit;
        public UIntPtr Affinity;
        public uint PriorityClass;
        public uint SchedulingClass;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct IO_COUNTERS {
        public ulong ReadOperationCount;
        public ulong WriteOperationCount;
        public ulong OtherOperationCount;
        public ulong ReadTransferCount;
        public ulong WriteTransferCount;
        public ulong OtherTransferCount;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION {
        public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
        public IO_COUNTERS IoInfo;
        public UIntPtr ProcessMemoryLimit;
        public UIntPtr JobMemoryLimit;
        public UIntPtr PeakProcessMemoryLimit;
        public UIntPtr PeakJobMemoryLimit;
    }

    public static IntPtr CreateManagedJob() {
        // Do not enable kill-on-close here. The manager is
        // intentionally replaceable; closing its handle during a refresh or
        // manager crash must not terminate the user's live Codex windows.
        return CreateJobObject(IntPtr.Zero, null);
    }

    public static bool AssignProcessById(IntPtr hJob, int processId) {
        if (hJob == IntPtr.Zero || processId <= 0) return false;
        IntPtr hProcess = OpenProcess(PROCESS_SET_QUOTA | PROCESS_TERMINATE, false, processId);
        if (hProcess == IntPtr.Zero) return false;
        try {
            return AssignProcessToJobObject(hJob, hProcess);
        } finally {
            CloseHandle(hProcess);
        }
    }

    public static bool TerminateJob(IntPtr hJob) {
        if (hJob == IntPtr.Zero) return false;
        try {
            TerminateJobObject(hJob, 0);
            return true;
        } finally {
            CloseHandle(hJob);
        }
    }
}
'@
    }
    try {
        return [CodexPlusJobObject]::CreateManagedJob()
    } catch {
        return [IntPtr]::Zero
    }
}

function Add-CodexPlusProcessToJob {
    param(
        [Parameter(Mandatory)][IntPtr]$JobHandle,
        [Parameter(Mandatory)][int]$ProcessId
    )

    if ($JobHandle -eq [IntPtr]::Zero -or $ProcessId -le 0) { return $false }
    try {
        return [CodexPlusJobObject]::AssignProcessById($JobHandle, $ProcessId)
    } catch {
        return $false
    }
}

function Stop-CodexPlusJobObject {
    param([Parameter(Mandatory)][IntPtr]$JobHandle)

    if ($JobHandle -eq [IntPtr]::Zero) { return $false }
    try {
        return [CodexPlusJobObject]::TerminateJob($JobHandle)
    } catch {
        return $false
    }
}

function Start-CodexNativeWindowEventWatcher {
    param(
        [Parameter(Mandatory)][Collections.Concurrent.ConcurrentQueue[object]]$Queue,
        [Parameter(Mandatory)][Threading.EventWaitHandle]$Signal
    )

    if (-not ('CodexPlusWindowEventWatcher' -as [type])) {
        Add-Type @'
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;

public sealed class CodexPlusWindowEvent {
    public string Kind;
    public int EventType;
    public long WindowHandle;
    public int ProcessId;
    public int ObjectId;
    public int ChildId;

    public CodexPlusWindowEvent(string kind, int eventType, long windowHandle, int processId, int objectId, int childId) {
        Kind = kind;
        EventType = eventType;
        WindowHandle = windowHandle;
        ProcessId = processId;
        ObjectId = objectId;
        ChildId = childId;
    }
}

public sealed class CodexPlusWindowEventWatcher : IDisposable {
    private const uint EventObjectDestroy = 0x8001;
    private const uint EventObjectShow = 0x8002;
    private const uint EventObjectHide = 0x8003;
    private const int ObjectIdWindow = -4;
    private const int ChildIdSelf = 0;
    private const uint WineventOutOfContext = 0;
    private const uint WmQuit = 0x0012;

    private delegate void WinEventDelegate(
        IntPtr hook,
        uint eventType,
        IntPtr hwnd,
        int idObject,
        int idChild,
        uint eventThread,
        uint eventTime);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SetWinEventHook(
        uint eventMin,
        uint eventMax,
        IntPtr hmodWinEventProc,
        WinEventDelegate callback,
        uint idProcess,
        uint idThread,
        uint flags);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnhookWinEvent(IntPtr hook);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint processId);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern sbyte GetMessage(out NativeMessage message, IntPtr hwnd, uint minFilter, uint maxFilter);

    [DllImport("user32.dll")]
    private static extern bool TranslateMessage(ref NativeMessage message);

    [DllImport("user32.dll")]
    private static extern IntPtr DispatchMessage(ref NativeMessage message);

    [DllImport("user32.dll")]
    private static extern bool PostThreadMessage(uint threadId, uint message, UIntPtr wParam, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential)]
    private struct NativeMessage {
        public IntPtr Hwnd;
        public uint Message;
        public UIntPtr WParam;
        public IntPtr LParam;
        public uint Time;
        public int X;
        public int Y;
    }

    private readonly ConcurrentQueue<object> _queue;
    private readonly EventWaitHandle _signal;
    private readonly ConcurrentDictionary<int, byte> _watchedProcessIds = new ConcurrentDictionary<int, byte>();
    private readonly ManualResetEventSlim _ready = new ManualResetEventSlim(false);
    private readonly WinEventDelegate _callback;
    private Thread _thread;
    private uint _threadId;
    private IntPtr _hook;
    private volatile bool _stopping;

    public CodexPlusWindowEventWatcher(ConcurrentQueue<object> queue, EventWaitHandle signal) {
        _queue = queue;
        _signal = signal;
        _callback = OnWindowEvent;
    }

    public void AddWatchedProcessId(int processId) {
        if (processId > 0) {
            _watchedProcessIds.TryAdd(processId, 0);
        }
    }

    public void RemoveWatchedProcessId(int processId) {
        byte dummy;
        _watchedProcessIds.TryRemove(processId, out dummy);
    }

    public void Start() {
        _thread = new Thread(ThreadMain);
        _thread.IsBackground = true;
        _thread.Name = "Codex Plus native window events";
        _thread.Start();
        _ready.Wait(5000);
        if (_hook == IntPtr.Zero) {
            throw new InvalidOperationException("SetWinEventHook failed.");
        }
    }

    private void ThreadMain() {
        _threadId = GetCurrentThreadId();
        _hook = SetWinEventHook(EventObjectDestroy, EventObjectHide, IntPtr.Zero, _callback, 0, 0, WineventOutOfContext);
        _ready.Set();
        if (_hook == IntPtr.Zero) return;

        NativeMessage message;
        while (!_stopping && GetMessage(out message, IntPtr.Zero, 0, 0) > 0) {
            TranslateMessage(ref message);
            DispatchMessage(ref message);
        }
        UnhookWinEvent(_hook);
        _hook = IntPtr.Zero;
    }

    private void OnWindowEvent(IntPtr hook, uint eventType, IntPtr hwnd, int idObject, int idChild, uint eventThread, uint eventTime) {
        if (hwnd == IntPtr.Zero || idChild != ChildIdSelf) return;
        uint processId;
        GetWindowThreadProcessId(hwnd, out processId);
        if (processId == 0) return;
        if (_watchedProcessIds.Count > 0) {
            if (!_watchedProcessIds.ContainsKey((int)processId)) return;
        } else {
            try {
                using (var proc = Process.GetProcessById((int)processId)) {
                    string name = proc.ProcessName;
                    if (name.IndexOf("ChatGPT", StringComparison.OrdinalIgnoreCase) < 0 &&
                        name.IndexOf("Codex", StringComparison.OrdinalIgnoreCase) < 0) {
                        return;
                    }
                }
            } catch {
                return;
            }
        }
        _queue.Enqueue(new CodexPlusWindowEvent("native-window-event", (int)eventType, hwnd.ToInt64(), (int)processId, idObject, idChild));
        _signal.Set();
    }

    public void Dispose() {
        _stopping = true;
        if (_threadId != 0) PostThreadMessage(_threadId, WmQuit, UIntPtr.Zero, IntPtr.Zero);
        if (_thread != null && _thread.IsAlive) _thread.Join(2000);
        _ready.Dispose();
    }

    [DllImport("kernel32.dll")]
    private static extern uint GetCurrentThreadId();
}
'@
    }

    $watcher = [CodexPlusWindowEventWatcher]::new($Queue, $Signal)
    $watcher.Start()
    return $watcher
}

function Get-CodexVisibleWindowHandles {
    param([Parameter(Mandatory)][int]$ProcessId)

    if (-not ('CodexPlusNativeWindows' -as [type])) {
        Get-CodexNativeWindowTitle -WindowHandle ([IntPtr]::Zero) | Out-Null
    }

    return @([CodexPlusNativeWindows]::GetVisibleTopLevelWindows($ProcessId) | ForEach-Object { $_ })
}

function Get-CodexTopLevelWindowHandles {
    param([Parameter(Mandatory)][int]$ProcessId)

    if (-not ('CodexPlusNativeWindows' -as [type])) {
        Get-CodexNativeWindowTitle -WindowHandle ([IntPtr]::Zero) | Out-Null
    }

    return @([CodexPlusNativeWindows]::GetTopLevelWindows($ProcessId) | ForEach-Object { $_ })
}

function Get-CodexProcessDiagnosticSnapshot {
    param([Parameter(Mandatory)]$Process)

    $commandLine = [string]$Process.CommandLine
    $snapshot = [ordered]@{
        process_id = [int]$Process.ProcessId
        parent_process_id = if ($null -ne $Process.ParentProcessId) { [int]$Process.ParentProcessId } else { 0 }
        name = [string]$Process.Name
        executable_path = [string]$Process.ExecutablePath
        command_line = $commandLine.Substring(0, [Math]::Min(1024, $commandLine.Length))
        process_role = if ($commandLine -match '(^|\s)--type=([^\s]+)') { $matches[2] } else { 'browser' }
        process_alive = $false
        start_time = $null
        responding = $null
        cpu_time_seconds = $null
        working_set_bytes = $null
        thread_count = $null
        main_window_handle = 0
        main_window_title = ''
        top_level_window_count = 0
        visible_window_count = 0
        windows = @()
    }

    try {
        $liveProcess = Get-Process -Id ([int]$Process.ProcessId) -ErrorAction Stop
        $snapshot.process_alive = -not [bool]$liveProcess.HasExited
        try { $snapshot.start_time = $liveProcess.StartTime.ToUniversalTime().ToString('o') } catch { }
        try { $snapshot.responding = [bool]$liveProcess.Responding } catch { }
        try { $snapshot.cpu_time_seconds = [double]$liveProcess.CPU } catch { }
        try { $snapshot.working_set_bytes = [int64]$liveProcess.WorkingSet64 } catch { }
        try { $snapshot.thread_count = [int]$liveProcess.Threads.Count } catch { }
        try { $snapshot.main_window_handle = [int64]$liveProcess.MainWindowHandle } catch { }
        try { $snapshot.main_window_title = [string]$liveProcess.MainWindowTitle } catch { }

        $visibleHandles = @{}
        foreach ($handle in @(Get-CodexVisibleWindowHandles -ProcessId ([int]$Process.ProcessId))) {
            $visibleHandles[[string][int64]$handle] = $true
        }
        $windowDiagnostics = @(
            foreach ($handle in @(Get-CodexTopLevelWindowHandles -ProcessId ([int]$Process.ProcessId))) {
                $handleValue = [int64]$handle
                [ordered]@{
                    handle = $handleValue
                    visible = [bool]$visibleHandles.ContainsKey([string]$handleValue)
                    title = [string](Get-CodexNativeWindowTitle -WindowHandle ([IntPtr]$handle))
                }
            }
        )
        $snapshot.windows = $windowDiagnostics
        $snapshot.top_level_window_count = $windowDiagnostics.Count
        $snapshot.visible_window_count = @($windowDiagnostics | Where-Object { $_.visible }).Count
    } catch {
        $snapshot.process_error = $_.Exception.Message
    }

    [pscustomobject]$snapshot
}

function Set-CodexNativeWindowMaximized {
    param([Parameter(Mandatory)][IntPtr]$WindowHandle)

    if ($WindowHandle -eq [IntPtr]::Zero) {
        return $false
    }

    if (-not ('CodexPlusNativeWindows' -as [type])) {
        Get-CodexNativeWindowTitle -WindowHandle ([IntPtr]::Zero) | Out-Null
    }

    return [CodexPlusNativeWindows]::MaximizeWindow($WindowHandle)
}

function Set-CodexNativeWindowMinimized {
    param([Parameter(Mandatory)][IntPtr]$WindowHandle)

    if ($WindowHandle -eq [IntPtr]::Zero) {
        return $false
    }

    if (-not ('CodexPlusNativeWindows' -as [type])) {
        Get-CodexNativeWindowTitle -WindowHandle ([IntPtr]::Zero) | Out-Null
    }

    return [CodexPlusNativeWindows]::MinimizeWindow($WindowHandle)
}

function Test-CodexNativeWindowMinimized {
    param([Parameter(Mandatory)][IntPtr]$WindowHandle)

    if ($WindowHandle -eq [IntPtr]::Zero) {
        return $false
    }

    if (-not ('CodexPlusNativeWindows' -as [type])) {
        Get-CodexNativeWindowTitle -WindowHandle ([IntPtr]::Zero) | Out-Null
    }

    return [CodexPlusNativeWindows]::IsWindowMinimized($WindowHandle)
}

function Set-CodexNativeWindowProgrammatic {
    param([Parameter(Mandatory)][IntPtr]$WindowHandle)

    if ($WindowHandle -eq [IntPtr]::Zero) {
        return $false
    }

    if (-not ('CodexPlusNativeWindows' -as [type])) {
        Get-CodexNativeWindowTitle -WindowHandle ([IntPtr]::Zero) | Out-Null
    }

    return [CodexPlusNativeWindows]::MarkProgrammaticWindow($WindowHandle)
}

function Maximize-CodexPlusWindows {
    param(
        [Parameter(Mandatory)][int]$Port,
        [AllowEmptyString()][string]$LauncherKey,
        [AllowEmptyString()][string]$AgentTitle = '',
        [switch]$NeedsInput,
        [switch]$ClearNeedsInput,
        [switch]$Working,
        [switch]$ClearWorking,
        [ValidateRange(0,100000)][int]$UnreadCount = 0,
        [switch]$ClearUnread,
        [hashtable]$StateMap = $null
    )

    $matchingProcesses = @(
        Get-CodexDesktopProcesses | Where-Object {
            Test-CodexProcessHasRtlDebugPort -Process $_ -Port $Port
        }
    )
    if ($matchingProcesses.Count -eq 0) {
        return $false
    }

    if (-not $script:CodexPlusKnownWindowHandles) {
        $script:CodexPlusKnownWindowHandles = @{}
    }

    $currentWindowHandleKeys = @{}
    $isAgentLauncher = Test-CodexPlusAgentLauncherKey -LauncherKey $LauncherKey
    # The launcher key is the agent identity. Keep the color stable when the
    # same agent opens several windows with different thread titles.
    $agentSeed = $LauncherKey
    $maximized = $false
    foreach ($process in $matchingProcesses) {
        $processOrdinal = Get-CodexProcessWindowTitleOrdinal -Process $process
        $primaryWindowHandle = [IntPtr]::Zero
        try {
            $liveProcess = Get-Process -Id $process.ProcessId -ErrorAction Stop
            $primaryWindowHandle = [IntPtr]$liveProcess.MainWindowHandle
        } catch {
        }
        foreach ($windowHandle in @(Get-CodexVisibleWindowHandles -ProcessId $process.ProcessId)) {
            $handleKey = '{0}:{1}' -f $process.ProcessId, [int64]$windowHandle
            $currentWindowHandleKeys[$handleKey] = $true
            # Set the taskbar title before any slower CDP reconciliation. A
            # project-specific name may replace this provisional title later,
            # once the new renderer has adopted its project context.
            Set-CodexNativeWindowTitleForProcessWindow `
                -Process $process `
                -WindowHandle ([IntPtr]$windowHandle) `
                -PrimaryWindowHandle $primaryWindowHandle `
                -ProcessOrdinal $processOrdinal `
                -AgentWindow:$isAgentLauncher `
                -NeedsInput:$NeedsInput `
                -ClearNeedsInput:$ClearNeedsInput `
                -Working:$Working `
                -ClearWorking:$ClearWorking `
                -UnreadCount $UnreadCount `
                -ClearUnread:$ClearUnread `
                -StateMap $StateMap `
                -AgentTitle $AgentTitle `
                -AgentSeed $agentSeed | Out-Null
            if ($isAgentLauncher) {
                if (-not $script:CodexPlusKnownWindowHandles.ContainsKey($handleKey)) {
                    Set-CodexNativeWindowMinimized -WindowHandle ([IntPtr]$windowHandle) | Out-Null
                }
                [CodexPlusNativeWindows]::MarkWindowLayoutHandled([IntPtr]$windowHandle) | Out-Null
                $script:CodexPlusKnownWindowHandles[$handleKey] = $true
                continue
            }
            if ([CodexPlusNativeWindows]::IsProgrammaticWindow([IntPtr]$windowHandle)) {
                Set-CodexNativeWindowMinimized -WindowHandle ([IntPtr]$windowHandle) | Out-Null
                [CodexPlusNativeWindows]::ClearProgrammaticWindow([IntPtr]$windowHandle) | Out-Null
                [CodexPlusNativeWindows]::MarkWindowLayoutHandled([IntPtr]$windowHandle) | Out-Null
                $script:CodexPlusKnownWindowHandles[$handleKey] = $true
                continue
            }
            if ([CodexPlusNativeWindows]::IsWindowLayoutHandled([IntPtr]$windowHandle)) {
                $script:CodexPlusKnownWindowHandles[$handleKey] = $true
                continue
            }
            if (-not $script:CodexPlusKnownWindowHandles.ContainsKey($handleKey)) {
                $script:CodexPlusKnownWindowHandles[$handleKey] = $true
                if (Set-CodexNativeWindowMaximized -WindowHandle ([IntPtr]$windowHandle)) {
                    $maximized = $true
                }
                [CodexPlusNativeWindows]::MarkWindowLayoutHandled([IntPtr]$windowHandle) | Out-Null
            }
        }
    }

    foreach ($handleKey in @($script:CodexPlusKnownWindowHandles.Keys)) {
        if (-not $currentWindowHandleKeys.ContainsKey($handleKey)) {
            if ($isAgentLauncher) {
                $separatorIndex = $handleKey.IndexOf(':')
                $windowHandleValue = 0L
                if ($separatorIndex -ge 0 -and [Int64]::TryParse($handleKey.Substring($separatorIndex + 1), [ref]$windowHandleValue)) {
                    try {
                        if (Test-CodexNativeWindowMinimized -WindowHandle ([IntPtr]$windowHandleValue)) {
                            continue
                        }
                    } catch {
                    }
                }
            }
            $script:CodexPlusKnownWindowHandles.Remove($handleKey)
        }
    }

    return $maximized
}

function Update-CodexWindowTitles {
    param(
        [Parameter(Mandatory)][int]$Port,
        [AllowEmptyString()][string]$LauncherKey,
        [AllowEmptyString()][string]$AgentTitle = '',
        [switch]$NeedsInput,
        [switch]$ClearNeedsInput,
        [switch]$Working,
        [switch]$ClearWorking,
        [ValidateRange(0,100000)][int]$UnreadCount = 0,
        [switch]$ClearUnread,
        [hashtable]$StateMap = $null
    )

    $matchingProcesses = @(
        Get-CodexDesktopProcesses | Where-Object {
            Test-CodexProcessMatchesCodexPlusInstance -Process $_ -Port $Port -LauncherKey $LauncherKey
        }
    )
    if ($matchingProcesses.Count -eq 0) {
        return $false
    }

    $updated = $false
    $isAgentLauncher = Test-CodexPlusAgentLauncherKey -LauncherKey $LauncherKey
    $agentSeed = $LauncherKey
    if (-not $script:CodexPlusPrimaryWindowHandles) {
        $script:CodexPlusPrimaryWindowHandles = @{}
    }
    if (-not $script:CodexPlusWindowProjectNames) {
        $script:CodexPlusWindowProjectNames = @{}
    }
    if (-not $script:CodexPlusProjectWindowOrder) {
        $script:CodexPlusProjectWindowOrder = @()
    }
    if (-not $script:CodexPlusWindowTitleOrdinals) {
        $script:CodexPlusWindowTitleOrdinals = @{}
    }
    $devToolsTargets = @(Get-CodexDevToolsTargets -Port $Port | Where-Object { Test-CodexDevToolsTarget -Target $_ })
    $usageTitle = Get-CodexUsageWindowTitle
    $currentTitleWindowHandleKeys = @{}
    $projectTargetNames = @()
    $projectTargetNamesById = @{}
    foreach ($target in $devToolsTargets) {
        try {
            $usageTitleLiteral = ([string]$usageTitle | ConvertTo-Json -Compress)
            $usagePublish = New-CodexCdpCommand -Id 3 -Method 'Runtime.evaluate' -Params @{
                expression = "window.__CODEX_PLUS_USAGE_WINDOW_TITLE = $usageTitleLiteral; window.dispatchEvent(new Event('codex-plus-usage-updated'));"
                returnByValue = $true
            }
            Invoke-CodexCdpCommand -WebSocketDebuggerUrl $target.webSocketDebuggerUrl -Command $usagePublish | Out-Null
            $probe = New-CodexCdpCommand -Id 1 -Method 'Runtime.evaluate' -Params @{
                expression = "window.__CODEX_PLUS_PROJECT_WINDOW_CONTEXT?.name || ''"
                returnByValue = $true
            }
            $probeJson = @(Invoke-CodexCdpCommand -WebSocketDebuggerUrl $target.webSocketDebuggerUrl -Command $probe |
                Where-Object { $_ -is [string] } |
                Select-Object -Last 1)
            if ($probeJson.Count -eq 0) { continue }
            $probeResult = $probeJson[0] | ConvertFrom-Json
            $projectTargetName = [string]$probeResult.result.result.value
            if (-not [string]::IsNullOrWhiteSpace($projectTargetName)) {
                $projectTargetNames += $projectTargetName.Trim()
                if ($target.id) {
                    $projectTargetNamesById[[string]$target.id] = $projectTargetName.Trim()
                }
            }
        } catch {
        }
    }
    foreach ($process in $matchingProcesses) {
        $processOrdinal = Get-CodexProcessWindowTitleOrdinal -Process $process
        try {
            $liveProcess = Get-Process -Id $process.ProcessId -ErrorAction Stop
            $allTopLevelHandles = @(Get-CodexTopLevelWindowHandles -ProcessId $process.ProcessId)
            $rawHandles = @(Get-CodexVisibleWindowHandles -ProcessId $process.ProcessId)
            $titleWindowHandles = @($allTopLevelHandles | Where-Object {
                ($_ -in $rawHandles) -or [CodexPlusNativeWindows]::IsWindowMinimized([IntPtr]$_)
            })
            $activeTitleHandleKeys = @{}
            foreach ($topLevelHandle in $allTopLevelHandles) {
                $topLevelKey = '{0}:{1}' -f $process.ProcessId, [int64]$topLevelHandle
                $activeTitleHandleKeys[$topLevelKey] = $true
            }
            $visibleTitleHandleKeys = @{}
            foreach ($titleHandle in $titleWindowHandles) {
                $titleKey = '{0}:{1}' -f $process.ProcessId, [int64]$titleHandle
                $visibleTitleHandleKeys[$titleKey] = $true
            }
            if ($allTopLevelHandles.Count -gt 0) {
                foreach ($titleHandleKey in @($script:CodexPlusWindowTitleOrdinals.Keys)) {
                    if ($titleHandleKey -like "$($process.ProcessId):*" -and
                        -not $activeTitleHandleKeys.ContainsKey($titleHandleKey)) {
                        $script:CodexPlusWindowTitleOrdinals.Remove($titleHandleKey)
                    }
                }
            }
            foreach ($candidateKey in @($script:CodexPlusWindowOrdinalCandidates.Keys)) {
                if ($candidateKey -like "$($process.ProcessId):*" -and
                    -not $visibleTitleHandleKeys.ContainsKey($candidateKey)) {
                    $script:CodexPlusWindowOrdinalCandidates.Remove($candidateKey)
                }
            }
            foreach ($activeTitleHandleKey in $activeTitleHandleKeys.Keys) {
                $currentTitleWindowHandleKeys[$activeTitleHandleKey] = $true
            }
            if ($rawHandles.Count -gt 0) {
                if (-not $script:CodexPlusPrimaryWindowHandles.ContainsKey([string]$process.ProcessId) -or
                    ([IntPtr]$script:CodexPlusPrimaryWindowHandles[[string]$process.ProcessId] -notin $rawHandles)) {
                    $script:CodexPlusPrimaryWindowHandles[[string]$process.ProcessId] = [IntPtr]$rawHandles[0]
                }
            }
            $primaryWindowHandle = if ($script:CodexPlusPrimaryWindowHandles.ContainsKey([string]$process.ProcessId)) {
                [IntPtr]$script:CodexPlusPrimaryWindowHandles[[string]$process.ProcessId]
            } else {
                [IntPtr]::Zero
            }
            $windowHandles = @(
                $titleWindowHandles |
                    Sort-Object @{ Expression = { if ($_ -eq $primaryWindowHandle) { 0 } else { 1 } } }
            )
            if ($windowHandles.Count -eq 0 -and $primaryWindowHandle -ne 0) {
                $windowHandles = @($primaryWindowHandle)
            }
            if ($windowHandles.Count -eq 0) {
                continue
            }

            $secondaryWindowHandles = @($windowHandles | Where-Object { $_ -ne $primaryWindowHandle })
            $projectHandleSlots = if ($projectTargetNames.Count -eq $windowHandles.Count) {
                @($windowHandles)
            } elseif ($projectTargetNames.Count -lt $windowHandles.Count) {
                @($secondaryWindowHandles)
            } else {
                @($windowHandles)
            }
            if ($projectTargetNames.Count -gt 0) {
                $knownProjectHandleCount = @($projectHandleSlots | Where-Object {
                    $script:CodexPlusWindowProjectNames.ContainsKey([string]$_)
                }).Count
                $unassignedProjectHandles = @($projectHandleSlots | Where-Object {
                    -not $script:CodexPlusWindowProjectNames.ContainsKey([string]$_)
                })
                for ($projectIndex = 0; $projectIndex -lt $unassignedProjectHandles.Count; $projectIndex++) {
                    $targetIndex = $knownProjectHandleCount + $projectIndex
                    if ($targetIndex -ge $projectTargetNames.Count) { break }
                    $script:CodexPlusWindowProjectNames[[string]$unassignedProjectHandles[$projectIndex]] = $projectTargetNames[$targetIndex]
                }
            }

            foreach ($projectHandle in @($windowHandles | Where-Object {
                $script:CodexPlusWindowProjectNames.ContainsKey([string]$_)
            })) {
                $projectHandleKey = [string]$projectHandle
                if ($script:CodexPlusProjectWindowOrder -notcontains $projectHandleKey) {
                    $script:CodexPlusProjectWindowOrder += $projectHandleKey
                }
            }
            $visibleProjectHandleKeys = @($windowHandles | Where-Object {
                $script:CodexPlusWindowProjectNames.ContainsKey([string]$_)
            } | ForEach-Object { [string]$_ })
            $script:CodexPlusProjectWindowOrder = @($script:CodexPlusProjectWindowOrder | Where-Object {
                $visibleProjectHandleKeys -contains $_
            })
            $projectWindowCount = $script:CodexPlusProjectWindowOrder.Count

            foreach ($windowHandle in $windowHandles) {
                $windowHandleKey = [string]$windowHandle
                $titleHandleKey = '{0}:{1}' -f $process.ProcessId, [int64]$windowHandle
                $currentTitleWindowHandleKeys[$titleHandleKey] = $true
                if (-not $script:CodexPlusWindowTitleOrdinals.ContainsKey($titleHandleKey)) {
                    $nowUtc = [DateTime]::UtcNow
                    if (-not $script:CodexPlusWindowOrdinalCandidates.ContainsKey($titleHandleKey)) {
                        $script:CodexPlusWindowOrdinalCandidates[$titleHandleKey] = $nowUtc
                        continue
                    }
                    $candidateAge = $nowUtc - [DateTime]$script:CodexPlusWindowOrdinalCandidates[$titleHandleKey]
                    if ($candidateAge.TotalMilliseconds -lt 500) {
                        continue
                    }
                    $script:CodexPlusWindowOrdinalCandidates.Remove($titleHandleKey)
                }
                $isProjectWindow = $script:CodexPlusWindowProjectNames.ContainsKey($windowHandleKey)
                $projectName = if ($isProjectWindow) {
                    [string]$script:CodexPlusWindowProjectNames[$windowHandleKey]
                } else {
                    ''
                }
                # Project windows share the same taskbar/window namespace as
                # regular windows. Their project name changes the title text,
                # but must not restart ordinal enumeration at 1 per project.
                # The native title is not an identity: Codex can temporarily
                # replace it while a page adopts a project or usage title.
                # Keep the ordinal attached to the native handle instead of
                # rediscovering it from whatever title happens to be visible.
                $windowOrdinal = Get-CodexWindowTitleOrdinal `
                    -Process $process `
                    -WindowHandle ([IntPtr]$windowHandle) `
                    -PrimaryWindowHandle $primaryWindowHandle `
                    -ProcessOrdinal $processOrdinal
                $currentWindowTitle = Get-CodexNativeWindowTitle -WindowHandle $windowHandle
                $projectMatch = if (-not $isProjectWindow) {
                    [regex]::Match([string]$currentWindowTitle, '^Codex Plus Project:\s*(.+)$')
                } else {
                    $null
                }
                if (-not $isProjectWindow -and $projectMatch.Success) {
                    $script:CodexPlusWindowProjectNames[[string]$windowHandle] = $projectMatch.Groups[1].Value.Trim()
                }
                $ordinalToUse = if ($windowOrdinal -gt 0) {
                    $windowOrdinal
                } elseif ($windowHandle -eq $primaryWindowHandle -and $processOrdinal -gt 0) {
                    $processOrdinal
                } else {
                    1
                }
                $desiredTitle = if (-not $isProjectWindow) {
                    Get-CodexDesiredWindowTitle -Ordinal $ordinalToUse -AgentTitle $AgentTitle
                } else {
                    Get-CodexDesiredWindowTitle -Ordinal $ordinalToUse -ProjectName $projectName -AgentTitle $AgentTitle
                }
                Set-CodexNativeWindowTaskbarIcon `
                    -WindowHandle ([IntPtr]$windowHandle) `
                    -AgentWindow:$isAgentLauncher `
                    -NeedsInput:$NeedsInput `
                    -ClearNeedsInput:$ClearNeedsInput `
                    -Working:$Working `
                    -ClearWorking:$ClearWorking `
                    -UnreadCount $UnreadCount `
                    -ClearUnread:$ClearUnread `
                    -StateMap $StateMap `
                    -AgentSeed $agentSeed | Out-Null
                if ((Get-CodexNativeWindowTitle -WindowHandle $windowHandle) -ne $desiredTitle) {
                    if (Set-CodexNativeWindowTitle -WindowHandle $windowHandle -Title $desiredTitle) {
                        $updated = $true
                    }
                }
            }

        } catch {
        }
    }

    if ($currentTitleWindowHandleKeys.Count -gt 0) {
        foreach ($titleHandleKey in @($script:CodexPlusWindowTitleOrdinals.Keys)) {
            if (-not $currentTitleWindowHandleKeys.ContainsKey($titleHandleKey)) {
                $script:CodexPlusWindowTitleOrdinals.Remove($titleHandleKey)
            }
        }
    }


    return $updated
}

function Wait-CodexWindowTitleSync {
    param(
        [Parameter(Mandatory)][int]$Port,
        [AllowEmptyString()][string]$LauncherKey,
        [AllowEmptyString()][string]$AgentTitle = '',
        [int]$TimeoutSeconds = 15
    )

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    while ([DateTime]::UtcNow -lt $deadline) {
        $matchingProcesses = @(
            Get-CodexDesktopProcesses | Where-Object {
                Test-CodexProcessMatchesCodexPlusInstance -Process $_ -Port $Port -LauncherKey $LauncherKey
            }
        )
        if ($matchingProcesses.Count -gt 0) {
            $allVisibleTitlesMatch = $true
            $visibleProcessCount = 0
            foreach ($process in $matchingProcesses) {
                $processOrdinal = Get-CodexProcessWindowTitleOrdinal -Process $process
                try {
                    $liveProcess = Get-Process -Id $process.ProcessId -ErrorAction Stop
                    if ($liveProcess.MainWindowHandle -ne 0) {
                        $visibleProcessCount += 1
                        $desiredTitle = Get-CodexDesiredWindowTitle -Ordinal $processOrdinal -AgentTitle $AgentTitle
                        if ([string]$liveProcess.MainWindowTitle -ne $desiredTitle) {
                            $allVisibleTitlesMatch = $false
                        }
                    }
                } catch {
                }
            }

            if ($visibleProcessCount -gt 0) {
                Update-CodexWindowTitles -Port $Port -LauncherKey $LauncherKey -AgentTitle $AgentTitle | Out-Null
                if ($allVisibleTitlesMatch) {
                    return $true
                }
            }
        }

        Start-Sleep -Milliseconds 300
    }

    return $false
}

function Test-CodexProcessMatchesCodexPlusInstance {
    param(
        [Parameter(Mandatory)]$Process,
        [Parameter(Mandatory)][int]$Port,
        [AllowEmptyString()][string]$LauncherKey
    )

    if (-not (Test-CodexProcessIsBrowserProcess -Process $Process)) {
        return $false
    }

    # Agent windows intentionally use an isolated profile.  Do not resolve
    # every launcher key through the shared profile: doing so makes an agent
    # cleanup match the user's shared browser and can close unrelated windows.
    $isAgentLauncher = Test-CodexPlusAgentLauncherKey -LauncherKey $LauncherKey
    $expectedUserDataDir = if ($isAgentLauncher) {
        Normalize-CodexPlusMatchPath -Path (Get-CodexPlusAgentUserDataDirectory -AgentKey $LauncherKey)
    } else {
        Normalize-CodexPlusMatchPath -Path (Get-CodexPlusUserDataDirectory -LauncherKey $LauncherKey)
    }
    if ($expectedUserDataDir) {
        $processUserDataDir = Get-CodexProcessUserDataDirectory -Process $Process
        if ($processUserDataDir -ne $expectedUserDataDir) {
            return $false
        }
        # A profile is the primary identity for shared shortcut launches. For
        # isolated agents, also require the requested port so a stale/reused
        # agent profile on another debug port cannot be selected.
        $processPort = Get-CodexProcessRtlDebugPort -Process $Process
        return -not $isAgentLauncher -or $Port -le 0 -or $processPort -le 0 -or $processPort -eq $Port
    }

    return Test-CodexProcessHasRtlDebugPort -Process $Process -Port $Port
}

function Get-CodexDesktopProcessNames {
    param([AllowEmptyString()][string]$PreferredExeName)

    $allowedNames = @('ChatGPT.exe', 'Codex.exe')
    if (-not [string]::IsNullOrWhiteSpace($PreferredExeName) -and ($allowedNames -notcontains $PreferredExeName)) {
        $allowedNames = @($PreferredExeName) + $allowedNames
    }

    return @(
        $allowedNames |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
            Select-Object -Unique
    )
}

function Get-CodexDesktopProcessNameFilter {
    param([string[]]$Names)

    $normalizedNames = @(
        @($Names) |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
            Select-Object -Unique
    )
    $clauses = foreach ($name in $normalizedNames) {
        "Name = '$($name.Replace("'", "''"))'"
    }

    return (@($clauses) -join ' OR ')
}

function Get-CodexDesktopProcesses {
    $installInfo = Get-CodexInstallInfo
    $preferredExeName = if ($installInfo.AppExe) { [System.IO.Path]::GetFileName($installInfo.AppExe) } else { $null }
    $processNames = Get-CodexDesktopProcessNames -PreferredExeName $preferredExeName
    $nameFilter = Get-CodexDesktopProcessNameFilter -Names $processNames
    if ([string]::IsNullOrWhiteSpace($nameFilter)) {
        return @()
    }

    try {
        if (-not ('CodexPlusNativeProcesses' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public class CodexPlusNativeProcessInfo {
    public int ProcessId;
    public int ParentProcessId;
    public string ExecutablePath;
    public string CommandLine;
    public string ProcessName;
}

public static class CodexPlusNativeProcesses {
    [StructLayout(LayoutKind.Sequential)]
    private struct PROCESS_BASIC_INFORMATION {
        public IntPtr Reserved1;
        public IntPtr PebBaseAddress;
        public IntPtr Reserved2_0;
        public IntPtr Reserved2_1;
        public IntPtr UniqueProcessId;
        public IntPtr InheritedFromUniqueProcessId;
    }

    [DllImport("ntdll.dll")]
    private static extern int NtQueryInformationProcess(IntPtr processHandle, int processInformationClass, ref PROCESS_BASIC_INFORMATION processInformation, int processInformationLength, out int returnLength);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr OpenProcess(int processAccess, bool bInheritHandle, int processId);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool ReadProcessMemory(IntPtr hProcess, IntPtr lpBaseAddress, byte[] lpBuffer, int nSize, out IntPtr lpNumberOfBytesRead);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr hObject);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool QueryFullProcessImageName(IntPtr hProcess, int dwFlags, StringBuilder lpExeName, ref int lpdwSize);

    private const int PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
    private const int PROCESS_VM_READ = 0x0010;

    public static string GetCommandLine(int processId) {
        IntPtr hProcess = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_VM_READ, false, processId);
        if (hProcess == IntPtr.Zero) return "";
        try {
            PROCESS_BASIC_INFORMATION pbi = new PROCESS_BASIC_INFORMATION();
            int returnLength;
            int status = NtQueryInformationProcess(hProcess, 0, ref pbi, Marshal.SizeOf(pbi), out returnLength);
            if (status != 0 || pbi.PebBaseAddress == IntPtr.Zero) return "";

            IntPtr processParametersPtr = IntPtr.Zero;
            byte[] ptrBuffer = new byte[IntPtr.Size];
            IntPtr bytesRead;
            int procParamsOffset = IntPtr.Size == 8 ? 0x20 : 0x10;
            if (!ReadProcessMemory(hProcess, pbi.PebBaseAddress + procParamsOffset, ptrBuffer, ptrBuffer.Length, out bytesRead)) {
                return "";
            }

            if (IntPtr.Size == 8) {
                processParametersPtr = new IntPtr(BitConverter.ToInt64(ptrBuffer, 0));
            } else {
                processParametersPtr = new IntPtr(BitConverter.ToInt32(ptrBuffer, 0));
            }

            if (processParametersPtr == IntPtr.Zero) return "";

            int cmdLineOffset = IntPtr.Size == 8 ? 0x70 : 0x40;
            int unicodeStructSize = IntPtr.Size == 8 ? 16 : 8;
            byte[] cmdLineStructBuffer = new byte[unicodeStructSize];
            if (!ReadProcessMemory(hProcess, processParametersPtr + cmdLineOffset, cmdLineStructBuffer, cmdLineStructBuffer.Length, out bytesRead)) {
                return "";
            }

            ushort length = BitConverter.ToUInt16(cmdLineStructBuffer, 0);
            IntPtr bufferPtr = IntPtr.Size == 8 ?
                new IntPtr(BitConverter.ToInt64(cmdLineStructBuffer, 8)) :
                new IntPtr(BitConverter.ToInt32(cmdLineStructBuffer, 4));

            if (length == 0 || bufferPtr == IntPtr.Zero) return "";

            byte[] cmdBuffer = new byte[length];
            if (!ReadProcessMemory(hProcess, bufferPtr, cmdBuffer, length, out bytesRead)) {
                return "";
            }

            return Encoding.Unicode.GetString(cmdBuffer);
        } catch {
            return "";
        } finally {
            CloseHandle(hProcess);
        }
    }

    public static string GetExecutablePath(int processId) {
        IntPtr hProcess = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, processId);
        if (hProcess == IntPtr.Zero) return "";
        try {
            StringBuilder sb = new StringBuilder(1024);
            int size = sb.Capacity;
            if (QueryFullProcessImageName(hProcess, 0, sb, ref size)) {
                return sb.ToString();
            }
            return "";
        } finally {
            CloseHandle(hProcess);
        }
    }

    public static int GetParentProcessId(int processId) {
        IntPtr hProcess = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, processId);
        if (hProcess == IntPtr.Zero) return 0;
        try {
            PROCESS_BASIC_INFORMATION pbi = new PROCESS_BASIC_INFORMATION();
            int returnLength;
            int status = NtQueryInformationProcess(hProcess, 0, ref pbi, Marshal.SizeOf(pbi), out returnLength);
            if (status == 0) {
                return pbi.InheritedFromUniqueProcessId.ToInt32();
            }
            return 0;
        } finally {
            CloseHandle(hProcess);
        }
    }

    public static CodexPlusNativeProcessInfo[] GetDesktopProcesses(string[] processNames) {
        var result = new List<CodexPlusNativeProcessInfo>();
        if (processNames == null || processNames.Length == 0) return result.ToArray();

        var nameSet = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var name in processNames) {
            if (!string.IsNullOrWhiteSpace(name)) {
                string trimmed = name.Trim();
                if (trimmed.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) {
                    trimmed = trimmed.Substring(0, trimmed.Length - 4);
                }
                nameSet.Add(trimmed);
            }
        }

        foreach (var processName in nameSet) {
            System.Diagnostics.Process[] procs;
            try {
                procs = System.Diagnostics.Process.GetProcessesByName(processName);
            } catch {
                continue;
            }

            foreach (var proc in procs) {
                try {
                    int pid = proc.Id;
                    string exePath = GetExecutablePath(pid);
                    if (string.IsNullOrEmpty(exePath)) {
                        try { exePath = proc.MainModule.FileName; } catch { }
                    }

                    if (!string.IsNullOrEmpty(exePath)) {
                        string lower = exePath.ToLowerInvariant();
                        if (lower.IndexOf(@"\windowsapps\openai.codex_", StringComparison.OrdinalIgnoreCase) < 0 &&
                            lower.IndexOf(@"\openai.codex", StringComparison.OrdinalIgnoreCase) < 0 &&
                            lower.IndexOf(@"\chatgpt.exe", StringComparison.OrdinalIgnoreCase) < 0 &&
                            lower.IndexOf(@"\codex.exe", StringComparison.OrdinalIgnoreCase) < 0) {
                            continue;
                        }
                        if (lower.IndexOf(@"\resources\", StringComparison.OrdinalIgnoreCase) >= 0) {
                            continue;
                        }
                    }

                    string cmdLine = GetCommandLine(pid);
                    int parentPid = GetParentProcessId(pid);

                    result.Add(new CodexPlusNativeProcessInfo {
                        ProcessId = pid,
                        ParentProcessId = parentPid,
                        ExecutablePath = exePath,
                        CommandLine = cmdLine,
                        ProcessName = proc.ProcessName + ".exe"
                    });
                } catch {
                } finally {
                    try { proc.Dispose(); } catch { }
                }
            }
        }

        return result.ToArray();
    }
}
'@
        }
        
        if ('CodexPlusNativeProcesses' -as [type]) {
            $nativeProcs = [CodexPlusNativeProcesses]::GetDesktopProcesses($processNames)
            if ($null -ne $nativeProcs) {
                return @(
                    $nativeProcs | ForEach-Object {
                        [pscustomobject]@{
                            ProcessId = $_.ProcessId
                            ParentProcessId = $_.ParentProcessId
                            ExecutablePath = $_.ExecutablePath
                            CommandLine = $_.CommandLine
                            Name = $_.ProcessName
                        }
                    }
                )
            }
        }
    } catch {
    }
    try {
        return @(
            Get-CimInstance Win32_Process -Filter $nameFilter -OperationTimeoutSec 3 -ErrorAction Stop |
                Where-Object {
                    $_.ExecutablePath -and
                    $_.ExecutablePath -like '*\WindowsApps\OpenAI.Codex_*\app\*.exe' -and
                    $_.ExecutablePath -notlike '*\WindowsApps\OpenAI.Codex_*\app\resources\*' -and
                    ($processNames -contains [System.IO.Path]::GetFileName($_.ExecutablePath))
                }
        )
    } catch {
        return @()
    }
}

function Get-CodexPlusLaunchPort {
    param(
        [int]$PreferredPort = 0,
        [AllowEmptyString()][string]$LauncherKey
    )

    $port = if ($PreferredPort -gt 0) { $PreferredPort } else { Get-CodexPlusDefaultPort }
    $matchingProcesses = @(
        Get-CodexDesktopProcesses | Where-Object {
            if (Test-CodexPlusAgentLauncherKey -LauncherKey $LauncherKey) {
                Test-CodexProcessMatchesCodexPlusInstance -Process $_ -Port $port -LauncherKey $LauncherKey
            } else {
                # Regular shortcuts intentionally share one profile. Resolve
                # that live browser before honoring a shortcut's preferred
                # port; the manager will continue using the browser's actual
                # debug port. Agent profiles remain port-scoped above.
                (Test-CodexProcessIsBrowserProcess -Process $_) -and
                    (Get-CodexProcessUserDataDirectory -Process $_) -eq
                    (Normalize-CodexPlusMatchPath -Path (Get-CodexPlusUserDataDirectory -LauncherKey $LauncherKey))
            }
        }
    )
    if ($matchingProcesses.Count -gt 0) {
        $matchingPort = Get-CodexProcessRtlDebugPort -Process ($matchingProcesses | Select-Object -First 1)
        if ($matchingPort -gt 0) {
            return $matchingPort
        }
        return $port
    }
    if (Test-TcpPortAvailable -Port $port) { return $port }
    return (Get-CodexPlusAvailablePort -StartPort ($port + 1))
}

function Stop-CodexDesktopProcesses {
    param(
        [int]$Port = 0,
        [AllowEmptyString()][string]$LauncherKey,
        [switch]$CurrentInstanceOnly,
        [int[]]$KnownProcessIds = @()
    )

    $processes = @(Get-CodexDesktopProcesses)
    $selectedIds = @{}
    $knownIds = @($KnownProcessIds | ForEach-Object {
        try { [int]$_ } catch { 0 }
    } | Where-Object { $_ -gt 0 })

    foreach ($process in $processes) {
        $processId = [int]$process.ProcessId
        if ($CurrentInstanceOnly) {
            # The browser process is the identity anchor for a Plus window.
            # Its renderer/utility ChatGPT.exe children do not carry the
            # browser-only command-line markers, so collect them below by
            # walking ParentProcessId instead of filtering them out here.
            $isMatchingBrowser = (Test-CodexProcessIsBrowserProcess -Process $process) -and
                (Test-CodexProcessMatchesCodexPlusInstance -Process $process -Port $Port -LauncherKey $LauncherKey)
            # A recorded PID is only a hint. Windows can reuse a PID after a
            # Codex process exits, so never let the hint bypass the profile /
            # port identity check. The known-id set is still useful for
            # diagnostics and for descendants of an identity-matched root.
            $isKnownMatchingProcess = $knownIds -contains $processId -and $isMatchingBrowser
            if (-not $isKnownMatchingProcess -and -not $isMatchingBrowser) {
                continue
            }
        } else {
            if (-not (Test-CodexProcessIsBrowserProcess -Process $process)) {
                continue
            }
            if ($Port -gt 0 -and (-not (Test-CodexProcessHasRtlDebugPort -Process $process -Port $Port))) {
                continue
            }
        }
        $selectedIds[[string]$processId] = $true
    }

    if ($CurrentInstanceOnly) {
        # Include Electron descendants even when the browser process has
        # already exited. KnownProcessIds preserves the parent identity long
        # enough for this walk to find any surviving children.
        do {
            $added = $false
            foreach ($process in $processes) {
                $processId = [int]$process.ProcessId
                $parentProcessId = try { [int]$process.ParentProcessId } catch { 0 }
                if (-not $selectedIds.ContainsKey([string]$processId) -and
                    $parentProcessId -gt 0 -and
                    $selectedIds.ContainsKey([string]$parentProcessId)) {
                    $selectedIds[[string]$processId] = $true
                    $added = $true
                }
            }
        } while ($added)

        # In live environments, also discover any non-Codex descendant processes
        # (e.g. conhost.exe, node.exe for MCP) whose parent is in $selectedIds.
        if (-not $script:MockCodexProcesses) {
            try {
                $allSystemProcs = @(Get-CimInstance Win32_Process -Filter "Name = 'conhost.exe' OR Name = 'node.exe' OR Name = 'cmd.exe' OR Name = 'git.exe' OR Name = 'powershell.exe'" -ErrorAction SilentlyContinue)
                if ($allSystemProcs.Count -gt 0) {
                    do {
                        $childAdded = $false
                        foreach ($sysProc in $allSystemProcs) {
                            $sysPid = [int]$sysProc.ProcessId
                            $sysPpid = try { [int]$sysProc.ParentProcessId } catch { 0 }
                            if (-not $selectedIds.ContainsKey([string]$sysPid) -and
                                $sysPpid -gt 0 -and
                                $selectedIds.ContainsKey([string]$sysPpid)) {
                                $selectedIds[[string]$sysPid] = $true
                                $childAdded = $true
                                if (-not ($processes | Where-Object { [int]$_.ProcessId -eq $sysPid })) {
                                    $processes += $sysProc
                                }
                            }
                        }
                    } while ($childAdded)
                }
            } catch { }
        }
    }

    $parentById = @{}
    foreach ($process in $processes) {
        $parentById[[string][int]$process.ProcessId] = try { [int]$process.ParentProcessId } catch { 0 }
    }
    $selectedProcesses = @($processes | Where-Object { $selectedIds.ContainsKey([string][int]$_.ProcessId) })
    $orderedProcesses = @(
        foreach ($process in $selectedProcesses) {
            $depth = 0
            $cursor = [int]$process.ProcessId
            while ($parentById.ContainsKey([string]$cursor) -and $depth -lt 128) {
                $parent = [int]$parentById[[string]$cursor]
                if ($parent -le 0 -or $parent -eq $cursor) { break }
                $depth += 1
                $cursor = $parent
            }
            [pscustomobject]@{ Process = $process; Depth = $depth }
        }
    ) | Sort-Object Depth -Descending

    foreach ($entry in $orderedProcesses) {
        $process = $entry.Process
        try {
            Stop-Process -Id $process.ProcessId -Force -ErrorAction SilentlyContinue
        } catch {
            Write-Warn "Could not stop Codex process $($process.ProcessId): $($_.Exception.Message)"
        }
    }

}

function Start-CodexWithRtlDebug {
    param(
        [Parameter(Mandatory)][string]$AppExe,
        [Parameter(Mandatory)][int]$Port,
        [AllowEmptyString()][string]$LauncherKey,
        [int]$WindowTitleOrdinal = 0,
        [AllowEmptyString()][string]$UserDataDirectory,
        [AllowEmptyString()][string]$AgentTitle = '',
        [switch]$StartMinimized
    )

    $launchArguments = New-CodexPlusLaunchArguments -Port $Port -LauncherKey $LauncherKey -WindowTitleOrdinal $WindowTitleOrdinal -UserDataDirectory $UserDataDirectory
    $workingDir = Get-CodexPlusWorkingDirectory
    $userDataDir = if ([string]::IsNullOrWhiteSpace($UserDataDirectory)) {
        Get-CodexPlusUserDataDirectory -LauncherKey $LauncherKey
    } else {
        $UserDataDirectory
    }

    if ($userDataDir) {
        $env:CODEX_ELECTRON_USER_DATA_PATH = $userDataDir
    }

    try {
        $startedProcess = Start-CodexPlusApplication -AppExe $AppExe -Arguments $launchArguments -WorkingDirectory $workingDir
        if ($startedProcess -and $WindowTitleOrdinal -gt 0) {
            # Apply the ordinal as soon as the native window exists. The
            # manager will later replace this provisional title with a
            # project-specific title when renderer metadata is available.
            $titleDeadline = [DateTime]::UtcNow.AddSeconds(5)
            while ([DateTime]::UtcNow -lt $titleDeadline) {
                try {
                    $visibleHandles = @(Get-CodexVisibleWindowHandles -ProcessId $startedProcess.Id)
                    if ($visibleHandles.Count -gt 0) {
                        $windowHandle = [IntPtr]$visibleHandles[0]
                        Set-CodexNativeWindowTitle `
                            -WindowHandle $windowHandle `
                            -Title (Get-CodexDesiredWindowTitle -Ordinal $WindowTitleOrdinal -AgentTitle $AgentTitle) | Out-Null
                        Set-CodexNativeWindowTaskbarIcon `
                            -WindowHandle $windowHandle `
                            -AgentWindow:(Test-CodexPlusAgentLauncherKey -LauncherKey $LauncherKey) `
                            -ClearNeedsInput `
                            -AgentSeed $LauncherKey | Out-Null
                        break
                    }
                } catch {
                }
                Start-Sleep -Milliseconds 50
            }
        }
    } finally {
        if ($userDataDir) {
            Remove-Item Env:CODEX_ELECTRON_USER_DATA_PATH -ErrorAction SilentlyContinue
        }
    }
}

function Start-CodexNormally {
    param([Parameter(Mandatory)][string]$AppExe)

    Start-CodexPlusApplication -AppExe $AppExe -WorkingDirectory (Split-Path -Parent $AppExe) | Out-Null
}

function Test-CodexBrowserProcessesHaveWindow {
    param([Parameter(Mandatory)]$Processes)

    if ($script:MockCodexProcesses) { return $true }
    $now = Get-Date
    foreach ($proc in @($Processes)) {
        $procId = try { [int]$proc.ProcessId } catch { 0 }
        if ($procId -le 0) { continue }
        try {
            $sysProc = Get-Process -Id $procId -ErrorAction SilentlyContinue
            if ($sysProc -and ($now - $sysProc.StartTime).TotalSeconds -lt 15) {
                return $true
            }
        } catch { }
        try {
            if (@(Get-CodexTopLevelWindowHandles -ProcessId $procId).Count -gt 0) {
                return $true
            }
        } catch { }
    }
    return $false
}

function Start-CodexForRtl {
    param(
        [Parameter(Mandatory)]$Inspection,
        [Parameter(Mandatory)][int]$Port,
        [AllowEmptyString()][string]$LauncherKey,
        [AllowEmptyString()][string]$AgentTitle = '',
        [switch]$AllowRestart,
        [switch]$RecoveryOnly
    )

    $processes = @(Get-CodexDesktopProcesses)
    $browserProcesses = @($processes | Where-Object { Test-CodexProcessIsBrowserProcess -Process $_ })
    $scopedLaunch = -not [string]::IsNullOrWhiteSpace($LauncherKey)

    if ($RecoveryOnly) {
        # A concurrent shortcut may already have started Plus. Never open a second
        # window or terminate a still-starting browser on the recovery path.
        $profile = Normalize-CodexPlusMatchPath (Get-CodexPlusUserDataDirectory)
        foreach ($browser in $browserProcesses) {
            if ((Get-CodexProcessUserDataDirectory $browser) -eq $profile) { return 'already-running' }
        }
        $ordinal = Get-CodexNextWindowTitleOrdinal
        Start-CodexWithRtlDebug -AppExe $Inspection.AppExe -Port $Port -LauncherKey $LauncherKey -WindowTitleOrdinal $ordinal
        return 'started'
    }
    if ($scopedLaunch) {
        $matchingProcesses = @($browserProcesses | Where-Object { Test-CodexProcessMatchesCodexPlusInstance -Process $_ -Port $Port -LauncherKey $LauncherKey })

        if ($matchingProcesses.Count -gt 0) {
            $isStuckWindowless = -not (Test-CodexBrowserProcessesHaveWindow -Processes $matchingProcesses)
            if ($AllowRestart -or $isStuckWindowless) {
                $windowTitleOrdinal = Get-CodexNextWindowTitleOrdinal
                if ($isStuckWindowless) {
                    Write-Warn 'Found a stuck windowless Codex process; closing it before starting a fresh window...'
                } else {
                    Write-Host 'Restarting Codex with local RTL injection support...' -ForegroundColor Yellow
                }
                Stop-CodexDesktopProcesses -Port $Port -LauncherKey $LauncherKey -CurrentInstanceOnly -KnownProcessIds @($matchingProcesses | ForEach-Object { [int]$_.ProcessId })
                Start-Sleep -Milliseconds 700
                Start-CodexWithRtlDebug -AppExe $Inspection.AppExe -Port $Port -LauncherKey $LauncherKey -WindowTitleOrdinal $windowTitleOrdinal -AgentTitle $AgentTitle
                return 'restarted'
            }
            try {
                if (Open-CodexNativeNewWindow -Port $Port -LauncherKey $LauncherKey -AgentTitle $AgentTitle) {
                    return 'window-opened'
                }
            } catch {
                Write-Warn "Codex shared-window request failed; keeping the existing process: $($_.Exception.Message)"
            }
            return 'already-running'
        }

        $windowTitleOrdinal = Get-CodexNextWindowTitleOrdinal
        Start-CodexWithRtlDebug -AppExe $Inspection.AppExe -Port $Port -LauncherKey $LauncherKey -WindowTitleOrdinal $windowTitleOrdinal -AgentTitle $AgentTitle
        return 'started'
    }

    $matchingProcesses = @($browserProcesses | Where-Object { Test-CodexProcessMatchesCodexPlusInstance -Process $_ -Port $Port })

    if ($matchingProcesses.Count -gt 0) {
        $isStuckWindowless = -not (Test-CodexBrowserProcessesHaveWindow -Processes $matchingProcesses)
        if ($AllowRestart -or $isStuckWindowless) {
            $windowTitleOrdinal = Get-CodexNextWindowTitleOrdinal
            if ($isStuckWindowless) {
                Write-Warn 'Found a stuck windowless Codex process; closing it before starting a fresh window...'
            } else {
                Write-Host 'Restarting Codex with local RTL injection support...' -ForegroundColor Yellow
            }
            Stop-CodexDesktopProcesses -Port $Port -CurrentInstanceOnly -KnownProcessIds @($matchingProcesses | ForEach-Object { [int]$_.ProcessId })
            Start-Sleep -Milliseconds 700
            Start-CodexWithRtlDebug -AppExe $Inspection.AppExe -Port $Port -WindowTitleOrdinal $windowTitleOrdinal -AgentTitle $AgentTitle
            return 'restarted'
        }
        try {
            if (Open-CodexNativeNewWindow -Port $Port -LauncherKey $LauncherKey -AgentTitle $AgentTitle) {
                return 'window-opened'
            }
        } catch {
            Write-Warn "Codex shared-window request failed; keeping the existing process: $($_.Exception.Message)"
        }
        return 'already-running'
    }

    if ($browserProcesses.Count -gt 0) {
        if ($AllowRestart) {
            $windowTitleOrdinal = Get-CodexNextWindowTitleOrdinal
            Write-Host 'Restarting Codex with local RTL injection support...' -ForegroundColor Yellow
            Stop-CodexDesktopProcesses
            Start-Sleep -Milliseconds 700
            Start-CodexWithRtlDebug -AppExe $Inspection.AppExe -Port $Port -WindowTitleOrdinal $windowTitleOrdinal -AgentTitle $AgentTitle
            return 'restarted'
        }
        return 'running-without-debug-port'
    }

    $windowTitleOrdinal = Get-CodexNextWindowTitleOrdinal
    Start-CodexWithRtlDebug -AppExe $Inspection.AppExe -Port $Port -WindowTitleOrdinal $windowTitleOrdinal -AgentTitle $AgentTitle
    return 'started'
}

function Open-CodexNativeNewWindow {
    param(
        [Parameter(Mandatory)][int]$Port,
        [AllowEmptyString()][string]$Path,
        [AllowEmptyString()][string]$LauncherKey,
        [AllowEmptyString()][string]$AgentTitle = '',
        [switch]$StartMinimized
    )

    $target = @(Get-CodexDevToolsTargets -Port $Port | Where-Object {
        [string]$_.url -eq 'app://-/index.html'
    } | Select-Object -First 1)
    if ($target.Count -eq 0) {
        throw "The shared Codex renderer was not found on port $Port."
    }

    # Keep the native window handles that existed before this request. The
    # global manager maximizes newly discovered windows for normal shortcut
    # launches; this request is the programmatic Codex launch path and should
    # leave only its newly created window minimized.
    $existingWindowKeys = @{}
    foreach ($process in @(Get-CodexDesktopProcesses | Where-Object {
        (Test-CodexProcessIsBrowserProcess -Process $_) -and
        (Test-CodexProcessHasRtlDebugPort -Process $_ -Port $Port)
    })) {
        foreach ($windowHandle in @(Get-CodexVisibleWindowHandles -ProcessId ([int]$process.ProcessId))) {
            $existingWindowKeys[('{0}:{1}' -f $process.ProcessId, [int64]$windowHandle)] = $true
        }
    }

    # Reserve a taskbar ordinal before asking the existing process to create a
    # new native window. This lets the new window receive its provisional title
    # immediately, without waiting for CDP injection or project discovery.
    $newWindowOrdinal = Get-CodexNextWindowTitleOrdinal

    # Match Codex's working in-app New window action. A shortcut launch opens
    # the home route instead of trying to infer a conversation id from DOM
    # attributes, whose native rows may use the non-routable `local:<uuid>` key.
    $effectivePath = if ([string]::IsNullOrWhiteSpace($Path)) { '/' } else { [string]$Path }
    $pathJson = $effectivePath | ConvertTo-Json -Compress
    $expression = @"
(async () => {
  const send = window.electronBridge?.sendMessageFromView;
  if (typeof send !== 'function') throw new Error('Codex native window bridge is unavailable.');
  const path = $pathJson;
  return await send({ type: 'open-in-new-window', path });
})()
"@
    $response = Invoke-CodexCdpCommand -WebSocketDebuggerUrl $target[0].webSocketDebuggerUrl -Command (New-CodexCdpCommand -Id 9001 -Method 'Runtime.evaluate' -Params @{
        expression = $expression
        awaitPromise = $true
        returnByValue = $true
    })
    $responseText = @($response | Where-Object { $_ -is [string] } | Select-Object -Last 1)
    if ($responseText.Count -eq 0) {
        throw 'Codex native window bridge returned no JSON response.'
    }
    $parsed = $responseText[0] | ConvertFrom-Json
    if ($parsed.exceptionDetails) {
        $exceptionText = [string]$parsed.exceptionDetails.text
        if ([string]::IsNullOrWhiteSpace($exceptionText)) {
            $exceptionText = [string]$parsed.exceptionDetails.exception.description
        }
        throw $exceptionText
    }

    $deadline = [DateTime]::UtcNow.AddSeconds(3)
    $newWindowFound = $false
    do {
        foreach ($process in @(Get-CodexDesktopProcesses | Where-Object {
            (Test-CodexProcessIsBrowserProcess -Process $_) -and
            (Test-CodexProcessHasRtlDebugPort -Process $_ -Port $Port)
        })) {
            foreach ($windowHandle in @(Get-CodexVisibleWindowHandles -ProcessId ([int]$process.ProcessId))) {
                $windowKey = '{0}:{1}' -f $process.ProcessId, [int64]$windowHandle
                if ($existingWindowKeys.ContainsKey($windowKey)) { continue }
                $newWindowFound = $true
                $existingWindowKeys[$windowKey] = $true
                $titleHandleKey = '{0}:{1}' -f $process.ProcessId, [int64]$windowHandle
                if (-not $script:CodexPlusWindowTitleOrdinals) {
                    $script:CodexPlusWindowTitleOrdinals = @{}
                }
                $script:CodexPlusWindowTitleOrdinals[$titleHandleKey] = [int]$newWindowOrdinal
                Set-CodexNativeWindowTitle `
                    -WindowHandle ([IntPtr]$windowHandle) `
                    -Title (Get-CodexDesiredWindowTitle -Ordinal $newWindowOrdinal -AgentTitle $AgentTitle) | Out-Null
                Set-CodexNativeWindowTaskbarIcon `
                    -WindowHandle ([IntPtr]$windowHandle) `
                    -AgentWindow:(Test-CodexPlusAgentLauncherKey -LauncherKey $LauncherKey) `
                    -ClearNeedsInput `
                    -AgentSeed $LauncherKey | Out-Null
                if ($StartMinimized) {
                    Set-CodexNativeWindowProgrammatic -WindowHandle ([IntPtr]$windowHandle) | Out-Null
                    Set-CodexNativeWindowMinimized -WindowHandle ([IntPtr]$windowHandle) | Out-Null
                }
            }
        }
        # Keep enforcing the state briefly after discovery. The global
        # manager may process the same native-window event a little later and
        # otherwise maximize this handle before it records it as known.
        if ([DateTime]::UtcNow -lt $deadline) {
            Start-Sleep -Milliseconds 100
        }
    } while ([DateTime]::UtcNow -lt $deadline)

    return $true
}

function Test-CodexDevToolsTarget {
    param([Parameter(Mandatory)]$Target)

    if ($Target.type -ne 'page') { return $false }
    if (-not $Target.webSocketDebuggerUrl) { return $false }

    $url = [string]$Target.url
    return ($url -like 'app://*')
}

function Get-CodexPlusSessionRuntimeState {
    param(
        [Parameter(Mandatory)][string]$Session,
        [Parameter(Mandatory)][hashtable]$Instances
    )

    $normalizedSession = ([string]$Session).Trim().ToLowerInvariant() -replace '^(?:local|remote):', ''
    if (-not $normalizedSession) { return $null }
    $probe = New-CodexCdpCommand -Id 92 -Method 'Runtime.evaluate' -Params @{
        expression = 'JSON.stringify(window.__CODEX_PLUS_SESSION_MONITOR_STATE?.() || {known:false,source:"runtime-probe-unavailable"})'
        awaitPromise = $true
        returnByValue = $true
    }

    foreach ($instance in @($Instances.Values)) {
        foreach ($target in @(Get-CodexDevToolsTargets -Port $instance.Port | Where-Object {
            (Test-CodexDevToolsTarget -Target $_) -and [string]$_.url -eq 'app://-/index.html'
        })) {
            try {
                $responseText = @(Invoke-CodexCdpCommand -WebSocketDebuggerUrl $target.webSocketDebuggerUrl -Command $probe |
                    Where-Object { $_ -is [string] } | Select-Object -Last 1)
                if ($responseText.Count -eq 0) { continue }
                $response = $responseText[0] | ConvertFrom-Json
                $value = $response.result.result.value
                if (-not $value) { continue }
                $state = if ($value -is [string]) { $value | ConvertFrom-Json } else { $value }
                if (-not [bool]$state.known) { continue }
                $ids = @($state.threadId, $state.conversationId) | ForEach-Object {
                    ([string]$_).Trim().ToLowerInvariant() -replace '^(?:local|remote):', ''
                } | Where-Object { $_ }
                if ($ids -contains $normalizedSession) {
                    return $state
                }
            } catch {
            }
        }
    }
    return $null
}

function Get-CodexDevToolsTargets {
    param([Parameter(Mandatory)][int]$Port)

    foreach ($base in @("http://127.0.0.1:$Port", "http://[::1]:$Port")) {
        try {
            # Invoke-RestMethod unwraps a JSON array into one object whose
            # properties become arrays when multiple renderer targets exist.
            # Parse the raw response instead so every target remains an
            # independent object for injection and window reconciliation. On
            # Windows PowerShell 5, ConvertFrom-Json still represents that
            # top-level array as one object with array-valued properties, so
            # expand those properties explicitly.
            $response = Invoke-WebRequest -Uri "$base/json/list" -UseBasicParsing -TimeoutSec 2
            $decoded = $response.Content | ConvertFrom-Json
            if ($decoded -is [System.Array]) {
                $targets = @($decoded)
            } else {
                $properties = @($decoded.PSObject.Properties)
                $targetCount = 0
                foreach ($property in $properties) {
                    $propertyCount = @($property.Value).Count
                    if ($propertyCount -gt $targetCount) { $targetCount = $propertyCount }
                }
                if ($targetCount -le 1) {
                    $targets = @($decoded)
                } else {
                    $targets = @(
                        for ($index = 0; $index -lt $targetCount; $index++) {
                            $target = [ordered]@{}
                            foreach ($property in $properties) {
                                $values = @($property.Value)
                                $target[$property.Name] = if ($values.Count -gt 1) { $values[$index] } else { $values[0] }
                            }
                            [pscustomobject]$target
                        }
                    )
                }
            }
            return @($targets | ForEach-Object { $_ })
        } catch {
            continue
        }
    }
    return @()
}

function Wait-CodexDevToolsTargets {
    param(
        [Parameter(Mandatory)][int]$Port,
        [int]$TimeoutSeconds = 60
    )

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    while ([DateTime]::UtcNow -lt $deadline) {
        $targets = @(Get-CodexDevToolsTargets -Port $Port | Where-Object { Test-CodexDevToolsTarget -Target $_ })
        if ($targets.Count -gt 0) { return $targets }
        Start-Sleep -Milliseconds 500
    }
    return @()
}

function Test-CodexProcessHasVisibleWindow {
    param([Parameter(Mandatory)]$Process)

    try {
        $handles = @(Get-CodexVisibleWindowHandles -ProcessId ([int]$Process.ProcessId))
        return ($handles.Count -gt 0)
    } catch {
        return $false
    }
}

function Get-CodexVisibleProcessCount {
    param(
        [Parameter(Mandatory)][int]$Port,
        [AllowEmptyString()][string]$LauncherKey
    )

    return @(
        Get-CodexDesktopProcesses | Where-Object {
            Test-CodexProcessMatchesCodexPlusInstance -Process $_ -Port $Port -LauncherKey $LauncherKey
        } | Where-Object {
            Test-CodexProcessHasVisibleWindow -Process $_
        }
    ).Count
}

function Wait-CodexInstanceDebugPort {
    param(
        [AllowEmptyString()][string]$LauncherKey,
        [int]$PreferredPort = 0,
        [int]$TimeoutSeconds = 30
    )

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    while ([DateTime]::UtcNow -lt $deadline) {
        $matchingProcesses = @(
            Get-CodexDesktopProcesses | Where-Object {
                Test-CodexProcessMatchesCodexPlusInstance -Process $_ -Port $PreferredPort -LauncherKey $LauncherKey
            }
        )
        foreach ($process in $matchingProcesses) {
            $resolvedPort = Get-CodexProcessRtlDebugPort -Process $process
            if ($resolvedPort -gt 0) {
                return $resolvedPort
            }
        }
        Start-Sleep -Milliseconds 500
    }

    return (Get-CodexPlusLaunchPort -PreferredPort $PreferredPort -LauncherKey $LauncherKey)
}

function New-CodexCdpCommand {
    param(
        [Parameter(Mandatory)][int]$Id,
        [Parameter(Mandatory)][string]$Method,
        [hashtable]$Params = @{}
    )

    [pscustomobject]@{
        id = $Id
        method = $Method
        params = [pscustomobject]$Params
    }
}

function Invoke-CodexCdpCommand {
    param(
        [Parameter(Mandatory)][string]$WebSocketDebuggerUrl,
        [Parameter(Mandatory)]$Command,
        [int]$TimeoutMilliseconds = 5000
    )

    $client = [System.Net.WebSockets.ClientWebSocket]::new()
    $cancellation = [Threading.CancellationTokenSource]::new()
    $cancellation.CancelAfter([Math]::Max(250, $TimeoutMilliseconds))
    $buffer = New-Object byte[] 65536
    try {
        $client.ConnectAsync([Uri]$WebSocketDebuggerUrl, $cancellation.Token).GetAwaiter().GetResult()
        $json = $Command | ConvertTo-Json -Depth 10 -Compress
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
        $segment = [ArraySegment[byte]]::new($bytes)
        $client.SendAsync($segment, [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $cancellation.Token).GetAwaiter().GetResult()
        $receive = [ArraySegment[byte]]::new($buffer)
        $message = [System.Collections.Generic.List[byte]]::new()
        $result = $client.ReceiveAsync($receive, $cancellation.Token).GetAwaiter().GetResult()
        if ($result.MessageType -eq [System.Net.WebSockets.WebSocketMessageType]::Close) {
            throw 'Codex DevTools closed the WebSocket before returning a response.'
        }
        if ($result.Count -gt 0) {
            $message.AddRange([byte[]]$buffer[0..($result.Count - 1)])
        }
        while (-not $result.EndOfMessage) {
            $result = $client.ReceiveAsync($receive, $cancellation.Token).GetAwaiter().GetResult()
            if ($result.MessageType -eq [System.Net.WebSockets.WebSocketMessageType]::Close) {
                throw 'Codex DevTools closed the WebSocket before returning a complete response.'
            }
            if ($result.Count -gt 0) {
                $message.AddRange([byte[]]$buffer[0..($result.Count - 1)])
            }
        }
        return [System.Text.Encoding]::UTF8.GetString($message.ToArray())
    } finally {
        try { $client.Abort() } catch { }
        $client.Dispose()
        $cancellation.Dispose()
    }
}

function Get-CodexCdpResponseFailure {
    param([AllowNull()][AllowEmptyString()][string]$ResponseText)

    # CDP reports a JavaScript exception thrown by Runtime.evaluate (including a
    # SyntaxError in the payload) as a *successful* response that carries
    # result.exceptionDetails. Callers must inspect it or the failure is silent.
    if ([string]::IsNullOrWhiteSpace($ResponseText)) { return 'empty DevTools response' }
    try {
        $response = $ResponseText | ConvertFrom-Json
    } catch {
        return 'unparseable DevTools response'
    }
    if ($response.error) { return "DevTools error: $([string]$response.error.message)" }
    $details = $response.result.exceptionDetails
    if ($details) {
        $description = [string]$details.exception.description
        if (-not $description) { $description = [string]$details.text }
        return "JavaScript exception: $description (payload line $(([int]$details.lineNumber) + 1), column $(([int]$details.columnNumber) + 1))"
    }
    return $null
}

function Test-CodexRendererCompatibility {
    param([Parameter(Mandatory)]$Target, [int]$TimeoutSeconds = 30)
    $expression = @'
(() => {
  const health = window.__CODEX_PLUS_HEALTH?.evaluate?.();
  const missing = [];
  if (!health) missing.push('payload health');
  else for (const item of health.unhealthy || []) missing.push(item.name + ': ' + item.reason);
  if (!document.querySelector('main')) missing.push('main');
  if (!document.querySelector('[data-app-action-sidebar-scroll], [data-sidebar-nav-list]')) missing.push('sidebar');
  if (!window.__CODEX_PLUS_SIDEBAR_PAGING?.getThreadBranchById) missing.push('sidebar API');
  if (!window.__CODEX_PLUS_NEW_CHAT_BUTTON) missing.push('new chat');
  const newChat = [...document.querySelectorAll('[data-sidebar-nav-list] button, button[aria-label="New chat"]')]
    .some(button => !button.hasAttribute('data-codex-plus-new-chat-button') &&
      (button.getAttribute('aria-label') === 'New chat' || button.textContent.trim() === 'New chat'));
  if (!newChat) missing.push('native new chat');
  return missing;
})()
'@
    $observed = $false
    $missing = @('renderer unavailable')
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    do {
        try {
            $command = New-CodexCdpCommand -Id 9101 -Method 'Runtime.evaluate' -Params @{
                expression = $expression; returnByValue = $true
            }
            $response = Invoke-CodexCdpCommand -WebSocketDebuggerUrl $Target.webSocketDebuggerUrl -Command $command | Select-Object -Last 1
            $failure = Get-CodexCdpResponseFailure -ResponseText ([string]$response)
            if ($failure) { throw $failure }
            $value = ([string]$response | ConvertFrom-Json).result.result.value
            if ($null -eq $value) { throw 'No compatibility result' }
            $observed = $true
            $missing = @($value)
            if ($missing.Count -eq 0) { break }
        } catch { $observed = $false; $missing = @($_.Exception.Message) }
        Start-Sleep -Milliseconds 1000
    } while ([DateTime]::UtcNow -lt $deadline)

    $result = if ($missing.Count -eq 0) { 'passed' } elseif ($observed) { 'failed' } else { 'unknown' }
    [pscustomobject]@{ Result=$result; Issues=$missing }
}

function Invoke-CodexStartupCompatibilityCheck {
    param([Parameter(Mandatory)]$Target)

    if ([string]$Target.url -ne 'app://-/index.html') { return }
    $version = [string](Get-CodexInstallInfo).PackageVersion
    if ([string]::IsNullOrWhiteSpace($version)) { return }

    $mutex = [Threading.Mutex]::new($false, 'Local\CodexPlusStartupCompatibility')
    $owned = $false
    try {
        try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { return }
        $recordPath = Join-Path (Get-CodexPlusStateRoot) 'startup-compatibility.json'
        $record = $null
        if (Test-Path -LiteralPath $recordPath) {
            try { $record = Get-Content -LiteralPath $recordPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
        }
        if ($record.Result -eq 'passed' -and [string]$record.PackageVersion -eq $version) { return }

        $probe = Test-CodexRendererCompatibility -Target $Target
        $result = $probe.Result
        $missing = $probe.Issues
        [pscustomobject]@{
            PackageVersion = $version
            Result = $result
            CheckedAt = [DateTimeOffset]::Now.ToString('o')
            Issues = $missing
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $recordPath -Encoding UTF8
        if ($result -eq 'failed') {
            $message = "Codex Plus compatibility check failed for Codex $version. " + ($missing -join ', ')
            $literal = $message | ConvertTo-Json -Compress
            $alertExpression = @"
(() => {
  const id = 'codex-plus-compatibility-alert';
  document.getElementById(id)?.remove();
  const banner = document.createElement('div');
  banner.id = id;
  banner.setAttribute('role', 'alert');
  banner.style.cssText = 'position:fixed;top:12px;right:12px;z-index:2147483647;max-width:420px;padding:12px;background:#802828;color:white;border-radius:8px;box-shadow:0 2px 8px #0006';
  banner.textContent = $literal;
  const close = document.createElement('button');
  close.textContent = 'Dismiss';
  close.style.cssText = 'margin-left:12px;text-decoration:underline';
  close.onclick = () => banner.remove();
  banner.appendChild(close);
  document.body.appendChild(banner);
})()
"@
            $command = New-CodexCdpCommand -Id 9102 -Method 'Runtime.evaluate' -Params @{ expression = $alertExpression }
            try { Invoke-CodexCdpCommand -WebSocketDebuggerUrl $Target.webSocketDebuggerUrl -Command $command | Out-Null } catch { }
        }
    } finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}

function Invoke-CodexPlusInjectionForTarget {
    param(
        [Parameter(Mandatory)]$Target,
        [Parameter(Mandatory)][string]$Payload,
        [switch]$SkipNewDocumentInstall
    )

    $commands = @()
    if (-not $SkipNewDocumentInstall) {
        $commands += New-CodexCdpCommand -Id 1 -Method 'Page.addScriptToEvaluateOnNewDocument' -Params @{
                source = $Payload
                runImmediately = $true
            }
    }
    $commands += New-CodexCdpCommand -Id 2 -Method 'Runtime.evaluate' -Params @{
            expression = $Payload
            awaitPromise = $true
            returnByValue = $true
        }

    foreach ($command in $commands) {
        # Invoke-CodexCdpCommand also emits the awaited WebSocket tasks; the
        # DevTools JSON response is always the last pipeline item.
        $responseText = Invoke-CodexCdpCommand -WebSocketDebuggerUrl $Target.webSocketDebuggerUrl -Command $command |
            Select-Object -Last 1
        $failure = Get-CodexCdpResponseFailure -ResponseText ([string]$responseText)
        if ($failure) {
            throw "Codex Plus payload injection failed ($($command.method)): $failure"
        }
    }

    # A response without an exception is still not proof that the payload ran.
    # The payload registers its version first, so require it in the live page.
    $verifyCommand = New-CodexCdpCommand -Id 4 -Method 'Runtime.evaluate' -Params @{
        expression = "typeof window.__CODEX_PLUS_PAYLOAD_VERSION === 'string' ? window.__CODEX_PLUS_PAYLOAD_VERSION : ''"
        returnByValue = $true
    }
    $verifyText = Invoke-CodexCdpCommand -WebSocketDebuggerUrl $Target.webSocketDebuggerUrl -Command $verifyCommand |
        Select-Object -Last 1
    $verifyFailure = Get-CodexCdpResponseFailure -ResponseText ([string]$verifyText)
    if ($verifyFailure) {
        throw "Codex Plus payload verification failed: $verifyFailure"
    }
    $verifyValue = [string](([string]$verifyText | ConvertFrom-Json).result.result.value)
    if ([string]::IsNullOrWhiteSpace($verifyValue)) {
        throw 'Codex Plus payload verification failed: the page did not register __CODEX_PLUS_PAYLOAD_VERSION.'
    }

    $usageTitle = Get-CodexUsageWindowTitle
    $usageTitleLiteral = ([string]$usageTitle | ConvertTo-Json -Compress)
    $usagePublish = New-CodexCdpCommand -Id 3 -Method 'Runtime.evaluate' -Params @{
        expression = "window.__CODEX_PLUS_USAGE_WINDOW_TITLE = $usageTitleLiteral; window.dispatchEvent(new Event('codex-plus-usage-updated'));"
        returnByValue = $true
    }
    Invoke-CodexCdpCommand -WebSocketDebuggerUrl $Target.webSocketDebuggerUrl -Command $usagePublish | Out-Null
    try { Invoke-CodexStartupCompatibilityCheck -Target $Target } catch { Write-Warning $_.Exception.Message }
}

function Invoke-CodexPlusInjection {
    param(
        [Parameter(Mandatory)][int]$Port,
        [AllowEmptyString()][string]$LauncherKey,
        [AllowEmptyString()][string]$AgentTitle = ''
    )

    if (-not $script:CodexPlusInjectedTargetIds) {
        $script:CodexPlusInjectedTargetIds = @{}
    }
    $injectedCount = 0

    $payload = Get-CodexPlusPayloadBundle
    $targets = @(Wait-CodexDevToolsTargets -Port $Port)
    if ($targets.Count -eq 0) {
        Start-Sleep -Seconds 5
        $targets = @(Wait-CodexDevToolsTargets -Port $Port -TimeoutSeconds 20)
    }
    if ($targets.Count -eq 0) {
        Write-Warn "Codex DevTools target was not found on port $Port."
        return $false
    }

    foreach ($target in $targets) {
        try {
            $targetId = [string]$target.id
            if ($targetId -and $script:CodexPlusInjectedTargetIds.ContainsKey($targetId)) {
                $injectedCount++
                continue
            }

            Invoke-CodexPlusInjectionForTarget -Target $target -Payload $payload
            if ($targetId) {
                $script:CodexPlusInjectedTargetIds[$targetId] = $true
            }
            $injectedCount++
            # A newly opened project target exposes its project context as soon as
            # this injection completes. Sync native titles before moving on to
            # other targets so the taskbar does not wait for the whole batch.
            Update-CodexWindowTitles -Port $Port -LauncherKey $LauncherKey -AgentTitle $AgentTitle | Out-Null
            # A newly-created project target can finish adopting its pending
            # context just after Runtime.evaluate returns. Retry briefly so
            # the native taskbar title observes the project name as soon as it
            # becomes available, instead of leaving the window on its launch
            # Stop retrying as soon as titles are stable to avoid unnecessary
            # DevTools round-trips on targets that resolve quickly.
            foreach ($titleSyncDelay in @(100, 250, 500, 1000)) {
                Start-Sleep -Milliseconds $titleSyncDelay
                $titleChanged = Update-CodexWindowTitles -Port $Port -LauncherKey $LauncherKey -AgentTitle $AgentTitle
                if (-not $titleChanged) { break }
            }
        } catch {
            Write-Warn "Codex Plus injection failed for target '$($target.title)': $($_.Exception.Message)"
        }
    }
    Update-CodexWindowTitles -Port $Port -LauncherKey $LauncherKey -AgentTitle $AgentTitle | Out-Null
    return ($injectedCount -gt 0)
}
