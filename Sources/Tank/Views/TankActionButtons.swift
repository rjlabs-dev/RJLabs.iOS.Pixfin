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
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(.blue)
    }
}

/// Secondary action — opens the WaterLog sheet for viewing / managing today's
/// log entries (delete, see history). Less prominent than the primary CTA.
struct ViewLogsButton: View {

    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                Image(systemName: "list.bullet")
                    .font(.subheadline.weight(.semibold))
                Text("Tank.ViewLogs.Label", bundle: .module)
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
    }
}

/// Tertiary action — opens the decor catalog. Stub destination in v1.
struct DecorButton: View {

    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                Image(systemName: "square.grid.3x1.below.line.grid.1x2")
                    .font(.subheadline.weight(.semibold))
                Text("Tank.Decor.Label", bundle: .module)
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
    }
}
