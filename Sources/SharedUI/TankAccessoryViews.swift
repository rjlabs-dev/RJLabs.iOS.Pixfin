import Models
import SwiftUI

/// The tank on the three accessory families: the Lock Screen's widgets and the watch face's
/// complications, which draw it the same way from the snapshot the phone writes. Here rather than
/// in either target so the two cannot drift, the way `DailyWalkWords` keeps today's sentence in one
/// place. Each target keeps only what is its own: its "Day N" string, its empty state, and the
/// arithmetic that turns a snapshot into the tank's fraction.
///
/// **A ring for today and a bar for the tank**, the tank screen's own grammar. The circular family
/// is today's walk, the rectangular keeps the tank's bar and adds today's walk under it, and the
/// inline line says today's count.
///
/// **Only what survives the system's tint.** Accessory families render tinted or vibrant, so
/// everything here is a gauge, a bar, a glyph or text: no `DailyWalkRing`, whose check is drawn in
/// two colours, and no creature, whose sprite would desaturate to a silhouette.
///
/// **With no walk to draw, what they drew before there was one.** Today's walk exists only for a
/// running tank whose phone has read one (`WatchTankSnapshot.dailyWalk`), so a finished tank, no
/// tank, no step access and a fresh install before its first read all keep the tank's gauge, its
/// bar and its percent. An empty ring for somebody whose steps Pixfin cannot read would claim that
/// nothing was walked.
///
/// **Only as fresh as the phone's last read**, like the tank's bar beside it: neither the widget
/// nor the watch reads Health. Each timeline entry carries the snapshot onto its own day before it
/// gets here, so at midnight the ring starts again from no steps against the last goal read.
public enum TankAccessory {}

extension TankAccessory {

    /// The ring on a circular accessory: today's walk while the tank has one to draw, filling toward
    /// the day's goal and labelled with a walking figure, then a check once the goal is met; the
    /// tank's steps otherwise, as it always drew.
    ///
    /// **Today's, because a ring should close today.** The tank's steps take eight to twelve days
    /// to fill at an ordinary pace and move an eighth or less on a normal day, so the only ring on
    /// the wrist used to be one nobody could close. Today's walk closes today.
    ///
    /// **One element to VoiceOver, in words**: today's sentence with the time left or "Goal met"
    /// as its value, and "Tank" over the tank's percent without a walk.
    public struct Ring: View {

        private let walk: DailyWalk?
        private let tankFraction: Double

        @Environment(\.tankAccessoryTint) private var tint

        /// - Parameters:
        ///   - walk: Today's walk, or `nil` to draw the tank.
        ///   - tankFraction: How far the tank has been walked, `0...1`: the ring without a walk.
        public init(walk: DailyWalk?, tankFraction: Double) {
            self.walk = walk
            self.tankFraction = tankFraction
        }

        public var body: some View {
            let face = Self.face(walk: walk, tankFraction: tankFraction)
            let gauge = Gauge(value: face.value) {
                Image(systemName: face.symbol)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(tint)
            if let walk {
                gauge.dailyWalkAccessibility(walk)
            } else {
                gauge.accessibilityLabel(TankAccessory.tankAccessibilityLabel)
            }
        }

        /// What the ring draws: how full it is, and the glyph inside it.
        struct Face: Equatable {
            let value: Double
            let symbol: String
        }

        /// Today's walk when there is one, and the tank's steps when there is not.
        ///
        /// `nonisolated`, as `line(for:)` is: conforming to `View` makes the whole type the main
        /// actor's, statics included, and a pure choice has no business being isolated.
        nonisolated static func face(walk: DailyWalk?, tankFraction: Double) -> Face {
            guard let walk else {
                return Face(value: tankFraction, symbol: Symbol.tank)
            }
            return Face(value: walk.fraction, symbol: Symbol.walk(isMet: walk.isMet))
        }
    }

    /// The rectangular accessory: the creature's name and the day, the tank's bar under them, and
    /// today's walk under the bar - "Today 2,900 / 4,800", then "Goal met" once it is.
    ///
    /// **Three rows, and they fit.** The canvas was sized for three when the tank had two bars,
    /// and a line of text takes little more room than a bar's row did. The smallest canvases are
    /// the 40 mm watch's, 162 x 69 pt, where the three rows take about 60 pt at the watch's type
    /// sizes, and the iPhone SE's Lock Screen, 153 x 68 pt.
    ///
    /// **"Goal met" in place of the count, not beside it.** There is no room for both on one line,
    /// and once the goal is met the count has nothing left to ask. It is the moment the circular
    /// family's ring turns into a check.
    ///
    /// **Today's line starts at the edge, not under the bar.** Indented under the bar it would read
    /// as the bar's caption, and the bar is the tank's, not today's.
    ///
    /// **The day gives way before the name does.** Where the name cannot fit beside the day at
    /// its floor, the day goes and the name has the line (`NameAndDay`).
    public struct Rectangular: View {

        private let name: Text
        private let day: Text
        private let tankFraction: Double
        private let walk: DailyWalk?

        @Environment(\.tankAccessoryTint) private var tint

        /// - Parameters:
        ///   - name: The creature's name, or its species' name when it has none.
        ///   - day: "Day N", in the caller's own words.
        ///   - tankFraction: How far the tank has been walked, `0...1`.
        ///   - walk: Today's walk, or `nil` for the two rows the family drew before there was one.
        public init(name: Text, day: Text, tankFraction: Double, walk: DailyWalk?) {
            self.name = name
            self.day = day
            self.tankFraction = tankFraction
            self.walk = walk
        }

        public var body: some View {
            VStack(alignment: .leading, spacing: 3) {
                nameRow
                tankBar
                if let walk {
                    walkLine(walk)
                }
            }
        }

        /// The creature's name, and the day beside it while the name still fits there at its
        /// floor. Past that the day gives way and the name has the whole line: a truncated name
        /// is the worst thing this face can draw, since the name is what the glance is about,
        /// and the day is said again on the tank and in the watch app.
        private var nameRow: some View {
            ViewThatFits(in: .horizontal) {
                NameAndDay(spacing: Self.nameDaySpacing, nameScale: Self.nameMinimumScale) {
                    nameLabel
                    day
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                nameLabel
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        /// One line, where every system family gives the name two: the canvas is three rows tall
        /// and all three are taken, so the name scales down rather than wrap.
        private var nameLabel: some View {
            name
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(Self.nameMinimumScale)
        }

        /// The tank's bar: a walking figure and a system progress bar on one line, which a tinted
        /// face keeps. (`.accessoryLinearCapacity` stacks its icon above the bar, which overflowed
        /// this canvas and clipped the name off the top when the family carried two bars.)
        private var tankBar: some View {
            HStack(spacing: 5) {
                Image(systemName: Symbol.tank)
                    .font(.caption2)
                    .frame(width: 14)
                ProgressView(value: tankFraction)
                    .tint(tint)
            }
            .tankProgressAccessibility(tankFraction)
        }

        /// Today's walk in words, in primary ink and a size up from the day counter: the one number
        /// on the face that asks for something today.
        private func walkLine(_ walk: DailyWalk) -> some View {
            Group {
                switch Self.line(for: walk) {
                case .today:   DailyWalkWords.today(walk)
                case .goalMet: DailyWalkStatusText.goalMetText
                }
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(Self.walkMinimumScale)
            .dailyWalkAccessibility(walk)
        }

        /// What today's line says.
        enum Line: Equatable {
            /// "Today 2,900 / 4,800", while the goal is still ahead.
            case today
            /// "Goal met", once it is not.
            case goalMet
        }

        nonisolated static func line(for walk: DailyWalk) -> Line {
            walk.isMet ? .goalMet : .today
        }

        /// How far the name shrinks before the day gives way beside it: to about 10 pt, below
        /// which it stops reading at a glance. The names people give their creatures fit long
        /// before it, and so do the suggested names a tank nobody named carries, and most of the
        /// species names tanks kept as their default before names were suggested, but not the longest
        /// beside the day on the smallest faces: on the iPhone SE's Lock Screen, 153 pt wide, six
        /// in four languages need less beside "Day 1", German's "Pfauen-Fangschreckenkrebs" (the
        /// peacock mantis shrimp) about 0.51, and more beside a two-digit day. Alone on the line,
        /// every species name in all nine languages fits at 0.67 or more there, and more on every
        /// other face. Only a name typed near its 32-character cap still loses its last letters.
        nonisolated static let nameMinimumScale: CGFloat = 0.6

        /// The least gap between the name and the day: what the stack this line used to be left
        /// them, 4 pt either side of its spacer.
        nonisolated static let nameDaySpacing: CGFloat = 8

        /// How far today's line shrinks before it clips. French sets it: "Aujourd’hui 2 900 /
        /// 4 800" needs 0.93 on the 40 mm watch, and at five digits 0.84 there and 0.94 on the
        /// iPhone SE's Lock Screen. Every other language fits whole, at four digits and at five.
        static let walkMinimumScale: CGFloat = 0.7
    }

    /// The rectangular family's first line, the creature's name leading and the day trailing,
    /// laid out as the stack it replaces laid them out, under one added condition: **the name
    /// must fit beside the day without shrinking below its floor.**
    ///
    /// `ViewThatFits` chooses a branch by its ideal width, and a line of text measures at its
    /// full size there, whatever `minimumScaleFactor` it carries. So this line reports the name's
    /// width at its floor beside the day's, and is declined exactly when the name could not
    /// shrink far enough to fit, which is when the branch after it, the name alone, is drawn.
    /// The tank's `HalvedPillRow` makes the same move.
    ///
    /// **Two subviews, in order: the name, then the day.** Read as first and last rather than by
    /// index, so a miscount draws a line rather than an empty one.
    struct NameAndDay: Layout {

        /// The least gap between the name and the day.
        let spacing: CGFloat
        /// The smallest the name may shrink to beside the day.
        let nameScale: CGFloat

        func sizeThatFits(
            proposal: ProposedViewSize,
            subviews: Subviews,
            cache: inout Void
        ) -> CGSize {
            guard let name = subviews.first, let day = subviews.last else { return .zero }
            let dayIdeal = day.sizeThatFits(.unspecified)
            // A concrete width is real placement: the line spans it, as the stack did, and is as
            // tall as the name at the width it will be placed at, shorter once it has shrunk.
            if let width = proposal.width, width.isFinite {
                let nameSize = name.sizeThatFits(ProposedViewSize(
                    width: Self.nameWidth(in: width, day: dayIdeal.width, spacing: spacing),
                    height: nil
                ))
                return CGSize(width: width, height: max(nameSize.height, dayIdeal.height))
            }
            // An unspecified one is the fit query, and the only moment the floor is wanted.
            let nameIdeal = name.sizeThatFits(.unspecified)
            return CGSize(
                width: Self.idealWidth(
                    name: nameIdeal.width,
                    day: dayIdeal.width,
                    spacing: spacing,
                    nameScale: nameScale
                ),
                height: max(nameIdeal.height, dayIdeal.height)
            )
        }

        func placeSubviews(
            in bounds: CGRect,
            proposal: ProposedViewSize,
            subviews: Subviews,
            cache: inout Void
        ) {
            guard let name = subviews.first, let day = subviews.last else { return }
            // The day trailing at its own width, and the name leading in whatever is left.
            let dayWidth = min(day.sizeThatFits(.unspecified).width, bounds.width)
            day.place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY),
                anchor: .trailing,
                proposal: ProposedViewSize(width: dayWidth, height: nil)
            )
            name.place(
                at: CGPoint(x: bounds.minX, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(
                    width: Self.nameWidth(in: bounds.width, day: dayWidth, spacing: spacing),
                    height: nil
                )
            )
        }

        /// The width the line claims when asked for its ideal: the name at its floor, the gap and
        /// the day. `static` and pure so the rule can be tested over bare widths, as
        /// `HalvedPillRow.idealWidth` is.
        static func idealWidth(name: CGFloat, day: CGFloat, spacing: CGFloat, nameScale: CGFloat) -> CGFloat {
            name * nameScale + spacing + day
        }

        /// What the day and the gap leave the name.
        static func nameWidth(in width: CGFloat, day: CGFloat, spacing: CGFloat) -> CGFloat {
            max(0, width - day - spacing)
        }
    }

    /// The inline accessory: one line beside a glyph. Today's count against the goal while the
    /// tank has a walk to draw - "Today 2,900 / 4,800", or the numbers alone where the words do
    /// not fit - and how far the tank has been walked otherwise, as it always said.
    ///
    /// **The words go before the numbers.** The line's width is the watch face's to give, or the
    /// Lock Screen's beside the date, and French needs nearly twice the room the numbers alone
    /// take. `ViewThatFits` is how an inline family offers a shorter line.
    ///
    /// **The glyph is the ring's**: a walking figure, then a check once the goal is met, so a
    /// face carrying both says it the same way.
    public struct Inline: View {

        private let tankFraction: Double
        private let walk: DailyWalk?

        /// - Parameters:
        ///   - tankFraction: How far the tank has been walked, `0...1`: the line without a walk.
        ///   - walk: Today's walk, or `nil` for the tank's percent.
        public init(tankFraction: Double, walk: DailyWalk?) {
            self.tankFraction = tankFraction
            self.walk = walk
        }

        public var body: some View {
            if let walk {
                let symbol = Symbol.walk(isMet: walk.isMet)
                // The sentence rides on each line's own text as well as on the whole: an inline
                // family keeps only a text and an image, and may drop a modifier on anything else.
                ViewThatFits(in: .horizontal) {
                    Label {
                        DailyWalkWords.today(walk)
                            .accessibilityLabel(DailyWalkWords.todayAccessibility(walk))
                    } icon: {
                        Image(systemName: symbol)
                    }
                    Label {
                        DailyWalkWords.todayShort(walk)
                            .accessibilityLabel(DailyWalkWords.todayAccessibility(walk))
                    } icon: {
                        Image(systemName: symbol)
                    }
                }
                .dailyWalkAccessibility(walk)
            } else {
                Label {
                    Text(tankFraction, format: .percent.precision(.fractionLength(0)))
                } icon: {
                    Image(systemName: Symbol.tank)
                }
            }
        }
    }

    /// VoiceOver's name for the tank's progress, read before its percent: "Tank, 30%". Never
    /// drawn. The tank's bar sits right before today's line, which VoiceOver reads as "Today,
    /// 2,900 of 4,800 steps", so a bar called "Steps" would be heard as today's.
    static var tankAccessibilityLabel: Text {
        Text("TankAccessory.Tank.Accessibility", bundle: .module)
    }

    /// The glyphs the accessory families label their steps with.
    enum Symbol {

        /// The tank's steps: a walking figure, as they have always been labelled.
        static let tank = "figure.walk"

        /// Today's walk: the walking figure while there is walking left, then a check, as the
        /// tank's own ring becomes one when the day's goal is met.
        static func walk(isMet: Bool) -> String {
            isMet ? "checkmark" : "figure.walk"
        }
    }
}

extension View {

    /// The tank's progress as one element to VoiceOver, wherever a surface draws it as a bar
    /// beside today's walk: "Tank, 30%". The rectangular accessory's bar under the creature's
    /// name, and the watch app's thin bar under today's ring, so the tank's percent is never
    /// heard as today's steps. `dailyWalkAccessibility(_:)` is the same thing for today's walk.
    ///
    /// - Parameter fraction: How far the tank has been walked, `0...1`, read as a whole percent.
    public func tankProgressAccessibility(_ fraction: Double) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(TankAccessory.tankAccessibilityLabel)
            .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    }
}

// MARK: - The tint

private struct TankAccessoryTintKey: EnvironmentKey {
    static let defaultValue: Color = .green
}

public extension EnvironmentValues {
    /// The colour the accessory views fill their ring and bar with: green, which the watch face
    /// shows in full colour and the Lock Screen turns white itself, since it renders its widgets
    /// vibrant.
    ///
    /// The widget how-to sets it white: its pictures of the Lock Screen draw the widget outside
    /// WidgetKit, where nothing renders it vibrant, so the ring and the bar would otherwise be the
    /// watch's green on a Lock Screen that never shows it.
    var tankAccessoryTint: Color {
        get { self[TankAccessoryTintKey.self] }
        set { self[TankAccessoryTintKey.self] = newValue }
    }
}
