import Models
import SwiftUI

/// Replaces the active-tank layout once both bars reach their per-tank
/// terminal segment (water bar at `tank.waterSegmentsPerBar`, steps bar at
/// `tank.stepsSegmentsPerBar`). Shows the matured creature, name,
/// days-to-complete stat, and the CTA to start a new tank. The Share
/// button is a TODO no-op for v1 — the real `ImageRenderer` composite
/// ships later.
struct CompletionCelebrationView: View {

    let tank: Tank
    let daysToComplete: Int
    let onStartNewTapped: () -> Void
    let onShareTapped: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            heroSection
            statsSection
            actions
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
    }

    private var heroSection: some View {
        VStack(spacing: 16) {
            Image(systemName: tank.companionSpecies.symbolPlaceholder)
                .font(.system(size: 96, weight: .regular))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .frame(width: 160, height: 160)
                .background {
                    Circle().fill(.tertiary)
                }
            Text("Tank.Completion.Hero", bundle: .module)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text(tank.companionName)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.tint)
        }
    }

    private var statsSection: some View {
        HStack(spacing: 12) {
            statTile(
                value: daysToComplete.formatted(),
                labelKey: "Tank.Completion.Stat.DaysToComplete"
            )
            statTile(
                value: tank.waterLogs.count.formatted(),
                labelKey: "Tank.Completion.Stat.WaterLogs"
            )
        }
    }

    private func statTile(value: String, labelKey: LocalizedStringKey) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
            Text(labelKey, bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
        }
    }

    private var actions: some View {
        VStack(spacing: 8) {
            Button(action: onStartNewTapped) {
                Text("Tank.Completion.CTA.StartNew", bundle: .module)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button(action: onShareTapped) {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up")
                    Text("Tank.Completion.CTA.Share", bundle: .module)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
        }
    }
}
