import SwiftUI

public extension View {

    /// Makes the return key of a **wrapping** (`axis: .vertical`) `TextField` behave
    /// like Done: it dismisses the keyboard instead of leaving a newline behind.
    ///
    /// A vertical-axis field does not submit. `onSubmit` is never called and the
    /// return key inserts a newline into the text, which is why the creature-name
    /// fields sanitize newlines out of the value in their reducer - a name travels to
    /// the tank's top row, the widget, the watch complication and both share cards,
    /// every one of which draws it on one line and would drop everything after a
    /// break.
    ///
    /// That leaves the key doing nothing visible, which is worse than the plain arrow
    /// it replaced: a key labelled "Done" that neither submits nor dismisses reads as
    /// broken. So the newline is used as the signal it actually is. The value arrives
    /// here still carrying it - the reducer strips it one turn later, deliberately, so
    /// that the field itself picks up the shortened text - and this observes that
    /// intermediate state and resigns focus.
    ///
    /// Pair it with `.submitLabel(.done)`, which relabels the key, and with a reducer
    /// that removes newlines from the bound value. Neither half works alone: the label
    /// without this is a lie, and this without the label is a Done button wearing an
    /// arrow.
    ///
    /// A paste containing a newline also dismisses the keyboard. Rare, harmless, and
    /// not worth distinguishing - the alternative is tracking whether the change came
    /// from a keystroke, which SwiftUI does not expose.
    func dismissesOnReturn(text: String, focus: FocusState<Bool>.Binding) -> some View {
        onChange(of: text) { _, new in
            if new.contains(where: \.isNewline) {
                focus.wrappedValue = false
            }
        }
    }
}
