import AppDependencies
import Foundation
import Models
import SharedUI

/// Launch-time bootstrap invoked once from the watchOS app's entry point.
///
/// Lives in `WatchUI` — the only package product the watch app target links —
/// so the thin `PixfinWatchApp` can trigger launch setup without importing the
/// service layer (or any SDK) directly. The watch analogue of `Root.AppLaunch`.
/// Starts crash reporting; in DEBUG it also seeds the App Store watch-screenshot
/// glance on request.
public enum WatchLaunch {

    public static func bootstrap() {
        CrashReporter.start()
        #if DEBUG
        seedScreenshotSnapshotIfRequested()
        #endif
    }

    #if DEBUG
    /// Manual App Store watch-screenshot capture (07_Watch). WCSession doesn't sync in the
    /// simulator, so a standalone watch sim has no cached snapshot and `TankGlancePage` shows its
    /// empty "start a tank on iPhone" state. Passing `-uitest-screenshot-watch` in the PixfinWatch
    /// scheme's Run arguments writes a curated active-tank snapshot to the App Group file the app
    /// reads on launch (`WatchSnapshotStore.load()` in `WatchAppFeature.onLoad`), so the glance
    /// renders a real tank — a sub-adult clownfish "Sunny", steps ring ~4/5, "Day 10".
    ///
    /// Set by hand in the scheme rather than appended by an `XCUIApplication` as `-key YES`, so
    /// it is typed as the single-token `-uitest-screenshot-watch`; `isEnabled` accepts that
    /// spelling alongside the pair form.
    ///
    /// Capture steps: PixfinWatch scheme → Run → Arguments → add `-uitest-screenshot-watch`; run
    /// on the Apple Watch Series 11 (46mm) / watchOS 26 sim; ⌘S; save as `en-US-07_Watch.png`.
    private static func seedScreenshotSnapshotIfRequested() {
        guard UITestLaunchArgument.screenshotWatch.isEnabled,
              let clownfish = BundledSpeciesRepository().species(id: "clownfish") else { return }

        // Started nine days ago, so it is on day 10: the glance works the day out again from
        // `startedAt` once the app is active, as the complication's timeline does, so a day number
        // written here alone would last only until then.
        let now = Date()
        let tank = Tank(
            startedAt: Calendar.current.date(byAdding: .day, value: -9, to: now) ?? now,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 15,
            companionSpecies: clownfish,
            journeyID: "tropical-reef-swim",
            growthSegmentsPerBar: max(1, clownfish.stageCount - 1),
            stepsSegmentsPerBar: 5,
            companionName: "Sunny"
        )
        // Steps ~4/5 of 60k, matching the 01_Hero framing: 48,000 steps is the third of the
        // clownfish's four growth segments, so a sub-adult one walk from maturing, near-full steps
        // ring, "Day 10" - the most grown a running tank's creature can be, since it matures on
        // the step that completes the tank. No walk, so the ring is the tank's, as it was drawn
        // when this capture was taken.
        WatchSnapshotStore.save(WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: 48_000,
            dayNumber: 10,
            creaturesRaised: 32,
            daysActive: 340,
            generatedAt: now
        ))
    }
    #endif
}
