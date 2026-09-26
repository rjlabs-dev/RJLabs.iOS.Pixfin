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
        /// Every card with something in it: a history of more than a year, so the monthly
        /// chart, the calendar's heatmap and the personal bests all have days to draw, and the
        /// tank records. It was `monthlyUnlocked` while the cards below the weekly one were
        /// locked for a free reader.
        case allCardsFilled

        var state: ProgressFeature.State {
            var state = ProgressFeature.State()
            // Every card is a slice of one history, cut at `today`: pinned here, like the
            // calendar's month, rather than left to `Date()` in `State.init`, which would
            // drift the capture by run date. May 19, 2026, with the calendar on May.
            state.today = Self.today
            state.calendarMonthStart = Self.calendarMonthStart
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
                // A week of Health and nothing before it: the week, one month's average, seven
                // calendar days and bests from those seven.
                state.stepsAccess = .granted
                state.stepHistory = Self.history(Self.sampleWeek)
            case .stepsAllZero:
                // The singular of the days-active header, carried by the variant that
                // already depicts a barely-used install rather than by a variant of its
                // own: a dedicated case would cost a full language x theme x device set
                // of baselines to pin one word. It is worth pinning at all because the
                // singular is what shipped wrong - "1" over a fixed "Days active" - and
                // every other variant renders the plural.
                state.$daysActive = Shared(value: [DayKey(year: 2026, month: 5, day: 19)])
                state.stepsAccess = .granted
                state.stepHistory = Self.history([0, 0, 0, 0, 0, 0, 0])
            case .connectPrompt:
                state.stepsAccess = .denied
            case .loading:
                // The first load, before anything has answered: every card is waiting on the
                // one read.
                state.stepsAccess = .unknown
                state.isLoadingSteps = true
            case .reduceMotionOn:
                state.stepsAccess = .granted
                state.stepHistory = Self.history(Self.sampleWeek)
                state.reduceMotion = true
            case .allCardsFilled:
                state.stepsAccess = .granted
                state.stepHistory = Self.longHistory
                // Tank records - a fixed archived roster so the card renders deterministic
                // records (fastest + biggest = Speedy, busiest month = May with 2,
                // most-raised = goldfish ×2).
                state.$galleryRecords = Shared(value: Self.sampleRecords)
            }
            return state
        }

        var label: String { rawValue }

        // MARK: - Fixed day (May 19, 2026)
        //
        // Snapshot variants render bars labelled by day-of-week, so the days need to be
        // deterministic across machines. Each is a `DayKey`, read back into a date in the
        // host's calendar, so the capture shows the same days whatever the host's time zone.

        private static let today = DayKey(year: 2026, month: 5, day: 19)

        /// First day of the displayed calendar month (May 2026).
        private static let calendarMonthStart: Date = DayKey(year: 2026, month: 5, day: 1)
            .start(in: .current) ?? Date(timeIntervalSinceReferenceDate: 0)

        /// The week to today, May 13 to 19.
        static let sampleWeek = [3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300]

        /// One entry a day, oldest first, the last one today: the shape the tab's one read
        /// returns.
        static func history(_ values: [Int]) -> [DayCount] {
            let calendar = Calendar.current
            let todayStart = today.start(in: calendar) ?? Date(timeIntervalSinceReferenceDate: 0)
            return values.enumerated().map { offset, value in
                let date = calendar.date(byAdding: .day, value: offset - (values.count - 1), to: todayStart) ?? todayStart
                return DayCount(day: DayKey(date, calendar: calendar), count: value)
            }
        }

        /// Four hundred days to today, for the `allCardsFilled` variant: May's nineteen days
        /// pinned (the calendar's month, the last seven of them the week), one peak six weeks
        /// back for the personal bests to find, and everything older varying deterministically
        /// so each of the twelve months has an average of its own.
        static let longHistory: [DayCount] = {
            let may = [5_200, 8_400, 11_200, 6_800, 9_300, 14_100, 3_600, 7_700, 10_500, 16_200, 8_900, 12_400]
                + sampleWeek
            let values = (0..<400).reversed().map { daysAgo -> Int in
                if daysAgo < may.count { return may[may.count - 1 - daysAgo] }
                if daysAgo == 45 { return 21_400 }
                return 5_400 + (daysAgo * 4_637) % 6_200
            }
            return history(values)
        }()

        /// Lifetime days active, behind the figure the tab opens on. Two digits
        /// rather than one or three: it is the width the header is authored around,
        /// and a single digit would let a widened number go unnoticed in the baselines.
        /// The days themselves are arbitrary - only the count is rendered.
        static let sampleDaysActive: Set<DayKey> = Set(
            (1...12).map { DayKey(year: 2026, month: 5, day: $0) }
        )

        /// A fixed archived roster for the `allCardsFilled` variant's Tank records card:
        /// two goldfish (one fast + big, both in May) and a betta (April) → fastest +
        /// biggest = "Speedy", busiest month = May (2), most-raised = goldfish (2). Dates
        /// anchored at noon UTC so the month grouping reads the same regardless of timezone.
        static let sampleRecords: [GalleryRecord] = {
            let repo = BundledSpeciesRepository()
            let calendar = Calendar(identifier: .gregorian)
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
    }
}
#endif
