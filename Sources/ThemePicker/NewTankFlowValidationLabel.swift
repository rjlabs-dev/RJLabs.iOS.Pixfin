import SharedUI
import SwiftUI

/// The line a new-tank step shows when its button is tapped with nothing chosen.
///
/// The theme, scene and creature steps all open on no selection, and the naming
/// step on an empty field, so each needs a way to say what its button is waiting
/// for. One view rather than a copy per bar, on the quick-stat pills' rule:
/// surfaces showing the same thing should be one object seen four times, not four
/// copies free to drift.
///
/// The naming step had none while its field arrived filled in with the species'
/// name, when a disabled Start tank was the right answer to a field the user had
/// emptied themselves. The field opens empty now, with a suggested name as its
/// placeholder, which puts that step where the pickers are.
///
/// **It sits inside the pinned bar, above the button**, which is also where the
/// paywall puts its own feedback line - the only other inline message in the
/// app. That is not merely tidy: the bar is pinned below the scroll view, so a
/// message placed anywhere in the scrolling content could be off-screen at the
/// moment it is raised, which is the one thing a validation message may not be.
/// It is also what puts it inside the snapshot suites, which render
/// `*ScreenContent` + `*ContinueBar` composed by hand and never the `ScrollView`
/// between them.
///
/// **It is not red, and that is a measurement rather than a preference.** The
/// paywall's line is, because it sits over a masked, opaque floor. This one sits
/// over live water, and over the water it can actually appear on - the
/// nothing-chosen backdrop - system red measures **1.10:1 to 5.19:1** across the
/// Still Water stops in the two appearances, failing 4.5:1 at seven of eight and
/// effectively invisible at the worst. The adaptive over-water style the rest of
/// the flow's chrome uses measures **10.19:1** at the bar's own position in Light
/// and **18.43:1** in Dark, because it picks its ink from the scene. So the
/// emphasis is carried by weight and a glyph instead - which is also the rule
/// the naming step's character counter already follows at its limit, for the
/// separate reason that this app does not tell the user off.
///
/// **Do not "fix" this back to `.foregroundStyle(.red)`.** It is the one change
/// that would make the message unreadable on the screen it belongs to.
struct NewTankFlowValidationLabel: View {

    /// The message. A `LocalizedStringKey` rather than a resolved `String`, on
    /// the paywall's rule: a string resolved in a reducer takes the process
    /// language and cannot follow the environment locale at render, and these
    /// screens are rendered by a snapshot suite that swaps languages.
    let key: LocalizedStringKey
    let accessibilityID: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.circle.fill")
                // A glyph is not a label: the sentence beside it says everything
                // this says, so reading it aloud would only repeat the line.
                .accessibilityHidden(true)
            Text(key, bundle: .module)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote.weight(.semibold))
        .sceneOverlayForegroundStyle()
        .frame(maxWidth: .infinity, alignment: .center)
        // One element, so VoiceOver reads the message as a sentence rather than
        // stopping on it twice.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(accessibilityID)
    }
}
