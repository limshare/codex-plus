function Get-CodexPlusPayloadBundle {
    $payloadVersion = 'page-health-state-machine-20260921.3'
    $payloadVersionLiteral = $payloadVersion | ConvertTo-Json -Compress
    return @(
        "(function(){window.__CODEX_PLUS_PAYLOAD_VERSION=$payloadVersionLiteral;})();"
        Get-CodexPlusSharedPayload
        Get-CodexNewChatButtonPayload
        Get-CodexPlusPayload
        Get-CodexPlusPayloadPlan
        Get-CodexContextBadgePayload
        Get-CodexActivityOnboardingHiderPayload
        Get-CodexOpenElsewhereHiderPayload
        Get-CodexSplitModelEffortSelectorPayload
        Get-CodexProjectSelectorGuardPayload
        Get-CodexSidebarPagingPayload
        Get-CodexNewWindowButtonPayload
        Get-CodexAutoContinuePayload
    ) -join "`n"
}
