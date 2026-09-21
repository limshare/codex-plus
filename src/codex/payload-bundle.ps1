function Get-CodexPlusPayloadBundle {
    return @(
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
