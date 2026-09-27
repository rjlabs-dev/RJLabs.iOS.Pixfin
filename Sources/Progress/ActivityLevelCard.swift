import Models
import Progression
import SharedUI
import SwiftUI

// MARK: - Activity level

/// "Activity level": where the reader's walking sits on a scale of steps a day that researchers
/// use, and where their plan takes them on it - the reference's Your BMI card, for steps.
///
///     Activity level                                            (i)
///     Your plan takes you to moderate activity
///     Your last 30 days: 5,200 steps a day, light activity.
///                You
///                 ▼
///     [▬▬▬▬▬▬ ▬▬▬▬▬▬ ▬▬▬▬▬▬ ▬▬▬▬▬▬ ▬▬▬▬▬▬]
///                       ▲
///                   Your plan
///     ● Getting started       ● Light activity
///       Under 5,000             5,000 to 7,499
///     ...
///
/// **The headline leads with where the plan takes the reader**, and the line under it says where
/// they are (`ProgressActivityLevel`). **The scale is one hue deepening from left to right**, from
/// the target's five colorsets (`Progress.Band.1` to `.5`), never the reference's four verdict
/// colours: a band is how much somebody walks, not a grade. **The markers point from outside the
/// bar** - You from above, Your plan from below - so neither ever covers the other, however close
/// the two numbers are, and neither has to stand out against a segment's colour.
///
/// **The info button** opens a short sheet of the bands, their ranges and the paper they come from
/// (`ActivityLevelInfoSheet`).
struct ActivityLevelCard: View {

    let level: ProgressActivityLevel
    let onInfo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            VStack(alignment: .leading, spacing: 4) {
                headline
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(AccessibilityID.Progress.activityLevel)
                recentLine
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ActivityLevelScale(level: level)

            ActivityLevelLegend(style: .card)
        }
        .statCardSurface()
        // A container, so VoiceOver reads the title and the info button, then the headline, the
        // line, the scale in words and each band of the legend.
        .accessibilityElement(children: .contain)
    }

    /// The title, with the info button at the card's top right, where the reference keeps its
    /// question mark.
    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Progress.ActivityLevel.Title", bundle: .module)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button(action: onInfo) {
                Image(systemName: "info.circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    // The glyph is smaller than a finger: the whole 44-point square takes the tap.
                    .frame(width: Self.infoTarget, height: Self.infoTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // The square's empty edge pulled into the card's padding, so the glyph lines up with
            // the text's right edge and the header is no taller than its title: the square still
            // takes the tap where it overhangs.
            .padding(.vertical, -Self.infoInset)
            .padding(.trailing, -Self.infoInset)
            .accessibilityLabel(Text("Progress.ActivityLevel.Info", bundle: .module))
            .accessibilityIdentifier(AccessibilityID.Progress.activityLevelInfo)
        }
    }

    /// "Your plan takes you to moderate activity", "Your plan keeps you at high activity", or
    /// "You're ahead of your plan". A sentence for each band, so every language can decline the
    /// band's name as its grammar needs.
    private var headline: Text {
        switch level.headline {
        case .takesYouTo(.veryHigh):
            Text("Progress.ActivityLevel.TakesYouTo.VeryHigh", bundle: .module)
        case .takesYouTo(.high):
            Text("Progress.ActivityLevel.TakesYouTo.High", bundle: .module)
        // Never lower: the plan leads to 8,000 a day at least, which is moderate activity.
        case .takesYouTo:
            Text("Progress.ActivityLevel.TakesYouTo.Moderate", bundle: .module)
        case .keepsYouAt(.veryHigh):
            Text("Progress.ActivityLevel.KeepsYouAt.VeryHigh", bundle: .module)
        case .keepsYouAt(.high):
            Text("Progress.ActivityLevel.KeepsYouAt.High", bundle: .module)
        // The reader's band is the plan's here, so moderate at least for the same reason.
        case .keepsYouAt:
            Text("Progress.ActivityLevel.KeepsYouAt.Moderate", bundle: .module)
        case .aheadOfYourPlan:
            Text("Progress.ActivityLevel.AheadOfYourPlan", bundle: .module)
        }
    }

    /// "Your last 30 days: 5,200 steps a day, light activity.", the number in the primary ink.
    private var recentLine: Text {
        let steps = Text(level.yourSteps, format: .number)
            .fontWeight(.semibold)
            .foregroundStyle(.primary)
        return switch level.yourBand {
        case .gettingStarted: Text("Progress.ActivityLevel.Recent.GettingStarted \(steps)", bundle: .module)
        case .light:          Text("Progress.ActivityLevel.Recent.Light \(steps)", bundle: .module)
        case .moderate:       Text("Progress.ActivityLevel.Recent.Moderate \(steps)", bundle: .module)
        case .high:           Text("Progress.ActivityLevel.Recent.High \(steps)", bundle: .module)
        case .veryHigh:       Text("Progress.ActivityLevel.Recent.VeryHigh \(steps)", bundle: .module)
        }
    }

    /// The info button's square, the least a control should take.
    static let infoTarget: CGFloat = 44
    /// About how wide `info.circle` draws at `.title3`.
    private static let infoGlyph: CGFloat = 22
    /// How far the square reaches past the glyph on each side.
    private static let infoInset = (infoTarget - infoGlyph) / 2
}

// MARK: - The scale

/// The scale: five equal segments, one a band, deepening from left to right, with the reader's
/// number pointed at from above and the plan's from below, each under or over its name.
///
/// **One element to VoiceOver**, which says in words where each marker points: "You: light
/// activity. Your plan: moderate activity." The positions within a band are only drawn.
struct ActivityLevelScale: View {

    let level: ProgressActivityLevel

    var body: some View {
        VStack(alignment: .leading, spacing: Self.rowSpacing) {
            ScaleMarkerLayout(point: level.yourPoint) {
                Text("Progress.ActivityLevel.Marker.You", bundle: .module)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            ScaleMarkerLayout(point: level.yourPoint) {
                ScalePointer(pointsDown: true)
                    .fill(.primary)
                    .frame(width: Self.pointerSize.width, height: Self.pointerSize.height)
            }
            segments
            ScaleMarkerLayout(point: level.planPoint) {
                ScalePointer(pointsDown: false)
                    .fill(.secondary)
                    .frame(width: Self.pointerSize.width, height: Self.pointerSize.height)
            }
            ScaleMarkerLayout(point: level.planPoint) {
                Text("Progress.ActivityLevel.Marker.Plan", bundle: .module)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Text(
                "Progress.ActivityLevel.Scale \(level.yourBand.name) \(level.planBand.name)",
                bundle: .module
            )
        )
    }

    /// The five bands' segments, the outer ends rounded and a small gap between each.
    private var segments: some View {
        HStack(spacing: Self.segmentSpacing) {
            ForEach(ProgressActivityLevel.Band.allCases) { band in
                segmentShape(band)
                    .fill(band.color)
                    .frame(height: Self.barHeight)
            }
        }
    }

    private func segmentShape(_ band: ProgressActivityLevel.Band) -> UnevenRoundedRectangle {
        let outer = Self.barHeight / 2
        let inner = Self.innerCornerRadius
        let isFirst = band == ProgressActivityLevel.Band.allCases.first
        let isLast = band == ProgressActivityLevel.Band.allCases.last
        return UnevenRoundedRectangle(
            topLeadingRadius: isFirst ? outer : inner,
            bottomLeadingRadius: isFirst ? outer : inner,
            bottomTrailingRadius: isLast ? outer : inner,
            topTrailingRadius: isLast ? outer : inner,
            style: .continuous
        )
    }

    static let barHeight: CGFloat = 10
    /// Read by `ScaleMarkerLayout` too, whose `Layout` methods are not on the main actor.
    nonisolated static let segmentSpacing: CGFloat = 3
    static let innerCornerRadius: CGFloat = 2
    static let rowSpacing: CGFloat = 2
    static let pointerSize = CGSize(width: 10, height: 6)
}

/// Lays out its one subview centred on a point of the scale, kept inside the scale's width: a
/// label near an end is held against it rather than hanging past the card's edge, and a pointer
/// at an end sits on the bar's rounded cap.
struct ScaleMarkerLayout: Layout {

    let point: ProgressActivityLevel.ScalePoint

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let size = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        let centre = bounds.minX + ProgressActivityLevel.offset(
            of: point,
            width: bounds.width,
            spacing: ActivityLevelScale.segmentSpacing
        )
        let x = max(bounds.minX, min(centre - size.width / 2, bounds.maxX - size.width))
        subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(size))
    }
}

/// A marker's pointer: a small triangle pointing at the bar - down from above it, or up from below.
struct ScalePointer: Shape {

    let pointsDown: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointsDown {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - The legend

/// Each band with its range: "● Light activity" over "5,000 to 7,499". On the card, in as many
/// columns as its width holds (two on a phone, all five across an iPad's column); on the info
/// sheet, one band a line.
///
/// **Each band is one element to VoiceOver**, its name then its range.
struct ActivityLevelLegend: View {

    enum Style {
        /// On the card: small type, in columns.
        case card
        /// On the info sheet: body type, one band a line.
        case sheet
    }

    let style: Style

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        switch style {
        case .card:
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                ForEach(ProgressActivityLevel.Band.allCases) { band in
                    ActivityLevelBandRow(band: band, style: style)
                }
            }
        case .sheet:
            VStack(alignment: .leading, spacing: 14) {
                ForEach(ProgressActivityLevel.Band.allCases) { band in
                    ActivityLevelBandRow(band: band, style: style)
                }
            }
        }
    }

    /// Columns at least wide enough for "Very high activity" at the card's type, so a phone takes
    /// two and an iPad's column all five; one column at the accessibility text sizes, where a
    /// band's name wraps before it fits beside another.
    private var columns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.flexible(), alignment: .topLeading)]
        }
        return [GridItem(.adaptive(minimum: 120), spacing: 12, alignment: .topLeading)]
    }
}

/// One band of the legend: its colour, its name, and its range under the name.
struct ActivityLevelBandRow: View {

    let band: ProgressActivityLevel.Band
    let style: ActivityLevelLegend.Style

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "circle.fill")
                .font(style == .card ? .caption2 : .footnote)
                .foregroundStyle(band.color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                band.name
                    .font(style == .card ? .footnote.weight(.medium) : .body.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                band.range
                    .font(style == .card ? .footnote : .subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension ProgressActivityLevel.Band {

    /// The band's colour on the scale and in the legend: `Progress.Band.1` to `Progress.Band.5`,
    /// one blue that deepens from the first band to the last, with a Light and a Dark variant each.
    /// Pale to deep in both appearances, the direction the activity calendar's shades run too.
    var color: Color {
        Color("Progress.Band.\(rawValue)", bundle: .module)
    }

    /// "Getting started", "Light activity": the band's name as a label, as the legend and the
    /// scale's words say it.
    var name: Text {
        switch self {
        case .gettingStarted: Text("Progress.ActivityLevel.Band.GettingStarted", bundle: .module)
        case .light:          Text("Progress.ActivityLevel.Band.Light", bundle: .module)
        case .moderate:       Text("Progress.ActivityLevel.Band.Moderate", bundle: .module)
        case .high:           Text("Progress.ActivityLevel.Band.High", bundle: .module)
        case .veryHigh:       Text("Progress.ActivityLevel.Band.VeryHigh", bundle: .module)
        }
    }

    /// "Under 5,000", "5,000 to 7,499", "12,500 and over", the numbers in the language's grouping.
    var range: Text {
        let lower = Text(lowerBound, format: .number)
        guard let upperBound else {
            return Text("Progress.ActivityLevel.Range.AndOver \(lower)", bundle: .module)
        }
        guard lowerBound > 0 else {
            // The first band's top, 4,999, said as the number it stops short of.
            return Text("Progress.ActivityLevel.Range.Under \(Text(upperBound + 1, format: .number))", bundle: .module)
        }
        return Text("Progress.ActivityLevel.Range.Between \(lower) \(Text(upperBound, format: .number))", bundle: .module)
    }
}

// MARK: - The info sheet

/// Activity level's info sheet: the bands and their ranges, what the scale's two markers point at,
/// the paper the ranges come from, and that the names are Pixfin's own.
///
/// **Store-less**, like the widget how-to Settings presents: a read-only leaf whose close button
/// dismisses it, and whose presentation the tab's state holds as a flag. Opening it is recorded on
/// the tab; nothing on it is tappable.
struct ActivityLevelInfoSheet: View {

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Progress.ActivityLevel.Sheet.Intro", bundle: .module)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)

                    ActivityLevelLegend(style: .sheet)

                    VStack(alignment: .leading, spacing: 14) {
                        markerRow(pointsDown: true, isPrimary: true) {
                            Text("Progress.ActivityLevel.Marker.You", bundle: .module)
                        } detail: {
                            Text("Progress.ActivityLevel.Sheet.You", bundle: .module)
                        }
                        markerRow(pointsDown: false, isPrimary: false) {
                            Text("Progress.ActivityLevel.Marker.Plan", bundle: .module)
                        } detail: {
                            Text(
                                "Progress.ActivityLevel.Sheet.Plan \(Text(WalkPlanProjection.targetSteps, format: .number))",
                                bundle: .module
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Progress.ActivityLevel.Sheet.Source", bundle: .module)
                        Text("Progress.ActivityLevel.Sheet.Names", bundle: .module)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(.background)
            .navigationTitle(Text("Progress.ActivityLevel.Sheet.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        dismiss()
                    }
                    .accessibilityIdentifier(AccessibilityID.Progress.activityLevelInfoClose)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// One of the scale's markers: its pointer, its name, and what it points at under the name.
    /// One element to VoiceOver, the name then what it points at.
    private func markerRow(
        pointsDown: Bool,
        isPrimary: Bool,
        name: () -> Text,
        detail: () -> Text
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            ScalePointer(pointsDown: pointsDown)
                .fill(isPrimary ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
                .frame(width: ActivityLevelScale.pointerSize.width, height: ActivityLevelScale.pointerSize.height)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                name()
                    .font(.body.weight(.semibold))
                detail()
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
