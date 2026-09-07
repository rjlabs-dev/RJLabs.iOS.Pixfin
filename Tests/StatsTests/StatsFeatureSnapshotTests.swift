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

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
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
                // The Stats screen is a ScrollView, so `.image(on:)` would clip to the
                // viewport and hide the below-the-fold cards. Render the extracted
                // `StatsScreenContent` (no scroll/chrome) at a pinned width via
                // `.image(layout: .sizeThatFits)` to capture the full height.
                let view = StatsScreenContent(store: store)
                    .frame(width: device.width)
                    .background(.background)
                    .modifier(SnapshotAlertOverlay(
                        showing: variant == .errorAlert,
                        title: StatsFeature.errorTitle,
                        message: StatsFeature.waterLoadFailedMessage
                    ))
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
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

    enum Variant: String, CaseIterable, Sendable {
        case bothLoaded
        case stepsAllZeroWaterLoaded
        case stepsLoadedWaterAllZero
        case bothZero
        case connectPrompt
        case loading
        case errorAlert
        case reduceMotionOn
        case monthlyUnlocked

        var state: StatsFeature.State {
            var state = StatsFeature.State()
            state.windowStart = Self.windowStart
            state.windowEnd = Self.windowEnd
            // Default every variant to free, so the Monthly average card shows
            // its locked placeholder; `monthlyUnlocked` overrides to premium.
            state.$entitlement.withLock { $0 = .notSubscribed }
            // Seeded on every variant, including the ones this axis isn't about: the
            // days-active figure heads the screen, so an unseeded 0 would be the first
            // thing every baseline pins - and a single digit is the one width that
            // cannot catch the header growing. `bothZero` overrides to ONE day below,
            // which is what pins the singular half of the plural rule.
            state.$daysActive.withLock { $0 = Self.sampleDaysActive }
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
                // The singular of the days-active header, carried by the variant that
                // already depicts a barely-used install rather than by a variant of its
                // own: a dedicated case would cost a full language x theme x device set
                // of baselines to pin one word. It is worth pinning at all because the
                // singular is what shipped wrong - "1" over a fixed "Days active" - and
                // every other variant renders the plural.
                state.$daysActive.withLock { $0 = [DayKey(year: 2026, month: 5, day: 19)] }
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
                    StatsFeature.errorTitle
                } actions: {
                    ButtonState(role: .cancel, action: .ok) {
                        ErrorAlert.okTitle
                    }
                } message: {
                    StatsFeature.waterLoadFailedMessage
                }
            case .reduceMotionOn:
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300])
                state.dailyWater = Self.sampleCounts(values: [2, 3, 1, 4, 3, 5, 2])
                state.reduceMotion = true
            case .monthlyUnlocked:
                // Premium: the Monthly average card renders its live chart
                // rather than the locked placeholder.
                state.$entitlement.withLock { $0 = .lifetime }
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300])
                state.dailyWater = Self.sampleCounts(values: [2, 3, 1, 4, 3, 5, 2])
                state.monthlySteps = Self.sampleMonths(values: [8_200, 9_100, 7_600, 10_400, 9_800, 8_700, 11_200, 10_600, 9_300, 12_100, 11_500, 10_900])
                state.monthlyWater = Self.sampleMonths(values: [3, 4, 2, 5, 4, 3, 5, 4, 3, 5, 4, 4])
                // Anchor the activity calendar to the same window (May 2026,
                // today = the 19th) so the heatmap renders deterministically —
                // the live State.init seeds it from Date(), which would drift
                // the captured iPad snapshot by run date.
                state.calendarMonthStart = Self.calendarMonthStart
                state.calendarToday = DayKey(year: 2026, month: 5, day: 19)
                state.calendarSteps = Self.sampleCalendarCounts(values: [
                    5_200, 8_400, 11_200, 6_800, 9_300, 14_100, 3_600, 7_700, 10_500, 16_200,
                    8_900, 12_400, 4_300, 9_800, 13_600, 7_100, 15_400, 6_200, 10_100,
                ])
                state.calendarWater = Self.sampleCalendarCounts(values: [
                    2, 4, 1, 5, 3, 6, 2, 4, 3, 7, 1, 5, 2, 4, 6, 3, 5, 2, 4,
                ])
                // Personal bests — fixed all-time records so the (mostly
                // below-the-fold) card renders deterministically.
                state.stepsBests = MetricBests(
                    bestDay: PersonalBest(value: 18_432, day: DayKey(year: 2026, month: 5, day: 3)),
                    bestWeek: PersonalBest(value: 94_210, day: DayKey(year: 2026, month: 4, day: 28)),
                    bestMonth: PersonalBest(value: 382_140, day: DayKey(year: 2026, month: 3, day: 1)),
                    streak: StreakRecord(
                        longest: 23, current: 5,
                        longestStart: DayKey(year: 2026, month: 3, day: 1),
                        longestEnd: DayKey(year: 2026, month: 3, day: 23)
                    )
                )
                state.waterBests = MetricBests(
                    bestDay: PersonalBest(value: 9, day: DayKey(year: 2026, month: 4, day: 12)),
                    bestWeek: PersonalBest(value: 41, day: DayKey(year: 2026, month: 4, day: 7)),
                    bestMonth: PersonalBest(value: 96, day: DayKey(year: 2026, month: 3, day: 1)),
                    streak: StreakRecord(
                        longest: 18, current: 5,
                        longestStart: DayKey(year: 2025, month: 12, day: 28),
                        longestEnd: DayKey(year: 2026, month: 1, day: 14)
                    )
                )
                // Steps & water — fixed comparison so the (below-the-fold) card
                // renders deterministically; more water on active days.
                state.stepsWaterComparison = StepsWaterComparison(
                    activeAverage: 3.4, quietAverage: 1.9, activeDayCount: 31, quietDayCount: 45
                )
                // Tank records — a fixed archived roster so the card renders
                // deterministic records (fastest + biggest = Speedy, busiest
                // month = May with 2, most-raised = goldfish ×2).
                state.$galleryRecords.withLock { $0 = Self.sampleRecords }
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

        /// First day of the displayed calendar month (May 2026) for the premium
        /// `monthlyUnlocked` variant. Anchored at noon UTC so the host's
        /// `Calendar.current` reads it as May 1 regardless of timezone (only the
        /// month/day components and weekday are used by the calendar view).
        private static let calendarMonthStart: Date = {
            var c = DateComponents()
            c.year = 2026; c.month = 5; c.day = 1; c.hour = 12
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

        /// Lifetime days active, behind the figure the screen opens on. Two digits
        /// rather than one or three: it is the width the header is authored around,
        /// and a single digit would let a widened number go unnoticed in the baselines.
        /// The days themselves are arbitrary - only the count is rendered.
        static let sampleDaysActive: Set<DayKey> = Set(
            (1...12).map { DayKey(year: 2026, month: 5, day: $0) }
        )

        /// May 1…N, 2026 (N = `values.count`, here 19 so today = the 19th) for
        /// the premium `monthlyUnlocked` variant's activity calendar — one
        /// `DayCount` per past/today day; later days have no entry and render as
        /// blank/future cells.
        static func sampleCalendarCounts(values: [Int]) -> [DayCount] {
            values.enumerated().map { index, value in
                DayCount(day: DayKey(year: 2026, month: 5, day: index + 1), count: value)
            }
        }

        /// A fixed archived roster for the premium `monthlyUnlocked` variant's
        /// Tank records card: two goldfish (one fast + big, both in May) and a
        /// betta (April) → fastest + biggest = "Speedy", busiest month = May (2),
        /// most-raised = goldfish (2). Dates anchored at noon UTC so the month
        /// grouping reads the same regardless of timezone.
        static let sampleRecords: [GalleryRecord] = {
            let repo = BundledSpeciesRepository()
            func record(_ name: String, _ speciesID: String, days: Int, steps: Int, month: Int, day: Int) -> GalleryRecord {
                let species = repo.species(id: speciesID) ?? repo.allSpecies()[0]
                var c = DateComponents()
                c.year = 2026; c.month = month; c.day = day; c.hour = 12
                c.timeZone = TimeZone(identifier: "UTC")
                let date = calendar.date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
                return GalleryRecord(
                    tankID: UUID(), tankOrdinal: 1, creatureName: name, species: species,
                    theme: species.theme, startedAt: date, completedAt: date, daysToComplete: days,
                    totalSteps: steps, totalWaterLogs: 15, seed: 1
                )
            }
            return [
                record("Goldie", "goldfish", days: 6, steps: 72_400, month: 5, day: 8),
                record("Speedy", "goldfish", days: 4, steps: 88_900, month: 5, day: 17),
                record("Pearl", "betta", days: 9, steps: 51_200, month: 4, day: 22),
            ]
        }()

        /// 12 months of per-month values (Jul 2025 – Jun 2026) for the premium
        /// `monthlyUnlocked` variant — `values` are the daily-averages (steps
        /// or water logs) in order.
        static func sampleMonths(values: [Int]) -> [MonthAverage] {
            var months: [MonthAverage] = []
            var year = 2025
            var month = 7
            for value in values {
                months.append(MonthAverage(
                    month: DayKey(year: year, month: month, day: 1),
                    value: value
                ))
                month += 1
                if month > 12 { month = 1; year += 1 }
            }
            return months
        }
    }
}
#endif
