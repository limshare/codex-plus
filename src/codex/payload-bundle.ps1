function Get-CodexPlusPayloadBundle {
    $bundle = @(
        Get-CodexRtlSharedPayload
        Get-CodexNewChatButtonPayload
        Get-CodexRtlPayload
        Get-CodexRtlPayloadPlan
        Get-CodexContextBadgePayload
        Get-CodexActivityOnboardingHiderPayload
        Get-CodexSplitModelEffortSelectorPayload
        Get-CodexProjectSelectorGuardPayload
        Get-CodexSidebarPagingPayload
        Get-CodexNewWindowButtonPayload
        Get-CodexAutoContinuePayload
    ) -join "`n"

    $fontPath = Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) 'runtime\assets') 'Vazirmatn-Variable.woff2'
    $fontBase64 = ''
    if (Test-Path -LiteralPath $fontPath) {
        $fontBase64 = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($fontPath))
    }
    return $bundle.Replace('__CODEX_PLUS_VAZIR_FONT__', $fontBase64)
}
