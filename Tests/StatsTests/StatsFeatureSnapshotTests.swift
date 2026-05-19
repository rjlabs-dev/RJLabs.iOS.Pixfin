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

@testable import Stats

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct StatsFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.healthKitService = InertHealthKitService()
                $0.hydrationRepository = InertHydrationRepository()
                $0.analyticsService = InertAnalyticsService()
            } operation: {
                Store(
                    initialState: variant.state,
                    reducer: { StatsFeature() }
                )
            }
            let host = UIHostingController(
                rootView: StatsContent(store: store)
                    .modifier(SnapshotAlertOverlay(
                        showing: variant == .errorAlert,
                        title: StatsFeature.errorTitle,
                        message: StatsFeature.waterLoadFailedMessage
                    ))
                    .preferredColorScheme(theme.colorScheme)
            )
            host.overrideUserInterfaceStyle = theme.uiStyle

            assertSnapshot(
                of: host,
                as: .image(
                    on: device.config,
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(variant.label)-\(theme.label)-\(device.label)"
            )
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case bothLoaded
        case stepsAllZeroWaterLoaded
        case stepsLoadedWaterAllZero
        case bothZero
        case connectPrompt
        case loading
        case errorAlert
        case reduceMotionOn

        var state: StatsFeature.State {
            var state = StatsFeature.State()
            state.windowStart = Self.windowStart
            state.windowEnd = Self.windowEnd
            switch self {
            case .bothLoaded:
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300])
                state.dailyWater = Self.sampleCounts(values: [2, 3, 1, 4, 3, 5, 2])
            case .stepsAllZeroWaterLoaded:
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [0, 0, 0, 0, 0, 0, 0])
                state.dailyWater = Self.sampleCounts(values: [2, 3, 1, 4, 3, 5, 2])
            case .stepsLoadedWaterAllZero:
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300])
                state.dailyWater = Self.sampleCounts(values: [0, 0, 0, 0, 0, 0, 0])
            case .bothZero:
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [0, 0, 0, 0, 0, 0, 0])
                state.dailyWater = Self.sampleCounts(values: [0, 0, 0, 0, 0, 0, 0])
            case .connectPrompt:
                state.stepsAccess = .denied
                state.dailySteps = []
                state.dailyWater = Self.sampleCounts(values: [2, 3, 1, 4, 3, 5, 2])
            case .loading:
                state.stepsAccess = .unknown
                state.isLoadingSteps = true
                state.isLoadingWater = true
            case .errorAlert:
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300])
                state.dailyWater = []
                state.errorAlert.alert = AlertState {
                    TextState(StatsFeature.errorTitle)
                } actions: {
                    ButtonState(role: .cancel, action: .ok) {
                        TextState(ErrorAlert.okTitle)
                    }
                } message: {
                    TextState(StatsFeature.waterLoadFailedMessage)
                }
            case .reduceMotionOn:
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300])
                state.dailyWater = Self.sampleCounts(values: [2, 3, 1, 4, 3, 5, 2])
                state.reduceMotion = true
            }
            return state
        }

        var label: String { rawValue }

        // MARK: - Fixed window (May 13–May 19, 2026)
        //
        // Snapshot variants render bars labelled by day-of-week, so the
        // window dates need to be deterministic across machines. Anchored
        // in UTC and rendered via the host's default calendar; both .iPhone
        // and .iPad snapshot configs use the same dates.

        private static let calendar = Calendar(identifier: .gregorian)

        private static let windowStart: Date = {
            var c = DateComponents()
            c.year = 2026; c.month = 5; c.day = 13
            c.timeZone = TimeZone(identifier: "UTC")
            return Self.calendar.date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
        }()

        private static let windowEnd: Date = {
            var c = DateComponents()
            c.year = 2026; c.month = 5; c.day = 20
            c.timeZone = TimeZone(identifier: "UTC")
            return Self.calendar.date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
        }()

        /// Builds a 7-day `[DayCount]` series anchored at `windowStart`.
        /// `values.count` is expected to be 7; the helper just walks the
        /// window day-by-day and pairs each cursor day with the matching
        /// value.
        static func sampleCounts(values: [Int]) -> [DayCount] {
            var counts: [DayCount] = []
            var cursor = windowStart
            for value in values {
                counts.append(DayCount(
                    day: DayKey(cursor, calendar: calendar),
                    count: value
                ))
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
            return counts
        }
    }
}
#endif
