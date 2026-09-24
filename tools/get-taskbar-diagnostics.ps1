param(
    [Parameter(Mandatory)][int]$BrowserProcessId,
    [string]$ScreenshotPath
)
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'patch.ps1') -SkipMain
Get-CodexPlusAgentTaskbarIconHandle -InitializeOnly | Out-Null
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class TaskbarDiagnostics {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string name, string title);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hwnd, out Rect rect);
    [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr hwnd);
}
'@
foreach ($handle in @(Get-CodexVisibleWindowHandles -ProcessId $BrowserProcessId)) {
    $sizes = @{}
    foreach ($large in @($false,$true)) {
        $icon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($handle,$large)
        $size = $null
        try { $size = [Drawing.Icon]::FromHandle($icon).Size } catch { }
        $sizes[$large.ToString()] = [ordered]@{ handle=[int64]$icon; width=$size.Width; height=$size.Height }
    }
    [pscustomobject]@{
        hwnd=[int64]$handle; title=(Get-CodexNativeWindowTitle $handle)
        dpi=[TaskbarDiagnostics]::GetDpiForWindow($handle)
        small=$sizes['False']; large=$sizes['True']
    } | ConvertTo-Json -Depth 4
}
if ($ScreenshotPath) {
    $oldContext = [TaskbarDiagnostics]::SetThreadDpiAwarenessContext([IntPtr](-4))
    try {
        $taskbar = [TaskbarDiagnostics]::FindWindow('Shell_TrayWnd', $null)
        $rect = [TaskbarDiagnostics+Rect]::new()
        if (-not [TaskbarDiagnostics]::GetWindowRect($taskbar,[ref]$rect)) { throw 'Taskbar bounds unavailable.' }
        $bitmap = [Drawing.Bitmap]::new($rect.Right-$rect.Left, $rect.Bottom-$rect.Top)
        $graphics = [Drawing.Graphics]::FromImage($bitmap)
        try {
            $graphics.CopyFromScreen($rect.Left,$rect.Top,0,0,$bitmap.Size)
            $bitmap.Save([IO.Path]::GetFullPath($ScreenshotPath))
        } finally { $graphics.Dispose(); $bitmap.Dispose() }
    } finally { [void][TaskbarDiagnostics]::SetThreadDpiAwarenessContext($oldContext) }
}
