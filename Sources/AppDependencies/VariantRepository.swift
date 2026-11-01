import Dependencies
import Models

/// Read-only access to the bundled colour-morph catalog.
///
/// Mirrors `SpeciesRepository` deliberately - same protocol / impl / key shape,
/// same `static let catalog` storage - because it answers the same kind of
/// question about the same kind of bundled data.
///
/// A species may carry several morphs, in catalog order - the first is what the
/// morph sheet opens on.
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

    /// The v1 morph roster: five per free species, so every free tank start
    /// carries a real choice rather than a single take-it-or-leave-it.
    ///
    /// It reached five everywhere one species at a time, and the guppy came
    /// last for a reason worth keeping: it is the species whose *varieties* are
    /// hardest to use. Roughly half of what the hobby sells as a guppy "type"
    /// is a fin shape - delta, lyretail, roundtail, fantail, and the dumbo ear
    /// that is pectoral rather than caudal - and every one is silhouette, which a morph may not touch. Same
    /// constraint the betta is under, and it takes the same way out: the roster
    /// comes from the colour half of the field.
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

        // Saturated red over the head and shoulders, the body behind it left
        // clean platinum, and the same red again in the caudal fan and the
        // dorsal. Large fields of flat colour, which is the most legible thing
        // a sprite this small can do - the same argument that picked the
        // goldfish's sarasa - and the strongest possible read against a
        // canonical guppy that is a busy blue, orange and black mosaic from
        // snout to tail tip.
        //
        // **It now shares its fins with half-black-red below, and this entry
        // used to argue the opposite.** It was meant as that morph's mirror,
        // red at the head end against red at the tail end, and the redrawn art
        // gave it a red caudal and dorsal as well, so the tail no longer tells
        // the two apart. The body does: a red head and a white mid-body here,
        // against half-black-red's pale front and black rear. That puts
        // half-black-red between two pairs - tuxedo shares its body and
        // differs in the tail, this one shares its tail and differs in the
        // body.
        //
        // So the body is what whoever draws it has to keep: clean white from
        // the red cap back to the peduncle, with no dark let into the back
        // half, which is where half-black-red keeps its black. And the cap has
        // to stay red enough to read at thumbnail size, because without it
        // this is a pale fish with red fins - which is also what
        // half-black-red turns into if its black ever fades, the one shape the
        // two could share.
        //
        // The name is borrowed from kohaku koi, and this catalog ships an
        // actual koi, in Satoyama. The nemo precedent covers that - a borrowed
        // name is fine as long as the prose says so rather than leaving the
        // reader to wonder - but the *display* name is "Red Koi" rather than
        // "Koi" for a reason nemo did not have: nemo and clownfish are at
        // least different words, where a morph called Koi and a species called
        // Koi are the same one, one tap apart.
        CreatureVariant(id: "red-koi", speciesID: "guppy"),

        // Metallic blue over the back half of the body, breaking off near the
        // dorsal and running on into the tail, where it fades to a white rim.
        //
        // **It shares tuxedo's placement, and this entry says so rather than
        // claiming a shape the species does not have.** An earlier cut of it
        // was argued for as a *band* down the flank - the one read tuxedo,
        // red-koi and albino between them left open - and the fact-check
        // killed that: in any Japan Blue strain the pattern is almost
        // exclusively half the body, with a clean line of demarcation at or
        // just before the dorsal, running from there over the whole peduncle.
        // That is where tuxedo's black sits too.
        //
        // What separates them is the treatment rather than the shape, and it
        // separates them completely: dense melanin against structural
        // iridescence, near-black against bright metallic blue. The pair is
        // worth having for that - one morph is the absence of light and the
        // other is light being split, in the same place on the same fish.
        //
        // The tails add little to it. Both are drawn as light fans with some
        // blue in them - this one's running out of the body and fading to a
        // white rim, tuxedo's a pale blue edge around a cream centre - so at
        // thumbnail size the body carries the difference.
        //
        // Still the one to watch at thumbnail size, for a reason that did not
        // change: the canonical guppy already carries blue on the flank, so
        // this lives or dies on the demarcation being crisp. Fade it and the
        // fish is the canonical one again.
        //
        // It also has the best provenance on this species. Guppy colours are
        // named for what they look like; the accepted account has this one
        // turning up as a Y-linked mutation in feral guppies living wild in
        // Japan, which is a history rather than a star rating - exactly what
        // the morph sheet conveys rarity with.
        CreatureVariant(id: "japan-blue", speciesID: "guppy"),

        // A body blacked out from the middle back under a solid red caudal fan
        // and a red dorsal. Against the canonical the tail does most of the
        // work: it is roughly half the sprite at the size the widget and the
        // complication draw a creature, and it goes from the canonical's
        // mosaic to a single unbroken field.
        //
        // **Since the redraw, red-koi above makes the same change.** It now
        // carries a red caudal and dorsal as well, so the tail sets both morphs
        // apart from the canonical and neither apart from the other. The body
        // does that: a pale front and a black rear here, against red-koi's red
        // head and white mid-body.
        //
        // **It is a tuxedo body, and the entry says so rather than hiding it.**
        // Not a reading, either: the hobby's own sources have half blacks as
        // fish carrying the tuxedo trait, sorted by their finnage colour, and
        // shows routinely judge the two in one class. The IFGA standard asks
        // for a true half black body - black from the dorsal back over at
        // least sixty per cent of the way to the tail - plus clean red
        // finnage, and the second half is where the class name comes from:
        // the same body gives Half Black Blue, Green, Purple or Yellow.
        //
        // Which is the whole relationship with tuxedo, and it is the
        // interesting thing about both. Tuxedo's own third fact is that body
        // pattern and tail colour are inherited separately in guppies, so it
        // turns up with nearly every tail there is; this is that body with one
        // particular tail specified. Turning the adjacency into the entry's
        // subject beats pretending two neighbours on one strip are unrelated.
        //
        // Which is also why the tuxedo sprite must keep its tail off red. It
        // is drawn pale blue and cream; a red one would collapse the two morphs
        // into each other and this one would stop being drawable.
        //
        // Its own black has to hold for the same reason on red-koi's side.
        // With the tail shared, the body is all that separates the two, and a
        // black faded towards grey leaves a pale fish with red fins - which is
        // also what red-koi becomes without its red head.
        CreatureVariant(id: "half-black-red", speciesID: "guppy"),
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
