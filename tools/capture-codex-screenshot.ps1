param(
    [Parameter(Mandatory)][int]$Port,
    [Parameter(Mandatory)][string]$Id,
    [Parameter(Mandatory)][string]$Path
)

$raw = (Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$Port/json/list").Content | ConvertFrom-Json
$target = @($raw) | Where-Object { $_.id -eq $Id } | Select-Object -First 1
if (-not $target) { throw "DevTools target not found: $Id" }

$client = [Net.WebSockets.ClientWebSocket]::new()
try {
    $client.ConnectAsync([Uri]$target.webSocketDebuggerUrl, [Threading.CancellationToken]::None).GetAwaiter().GetResult() | Out-Null
    $command = @{ id = 1; method = 'Page.captureScreenshot'; params = @{ format = 'png'; fromSurface = $true } } | ConvertTo-Json -Compress
    $bytes = [Text.Encoding]::UTF8.GetBytes($command)
    $client.SendAsync([ArraySegment[byte]]::new($bytes), [Net.WebSockets.WebSocketMessageType]::Text, $true, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
    $buffer = New-Object byte[] 1048576
    $builder = [Text.StringBuilder]::new()
    do {
        $result = $client.ReceiveAsync([ArraySegment[byte]]::new($buffer), [Threading.CancellationToken]::None).GetAwaiter().GetResult()
        [void]$builder.Append([Text.Encoding]::UTF8.GetString($buffer, 0, $result.Count))
    } while (-not $result.EndOfMessage)
    $response = $builder.ToString() | ConvertFrom-Json
    if (-not $response.result.data) { throw 'DevTools did not return screenshot data.' }
    [IO.File]::WriteAllBytes($Path, [Convert]::FromBase64String($response.result.data))
} finally {
    $client.Dispose()
}
