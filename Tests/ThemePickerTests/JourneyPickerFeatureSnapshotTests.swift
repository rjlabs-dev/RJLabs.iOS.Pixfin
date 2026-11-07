#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import ThemePicker

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct JourneyPickerFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.journeyRepository    = BundledJourneyRepository()
                    $0.subscriptionService  = InertSubscriptionService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { JourneyPickerFeature() }
                    )
                }
                // On the real screen the CTA sits below the scroll view rather
                // than inside it, so it is composed back in here rather than
                // dropped - otherwise these baselines would stop covering the
                // step's primary action entirely. `spacing: 0` because both
                // halves carry their own padding. The bar took a
                // `reduceMotion` for the CTA's attention pulse; the pulse is gone
                // from the flow's steps, so there is nothing left to freeze.
                let view = VStack(spacing: 0) {
                    JourneyPickerScreenContent(store: store)
                    JourneyPickerContinueBar(store: store)
                }
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
                    .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case freshwaterFreeNoSelection
        case freshwaterFreeWithDriftSelected
        case tropicalReefPremiumNoSelection
        case deepSeaPremiumWithBioluminescentSelected
        /// Satoyama's five-journey list is the longest in the picker, and its
        /// cards are the only ones whose palettes are neither blue nor teal -
        /// so this is the variant that shows the picker holding a rose, a
        /// purple and a near-greyscale card side by side.
        case satoyamaPremiumWithDragonGateSelected
        /// Continue tapped with nothing chosen. The state every user now starts
        /// in - the step stopped being seeded with the theme's default journey -
        /// so the line it raises is worth a baseline of its own: it lives in the
        /// pinned bar, which is the half of this screen these suites compose back
        /// in by hand.
        case freshwaterPremiumSelectionMissing
        /// Weather on: River Storm is listed greyed out, with the hint saying how to
        /// get it, and no radio. The only row in the flow that is not selectable.
        case amazonWeatherOnRiverStormGreyed

        var state: JourneyPickerFeature.State {
            switch self {
            case .amazonWeatherOnRiverStormGreyed:
                var state = JourneyPickerFeature.State(theme: .amazon)
                state.availableJourneys = BundledJourneyRepository().journeys(in: .amazon)
                state.$entitlement.withLock { $0 = .lifetime }
                state.$weatherEnabled = SharedReader(value: true)
                return state
            case .freshwaterPremiumSelectionMissing:
                var state = JourneyPickerFeature.State(theme: .freshwater)
                state.availableJourneys = BundledJourneyRepository().journeys(in: .freshwater)
                state.$entitlement.withLock { $0 = .lifetime }
                state.selectionMissing = true
                return state
            case .freshwaterFreeNoSelection:
                var state = JourneyPickerFeature.State(theme: .freshwater)
                state.availableJourneys = BundledJourneyRepository().journeys(in: .freshwater)
                state.$entitlement.withLock { $0 = .notSubscribed }
                return state
            case .freshwaterFreeWithDriftSelected:
                var state = JourneyPickerFeature.State(theme: .freshwater)
                let journeys = BundledJourneyRepository().journeys(in: .freshwater)
                state.availableJourneys = journeys
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.selectedJourney = journeys.first { $0.id == BundledJourneyRepository.JourneyID.freshwaterDrift }
                return state
            case .satoyamaPremiumWithDragonGateSelected:
                var state = JourneyPickerFeature.State(theme: .satoyama)
                let journeys = BundledJourneyRepository().journeys(in: .satoyama)
                state.availableJourneys = journeys
                state.$entitlement.withLock { $0 = .lifetime }
                state.selectedJourney = journeys.first { $0.id == BundledJourneyRepository.JourneyID.dragonGate }
                return state
            case .tropicalReefPremiumNoSelection:
                var state = JourneyPickerFeature.State(theme: .tropicalReef)
                state.availableJourneys = BundledJourneyRepository().journeys(in: .tropicalReef)
                state.$entitlement.withLock { $0 = .lifetime }
                return state
            case .deepSeaPremiumWithBioluminescentSelected:
                var state = JourneyPickerFeature.State(theme: .deepSea)
                let journeys = BundledJourneyRepository().journeys(in: .deepSea)
                state.availableJourneys = journeys
                state.$entitlement.withLock { $0 = .lifetime }
                state.selectedJourney = journeys.first { $0.id == BundledJourneyRepository.JourneyID.bioluminescentDrift }
                return state
            }
        }

        var label: String { rawValue }
    }
}
#endif
