$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'patch.ps1') -SkipMain
Get-CodexPlusAgentTaskbarIconHandle -InitializeOnly | Out-Null
foreach ($count in @(0,1,2,99)) {
    $handle = Get-CodexPlusWorkingTaskbarOverlayIconHandle -UnreadCount $count
    if ($handle -eq [IntPtr]::Zero) { throw 'Working overlay was not created.' }
    if ($handle -ne (Get-CodexPlusWorkingTaskbarOverlayIconHandle -UnreadCount $count)) { throw 'Overlay cache changed its handle.' }
    $bitmap = [Drawing.Icon]::FromHandle($handle).ToBitmap()
    $base = $null
    try {
        if ($bitmap.Width -ne 16 -or $bitmap.Height -ne 16) { throw 'Wrong overlay size.' }
        $teal = 0
        for ($y=0; $y -lt 8; $y++) {
            for ($x=0; $x -lt 8; $x++) {
                $pixel = $bitmap.GetPixel($x,$y)
                if ($pixel.A -gt 100 -and $pixel.G -gt $pixel.R+40 -and $pixel.B -gt $pixel.R+40) { $teal++ }
            }
        }
        if ($teal -lt 5) { throw "Working gear missing with unread count $count" }
        if ($count -gt 0) {
            $base = [Drawing.Icon]::FromHandle((Get-CodexPlusUnreadTaskbarOverlayIconHandle -UnreadCount $count)).ToBitmap()
            for ($y=8; $y -lt 16; $y++) {
                for ($x=0; $x -lt 16; $x++) {
                    if ($base.GetPixel($x,$y).ToArgb() -ne $bitmap.GetPixel($x,$y).ToArgb()) { throw 'Working overlay changed the lower unread-number pixels.' }
                }
            }
        }
    } finally { $bitmap.Dispose(); if ($base) { $base.Dispose() } }
}
Write-Output 'Working gear, preserved unread pixels, sizes and cached handles passed.'

foreach ($size in @(16, 20, 24, 32, 40, 48)) {
    foreach ($count in @(1, 2, 10, 99)) {
        $unreadHandle = Get-CodexPlusUnreadTaskbarOverlayIconHandle -UnreadCount $count -IconSize $size
        if ($unreadHandle -eq [IntPtr]::Zero) { throw "Unread overlay handle zero for size $size count $count" }
        $unreadHandleCached = Get-CodexPlusUnreadTaskbarOverlayIconHandle -UnreadCount $count -IconSize $size
        if ($unreadHandle -ne $unreadHandleCached) { throw "Unread overlay cache mismatch for size $size count $count" }
        $bmp = [Drawing.Icon]::FromHandle($unreadHandle).ToBitmap()
        try {
            if ($bmp.Width -ne $size -or $bmp.Height -ne $size) { throw "Unread overlay raster size mismatch: expected $size, got $($bmp.Width)" }
        } finally { $bmp.Dispose() }

        $workingHandle = Get-CodexPlusWorkingTaskbarOverlayIconHandle -UnreadCount $count -IconSize $size
        if ($workingHandle -eq [IntPtr]::Zero) { throw "Working overlay handle zero for size $size count $count" }
        $workingHandleCached = Get-CodexPlusWorkingTaskbarOverlayIconHandle -UnreadCount $count -IconSize $size
        if ($workingHandle -ne $workingHandleCached) { throw "Working overlay cache mismatch for size $size count $count" }
        $wbmp = [Drawing.Icon]::FromHandle($workingHandle).ToBitmap()
        try {
            if ($wbmp.Width -ne $size -or $wbmp.Height -ne $size) { throw "Working overlay raster size mismatch: expected $size, got $($wbmp.Width)" }
        } finally { $wbmp.Dispose() }
    }
}
Write-Output 'DPI-scaled unread and working overlay icon sizes and cache verification passed.'
