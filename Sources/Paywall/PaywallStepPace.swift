import Foundation
import Models
import Progression
import SharedUI
import SwiftUI

/// The top of the prices page: the reader's plan, set from their own walking, then what
/// it would mean for their companion. Drawn only when there is a `StepPace` to show.
///
/// **A plan, not a description.** The headline is the daily goal the tank will set from
/// this same week - "Your plan: 4,800 steps a day" - and the line under it says what that
/// asks (a few minutes more than the reader's usual) and what it buys. Showing a personal
/// plan right before the price is a common move on a hard paywall, and it is honest here
/// because the app really does set that goal, the day after.
///
/// **Above the plan rows, and that is deliberate.** The standard sheet opens on its
/// prices so that nobody has to read a pitch before finding a price. This card is
/// not a pitch: it is one sentence about the person reading, and the answer to the
/// question the price is weighed against. It costs a card's height, not a hero's.
///
/// Styled like the benefit rows below it - a glass card, a tile and two lines - so
/// it reads as part of the same page, with the headline weight going to the one
/// number here that belongs to the reader.
///
/// **A fresh install has already seen these numbers**, as onboarding's last page,
/// seconds before this sheet opens. Repeating them is deliberate: that page is where
/// the reader learns what their walking would mean, and this card is where they
/// weigh it against a price.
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
                Text("Paywall.Pace.Plan \(pace.dailyGoal, format: .number)", bundle: .module)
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

    /// Two sentences, joined by the catalog so each language owns the space between them:
    /// what the plan asks of the reader, then what it buys.
    private var projection: Text {
        let usual = Text("Paywall.Pace.Plan.Usual \(pace.dailyAverage, format: .number)", bundle: .module)
        let buys = pace.daysToGrowUp.map { Text("Paywall.Pace.Plan.Days \($0)", bundle: .module) }
            ?? Text("Paywall.Pace.Encouragement", bundle: .module)
        return Text("Paywall.Pace.Plan.Subtitle \(usual) \(buys)", bundle: .module)
    }
}
