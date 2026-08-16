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
            for device in DeviceConfig.allCases {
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

    enum Variant: String, CaseIterable, Sendable {
        case freeNoPermissions
        case freeAllPermissions
        case lifetimeAllPermissions
        case trialActive
        /// An active auto-renewing subscription.
        ///
        /// Earns a variant because `Status.Subscribed` is the longest status
        /// label in several languages — "Suscripción activa", "Assinatura
        /// ativa" — and the status is what squeezes the row title beside it.
        /// Every other variant renders a shorter word, so a title that clips
        /// only here clips in the one state no baseline draws. That is not
        /// hypothetical: the subscription row was clipped in six locales and
        /// stayed that way, because the widest case was never rendered.
        case subscribed
        case checking
        case freeHealthMixed

        var state: SettingsFeature.State {
            var state = SettingsFeature.State()
            // Default: the launch reconcile has resolved, so the row shows the real
            // plan. The `.checking` variant flips this to exercise the placeholder.
            state.$entitlementResolved.withLock { $0 = true }
            switch self {
            case .freeNoPermissions:
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.stepsAccessible = false
                state.waterWriteAuthorized = false
                state.notificationsAuthorized = false
            case .freeAllPermissions:
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.stepsAccessible = true
                state.waterWriteAuthorized = true
                state.notificationsAuthorized = true
            case .lifetimeAllPermissions:
                state.$entitlement.withLock { $0 = .lifetime }
                state.stepsAccessible = true
                state.waterWriteAuthorized = true
                state.notificationsAuthorized = true
            case .trialActive:
                state.$entitlement.withLock { $0 = Entitlement(status: .trialActive(until: Date(timeIntervalSince1970: 0))) }
                state.stepsAccessible = true
                state.waterWriteAuthorized = true
                state.notificationsAuthorized = true
            case .subscribed:
                // Fixed renewal date, like `.trialActive` above: the row renders
                // the status word and never the date, but a live `Date()` would
                // still make the state non-deterministic.
                state.$entitlement.withLock { $0 = Entitlement(status: .subscribed(renewsOn: Date(timeIntervalSince1970: 0))) }
                state.stepsAccessible = true
                state.waterWriteAuthorized = true
                state.notificationsAuthorized = true
            case .checking:
                // Fresh install, StoreKit hasn't synced yet — unresolved + not premium.
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.$entitlementResolved.withLock { $0 = false }
                state.stepsAccessible = true
                state.waterWriteAuthorized = true
                state.notificationsAuthorized = true
            case .freeHealthMixed:
                // Steps read off, water write on — the Apple Health row shows the
                // per-permission breakdown rather than a single status word.
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.stepsAccessible = false
                state.waterWriteAuthorized = true
                state.notificationsAuthorized = true
            }
            return state
        }

        var label: String { rawValue }
    }
}
#endif
