#if os(iOS)
import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Onboarding

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct OnboardingFeatureSnapshotTests {

    @Test(arguments: OnboardingFeature.Step.allCases, SnapshotLanguage.allCases)
    func snapshot(step: OnboardingFeature.Step, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let store = withDependencies {
                    $0.healthKitService = InertHealthKitService()
                    $0.notificationsService = InertNotificationsService()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(
                        initialState: OnboardingFeature.State(startingOn: step),
                        reducer: { OnboardingFeature() }
                    )
                }
                let host = UIHostingController(
                    rootView: OnboardingView(store: store)
                        .snapshotLanguage(language)
                        .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                )
                host.overrideUserInterfaceStyle = theme.uiStyle

                assertSnapshot(
                    of: host,
                    as: .image(
                        on: device.config,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(step.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The non-default permission states: HealthKit already connected, notifications already
    /// on (both show a confirmation + Continue/Done), and notifications denied (the "Open
    /// Settings" route). Inert services keep `.onLoad`'s probe suspended, so the seeded
    /// `healthKitConnected` / `notificationsStatus` drive the view.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotPermissionStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                for variant in PermissionVariant.allCases {
                    var state = OnboardingFeature.State(startingOn: variant.step)
                    variant.apply(to: &state)

                    let store = withDependencies {
                        $0.healthKitService = InertHealthKitService()
                        $0.notificationsService = InertNotificationsService()
                        $0.analyticsService = InertAnalyticsService()
                    } operation: {
                        Store(initialState: state, reducer: { OnboardingFeature() })
                    }
                    let host = UIHostingController(
                        rootView: OnboardingView(store: store)
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                    )
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(variant.label)-\(theme.label)-\(device.label)",
                        language: language
                    )
                }
            }
        }
    }

}

private enum PermissionVariant: CaseIterable, Sendable {
    case healthKitConnected, healthKitBlocked, notificationsEnabled, notificationsDenied

    var step: OnboardingFeature.Step {
        switch self {
        case .healthKitConnected, .healthKitBlocked:      return .healthKit
        case .notificationsEnabled, .notificationsDenied: return .notifications
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        switch self {
        case .healthKitConnected:   state.healthKitConnected = true
        case .healthKitBlocked:     state.healthKitAccessBlocked = true
        case .notificationsEnabled: state.notificationsStatus = .authorized
        case .notificationsDenied:  state.notificationsStatus = .denied
        }
    }

    var label: String {
        switch self {
        case .healthKitConnected:   return "healthKit-connected"
        case .healthKitBlocked:     return "healthKit-blocked"
        case .notificationsEnabled: return "notifications-enabled"
        case .notificationsDenied:  return "notifications-denied"
        }
    }
}

extension OnboardingFeature.Step {
    fileprivate var label: String {
        switch self {
        case .concept:       return "concept"
        case .surface:       return "surface"
        case .depth:         return "depth"
        case .healthKit:     return "healthKit"
        case .notifications: return "notifications"
        }
    }
}

#endif
