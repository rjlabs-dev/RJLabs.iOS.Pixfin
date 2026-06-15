import SwiftUI

/// Translucent overlay placed over a gallery cell when the user is on the
/// free tier and the cell sits past the 3-creature cap. Tapping the overlay
/// opens the paywall — the underlying cell's tap is swallowed because the
/// `.contentShape(Rectangle())` here covers the entire cell area and the
/// gesture wins over anything underneath.
struct GalleryFreeCapOverlay: View {

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .opacity(0.92)

            VStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.title2.weight(.semibold))
                    .accessibilityHidden(true)
                Text("Gallery.FreeCap.Subscribe.Title", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text("Gallery.FreeCap.Subscribe.Subtitle", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
            .padding(12)
        }
        .contentShape(Rectangle())
    }
}
