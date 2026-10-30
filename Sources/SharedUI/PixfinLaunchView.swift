import SwiftUI

/// The first weather load happens behind this screen so the tank opens in its final layout.
public struct PixfinLaunchView: View {

    public init() {}

    public var body: some View {
        ZStack {
            Color(red: 0, green: 65.0 / 255, blue: 81.0 / 255)

            // A transparent mark lets the same solid colour fill the entire screen.
            Image("pixfin-launch-mark", bundle: .module)
                .resizable()
                .scaledToFit()
                .frame(width: 180, height: 180)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .accessibilityIdentifier("pixfin.launch")
    }
}
