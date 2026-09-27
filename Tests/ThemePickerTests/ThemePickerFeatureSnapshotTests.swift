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
struct ThemePickerFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.subscriptionService = InertSubscriptionService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { ThemePickerFeature() }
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
                    ThemePickerScreenContent(store: store)
                    ThemePickerContinueBar(store: store)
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

    /// The `free*` variants used to draw four of the five cards locked, each with
    /// a "Premium" line and a lock in place of its radio. Nothing past the hard
    /// paywall is locked now, so they render as the premium ones do and stand as
    /// the guard that a non-subscriber meets no lock here.
    enum Variant: String, CaseIterable, Sendable {
        case freeNoSelection
        case freeWithFreshwaterSelected
        case premiumNoSelection
        case premiumWithDeepSeaSelected
        /// Continue tapped with nothing chosen. The state every user now starts
        /// in - the step stopped preselecting a theme - so the line it raises is
        /// worth a baseline of its own: it lives in the pinned bar, which is the
        /// half of this screen these suites compose back in by hand.
        case premiumSelectionMissing

        var state: ThemePickerFeature.State {
            var state = ThemePickerFeature.State()
            switch self {
            case .freeNoSelection:
                state.$entitlement.withLock { $0 = .notSubscribed }
            case .freeWithFreshwaterSelected:
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.selectedTheme = .freshwater
            case .premiumNoSelection:
                state.$entitlement.withLock { $0 = .lifetime }
            case .premiumWithDeepSeaSelected:
                state.$entitlement.withLock { $0 = .lifetime }
                state.selectedTheme = .deepSea
            case .premiumSelectionMissing:
                state.$entitlement.withLock { $0 = .lifetime }
                state.selectionMissing = true
            }
            return state
        }

        var label: String { rawValue }
    }
}
#endif
