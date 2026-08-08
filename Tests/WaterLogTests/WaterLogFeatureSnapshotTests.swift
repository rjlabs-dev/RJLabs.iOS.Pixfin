#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import WaterLog

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct WaterLogFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let store = withDependencies {
                    $0.hydrationRepository = InertHydrationRepository()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { WaterLogFeature() }
                    )
                }
                let host = UIHostingController(
                    rootView: WaterLogContent(store: store)
                        .modifier(SnapshotAlertOverlay(
                            showing: variant == .errorAlert,
                            title: WaterLogFeature.errorTitle,
                            message: WaterLogFeature.logFailedMessage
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
        case empty
        case withTwoEntries
        case loading
        case errorAlert

        var state: WaterLogFeature.State {
            var state = WaterLogFeature.State()
            switch self {
            case .empty:
                break
            case .withTwoEntries:
                state.todaysEntries = [
                    HydrationEntry(id: Self.id1, loggedAt: Self.morning),
                    HydrationEntry(id: Self.id2, loggedAt: Self.noon),
                ]
            case .loading:
                state.isLoading = true
            case .errorAlert:
                state.errorAlert.alert = AlertState {
                    TextState(WaterLogFeature.errorTitle)
                } actions: {
                    ButtonState(role: .cancel, action: .ok) {
                        TextState(ErrorAlert.okTitle)
                    }
                } message: {
                    TextState(WaterLogFeature.logFailedMessage)
                }
            }
            return state
        }

        var label: String { rawValue }

        private static let id1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        private static let id2 = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

        private static let morning: Date = {
            var c = DateComponents()
            c.year = 2026; c.month = 4; c.day = 29
            c.hour = 8;    c.minute = 30
            return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
        }()

        private static let noon: Date = {
            var c = DateComponents()
            c.year = 2026; c.month = 4; c.day = 29
            c.hour = 12;   c.minute = 15
            return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
        }()
    }

}
#endif
