$script:CodexPlusAgentLanguageMarker = '# Codex Plus agent language'
$script:CodexPlusAgentLanguageAgentsMarker = '<!-- Codex Plus managed language -->'
$script:CodexPlusAgentLanguageInstruction = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('16LXoNeUINeR16LXkdeo15nXqiDXkNec15Ag15DXnSDXlNee16nXqtee16kg157Xkden16kg15HXntek15XXqNepINep16TXlCDXkNeX16jXqi4g16nXnteV16gg16fXldeTLCDXpNen15XXk9eV16osINeg16rXmdeR15nXnSwg15vXqteV15HXldeqIFVSTCDXldep157XldeqINee15XXpteo15nXnSDXnNec15Ag16nXmdeg15XXmS4='))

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

function ConvertTo-CodexPlusTomlString {
    param([Parameter(Mandatory)][string]$Value)

    return '"' + $Value.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n') + '"'
}

function Set-CodexPlusAgentLanguageConfig {
    param([Parameter(Mandatory)][bool]$Enabled)

    $agentHome = Get-CodexPlusAgentHome
    $path = Get-CodexPlusAgentConfigPath
    $agentsPath = Join-Path $agentHome 'AGENTS.md'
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

    $agentsExisting = if (Test-Path -LiteralPath $agentsPath) {
        [System.IO.File]::ReadAllText($agentsPath)
    } else {
        ''
    }
    $escapedAgentsMarker = [regex]::Escape($script:CodexPlusAgentLanguageAgentsMarker)
    $managedAgentsPattern = "(?m)^$escapedAgentsMarker\r?\n^.*(?:\r?\n|$)"
    $agentsClean = [regex]::Replace($agentsExisting, $managedAgentsPattern, '')
    $agentsTrimmed = $agentsClean.Trim()
    $agentsContent = if ($Enabled) {
        $managedAgentsBlock = "$script:CodexPlusAgentLanguageAgentsMarker`r`n$(Get-CodexPlusAgentLanguageInstruction)`r`n"
        if ($agentsTrimmed) {
            "$managedAgentsBlock`r`n$agentsTrimmed`r`n"
        } else {
            $managedAgentsBlock
        }
    } elseif ($agentsTrimmed) {
        "$agentsTrimmed`r`n"
    } else {
        ''
    }

    $temporary = "$path.$PID.tmp"
    [System.IO.File]::WriteAllText($temporary, $content, [System.Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $temporary -Destination $path -Force | Out-Null
    $agentsTemporary = "$agentsPath.$PID.tmp"
    [System.IO.File]::WriteAllText($agentsTemporary, $agentsContent, [System.Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $agentsTemporary -Destination $agentsPath -Force | Out-Null
    return $path
}
