import SharedUI
import SwiftUI

/// Tappable row beneath the gallery grid that opens the full species
/// encyclopedia. Lives outside the LazyVGrid so it always sits at the
/// bottom of the scroll content, regardless of whether the grid is empty.
///
/// Uses the same translucent clear Liquid Glass as the new-tank flow's
/// theme/species cards so it reads as glass over the Gallery water scene, with
/// over-water caption colors (dark in Light mode, white in Dark mode).
struct BrowseAllSpeciesRow: View {

    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 16) {
                Image(systemName: "books.vertical")
                    .font(.title3)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .frame(width: 32)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Gallery.BrowseAllSpecies.Title", bundle: .module)
                        .font(.headline)
                        .sceneOverlayForegroundStyle()
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Gallery.BrowseAllSpecies.Subtitle", bundle: .module)
                        .font(.subheadline)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .multilineTextAlignment(.leading)
                        // Wraps to two lines in English and more in longer
                        // languages; without this it collapses to one and
                        // tail-truncates when the height proposal is ambiguous.
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .sceneOverlayForegroundStyle(secondary: true)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Translucent clear Liquid Glass (matches the theme/species cards)
            // over the Gallery water scene. The glass fill isn't hit-testable
            // across the empty part of the full-width frame, so the
            // `.contentShape` restores a full-card tap region.
            .glassSurface(in: RoundedRectangle(cornerRadius: 12, style: .continuous), interactive: true, clear: true)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
