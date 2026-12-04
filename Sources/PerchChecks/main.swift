import Foundation

MainActor.assumeIsolated {
    runSmokeChecks()
    runPersistenceChecks()
    runTaskChecks()
    runNoteChecks()
    runFocusChecks()
    runFocusDialChecks()
    runNoiseChecks()
    runGeometryChecks()
    runSettingsChecks()
    runCalendarChecks()
    runCalendarQueryChecks()
    runAlertChecks()
    runClipChecks()
    runMusicChecks()
    runArtworkTintChecks()
    runCoverPaletteChecks()
    runPlayerControlChecks()
    runCalendarFixChecks()
    runAlertQueueChecks()
    runUpdatedAtChecks()
    runPhraseChecks()
    runPlanningChecks()
    runInsightChecks()
    runSyncChecks()
    runPhraseFixChecks()
    runSyncSafetyChecks()
    runCommandChecks()
    runSpotlightChecks()
    runPolishChecks()
    runSharedAttachmentChecks()
    runShelfChecks()
    runShelfFixChecks()
    runInkChecks()
    runUIModelChecks()
    runSweepChecks()
    runBrowserChecks()

    if Harness.failures.isEmpty {
        print("ALL CHECKS PASSED (\(Harness.expectations) expectations)")
        exit(0)
    } else {
        Harness.failures.forEach { print($0) }
        print("\(Harness.failures.count) FAILED of \(Harness.expectations) expectations")
        exit(1)
    }
}
