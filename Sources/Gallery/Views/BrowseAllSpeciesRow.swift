import SwiftUI

/// Tappable row beneath the gallery grid that opens the full species
/// encyclopedia. Lives outside the LazyVGrid so it always sits at the
/// bottom of the scroll content, regardless of whether the grid is empty.
struct BrowseAllSpeciesRow: View {

    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 16) {
                Image(systemName: "books.vertical")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 32)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Gallery.BrowseAllSpecies.Title", bundle: .module)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Gallery.BrowseAllSpecies.Subtitle", bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
