#if os(iOS)
import AppTesting
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Tank

/// The resubscribe banner on its own, at the width the tank gives it on an iPhone: the tank's
/// screens draw it only while a subscription is ending, which none of their own baselines is.
///
/// **One appearance**: the banner pins itself to the dark one, since its words are white on the
/// special offer's water, so a Dark baseline would be the Light one again. The language axis is
/// the one that matters, because the headline and the button share a row and a long language
/// moves the button under the headline.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct ResubscribeBannerSnapshotTests {

    /// `nonisolated` so `Variant`, which is not main-actor isolated, can read it. A `Date` is
    /// `Sendable`, so nothing is lost.
    nonisolated private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    enum Variant: String, CaseIterable, Sendable {
        /// Cal AI's own case: a cancelled free trial, 55:57:02 from its end.
        case trialDays = "trial-days"
        /// A cancelled paid year with nine days left, past the countdown's 99 hours.
        case subscriptionDays = "subscription-days"
        /// A cancelled free trial in its last hour.
        case trialSoon = "trial-soon"

        var ending: SubscriptionEnding {
            switch self {
            case .trialDays:
                SubscriptionEnding(endsAt: now.addingTimeInterval(55 * 3_600 + 57 * 60 + 2), isFreeTrial: true, plan: .yearly)
            case .subscriptionDays:
                SubscriptionEnding(endsAt: now.addingTimeInterval(9 * 86_400), isFreeTrial: false, plan: .yearly)
            case .trialSoon:
                SubscriptionEnding(endsAt: now.addingTimeInterval(40 * 60), isFreeTrial: true, plan: .yearlyDiscount)
            }
        }
    }

    @Test(arguments: SnapshotLanguage.allCases, Variant.allCases)
    func snapshotBanner(language: SnapshotLanguage, variant: Variant) {
        // The iPhone's width less the tank chrome's 20 pt margins.
        let width = DeviceConfig.iPhone.width - 40
        let view = ResubscribeBanner(ending: variant.ending, now: Self.now, reduceMotion: true) {}
            .frame(width: width)
            .padding(20)
            .background(Color(white: 0.3))
            .snapshotLanguage(language)
            .snapshotTankParticlesDisabled()

        assertSnapshot(
            of: view,
            as: .image(layout: .sizeThatFits),
            named: variant.rawValue,
            language: language
        )
    }
}
#endif
