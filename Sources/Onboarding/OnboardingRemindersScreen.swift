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
/// reminder's own title and the body it carries before the tank has read a goal, drawn from the
/// reminders sheet's catalog (`OnboardingReminderPreview`). Not a picture of Apple's prompt, which
/// is the reference app's, and which would put a second, fake prompt in front of the real one.
///
/// **It scrolls only when it must**, the Health page's rule: the title carries a name of up to 32
/// characters and a time, which a larger text size can push past the page.
struct OnboardingRemindersScreen: View {

    /// The name to say, or `nil` for the page's no-name copy.
    let name: String?
    /// The time the walk-time page kept, which the reminder is set for.
    let hour: Int
    let minute: Int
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
        VStack(spacing: 24) {
            Spacer()

            // Dropped at accessibility sizes, where the page needs every point for its copy -
            // the plan page drops its glyph and the pitch pages their pictures on the same rule.
            if !dynamicTypeSize.isAccessibilitySize {
                OnboardingReminderPreview()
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

            Spacer()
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
/// with "now" beside it, and its body under them.
///
/// **Drawn from the reminder's own strings** (`WalkRemindersFeature.notificationTitleText` and
/// `notificationBodyWithoutGoalText`), the catalog entries the reminder itself is queued with, so
/// the picture cannot promise words the reminder does not say. The body is the one a reminder
/// carries before the tank has read a goal, which is the one a reminder set here is queued with.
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

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
    }

    var body: some View {
        HStack(spacing: 10) {
            // A flattened copy of the app icon's layers (`App/Resources/AppIcon.icon`), which the
            // package cannot load from the app. Redo it if the icon changes.
            Image("reminder-app-icon", bundle: .module)
                .resizable()
                .interpolation(.high)
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    WalkRemindersFeature.notificationTitleText
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text(Date.now, format: .relative(presentation: .named))
                        .font(.footnote)
                        .sceneOverlayForegroundStyle(secondary: true)
                }

                WalkRemindersFeature.notificationBodyWithoutGoalText
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
