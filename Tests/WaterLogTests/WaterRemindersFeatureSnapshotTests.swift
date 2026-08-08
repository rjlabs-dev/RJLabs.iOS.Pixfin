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

@testable import WaterLog

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct WaterRemindersFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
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
            case .authorizedEmpty:
                return WaterRemindersFeature.State(
                    reminders: Shared(value: []),
                    isAuthorized: true
                )
            case .authorizedWithReminders:
                return WaterRemindersFeature.State(
                    reminders: Shared(value: [
                        HydrationReminder(id: Self.id1, hour: 8, minute: 0, isEnabled: true),
                        HydrationReminder(id: Self.id2, hour: 12, minute: 30, isEnabled: true),
                        HydrationReminder(id: Self.id3, hour: 18, minute: 0, isEnabled: false),
                    ]),
                    isAuthorized: true
                )
            case .requestingAuth:
                return WaterRemindersFeature.State(
                    reminders: Shared(value: []),
                    isRequestingAuth: true
                )
            case .errorAlert:
                var state = WaterRemindersFeature.State(
                    reminders: Shared(value: []),
                    isAuthorized: true
                )
                state.errorAlert.alert = AlertState {
                    TextState(WaterRemindersFeature.errorTitle)
                } actions: {
                    ButtonState(role: .cancel, action: .ok) {
                        TextState(ErrorAlert.okTitle)
                    }
                } message: {
                    TextState(WaterRemindersFeature.scheduleFailedMessage)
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
