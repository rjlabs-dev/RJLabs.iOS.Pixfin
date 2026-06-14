import SharedUI
import SwiftUI

/// First-launch empty state. The user sees this until they tap the CTA which
/// opens the new-tank flow (theme → species → naming pushed onto Tank's
/// navigation stack). Once a tank exists this view is replaced by the
/// active-tank layout.
struct EmptyStateView: View {

    let onCreateTapped: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            heroIcon
            VStack(spacing: 8) {
                Text("Tank.EmptyState.Hero", bundle: .module)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Tank.EmptyState.Subtitle", bundle: .module)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            cta
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32)
    }

    private var heroIcon: some View {
        Image(systemName: "sparkles")
            .font(.system(size: 64, weight: .regular))
            .foregroundStyle(.tint)
            .symbolRenderingMode(.hierarchical)
            .frame(width: 140, height: 140)
            .background {
                Circle().fill(.tertiary)
            }
            .accessibilityHidden(true)
    }

    private var cta: some View {
        Button(action: onCreateTapped) {
            Text("Tank.EmptyState.CTA", bundle: .module)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .accessibilityIdentifier(AccessibilityID.CreateTank.entry)
        .padding(.horizontal, 12)
    }
}
