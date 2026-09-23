$script:CodexPlusAgentLanguageAgentsMarker = '<!-- Codex Plus managed language -->'
$script:CodexPlusAgentLanguageAgentsEndMarker = '<!-- End Codex Plus managed language -->'
$script:CodexPlusAgentLanguageInstruction = 'Answer in Hebrew even if the user writes in another language, unless the user explicitly requests another language. Keep code, commands, paths, URLs, and product names unchanged.'

function Get-CodexPlusAgentLanguageInstruction {
    return $script:CodexPlusAgentLanguageInstruction
}

function Get-CodexPlusAgentHome {
    # Use the regular Windows Codex home, including when launched from an old
    # Plus process whose inherited CODEX_HOME still points at the private home.
    $userProfilePath = $env:USERPROFILE
    if ([string]::IsNullOrWhiteSpace($userProfilePath)) {
        $userProfilePath = [Environment]::GetFolderPath('UserProfile')
    }
    if ([string]::IsNullOrWhiteSpace($userProfilePath)) {
        throw 'Cannot resolve the Windows user profile for the shared Codex home.'
    }
    return Join-Path $userProfilePath '.codex'
}

function Get-CodexPlusAgentConfigPath {
    return Join-Path (Get-CodexPlusAgentHome) 'config.toml'
}

function Get-CodexPlusAgentLanguageEnabled {
    param($State)

    if ($State -and $State.PSObject.Properties.Name -contains 'ReplyLanguageEnabled') {
        return [bool]$State.ReplyLanguageEnabled
    }
    return $true
}

function Resolve-CodexPlusAgentLanguageEnabled {
    param(
        [AllowEmptyString()][string]$Requested,
        $State
    )

    if ($Requested -and $Requested -notin @('Hebrew', 'Off')) {
        throw "ReplyLanguage must be 'Hebrew' or 'Off'."
    }

    switch ($Requested.ToLowerInvariant()) {
        'hebrew' { return $true }
        'off' { return $false }
        default { return Get-CodexPlusAgentLanguageEnabled -State $State }
    }
}

function Set-CodexPlusAgentLanguageConfig {
    param([Parameter(Mandatory)][bool]$Enabled)

    $agentHome = Get-CodexPlusAgentHome
    $path = Get-CodexPlusAgentConfigPath
    if (-not (Test-Path -LiteralPath $agentHome)) {
        New-Item -ItemType Directory -Force -Path $agentHome | Out-Null
    }
    $existing = if (Test-Path -LiteralPath $path) { [IO.File]::ReadAllText($path) } else { '' }

    # Tokenize strings and comments so table-like text inside a multiline value
    # cannot be mistaken for a real TOML table boundary.
    $stringPattern = @'
"""(?:\\[\s\S]|"(?!"")|[^"\\])*"""|"(?:\\[^\r\n]|[^"\\\r\n])*"|'''[\s\S]*?'''|'[^'\r\n]*'
'@
    $tokenPattern = '(?<string>' + $stringPattern.Trim() + ')|(?<comment>#[^\r\n]*)|(?<table>^\s*\[)|(?<key>^[ \t]*(?:developer_instructions|"developer_instructions"|''developer_instructions'')[ \t]*=[ \t]*)'
    $valueMatch = $null
    $awaitingValue = $false
    foreach ($token in [regex]::Matches($existing, $tokenPattern, 'Multiline')) {
        if ($token.Groups['table'].Success) { break }
        if ($awaitingValue) {
            if (-not $token.Groups['string'].Success) { throw 'developer_instructions must be a TOML string.' }
            $valueMatch = $token
            break
        }
        if ($token.Groups['key'].Success) { $awaitingValue = $true }
    }
    if ($awaitingValue -and -not $valueMatch) { throw 'Cannot read developer_instructions string.' }
    if (-not $Enabled -and -not $valueMatch) { return $path }

    $quote = '"'
    $body = ''
    if ($valueMatch) {
        $raw = $valueMatch.Value
        $quote = $raw.Substring(0, 1)
        if ($raw.StartsWith('"""') -or $raw.StartsWith("'''")) { $quote = $raw.Substring(0, 3) }
        $body = $raw.Substring($quote.Length, $raw.Length - 2 * $quote.Length)
    }
    $basic = $quote.StartsWith('"')
    $separator = if ($basic) { '\n\n' } else { [string]::Concat([char]10, [char]10) }
    $lineBreak = if ($basic) { '\n' } else { [string][char]10 }
    $startMarker = $script:CodexPlusAgentLanguageAgentsMarker
    $endMarker = $script:CodexPlusAgentLanguageAgentsEndMarker
    # Only fully delimited blocks are managed; no legacy-format migration.
    $pattern = '(?:' + [regex]::Escape($separator) + ')?' + [regex]::Escape($startMarker) + '[\s\S]*?' + [regex]::Escape($endMarker)
    $body = [regex]::Replace($body, $pattern, '')
    if ($Enabled) {
        if ($body.Length -gt 0) { $body += $separator }
        $body += $startMarker + $lineBreak + (Get-CodexPlusAgentLanguageInstruction) + $lineBreak + $endMarker
        # Literal single-line strings need multiline delimiters for added lines.
        if ($quote -eq "'") { $quote = "'''" }
    }
    $replacement = $quote + $body + $quote
    $content = if ($valueMatch) {
        $existing.Substring(0, $valueMatch.Index) + $replacement + $existing.Substring($valueMatch.Index + $valueMatch.Length)
    } else {
        'developer_instructions = ' + $replacement + [Environment]::NewLine + $existing
    }
    $temporary = "$path.$PID.tmp"
    [IO.File]::WriteAllText($temporary, $content, [Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $temporary -Destination $path -Force | Out-Null
    return $path
}
