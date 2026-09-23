import ComposableArchitecture
import Progression
import SharedUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The page after Connect Health, and the tour's last: what the reader's own walking
/// would mean for the companion they are about to raise - or, when no steps came
/// back, what they are missing and where to turn it on.
///
/// **Why it exists.** Of the first 60 real users to finish the tour, 22 did so without
/// readable steps, and 5 of them ever fixed it. Pixfin does nothing without steps, and
/// the hard paywall comes straight after this page, so a reader who declined was being
/// asked to pay for a tank that could never grow. This page puts the one personal fact
/// the app can state in front of them first - how much they walk, and how long that
/// would take to raise a companion - and when it cannot, says why and offers the fix.
///
/// **Not a lock, and that is deliberate.** Health does not tell an app whether read
/// access was granted; all Pixfin can see is whether any steps come back. So a page
/// that refused to let anyone past without steps would also trap people who allowed
/// access but have none to give - an iPad, a phone with Fitness Tracking off - and App
/// Review, whose devices had never returned a single step in 23 passes. "Not now" is
/// what keeps the ask survivable for the people the check is wrong about.
///
/// **The numbers are the paywall's walking card, read the same way** (`StepPace`), and
/// the card repeats them beside the price a moment later. They never leave the device.
///
/// **It leads with a plan rather than a description.** The headline is the daily goal the
/// tank will set from this same week - "Your plan: 4,800 steps a day" - and the line under
/// it says what that costs (a few minutes more than the reader's usual) and what it buys
/// (the companion grown up in about so many days). It used to open on the average alone,
/// which told the reader what they already do; a plan is something they can say yes to on
/// the next screen, and it is honest because the app really does set that goal.
struct OnboardingPaceScreen: View {

    @Bindable var store: StoreOf<OnboardingFeature>
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    /// Forces the iPad wording in snapshots. `nil` reads the real device, which is
    /// what ships.
    var forcedIsPad: Bool? = nil

    /// Not `private`: a private stored property would make the memberwise initializer
    /// private too, out of reach of the pager that builds this screen.
    @Environment(\.dynamicTypeSize) var dynamicTypeSize

    var body: some View {
        let content = store.paceContent
        VStack(spacing: 24) {
            Spacer()

            // Dropped at accessibility sizes, where the page, which does not scroll,
            // needs every point for its copy - the pitch pages drop their pictures on
            // the same rule.
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "figure.walk")
                    .font(.system(size: 96, weight: .regular))
                    .foregroundStyle(.orange)
                    .symbolRenderingMode(.hierarchical)
                    .accessibilityHidden(true)
            }

            VStack(spacing: 12) {
                title(for: content)
                    .font(.largeTitle.bold())
                    .sceneOverlayForegroundStyle()
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .pace)

                subtitle(for: content)
                    .font(.body)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            controls(for: content)
                .padding(.horizontal, 24)
                .padding(.bottom, 56)
        }
    }

    /// An iPad has no step counter, so its steps can only arrive from an iPhone or a
    /// Watch through Health - the phone's "turn on Steps" would send the reader to a
    /// switch that cannot help. Read here rather than threaded through state because
    /// it is a device constant, not an input that changes. The tank's own notice
    /// makes the same split (`StepsAccessNoticeView`).
    private var isPad: Bool {
        if let forcedIsPad { return forcedIsPad }
        #if os(iOS)
        return UIDevice.current.userInterfaceIdiom == .pad
        #else
        return false
        #endif
    }

    @ViewBuilder
    private func title(for content: OnboardingFeature.State.PaceContent) -> some View {
        switch content {
        case let .numbers(pace):
            // Formatted by the environment's locale, so the grouping separator
            // follows the language the rest of the tour is drawn in.
            Text("Onboarding.Pace.Plan \(pace.dailyGoal, format: .number)", bundle: .module)
                .accessibilityIdentifier(AccessibilityID.Onboarding.pacePlan)
        case .connected:
            Text("Onboarding.Pace.Connected.Title", bundle: .module)
        case .noSteps:
            // True of both readers it can reach: one who declined, and one who allowed
            // access on a device with no steps to give. The page cannot tell them apart.
            Text("Onboarding.Pace.NoSteps.Title", bundle: .module)
        }
    }

    private func subtitle(for content: OnboardingFeature.State.PaceContent) -> Text {
        switch content {
        case let .numbers(pace):
            // Two sentences, joined by the catalog so each language owns the space between
            // them (none in Japanese and Chinese): what the plan costs, then what it buys.
            let usual = Text("Onboarding.Pace.Plan.Usual \(pace.dailyAverage, format: .number)", bundle: .module)
            let buys = pace.daysToGrowUp.map { Text("Onboarding.Pace.Plan.Days \($0)", bundle: .module) }
                ?? Text("Onboarding.Pace.Encouragement", bundle: .module)
            return Text("Onboarding.Pace.Plan.Subtitle \(usual) \(buys)", bundle: .module)
        case .connected:
            return Text("Onboarding.Pace.Connected.Subtitle", bundle: .module)
        case .noSteps:
            return isPad
                ? Text("Onboarding.Pace.NoSteps.Pad", bundle: .module)
                : Text("Onboarding.Pace.NoSteps.Subtitle", bundle: .module)
        }
    }

    @ViewBuilder
    private func controls(for content: OnboardingFeature.State.PaceContent) -> some View {
        switch content {
        case .numbers, .connected:
            // "Done" because this is the last page: the tour ends here and hands over
            // to the paywall, or closes a replay.
            Button {
                store.send(.continueTapped)
            } label: {
                Text("Onboarding.Common.Done", bundle: .module)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .glassButtonStyle(tint: .accentColor)
            .controlSize(.large)
            .accessibilityIdentifier(AccessibilityID.Onboarding.paceDone)

        case .noSteps:
            VStack(spacing: 12) {
                // The page's whole job when no steps came back, so it takes the accent
                // like every forward control in the tour. Health cannot be asked again -
                // its sheet shows once - so the Health app is the only route, and the
                // foreground re-read (`refreshPermissionStatus`) is what brings the
                // numbers in when the reader comes back with Steps on.
                Button {
                    store.send(.openHealthSettingsTapped)
                } label: {
                    Text("Onboarding.HealthKit.OpenHealth", bundle: .module)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .glassButtonStyle(tint: .accentColor)
                .controlSize(.large)
                .accessibilityIdentifier(AccessibilityID.Onboarding.paceOpenHealth)

                // The way past. Quieter than Open Health, never hidden: it is what keeps
                // this page an ask rather than a lock (see the type's doc). A full-height
                // target despite the small type, so it is as easy to hit as to read.
                Button {
                    store.send(.skipTapped)
                } label: {
                    Text("Onboarding.Common.NotNow", bundle: .module)
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sceneOverlayForegroundStyle(secondary: true)
                .accessibilityIdentifier(AccessibilityID.Onboarding.paceNotNow)
            }
        }
    }
}
