import SharedUI
import SwiftUI

/// Empty state for the Gallery tab when the user has no archived creatures.
///
/// Rendered over the ambient "Open Water" scene (see `GalleryBackground`), so
/// it uses `sceneOverlayForegroundStyle` rather than plain semantic colors —
/// `ContentUnavailableView`'s fixed `.secondary` gray would wash out over the
/// bright top of the scene in Light mode. The over-water styles flip the icon
/// and text to dark in Light mode and white in Dark mode automatically.
///
/// Phrasing tracks the active metric set per the v1.0 spec — "walking and
/// hydrating" pairs with the steps + water dual-metric launch. v1.1 widens to
/// include sleep, v1.2 includes mindful minutes; both updates touch the
/// localized subtitle key only, no view-shape change.
struct GalleryEmptyStateView: View {

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "fish")
                .font(.system(size: 44))
                .sceneOverlayForegroundStyle()
                .accessibilityHidden(true)
            Text("Gallery.EmptyState.Title", bundle: .module)
                .font(.title3.weight(.semibold))
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Gallery.EmptyState.Subtitle", bundle: .module)
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, 24)
    }
}
