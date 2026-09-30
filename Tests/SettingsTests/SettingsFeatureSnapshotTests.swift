#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Settings

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct SettingsFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.defaultAppStorage = Self.snapshotDefaults
                    $0.subscriptionService = InertSubscriptionService()
                    $0.healthKitService = InertHealthKitService()
                    $0.notificationsService = InertNotificationsService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { SettingsFeature() }
                    )
                }
                let view = SettingsScreenContent(store: store, widgetDate: Variant.widgetDate)
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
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

    private static let snapshotDefaults = UserDefaults(suiteName: "SettingsFeatureSnapshotTests.\(UUID().uuidString)")!

    /// Nothing on the screen reads the entitlement any more - it opened on a Pixfin Premium
    /// card with Restore purchases and Redeem a code until those went - so the variants
    /// differ in what the two permission rows say, and in whether the widgets at the top have
    /// a tank to draw.
    ///
    /// Every variant but `noTank` draws the same running tank, as nearly everyone who can open
    /// Settings has one: Goldie the goldfish, on Day 5 of a first tank, a juvenile at 28,000 of
    /// 40,000 steps, three quarters of the way through today's walk of 4,800.
    enum Variant: String, CaseIterable, Sendable {
        case noPermissions
        case allPermissions
        /// Steps access not known yet - the probe found Health's store locked - so the
        /// Apple Health row reads "Checking…" and carries no guidance footnote: that
        /// advice only makes sense once something is known to be off.
        case healthChecking
        /// No tank: the widgets draw the widget's own empty state, "Start a tank" over Still
        /// Water, as the Home Screen would.
        case noTank

        var state: SettingsFeature.State {
            var state = SettingsFeature.State()
            switch self {
            case .noPermissions:
                state.stepsAccessible = false
                state.notificationsAuthorized = false
            case .allPermissions, .noTank:
                state.stepsAccessible = true
                state.notificationsAuthorized = true
            case .healthChecking:
                state.stepsAccessible = nil
                state.notificationsAuthorized = true
            }
            // Value-backed rather than read from the persisted keys, which every case of this
            // parameterized test shares.
            let hasTank = self != .noTank
            state.$currentTank = SharedReader(value: hasTank ? Self.goldfish : nil)
            state.$currentLifetimeSteps = SharedReader(value: hasTank ? 28_000 : 0)
            state.$dailyWalk = SharedReader(
                value: hasTank ? DailyWalk(day: Self.widgetDay, steps: 3_600, goal: 4_800) : nil
            )
            return state
        }

        var label: String { rawValue }

        // MARK: - The widgets' day

        /// The day the widgets are drawn for, September 30, 2026, in the host's calendar, so
        /// their day counter is the same whatever the host's time zone.
        private static let widgetDay = DayKey(year: 2026, month: 9, day: 30)

        /// Noon on that day.
        static var widgetDate: Date {
            let calendar = Calendar.current
            let start = widgetDay.start(in: calendar) ?? Date(timeIntervalSinceReferenceDate: 0)
            return calendar.date(byAdding: .hour, value: 12, to: start) ?? start
        }

        /// Goldie, started four days before `widgetDate`, on the goldfish's own journey.
        private static var goldfish: Tank {
            let species = BundledSpeciesRepository().species(id: "goldfish")!
            let journey = BundledJourneyRepository().defaultJourney(for: species.theme)
            return Tank(
                id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!,
                startedAt: Calendar.current.date(byAdding: .day, value: -4, to: widgetDate) ?? widgetDate,
                tankStartStepsSnapshot: 0,
                tankOrdinal: 1,
                companionSpecies: species,
                journeyID: journey.id,
                growthSegmentsPerBar: max(1, species.stageCount - 1),
                stepsSegmentsPerBar: journey.segmentsPerBar,
                companionName: "Goldie"
            )
        }
    }
}
#endif
