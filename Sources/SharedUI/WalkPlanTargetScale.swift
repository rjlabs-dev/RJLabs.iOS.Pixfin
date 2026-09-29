#if os(iOS)
import SwiftUI

// MARK: - The plan's scale

/// The plan against its target, on a scale that starts at nothing: "Your plan: 11,100" over a
/// pointer at the plan's daily goal, "Target: 8,000" under a pointer at the target, and the bar
/// between them filled to the plan, the stretch past the target in the green of a met goal.
///
///                      Your plan: 11,100
///                                 ▼
///     [██████████████████████████████░░░]
///                        ▲
///                  Target: 8,000
///
/// **For a plan with no way to go.** A plan at 8,000 a day or past it has nothing to rise to, and
/// the line and the bar that rise toward 8,000 read backwards for it: its own number on the left
/// and 8,000 on the right is taken, left to right, as a fall from the one to the other. On a scale
/// nothing reads as time, and the plan's pointer is simply past the target's. Onboarding's plan
/// page draws it for a plan already there, and the Progress tab's Your plan card and share card for
/// a plan that started there.
///
/// **The pointers stand outside the bar**, the plan's above it and the target's below, the way
/// Activity level points at its two bands: neither covers the other however close the numbers are -
/// a plan of 8,100 points just past the target - and each label is centred on its pointer and held
/// inside the scale's width.
///
/// **Honest lengths.** The scale starts at nothing, so the plan's stretch and the target's compare
/// as the numbers do, and it ends a tenth past the larger of the two, so neither pointer sits on
/// the bar's end (`WalkPlanScaleGeometry`).
///
/// **One element to VoiceOver**, its two labels in order: the bar and the pointers say the same
/// thing drawn.
public struct WalkPlanTargetScale: View {

    private let goal: Int
    private let target: Int
    private let ink: WalkPlanInk
    private let barHeight: CGFloat
    private let numberWeight: Font.Weight

    @Environment(\.pixfinGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sceneOverlayBackdropIsBrightInLight) private var backdropIsBrightInLight

    /// - Parameters:
    ///   - goal: The plan's daily goal, which the upper pointer marks.
    ///   - target: The daily goal the plan rises toward, which the lower pointer marks.
    ///   - ink: What the scale is drawn over.
    ///   - barHeight: The bar's height: the Progress tab's bar's, or the share card's.
    ///   - numberWeight: The weight of the labels' numbers, which read over their words.
    public init(
        goal: Int,
        target: Int,
        ink: WalkPlanInk,
        barHeight: CGFloat = 8,
        numberWeight: Font.Weight = .semibold
    ) {
        self.goal = goal
        self.target = target
        self.ink = ink
        self.barHeight = barHeight
        self.numberWeight = numberWeight
    }

    public var body: some View {
        let geometry = WalkPlanScaleGeometry(goal: goal, target: target)
        let palette = self.palette
        VStack(alignment: .leading, spacing: Self.rowSpacing) {
            WalkPlanScaleMarkLayout(fraction: geometry.goalFraction) {
                WalkPlanBarLabel(.plan, value: goal, ink: ink, numberWeight: numberWeight)
            }
            WalkPlanScaleMarkLayout(fraction: geometry.goalFraction) {
                ScalePointer(pointsDown: true)
                    .fill(palette.number)
                    .frame(width: Self.pointerSize.width, height: Self.pointerSize.height)
            }
            bar(geometry, palette: palette)
            WalkPlanScaleMarkLayout(fraction: geometry.targetFraction) {
                ScalePointer(pointsDown: false)
                    .fill(palette.words)
                    .frame(width: Self.pointerSize.width, height: Self.pointerSize.height)
            }
            WalkPlanScaleMarkLayout(fraction: geometry.targetFraction) {
                WalkPlanBarLabel(.target, value: target, ink: ink, numberWeight: numberWeight)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The track, and the fill from nothing to the plan: the accent up to the target and green past
    /// it, the two meeting under the target's pointer.
    private func bar(_ geometry: WalkPlanScaleGeometry, palette: WalkPlanPalette) -> some View {
        Capsule()
            .fill(palette.track)
            .frame(height: barHeight)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    // Never narrower than it is tall, so its rounded start is never a sliver.
                    let filled = max(barHeight, proxy.size.width * CGFloat(geometry.goalFraction))
                    Capsule()
                        .fill(Self.fillStyle(
                            geometry,
                            split: proxy.size.width * CGFloat(geometry.targetFraction) / filled
                        ))
                        .frame(width: filled)
                }
            }
            .accessibilityHidden(true)
    }

    /// The accent, and past the target green from the target on: `split` is where the target falls
    /// along the fill, `0...1`.
    private static func fillStyle(_ geometry: WalkPlanScaleGeometry, split: CGFloat) -> AnyShapeStyle {
        guard geometry.isPastTarget else { return AnyShapeStyle(Color.accentColor) }
        let location = min(1, max(0, split))
        return AnyShapeStyle(LinearGradient(
            stops: [
                Gradient.Stop(color: Color.accentColor, location: 0),
                Gradient.Stop(color: Color.accentColor, location: location),
                Gradient.Stop(color: Color.green, location: location),
                Gradient.Stop(color: Color.green, location: 1),
            ],
            startPoint: .leading,
            endPoint: .trailing
        ))
    }

    private var palette: WalkPlanPalette {
        WalkPlanPalette(
            ink: ink,
            glassEnabled: glassEnabled,
            reduceTransparency: reduceTransparency,
            colorScheme: colorScheme,
            backdropIsBrightInLight: backdropIsBrightInLight
        )
    }

    /// Between a label and its pointer, and a pointer and the bar: Activity level's.
    private static let rowSpacing: CGFloat = 2
    private static let pointerSize = CGSize(width: 10, height: 6)
}

// MARK: - A label

/// One label of the plan's bar, its line or its scale - "Start: 4,800", "Target: 8,000", "Your
/// plan: 11,100" - its words in the label's ink and its number in the stronger one, as the
/// reference writes "Start: **94 kg**": the number is what the label is read for.
///
/// **Every number on the plan's pictures carries one.** They are drawn without axes, so a bare
/// number says only where it sits, and two of them read as the two ends of one journey - which is
/// how a plan already past 8,000, drawn as a line over the target's rule, read as a fall to 8,000.
///
/// **One sentence each, from the catalog** (`WalkPlanWords`), so the words keep their own order
/// around the number in every language ("スタート：4,800"). The font is the caller's; the number
/// takes `numberWeight` on top of it.
public struct WalkPlanBarLabel: View {

    /// Which label it is.
    public enum Kind: Sendable {
        /// The goal the plan had on its first day: under the bar's left end, and beside the first
        /// point of the plan's line.
        case start
        /// The 8,000 a day the plan rises toward: under the bar's right end, on the line's dashed
        /// rule, and under the target's pointer on the scale.
        case target
        /// The plan's own daily goal, over its pointer on the scale.
        case plan
    }

    private let kind: Kind
    private let value: Int
    private let ink: WalkPlanInk
    private let numberWeight: Font.Weight

    @Environment(\.pixfinGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sceneOverlayBackdropIsBrightInLight) private var backdropIsBrightInLight

    public init(_ kind: Kind, value: Int, ink: WalkPlanInk, numberWeight: Font.Weight = .semibold) {
        self.kind = kind
        self.value = value
        self.ink = ink
        self.numberWeight = numberWeight
    }

    public var body: some View {
        let palette = WalkPlanPalette(
            ink: ink,
            glassEnabled: glassEnabled,
            reduceTransparency: reduceTransparency,
            colorScheme: colorScheme,
            backdropIsBrightInLight: backdropIsBrightInLight
        )
        let number = Text(value, format: .number)
            .fontWeight(numberWeight)
            .foregroundStyle(palette.number)
        // The words' ink goes on the view, under the number's own, as the Progress tab sets its
        // bar's labels: secondary around them, primary on the number.
        Group {
            switch kind {
            case .start:  WalkPlanWords.barStart(number)
            case .target: WalkPlanWords.barTarget(number)
            case .plan:   WalkPlanWords.barPlan(number)
            }
        }
        .foregroundStyle(palette.words)
    }
}

// MARK: - Inks

/// The inks the plan's labels and its scale take: the system's own on a plain card, and over the
/// water the scene's - white, or the system's own where the glass falls back to its opaque panel
/// or the water is bright in Light mode, as `sceneOverlayForegroundStyle` decides.
struct WalkPlanPalette {

    /// Whether the system's adaptive `.primary` and `.secondary` are drawn, rather than white.
    let usesSystemInk: Bool

    init(
        ink: WalkPlanInk,
        glassEnabled: Bool,
        reduceTransparency: Bool,
        colorScheme: ColorScheme,
        backdropIsBrightInLight: Bool
    ) {
        switch ink {
        case .plain:
            usesSystemInk = true
        case .overWater:
            usesSystemInk = SceneOverlay.usesAdaptiveInk(
                liveGlass: glassEnabled && !reduceTransparency,
                colorScheme: colorScheme,
                backdropIsBrightInLight: backdropIsBrightInLight
            )
        }
    }

    /// A label's words, and the target's pointer.
    var words: AnyShapeStyle {
        usesSystemInk
            ? AnyShapeStyle(HierarchicalShapeStyle.secondary)
            : AnyShapeStyle(Color.white.opacity(0.75))
    }

    /// A label's number, and the plan's pointer.
    var number: AnyShapeStyle {
        usesSystemInk
            ? AnyShapeStyle(HierarchicalShapeStyle.primary)
            : AnyShapeStyle(Color.white)
    }

    /// The bar's empty track: the Progress tab's bar's on a card or the opaque panel, and over live
    /// water the steps bar's light track, which a dark one would vanish into.
    var track: Color {
        usesSystemInk ? Color(.tertiarySystemFill) : Color.white.opacity(0.25)
    }
}

// MARK: - Geometry

/// Where the plan's scale puts its two pointers, as fractions of its width: on a scale from
/// nothing, so the plan's stretch and the target's compare as the numbers do, running a tenth past
/// the larger of the two, so neither pointer sits on the bar's end.
struct WalkPlanScaleGeometry: Equatable, Sendable {

    /// Where the plan's pointer is: its daily goal.
    let goalFraction: Double
    /// Where the target's pointer is.
    let targetFraction: Double

    init(goal: Int, target: Int) {
        let end = Double(max(goal, target, 1)) * Self.headroom
        goalFraction = Double(max(0, goal)) / end
        targetFraction = Double(max(0, target)) / end
    }

    /// How far the scale runs past the larger number, as a multiple of it.
    static let headroom = 1.1

    /// Whether the plan's pointer is past the target's: the bar turns green between them. A plan
    /// exactly on the target is not past it, and neither is one whose goal has fallen below it -
    /// a plan that started past the target can, on the Progress tab.
    var isPastTarget: Bool { goalFraction > targetFraction }
}

// MARK: - Layout

/// Lays out its one subview centred on a fraction of its width, held inside that width: a label
/// near an end is held against it rather than hanging past the card's edge. Activity level's
/// markers are laid out the same way (`ScaleMarkerLayout`), on its segmented scale.
struct WalkPlanScaleMarkLayout: Layout {

    let fraction: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let size = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        let x = Self.origin(fraction: fraction, width: size.width, in: bounds)
        subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(size))
    }

    /// Where a subview `width` wide starts: centred on `fraction` of `bounds`, and held inside it.
    static func origin(fraction: Double, width: CGFloat, in bounds: CGRect) -> CGFloat {
        let centre = bounds.minX + bounds.width * CGFloat(fraction)
        return max(bounds.minX, min(centre - width / 2, bounds.maxX - width))
    }
}
#endif
