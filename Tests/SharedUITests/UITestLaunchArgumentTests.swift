import Foundation
import Testing

@testable import SharedUI

/// `UITestLaunchArgument.isEnabled` reads a flag three ways, because two different mechanisms
/// set these and only one of them produces a value `UserDefaults` can parse.
///
/// The failure this guards is silent in both directions: a hand-typed flag that reads back
/// `false` looks perfectly correct in the scheme editor and simply does nothing (the gallery
/// stays seeded, the screenshot state never lands), while a flag the argument domain *did*
/// answer must keep winning so the XCUITest form can never be second-guessed by a stray token.
struct UITestLaunchArgumentTests {

    /// A fresh, empty domain: no key set, so `bool(forKey:)` is `false` and the presence
    /// spellings are the only thing that can enable a flag.
    private func emptyDefaults() -> UserDefaults {
        let suite = "UITestLaunchArgumentTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private let key = UITestLaunchArgument.emptyGallery.rawValue

    /// The `XCUIApplication` form. `PixfinUITestCase` appends `-key YES`, which lands in
    /// `NSArgumentDomain` and reads back as a Bool - the path that already worked.
    @Test("the -key YES pair enables the flag through the argument domain")
    func pairFormEnables() {
        let defaults = emptyDefaults()
        defaults.set(true, forKey: key)
        #expect(UITestLaunchArgument.isEnabled(key, arguments: ["-\(key)", "YES"], defaults: defaults))
    }

    /// The single-token form the screenshot flags are documented to use, typed as one scheme row.
    @Test("a lone -key row enables the flag")
    func dashedPresenceFormEnables() {
        #expect(UITestLaunchArgument.isEnabled(key, arguments: ["-\(key)"], defaults: emptyDefaults()))
    }

    /// The bare token the scheme editor invites by not showing a dash - the spelling that sent
    /// `uitest-empty-gallery` through as a no-op and left the dev roster seeded.
    @Test("a bare key row, no dash, enables the flag")
    func barePresenceFormEnables() {
        #expect(UITestLaunchArgument.isEnabled(key, arguments: [key], defaults: emptyDefaults()))
    }

    /// Presence is a fallback, not a substring match: a flag nobody passed stays off even when
    /// its neighbours are set.
    @Test("an unmentioned flag stays off")
    func absentFlagIsDisabled() {
        let arguments = ["-uitest-run", "YES", "-uitest-premium-entitlement", "YES"]
        #expect(!UITestLaunchArgument.isEnabled(key, arguments: arguments, defaults: emptyDefaults()))
    }

    /// The key must match whole, or `uitest-run` would enable every flag whose name it prefixes.
    @Test("a flag whose name contains another's is not enabled by it")
    func prefixDoesNotEnable() {
        let run = UITestLaunchArgument.uiTestRun.rawValue
        let arguments = [UITestLaunchArgument.emptyGallery.rawValue]
        #expect(!UITestLaunchArgument.isEnabled(run, arguments: arguments, defaults: emptyDefaults()))
    }

    /// Every flag round-trips through its own pair form. Cheap, but it is what ties the two
    /// halves of the contract together: the test side builds `launchArguments`, the app side
    /// reads `isEnabled`, and nothing else checks that they still agree.
    @Test("every flag's own launchArguments enable it")
    func allCasesRoundTrip() {
        for flag in allFlags {
            let defaults = emptyDefaults()
            defaults.set(true, forKey: flag.rawValue)
            let enabled = UITestLaunchArgument.isEnabled(
                flag.rawValue, arguments: flag.launchArguments, defaults: defaults
            )
            #expect(enabled, "\(flag.rawValue) did not read back from its own launch arguments")
        }
    }

    /// `UITestLaunchArgument` is deliberately not `CaseIterable` - it is a contract, not a set to
    /// iterate - so the round-trip above names its members. A new flag missing from this list
    /// costs nothing; the list exists to exercise the shape, not to police the enum.
    private var allFlags: [UITestLaunchArgument] {
        [
            .uiTestRun, .completeOnboarding, .seedActiveTank, .seedNearCompleteTank,
            .fillCurrentTank,
            .creatureLongPressAnywhere, .seedWaterLog, .emptyGallery, .premiumEntitlement,
            .freeTierSubscriptionMock, .restorePremiumSubscriptionMock,
            .failingPurchaseSubscriptionMock, .failingProductLoadSubscriptionMock,
            .denyPermissions, .notificationsNotDetermined,
            .screenshotHome, .screenshotCompleted, .screenshotFloodedForest, .screenshotGallery,
            .screenshotStats, .screenshotMeet, .screenshotPose, .screenshotWatch,
            .screenshotWidget, .screenshotGlances,
        ]
    }
}
