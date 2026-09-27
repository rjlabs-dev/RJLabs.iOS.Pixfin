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
            .tint(.green)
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
    public struct Rectangular: View {

        private let name: Text
        private let day: Text
        private let tankFraction: Double
        private let walk: DailyWalk?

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
                HStack(spacing: 4) {
                    // One line, where every system family gives the name two: the canvas is three
                    // rows tall and all three are taken, so the name scales down rather than wrap.
                    name
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(Self.nameMinimumScale)
                    Spacer(minLength: 0)
                    day
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                tankBar
                if let walk {
                    walkLine(walk)
                }
            }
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
                    .tint(.green)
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

        /// How far the name shrinks before it truncates: to about 10 pt, below which it stops
        /// reading at a glance. The names people give their creatures fit long before it, and so
        /// does every species name but the longest two, left as their defaults. German's
        /// "Pfauen-Fangschreckenkrebs" (the peacock mantis shrimp) beside "Tag 1" needs a little
        /// under this on the largest Lock Screen, about 0.56 on the 40 mm watch and 0.5 on the
        /// iPhone SE's Lock Screen, and Portuguese's "Tubarão-de-pontas-negras" (the blacktip reef
        /// shark) about 0.54 on the SE's. Those, and a name typed to its 32-character cap, lose
        /// their last letters there.
        static let nameMinimumScale: CGFloat = 0.6

        /// How far today's line shrinks before it clips. French sets it: "Aujourd’hui 2 900 /
        /// 4 800" needs 0.93 on the 40 mm watch, and at five digits 0.84 there and 0.94 on the
        /// iPhone SE's Lock Screen. Every other language fits whole, at four digits and at five.
        static let walkMinimumScale: CGFloat = 0.7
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
