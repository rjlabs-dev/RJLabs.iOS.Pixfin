#if os(iOS)
import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import SharedUI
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
            for device in language.devices(for: theme) {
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
                // `reduceMotion: true` stills the water backdrop - its particles and
                // parallax have no stable offscreen frame. `accessibilityReduceMotion`
                // is read-only, so the suite renders the content view directly rather
                // than `OnboardingView` and passes the flag as a value. (It used to
                // freeze the CTAs' attention pulse as well; that pulse is gone from
                // this flow.)
                let host = UIHostingController(
                    rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                        .snapshotLanguage(language)
                        .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                        .snapshotCreatureScenesDisabled()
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

    /// The non-default permission states: HealthKit already connected or blocked, notifications
    /// already on (both show a confirmation + Continue/Done), notifications denied (the "Open
    /// Settings" route), and a Health request that threw - still on the Health step, with the
    /// failure alert over it. Inert services keep `.onLoad`'s
    /// probe suspended, so the seeded `healthKitConnected` / `notificationsStatus` drive the view.
    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotPermissionStates(language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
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
                        rootView: OnboardingScreenContent(store: store, reduceMotion: true)
                            .modifier(SnapshotAlertOverlay(
                                showing: variant.showsErrorAlert,
                                title: OnboardingFeature.errorTitle,
                                message: OnboardingFeature.healthKitErrorMessage
                            ))
                            .snapshotLanguage(language)
                            .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                        .snapshotCreatureScenesDisabled()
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
    /// A Health request that threw: still on the **Health** step, with the failure alert
    /// over it. Worth a baseline because the alert is the only thing telling the user
    /// Health didn't connect, and because this pairing is the fix for a real defect - an
    /// earlier cut advanced first, which put this alert over the notifications screen and
    /// changed the backdrop and page dots behind the modal. The copy has to keep pointing
    /// at the Health app, since dismissing moves the user on rather than retrying.
    case healthFailedAlert

    var step: OnboardingFeature.Step {
        switch self {
        case .healthKitConnected, .healthKitBlocked:      return .healthKit
        case .notificationsEnabled, .notificationsDenied: return .notifications
        // The alert is raised while the user is still on the Health step; the advance
        // only happens once they dismiss it.
        case .healthFailedAlert:                          return .healthKit
        }
    }

    func apply(to state: inout OnboardingFeature.State) {
        switch self {
        case .healthKitConnected:   state.healthKitConnected = true
        case .healthKitBlocked:     state.healthKitAccessBlocked = true
        case .notificationsEnabled: state.notificationsStatus = .authorized
        case .notificationsDenied:  state.notificationsStatus = .denied
        case .healthFailedAlert:
            // `healthKitConnected` stays false: the point of moving on is that the user
            // isn't stranded, never that the grant is assumed. The flag is seeded too, so
            // the state is the real one the reducer produces rather than a look-alike.
            state.advancesAfterErrorAlert = true
            state.errorAlert.alert = expectedErrorAlert(
                title: OnboardingFeature.errorTitle,
                message: OnboardingFeature.healthKitErrorMessage
            )
        }
    }

    /// Drives `SnapshotAlertOverlay`. A real `.alert(_:)` presents through a separate
    /// window that `snapshotView` doesn't capture, so the seeded state above keeps the
    /// runtime path honest while the overlay is what actually appears in the image.
    var showsErrorAlert: Bool { self == .healthFailedAlert }

    var label: String {
        switch self {
        case .healthKitConnected:   return "healthKit-connected"
        case .healthKitBlocked:     return "healthKit-blocked"
        case .notificationsEnabled: return "notifications-enabled"
        case .notificationsDenied:  return "notifications-denied"
        case .healthFailedAlert:    return "health-failed-alert"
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
