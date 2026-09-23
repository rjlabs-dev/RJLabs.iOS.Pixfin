import Foundation
import Models
import SharedUI
import SwiftUI

/// The reader's own walking over the last week, and what it would mean for the
/// creature a purchase is about to start.
///
/// **It exists because the paywall used to sell a pet and nothing else.** Every
/// line on it was about the creature - who is waiting, which world, what it knows -
/// and none said what the reader gets out of it. A hard paywall is the worst place
/// for that gap, because nobody sees the app work before deciding. So the prices
/// page opens on the one practical fact the app can state without a claim: this
/// is how much you walk now, and this is how long that would take to raise a
/// companion.
///
/// **Read from the week before today**, because today is still partway through
/// and would drag the average down whenever the sheet opens in the morning.
///
/// **Averaged over the days that recorded any steps**, not over seven. A day with
/// nothing recorded is usually a day the phone stayed on a desk rather than a
/// day of no walking, and counting it as zero would understate the person
/// reading.
///
/// **Nothing at all rather than a shaky number.** Fewer than three recorded days,
/// Health declined (a denied read returns zeros, so it lands here too) or a read
/// that failed all leave the card off the page.
///
/// **It never leaves the device.** A step average is a HealthKit-derived measurement
/// of the user, so it rides no analytics event, not even bucketed.
///
/// Public only because it is the payload of a case on the public `Action`; everything
/// on it stays internal to the paywall.
public struct StepPace: Hashable, Sendable {

    /// Steps per recorded day, rounded to the nearest hundred - a round number reads
    /// as a pace, where an exact one reads as surveillance.
    let dailyAverage: Int
    /// How many days the next tank would take at that pace, or `nil` when that is
    /// more than `longestPromisedDays`. The card says something encouraging instead,
    /// because "about 27 days" tells someone who walks very little to give up.
    let daysToGrowUp: Int?

    /// Days read, all before today.
    static let windowDays = 7
    /// Days with any steps needed before the card says anything.
    static let minimumRecordedDays = 3
    /// The longest projection the card will state as a number of days.
    static let longestPromisedDays = 14

    init(dailyAverage: Int, daysToGrowUp: Int?) {
        self.dailyAverage = dailyAverage
        self.daysToGrowUp = daysToGrowUp
    }

    /// `nil` when there is nothing honest to say - see the type's doc.
    ///
    /// `stepsBudget` is the next tank's, so a projection shown to someone about to
    /// start their third tank uses that tank's budget rather than a first tank's.
    /// The days come from the rounded average, so the two numbers on the card agree
    /// with each other.
    init?(dailyCounts: [DayCount], stepsBudget: Int) {
        let recorded = dailyCounts.map(\.count).filter { $0 > 0 }
        guard recorded.count >= Self.minimumRecordedDays, stepsBudget > 0 else { return nil }
        let mean = Double(recorded.reduce(0, +)) / Double(recorded.count)
        let average = Int((mean / 100).rounded()) * 100
        guard average > 0 else { return nil }
        let days = max(1, Int((Double(stepsBudget) / Double(average)).rounded()))
        self.init(
            dailyAverage: average,
            daysToGrowUp: days <= Self.longestPromisedDays ? days : nil
        )
    }

    /// The `windowDays` whole days before `now`, as the half-open window
    /// `HealthKitService.dailySteps(from:to:)` reads. Both ends are day starts, which
    /// that read requires of `from`.
    static func window(endingBefore now: Date, calendar: Calendar) -> (from: Date, to: Date) {
        let today = calendar.startOfDay(for: now)
        let from = calendar.date(byAdding: .day, value: -windowDays, to: today) ?? today
        return (from, today)
    }
}

/// The top of the prices page: the reader's own walking, then what it would mean
/// for their companion. Drawn only when there is a `StepPace` to show.
///
/// **Above the plan rows, and that is deliberate.** The standard sheet opens on its
/// prices so that nobody has to read a pitch before finding a price. This card is
/// not a pitch: it is one sentence about the person reading, and the answer to the
/// question the price is weighed against. It costs a card's height, not a hero's.
///
/// Styled like the benefit rows below it - a glass card, a tile and two lines - so
/// it reads as part of the same page, with the headline weight going to the one
/// number here that belongs to the reader.
struct PaywallStepPaceCard: View {

    let pace: StepPace

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "figure.walk")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 48, height: 48)
                .background {
                    Circle().fill(Color.accentColor.opacity(0.15))
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                // Formatted by the environment's locale, so the grouping separator
                // follows the language the rest of the sheet is drawn in.
                Text("Paywall.Pace.Average \(pace.dailyAverage, format: .number)", bundle: .module)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                projection
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        // The two lines are one statement; the walking figure is decorative.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Paywall.stepPace)
    }

    private var projection: Text {
        if let days = pace.daysToGrowUp {
            return Text("Paywall.Pace.Days \(days)", bundle: .module)
        }
        return Text("Paywall.Pace.Encouragement", bundle: .module)
    }
}
