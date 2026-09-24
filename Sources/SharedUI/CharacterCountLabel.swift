import SwiftUI

/// Character counter for a length-bounded text field - "12/32".
///
/// Both creature-name fields are capped at `Tank.companionNameMaxLength` and
/// clamp in their reducer, so typing past the cap simply does nothing. That is
/// the correct behaviour and, on its own, an unexplained one: a keyboard that
/// stops responding reads as a bug unless something on screen says why. This is
/// that something, which is why it is always visible rather than appearing near
/// the limit - a counter that shows up only once you are in trouble arrives
/// after the moment it was meant to explain.
///
/// Lives in `SharedUI` because every creature-name field needs it - the new-tank
/// naming step and the onboarding tour's naming page (both through
/// `CompanionNameField`) and the detail sheet's rename field - so a local copy
/// in each would mean the same view and the same localized string twice.
///
/// **Colour is inherited, not set here.** One of the two call sites sits over
/// the water scene and the other on a plain sheet background, so the component
/// cannot know which foreground style is legible; each caller supplies it. What
/// the component owns is the at-limit emphasis, expressed in weight and opacity
/// rather than a hue so it survives either background - and deliberately not in
/// red, because reaching the cap is not an error and the app never tells the
/// user off (the same rule that keeps a missed day costing nothing).
public struct CharacterCountLabel: View {

    private let count: Int
    private let limit: Int
    private let accessibilityID: String

    /// `accessibilityID` defaults to the shared counter id. A screen whose ids are named
    /// page by page passes its own - the onboarding tour's naming page does.
    public init(count: Int, limit: Int, accessibilityID: String = AccessibilityID.Common.characterCount) {
        self.count = count
        self.limit = limit
        self.accessibilityID = accessibilityID
    }

    private var isAtLimit: Bool { count >= limit }

    public var body: some View {
        // `verbatim` with locale-formatted numbers, matching how the tank's
        // progress bars render their own ratios: the separator is punctuation
        // rather than a word, so there is nothing to translate, while the
        // numerals still follow the locale.
        //
        // Tight rather than the bars' " / " - a counter under a field is its own
        // convention, and at caption size the spaced form reads as two separate
        // numbers.
        Text(verbatim: "\(count.formatted())/\(limit.formatted())")
            // Monospaced digits, or the label's width changes with the digits in
            // it - visible jitter directly under a field the user is typing in,
            // and worse on the naming screen where it sits under a centered one.
            .font(.caption2.monospacedDigit())
            .fontWeight(isAtLimit ? .semibold : .regular)
            .opacity(isAtLimit ? 1 : 0.7)
            // Spoken as words: "12 of 32 characters". The visible form is a
            // ratio, which VoiceOver would otherwise read as a date or a
            // fraction depending on the voice.
            .accessibilityLabel(
                Text("Common.CharacterCount \(count) \(limit)", bundle: .module)
            )
            // It reports the field's state and is never a target itself.
            .accessibilityIdentifier(accessibilityID)
    }
}
