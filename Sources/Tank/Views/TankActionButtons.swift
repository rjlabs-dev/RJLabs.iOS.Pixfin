import Models
import SharedUI
import SwiftUI

/// Primary water-log action — a circular drop FAB. One tap fires
/// `quickAddWaterTapped`; no volume confirmation or sheet, since the
/// count-based logging model means a tap = a log. It's a small floating circle
/// rather than a full-width bar so it doesn't stack as a second heavy slab over
/// the glass tab bar (see `floatingChrome`).
struct QuickAddWaterButton: View {

    /// When the ten-second `WaterLogCooldown` raised by the last log runs out,
    /// or `nil` when a log may be made now.
    ///
    /// The countdown ring below is the whole reason this is a date rather than a
    /// bool: the guard used to be silent, and a silent guard is indistinguishable
    /// from a broken button - the first device recording of it showed the count
    /// stop moving under a thumb that kept tapping, with nothing on screen to say
    /// why. A depleting ring is not a payout (it grants nothing and celebrates
    /// nothing); it is the button explaining itself, and it turns "this is
    /// broken" into "this is not ready yet".
    var cooldownEndsAt: Date?
    let onTap: () -> Void

    var body: some View {
        CooldownTimeline(endsAt: cooldownEndsAt) { remaining in
            button(remaining: remaining)
        }
    }

    @ViewBuilder
    private func button(remaining: TimeInterval) -> some View {
        // From STATE, never from `remaining`. The animation clock can stop a
        // frame short of zero and freeze the flag on; `cooldownEndsAt` is
        // cleared by a reducer effect that definitely runs. `remaining` is only
        // ever the arc's progress, where a frozen frame is harmless.
        let isCoolingDown = cooldownEndsAt != nil
        // Full at the moment of the log, empty as the window closes.
        let progress = min(1, max(0, remaining / WaterLogCooldown.interval))
        Button(action: onTap) {
            Image(systemName: "drop.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(isCoolingDown ? Color.secondary : Color.blue)
                .frame(width: 56, height: 56)
                // The waiting background. The glass circle below stays, so the
                // water still reads through it; this is a muted wash on top of
                // it, which is what makes the control look unavailable while the
                // ring on its edge stays at full strength.
                .background {
                    if isCoolingDown {
                        Circle().fill(Color.secondary.opacity(0.22))
                    }
                }
                // Clear Liquid Glass circle (high transparency, minimal blur) —
                // NOT a solid prominent fill — so the water + bubbles read
                // through it with the blue drop on top, matching iOS's own clear
                // glass controls (the Camera capture button). Because the visible
                // circle IS the frame (the prominent style padded its circle
                // inside a larger frame, which broke right-alignment), the FAB
                // sits flush-right with the progress bars.
                .glassSurface(in: Circle(), interactive: true, clear: true)
                // On the circle's own edge rather than inset inside it, so the
                // countdown reads as this button draining rather than as a
                // spinner sitting in the middle of it.
                .overlay {
                    if isCoolingDown {
                        CooldownBorder(progress: progress)
                    }
                }
                // The glass fill provides no hit region, so make the whole
                // circle tappable (the Liquid Glass hit-testing gotcha).
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        // Deliberately NOT gated on `isCoolingDown` - neither by `.disabled` nor
        // by `.allowsHitTesting`. `remaining` comes from an animation schedule,
        // and a schedule that stops a frame early leaves the control inert
        // forever; that shipped once and cost every tap after the first
        // cooldown. The reducer's `WaterLogCooldown` guard reads timestamps, so
        // it refuses the tap while the window is open and cannot get stuck. The
        // ring and the muted background say "not yet"; the guard is what means it.
        .accessibilityLabel(Text(
            isCoolingDown ? "Tank.QuickAdd.Cooldown.Label" : "Tank.QuickAdd.Label",
            bundle: .module
        ))
    }
}
