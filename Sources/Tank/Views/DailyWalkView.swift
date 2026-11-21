import Models
import Progression
import SharedUI
import SwiftUI

/// Today's walk, under the steps bar: today's steps against the day's goal and the time
/// left.
///
///     (ring) Today 2,900 / 4,800                about 20 min left
///
/// **The steps bar answers "how is the tank doing"; this answers "what should I do
/// today".** A stage is ten to twenty thousand steps and a tank a week or two, so the bar
/// on its own is a goal too far away to change anyone's afternoon.
///
/// **Time, not steps, for what is left.** People plan a walk in minutes, so the remainder
/// is converted at roughly a hundred steps a minute and formatted by the system, which
/// localizes the unit and its plural for every language.
///
/// **No projection line.** It said when keeping it up reached the next stage, and was dropped
/// to give the diving buddy's lines room over the panel; the buddy still teases a stage-up
/// that today's walk is on course for.
///
/// **Nothing is drawn when a day falls short.** No streak, no missed days: at midnight the
/// line simply starts again from nothing.
///
/// Inside the bars' glass panel, with the same adaptive ink as the bar above it.
struct DailyWalkView: View {

    let walk: DailyWalk
    /// Whether the scene is bright in Light mode, for the ring's empty track - the same
    /// rule `SegmentedBarView` follows for the bar's.
    let backdropIsBright: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // The ring the Progress tab's Goals met card draws for each day of the week, so
            // today's reads the same in both places.
            DailyWalkRing(
                fraction: walk.fraction,
                isMet: walk.isMet,
                ground: .overWater(isBright: backdropIsBright)
            )
            // Level with the first line of text rather than the block's top edge.
            .padding(.top, 1)
            .accessibilityHidden(true)

            // Side by side where they fit, the status under the count where they do
            // not - a long unit ("noch etwa 1 Std., 5 Min.") beside a five-digit
            // count can outrun the narrowest phone.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    todayText
                    Spacer(minLength: 8)
                    statusText
                }
                VStack(alignment: .leading, spacing: 2) {
                    todayText
                    statusText
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // One statement to VoiceOver: the count, then the time left or "Goal met".
        .accessibilityElement(children: .combine)
    }

    // MARK: - Lines

    /// "Today 2,900 / 4,800" - formatted by the environment's locale, so the grouping
    /// separator follows the language the rest of the tank is drawn in. VoiceOver reads it
    /// as words, since "slash" is how it would otherwise say the separator. The sentence lives
    /// in SharedUI (`DailyWalkWords`), where the glance surfaces can say it the same way.
    private var todayText: some View {
        DailyWalkWords.today(walk)
            .font(.footnote.weight(.semibold).monospacedDigit())
            .sceneOverlayForegroundStyle()
            .accessibilityLabel(DailyWalkWords.todayAccessibility(walk))
    }

    /// "about 20 min left", or "Goal met" in the line's own ink once it is. The words are the
    /// Progress tab's Your plan card's too (`DailyWalkStatusText`), so the two say it one way.
    private var statusText: some View {
        DailyWalkStatusText(isMet: walk.isMet, minutesLeft: walk.minutesLeft)
            .font(walk.isMet ? Font.footnote.weight(.semibold) : Font.footnote)
            .sceneOverlayForegroundStyle(secondary: !walk.isMet)
    }
}
