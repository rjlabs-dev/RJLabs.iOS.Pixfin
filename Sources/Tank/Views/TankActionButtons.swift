import SharedUI
import SwiftUI

/// Primary water-log action — a circular drop FAB. One tap fires
/// `quickAddWaterTapped`; no volume confirmation or sheet, since the
/// count-based logging model means a tap = a log. It's a small floating circle
/// rather than a full-width bar so it doesn't stack as a second heavy slab over
/// the glass tab bar (see `floatingChrome`).
struct QuickAddWaterButton: View {

    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Image(systemName: "drop.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.blue)
                .frame(width: 56, height: 56)
                // Clear Liquid Glass circle (high transparency, minimal blur) —
                // NOT a solid prominent fill — so the water + bubbles read
                // through it with the blue drop on top, matching iOS's own clear
                // glass controls (the Camera capture button). Because the visible
                // circle IS the frame (the prominent style padded its circle
                // inside a larger frame, which broke right-alignment), the FAB
                // sits flush-right with the progress bars.
                .glassSurface(in: Circle(), interactive: true, clear: true)
                // The glass fill provides no hit region, so make the whole
                // circle tappable (the Liquid Glass hit-testing gotcha).
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        // Icon-only, so the "Log water" label is exposed to VoiceOver.
        .accessibilityLabel(Text("Tank.QuickAdd.Label", bundle: .module))
    }
}
