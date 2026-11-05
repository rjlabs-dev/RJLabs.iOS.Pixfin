import Analytics
import SharedUI
import SwiftUI

// MARK: - A question

/// Whether a question takes one answer or several.
enum OnboardingQuestionMode: Hashable, Sendable {
    /// One answer. Tapping a row selects it, and the row's mark is a filled circle.
    case single
    /// Several. Tapping a row toggles it, and the row's mark is a check.
    case multiple
}

/// A question the tour asks: one page, and its options, which are the cases of the
/// conforming enum in the order the page lists them.
///
/// **A new question is an enum and its strings, not a new view.** Every question page
/// draws `OnboardingQuestionScreen`, keeps its answer in an `OnboardingSelection` and
/// reports it through `OnboardingFeature.questionAnswered`, and all three read what they
/// need from here. The answer enums themselves live in `Models`, on `OnboardingProfile`,
/// where the answers are stored; a page conforms its enum to this.
protocol OnboardingQuestion: CaseIterable, Hashable, Sendable where AllCases: RandomAccessCollection {

    /// The page that asks it, snake_case (`other_apps`): the `question` its answer is
    /// reported under, and, hyphenated, the page segment of every row's accessibility id.
    static var questionID: String { get }

    /// One answer or several.
    static var mode: OnboardingQuestionMode { get }

    /// Whether the chosen options may ride analytics. `false` for anything about the
    /// reader's body - their goals, their activity level - which stays on the device, so
    /// the page reports only that it was answered.
    static var answersLeaveTheDevice: Bool { get }

    /// The option's id, snake_case (`on_feet`): its analytics `answer`, and, hyphenated,
    /// the last segment of its row's accessibility id. An enum from `OnboardingProfile`
    /// gets its raw value.
    var optionID: String { get }

    /// The SF Symbol leading the option's row.
    var symbol: String { get }

    /// The option's label.
    @MainActor var label: Text { get }

    /// A line under the label, on the pages whose options have one. `nil` by default.
    @MainActor var caption: Text? { get }

    /// Whether the option stands only on its own, on a page that takes several answers:
    /// ticking it clears the others, and ticking another clears it. `false` by default. The
    /// placement page's "Just in the app" is one, since it contradicts every other row.
    var isExclusive: Bool { get }
}

extension OnboardingQuestion {

    @MainActor var caption: Text? { nil }

    var isExclusive: Bool { false }

    /// The option's row: `onboarding.<page>.option.<option>`, both names hyphenated.
    var accessibilityID: String {
        AccessibilityID.Onboarding.option(page: Self.questionID.kebabCased, option: optionID.kebabCased)
    }
}

extension OnboardingQuestion where Self: RawRepresentable, RawValue == String {

    var optionID: String { rawValue }
}

extension String {

    /// snake_case to kebab-case: an onboarding page's analytics name (`health_kit`) to its
    /// accessibility name (`health-kit`), and an option's the same way.
    var kebabCased: String {
        replacingOccurrences(of: "_", with: "-")
    }
}

// MARK: - The answer

/// A question page's answer while the page is up: the options the reader has ticked.
///
/// **The tap rules live here, once.** Tapping a single-choice row selects it, replacing
/// whatever was chosen; tapping a multiple-choice row toggles it, and an exclusive one
/// (`OnboardingQuestion.isExclusive`) stands alone when ticked. The page is answered once
/// anything is chosen, which is when the shell enables its Continue.
struct OnboardingSelection<Question: OnboardingQuestion>: Hashable, Sendable {

    private(set) var chosen: Set<Question>

    init() {
        chosen = []
    }

    /// Seeded with an earlier answer, so a page the reader comes back to shows what they
    /// chose on it.
    init(_ chosen: Set<Question>) {
        self.chosen = chosen
    }

    /// Seeded with an earlier answer on a page that takes one, which the profile stores as
    /// an optional; nothing chosen for `nil`.
    init(_ option: Question?) {
        self.chosen = option.map { [$0] } ?? []
    }

    /// Whether the page has an answer, which is what enables its Continue.
    var isAnswered: Bool {
        !chosen.isEmpty
    }

    /// The answer on a page that takes one - what its Continue writes to the profile - or
    /// `nil` before the reader has chosen. Always `nil` on a page that takes several, which
    /// has no one answer: read `chosen` there.
    var chosenOption: Question? {
        guard Question.mode == .single else { return nil }
        return chosen.first
    }

    func contains(_ option: Question) -> Bool {
        chosen.contains(option)
    }

    /// The chosen options in the order the page lists them: the order an answer is
    /// reported in, so the same answer always reads the same.
    var ordered: [Question] {
        Question.allCases.filter(chosen.contains)
    }

    /// The answer with only the options a page offers: what a page drawing fewer rows than
    /// its question has shows ticked, and what its Continue keeps - so a row it is not
    /// drawing can neither enable Continue nor be kept by it.
    func restricted(to options: [Question]) -> OnboardingSelection {
        OnboardingSelection(chosen.intersection(options))
    }

    mutating func tap(_ option: Question) {
        switch Question.mode {
        case .single:
            chosen = [option]
        case .multiple:
            if chosen.contains(option) {
                chosen.remove(option)
            } else if option.isExclusive {
                chosen = [option]
            } else {
                chosen = chosen.filter { !$0.isExclusive }
                chosen.insert(option)
            }
        }
    }
}

// MARK: - Reporting it

extension OnboardingFeature {

    /// `onboarding_question_answered`, for a question page's Continue, built the same way
    /// for every question.
    ///
    /// `question` always. `answer` only where the page's answers may leave the device: the
    /// chosen option's id, or on a multiple-choice page the ids in the page's own order
    /// joined by `,`, so one answer always reads the same however it was ticked. A page
    /// whose answers stay on the device still reports that it was answered, so its
    /// drop-off can be read, and nothing else.
    ///
    /// **No count of the answers, on any page.** It rode here as `answer_count` until it
    /// was seen to give away what it was meant to hide: on the goal page a count of six is
    /// every goal, a weight goal included, and a count of five puts one in five of the six
    /// sets it could be. Where the answers do leave, the count is the ids counted.
    static func questionAnswered<Question: OnboardingQuestion>(
        _ selection: OnboardingSelection<Question>,
        state: State
    ) -> AnalyticsCommand {
        var properties: [AnalyticsParameterId: AnalyticsValue] = [
            .question: .string(Question.questionID),
        ]
        if Question.answersLeaveTheDevice {
            properties[.answer] = .string(selection.ordered.map(\.optionID).joined(separator: ","))
        }
        return event(.onboardingQuestionAnswered, state: state, properties)
    }
}

// MARK: - The page

/// The one layout every question page shares, after the reference app's: the title at
/// the top leading edge, a line under it, and the option rows below, centred in the room
/// the page has left and scrolling when it has none.
///
/// **The title is in the content, not the navigation bar.** A large navigation title does
/// not take the over-water colour, so it would stay black over dark water.
///
/// **The page's Continue is the shell's**, in the pinned bar below the page
/// (`AccessibilityID.Onboarding.continueButton`), disabled until the answer is in. So is
/// its root id, which the shell puts on every page.
///
/// **A row can carry a control in its caption's place** (`detail`): the walk-time page's
/// time picker, on its chosen row. Every other page draws none, and builds its screen
/// without saying so.
struct OnboardingQuestionScreen<Question: OnboardingQuestion, Detail: View>: View {

    let title: Text
    let subtitle: Text?
    let selection: OnboardingSelection<Question>
    /// The page, for the title's VoiceOver focus on arrival.
    let step: OnboardingFeature.Step
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    /// The control a row draws in its caption's place, or `nil` for its caption
    /// (`OnboardingQuestionRow.detail`).
    let detail: (Question) -> Detail?
    let onTap: (Question) -> Void

    init(
        title: Text,
        subtitle: Text? = nil,
        selection: OnboardingSelection<Question>,
        step: OnboardingFeature.Step,
        focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding,
        detail: @escaping (Question) -> Detail?,
        onTap: @escaping (Question) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.selection = selection
        self.step = step
        self.focusedStep = focusedStep
        self.detail = detail
        self.onTap = onTap
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    OnboardingPageHeader(title: title, subtitle: subtitle, step: step, focusedStep: focusedStep)
                    Spacer(minLength: OnboardingQuestionMetrics.headerGap)
                    OnboardingQuestionRows(
                        options: Array(Question.allCases),
                        selection: selection,
                        detail: detail,
                        onTap: onTap
                    )
                    Spacer(minLength: OnboardingQuestionMetrics.bottomGap)
                }
                .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
                .padding(.top, OnboardingQuestionMetrics.topPadding)
                // At least as tall as the page, so the two spacers share out the room left
                // under the title and the rows sit in the middle of it.
                .frame(minHeight: viewport.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            // A page of six rows under a two-line title is taller than a phone short of the
            // 6.9-inch ones leaves it. On a 6.1- or 6.3-inch phone the last row peeks above
            // the pinned bar, which says there is more; on a 5.4-inch phone or an SE it sits
            // wholly below the bar, and this is the only thing that says so. A page that fits
            // has no indicator to flash.
            .scrollIndicatorsFlash(onAppear: true)
        }
    }
}

extension OnboardingQuestionScreen where Detail == EmptyView {

    /// A question page whose rows all draw their captions: every page but the walk-time page.
    init(
        title: Text,
        subtitle: Text? = nil,
        selection: OnboardingSelection<Question>,
        step: OnboardingFeature.Step,
        focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding,
        onTap: @escaping (Question) -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            selection: selection,
            step: step,
            focusedStep: focusedStep,
            detail: { _ in nil },
            onTap: onTap
        )
    }
}

/// A question's rows, stacked: `OnboardingQuestionScreen`'s, and the placement page's under
/// its picture. Each row carries its option's id and plays the selection haptic.
///
/// **`options` rather than every case**, because the placement page draws fewer rows than
/// its question has: no Apple Watch without a watch paired.
struct OnboardingQuestionRows<Question: OnboardingQuestion, Detail: View>: View {

    let options: [Question]
    let selection: OnboardingSelection<Question>
    /// The control a row draws in its caption's place, or `nil` for its caption
    /// (`OnboardingQuestionRow.detail`).
    let detail: (Question) -> Detail?
    let onTap: (Question) -> Void

    /// Counts taps, so every tap plays the selection haptic - a second tap on the chosen
    /// row of a single-choice page included, which leaves the answer as it was and so could
    /// not trigger it.
    @State private var taps = 0

    /// Spelled out because the private state above would otherwise make the memberwise
    /// initializer private, out of reach of the pages.
    init(
        options: [Question],
        selection: OnboardingSelection<Question>,
        detail: @escaping (Question) -> Detail?,
        onTap: @escaping (Question) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.detail = detail
        self.onTap = onTap
    }

    var body: some View {
        VStack(spacing: OnboardingQuestionMetrics.rowSpacing) {
            ForEach(options, id: \.self) { option in
                // The id goes on the row's button rather than on the row, since a row carrying
                // a detail is the button and the detail's own control, and an id put on the
                // pair would be handed down to the control and replace its own.
                OnboardingQuestionRow(
                    symbol: option.symbol,
                    label: option.label,
                    caption: option.caption,
                    mode: Question.mode,
                    isSelected: selection.contains(option),
                    accessibilityID: option.accessibilityID,
                    detail: detail(option),
                    action: {
                        taps += 1
                        onTap(option)
                    }
                )
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
    }
}

extension OnboardingQuestionRows where Detail == EmptyView {

    /// Rows that all draw their captions: every page's but the walk-time page's.
    init(options: [Question], selection: OnboardingSelection<Question>, onTap: @escaping (Question) -> Void) {
        self.init(options: options, selection: selection, detail: { _ in nil }, onTap: onTap)
    }
}

/// The title and the line under it at the top of a page that takes an answer: a question
/// page, and the companion and naming pages, which lay themselves out the same way with a
/// row of tanks, or a tank and a name field, where the options go.
///
/// **The title is a header, and takes VoiceOver focus when its page arrives**, so a move
/// announces the new page instead of leaving focus behind on the old one.
///
/// **It can draw its words only as far as they have typed in**, for a page that types them
/// (`OnboardingTypedPageHeader`); every other page's are drawn whole, through no renderer at all.
struct OnboardingPageHeader: View {

    let title: Text
    let subtitle: Text?
    /// The page, for the title's VoiceOver focus on arrival.
    let step: OnboardingFeature.Step
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    /// For a line that tells a sighted reader to tap, which is the wrong instruction for
    /// someone who double-taps: the control it points at tells VoiceOver how to use it.
    var hidesSubtitleFromVoiceOver = false
    /// The line under the title's text style: `.body`, but on the companion page, which sets it a
    /// size up.
    var subtitleFont: Font = .body
    /// How far the words have typed in on a page that types them, or `nil` to draw them whole.
    var typing: Typing? = nil

    /// How much of the title and the line under it to draw: the characters typed of each, of
    /// how many each has.
    struct Typing: Equatable {
        let typed: OnboardingTypewriter.Typed
        let titleCount: Int
        let subtitleCount: Int
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            title
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .fixedSize(horizontal: false, vertical: true)
                .onboardingTyped(typing.map { OnboardingTypedTextRenderer(typed: $0.typed.title, count: $0.titleCount) })
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: step)

            if let subtitle {
                subtitle
                    .font(subtitleFont)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .fixedSize(horizontal: false, vertical: true)
                    .onboardingTyped(typing.map {
                        OnboardingTypedTextRenderer(typed: $0.typed.subtitle, count: $0.subtitleCount)
                    })
                    .accessibilityHidden(hidesSubtitleFromVoiceOver)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The question page's spacing, which the companion and naming pages share. Outside
/// `OnboardingQuestionScreen` because that screen is generic, and a type nested in a
/// generic type cannot hold stored statics.
enum OnboardingQuestionMetrics {
    static let horizontalMargin: CGFloat = 24
    /// Under the shell's top band, which already keeps the chrome clear.
    static let topPadding: CGFloat = 8
    /// The least room between the title and the rows.
    static let headerGap: CGFloat = 32
    /// The least room between the rows and the pinned bar.
    static let bottomGap: CGFloat = 24
    static let rowSpacing: CGFloat = 12
}

/// One option on a question page: the new-tank flow's glass row over water, with a symbol
/// in a circle, a label, an optional caption, and a mark saying whether it is chosen.
///
/// **Chosen is a trait as well as a mark.** The mark is decorative to VoiceOver, which
/// hears the row's `.isSelected` trait instead, so it says "selected" rather than reading
/// the glyph out as "circle".
///
/// **A row can draw a control in its caption's place** (`detail`): the walk-time page's time
/// picker, on its chosen row, in the place where the row showed the time before it was chosen.
/// The control cannot sit inside the row's button, which would take its taps and fold it into
/// the row's one VoiceOver element, so the button lays out a hidden copy of it where the
/// caption goes - the copy's size is the room the row keeps - and the control itself is drawn
/// over that copy, outside the button, where it takes its own taps and is read on its own. A
/// row without one lays out exactly as it did before rows could carry one.
struct OnboardingQuestionRow<Detail: View>: View {

    let symbol: String
    let label: Text
    let caption: Text?
    let mode: OnboardingQuestionMode
    let isSelected: Bool
    /// On the row's button itself, never on the row: a row carrying a detail is two elements,
    /// and an id put on both would replace the detail's own.
    let accessibilityID: String
    /// The control drawn in the caption's place, or `nil` for the caption.
    let detail: Detail?
    let action: () -> Void

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.title3)
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: 44, height: 44)
                    // A faint disc of the row's own ink, so it reads on the bright scenes
                    // and the dark ones alike.
                    .background(Circle().fill(.quaternary))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    label
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail {
                        // The detail's room, kept by a hidden copy of it: the copy is laid
                        // out, never drawn, tapped or read. The detail itself is drawn over it
                        // (below).
                        detail
                            .fixedSize()
                            .hidden()
                            .accessibilityHidden(true)
                            .anchorPreference(key: OnboardingQuestionRowDetailSlot.self, value: .bounds) { $0 }
                    } else if let caption {
                        caption
                            .font(.subheadline)
                            .sceneOverlayForegroundStyle(secondary: true)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                mark
                    .accessibilityHidden(true)
            }
            .sceneOverlayForegroundStyle()
            .padding(16)
            // Clear glass over the water, the new-tank flow's rows' own; the stroke below
            // marks the chosen row.
            .glassSurface(in: shape, interactive: true, clear: true)
            .overlay {
                shape.strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: isSelected ? 2 : 0.5)
            }
            // The glass fill takes no taps of its own, so the whole row is made the target.
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(accessibilityID)
        // The detail, over the room its copy keeps. Above the button, so a tap on it is the
        // detail's, and a tap anywhere else on the row still the button's: the reader outside
        // the detail has nothing of its own to take a tap.
        .overlayPreferenceValue(OnboardingQuestionRowDetailSlot.self) { slot in
            if let detail, let slot {
                GeometryReader { row in
                    let frame = row[slot]
                    detail
                        .fixedSize()
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                }
            }
        }
    }

    @ViewBuilder
    private var mark: some View {
        let symbol = OnboardingQuestionRowMark.symbol(mode: mode, isSelected: isSelected)
        if isSelected {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
        } else {
            Image(systemName: symbol)
                .font(.title2)
                .sceneOverlayForegroundStyle(secondary: true)
        }
    }
}

/// Where a question row's detail goes: the bounds of the hidden copy the row lays out in its
/// caption's place, so the detail can be drawn over them, outside the row's button.
private struct OnboardingQuestionRowDetailSlot: PreferenceKey {

    static let defaultValue: Anchor<CGRect>? = nil

    /// A row lays out one copy at most; the first one reported is the one kept.
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// The glyphs at the end of a question row that say whether it is chosen.
///
/// **No option may wear one as its own symbol**: on a row not chosen it would read as
/// chosen. The goal page's habit row was specced with the very check its page puts on a
/// ticked row, and `OnboardingQuestionTests` checks every question the tour asks against
/// `all`. Outside `OnboardingQuestionRow` so a test can read them without the main actor.
enum OnboardingQuestionRowMark {

    /// A filled circle on a chosen row of a page that takes one answer, a check on a chosen
    /// row of a page that takes several, and an empty circle on a row not chosen.
    static func symbol(mode: OnboardingQuestionMode, isSelected: Bool) -> String {
        switch (mode, isSelected) {
        case (.single, true):   "circle.inset.filled"
        case (.multiple, true): "checkmark.circle.fill"
        case (_, false):        "circle"
        }
    }

    /// Every mark a row can wear, on any page.
    static let all: Set<String> = [
        symbol(mode: .single, isSelected: true),
        symbol(mode: .multiple, isSelected: true),
        symbol(mode: .single, isSelected: false),
    ]
}
