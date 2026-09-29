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

    /// Personal bests with two records set this week and one set before it: the best day, May
    /// 16's 16,800, and the best month, May so far at 153,600, carry "New", and the best week, May
    /// 1 to 7 at 84,700, ended twelve days ago and does not. April comes first, so every window has
    /// 28 days with steps before it.
    ///
    /// One language and one theme, as the widget's longest name has, rather than a variant: none of
    /// the variants can take a new record without their other cards changing with it (a week of
    /// history is a new phone, and `allCardsFilled`'s records are months old), and the tag is one
    /// short word in a row with room to spare in every language, so what there is to see is how it
    /// sits. The rest of the tab is whatever these days draw on the plan's first day, with no tank
    /// and no archived roster.
    @Test("records set this week say New, and one set before it does not")
    func newPersonalBests() {
        let theme = Theme.light
        let device = DeviceConfig.iPhone
        let store = withDependencies {
            $0.healthKitService = InertHealthKitService()
            $0.analyticsService = InertAnalyticsService()
        } operation: {
            Store(
                initialState: Self.newRecordsState,
                reducer: { ProgressFeature() }
            )
        }
        let view = ProgressScreenContent(store: store)
            .frame(width: device.width)
            .background(.background)
            .snapshotLanguage(.en)
            .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
            .environment(\.colorScheme, theme.colorScheme)

        assertSnapshot(
            of: view,
            as: .image(
                layout: .sizeThatFits,
                traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
            ),
            named: "newPersonalBests-\(theme.label)-\(device.label)",
            language: .en
        )
    }

    /// `newPersonalBests`' tab: April 1 to today, May 19, read, the plan starting today, and no tank.
    private static var newRecordsState: ProgressFeature.State {
        var state = ProgressFeature.State()
        let today = DayKey(year: 2026, month: 5, day: 19)
        state.today = today
        state.calendarMonthStart = DayKey(year: 2026, month: 5, day: 1).start(in: .current)
            ?? Date(timeIntervalSinceReferenceDate: 0)
        // Value-backed, for the reason every variant's are (`Variant.state`).
        state.$galleryRecords = Shared(value: [])
        state.$planStartedOn = SharedReader(value: today)
        state.$onboardingProfile = SharedReader(value: OnboardingProfile())
        state.$currentTank = SharedReader(value: nil)
        state.$lifetimeSteps = SharedReader(value: 0)
        state.stepsAccess = .granted
        state.stepHistory = Variant.history(newRecordsDays)
        return state
    }

    /// Seven weeks to today: April at 4,000 to 4,600 a day, 128,295 in all; a first week of May at
    /// 10,800 to 13,400 a day, the best week; then about 4,800 a day, but for May 16's 16,800, the
    /// best day; and 3,100 so far today. May's 153,600 outwalks April.
    private static let newRecordsDays: [Int] = {
        let april = (0..<30).map { 4_000 + ($0 * 4_637) % 600 }
        let firstWeekOfMay = [11_200, 12_600, 10_800, 13_400, 12_100, 11_700, 12_900]
        let restOfMay = [5_100, 4_400, 5_600, 4_700, 5_300, 4_200, 5_400, 4_600, 16_800, 5_200, 4_500, 3_100]
        return april + firstWeekOfMay + restOfMay
    }()

    enum Variant: String, CaseIterable, Sendable {
        /// A week of Health, and the plan's first day: Goals met with none yet, so it reads what
        /// earns the first, over a week of days before the plan, today part of the way and days to
        /// come; Your plan at 6,700 a day with about 25 minutes of today's walk left and 8,000 by
        /// Sunday, June 7; Plan progress one point, the dashed rise, and 0% of the way. Your
        /// companion is a first tank's goldfish started yesterday: the hatchling ringed on
        /// yesterday's date, and the fry today, 1,500 steps off with 2,400 of today's walk left.
        /// Your steps is this week in the recording machine's order, the days before today grey
        /// and without a tick - they are before the plan - and today's 4,300 under its 6,700
        /// tick; its average is the days before today (7,900 from Monday's 7,910 where the week
        /// starts on Monday). Seven days of history compare no period, so there is no Changes.
        /// Activity level places the six days before today, 6,200 a day, in light activity, and the
        /// plan's 8,000 in moderate: "Your plan takes you to moderate activity".
        case stepsLoaded
        /// A week of nothing, and the plan's first day not known yet - the first seconds of a
        /// first launch: Goals met waiting, the starter 5,000 over a bar that waits, and Plan
        /// progress waiting. No tank - the Home tab on the theme step - so no Your companion. Your
        /// steps is a week of empty bars with no ticks, and "0 steps so far today", since none of
        /// its finished days has steps; no Changes, and no Activity level.
        case stepsAllZero
        /// Steps denied: every steps card the prompt, Your companion's under the creature it names,
        /// Your steps' under its title. No Changes, and no Activity level.
        case connectPrompt
        /// The first load, every card waiting - Your companion's ladder too, under its creature,
        /// and Your steps' week under its title. No Changes until there are rows to show, and no
        /// Activity level until there are days to place.
        case loading
        /// `stepsLoaded`'s week without the animations, and with today's goal met: the singular
        /// of Goals met, and today's check. Your companion wears a colour morph: a second tank's
        /// marble betta, the juvenile reached today and the sub-adult by Thursday. Your steps'
        /// today is green, its 7,200 over its 6,700 tick. Activity level is `stepsLoaded`'s: today
        /// is not one of the 30 days.
        case reduceMotionOn
        /// Every card with something in it: a history of more than a year, so Changes, the
        /// calendar's heatmap and the personal bests all have days to draw, and the tank records.
        /// Mid-plan, too: a plan six weeks old that rose from 5,000 a day to 6,800, 60% of the way,
        /// with the goal's line rising and dipping as the reader's weeks did, a count of goals met
        /// in two digits, and May's met days checked on the calendar. It was `monthlyUnlocked`
        /// while the cards below the weekly one were locked for a free reader. Your companion is a
        /// third tank's clownfish on its fourth stage, grown up tomorrow. Your steps' Monday is
        /// green, its 7,910 over its 6,600, and today's 4,300 grey under 6,800. Changes has all
        /// four rows: 7 days down 400 a day, 30 days up 1,800, 90 days up 600, and since the plan
        /// started up 1,800, from 4,500 a day the week before it to 6,300. Activity level: the last
        /// 30 days at 6,600 a day, light activity, taken to moderate by the plan's 8,000.
        case allCardsFilled
        /// A plan that has arrived: three weeks from 7,100 a day to 9,500, so 100% of the way,
        /// the line ending over the target with no rise left to draw, "Your plan is already above
        /// 8,000 steps a day" under Your plan's full bar from its start, today's
        /// goal met - the twelfth of its three weeks on Goals met - and "How we set it" open. Its
        /// tank has completed too: an angelfish with every stage dated, grown up in 7 days. Your
        /// steps is on last week, so a finished week is drawn: every day under its tick, two of
        /// them green, and an average of every day (9,200 where the week starts on Monday). Changes
        /// has a row of no change - 7 days, 9,000 a day both sides - and since the plan started,
        /// up 2,400 a day from 6,600; the 30 and 90 days reach back past the history. Activity level
        /// is the one headline no other variant draws: the last 30 days at 8,200 a day and today's
        /// goal of 9,500 are both moderate activity, so "Your plan keeps you at moderate activity",
        /// the two pointers in one segment.
        case planAtTarget
        /// A reader past where their plan leads: a month walked at 14,800 to 18,200 a day, then a
        /// slower week at about 11,000 that sets today's goal at 11,500. Activity level says "You're
        /// ahead of your plan": the last 30 days at 15,200 a day are very high activity, the You
        /// pointer at the scale's right end with its label held inside the card, and Your plan's
        /// 11,500 a band below, in high. Six goals met since the plan started three weeks ago;
        /// Your plan at 11,500 a day with about 1 hr, 15 min of today's walk left, and, since the
        /// plan started past the target, the scale in its bar's place - "Your plan: 11,500" pointed
        /// at past "Target: 8,000" - over "Your plan is already above 8,000 steps a day"; Plan
        /// progress's line holding near 17,000 under "Start: 16,600", then falling through the last
        /// week to 11,500, over the rule's "Target: 8,000", with no pill and no rise - the start was
        /// past the target. Your steps' finished days are grey under
        /// their ticks (an average of 10,800 where the week starts on Sunday, 11,000 on Monday).
        /// Changes has three rows, all down: 7 days by 5,300 a day, 30 days by 1,000, and since the
        /// plan started by 5,100, from 16,100 to 11,000. No tank, so no Your companion.
        case aheadOfThePlan

        var state: ProgressFeature.State {
            var state = ProgressFeature.State()
            // Every card is a slice of one history, cut at `today`: pinned here, like the
            // calendar's month, rather than left to `Date()` in `State.init`, which would
            // drift the capture by run date. May 19, 2026, with the calendar on May.
            state.today = Self.today
            state.calendarMonthStart = Self.calendarMonthStart
            // Value-backed: the cases of this test share one dependency cache, so a persisted
            // roster written by `allCardsFilled` would otherwise still be there for the case
            // after it.
            state.$galleryRecords = Shared(value: [])
            // The plan's first day and the tour's answers, value-backed for the reason the
            // roster is: today unless a variant says otherwise, and no answer about how active
            // the reader's days are, so a week too thin to set a goal sets the starter 5,000.
            state.$planStartedOn = SharedReader(value: Self.today)
            state.$onboardingProfile = SharedReader(value: OnboardingProfile())
            // The running tank and its count, value-backed for the reason the roster is: none, and
            // nothing walked, unless a variant seats one.
            state.$currentTank = SharedReader(value: nil)
            state.$lifetimeSteps = SharedReader(value: 0)
            switch self {
            case .stepsLoaded:
                // A week of Health and nothing before it: the week, one month's average, seven
                // calendar days and bests from those seven - and the plan on its first day.
                state.stepsAccess = .granted
                state.stepHistory = Self.history(Self.sampleWeek)
                // 4,200 of yesterday after nine, and today's 4,300: 8,500, the fry's 10,000 inside
                // what is left of today's walk.
                Self.seat(Self.firstGoldfish, days: [4_200, 4_300], endingOn: Self.today, in: &state)
            case .stepsAllZero:
                state.stepsAccess = .granted
                state.stepHistory = Self.history([0, 0, 0, 0, 0, 0, 0])
                // The barely-used install before the launch restore has answered: the plan's
                // first day not seated yet, so Goals met, Your plan's bar and Plan progress wait.
                state.$planStartedOn = SharedReader(value: nil)
            case .connectPrompt:
                state.stepsAccess = .denied
                state.$currentTank = SharedReader(value: Self.firstGoldfish)
            case .loading:
                // The first load, before anything has answered: every card is waiting on the
                // one read.
                state.stepsAccess = .unknown
                state.isLoadingSteps = true
                state.$currentTank = SharedReader(value: Self.firstGoldfish)
            case .reduceMotionOn:
                // The singular of Goals met, carried here rather than by a variant of its own,
                // which would cost a full language x theme x device set of baselines to pin one
                // word: every other variant draws the plural, or no count at all. Today walks
                // past its 6,700.
                state.stepsAccess = .granted
                state.stepHistory = Self.history(Array(Self.sampleWeek.dropLast()) + [7_200])
                state.reduceMotion = true
                // A colour morph, carried here for the same reason. 5,100 of May 16 after noon,
                // then May 17 to today as walked: 25,790, the juvenile's 25,000 crossed today and
                // the sub-adult's 37,500 two days of 6,700 away.
                Self.seat(Self.marbleBetta, days: [5_100, 5_580, 7_910, 7_200], endingOn: Self.today, in: &state)
            case .allCardsFilled:
                state.stepsAccess = .granted
                state.stepHistory = Self.longHistory
                // Six weeks before today: April 7.
                state.$planStartedOn = SharedReader(value: DayKey(year: 2026, month: 4, day: 7))
                // Tank records - a fixed archived roster so the card renders deterministic
                // records (fastest + biggest = Speedy, busiest month = May with 2,
                // most-raised = goldfish ×2).
                state.$galleryRecords = Shared(value: Self.sampleRecords)
                // 5,600 of May 11 after seven, then May 12 to today as walked: 54,090, the
                // sub-adult reached on May 18, and 5,910 left to 60,000 - 2,500 of it today.
                Self.seat(
                    Self.clownfish,
                    days: [5_600, 7_100, 3_240, 6_800, 4_120, 9_440, 5_580, 7_910, 4_300],
                    endingOn: Self.today,
                    in: &state
                )
            case .planAtTarget:
                state.stepsAccess = .granted
                state.stepHistory = Self.history(Self.arrivedPlan)
                // Twenty days before today: April 29.
                state.$planStartedOn = SharedReader(value: DayKey(year: 2026, month: 4, day: 29))
                state.showsHowWeSetIt = true
                // Your steps on last week, carried here rather than by a variant of its own for
                // the reason `reduceMotionOn` carries the singular.
                state.stepsWeeksAgo = 1
                // Completed yesterday, on its seventh day: 6,000 of May 12 after nine, then to
                // May 18 as walked, 60,300 in all. Its archived record says the same seven days.
                Self.seat(
                    Self.completedAngelfish,
                    days: [6_000, 9_200, 8_600, 9_400, 8_900, 9_700, 8_500],
                    endingOn: DayKey(year: 2026, month: 5, day: 18),
                    in: &state
                )
                state.$lifetimeSteps = SharedReader(value: 70_100)
                state.$galleryRecords = Shared(value: [Self.angelfishRecord])
            case .aheadOfThePlan:
                state.stepsAccess = .granted
                state.stepHistory = Self.history(Self.aheadOfThePlanDays)
                // Three weeks before today: April 28.
                state.$planStartedOn = SharedReader(value: DayKey(year: 2026, month: 4, day: 28))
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
        /// pinned (the calendar's month, the last seven of them the week), one peak four months
        /// back for the personal bests to find, and everything older varying deterministically,
        /// far enough back for Changes' 90 days and the 90 before them.
        ///
        /// Shaped for the plan, which starts six weeks back on April 7: before it the reader
        /// walked about 4,500 a day, which sets a first goal of 5,000; through April the walking
        /// rises; and May's days put today's goal at 6,800, with one long walk on May 3 lifting
        /// the week after it. The peak sits well before the plan, where it cannot move a goal
        /// the chart draws.
        static let longHistory: [DayCount] = {
            let may = [6_100, 6_600, 12_400, 5_900, 6_800, 7_200, 5_600, 7_000, 6_400, 7_400, 6_700, 7_100]
                + sampleWeek
            let values = (0..<400).reversed().map { daysAgo -> Int in
                if daysAgo < may.count { return may[may.count - 1 - daysAgo] }
                if daysAgo == 120 { return 21_400 }
                if daysAgo >= 43 { return 3_800 + (daysAgo * 4_637) % 1_400 }
                // April 7 to April 30: the walking rises from about 4,800 a day to 6,800.
                return 4_800 + (42 - daysAgo) * 85 + (daysAgo * 4_637) % 900 - 450
            }
            return history(values)
        }()

        /// Twenty-eight days to today, for the `planAtTarget` variant: a week at about 6,500 a
        /// day before the plan, which sets its first goal at 7,100, then three weeks walked at
        /// 8,000 to 9,700, which take today's goal to 9,500 - and today's 9,800 meets it.
        static let arrivedPlan = [
            6_300, 6_700, 0, 6_600, 6_400, 6_900, 6_500,
            7_400, 7_900, 8_200, 7_600, 8_800, 8_300, 8_900,
            9_100, 8_400, 0, 9_300, 8_700, 9_600, 8_800,
            9_200, 8_600, 9_400, 8_900, 9_700, 8_500, 9_800,
        ]

        /// Forty days to today, for the `aheadOfThePlan` variant: 32 days walked at 14,800 to 18,200
        /// a day, deterministically varied so some meet their goal, then a week at 9,900 to 12,100 -
        /// 11,000 a day, which sets today's goal at 11,500 - and today's 4,100 so far.
        static let aheadOfThePlanDays: [Int] = {
            let slowWeek = [10_400, 11_800, 9_900, 11_200, 12_100, 10_600, 11_000]
            let month = (8...39).reversed().map { daysAgo in 14_800 + (daysAgo * 4_637) % 3_400 }
            return month + slowWeek + [4_100]
        }()

        // MARK: - Your companion

        /// Seats `tank` and its days, one entry a day ending on `last`, with the count they add up
        /// to: the tank's live count is its steps since it started, which is what its days are.
        static func seat(
            _ tank: Tank,
            days values: [Int],
            endingOn last: DayKey,
            in state: inout ProgressFeature.State
        ) {
            state.$currentTank = SharedReader(value: tank)
            state.$lifetimeSteps = SharedReader(value: values.reduce(0, +))
            state.companionSteps = .init(tankID: tank.id, days: series(values, endingOn: last))
        }

        /// One entry a day, oldest first, the last one on `last`.
        static func series(_ values: [Int], endingOn last: DayKey) -> [DayCount] {
            let calendar = Calendar.current
            let lastStart = last.start(in: calendar) ?? Date(timeIntervalSinceReferenceDate: 0)
            return values.enumerated().map { offset, value in
                let date = calendar.date(byAdding: .day, value: offset - (values.count - 1), to: lastStart) ?? lastStart
                return DayCount(day: DayKey(date, calendar: calendar), count: value)
            }
        }

        /// `hour` o'clock on `day`, in the host's calendar, so a tank starts on the same day
        /// whatever the host's time zone.
        static func at(_ hour: Int, on day: DayKey) -> Date {
            let calendar = Calendar.current
            let start = day.start(in: calendar) ?? Date(timeIntervalSinceReferenceDate: 0)
            return calendar.date(byAdding: .hour, value: hour, to: start) ?? start
        }

        static func companionTank(
            _ speciesID: String,
            id: String,
            name: String,
            ordinal: Int,
            startedAt: Date,
            completedAt: Date? = nil,
            variantID: String? = nil
        ) -> Tank {
            let repo = BundledSpeciesRepository()
            let species = repo.species(id: speciesID) ?? repo.allSpecies()[0]
            return Tank(
                id: UUID(uuidString: id) ?? UUID(),
                startedAt: startedAt,
                tankStartStepsSnapshot: 0,
                tankOrdinal: ordinal,
                companionSpecies: species,
                growthSegmentsPerBar: max(1, species.stageCount - 1),
                companionName: name,
                completedAt: completedAt,
                variantID: variantID
            )
        }

        /// A first tank's goldfish, started at nine yesterday morning: lines at 10,000, 20,000,
        /// 30,000 and 40,000 steps.
        static let firstGoldfish = companionTank(
            "goldfish",
            id: "C0DE0000-0000-0000-0000-000000000001",
            name: "Goldie",
            ordinal: 1,
            startedAt: at(9, on: DayKey(year: 2026, month: 5, day: 18))
        )

        /// A second tank's betta in the marble morph, started at noon on May 16: lines at 12,500,
        /// 25,000, 37,500 and 50,000 steps.
        static let marbleBetta = companionTank(
            "betta",
            id: "C0DE0000-0000-0000-0000-000000000002",
            name: "Pip",
            ordinal: 2,
            startedAt: at(12, on: DayKey(year: 2026, month: 5, day: 16)),
            variantID: "marble"
        )

        /// A third tank's clownfish, started at seven on May 11: lines at 15,000, 30,000, 45,000
        /// and 60,000 steps.
        static let clownfish = companionTank(
            "clownfish",
            id: "C0DE0000-0000-0000-0000-000000000003",
            name: "Sunny",
            ordinal: 3,
            startedAt: at(7, on: DayKey(year: 2026, month: 5, day: 11))
        )

        /// A third tank's angelfish, started at nine on May 12 and completed at six in the evening
        /// on May 18, waiting for "Start a new tank".
        static let completedAngelfish = companionTank(
            "angelfish",
            id: "C0DE0000-0000-0000-0000-000000000004",
            name: "Seraph",
            ordinal: 3,
            startedAt: at(9, on: DayKey(year: 2026, month: 5, day: 12)),
            completedAt: at(18, on: DayKey(year: 2026, month: 5, day: 18))
        )

        /// The angelfish's archived record: the seven days the completed screen shows.
        static let angelfishRecord = GalleryRecord(
            tankID: completedAngelfish.id,
            tankOrdinal: 3,
            creatureName: "Seraph",
            species: completedAngelfish.companionSpecies,
            theme: completedAngelfish.companionSpecies.theme,
            startedAt: completedAngelfish.startedAt,
            completedAt: completedAngelfish.completedAt ?? completedAngelfish.startedAt,
            daysToComplete: 7,
            totalSteps: 60_300,
            seed: 1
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
