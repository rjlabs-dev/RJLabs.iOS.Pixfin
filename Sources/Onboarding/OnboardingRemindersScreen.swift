import SharedUI
import SwiftUI
import WalkReminders

/// The tour's sixteenth page, after a time on the walk-time page: "Pip will remind you at 12:30",
/// and the ask for notifications that lets the reminder reach the reader. Its controls are in the
/// shell's pinned bar below the page (`OnboardingStepControls`): the Continue that presents
/// Apple's prompt, or, when notifications were declined before the page, Open Settings with Not
/// now beside it.
///
/// **The ask arrives at the moment there is a reason for it**, the reminder the reader has just
/// chosen, and not before: the tour had a notifications page near its start, and dropped it for
/// asking for a push the app had stopped sending.
///
/// **The picture is the real reminder**, as it lands on the Lock Screen: the app icon, the
/// reminder's own title naming the companion, a body with the reader's steps today and the next
/// stage, and the companion's picture beside them, drawn from the reminders sheet's catalog
/// (`OnboardingReminderPreview`). Not a picture of Apple's prompt, which
/// is the reference app's, and which would put a second, fake prompt in front of the real one.
///
/// **It scrolls only when it must**, the Health page's rule: the title carries a name of up to 32
/// characters and a time, which a larger text size can push past the page.
struct OnboardingRemindersScreen: View {

    /// The name to say, or `nil` for the page's no-name copy.
    let name: String?
    /// The creature the reminder speaks for, which the picture of it names and shows.
    let companion: WalkReminderCompanion?
    /// Today's steps from Health, or `nil` without access.
    let todaySteps: Int?
    /// The time the walk-time page kept, which the reminder is set for.
    let hour: Int
    let minute: Int
    /// The day the picture's "next stage by" counts from: today, or a fixed day in a snapshot.
    let today: Date
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    /// Not `private`: a private stored property would make the memberwise initializer private
    /// too, out of reach of the shell that builds this screen.
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    /// The locale the title's time is drawn in, whose clock also picks the title's words
    /// (`title`), so the two cannot disagree. Not `private`, for the same reason.
    @Environment(\.locale) var locale

    var body: some View {
        ViewThatFits(in: .vertical) {
            page
            ScrollView {
                page
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var page: some View {
        OnboardingRemindersLayout(spacing: 24) {
            // Dropped at accessibility sizes, where the page needs every point for its copy -
            // the plan page drops its glyph and the pitch pages their pictures on the same rule.
            if !dynamicTypeSize.isAccessibilitySize {
                OnboardingReminderPreview(companion: companion, todaySteps: todaySteps, today: today)
                    .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
                    // A picture of what the title promises. The title and the line under it
                    // say it in words, so VoiceOver reads them rather than the picture.
                    .accessibilityHidden(true)
            }

            VStack(spacing: 12) {
                title
                    .font(.largeTitle.bold())
                    .sceneOverlayForegroundStyle()
                    .multilineTextAlignment(.center)
                    // The forward button's margin, as the Health page's title keeps: a long name
                    // would otherwise run the title edge to edge.
                    .padding(.horizontal, OnboardingPitchArt.Metrics.horizontalMargin)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .reminders)

                Text("Onboarding.Reminders.Subtitle", bundle: .module)
                    .font(.body)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
        }
    }

    /// "Pip will remind you at 12:30", or "We'll remind you at 12:30" with no name. The name is the
    /// reader's own text, so it goes in as an argument, never as part of a key, and the time is
    /// formatted through the environment's locale, in the reader's own 12- or 24-hour clock, as
    /// the walk-time page's captions are.
    ///
    /// **A time whose hour the reader's clock shows as 1 takes the one-o'clock keys**, which differ
    /// from the others only where the article before the time agrees with the hour: "a la 1:30",
    /// "all’1:30" and "à 1:30", where every other hour takes "a las", "alle" and "às". Two keys
    /// rather than one per hour, since one o'clock is the only hour that changes the words, and
    /// not a plural variation, which Xcode refuses in a string that never prints its number.
    /// Picked from the locale the time is drawn in (`OnboardingWalkTimeClock.showsOneOClock`), so
    /// 13:30 takes them on a 12-hour clock, which draws it as 1:30 PM, and not on a 24-hour one.
    private var title: Text {
        let time = OnboardingWalkTimeClock.date(hour: hour, minute: minute)
        let oneOClock = OnboardingWalkTimeClock.showsOneOClock(hour: hour, locale: locale)
        switch (name, oneOClock) {
        case (let name?, false):
            return Text("Onboarding.Reminders.Title \(name) \(time, format: .dateTime.hour().minute())", bundle: .module)
        case (let name?, true):
            return Text("Onboarding.Reminders.Title.OneOClock \(name) \(time, format: .dateTime.hour().minute())", bundle: .module)
        case (nil, false):
            return Text("Onboarding.Reminders.Title.NoName \(time, format: .dateTime.hour().minute())", bundle: .module)
        case (nil, true):
            return Text("Onboarding.Reminders.Title.NoName.OneOClock \(time, format: .dateTime.hour().minute())", bundle: .module)
        }
    }
}

/// The walk reminder as it lands on the Lock Screen: the app icon, the reminder's title in bold
/// with "now" beside it, its body under them, and the companion's picture at the trailing edge,
/// where a notification draws its image attachment.
///
/// **Drawn from the reminder's own strings** (`WalkRemindersFeature.notificationTitleText(name:)`
/// and `notificationBodyText(steps:nextStageBy:)`), the catalog entries the reminder itself is
/// queued with, with the name in the title only. **The body is made personal rather than
/// literal**: the reader's own steps today from Health, or a stand-in 4,800 without access, and
/// the next stage by tomorrow's weekday - the shape a reminder on a running tank takes, since no
/// tank runs yet to project. **The picture is the attachment's art**, the companion's hero
/// (`WalkReminderPlan.attachmentPNG(for:)`).
///
/// **"now" is the system's own relative time**, formatted against this moment, so it is the word
/// a banner that has just arrived says in every language, with no string of the app's.
///
/// **On the tour's cards' glass**: the question rows' clear glass and thin stroke over the
/// water, with the over-water ink, rather than a banner's frosted material, which the tour's
/// other cards do not use and which would take its legibility from a different rule.
///
/// **Held to the default text size**, as the tour holds its pictures: it is a picture of a
/// banner, not text to read, and a banner at a larger size would not look like one.
struct OnboardingReminderPreview: View {

    let companion: WalkReminderCompanion?
    /// Today's steps from Health, or `nil` without access, where `placeholderSteps` stands in.
    let todaySteps: Int?
    /// The day the next stage is counted from, so it names tomorrow's weekday. Passed in rather
    /// than read from the clock so a snapshot draws the same weekday whatever day it is recorded.
    /// "now" beside the title stays on the clock: it is a time relative to this moment.
    let today: Date

    /// The number a reader without step access sees: the example the rest of the tour uses.
    static let placeholderSteps = 4_800

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
    }

    var body: some View {
        HStack(spacing: 10) {
            Image.pixfinAppIcon
                .resizable()
                .interpolation(.high)
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    WalkRemindersFeature.notificationTitleText(name: companion?.name)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text(Date.now, format: .relative(presentation: .named))
                        .font(.footnote)
                        .sceneOverlayForegroundStyle(secondary: true)
                }

                WalkRemindersFeature.notificationBodyText(
                    steps: todaySteps ?? Self.placeholderSteps,
                    nextStageBy: Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today
                )
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let companion, let art = companion.species.image(.hero, variant: companion.variantID) {
                art
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 38, height: 38)
            }
        }
        .sceneOverlayForegroundStyle()
        .padding(14)
        // About a banner's width on an iPad, where the page's width would stretch it into a
        // strip nobody would take for a notification.
        .frame(maxWidth: 420)
        .glassSurface(in: shape, clear: true)
        .overlay {
            shape.strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

/// The reminders page's layout: the title block where the page always had it, and the picture of
/// a reminder centred between the top of the page - the navigation bar's bottom edge - and the
/// title's top edge.
///
/// **The title keeps its place** from when the two were one stack centred on the page with
/// `spacing` between them, so adding or dropping the picture's centring moves nothing the reader
/// reads. Only the picture moves: up into the middle of the space above the title, where the
/// stack left it butted against the title with empty water above it.
///
/// Subviews are the picture then the title block, or the title block alone at accessibility
/// sizes, which is centred on the page as before. Where the page is too short for both - a
/// proposal smaller than their stack - they stack from the top, `spacing` apart, and the page's
/// scroll view takes over.
struct OnboardingRemindersLayout: Layout {

    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
        let content = sizes.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, sizes.count - 1))
        let widest = sizes.map(\.width).max() ?? 0
        return CGSize(
            width: width ?? widest,
            height: max(content, proposal.height ?? content)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = ProposedViewSize(width: bounds.width, height: nil)
        let sizes = subviews.map { $0.sizeThatFits(width) }
        let content = sizes.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, sizes.count - 1))
        // Where the centred stack would start.
        let stackTop = bounds.minY + max(0, (bounds.height - content) / 2)

        guard subviews.count == 2 else {
            if let only = subviews.first {
                only.place(at: CGPoint(x: bounds.midX, y: stackTop), anchor: .top, proposal: width)
            }
            return
        }
        let titleTop = stackTop + sizes[0].height + spacing
        // Centred in the space above the title, never above the page's top.
        let pictureTop = bounds.minY + max(0, (titleTop - bounds.minY - sizes[0].height) / 2)
        subviews[0].place(at: CGPoint(x: bounds.midX, y: pictureTop), anchor: .top, proposal: width)
        subviews[1].place(at: CGPoint(x: bounds.midX, y: titleTop), anchor: .top, proposal: width)
    }
}
