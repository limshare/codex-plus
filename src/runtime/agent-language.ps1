$script:CodexPlusAgentLanguageMarker = '# Codex Plus agent language'
$script:CodexPlusAgentLanguageInstruction = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('16LXoNeUINeR16LXkdeo15nXqiDXm9eR16jXmdeo16og157Xl9eT15wuINep157XldeoINen15XXkywg16TXp9eV15PXldeqLCDXoNeq15nXkdeZ150sINeb16rXldeR15XXqiBVUkwg15XXqdee15XXqiDXnteV16bXqNeZ150g15zXnNeQINep15nXoNeV15ku'))

function Get-CodexPlusAgentLanguageInstruction {
    return $script:CodexPlusAgentLanguageInstruction
}

function Get-CodexPlusAgentHome {
    return Join-Path (Get-CodexRtlStateRoot) 'codex-home'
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
        Get-Content -LiteralPath $path -Raw
    } else {
        ''
    }
    $escapedMarker = [regex]::Escape($script:CodexPlusAgentLanguageMarker)
    $clean = [regex]::Replace(
        $existing,
        "(?ms)^$escapedMarker\r?\n(?:developer_instructions\s*=.*\r?\n)?",
        ''
    ).Trim()

    $content = if ($Enabled) {
        $line = 'developer_instructions = ' + (ConvertTo-CodexPlusTomlString -Value (Get-CodexPlusAgentLanguageInstruction))
        if ($clean) {
            "$script:CodexPlusAgentLanguageMarker`r`n$line`r`n`r`n$clean`r`n"
        } else {
            "$script:CodexPlusAgentLanguageMarker`r`n$line`r`n"
        }
    } elseif ($clean) {
        "$clean`r`n"
    } else {
        ''
    }

    $temporary = "$path.$PID.tmp"
    [System.IO.File]::WriteAllText($temporary, $content, [System.Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $temporary -Destination $path -Force | Out-Null
    return $path
}
