param(
    [Parameter(Mandatory)][int]$Port,
    [Parameter(Mandatory)][string]$OutputPath,
    [string]$Url,
    [string]$Id,
    [double]$ClipX,
    [double]$ClipY,
    [double]$ClipWidth,
    [double]$ClipHeight
)

$ErrorActionPreference = 'Stop'
$rawList = (Invoke-WebRequest -Uri "http://127.0.0.1:$Port/json/list" -UseBasicParsing).Content
$targets = @($rawList | ConvertFrom-Json) | Where-Object {
    $_.type -eq 'page' -and $_.url -like 'app://*'
}
if ($Url) { $targets = @($targets | Where-Object { $_.url -eq $Url }) }
if ($Id) { $targets = @($targets | Where-Object { $_.id -eq $Id }) }
$target = $targets | Select-Object -First 1
if (-not $target) { throw "No matching Codex page target found on port $Port." }

$client = [System.Net.WebSockets.ClientWebSocket]::new()
try {
    $wsUrl = ([string]$target.webSocketDebuggerUrl) -replace '^ws://127\.0\.0\.1:', 'ws://localhost:'
    $client.ConnectAsync([Uri]$wsUrl, [Threading.CancellationToken]::None).GetAwaiter().GetResult() | Out-Null
    $params = @{ format = 'png'; fromSurface = $true }
    if ($ClipWidth -gt 0 -and $ClipHeight -gt 0) {
        $params.clip = @{ x = $ClipX; y = $ClipY; width = $ClipWidth; height = $ClipHeight; scale = 1 }
    }
    $command = @{ id = 1; method = 'Page.captureScreenshot'; params = $params } | ConvertTo-Json -Compress
    $bytes = [Text.Encoding]::UTF8.GetBytes($command)
    $client.SendAsync([ArraySegment[byte]]::new($bytes), [Net.WebSockets.WebSocketMessageType]::Text, $true, [Threading.CancellationToken]::None).GetAwaiter().GetResult() | Out-Null
    $buffer = New-Object byte[] 1048576
    $segment = [ArraySegment[byte]]::new($buffer)
    $message = New-Object System.Collections.Generic.List[byte]
    do {
        $result = $client.ReceiveAsync($segment, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
        if ($result.Count -gt 0) { $message.AddRange([byte[]]$buffer[0..($result.Count - 1)]) }
    } while (-not $result.EndOfMessage)
    $payload = [Text.Encoding]::UTF8.GetString($message.ToArray()) | ConvertFrom-Json
    if (-not $payload.result.data) { throw 'DevTools screenshot response did not include image data.' }
    [IO.File]::WriteAllBytes($OutputPath, [Convert]::FromBase64String([string]$payload.result.data))
    [pscustomobject]@{ path = $OutputPath; targetId = $target.id; url = $target.url }
} finally {
    if ($client.State -eq [Net.WebSockets.WebSocketState]::Open) {
        $client.CloseAsync([Net.WebSockets.WebSocketCloseStatus]::NormalClosure, 'done', [Threading.CancellationToken]::None).GetAwaiter().GetResult() | Out-Null
    }
    $client.Dispose()
}
