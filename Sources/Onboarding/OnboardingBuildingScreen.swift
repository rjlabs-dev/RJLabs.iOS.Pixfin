import Accessibility
import Diver
import Progression
import SharedUI
import SwiftUI

/// The tour's seventeenth page, after the reminders page, or the walk-time page when no
/// reminder was set: "Building Pip's plan", a percentage counting up over a bar, the line being
/// worked on under it, and a checklist whose rows tick in order. It moves on to the plan page by
/// itself, and draws neither the back arrow nor the progress bar, nor any control.
///
/// **Every line is something the app does on the way to the plan** (`OnboardingFeature.PlanLoader`),
/// and the first of them really runs while the page is up: the reader's week is read from Apple
/// Health here, and the last row waits for it. The reference app's loader said "Applying BMR
/// formula" and "Estimating your metabolic age"; this one says only what is true, and seeing it
/// worked out makes the plan on the next page worth more.
///
/// **It scrolls only when it must**, the Health page's rule: the title and a row carry a name of
/// up to 32 characters, which a larger text size can push past the page.
///
/// **One scroll view, never a `ViewThatFits` of the page and a scrolling copy**, which is how
/// the Health page does it. On 3.1.1 that pair crashed a reader's tour (Sentry PIXFIN-A):
/// SwiftUI measured the scrolling copy on a background thread while the bar was filling,
/// built the checklist's rows there, and Swift 6's main-actor check stopped the app. A single
/// scroll view whose content is at least the screen's height lays the page out once and
/// centres it the same way.
///
/// **The diving buddy keeps the reader company while the plan is built** (`OnboardingBuildingBuddy`):
/// it peeks in as the page arrives, at its bottom trailing corner, in the room under the checklist,
/// saying "Let's grow Pip together", and stays until the page moves on. It is an overlay, so nothing
/// on the page moves for it, and it waits on nothing: the page is ready, and moves on, exactly when
/// it would without it.
struct OnboardingBuildingScreen: View {

    /// Where the loader is: which rows tick, and how far the bar and the count have got.
    let loader: OnboardingFeature.PlanLoader
    /// The name the tour kept, or `nil` for the page's no-name copy.
    let name: String?
    /// The time the reminder the reminders page set fires at, which its row says. `nil` when
    /// none was set, and then the loader draws no reminder row.
    let reminderTime: Date?
    /// The whole screen's height, safe areas included, whose bottom edge the diving buddy is
    /// centred above. `nil` centres it above the page's own foot.
    let screenHeight: CGFloat?
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    /// The count's size: a number to glance at rather than read, but held to the reader's text
    /// size like everything else on the page.
    @ScaledMetric(relativeTo: .largeTitle) private var percentSize: CGFloat = 64
    /// The locale the page is drawn in, whose clock picks the reminder row's words
    /// (`PlanLoader.Row.text`).
    @Environment(\.locale) private var locale
    /// Where the checklist's foot is, down the page as it is drawn: the room under it is the room
    /// the diving buddy has.
    @State private var checklistBottom: CGFloat = .infinity
    /// The page's words and checklist, top to foot, without the room around them.
    @State private var contentHeight: CGFloat = 0
    /// The diving buddy's height at its natural size, which the page makes room for.
    @State private var buddyHeight: CGFloat = 0
    /// Where the page's foot is on the screen, which the screen's bottom edge is measured from.
    @State private var pageBottom: CGFloat = 0

    /// How far the screen runs on under the page's foot: the shell's empty bottom bar and the
    /// home indicator's safe area. The buddy is centred between the checklist and the screen's
    /// bottom edge, so this room is part of its own.
    private var bottomOverhang: CGFloat {
        guard let screenHeight, pageBottom > 0 else { return 0 }
        return max(0, screenHeight - pageBottom)
    }

    /// Spelled out because the private metric and environment above would otherwise make the
    /// memberwise initializer private, out of reach of the shell that builds this screen.
    init(
        loader: OnboardingFeature.PlanLoader,
        name: String?,
        reminderTime: Date?,
        screenHeight: CGFloat? = nil,
        focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    ) {
        self.loader = loader
        self.name = name
        self.reminderTime = reminderTime
        self.screenHeight = screenHeight
        self.focusedStep = focusedStep
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                // At least the screen's height, so the page's spacers centre it as they did
                // when it was drawn without a scroll view; taller only when the words need it.
                page
                    .padding(.bottom, Self.buddyLift(
                        pageHeight: proxy.size.height,
                        contentHeight: contentHeight,
                        buddyHeight: buddyHeight,
                        bottomOverhang: bottomOverhang
                    ))
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .coordinateSpace(.named(Self.coordinateSpace))
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { pageBottom = $0 }
            // Over the page rather than in it, so its arrival moves nothing. Drawn for the whole
            // build, from the page's arrival: it waits until the checklist is measured, and the
            // room under it known, before it peeks in.
            .overlay(alignment: .bottomTrailing) {
                OnboardingBuildingBuddy(
                    name: name,
                    room: CGSize(
                        width: proxy.size.width,
                        height: proxy.size.height - checklistBottom + bottomOverhang
                    ),
                    naturalHeight: $buddyHeight
                )
                // Its room runs on to the screen's bottom edge.
                .padding(.bottom, -bottomOverhang)
            }
        }
        // "Your plan is ready", once, when the last row ticks: the rows tick where VoiceOver's
        // focus is not, so without it a reader who cannot see them hears nothing between the
        // title and the plan. Then the diving buddy's line, queued behind it at a low priority so
        // it never cuts the ready announcement off, read once: the buddy itself is hidden from
        // VoiceOver while it runs.
        .onChange(of: loader.isFinished) { _, isFinished in
            guard isFinished else { return }
            AccessibilityNotification.Announcement(
                AttributedString(localized: "Onboarding.Building.Ready", bundle: .module)
            ).post()
            if let name {
                let line = String(DiverLine.growTogether(name: name).text(locale: locale).characters)
                var said = AttributedString(localized: "Onboarding.Building.Diver.Says \(line)", bundle: .module)
                said.accessibilitySpeechAnnouncementPriority = .low
                AccessibilityNotification.Announcement(said).post()
            }
        }
    }

    private var page: some View {
        VStack(spacing: Self.blockSpacing) {
            Spacer(minLength: 0)

            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }

            Spacer(minLength: 0)
        }
        // About a card's width on an iPad, where the page's width would stretch the bar and the
        // checklist into strips.
        .frame(maxWidth: Self.maxWidth)
        .frame(maxWidth: .infinity)
        // The last row ticking fills the bar's last stretch and counts the last few points in a
        // moment rather than over a row's length: it is the one change no row's clock sends
        // with an animation of its own, since the read can be what ticks it.
        .animation(.easeOut(duration: 0.3), value: loader.isFinished)
    }

    /// The count, the title, the bar and the checklist: what the page centres.
    private var content: some View {
        VStack(spacing: Self.blockSpacing) {
            VStack(spacing: 16) {
                OnboardingBuildingPercent(fraction: loader.fraction, size: percentSize)
                    .sceneOverlayForegroundStyle()
                    // The rows and the announcement say how far it has got in words; a number
                    // counting up under VoiceOver's finger would only interrupt them.
                    .accessibilityHidden(true)

                title
                    .font(.largeTitle.bold())
                    .sceneOverlayForegroundStyle()
                    .multilineTextAlignment(.center)
                    // The forward button's margin, as the Health page's title keeps: a long name
                    // would otherwise run the title edge to edge.
                    .padding(.horizontal, OnboardingPitchArt.Metrics.horizontalMargin)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .building)

                VStack(spacing: 12) {
                    OnboardingProgressBar(fraction: loader.fraction, height: Self.barHeight)
                    currentLine
                }
                .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
                // The row it names says the same, with whether it is done.
                .accessibilityHidden(true)
            }

            OnboardingBuildingChecklist(loader: loader, name: name, reminderTime: reminderTime)
                .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .named(Self.coordinateSpace)).maxY
                } action: { bottom in
                    checklistBottom = bottom
                }
        }
    }

    /// How far up the page's words go to make room for the diving buddy under the checklist, as
    /// room added at the page's foot. Centred, the page leaves `blockSpacing` plus half its spare
    /// room under the checklist, and the screen runs on `bottomOverhang` under the page; where that is less than the buddy needs at its natural size (a
    /// folded iPhone Duo's short outer screen, the smallest phones), the room comes from above
    /// the words instead, up to all of it, so the words never scroll for it. A page that already
    /// scrolls, or a buddy not yet measured, lifts nothing.
    ///
    /// Read from the words' own height and the buddy's, never from where the checklist ends up,
    /// so the lift never feeds back into itself.
    static func buddyLift(
        pageHeight: CGFloat,
        contentHeight: CGFloat,
        buddyHeight: CGFloat,
        bottomOverhang: CGFloat = 0
    ) -> CGFloat {
        guard contentHeight > 0, buddyHeight > 0 else { return 0 }
        let spare = pageHeight - contentHeight - 2 * blockSpacing
        guard spare > 0 else { return 0 }
        let needed = buddyHeight + 2 * OnboardingBuildingBuddy.gap
        // With a lift `p` the spacers share `spare - p`, so the room under the checklist, down
        // to the screen's edge, is `blockSpacing + (spare + p) / 2 + bottomOverhang`.
        let lift = 2 * (needed - blockSpacing - bottomOverhang) - spare
        return min(max(0, lift), spare)
    }

    /// Between the page's spacers, its two blocks and the checklist.
    static let blockSpacing: CGFloat = 28

    /// "Building Pip's plan", or "Building your plan" with no name. The name is the reader's own
    /// text, so it goes in as an argument, never as part of a key.
    private var title: Text {
        guard let name else { return Text("Onboarding.Building.Title.NoName", bundle: .module) }
        return Text("Onboarding.Building.Title \(name)", bundle: .module)
    }

    /// The row being worked on, with the catalog's own ellipsis - or the first, before the clock
    /// has started it - and "Your plan is ready" once every row has ticked. Two lines' room kept
    /// always, so the checklist under it never moves as the lines change length.
    private var currentLine: some View {
        Group {
            if let row = loader.currentRow {
                Text("Onboarding.Building.Line \(row.text(name: name, reminderTime: reminderTime, locale: locale))", bundle: .module)
            } else {
                Text("Onboarding.Building.Ready", bundle: .module)
            }
        }
        .font(.subheadline)
        .sceneOverlayForegroundStyle(secondary: true)
        .multilineTextAlignment(.center)
        .lineLimit(2, reservesSpace: true)
        .contentTransition(.opacity)
        // The line changes on the beat a row ticks, which carries the next row's slow, linear
        // fill; the line itself changes quickly.
        .animation(.easeInOut(duration: 0.2), value: loader.currentRow)
    }

    /// Thicker than the top band's hairline: the bar is what this page is about.
    static let barHeight: CGFloat = 8
    /// The widest the page's block is drawn, on an iPad.
    static let maxWidth: CGFloat = 460
    /// The page as drawn, which the checklist's foot is measured in. `nonisolated` because the
    /// geometry closure that reads it is not main-actor-bound; it is only a constant string.
    nonisolated private static let coordinateSpace = "onboarding.building"
}

/// The diving buddy on the building page: as the page arrives it peeks in at the page's bottom
/// trailing corner, waving, and says "Let's grow Pip together. I'll be here for every milestone."
/// It stays while the page is up, the whole build long.
///
/// **In the room under the checklist, and never over anything.** It is drawn at its natural size
/// where that room allows and smaller where it does not, down to `minimumScale` - the smallest
/// phones in English want about half - and below that not at all, rather than over the
/// checklist. A page that scrolls, at a large text size, has no room under the checklist, so it
/// draws no buddy.
///
/// **The entrance**: it rises a little into place as it fades in, then its line comes in a word at
/// a time. Under Reduce Motion it only fades in, its line drawn whole; in the snapshot suites, with
/// the creature scenes off, it is simply there.
///
/// **VoiceOver** hears its line once, announced after "Your plan is ready" by the page
/// (`OnboardingBuildingScreen`), so the buddy itself is hidden from VoiceOver while it runs.
///
/// No name kept, which the tour cannot reach, draws the diver waving without a line.
struct OnboardingBuildingBuddy: View {

    /// The name the tour kept, or `nil` for the diver alone.
    let name: String?
    /// The room the buddy has: the page's width, and the height under the checklist's foot.
    let room: CGSize
    /// The buddy's height at its natural size, at the width it is given, measured here and
    /// handed to the page so it can make room for it.
    @Binding var naturalHeight: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.pixfinCreatureScenesEnabled) private var scenesEnabled

    @State private var hasPeekedIn = false
    /// The buddy's height as drawn, its diver fitted to the room.
    @State private var shownHeight: CGFloat = 0

    /// Spelled out because the private state above would otherwise make the memberwise
    /// initializer private, out of reach of the page that builds the buddy.
    init(name: String?, room: CGSize, naturalHeight: Binding<CGFloat>) {
        self.name = name
        self.room = room
        self._naturalHeight = naturalHeight
    }

    var body: some View {
        let wanted = Self.diverWidth(forPageWidth: room.width)
        let diverWidth = Self.fittedDiverWidth(wanted: wanted, roomHeight: room.height)
        let width = Self.width(forPageWidth: room.width)
        let scale = Self.scale(naturalHeight: shownHeight, roomHeight: room.height)
        let inPlace = hasPeekedIn || !scenesEnabled
        buddy(diverWidth: diverWidth, reveals: scenesEnabled && !voiceOverEnabled)
            // The line keeps its width; only the diver gives up what it shrinks by.
            .frame(width: width - (wanted - diverWidth))
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
            // Measured at its natural size, the diver unfitted, for the page to make room for:
            // never from the fitted buddy, whose size follows the room the page leaves it.
            .background(alignment: .top) {
                buddy(diverWidth: wanted, reveals: false)
                    .frame(width: width)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { naturalHeight = $0 }
            }
            // Only where the line itself is taller than the room is the whole buddy shrunk.
            .scaleEffect(scale ?? 1, anchor: .trailing)
            .offset(y: inPlace || reduceMotion ? 0 : Self.peekDistance)
            .opacity(scale != nil && inPlace ? 1 : 0)
            // Lined up with the checklist above it: the waving hand's tip on the card's trailing
            // edge, the canvas's empty side past it running on into the margin.
            .padding(.trailing, Self.trailingPadding(diverWidth: diverWidth, scale: scale ?? 1))
            // Centred in the room between the checklist's foot and the page's.
            .frame(width: room.width, height: max(0, room.height), alignment: .trailing)
            .allowsHitTesting(false)
            .accessibilityHidden(voiceOverEnabled)
            .accessibilityIdentifier(AccessibilityID.Onboarding.buildingDiver)
            .task { await peekIn() }
    }

    @ViewBuilder
    private func buddy(diverWidth: CGFloat, reveals: Bool) -> some View {
        if let name {
            DiverWithLine(
                line: .growTogether(name: name),
                appearance: .default,
                pose: .wave,
                expression: .happy,
                reveals: reveals,
                diverWidth: diverWidth,
                revealDelay: Self.lineDelay
            )
        } else {
            DiverView(appearance: .default, pose: .wave, expression: .happy)
                .frame(width: diverWidth)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    /// A beat after the push lands, as the diving buddy's own page enters, so the rise is seen
    /// rather than lost in the slide and its size is measured before it moves.
    private func peekIn() async {
        guard scenesEnabled, !hasPeekedIn else { return }
        do {
            try await Task.sleep(for: Self.beat)
        } catch {
            return
        }
        withAnimation(reduceMotion
            ? .easeOut(duration: Self.fadeDuration)
            : .spring(duration: Self.peekDuration, bounce: 0.25)
        ) {
            hasPeekedIn = true
        }
    }

    // MARK: Metrics

    /// The buddy's width: the diver's canvas plus its line's share of a phone-sized block, never
    /// wider than the page less its margins.
    static func width(forPageWidth width: CGFloat) -> CGFloat {
        let room = max(0, width - 2 * OnboardingQuestionMetrics.horizontalMargin)
        let line = min(room, maxWidth) * (1 - diverShare)
        return min(room, line + diverWidth(forPageWidth: width))
    }

    /// The diver's canvas: its share of a phone-sized block, grown on an iPad by the diver's
    /// wide-page rule (`DiverSizing`). Where the room under the checklist is short (an iPad in
    /// landscape) the whole buddy shrinks to fit, as on a phone.
    static func diverWidth(forPageWidth width: CGFloat) -> CGFloat {
        let room = max(0, width - 2 * OnboardingQuestionMetrics.horizontalMargin)
        return DiverSizing.canvasWidth(phoneWidth: min(room, maxWidth) * diverShare, pageWidth: width)
    }

    /// The diver's canvas fitted to the room under the checklist, `gap` clear above and below:
    /// `wanted` where it fits, smaller where it does not, down to `minimumScale` of it. Only the
    /// diver shrinks, so its line keeps its type size - the size the checklist above is read at
    /// and more - where shrinking the whole buddy had drawn it smaller than the checklist's rows.
    static func fittedDiverWidth(wanted: CGFloat, roomHeight: CGFloat) -> CGFloat {
        let available = roomHeight - 2 * gap
        let fits = available / DiverPeek.canvasHeight(canvasWidth: 1)
        return max(wanted * minimumScale, min(wanted, fits))
    }

    /// The buddy's trailing padding in the page, which puts the tip of the diver's waving hand on
    /// the page's margin - the checklist's trailing edge on a phone or a folded iPhone Duo, where
    /// the card spans the page; on an iPad, where the card is a narrow column, it stays the
    /// corner's - less the canvas's empty room past the hand, shrunk with the buddy (it scales
    /// about its trailing edge).
    static func trailingPadding(diverWidth: CGFloat, scale: CGFloat) -> CGFloat {
        let pastHand = diverWidth - DiverReach.rightHand(canvasWidth: diverWidth, pose: .wave).x
        return OnboardingQuestionMetrics.horizontalMargin - max(0, pastHand) * scale
    }

    /// How much the buddy, its diver already fitted, is shrunk to fit under the checklist, `gap`
    /// clear above and below: 1 where it fits (nearly always, its diver fitted), less only where
    /// the line itself is taller than the room, and `nil` - not drawn - before it is measured, or
    /// where it would have to shrink below `minimumScale`.
    static func scale(naturalHeight: CGFloat, roomHeight: CGFloat) -> CGFloat? {
        guard naturalHeight > 0 else { return nil }
        let available = roomHeight - 2 * gap
        let scale = min(1, available / naturalHeight)
        return scale >= minimumScale ? scale : nil
    }

    /// The phone-sized block the line's width is taken from.
    static let maxWidth: CGFloat = 360
    /// The diver's share of that block; its line has the rest.
    static let diverShare: CGFloat = 0.34
    /// Kept clear at least between the checklist's foot and the buddy, and the buddy and the
    /// page's foot: it is centred between them.
    static let gap: CGFloat = 16
    /// The smallest the buddy is drawn: about half size, where a line still reads.
    static let minimumScale: CGFloat = 0.45
    /// How far below its place the buddy starts its peek.
    static let peekDistance: CGFloat = 48
    static let beat: Duration = OnboardingTypewriter.leadIn
    static let peekDuration = 0.6
    static let fadeDuration = 0.4
    /// How long after it appears the buddy's line starts: the beat, then the peek.
    static let lineDelay: Duration = beat + .seconds(peekDuration)
}

/// The count over the building page's bar: the bar's fill as a percentage, from 0 to 100.
///
/// **It counts with the bar rather than jumping to where the bar is going.** Each row sends the
/// bar on a slow, linear fill, and text cannot animate on its own, so this view is `Animatable`
/// over the same fraction: SwiftUI hands it every value in between, and the number is read off
/// that, the way the tank's steps bar counts its steps (`AnimatedStepsBarView`).
///
/// **Formatted through the environment's locale**, which spaces the percent sign where the
/// language does ("64 %" in French and German).
struct OnboardingBuildingPercent: View, Animatable {

    /// How far the bar has filled, `0...1`, fractional while it travels.
    var fraction: Double
    let size: CGFloat

    /// `nonisolated` because `Animatable` is not main-actor-bound and this view is. It only reads
    /// and writes a `Double`.
    nonisolated var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    var body: some View {
        Text(min(1, max(0, fraction)), format: .percent.precision(.fractionLength(0)))
            .font(.system(size: size, weight: .bold, design: .rounded))
            // Every digit the same width, so the number does not shiver as it counts.
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// The building page's checklist: a row for each thing the loader does, ticking in order.
///
/// **The tour's cards' glass**: the question rows' clear glass and thin stroke over the water,
/// as the how-it-helps and different pages' cards have.
///
/// **Read as a list**: each row is its own VoiceOver element, its words and whether it is done
/// read together, where the tour's other cards read as one.
struct OnboardingBuildingChecklist: View {

    let loader: OnboardingFeature.PlanLoader
    let name: String?
    let reminderTime: Date?

    /// The locale the rows are drawn in, whose clock picks the reminder row's words. Not
    /// `private`: a private stored property would make the memberwise initializer private too,
    /// out of reach of the page that builds the checklist.
    @Environment(\.locale) var locale

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(loader.rows.enumerated()), id: \.element) { index, row in
                OnboardingBuildingRow(
                    text: row.text(name: name, reminderTime: reminderTime, locale: locale),
                    progress: loader.progress(ofRowAt: index)
                )
                .accessibilityIdentifier(AccessibilityID.Onboarding.buildingRow(row.accessibilityName))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sceneOverlayForegroundStyle()
        .padding(16)
        .glassSurface(in: shape, clear: true)
        .overlay {
            shape.strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
        }
        .accessibilityElement(children: .contain)
    }
}

/// One row on the checklist: a mark - an empty circle, a spinner while the row is worked on, a
/// check once it is done - and what the row does.
///
/// **The marks are shapes, never colour alone**, the different page's rule: the check is in the
/// accent, but a reader who sees no colour still tells a check from a circle.
struct OnboardingBuildingRow: View {

    let text: Text
    let progress: OnboardingFeature.PlanLoader.RowProgress

    /// The marks' column, and the first line's height the mark is centred in, so a row of two
    /// lines keeps its mark beside the first. Scaled with the text beside them.
    @ScaledMetric(relativeTo: .body) private var markWidth: CGFloat = 22
    @ScaledMetric(relativeTo: .body) private var lineHeight: CGFloat = 22

    /// Spelled out because the private metrics above would otherwise make the memberwise
    /// initializer private, out of reach of the checklist.
    init(text: Text, progress: OnboardingFeature.PlanLoader.RowProgress) {
        self.text = text
        self.progress = progress
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            mark
                .frame(width: markWidth, height: lineHeight)
                .accessibilityHidden(true)

            text
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                // Rows the loader has not reached yet sit back; the rest read at full strength.
                .opacity(progress == .waiting ? 0.6 : 1)
        }
        // A tick lands quickly, whatever the fill it arrives with: the row's clock sends the next
        // row's slow, linear fill on the same beat.
        .animation(.snappy(duration: 0.25), value: progress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityValue(value)
    }

    @ViewBuilder
    private var mark: some View {
        switch progress {
        case .waiting:
            Image(systemName: "circle")
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
        case .working:
            ProgressView()
                .controlSize(.small)
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .transition(.scale.combined(with: .opacity))
        }
    }

    /// Whether the row is done, in words: VoiceOver hears the mark's meaning rather than its
    /// shape. Nothing for a row the loader has not reached.
    private var value: Text {
        switch progress {
        case .waiting: Text(verbatim: "")
        case .working: Text("Onboarding.Building.Row.InProgress", bundle: .module)
        case .done:    Text("Onboarding.Building.Row.Done", bundle: .module)
        }
    }
}

// MARK: - The loader

extension OnboardingFeature {

    /// The building page's loader: the rows it ticks, how far its clock has got, and how far
    /// the bar has filled.
    ///
    /// **Ten seconds, and the plan's read really runs in them.** The page opens with the
    /// reader's week being read from Apple Health (`loadPace`); a clock holds the bar at 0 for
    /// `startHold`, gives each row an equal share of `rowsMilliseconds` - a row begins on one beat
    /// and ticks on the next, when the row after it begins - then holds at 100% for
    /// `finishHold` before the plan page. **The last row waits for the read**: a clock through
    /// every row before the read has landed leaves the last one working, the bar a little short
    /// of full, until the read ticks it.
    ///
    /// **Here rather than in the view, because two things have to move together**, the rows and
    /// the bar, and the page has to move on by itself: the reducer runs the clock
    /// (`OnboardingFeature.runPlanLoader`), the rule page one kept while its betta grew on a
    /// bar: one clock for both halves. A beat either begins a row, sent with the row's slow,
    /// linear fill, or is the clock through the last row.
    ///
    /// **Its rows are decided as the page opens** (`rows(stepsReadable:reminderSet:)`), so a
    /// row never appears or goes while the clock counts through them.
    struct PlanLoader: Hashable, Sendable {

        /// One row on the checklist, each something the app does on the way to the plan, in the
        /// order they tick.
        enum Row: String, CaseIterable, Hashable, Sendable {
            /// "Reading your last 7 days from Apple Health": the plan's read of the week before
            /// today (`StepPace.window`), which runs while the page is up. Only with steps
            /// readable: a read with nothing readable asks Health nothing.
            case health
            /// "Finding your usual pace": the week's average (`StepPace.averageSteps`), or where
            /// the activity page's answer starts the plan when the week has too little to say.
            case pace
            /// "Setting today's step goal": the average plus a few minutes of walking
            /// (`DailyWalkGoal`), the plan the next page leads with.
            case goal
            /// "Scheduling your 12:30 reminder": the walk reminder the reminders page set, at its
            /// time. Only when it set one.
            case reminder
            /// "Getting Pip's tank ready": the plan projected onto the budget of the tank the
            /// purchase starts (`StepPace.daysToGrowUp`). The row the read is waited out on.
            case tank

            /// The row's name in its accessibility id (`onboarding.building.row.health`).
            var accessibilityName: String { rawValue }

            /// What the row says. The Health row says how many days are read, the reminder row
            /// the reminder's time in the reader's own clock, and the tank row the companion's
            /// name, or "your tank" with no name kept (`nil`). The name is the reader's own
            /// text, so it goes in as an argument, never as part of a key.
            ///
            /// **`locale` is the one the row is drawn in**, whose clock picks the reminder row's
            /// one-o'clock key when the reminder's hour reads 1, for the languages whose article
            /// before the time agrees with the hour: "de la 1:30", "dell’1:30", "da 1:30", where
            /// every other hour takes "de las", "delle", "das"
            /// (`OnboardingWalkTimeClock.showsOneOClock`).
            @MainActor func text(name: String?, reminderTime: Date?, locale: Locale) -> Text {
                switch self {
                case .health:
                    return Text("Onboarding.Building.Row.Health \(StepPace.windowDays)", bundle: .module)
                case .pace:
                    return Text("Onboarding.Building.Row.Pace", bundle: .module)
                case .goal:
                    return Text("Onboarding.Building.Row.Goal", bundle: .module)
                case .reminder:
                    // The row is drawn only after a reminder was set, so the time is always there;
                    // the walk-time page's lunch suggestion stands in only for a state the tour
                    // cannot reach, as on the reminders page.
                    let time = reminderTime ?? OnboardingWalkTimeClock.date(hour: 12, minute: 30)
                    if OnboardingWalkTimeClock.showsOneOClock(at: time, locale: locale) {
                        return Text("Onboarding.Building.Row.Reminder.OneOClock \(time, format: .dateTime.hour().minute())", bundle: .module)
                    }
                    return Text("Onboarding.Building.Row.Reminder \(time, format: .dateTime.hour().minute())", bundle: .module)
                case .tank:
                    guard let name else { return Text("Onboarding.Building.Row.Tank.NoName", bundle: .module) }
                    return Text("Onboarding.Building.Row.Tank \(name)", bundle: .module)
                }
            }
        }

        /// Where one row is.
        enum RowProgress: Hashable, Sendable {
            /// Not reached yet: an empty circle.
            case waiting
            /// Being worked on: a spinner, and its words on the line under the bar.
            case working
            /// Done: a check.
            case done
        }

        /// The rows this reader's loader ticks, in order.
        let rows: [Row]
        /// How many rows have begun. The one being worked on is the last begun and not ticked.
        private(set) var begun = 0
        /// How many rows have ticked: always the first `ticked`.
        private(set) var ticked = 0
        /// Whether the clock has spent the last row's time, which then waits on the read alone.
        private(set) var isClockThrough = false

        init(rows: [Row]) {
            self.rows = rows
        }

        /// The rows for this reader: the Health row only with steps readable, since with none
        /// nothing is read, and the reminder row only when the reminders page set a reminder.
        /// Every other row is on every loader.
        static func rows(stepsReadable: Bool, reminderSet: Bool) -> [Row] {
            Row.allCases.filter { row in
                switch row {
                case .health:             stepsReadable
                case .reminder:           reminderSet
                case .pace, .goal, .tank: true
                }
            }
        }

        /// Every row has ticked: the bar is full, and the page moves on after `finishHold`.
        var isFinished: Bool { ticked == rows.count }

        /// The row the line under the bar names: the one being worked on, or the first before
        /// the clock has begun it. `nil` once every row has ticked, when the line says the plan
        /// is ready.
        var currentRow: Row? {
            guard !isFinished else { return nil }
            return begun > ticked ? rows[begun - 1] : rows[ticked]
        }

        /// Where the row at `index` is.
        func progress(ofRowAt index: Int) -> RowProgress {
            if index < ticked { return .done }
            if index < begun { return .working }
            return .waiting
        }

        /// How far the bar has filled, `0...1`: nothing before the first row begins, each row's
        /// end as it is worked on, and a little short of full while the last row is worked on,
        /// the rest of it filling as that row ticks. So the count never reads 100% while a row
        /// is still waiting on the read.
        var fraction: Double {
            guard !isFinished else { return 1 }
            guard begun > 0, !rows.isEmpty else { return 0 }
            let count = Double(rows.count)
            let working = Double(begun - 1)
            let share = begun == rows.count ? Self.lastRowShare : 1
            return (working + share) / count
        }

        /// One beat of the clock: the row being worked on ticks and the next one begins, or,
        /// past the last row, the clock is through it, and the last row ticks if the read
        /// (`readLanded`) is in.
        mutating func advance(readLanded: Bool) {
            guard !isFinished else { return }
            guard begun == rows.count else {
                ticked = begun
                begun += 1
                return
            }
            isClockThrough = true
            if readLanded { ticked = rows.count }
        }

        /// The read has landed: the last row ticks if the clock is already through it, and
        /// otherwise the clock ticks it when it gets there.
        mutating func readLanded() {
            guard isClockThrough, !isFinished else { return }
            ticked = rows.count
        }

        /// How long the bar holds at 0 before the first row begins: the page's slide in, and a
        /// moment more, so the count is seen starting from nothing - a fill sent as a page
        /// arrives lands without animating, a lesson page one's growing betta taught.
        static let startHold: Duration = .milliseconds(400)

        /// The rows' time, shared out equally, so the loader takes the same ten seconds
        /// with three rows as with five. A multiple of 60, so three, four and five rows each
        /// get a whole number of milliseconds and add back up to it.
        static let rowsMilliseconds = 8_400

        /// How long each of `rowCount` rows is worked on.
        static func rowDuration(rowCount: Int) -> Duration {
            .milliseconds(rowsMilliseconds / max(1, rowCount))
        }

        /// The fill across one row: linear, so the bar climbs at one steady pace.
        static func rowAnimation(rowCount: Int) -> Animation {
            .linear(duration: Double(rowsMilliseconds / max(1, rowCount)) / 1_000)
        }

        /// How long the page holds at 100% before the plan page: long enough to see every row
        /// ticked, and for VoiceOver to say the plan is ready before its focus moves on. With
        /// `startHold` and `rowsMilliseconds`, ten seconds in all.
        static let finishHold: Duration = .milliseconds(1_200)

        /// How much of the last row's share of the bar fills while it is worked on. The rest
        /// fills as it ticks, which the read may hold up.
        static let lastRowShare = 0.85
    }
}
