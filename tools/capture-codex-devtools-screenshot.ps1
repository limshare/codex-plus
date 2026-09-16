param(
    [Parameter(Mandatory)][int]$Port,
    [Parameter(Mandatory)][string]$Id,
    [Parameter(Mandatory)][string]$OutputPath
)

$rawList = (Invoke-WebRequest -Uri "http://127.0.0.1:$Port/json/list" -UseBasicParsing).Content
$decoded = $rawList | ConvertFrom-Json
if ($decoded -is [System.Array]) {
    $targets = @($decoded)
} else {
    $properties = @($decoded.PSObject.Properties)
    $targetCount = ($properties | ForEach-Object { @($_.Value).Count } | Measure-Object -Maximum).Maximum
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
$page = $targets | Where-Object { $_.type -eq 'page' -and $_.id -eq $Id } | Select-Object -First 1
if (-not $page) { throw "No debugger target found on port $Port with id '$Id'." }

$client = [System.Net.WebSockets.ClientWebSocket]::new()
try {
    $client.ConnectAsync([Uri]$page.webSocketDebuggerUrl, [Threading.CancellationToken]::None).GetAwaiter().GetResult() | Out-Null

    $command = @{
        id = 1
        method = 'Page.captureScreenshot'
        params = @{
            format = 'png'
            captureBeyondViewport = $true
        }
    } | ConvertTo-Json -Depth 10 -Compress

    $bytes = [Text.Encoding]::UTF8.GetBytes($command)
    $client.SendAsync(
        [ArraySegment[byte]]::new($bytes),
        [System.Net.WebSockets.WebSocketMessageType]::Text,
        $true,
        [Threading.CancellationToken]::None
    ).GetAwaiter().GetResult() | Out-Null

    $buffer = New-Object byte[] 65536
    $segment = [ArraySegment[byte]]::new($buffer)
    while ($true) {
        $message = New-Object System.Collections.Generic.List[byte]
        $result = $client.ReceiveAsync($segment, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
        if ($result.Count -gt 0) { $message.AddRange([byte[]]$buffer[0..($result.Count - 1)]) }
        while (-not $result.EndOfMessage) {
            $result = $client.ReceiveAsync($segment, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
            if ($result.Count -gt 0) { $message.AddRange([byte[]]$buffer[0..($result.Count - 1)]) }
        }
        $response = ([Text.Encoding]::UTF8.GetString($message.ToArray())) | ConvertFrom-Json
        if ($response.id -eq 1) {
            if ($response.error) { throw ($response.error.message) }
            [IO.File]::WriteAllBytes($OutputPath, [Convert]::FromBase64String($response.result.data))
            Write-Output $OutputPath
            break
        }
    }
} finally {
    if ($client.State -eq [System.Net.WebSockets.WebSocketState]::Open) {
        $client.CloseAsync(
            [System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure,
            'done',
            [Threading.CancellationToken]::None
        ).GetAwaiter().GetResult() | Out-Null
    }
    $client.Dispose()
}
