#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Sharing
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import WaterReminders

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct WaterRemindersFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.notificationsService = InertNotificationsService()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { WaterRemindersFeature() }
                    )
                }
                let host = UIHostingController(
                    rootView: WaterRemindersContent(store: store)
                        .modifier(SnapshotAlertOverlay(
                            showing: variant == .errorAlert,
                            title: WaterRemindersFeature.errorTitle,
                            message: WaterRemindersFeature.scheduleFailedMessage
                        ))
                        .snapshotLanguage(language)
                        .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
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

    enum Variant: String, CaseIterable, Sendable {
        case authRequired
        /// Declined before: iOS will not prompt again, so the card routes to Settings
        /// instead of offering an "Allow" that would do nothing.
        case authDenied
        case authorizedEmpty
        case authorizedWithReminders
        case requestingAuth
        case errorAlert

        var state: WaterRemindersFeature.State {
            switch self {
            case .authRequired:
                return WaterRemindersFeature.State(
                    reminders: Shared(value: [])
                )
            case .authDenied:
                return WaterRemindersFeature.State(
                    reminders: Shared(value: []),
                    authorization: .denied
                )
            case .authorizedEmpty:
                return WaterRemindersFeature.State(
                    reminders: Shared(value: []),
                    authorization: .authorized
                )
            case .authorizedWithReminders:
                return WaterRemindersFeature.State(
                    reminders: Shared(value: [
                        WaterReminder(id: Self.id1, hour: 8, minute: 0, isEnabled: true),
                        WaterReminder(id: Self.id2, hour: 12, minute: 30, isEnabled: true),
                        WaterReminder(id: Self.id3, hour: 18, minute: 0, isEnabled: false),
                    ]),
                    authorization: .authorized
                )
            case .requestingAuth:
                return WaterRemindersFeature.State(
                    reminders: Shared(value: []),
                    isRequestingAuth: true
                )
            case .errorAlert:
                var state = WaterRemindersFeature.State(
                    reminders: Shared(value: []),
                    authorization: .authorized
                )
                state.errorAlert.alert = AlertState {
                    WaterRemindersFeature.errorTitle
                } actions: {
                    ButtonState(role: .cancel, action: .ok) {
                        ErrorAlert.okTitle
                    }
                } message: {
                    WaterRemindersFeature.scheduleFailedMessage
                }
                return state
            }
        }

        var label: String { rawValue }

        private static let id1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        private static let id2 = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        private static let id3 = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
    }
}
#endif
