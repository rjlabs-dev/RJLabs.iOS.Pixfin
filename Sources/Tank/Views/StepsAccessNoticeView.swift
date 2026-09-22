import SharedUI
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Shown under the steps bar when Pixfin cannot read steps from Health.
///
/// The bar alone can't say this. A pinned `0 / 40,000` looks identical to a
/// tank whose owner simply hasn't walked yet, so without a word here the one
/// state the user must act on is the one that looks most like normal progress -
/// and steps are the only thing that grows the creature or completes the tank,
/// so the tank silently never moves. Deliberately calm and non-blocking: it
/// explains and offers the fix rather than scolding or interrupting - a missed
/// permission is not a failure the user should be told off for.
struct StepsAccessNoticeView: View {

    /// Forces a copy variant in snapshots. `nil` reads the real device, which is
    /// what ships - the host running the test must not decide which string is
    /// under test. Declared BEFORE `onConnect` so the trailing closure at the
    /// call site still binds to the handler.
    var forcedIsPad: Bool? = nil

    let onConnect: () -> Void

    var body: some View {
        // An iPad has no pedometer, so its steps can only arrive from a paired
        // iPhone or Watch - there is no permission on this device to grant, and
        // the iPhone copy's "check Steps in Health" would send the user somewhere
        // that cannot help. Read here rather than threaded through state because
        // it is a device constant, not an input that changes.
        let isPad: Bool
        if let forcedIsPad {
            isPad = forcedIsPad
        } else {
            #if os(iOS)
            isPad = UIDevice.current.userInterfaceIdiom == .pad
            #else
            isPad = false
            #endif
        }
        return Button(action: onConnect) {
            HStack(spacing: 10) {
                Image(systemName: "heart.text.square")
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
                Text(isPad ? "Tank.Steps.NoAccess.Pad" : "Tank.Steps.NoAccess", bundle: .module)
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
                    // The row wraps to two lines in most locales, so it needs the
                    // natural multi-line height rather than a single truncated one.
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            // Same adaptive treatment as the bar labels above it: white over the
            // live glass, `.primary` over the opaque Reduce-Transparency and
            // snapshot fallback.
            .sceneOverlayForegroundStyle()
            .frame(maxWidth: .infinity, alignment: .leading)
            // A glass fill contributes no hit region, and this row sits inside
            // the bars' glass panel - without an explicit shape only the glyphs
            // and text would be tappable.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.Tank.connectHealth)
    }
}
