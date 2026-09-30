#if os(iOS)
import SwiftUI
import UIKit

/// How to let Pixfin read steps once Apple's Health sheet has been answered, and a button to
/// the place where that is done.
///
/// **Why a guide rather than a link.** Health's permission sheet shows once: after it has
/// been answered, a new request does nothing, and nothing in the system reports a later
/// change. The only way back is a switch in iOS, six taps from where any link can land. The
/// prompts used to open the Health app and name that path in a sentence, which a reader had to
/// remember across the app switch. Here each tap is a card of its own, read before leaving, and
/// the button goes on to iOS Settings.
///
/// **Every step carries a picture of the screen it happens on**, as the widget how-to's do: an
/// iPhone drawn in code (`PhoneMockup`) around iOS Settings at that moment
/// (`HealthSettingsMockup`), with a finger on the thing to tap, in a card above the step's
/// words. The path is iOS 27's, taken off a recording: `openSettingsURLString` lands on
/// Pixfin's own page, which has no Health row, so the reader goes back to Apps, searches for
/// Health, then Data Access & Devices, Pixfin, Steps, and Full Access. Full rather than Limited,
/// because Limited reads only from the day access was first asked for, and the plan is set from
/// the week before it. The words in bold are iOS 27's own, taken from the simulator runtime's
/// strings in each language, because a step that names a row the reader cannot find is worse
/// than none.
///
/// **Store-less**, like the widget how-to: it has nothing to decide. The presenter owns the one
/// thing it does - `onGoToSettings`, which reports the tap, takes the sheet down and opens
/// Settings - so each surface counts its own. Coming back needs no help from here: every
/// surface that presents it already re-reads Health access on the return to the foreground.
public struct HealthAccessGuideSheet: View {

    let onGoToSettings: () -> Void

    @Environment(\.dismiss) private var dismiss

    public init(onGoToSettings: @escaping () -> Void) {
        self.onGoToSettings = onGoToSettings
    }

    /// Pixfin's own page in iOS Settings, where the path starts.
    public static var settingsURL: URL? {
        URL(string: UIApplication.openSettingsURLString)
    }

    /// The steps, in order: what to do, and the screen it happens on.
    private static let steps: [(textKey: LocalizedStringKey, moment: HealthSettingsMockup.Moment)] = [
        ("HealthAccessGuide.Step.Back", .pixfinSettings),
        ("HealthAccessGuide.Step.Search", .appsSearch),
        ("HealthAccessGuide.Step.DataAccess", .healthSettings),
        ("HealthAccessGuide.Step.App", .sources),
        ("HealthAccessGuide.Step.Steps", .pixfinHealth),
        ("HealthAccessGuide.Step.FullAccess", .stepsAccess),
    ]

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("HealthAccessGuide.Title", bundle: .module)
                            .font(.largeTitle.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text("HealthAccessGuide.Subtitle", bundle: .module)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, 4)

                    ForEach(Self.steps.indices, id: \.self) { index in
                        HealthAccessGuideStepCard(
                            number: index + 1,
                            textKey: Self.steps[index].textKey,
                            moment: Self.steps[index].moment
                        )
                    }

                    HealthAccessGuideReturnCard(number: Self.steps.count + 1)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.HealthAccessGuide.root)
            // Pinned, so the button is on screen however far the steps are scrolled.
            .safeAreaInset(edge: .bottom) {
                Button {
                    onGoToSettings()
                } label: {
                    Label {
                        Text("HealthAccessGuide.CTA", bundle: .module)
                    } icon: {
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .glassProminentButtonStyle()
                .controlSize(.large)
                .accessibilityIdentifier(AccessibilityID.HealthAccessGuide.goToSettings)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        dismiss()
                    }
                    .accessibilityIdentifier(AccessibilityID.HealthAccessGuide.close)
                }
            }
        }
        // iPad: full-page card instead of the small default sheet (iPhone unaffected). Applied
        // here so every presenter - onboarding, the tank, Progress and Settings - inherits it.
        .presentationSizing(.page)
    }
}

/// A step with a picture of the screen it happens on: the phone above the step's words, in a
/// card with the step's number in its corner.
///
/// **The widget how-to's card**, at its proportions: the phone takes 46% of the sheet's width,
/// at most 240 pt, which keeps a row of Settings readable without the phone crowding the words.
private struct HealthAccessGuideStepCard: View {

    let number: Int
    let textKey: LocalizedStringKey
    let moment: HealthSettingsMockup.Moment

    var body: some View {
        // The number comes first so VoiceOver reads it before the step's words.
        ZStack(alignment: .topLeading) {
            HealthAccessGuideStepNumber(number: number)
                .padding(16)

            VStack(spacing: 20) {
                PhoneMockup(visibleRange: moment.visibleRange) {
                    HealthSettingsMockup(moment: moment)
                }
                .containerRelativeFrame(.horizontal) { length, _ in
                    min(length * 0.46, 240)
                }

                Text(textKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        // One element, read as "1, <instruction>". The phone is hidden.
        .accessibilityElement(children: .combine)
    }
}

/// The last step, with no screen to show: Pixfin's icon beside the words that send the reader
/// back.
private struct HealthAccessGuideReturnCard: View {

    let number: Int

    var body: some View {
        HStack(spacing: 16) {
            HealthAccessGuideStepNumber(number: number)
            Image.pixfinAppIcon
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            Text("HealthAccessGuide.Step.Return", bundle: .module)
                .font(.body)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }
}

/// A step's number, in a circle of the tint, as the widget how-to numbers its steps.
private struct HealthAccessGuideStepNumber: View {

    let number: Int

    var body: some View {
        ZStack {
            Circle()
                .fill(.tint.opacity(0.15))
                .frame(width: 40, height: 40)
            Text(verbatim: "\(number)")
                .font(.headline)
                .foregroundStyle(.tint)
        }
    }
}
#endif
