param(
    [int]$Port = 0,
    [string]$Title,
    [string]$Id,
    [string]$OutputPath = "codex_sidebar_screenshot.png"
)

. (Join-Path $PSScriptRoot 'resolve-codex-plus-port.ps1')
$resolvedPort = Get-CodexPlusDebugPort -Port $Port
$list = Invoke-RestMethod -Uri "http://127.0.0.1:$resolvedPort/json/list" -UseBasicParsing
$pages = if ($list -is [System.Array]) { $list } else { $list.value }
$page = $pages |
  Where-Object { $_.type -eq 'page' -and $_.webSocketDebuggerUrl -and $_.url -like 'app://*' } |
  Where-Object { [string]::IsNullOrWhiteSpace($Title) -or $_.title -eq $Title } |
  Where-Object { [string]::IsNullOrWhiteSpace($Id) -or $_.id -eq $Id } |
  Select-Object -First 1
if (-not $page) { throw 'No debugger target found' }

$client = [System.Net.WebSockets.ClientWebSocket]::new()
$wsUrl = ([string]$page.webSocketDebuggerUrl) -replace '^ws://127\.0\.0\.1:', 'ws://localhost:'
$client.ConnectAsync([Uri]$wsUrl, [Threading.CancellationToken]::None).GetAwaiter().GetResult()

$cmd = @{ id = 1; method = 'Page.captureScreenshot'; params = @{ format = 'png' } }
$json = $cmd | ConvertTo-Json -Depth 20 -Compress
$bytes = [Text.Encoding]::UTF8.GetBytes($json)
$client.SendAsync([ArraySegment[byte]]::new($bytes), [System.Net.WebSockets.WebSocketMessageType]::Text, $true, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
$buf = New-Object byte[] 65536
$recv = [ArraySegment[byte]]::new($buf)
$msg = New-Object System.Collections.Generic.List[byte]
while($true){
  $res = $client.ReceiveAsync($recv, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
  if($res.Count -gt 0){ $msg.AddRange([byte[]]$buf[0..($res.Count-1)]) }
  if($res.EndOfMessage){
    $text = [Text.Encoding]::UTF8.GetString($msg.ToArray())
    $resp = $text | ConvertFrom-Json
    if($resp.id -eq 1){
      $b64 = $resp.result.data
      $bytesOut = [Convert]::FromBase64String($b64)
      [IO.File]::WriteAllBytes($OutputPath, $bytesOut)
      Write-Host "Screenshot saved to $OutputPath ($($bytesOut.Length) bytes)"
      break
    }
    $msg.Clear()
  }
}
$client.CloseAsync([System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure,'done',[Threading.CancellationToken]::None).GetAwaiter().GetResult()
$client.Dispose()
