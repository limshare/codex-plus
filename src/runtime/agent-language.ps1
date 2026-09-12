$script:CodexPlusAgentLanguageMarker = '# Codex Plus agent language'
$script:CodexPlusAgentLanguageInstruction = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('16LXoNeUINeR16LXkdeo15nXqiDXm9eR16jXmdeo16og157Xl9eT15wuINep157XldeoINen15XXkywg16TXp9eV15PXldeqLCDXoNeq15nXkdeZ150sINeb16rXldeR15XXqiBVUkwg15XXqdee15XXqiDXnteV16bXqNeZ150g15zXnNeQINep15nXoNeV15ku'))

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

    if ($State -and $State.PSObject.Properties.Name -contains 'HebrewReplyEnabled') {
        return [bool]$State.HebrewReplyEnabled
    }
    if ($State -and $State.PSObject.Properties.Name -contains 'AgentLanguageEnabled') {
        return [bool]$State.AgentLanguageEnabled
    }
    return $true
}

function Resolve-CodexPlusAgentLanguageEnabled {
    param(
        [AllowEmptyString()][string]$Requested,
        $State
    )

    if ($Requested -and $Requested -notin @('on', 'off')) {
        throw "HebrewReply must be 'on' or 'off'."
    }

    switch ($Requested.ToLowerInvariant()) {
        'on' { return $true }
        'off' { return $false }
        default { return Get-CodexPlusAgentLanguageEnabled -State $State }
    }
}

function ConvertTo-CodexPlusTomlString {
    param([Parameter(Mandatory)][string]$Value)

    return '"' + $Value.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n') + '"'
}

function Set-CodexPlusAgentLanguageConfig {
    param([Parameter(Mandatory)][bool]$Enabled)

    $agentHome = Get-CodexPlusAgentHome
    $path = Get-CodexPlusAgentConfigPath
    if (-not (Test-Path -LiteralPath $agentHome)) {
        New-Item -ItemType Directory -Force -Path $agentHome | Out-Null
    }

    $existing = if (Test-Path -LiteralPath $path) {
        [System.IO.File]::ReadAllText($path)
    } else {
        ''
    }

    # Remove only the block owned by Codex Plus. Do not use dot-all matching:
    # the managed developer_instructions value must never consume the rest of
    # the shared TOML file.
    $escapedMarker = [regex]::Escape($script:CodexPlusAgentLanguageMarker)
    $managedPattern = "(?m)^$escapedMarker\r?\n^developer_instructions\s*=\s*.*(?:\r?\n|$)"
    $hadManagedBlock = [regex]::IsMatch($existing, $managedPattern)
    $clean = [regex]::Replace($existing, $managedPattern, '')

    # A second unowned developer_instructions key would make TOML invalid.
    # Refuse to overwrite a user's instruction rather than silently replacing
    # it; the user can remove or merge that line explicitly and retry.
    if ($Enabled -and $clean -match '(?m)^\s*developer_instructions\s*=') {
        throw 'Shared config already contains developer_instructions outside the Codex Plus managed block.'
    }

    $trimmed = $clean.Trim()
    $content = if ($Enabled) {
        $line = 'developer_instructions = ' + (ConvertTo-CodexPlusTomlString -Value (Get-CodexPlusAgentLanguageInstruction))
        if ($trimmed) {
            "$script:CodexPlusAgentLanguageMarker`r`n$line`r`n`r`n$trimmed`r`n"
        } else {
            "$script:CodexPlusAgentLanguageMarker`r`n$line`r`n"
        }
    } elseif ($trimmed) {
        "$trimmed`r`n"
    } else {
        ''
    }

    $temporary = "$path.$PID.tmp"
    [System.IO.File]::WriteAllText($temporary, $content, [System.Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $temporary -Destination $path -Force | Out-Null
    return $path
}
