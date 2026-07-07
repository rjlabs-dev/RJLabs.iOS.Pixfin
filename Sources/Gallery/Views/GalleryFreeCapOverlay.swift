import SharedUI
import SwiftUI

/// Translucent overlay placed over a gallery cell when the user is on the
/// free tier and the cell sits past the 3-creature cap. Tapping the overlay
/// opens the paywall — the underlying cell's tap is swallowed because the
/// `.contentShape(Rectangle())` here covers the entire cell area and the
/// gesture wins over anything underneath.
///
/// Uses the same translucent clear Liquid Glass as the cell tile it covers
/// (and the theme cards), so the Gallery water scene reads through the lock
/// veil rather than an opaque frost; the lock + "Subscribe to keep" CTA still
/// marks the locked state. Over-water caption colors keep it legible in both
/// modes (dark in Light, white in Dark).
struct GalleryFreeCapOverlay: View {

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.title2.weight(.semibold))
                .sceneOverlayForegroundStyle()
                .accessibilityHidden(true)
            Text("Gallery.FreeCap.Subscribe.Title", bundle: .module)
                .font(.subheadline.weight(.semibold))
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
            Text("Gallery.FreeCap.Subscribe.Subtitle", bundle: .module)
                .font(.caption)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassSurface(in: RoundedRectangle(cornerRadius: 14, style: .continuous), clear: true)
        .contentShape(Rectangle())
    }
}
