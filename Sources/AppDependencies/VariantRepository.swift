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

    /// The v1 morph roster: at least two per free species, so every free tank
    /// start carries a real choice rather than a single take-it-or-leave-it.
    /// The goldfish and the betta carry five each, because they are the two
    /// most-picked free species - depth belongs where the tanks are.
    ///
    /// **The roster is capped at the free species and must stay capped.** A
    /// morph is roughly 620KB per growth stage plus a hero, so the goldfish's
    /// five alone are about 19MB once their art lands. All thirty-two species
    /// would be another whole `CreatureArt` - an on-demand-resources project,
    /// not a bundle feature.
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

        // White body, one red cap, named for the tanchō crane. The only
        // goldfish pattern that resolves to a single mark, which is what makes
        // it the entry here that still reads at the ~40pt the widget and the
        // complication draw a creature at - everything else on this species is
        // busy and mid-tone. It develops correctly too: a goldfish is bronze
        // at hatching, so the white arrives and the cap settles last.
        CreatureVariant(id: "tancho", speciesID: "goldfish"),

        // Velvet black over the whole fish, fins included.
        //
        // The sprite draws the colour, not the eyes. Black Moor is a
        // telescope-eyed, egg-bodied, double-tailed variety and all three of
        // those are silhouette, which a morph may not touch: growth stage is
        // read from form at a constant size, so a shape that moved with the
        // morph would corrupt the one signal the sprite carries. What is
        // drawable is the black itself on the shipped single-tail body - deep
        // and reflective rather than flat, because it lies over metallic
        // scales; the protruding eyes stay in the facts, where they cost the
        // sprite nothing.
        //
        // It also sits awkwardly against develop-across-stages, because a real
        // moor usually *loses* its black with age - so the honest terminal
        // sprite would be paler than the juvenile. The stages darken instead,
        // and the fading is stated as a fact rather than drawn.
        CreatureVariant(id: "black-moor", speciesID: "goldfish"),

        // Two fluid-filled sacs under the eyes.
        //
        // The one entry in this catalog with no pigment component at all.
        // Bubble eyes are bred in every colour there is, so unlike every other
        // morph here there is no colouring that identifies one: the sacs are
        // the whole variety, and they are shape. Shipped on an explicit
        // product call rather than on the pigment-and-pattern rule, which it
        // does not meet. Whoever draws it decides how much of the sac the
        // silhouette carries, and the further that goes the more of the
        // growth-stage signal it spends.
        CreatureVariant(id: "bubble-eye", speciesID: "goldfish"),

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

        // Orange and red in blocks, cut through with black. It came out of the
        // Thai koi bettas, which came out of marble, so it inherits the same
        // moving gene and the same never-settling pattern - the second-best
        // fit in the catalog for develop-across-stages after the marble it
        // descends from. Also the most in-demand betta pattern there is, which
        // is why it leads the three added here.
        //
        // The name is borrowed from the cartoon clownfish. Worth knowing that
        // this catalog also ships an actual clownfish, in Tropical Reef, and
        // that the two have nothing to do with each other; the encyclopedia
        // prose says so rather than leaving the reader to wonder.
        CreatureVariant(id: "nemo", speciesID: "betta"),

        // A solid body, then a clean band of a second colour around the outer
        // edge of every fin. The only entry on this species whose pattern
        // lives on the fin *edge* rather than in a field, so it reads as a
        // distinct shape of colour at the ~40pt the widget and the
        // complication draw a creature at, even where the hues repeat.
        //
        // It is also the strongest develop-across-stages fit in the whole
        // catalog, marble included: a betta hatches with almost no finnage, so
        // there is nothing for a band to sit on and the pattern *cannot*
        // exist until the fish grows into it.
        //
        // The band must be drawn opaque with a crisp boundary. A soft pale
        // edge reads as the sprite fading out rather than as a marking, and
        // that is the one way this morph can fail at thumbnail size.
        CreatureVariant(id: "butterfly", speciesID: "betta"),

        // A dark steel-blue body under fully saturated yellow fins, each one
        // finished with a thin dark border. Picked over Dragon Scale, the
        // better-known candidate, because a metallic pale body under saturated
        // fins is the Cambodian's exact read at thumbnail size - where this
        // one inverts it, dark against bright, and so cannot be confused with
        // anything else on the strip.
        //
        // The thin dark fin border is the variety, not a detail: without it
        // the fish is an ordinary bicolour, which is also why it is so
        // routinely mistaken for a butterfly. Whoever draws it should keep
        // that line and keep it thin - a broad pale band is the other morph.
        CreatureVariant(id: "mustard-gas", speciesID: "betta"),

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
