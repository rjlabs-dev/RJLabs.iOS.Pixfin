import Dependencies
import Models

/// Read-only access to the bundled colour-morph catalog.
///
/// Mirrors `SpeciesRepository` deliberately - same protocol / impl / key shape,
/// same `static let catalog` storage - because it answers the same kind of
/// question about the same kind of bundled data.
///
/// A species may carry several morphs, in catalog order - the first is what the
/// offer opens on.
public protocol VariantRepository: Sendable {
    func allVariants() -> [CreatureVariant]
    func variants(forSpeciesID id: String) -> [CreatureVariant]
}

public struct BundledVariantRepository: VariantRepository {

    public init() {}

    public func allVariants() -> [CreatureVariant] { Self.catalog }

    public func variants(forSpeciesID id: String) -> [CreatureVariant] {
        Self.catalog.filter { $0.speciesID == id }
    }
}

extension BundledVariantRepository {

    /// The v1 morph roster: two per free species, so every free tank start
    /// carries a real choice rather than a single take-it-or-leave-it.
    ///
    /// **The roster is capped at the free species and must stay capped.** A
    /// morph is roughly 620KB per growth stage plus a hero, so three species is
    /// about 9MB of catalog. All thirty-two would be another whole `CreatureArt`
    /// - an on-demand-resources project, not a bundle feature.
    ///
    /// Entries can sit here before their art does. Nothing is offered until
    /// every one of the species' stage sprites resolves (see
    /// `Species.resolvesEveryStage(variant:)`), so the app can never sell a
    /// morph it cannot draw, and the art delivery is a pure asset commit.
    static let catalog: [CreatureVariant] = [
        // Calico: a blue-grey nacreous base under black speckling and red
        // patches, on the identical single-tail body plan. The shipped
        // goldfish is a solid-orange common single-tail, so this is the real
        // variety furthest from it without touching the silhouette.
        CreatureVariant(id: "shubunkin", speciesID: "goldfish"),

        // Red-and-white in bold blocks, the pattern koi keepers call kohaku.
        // Two large fields of flat colour, which is the most legible thing a
        // sprite this small can do.
        CreatureVariant(id: "sarasa", speciesID: "goldfish"),

        // Irregular dark patches over a pale body. Picked over the far
        // better-known finnage varieties (halfmoon, crowntail, plakat) because
        // those change the outline, which is the one thing a morph may not do.
        // It also happens to be the best fit in the catalog for the
        // develop-across-stages rule: marbling is driven by a transposon, so a
        // real marble betta's pattern genuinely shifts as the fish matures.
        CreatureVariant(id: "marble", speciesID: "betta"),

        // A pale, almost colourless body carrying fully saturated fins - the
        // classic betta bicolour. It reads at any size because the contrast is
        // between body and fin rather than within either.
        CreatureVariant(id: "cambodian", speciesID: "betta"),

        // A solid dark block over the rear half of the body against a pale
        // front, where a wild guppy is pale all over with the colour in its
        // tail. Chosen over cobra and snakeskin on legibility - their fine
        // chain-link barring is mush at the ~40pt the widget draws a creature
        // at - and over albino, which changes the fish by removing pigment and
        // so risks reading as art that failed to load rather than as a morph.
        CreatureVariant(id: "tuxedo", speciesID: "guppy"),

        // No melanin at all: a cream body and red eyes. The weakest of the six
        // at thumbnail size, because it changes the fish by *removing* colour -
        // kept as a second choice rather than a species' only offer.
        CreatureVariant(id: "albino", speciesID: "guppy"),
    ]
}

extension DependencyValues {

    public var variantRepository: any VariantRepository & Sendable {
        get { self[VariantRepositoryKey.self] }
        set { self[VariantRepositoryKey.self] = newValue }
    }

    public enum VariantRepositoryKey: DependencyKey {
        public static let liveValue: any VariantRepository & Sendable = BundledVariantRepository()
        /// Tests get the bundled catalog by default, for the reason
        /// `JourneyRepositoryKey` does: it is pure read-only data with no I/O
        /// and no async work, and without a `testValue` swift-dependencies
        /// emits a missing-testValue warning that TCA's `TestStore` treats as a
        /// failure. Tests wanting a specific roster override with their own stub.
        public static var testValue: any VariantRepository & Sendable {
            BundledVariantRepository()
        }
    }
}
