import SharedUI
import SwiftUI

/// What the free-tier cap currently costs the user: how many creatures they
/// keep against how many they have raised.
struct GalleryCapStatus: Equatable, Sendable {
    let kept: Int
    let total: Int
}

/// The free-tier cap's surface on the Gallery header.
///
/// The cap is on archived *creatures*, but the grid is keyed by species, so
/// there is no cell for it to sit on any more - and putting it on a species
/// cell would mean a collected species visibly un-collecting itself, which
/// takes back something the user earned. It states the arithmetic here instead
/// and repeats as a veil on the aged-out rows inside a species roster, which is
/// the only place those individual creatures are reachable.
///
/// Stating the numbers rather than a bare "subscribe" is deliberate: "3 of 5
/// kept" is a fact about the user's own roster and needs no persuasion, where a
/// naked upsell on a screen full of their creatures reads as a toll gate.
struct GalleryCapBanner: View {

    let status: GalleryCapStatus
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill")
                    .font(.subheadline.weight(.semibold))
                    .sceneOverlayForegroundStyle()
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Gallery.Cap.Title \(status.kept) \(status.total)", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                        .sceneOverlayForegroundStyle()
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Gallery.Cap.Subtitle", bundle: .module)
                        .font(.caption)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(
                in: RoundedRectangle(cornerRadius: 14, style: .continuous),
                interactive: true,
                clear: true
            )
            .overlay {
                // The accent hairline is the shared "this is premium" cue -
                // same treatment as the Encyclopedia's locked sections.
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.5), lineWidth: 1)
            }
            // A glass fill draws but does not hit-test, so without this only the
            // glyphs would be tappable and the padding would be a dead zone.
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.Gallery.capBanner)
    }
}
