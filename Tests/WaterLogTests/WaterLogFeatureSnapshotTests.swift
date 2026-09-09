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
            for device in language.devices(for: theme) {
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
        /// The ten seconds after a log: the Log button in its waiting state -
        /// grey fill, white countdown ring leading the label - with the
        /// congratulation beneath it.
        ///
        /// This state had no baseline through three rounds of device-found
        /// visual defects, which is the argument for having one. What it cannot
        /// catch is the failure that actually shipped - a state stuck ON - since
        /// a still frame of a stuck button and one of a working button are the
        /// same image; the reducer tests own that.
        case coolingDown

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
            case .coolingDown:
                state.todaysEntries = [
                    HydrationEntry(id: Self.id1, loggedAt: Self.morning),
                    HydrationEntry(id: Self.id2, loggedAt: Self.noon),
                ]
                state.lastLoggedAt = Self.noon
                // Deliberately in the PAST relative to the real clock a baseline
                // is recorded on, so `CooldownSchedule` yields one static frame
                // at zero progress: the ring renders as its bare track and the
                // image is reproducible. The waiting *state* - the grey fill,
                // the praise line - reads off this being non-nil rather than off
                // the clock, which is the split the image is here to pin.
                state.cooldownEndsAt = Self.noon
            case .errorAlert:
                state.errorAlert.alert = AlertState {
                    WaterLogFeature.errorTitle
                } actions: {
                    ButtonState(role: .cancel, action: .ok) {
                        ErrorAlert.okTitle
                    }
                } message: {
                    WaterLogFeature.logFailedMessage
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
