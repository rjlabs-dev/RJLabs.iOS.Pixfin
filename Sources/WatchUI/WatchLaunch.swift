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
    /// renders a real tank — a mature goldfish "Goldie", water ring full, steps ~4/5, "Day 10".
    ///
    /// Read as a single-token presence flag (set by hand in the scheme, not appended by an
    /// `XCUIApplication` as `-key YES`), so `ProcessInfo` — not the argument-domain `.isEnabled`.
    ///
    /// Capture steps: PixfinWatch scheme → Run → Arguments → add `-uitest-screenshot-watch`; run
    /// on the Apple Watch Series 11 (46mm) / watchOS 26 sim; ⌘S; save as `en-US-07_Watch.png`.
    private static func seedScreenshotSnapshotIfRequested() {
        let flag = "-" + UITestLaunchArgument.screenshotWatch.rawValue
        guard ProcessInfo.processInfo.arguments.contains(flag),
              let clownfish = BundledSpeciesRepository().species(id: "clownfish") else { return }

        let tank = Tank(
            startedAt: Date(),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 15,
            companionSpecies: clownfish,
            journeyID: "tropical-reef-swim",
            waterSegmentsPerBar: max(1, clownfish.stageCount - 1),
            stepsSegmentsPerBar: 5,
            companionName: "Sunny"
        )
        // Water full (30 of the tank-#15 budget → terminal segment → mature) + steps ~4/5 of 60k,
        // matching the 01_Hero framing: a fully-grown clownfish, full water ring, near-full steps
        // ring, "Day 10". `dayNumber` is authoritative on the snapshot (the glance reads it
        // directly), so it doesn't derive from `startedAt`.
        WatchSnapshotStore.save(WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: 48_000,
            tankWaterLogCount: 30,
            todayWaterCount: 3,
            dayNumber: 10,
            creaturesRaised: 32,
            daysActive: 340,
            generatedAt: Date()
        ))
    }
    #endif
}
