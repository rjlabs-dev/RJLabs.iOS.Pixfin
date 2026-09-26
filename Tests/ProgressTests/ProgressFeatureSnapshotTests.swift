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

@testable import Progress

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct ProgressFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.healthKitService = InertHealthKitService()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { ProgressFeature() }
                    )
                }
                // The tab is a ScrollView, so `.image(on:)` would clip to the viewport and
                // hide the below-the-fold cards. Render the extracted `ProgressScreenContent`
                // (no scroll/chrome) at a pinned width via `.image(layout: .sizeThatFits)` to
                // capture the full height. The iPad width is what shows the card column's cap.
                let view = ProgressScreenContent(store: store)
                    .frame(width: device.width)
                    .background(.background)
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
        case stepsLoaded
        case stepsAllZero
        case connectPrompt
        case loading
        case reduceMotionOn
        /// Every card with something in it: the monthly chart, the calendar's heatmap, the
        /// personal bests and the tank records. It was `monthlyUnlocked` while the cards below
        /// the weekly one were locked for a free reader.
        case allCardsFilled

        var state: ProgressFeature.State {
            var state = ProgressFeature.State()
            state.windowStart = Self.windowStart
            state.windowEnd = Self.windowEnd
            // Every card draws in every variant now that nothing is locked, so each one's
            // state is pinned here rather than left to its defaults. The calendar's month and
            // today come from `Date()` in `State.init`, which would drift the capture by run
            // date; May 2026 with today the 19th matches the weekly window.
            state.calendarMonthStart = Self.calendarMonthStart
            state.calendarToday = DayKey(year: 2026, month: 5, day: 19)
            // Value-backed, like the days-active count below: the cases of this test share one
            // dependency cache, so a persisted roster written by `allCardsFilled` would
            // otherwise still be there for the case after it.
            state.$galleryRecords = Shared(value: [])
            // Seeded on every variant, including the ones this axis isn't about: the
            // days-active figure heads the tab, so an unseeded 0 would be the first
            // thing every baseline pins - and a single digit is the one width that
            // cannot catch the header growing. `stepsAllZero` overrides to ONE day below,
            // which is what pins the singular half of the plural rule.
            state.$daysActive = Shared(value: Self.sampleDaysActive)
            switch self {
            case .stepsLoaded:
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300])
            case .stepsAllZero:
                // The singular of the days-active header, carried by the variant that
                // already depicts a barely-used install rather than by a variant of its
                // own: a dedicated case would cost a full language x theme x device set
                // of baselines to pin one word. It is worth pinning at all because the
                // singular is what shipped wrong - "1" over a fixed "Days active" - and
                // every other variant renders the plural.
                state.$daysActive = Shared(value: [DayKey(year: 2026, month: 5, day: 19)])
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [0, 0, 0, 0, 0, 0, 0])
            case .connectPrompt:
                state.stepsAccess = .denied
                state.dailySteps = []
            case .loading:
                // The first load, before anything has answered: every card is waiting.
                state.stepsAccess = .unknown
                state.isLoadingSteps = true
                state.isLoadingMonthlySteps = true
                state.isLoadingCalendar = true
                state.isLoadingPersonalBests = true
            case .reduceMotionOn:
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300])
                state.reduceMotion = true
            case .allCardsFilled:
                state.stepsAccess = .granted
                state.dailySteps = Self.sampleCounts(values: [3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300])
                state.monthlySteps = Self.sampleMonths(values: [8_200, 9_100, 7_600, 10_400, 9_800, 8_700, 11_200, 10_600, 9_300, 12_100, 11_500, 10_900])
                state.calendarSteps = Self.sampleCalendarCounts(values: [
                    5_200, 8_400, 11_200, 6_800, 9_300, 14_100, 3_600, 7_700, 10_500, 16_200,
                    8_900, 12_400, 4_300, 9_800, 13_600, 7_100, 15_400, 6_200, 10_100,
                ])
                // Personal bests - fixed all-time records so the (mostly below-the-fold)
                // card renders deterministically.
                state.stepsBests = MetricBests(
                    bestDay: PersonalBest(value: 18_432, day: DayKey(year: 2026, month: 5, day: 3)),
                    bestWeek: PersonalBest(value: 94_210, day: DayKey(year: 2026, month: 4, day: 28)),
                    bestMonth: PersonalBest(value: 382_140, day: DayKey(year: 2026, month: 3, day: 1))
                )
                // Tank records - a fixed archived roster so the card renders deterministic
                // records (fastest + biggest = Speedy, busiest month = May with 2,
                // most-raised = goldfish ×2).
                state.$galleryRecords = Shared(value: Self.sampleRecords)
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

        /// First day of the displayed calendar month (May 2026). Anchored at noon UTC so
        /// the host's `Calendar.current` reads it as May 1 regardless of timezone (only the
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

        /// Lifetime days active, behind the figure the tab opens on. Two digits
        /// rather than one or three: it is the width the header is authored around,
        /// and a single digit would let a widened number go unnoticed in the baselines.
        /// The days themselves are arbitrary - only the count is rendered.
        static let sampleDaysActive: Set<DayKey> = Set(
            (1...12).map { DayKey(year: 2026, month: 5, day: $0) }
        )

        /// May 1…N, 2026 (N = `values.count`, here 19 so today = the 19th) for
        /// the `allCardsFilled` variant's activity calendar - one `DayCount` per
        /// past/today day; later days have no entry and render as blank/future cells.
        static func sampleCalendarCounts(values: [Int]) -> [DayCount] {
            values.enumerated().map { index, value in
                DayCount(day: DayKey(year: 2026, month: 5, day: index + 1), count: value)
            }
        }

        /// A fixed archived roster for the `allCardsFilled` variant's Tank records card:
        /// two goldfish (one fast + big, both in May) and a betta (April) → fastest +
        /// biggest = "Speedy", busiest month = May (2), most-raised = goldfish (2). Dates
        /// anchored at noon UTC so the month grouping reads the same regardless of timezone.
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
                    totalSteps: steps, seed: 1
                )
            }
            return [
                record("Goldie", "goldfish", days: 6, steps: 72_400, month: 5, day: 8),
                record("Speedy", "goldfish", days: 4, steps: 88_900, month: 5, day: 17),
                record("Pearl", "betta", days: 9, steps: 51_200, month: 4, day: 22),
            ]
        }()

        /// 12 months of per-month values (Jul 2025 – Jun 2026) for the `allCardsFilled`
        /// variant - `values` are the daily step averages in order.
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
