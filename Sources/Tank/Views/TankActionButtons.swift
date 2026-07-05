import SharedUI
import SwiftUI

/// Primary water-log CTA — one tap fires `quickAddWaterTapped`. No volume
/// confirmation or sheet; the count-based logging model means a tap = a log.
struct QuickAddWaterButton: View {

    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                Image(systemName: "drop.fill")
                    .font(.title3.weight(.semibold))
                Text("Tank.QuickAdd.Label", bundle: .module)
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        // Prominent Liquid Glass CTA (iOS 26) — the glass equivalent of
        // `.borderedProminent`; keeps the blue via `.tint` while reading as
        // glass, matching the top-row pills.
        .glassProminentButtonStyle()
        .controlSize(.large)
        .tint(.blue)
    }
}
