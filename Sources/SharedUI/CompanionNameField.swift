// `#if os(iOS)` rather than a capability check: SwiftUI imports on watchOS too, where
// `.roundedBorder` is unavailable, so the watch build - which links `SharedUI` - would
// fail on it. Only the iOS new-tank flow and the onboarding tour draw this field.
#if os(iOS)
import Models
import SwiftUI

/// The field a creature's name is typed into over the water, with the "12/32" counter
/// under it. Two screens draw it: the new-tank flow's naming step, and the onboarding
/// tour's naming page, where the reader names the companion they chose before any price.
/// One field in both, so a creature is named under the same rules whichever way its tank
/// starts.
///
/// **Empty, it shows a suggested pet name greyed out as its prompt** - "Pip" for a guppy
/// (`Species.suggestedNameText`). The new-tank flow opens it empty; the onboarding tour
/// opens it holding that suggestion, ready to keep or type over. Neither ever fills in the
/// species' own name, which once made "Guppy" the name of every creature nobody renamed. So the prompt and the label are two things here: the prompt
/// is the suggestion, and the label says what the field is for, which is what VoiceOver
/// reads as its name. A label of "Pip" would announce the field as if it held a name.
///
/// **What it does not do is the reducer's half of the rules.** The cap and the newline
/// strip are applied to the bound value by the screen's reducer, one turn after the write
/// (`Tank.sanitizedCompanionName`, and each reducer's note on why a turn later), so a
/// paste is bounded as well as typing and the rule is unit-testable. This draws the
/// field those rules act on, and the counter that explains them.
///
/// **The detail sheet's rename field is not this one**: it sits on a plain sheet rather
/// than the water, at the sheet's own title size on a material card, so it keeps its own
/// field and shares only the counter (`CharacterCountLabel`) and the Return rule
/// (`dismissesOnReturn`).
public struct CompanionNameField: View {

    @Binding var name: String
    /// What the field is for, which is its label to VoiceOver. From the caller's catalog.
    let label: Text
    /// What the empty field shows greyed out: the creature's suggested name, or the label
    /// for a creature with none.
    let prompt: Text
    let focus: FocusState<Bool>.Binding
    let fieldAccessibilityID: String
    let counterAccessibilityID: String
    /// What Return does instead of taking the keyboard down, or `nil` for the usual Done.
    /// The onboarding tour's naming page passes its Continue, so the keyboard stays up for as
    /// long as the page is on screen and the key moves the reader on; the key reads Continue
    /// there. Return arrives as a newline, as it does for Done, which the reducer strips.
    let onReturn: (@MainActor () -> Void)?

    public init(
        name: Binding<String>,
        label: Text,
        prompt: Text,
        focus: FocusState<Bool>.Binding,
        fieldAccessibilityID: String,
        counterAccessibilityID: String = AccessibilityID.Common.characterCount,
        onReturn: (@MainActor () -> Void)? = nil
    ) {
        self._name = name
        self.label = label
        self.prompt = prompt
        self.focus = focus
        self.fieldAccessibilityID = fieldAccessibilityID
        self.counterAccessibilityID = counterAccessibilityID
        self.onReturn = onReturn
    }

    public var body: some View {
        VStack(spacing: 6) {
            field
            counter
        }
    }

    private var field: some View {
        // `prompt:` plus a label closure rather than the title parameter - see the note on
        // Feedback's message field: the title overload takes no `bundle:`,
        // `String(localized:)` would read the process language rather than the environment
        // locale, and an empty `""` title gets extracted into the catalog as a junk key.
        TextField(
            text: $name,
            prompt: prompt,
            // Vertical, so the field WRAPS instead of scrolling - the same fix the rename
            // field needed, for the same reason. At `.title3` a 32-character name is ~350 pt
            // against ~337 of field, so it only just overflows on one line; the point is
            // that it never hides the tail behind a cursor.
            axis: .vertical
        ) {
            label
        }
        .lineLimit(1...3)
        .textFieldStyle(.roundedBorder)
        .font(.title3)
        .multilineTextAlignment(.center)
        // Matching the rename field, which has always set both. A creature name is a proper
        // noun, so autocorrect has nothing useful to offer and a lot to mangle - and with a
        // hard cap in play it is worse than useless, since a correction can swap the text
        // wholesale for something a different length while the field is mid-edit.
        .textInputAutocapitalization(.words)
        .autocorrectionDisabled(true)
        // The key reads "Done" rather than the bare return arrow a wrapping field gets by
        // default. It does not submit - see `dismissesOnReturn` below for what actually
        // happens when it is pressed.
        .submitLabel(onReturn == nil ? .done : .continue)
        .focused(focus)
        .modifier(ReturnKeyAction(text: name, focus: focus, onReturn: onReturn))
        .accessibilityIdentifier(fieldAccessibilityID)
    }

    /// Says why the keyboard stops responding at 32 characters. The reducer clamps the
    /// binding, so typing past the cap is already a no-op - which is correct and, without
    /// this, indistinguishable from a stuck field.
    ///
    /// Trailing-aligned under a centered field, which is the usual place for one and keeps
    /// it out of the way of the name itself.
    private var counter: some View {
        CharacterCountLabel(
            count: name.count,
            limit: Tank.companionNameMaxLength,
            accessibilityID: counterAccessibilityID
        )
        // Both screens draw it over the water scene, so the counter takes the same adaptive
        // treatment as their other supporting text rather than a plain `.secondary`, which
        // is unreadable on the bright journeys.
        .sceneOverlayForegroundStyle(secondary: true)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// Return on the wrapping name field: Done (`dismissesOnReturn`) with no action, or the
/// caller's action with the keyboard left up. Either way the newline the key typed is the
/// signal, since a vertical-axis field never submits.
private struct ReturnKeyAction: ViewModifier {
    let text: String
    let focus: FocusState<Bool>.Binding
    let onReturn: (@MainActor () -> Void)?

    func body(content: Content) -> some View {
        if let onReturn {
            content.onChange(of: text) { _, new in
                if new.contains(where: \.isNewline) { onReturn() }
            }
        } else {
            content.dismissesOnReturn(text: text, focus: focus)
        }
    }
}

#endif
