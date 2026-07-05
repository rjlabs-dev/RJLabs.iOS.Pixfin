import AppDependencies
import ComposableArchitecture
import Models
import SharedUI
import SwiftUI

/// The wrist's primary action — one tap logs a glass of water. Shows today's
/// count (optimistically bumped on tap) and a transient "queued" hint when the
/// log couldn't reach the phone live.
struct WaterLogPage: View {

    let store: StoreOf<WatchAppFeature>

    var body: some View {
        if store.snapshot.canLogWater {
            logContent
        } else {
            noTankState
        }
    }

    private var logContent: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 0)

            Image(systemName: "drop.fill")
                .font(.system(size: 30))
                .foregroundStyle(.cyan)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                Text(verbatim: store.todayWaterCount.formatted())
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: store.todayWaterCount)
                Text("WatchApp.Water.TodayLabel", bundle: .module)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }

            Button {
                store.send(.logTapped)
            } label: {
                Label {
                    Text("WatchApp.Water.LogButton", bundle: .module)
                } icon: {
                    Image(systemName: "plus")
                }
                .frame(maxWidth: .infinity)
            }
            .glassProminentButtonStyle()
            .tint(.cyan)

            if store.lastDelivery == .queued {
                Label {
                    Text("WatchApp.Water.Queued", bundle: .module)
                } icon: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
    }

    /// Shown when there's no loggable tank — the phone would drop a log, so the
    /// wrist points the user to start a tank rather than offering a no-op button.
    private var noTankState: some View {
        VStack(spacing: 8) {
            Image(systemName: "drop.fill")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
                .symbolRenderingMode(.hierarchical)
            Text("WatchApp.Water.NoTank", bundle: .module)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}
