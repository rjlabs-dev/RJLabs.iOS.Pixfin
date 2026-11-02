import SharedUI
import SwiftUI

/// A deep-blue primary action that stays distinct from the paywall's light or dark water.
/// Keep the glass rim and creature space, with a consistent white label over a strong fill.
struct PaywallPrimaryButtonStyle: ButtonStyle {

    func makeBody(configuration: Configuration) -> some View {
        PaywallPrimaryButtonBody(configuration: configuration)
    }
}

private struct PaywallPrimaryButtonBody: View {

    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.paywallPageScale) private var pageScale

    var body: some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            // Match the shared glass button's padding: ChosenCreatureLabel uses it to
            // place the artwork, and the plans page scales its label's padding on iPad.
            .padding(.vertical, GlassButtonStyle.verticalPadding)
            .background {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.03, green: 0.38, blue: 0.76),
                                Color(red: 0.015, green: 0.24, blue: 0.57),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .opacity(0.94)
            }
            .glassSurface(in: Capsule(), interactive: true, clear: true)
            .contentShape(Capsule())
            .shadow(color: .black.opacity(0.18), radius: 6 * pageScale, y: 3 * pageScale)
            .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1) : 0.4)
    }
}
