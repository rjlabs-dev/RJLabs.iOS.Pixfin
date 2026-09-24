#if os(iOS)
import AppTesting
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Onboarding

/// The layout every question page shares (`OnboardingQuestionScreen`), drawn in the shell's
/// column over the tour's water: the top band, the question, and the pinned Continue.
///
/// **English only, on purpose.** The fixture questions' labels are written out rather than
/// localized, since they belong to no page, so another language would draw the same English
/// rows under a translated Continue. Each real question page snapshots itself in every
/// language when it ships.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct OnboardingQuestionScreenSnapshotTests {

    @Test(arguments: Variant.allCases)
    func snapshot(variant: Variant) {
        let language = SnapshotLanguage.en
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let host = UIHostingController(
                    rootView: QuestionPageHost(variant: variant)
                        .snapshotLanguage(language)
                        .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                )
                host.overrideUserInterfaceStyle = theme.uiStyle

                assertSnapshot(
                    of: host,
                    as: .image(
                        on: device.config,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    enum Variant: CaseIterable, Sendable {
        /// A single-choice page with captions and nothing chosen, so its Continue is dimmed.
        case unanswered
        /// The same page with one row chosen.
        case singleAnswered
        /// A multiple-choice page with two rows ticked.
        case multipleAnswered

        var isAnswered: Bool {
            self != .unanswered
        }

        var label: String {
            switch self {
            case .unanswered: "question-unanswered"
            case .singleAnswered: "question-single-answered"
            case .multipleAnswered: "question-multiple-answered"
            }
        }
    }
}

/// A question page as the shell draws it: over the tour's water before a companion is
/// chosen, under a top band at the place the tour's first question will sit, above the
/// shell's Continue. A view of its own because the page's title binds to a focus state,
/// which only a view can own.
private struct QuestionPageHost: View {

    let variant: OnboardingQuestionScreenSnapshotTests.Variant

    @AccessibilityFocusState private var focusedStep: OnboardingFeature.Step?

    init(variant: OnboardingQuestionScreenSnapshotTests.Variant) {
        self.variant = variant
    }

    var body: some View {
        OnboardingShellColumn(
            topBar: OnboardingTopBar.Model(showsChrome: true, position: 5, count: 18, isBackEnabled: true),
            onBack: {},
            page: { page },
            bar: {
                OnboardingForwardButton(
                    titleKey: "Onboarding.Common.Continue",
                    accessibilityID: AccessibilityID.Onboarding.continueButton,
                    isEnabled: variant.isAnswered
                ) {}
            }
        )
        .background {
            OnboardingBackdrop(journeyID: nil, reduceMotion: true)
                .ignoresSafeArea()
        }
        .sceneOverlayBackdrop(brightInLightMode: OnboardingBackdrop.isBrightInLightMode(journeyID: nil))
    }

    @ViewBuilder
    private var page: some View {
        switch variant {
        case .unanswered, .singleAnswered:
            OnboardingQuestionScreen(
                title: Text(verbatim: "How active are your days?"),
                subtitle: Text(verbatim: "So your plan starts in the right place."),
                selection: variant == .singleAnswered
                    ? OnboardingSelection<QuestionFixture.Single>([.onFeet])
                    : OnboardingSelection<QuestionFixture.Single>(),
                step: .surface,
                focusedStep: $focusedStep,
                onTap: { _ in }
            )
        case .multipleAnswered:
            OnboardingQuestionScreen(
                title: Text(verbatim: "What do you want from walking?"),
                subtitle: Text(verbatim: "Pick all that apply."),
                selection: OnboardingSelection<QuestionFixture.Multiple>([.energy, .outside]),
                step: .surface,
                focusedStep: $focusedStep,
                onTap: { _ in }
            )
        }
    }
}
#endif
