import Models
import SharedUI
import SwiftUI

/// One biome's block in the Gallery grid: its name, its completion count, and
/// its species cells.
struct GallerySectionView: View {

    let section: SpeciesCollection.Section
    let onSpeciesTap: (Species) -> Void

    /// Three columns on a phone, filling out to eight on an iPad. A collection
    /// grid wants density - the point is seeing how much of the set is left -
    /// so the cells are deliberately smaller than the old creature grid's.
    ///
    /// `.topLeading` is load-bearing, not tidiness. Captions wrap to two lines
    /// ("Peacock mantis shrimp", and far more of them in German), which makes
    /// that cell taller than its neighbours; `GridItem`'s default alignment
    /// centres each cell in the row, so the one-line cells get pushed down by
    /// half the difference and their tiles stop lining up. The tiles are what
    /// the eye reads a grid by, so they pin to the top and the captions hang
    /// below at whatever height they need.
    private let columns: [GridItem] = [
        GridItem(.adaptive(minimum: 100), spacing: 12, alignment: .topLeading),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                ForEach(section.entries) { entry in
                    GalleryCell(
                        species: entry.species,
                        presentation: presentation(for: entry),
                        onTap: { onSpeciesTap(entry.species) }
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(AccessibilityID.Gallery.section(section.theme))
    }

    private func presentation(for entry: SpeciesCollection.Entry) -> GalleryCell.Presentation {
        entry.isCollected
            ? .collected(raisedCount: entry.raisedCount, variantID: entry.latestVariantID)
            : .undiscovered
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            section.theme.galleryNameText
                .font(.title3.bold())
                .sceneOverlayForegroundStyle()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(verbatim: "\(section.collected)/\(section.total)")
                .font(.subheadline)
                .monospacedDigit()
                .sceneOverlayForegroundStyle(secondary: true)
                // Spoken as a sentence by the label below - "eleven slash
                // thirty-two" is not one.
                .accessibilityHidden(true)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(section.theme.galleryNameText)
        .accessibilityValue(
            Text("Gallery.Section.Collected \(section.collected) \(section.total)", bundle: .module)
        )
    }
}

extension SpeciesTheme {

    /// The biome's display name in the Gallery's own catalog.
    ///
    /// Theme names are duplicated per target on purpose - `Encyclopedia` and
    /// `ThemePicker` each carry their own - because every feature target
    /// resolves strings against its own `Bundle.module`, and a shared copy
    /// would have to live in `SharedUI` and be reachable from all three.
    var galleryNameText: Text {
        switch self {
        case .freshwater:   return Text("Gallery.Section.Freshwater", bundle: .module)
        case .tropicalReef: return Text("Gallery.Section.TropicalReef", bundle: .module)
        case .deepSea:      return Text("Gallery.Section.DeepSea", bundle: .module)
        case .satoyama:     return Text("Gallery.Section.Satoyama", bundle: .module)
        case .amazon:       return Text("Gallery.Section.Amazon", bundle: .module)
        }
    }
}
