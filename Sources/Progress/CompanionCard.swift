import Models
import SharedUI
import SwiftUI

/// "Your companion": the running tank's creature at every stage its walking has bought, and the day
/// it got there - the reference's Progress Photos card, with the pictures the tank already has.
///
///     Your companion
///     Sunny
///     Clownfish · Sub-adult
///      (●)─────(●)─────(●)─────(◉)- - -(○)
///     May 11  May 13  May 16  May 18  Tomorrow
///
/// **Nothing to upload.** The reference asks for a photo to track progress by; the creature is the
/// progress, so its ladder is the photographs. A stage reached is drawn in colour, in the colour
/// morph the creature wears, with the day it got there under it; today's stage is ringed; the next
/// is faded, with the day walking the plan reaches it when today's walk can name one - the tank's
/// own "by Thursday"; the rest are faded with nothing under them. The line the stages sit on is in
/// the tint as far as the creature has come.
///
/// **A ladder too long for the width scrolls sideways**, opening on today's stage. Seven stages - the
/// snowflake moray, the giant salamander - outrun the narrowest phone; everything shorter spreads
/// across the card.
///
/// **Not tappable.** The tank is one tab away, and this is a record of it rather than a way into it.
///
/// **The name is the reader's own text**, so nothing after it may agree with it: "Sunny grew up in 6
/// days" is said with a verb every language can put after any name.
struct CompanionCard: View {

    let companion: ProgressCompanion
    /// What the card draws, by steps access and the tank's days: the Connect prompt, the ladder
    /// waiting on its days, or the ladder.
    let content: ProgressFeature.PlanCards
    let onConnectHealth: () -> Void

    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            switch content {
            case .connectPrompt:
                ConnectAppleHealthPrompt(onConnect: onConnectHealth)
            case .waiting:
                // The ladder laid out as it will be, the creature at today's stage, while the tank's
                // days or today's walk are on their way: dimmed, and with no day under any stage, since
                // neither the days reached nor the next stage's can be told yet.
                ladder(showsDays: false)
                    .opacity(0.4)
                    .accessibilityHidden(true)
                    .overlay { ProgressView() }
            case .plan:
                ladder(showsDays: true)
                if let days = companion.daysToGrowUp {
                    grewUp(days)
                }
            }
        }
        .statCardSurface()
        // A container, so VoiceOver reads the title, the creature, and then each stage in turn,
        // and so the card's own id stays on the card: where it sits is what the App Store capture
        // records to lift it out of the tab.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Progress.companionCard)
    }

    // MARK: The creature

    /// The card's small title, the creature's name large under it - the reference's Current Weight,
    /// the way Your plan draws its number - and its species and today's stage under that.
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Progress.Companion.Title", bundle: .module)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            nameText
                .font(.title2.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(AccessibilityID.Progress.companion)
            Text(
                "Progress.Companion.SpeciesStage \(companion.species.displayNameText) \(stageName(companion.currentStage))",
                bundle: .module
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The name the reader gave the creature, drawn as they typed it. A tank always carries one; the
    /// species' own name stands in for the blank a hand-edited file could leave.
    private var nameText: Text {
        companion.name.isEmpty ? companion.species.displayNameText : Text(verbatim: companion.name)
    }

    /// "Sunny grew up in 6 days.", the completed tank's own count of days.
    private func grewUp(_ days: Int) -> some View {
        Text(
            "Progress.Companion.GrewUp \(nameText) \(Text("Progress.Companion.GrewUp.Days \(days)", bundle: .module))",
            bundle: .module
        )
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The ladder

    /// Every stage in a row, spread across the card while each gets a readable width, and scrolling
    /// sideways once the ladder is too long for that, opened on today's stage.
    ///
    /// `ViewThatFits` takes the row whose ideal width fits, and a spread column's ideal width is its
    /// minimum: a long caption under one stage must not push the whole ladder into scrolling, so the
    /// captions wrap inside their column instead of widening it.
    private func ladder(showsDays: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            ladderRow(columnWidth: nil, showsDays: showsDays)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    ladderRow(columnWidth: Self.scrollingColumnWidth, showsDays: showsDays)
                }
                .scrollIndicators(.hidden)
                .onAppear { proxy.scrollTo(companion.currentIndex, anchor: .center) }
            }
        }
    }

    /// The stages side by side: spread evenly (`columnWidth` `nil`) or each at a fixed width.
    private func ladderRow(columnWidth: CGFloat?, showsDays: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(companion.stages) { stage in
                column(stage, showsDays: showsDays)
                    .frame(
                        minWidth: columnWidth ?? Self.minimumColumnWidth,
                        idealWidth: columnWidth ?? Self.minimumColumnWidth,
                        maxWidth: columnWidth ?? .infinity,
                        alignment: .top
                    )
                    .background(alignment: .top) { connector(stage) }
                    .id(stage.index)
            }
        }
    }

    /// A stage's disc over its caption, one element to VoiceOver, which says in words what the two
    /// show. Without its days the caption is a blank line, so the card keeps its height when they
    /// land.
    private func column(_ stage: ProgressCompanion.Stage, showsDays: Bool) -> some View {
        VStack(spacing: 6) {
            disc(stage)
            Group {
                if showsDays {
                    caption(stage)
                } else {
                    Text(verbatim: " ")
                }
            }
            .font(stage.isCurrent ? Font.caption2.weight(.semibold) : Font.caption2)
            .foregroundStyle(stage.isCurrent ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
            .multilineTextAlignment(.center)
            // Wrapped before it is shrunk. Three lines, because the longest caption needs them:
            // Portuguese "Até segunda-feira" is twice a six-stage column's width, and at two lines
            // it would be cut short even at the smallest scale.
            .lineLimit(3)
            .minimumScaleFactor(0.8)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(stage))
    }

    /// The stage's sprite in a disc: in colour once reached, faded until then, and ringed in the tint
    /// for today's stage.
    private func disc(_ stage: ProgressCompanion.Stage) -> some View {
        sprite(stage.stage)
            .padding(Self.discInset)
            .frame(width: Self.discDiameter, height: Self.discDiameter)
            .opacity(stage.isReached ? 1 : Self.fadedOpacity)
            // Opaque, so the line the discs sit on passes behind each one rather than through it.
            .background { Circle().fill(Color(uiColor: .secondarySystemBackground)) }
            .overlay {
                if stage.isCurrent {
                    Circle().strokeBorder(Color.accentColor, lineWidth: Self.ringWidth)
                }
            }
    }

    /// The stage's sprite in the creature's own colour morph - the canonical art where it wears none,
    /// or where a morph's art has not shipped - and the species' symbol where no art resolves at all.
    private func sprite(_ stage: GrowthStage) -> some View {
        Group {
            if let art = companion.species.image(.stage(stage), variant: companion.variantID) {
                art.resizable().scaledToFit()
            } else {
                Image(systemName: companion.species.symbolPlaceholder)
                    .font(.system(size: 18, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityHidden(true)
    }

    /// Under a stage: the day it was reached, the day walking the plan reaches the next, or nothing.
    @ViewBuilder
    private func caption(_ stage: ProgressCompanion.Stage) -> some View {
        switch stage.status {
        case let .reached(day?):
            Text(start(of: day), format: .dateTime.month(.abbreviated).day())
        case let .next(days?):
            when(days)
        case .reached(nil), .next(nil), .later:
            EmptyView()
        }
    }

    /// The line the discs sit on, drawn behind each column as a half on either side of its disc, so
    /// the halves of neighbouring columns meet and nothing runs past either end. In the tint as far
    /// as the creature has come, and faint beyond it.
    private func connector(_ stage: ProgressCompanion.Stage) -> some View {
        let isFirst = stage.index == 0
        let isLast = stage.index == companion.stages.count - 1
        let nextIsReached = companion.stages.indices.contains(stage.index + 1)
            && companion.stages[stage.index + 1].isReached
        return HStack(spacing: 0) {
            Rectangle().fill(isFirst ? Color.clear : lineColor(reached: stage.isReached))
            Rectangle().fill(isLast ? Color.clear : lineColor(reached: nextIsReached))
        }
        .frame(height: Self.lineWidth)
        .padding(.top, (Self.discDiameter - Self.lineWidth) / 2)
        .accessibilityHidden(true)
    }

    private func lineColor(reached: Bool) -> Color {
        reached ? Color.accentColor : Color(uiColor: .systemFill)
    }

    // MARK: Words

    /// "Today", "Tomorrow" or "By Thursday": when walking the plan reaches the next stage. A caption
    /// under a sprite, where the tank's line under its bar says the same inside a sentence ("... by
    /// Thursday"), so each language has the phrase in the form a label takes.
    private func when(_ days: Int) -> Text {
        switch days {
        case ...0:
            return Text("Progress.Companion.Next.Today", bundle: .module)
        case 1:
            return Text("Progress.Companion.Next.Tomorrow", bundle: .module)
        default:
            let today = start(of: companion.today)
            let day = counting.date(byAdding: .day, value: days, to: today) ?? today
            return Text("Progress.Companion.Next.Weekday \(day, format: .dateTime.weekday(.wide))", bundle: .module)
        }
    }

    /// A stage as VoiceOver reads it: "Hatchling, reached May 11", "Sub-adult, current stage, reached
    /// May 18", "Mature, next stage, tomorrow", "Adult, still to come".
    private func spoken(_ stage: ProgressCompanion.Stage) -> Text {
        let name = stageName(stage.stage)
        switch stage.status {
        case let .reached(day?):
            let reachedOn = Text(start(of: day), format: .dateTime.month(.wide).day())
            return stage.isCurrent
                ? Text("Progress.Companion.Stage.Current \(name) \(reachedOn)", bundle: .module)
                : Text("Progress.Companion.Stage.Reached \(name) \(reachedOn)", bundle: .module)
        case .reached(nil):
            return name
        case let .next(days?):
            return Text("Progress.Companion.Stage.NextBy \(name) \(when(days))", bundle: .module)
        case .next(nil):
            return Text("Progress.Companion.Stage.Next \(name)", bundle: .module)
        case .later:
            return Text("Progress.Companion.Stage.Later \(name)", bundle: .module)
        }
    }

    /// A growth stage's name, from the catalog every screen that names one reads.
    private func stageName(_ stage: GrowthStage) -> Text {
        Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI)
    }

    /// The start of `day` in the environment's calendar and time zone.
    private func start(of day: DayKey) -> Date {
        day.start(in: counting) ?? Date()
    }

    /// The calendar the days are read in, with the environment's time zone.
    private var counting: Calendar {
        var counting = calendar
        counting.timeZone = timeZone
        return counting
    }

    // MARK: Metrics

    /// Big enough for a stage's form to read, small enough that six stages share the narrowest
    /// phone's card.
    static let discDiameter: CGFloat = 44
    static let discInset: CGFloat = 5
    static let ringWidth: CGFloat = 2.5
    static let lineWidth: CGFloat = 2
    /// A stage still to come: there to be seen, plainly not reached.
    static let fadedOpacity: Double = 0.3
    /// The narrowest a spread column gets before the ladder scrolls instead: six stages fit a 375 pt
    /// phone's card, seven do not.
    static let minimumColumnWidth: CGFloat = 48
    /// A column's width once the ladder scrolls, which gives a caption room to breathe.
    static let scrollingColumnWidth: CGFloat = 64
}
