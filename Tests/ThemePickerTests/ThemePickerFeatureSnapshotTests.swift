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

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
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
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(variant.label)-\(theme.label)-\(device.label)"
            )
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
