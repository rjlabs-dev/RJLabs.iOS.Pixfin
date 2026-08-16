import Dependencies
import Foundation
import Models

public protocol SpeciesRepository: Sendable {
    func allSpecies() -> [Species]
    func species(in theme: SpeciesTheme) -> [Species]
    func species(id: Species.ID) -> Species?
}

public struct BundledSpeciesRepository: SpeciesRepository {

    public init() {}

    public func allSpecies() -> [Species] { Self.catalog }

    public func species(in theme: SpeciesTheme) -> [Species] {
        Self.catalog.filter { $0.theme == theme }
    }

    public func species(id: Species.ID) -> Species? {
        Self.catalog.first { $0.id == id }
    }
}

extension BundledSpeciesRepository {

    // MARK: - Per-species growth-stage tables
    //
    // Each species's stage list reflects its actual lifecycle, not a global
    // "5 stages" convention. Common-knowledge fish ship at 5 stages
    // (hatchling → mature); livebearers and species with simpler observable
    // lifecycles ship at fewer; species with genuinely complex life cycles
    // (jellyfish) ship at more. The water bar's segment count is per-tank
    // (`Tank.waterSegmentsPerBar` snapshots `species.stageCount - 1` at
    // creation — one segment per stage transition), so a 3-stage gulper eel
    // and a 6-stage jellyfish both render through identical view code — the
    // bar density just varies.
    //
    // Stage ids are biological terms (lowercase kebab-case); localization
    // keys are flat under `GrowthStage.<id>` and live in SharedUI's
    // `Localizable.xcstrings` so multiple species sharing a stage term
    // (every "fish" species shares "hatchling") share one localized string.

    /// Standard 5-stage fish lifecycle: hatchling → fry → juvenile →
    /// sub-adult → mature. Used by goldfish, betta, clownfish, angelfish,
    /// and any other species that follow the textbook freshwater /
    /// reef-fish pattern without a distinct prolonged larval phase.
    private static let fishStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
    ]

    /// 5-stage fish with a distinct planktonic larval phase: hatchling →
    /// larva → juvenile → sub-adult → mature. Blue tangs, anglerfish, and
    /// viperfish all spend significant time as visually distinct larvae
    /// before settling/metamorphosing.
    private static let larvalFishStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "larva",     nameKey: "GrowthStage.Larva"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
    ]

    /// 4-stage livebearer lifecycle: newborn → juvenile → sub-adult →
    /// mature. Guppies skip the egg/fry stages of egg-laying fish — they're
    /// born live as fully-formed miniature versions of the adult.
    private static let livebearerFishStages: [GrowthStage] = [
        GrowthStage(id: "newborn",   nameKey: "GrowthStage.Newborn"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
    ]

    /// 3-stage octopus lifecycle: paralarva → juvenile → adult. Octopuses
    /// (Octopus vulgaris included) grow fast and don't enjoy a prolonged
    /// "mature" phase — adults breed and die in semelparous reproduction
    /// shortly after reaching the adult stage, and the juvenile→adult
    /// transition is gradual enough that a distinct sub-adult phase isn't
    /// visually meaningful. Modeling more stages would inflate phases that
    /// biologically don't read.
    private static let octopusStages: [GrowthStage] = [
        GrowthStage(id: "paralarva",  nameKey: "GrowthStage.Paralarva"),
        GrowthStage(id: "juvenile",   nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "adult",      nameKey: "GrowthStage.Adult"),
    ]

    /// 6-stage jellyfish (Aurelia aurita / moon jelly) lifecycle, the most
    /// genuinely complex of any v1 species: polyp → strobila (segmenting,
    /// budding off ephyrae) → ephyra (free-swimming juvenile) → young
    /// medusa → sub-adult medusa → medusa. The planula larval stage is
    /// skipped here because it's microscopic and visually
    /// indistinguishable from plankton; the user can recognize the polyp
    /// onward.
    private static let jellyfishStages: [GrowthStage] = [
        GrowthStage(id: "polyp",            nameKey: "GrowthStage.Polyp"),
        GrowthStage(id: "strobila",         nameKey: "GrowthStage.Strobila"),
        GrowthStage(id: "ephyra",           nameKey: "GrowthStage.Ephyra"),
        GrowthStage(id: "young-medusa",     nameKey: "GrowthStage.YoungMedusa"),
        GrowthStage(id: "sub-adult-medusa", nameKey: "GrowthStage.SubAdultMedusa"),
        GrowthStage(id: "medusa",           nameKey: "GrowthStage.Medusa"),
    ]

    /// 4-stage giant squid lifecycle: paralarva → juvenile → sub-adult →
    /// adult. Giant squid are deep-sea and rarely observed alive, so the
    /// stages are intentionally coarse-grained — the visible biological
    /// detail simply isn't there to support a 5- or 6-stage breakdown.
    private static let squidStages: [GrowthStage] = [
        GrowthStage(id: "paralarva",  nameKey: "GrowthStage.Paralarva"),
        GrowthStage(id: "juvenile",   nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult",  nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",      nameKey: "GrowthStage.Adult"),
    ]

    /// 3-stage eel lifecycle: leptocephalus (transparent ribbon-like
    /// larva) → juvenile → adult. Gulper eels (Eurypharynx pelecanoides)
    /// have a strikingly simple visible lifecycle compared to most v1
    /// species; the leptocephalus phase is iconic enough to hold its own
    /// segment, but there's no meaningful sub-adult vs mature distinction
    /// in the literature accessible to laypeople.
    private static let gulperEelStages: [GrowthStage] = [
        GrowthStage(id: "leptocephalus", nameKey: "GrowthStage.Leptocephalus"),
        GrowthStage(id: "juvenile",      nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "adult",         nameKey: "GrowthStage.Adult"),
    ]

    /// 7-stage moray-eel lifecycle: yolk-sac larva (immediately post-hatch,
    /// barely mobile, transparent with attached yolk sac) → leptocephalus
    /// (leaf-shaped transparent planktonic larva, the iconic eel-larval
    /// form that drifts for months) → glass eel (transparent
    /// post-metamorphosis, eel-shaped, swimming actively) → elver (small
    /// just-pigmented eel settling onto the reef) → juvenile (pattern
    /// emerging, recognizably moray) → sub-adult → mature. Real
    /// moray (Muraenidae) lifecycles do span this many distinct visual
    /// stages, with eels famously having the longest larval phase of any
    /// v1 species.
    private static let morayEelStages: [GrowthStage] = [
        GrowthStage(id: "yolk-sac-larva", nameKey: "GrowthStage.YolkSacLarva"),
        GrowthStage(id: "leptocephalus",  nameKey: "GrowthStage.Leptocephalus"),
        GrowthStage(id: "glass-eel",      nameKey: "GrowthStage.GlassEel"),
        GrowthStage(id: "elver",          nameKey: "GrowthStage.Elver"),
        GrowthStage(id: "juvenile",       nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult",      nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",         nameKey: "GrowthStage.Mature"),
    ]

    // MARK: Satoyama growth-stage tables
    //
    // The Satoyama roster is the first to reach outside the fishes, so three of
    // the seven ladders below are not growth series at all — an arthropod that
    // skips larval development entirely, a reptile, and an insect that
    // undergoes complete metamorphosis. The schema needed nothing new for any
    // of them, which is the point of per-species stage lists.

    /// 3-stage direct-developing freshwater crab: hatchling → juvenile →
    /// adult. The short ladder is the *fact*, not a shortcut. Almost every
    /// crab hatches as a planktonic zoea and passes through a megalopa before
    /// it looks remotely crab-shaped; *Geothelphusa dehaani* develops
    /// **directly** and hatches as a miniature crab, which is exactly why a
    /// mountain-stream species can complete its whole life cycle in fresh
    /// water with no drift to the sea. Inventing a larval segment to reach
    /// five would misstate the one thing this animal is known for.
    private static let directDevelopingCrabStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
    ]

    /// 4-stage medaka lifecycle: hatchling → fry → juvenile → adult. No
    /// sub-adult phase because there is nothing to draw in it — medaka reach
    /// sexual maturity in two to three months, so the juvenile→adult step is
    /// quick and visually undivided.
    private static let medakaStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
    ]

    /// 4-stage pond-turtle lifecycle: hatchling → juvenile → sub-adult →
    /// adult — the standard herpetological ladder, and the app's only
    /// reptile. Terminal stage is `adult` rather than `mature`: for a turtle
    /// the shell is grown and the animal simply keeps living, with no further
    /// visible change to mark.
    private static let pondTurtleStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
    ]

    /// 5-stage bitterling lifecycle: mussel embryo → fry → juvenile →
    /// sub-adult → mature.
    ///
    /// Stage 1 is the species' single most remarkable fact rather than a
    /// generic egg phase. Bitterlings spawn **inside the gill chamber of a
    /// living freshwater mussel** — the female places eggs there through a
    /// long ovipositor — and the embryos develop inside the mollusc,
    /// protected, until they swim out as fry. The mussel is paid back: its
    /// own larvae clamp onto the fish and ride away. That mutual dependence
    /// is why draining a satoyama channel kills the fish twice over, and it
    /// deserves a segment of its own.
    private static let bitterlingStages: [GrowthStage] = [
        GrowthStage(id: "mussel-embryo", nameKey: "GrowthStage.MusselEmbryo"),
        GrowthStage(id: "fry",           nameKey: "GrowthStage.Fry"),
        GrowthStage(id: "juvenile",      nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult",     nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",        nameKey: "GrowthStage.Mature"),
    ]

    /// 5-stage koi lifecycle in the **nishikigoi hobby's own age classes**:
    /// hatchling → chigyo (稚魚, fry) → tosai (当歳, in its first year) →
    /// nisai (two-year-old) → sansai (three-year-old).
    ///
    /// This is the one ladder in the catalog that deliberately isn't the
    /// generic fish series, and the departure *is* the educational hook —
    /// these are the real terms breeders and shows use worldwide, untranslated,
    /// and they are the only thing that makes a koi tank read differently from
    /// a goldfish tank. `sansai` is terminal because that is the age a koi's
    /// pattern is considered set and it is judged as a serious show fish, not
    /// because the animal stops: koi live for decades.
    ///
    /// Localization follows the `leptocephalus` precedent — a technical term
    /// is adapted to each locale's orthography rather than translated away or
    /// left raw.
    private static let koiStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "chigyo",    nameKey: "GrowthStage.Chigyo"),
        GrowthStage(id: "tosai",     nameKey: "GrowthStage.Tosai"),
        GrowthStage(id: "nisai",     nameKey: "GrowthStage.Nisai"),
        GrowthStage(id: "sansai",    nameKey: "GrowthStage.Sansai"),
    ]

    /// 5-stage genji-firefly lifecycle: egg → larva → late instar → pupa →
    /// adult. The catalog's first **complete metamorphosis** — a holometabolous
    /// insect, not a growth series, so the stages are genuinely different
    /// animals rather than sizes of one.
    ///
    /// The larva is *aquatic*: it spends roughly nine months in clean flowing
    /// water eating *Semisulcospira* snails, then crawls out onto the bank to
    /// pupate in a chamber in the soil. Needing clean water **and** a managed
    /// bank is satoyama compressed into one animal. Splitting that long larval
    /// phase at the final instar is a real entomological distinction (larvae
    /// pass through about six) and is what gives the ladder a fifth drawable
    /// stage instead of one segment covering three quarters of the life.
    ///
    /// Worth knowing when the sprites are drawn: the eggs and the pupa glow
    /// too, not just the adult.
    private static let fireflyStages: [GrowthStage] = [
        GrowthStage(id: "egg",         nameKey: "GrowthStage.Egg"),
        GrowthStage(id: "larva",       nameKey: "GrowthStage.Larva"),
        GrowthStage(id: "late-instar", nameKey: "GrowthStage.LateInstar"),
        GrowthStage(id: "pupa",        nameKey: "GrowthStage.Pupa"),
        GrowthStage(id: "adult",       nameKey: "GrowthStage.Adult"),
    ]

    /// 7-stage Japanese giant salamander lifecycle: hatchling (yolk sac) →
    /// gilled larva → late larva → metamorph → juvenile → sub-adult → adult.
    /// Ties the snowflake moray for the longest ladder in the app and earns
    /// every segment: it hatches with a yolk sac, spends about three years as
    /// a larva with prominent external gills, and then genuinely metamorphoses
    /// — losing them — before a decades-long adulthood.
    ///
    /// Two things to keep straight when drawing it. *Andrias japonicus* is
    /// **not neotenic** (that is the axolotl, which keeps its gills for life),
    /// so the gill loss at `metamorph` is the ladder's visual turning point.
    /// But it does stay **fully aquatic** for life, so unlike the firefly it
    /// never leaves the tank.
    private static let giantSalamanderStages: [GrowthStage] = [
        GrowthStage(id: "hatchling",   nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "gilled-larva", nameKey: "GrowthStage.GilledLarva"),
        GrowthStage(id: "late-larva",  nameKey: "GrowthStage.LateLarva"),
        GrowthStage(id: "metamorph",   nameKey: "GrowthStage.Metamorph"),
        GrowthStage(id: "juvenile",    nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult",   nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",       nameKey: "GrowthStage.Adult"),
    ]

    static let catalog: [Species] = [
        // MARK: Freshwater (free)
        Species(
            id: "goldfish",
            theme: .freshwater,
            scientificName: "Carassius auratus",
            conservationStatus: .leastConcern,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "betta",
            theme: .freshwater,
            scientificName: "Betta splendens",
            conservationStatus: .vulnerable,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "guppy",
            theme: .freshwater,
            scientificName: "Poecilia reticulata",
            conservationStatus: .leastConcern,
            growthStages: livebearerFishStages,
            symbolPlaceholder: "fish.fill"
        ),

        // MARK: Tropical Reef (paid)
        Species(
            id: "clownfish",
            theme: .tropicalReef,
            scientificName: "Amphiprion ocellaris",
            conservationStatus: .leastConcern,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "blue-tang",
            theme: .tropicalReef,
            scientificName: "Paracanthurus hepatus",
            conservationStatus: .leastConcern,
            growthStages: larvalFishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "angelfish",
            theme: .tropicalReef,
            scientificName: "Pterophyllum scalare",
            conservationStatus: .leastConcern,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "seahorse",
            theme: .tropicalReef,
            scientificName: "Hippocampus kuda",
            conservationStatus: .vulnerable,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "octopus",
            theme: .tropicalReef,
            scientificName: "Octopus vulgaris",
            conservationStatus: .leastConcern,
            growthStages: octopusStages,
            symbolPlaceholder: "circle.hexagongrid.fill"
        ),
        // 7-stage species — the most stages in the v1 catalog. Snowflake
        // moray (Echidna nebulosa) is a popular reef-aquarium species and
        // a textbook example of the eel lifecycle, with the leaf-shaped
        // leptocephalus and transparent glass-eel phases as the visually
        // iconic developmental milestones.
        Species(
            id: "snowflake-moray",
            theme: .tropicalReef,
            scientificName: "Echidna nebulosa",
            conservationStatus: .leastConcern,
            growthStages: morayEelStages,
            symbolPlaceholder: "fish.fill"
        ),

        // MARK: Deep Sea (paid)
        Species(
            id: "anglerfish",
            theme: .deepSea,
            scientificName: "Melanocetus johnsonii",
            conservationStatus: .dataDeficient,
            growthStages: larvalFishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "viperfish",
            theme: .deepSea,
            scientificName: "Chauliodus sloani",
            conservationStatus: .leastConcern,
            growthStages: larvalFishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "gulper-eel",
            theme: .deepSea,
            scientificName: "Eurypharynx pelecanoides",
            conservationStatus: .leastConcern,
            growthStages: gulperEelStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "jellyfish",
            theme: .deepSea,
            scientificName: "Aurelia aurita",
            conservationStatus: .dataDeficient,
            growthStages: jellyfishStages,
            symbolPlaceholder: "circle.dotted"
        ),
        Species(
            id: "giant-squid",
            theme: .deepSea,
            scientificName: "Architeuthis dux",
            conservationStatus: .leastConcern,
            growthStages: squidStages,
            symbolPlaceholder: "fish.fill"
        ),

        // MARK: Satoyama (paid)
        //
        // The first non-ocean roster, and the most taxonomically varied in the
        // app: a crustacean, three ray-finned fishes, a reptile, an insect and
        // an amphibian. Seven distinct silhouettes, and exactly **one brown
        // species** (the salamander) so the grid never reads as a row of the
        // same animal in different sizes.
        //
        // `symbolPlaceholder` matters more here than anywhere else in the
        // catalog. For the fourteen marine species it is a defensive path
        // nothing hits, because their sprites all shipped; Satoyama's art is
        // still outstanding, so these symbols are what actually renders in the
        // tank, gallery and picker today. They are therefore chosen per
        // silhouette rather than defaulted to `fish.fill` — the roster's whole
        // pitch is that these are not all fish, and seven identical fish
        // glyphs would flatly contradict it on first sight.
        //
        // On the conservation badges: each is the assessment that is honestly
        // defensible for the species as a whole, with the sharper local story
        // left to the encyclopedia prose, which has room to be precise. Medaka
        // are a case in point — globally unthreatened (they are farmed
        // worldwide as a lab model and an ornamental) while Japan's own Red
        // List rates them Vulnerable after the rice-paddy collapse that is
        // this theme's entire thesis. A badge cannot hold both; the text can.
        Species(
            id: "freshwater-crab",
            theme: .satoyama,
            scientificName: "Geothelphusa dehaani",
            conservationStatus: .leastConcern,
            growthStages: directDevelopingCrabStages,
            // No crab glyph exists in SF Symbols; `ant.fill` is the only
            // many-legged arthropod silhouette available and reads far closer
            // than any fish.
            symbolPlaceholder: "ant.fill"
        ),
        Species(
            id: "medaka",
            theme: .satoyama,
            scientificName: "Oryzias latipes",
            conservationStatus: .leastConcern,
            growthStages: medakaStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "japanese-pond-turtle",
            theme: .satoyama,
            scientificName: "Mauremys japonica",
            conservationStatus: .nearThreatened,
            growthStages: pondTurtleStages,
            symbolPlaceholder: "tortoise.fill"
        ),
        Species(
            id: "rosy-bitterling",
            theme: .satoyama,
            scientificName: "Rhodeus ocellatus",
            conservationStatus: .leastConcern,
            growthStages: bitterlingStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "koi",
            theme: .satoyama,
            // Modern taxonomy places nishikigoi on the Amur carp, **not** the
            // European common carp (*C. carpio*) they are still routinely
            // filed under. Worth getting right in a theme whose selling point
            // is that the biology is real.
            scientificName: "Cyprinus rubrofuscus",
            conservationStatus: .leastConcern,
            growthStages: koiStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "genji-firefly",
            theme: .satoyama,
            scientificName: "Luciola cruciata",
            // Unassessed by the IUCN, which `.dataDeficient` states honestly;
            // local populations have declined sharply with stream
            // canalisation, which the encyclopedia entry says properly.
            conservationStatus: .dataDeficient,
            growthStages: fireflyStages,
            // Fireflies are beetles, so the ladybug glyph is not a
            // near-enough approximation — it is the right order.
            symbolPlaceholder: "ladybug.fill"
        ),
        // 7-stage species — ties the snowflake moray for the longest ladder
        // in the catalog, and the only amphibian.
        Species(
            id: "giant-salamander",
            theme: .satoyama,
            scientificName: "Andrias japonicus",
            conservationStatus: .vulnerable,
            growthStages: giantSalamanderStages,
            symbolPlaceholder: "lizard.fill"
        ),
    ]
}

extension DependencyValues {

    public var speciesRepository: any SpeciesRepository & Sendable {
        get { self[SpeciesRepositoryKey.self] }
        set { self[SpeciesRepositoryKey.self] = newValue }
    }

    public enum SpeciesRepositoryKey: DependencyKey {
        public static let liveValue: any SpeciesRepository & Sendable = BundledSpeciesRepository()
    }
}
