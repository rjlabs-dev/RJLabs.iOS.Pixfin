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

            // The same ten-second guard the phone's FAB carries, drawn the same
            // way. The wrist is where the mashing was worst - one device sent
            // 655 queued transfers across eleven minutes of it - and without the
            // ring the button simply stops working with nothing to say why.
            CooldownTimeline(endsAt: store.cooldownEndsAt) { remaining in
                // From STATE, never from `remaining` - the animation clock can
                // stop a frame short of zero and freeze the flag on. The
                // reducer's timer definitely clears this; `remaining` is only
                // ever the arc's progress, where a frozen frame is harmless.
                let isCoolingDown = store.cooldownEndsAt != nil
                VStack(spacing: 8) {
                    // Deliberately NOT gated on `isCoolingDown`, by `.disabled`
                    // or `.allowsHitTesting`: `remaining` comes from an
                    // animation schedule, and one that stops a frame early
                    // leaves the control inert forever. The reducer's guard
                    // reads timestamps and cannot get stuck.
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
                    // The style fills from the tint, so this IS the button's
                    // background: grey while it waits, cyan when it is ready.
                    .tint(isCoolingDown ? Color.secondary : Color.cyan)
                    // A circle, not a trace of the capsule's edge - the edge
                    // version spreads ten seconds around a long outline and
                    // reads as a static hairline. White because it sits ON the
                    // fill and has to carry against both the cyan and the grey.
                    .overlay(alignment: .leading) {
                        if isCoolingDown {
                            CooldownBorder(
                                progress: remaining / WaterLogCooldown.interval,
                                lineWidth: 2,
                                tint: .white
                            )
                            .frame(width: 16, height: 16)
                            .padding(.leading, 10)
                        }
                    }

                    if isCoolingDown {
                        WaterPraiseLine(position: store.todayWaterCount, tint: .cyan)
                            .font(.caption2)
                    }
                }
            }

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
