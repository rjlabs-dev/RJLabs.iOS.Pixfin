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
                let view = ThemePickerScreenContent(store: store)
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
        case freeNoSelection
        case freeWithFreshwaterSelected
        case premiumNoSelection
        case premiumWithDeepSeaSelected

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
            }
            return state
        }

        var label: String { rawValue }
    }
}
#endif
