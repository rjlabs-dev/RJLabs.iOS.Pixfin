import Foundation
import Models
import Paywall
import SharedUI
import SwiftUI
import TankBackground

// MARK: - What the banner says

/// The arithmetic behind the banner's words and countdown, kept apart from the view so it is
/// testable on its own and so the banner's analytics count days the way its headline does.
enum ResubscribeBannerCopy {

    /// How far off the end is, in the unit the headline names it in.
    enum Remaining: Equatable {
        /// A day or more: whole days, rounded down - 55 hours is "2 days", as the countdown
        /// beside it says 55:57:02.
        case days(Int)
        /// Under a day, an hour or more: whole hours, rounded down.
        case hours(Int)
        /// Under an hour.
        case underAnHour
    }

    /// The countdown's most hours: two digits. Further off than this the countdown is not drawn,
    /// and the headline's days say it alone - a yearly plan cancelled in its first month would
    /// otherwise count down from 8,000 hours.
    static let maxCountdownHours = 99

    /// Whole days left before `endsAt`, rounded down, and never below 0. What `days_left`
    /// reports.
    static func daysLeft(until endsAt: Date, now: Date) -> Int {
        max(0, Int(endsAt.timeIntervalSince(now)) / 86_400)
    }

    static func remaining(until endsAt: Date, now: Date) -> Remaining {
        let seconds = max(0, Int(endsAt.timeIntervalSince(now)))
        if seconds >= 86_400 { return .days(seconds / 86_400) }
        if seconds >= 3_600 { return .hours(seconds / 3_600) }
        return .underAnHour
    }

    /// The countdown's hours, minutes and seconds, or `nil` when the end is further off than
    /// `maxCountdownHours` and the countdown is not drawn. Hours run past 24, as Cal AI's do:
    /// two days and eight hours is 56 hours, not a day count beside a clock.
    static func countdown(until endsAt: Date, now: Date) -> (hours: Int, minutes: Int, seconds: Int)? {
        let total = max(0, Int(endsAt.timeIntervalSince(now)))
        let hours = total / 3_600
        guard hours <= maxCountdownHours else { return nil }
        return (hours, (total % 3_600) / 60, total % 60)
    }
}

// MARK: - The banner

/// **The resubscribe banner**: on the tank, while a subscription the reader has switched renewal
/// off for is still running - a free trial, a paid month or year, the discounted plan, or an
/// offer code's free period. Cal AI's, made Pixfin's:
///
/// - **"80% off"** in an outlined pill, the special offer's saving against the monthly plan,
///   in the words the offer's own card uses (`PaywallSpecialOffer.discount`).
/// - **A countdown** to the end, hours running past 24 as Cal AI's do, drawn only within
///   `ResubscribeBannerCopy.maxCountdownHours`. It counts down to when the reader's own period
///   ends, which is true, and never to the offer going away, which it does not: the offer comes
///   back on every cancel at Apple's sheet.
/// - **"Your trial ends in 2 days"**, or "Your subscription ends in" for a paid period, in days,
///   then hours, then "in under an hour".
/// - **Resubscribe**, which opens the special offer on its own.
///
/// **In the special offer's water**, `firefly-dusk`'s purple with its fireflies rising, so the
/// screen the button opens is recognisably the one the banner promised. Pinned to the dark
/// appearance, as the share cards' and the hero cards' backdrops are, because its words are
/// white and the water's Light-mode stops open pale.
///
/// **It takes itself down the second the period ends**, on its own clock, rather than waiting for
/// the next read of StoreKit: past that moment there is nothing left to resubscribe *before*, and
/// the hard gate meets the reader at their next launch.
struct ResubscribeBanner: View {

    let ending: SubscriptionEnding
    /// The clock to draw at, for snapshots. `nil` in the app, where the banner ticks every second.
    var now: Date? = nil
    let reduceMotion: Bool
    let onTap: () -> Void

    var body: some View {
        if let now {
            content(now: now)
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                content(now: context.date)
            }
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        if ending.endsAt > now {
            ResubscribeBannerCard(ending: ending, now: now, reduceMotion: reduceMotion, onTap: onTap)
        }
    }
}

/// The banner at one instant.
private struct ResubscribeBannerCard: View {

    let ending: SubscriptionEnding
    let now: Date
    let reduceMotion: Bool
    let onTap: () -> Void

    private static let cornerRadius: CGFloat = 24

    /// The narrowest the headline goes beside the button before the button drops under it. The
    /// headline wraps to two lines there, as Cal AI's does; narrower than this it would wrap to
    /// four. Not `private`, so the memberwise initializer stays reachable from the banner.
    @ScaledMetric(relativeTo: .title3) var headlineMinWidth: CGFloat = 140

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                discountPill
                Spacer(minLength: 0)
                if let countdown = ResubscribeBannerCopy.countdown(until: ending.endsAt, now: now) {
                    ResubscribeCountdown(
                        hours: countdown.hours,
                        minutes: countdown.minutes,
                        seconds: countdown.seconds
                    )
                }
            }
            // Headline and button side by side where they fit, as Cal AI's are, and the button
            // under the headline at full width where a long language or a large text size would
            // squeeze either.
            //
            // `ViewThatFits` measures each branch at its ideal width, which for the headline is
            // all of it on one line - so the side-by-side branch would never fit. The headline's
            // ideal width there is pinned to `headlineMinWidth` instead, and it takes whatever the
            // row has beyond that.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    headline
                        .frame(
                            minWidth: headlineMinWidth,
                            idealWidth: headlineMinWidth,
                            maxWidth: .infinity,
                            alignment: .leading
                        )
                    button
                }
                VStack(alignment: .leading, spacing: 12) {
                    headline
                    button
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16)
        .background {
            TankBackgroundView(
                journey: PaywallSpecialOfferStyle.journey,
                progress: PaywallSpecialOfferStyle.progress,
                reduceMotion: reduceMotion,
                // The fireflies and not the moonlight: on a card this small the shafts read as
                // streaks across the words.
                showsLightRays: false
            )
            .overlay(Color.black.opacity(0.15))
            .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.25), lineWidth: 1)
        }
        // Lifts the card off the water it floats over, whatever journey that is.
        .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private var discountPill: some View {
        Text("Tank.Resubscribe.Discount \(Text(PaywallSpecialOfferStyle.discount, format: .percent.precision(.fractionLength(0))))", bundle: .module)
            .font(.title3.weight(.heavy))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(.white.opacity(0.12), in: Capsule())
            .overlay {
                Capsule().strokeBorder(.white, lineWidth: 1.5)
            }
            .fixedSize()
    }

    private var headline: some View {
        headlineText
            .font(.title3.weight(.bold))
            .fixedSize(horizontal: false, vertical: true)
            .lineLimit(3)
            .accessibilityIdentifier(AccessibilityID.Tank.resubscribeBanner)
    }

    private var headlineText: Text {
        switch (ending.isFreeTrial, ResubscribeBannerCopy.remaining(until: ending.endsAt, now: now)) {
        case (true, .days(let days)):
            Text("Tank.Resubscribe.Trial.Days \(days)", bundle: .module)
        case (true, .hours(let hours)):
            Text("Tank.Resubscribe.Trial.Hours \(hours)", bundle: .module)
        case (true, .underAnHour):
            Text("Tank.Resubscribe.Trial.Soon", bundle: .module)
        case (false, .days(let days)):
            Text("Tank.Resubscribe.Subscription.Days \(days)", bundle: .module)
        case (false, .hours(let hours)):
            Text("Tank.Resubscribe.Subscription.Hours \(hours)", bundle: .module)
        case (false, .underAnHour):
            Text("Tank.Resubscribe.Subscription.Soon", bundle: .module)
        }
    }

    /// White on the purple, so it is the brightest thing on the card - the one thing on it to
    /// tap.
    private var button: some View {
        Button(action: onTap) {
            Text("Tank.Resubscribe.Button", bundle: .module)
                .font(.headline)
                .foregroundStyle(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.white, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier(AccessibilityID.Tank.resubscribeBannerButton)
    }
}

/// The countdown's three boxes, hours past 24 as they are. Hidden from VoiceOver, which would
/// otherwise read a new number every second; the headline beside it says the same in days.
private struct ResubscribeCountdown: View {

    let hours: Int
    let minutes: Int
    let seconds: Int

    var body: some View {
        HStack(spacing: 4) {
            box(hours)
            colon
            box(minutes)
            colon
            box(seconds)
        }
        .font(.headline.monospacedDigit())
        .accessibilityHidden(true)
    }

    private func box(_ value: Int) -> some View {
        // Two digits, zero-padded, in the reader's own digits.
        Text(value, format: .number.precision(.integerLength(2)).grouping(.never))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var colon: some View {
        Text(verbatim: ":")
            .opacity(0.7)
    }
}
