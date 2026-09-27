#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Settings

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct SettingsFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.defaultAppStorage = Self.snapshotDefaults
                    $0.subscriptionService = InertSubscriptionService()
                    $0.healthKitService = InertHealthKitService()
                    $0.notificationsService = InertNotificationsService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { SettingsFeature() }
                    )
                }
                let view = SettingsScreenContent(store: store)
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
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

    private static let snapshotDefaults = UserDefaults(suiteName: "SettingsFeatureSnapshotTests.\(UUID().uuidString)")!

    /// Nothing on the screen reads the entitlement any more - it opened on a Pixfin Premium
    /// card with Restore purchases and Redeem a code until those went - so the variants
    /// differ only in what the two permission rows say.
    enum Variant: String, CaseIterable, Sendable {
        case noPermissions
        case allPermissions
        /// Steps access not known yet - the probe found Health's store locked - so the
        /// Apple Health row reads "Checking…" and carries no guidance footnote: that
        /// advice only makes sense once something is known to be off.
        case healthChecking

        var state: SettingsFeature.State {
            var state = SettingsFeature.State()
            switch self {
            case .noPermissions:
                state.stepsAccessible = false
                state.notificationsAuthorized = false
            case .allPermissions:
                state.stepsAccessible = true
                state.notificationsAuthorized = true
            case .healthChecking:
                state.stepsAccessible = nil
                state.notificationsAuthorized = true
            }
            return state
        }

        var label: String { rawValue }
    }
}
#endif
