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

    /// How many species the bundled catalog ships.
    ///
    /// A build-time fact rather than a runtime lookup, which is why it is a
    /// static and not something read through `@Dependency`. The paywall
    /// interpolates it into the premium tier's feature list, and reaching it
    /// through the dependency system meant every construction site of
    /// `PaywallFeature.State` - including the ones in Stats, Settings, Tank
    /// and Gallery that only present the sheet - had to have a species
    /// repository in scope. Several of those build the state outside any
    /// `withDependencies` context, where no override can reach.
    ///
    /// Injecting a different count is still possible where it is genuinely
    /// wanted: `PaywallFeature.State.init` takes it as a defaulted parameter.
    public static let catalogCount: Int = catalog.count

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
    // (jellyfish) ship at more. The steps bar's segment count is per-tank
    // (`Tank.growthSegmentsPerBar` snapshots `species.stageCount - 1` at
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
    /// piranha, and any other species that follows the textbook egg-laying
    /// pattern without a distinct prolonged larval phase.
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
    /// form that drifts for months) → a transparent post-metamorphic eel,
    /// eel-shaped and swimming actively → the same animal once it takes on
    /// pigment and settles onto the reef → juvenile (pattern emerging,
    /// recognizably moray) → sub-adult → mature. Real moray (Muraenidae)
    /// lifecycles do span this many distinct visual stages, with eels
    /// famously having the longest larval phase of any v1 species.
    ///
    /// **Stages 3 and 4 are the one place in the catalog where the id and the
    /// display name deliberately disagree, and the disagreement is a fix.**
    /// The ids are `glass-eel` and `elver`, which are *Anguillidae* fishery
    /// terms: a glass eel is the transparent stage arriving at the coast and
    /// an elver the pigmented one ascending rivers. A moray is marine for
    /// life and does neither, so those names were wrong on the screen — the
    /// localized strings now read "transparent" and "pigmented",
    /// which is what the two sprites actually show and what the description
    /// above always said. The ids stay because they are frozen once a species
    /// ships and because they are the sprite-asset suffixes
    /// (`snowflake-moray-glass-eel`, `snowflake-moray-elver`), both of which
    /// have shipped art. Do not "restore" the display strings to match the
    /// ids; the ids are the thing that is off, and they are the half that
    /// cannot move.
    private static let morayEelStages: [GrowthStage] = [
        GrowthStage(id: "yolk-sac-larva", nameKey: "GrowthStage.YolkSacLarva"),
        GrowthStage(id: "leptocephalus",  nameKey: "GrowthStage.Leptocephalus"),
        GrowthStage(id: "glass-eel",      nameKey: "GrowthStage.GlassEel"),
        GrowthStage(id: "elver",          nameKey: "GrowthStage.Elver"),
        GrowthStage(id: "juvenile",       nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult",      nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",         nameKey: "GrowthStage.Mature"),
    ]

    // MARK: Tropical Reef growth-stage tables
    //
    // Each of the reef's two later additions fills a bar density the theme
    // never had: a 6-stage crustacean, the roster's first animal that is
    // neither a fish nor a cephalopod, and a 4-stage live-bearing shark, its
    // first cartilaginous one. Together they take the theme to
    // 3 / 4 / 5 / 5 / 5 / 6 / 7 — every density the app ships, in a single
    // roster. No other theme covers all five.

    /// 6-stage stomatopod lifecycle: pseudozoea → erichthus → post-larva →
    /// juvenile → sub-adult → adult.
    ///
    /// **The two larval names are the textbook sequence for this animal, not a
    /// split invented to reach six.** Stomatopod larvae fall into antizoea or
    /// pseudozoea types, which develop into erichthus or alima larvae;
    /// *Odontodactylus* is a gonodactyloid, so pseudozoea → erichthus is
    /// precisely its pair. Both phases are planktonic, transparent and
    /// enormous-eyed, and the raptorial club develops visibly across them,
    /// which is the through-line a sprite can draw. Same move the moray's
    /// `leptocephalus → glass-eel → elver` makes: the technical larval names
    /// *are* the educational payload, and collapsing them to a generic `larva`
    /// throws away the only part of the ladder worth reading.
    ///
    /// Terminal `adult` rather than `mature`, on the Amazon precedent: the last
    /// transition finishes the club and the adult coloration, so it is not the
    /// same animal at breeding size.
    private static let mantisShrimpStages: [GrowthStage] = [
        GrowthStage(id: "pseudozoea", nameKey: "GrowthStage.Pseudozoea"),
        GrowthStage(id: "erichthus",  nameKey: "GrowthStage.Erichthus"),
        GrowthStage(id: "post-larva", nameKey: "GrowthStage.PostLarva"),
        GrowthStage(id: "juvenile",   nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult",  nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",      nameKey: "GrowthStage.Adult"),
    ]

    /// 4-stage requiem-shark lifecycle: pup → juvenile → sub-adult → adult.
    ///
    /// Placental viviparity, so there is no egg and no larva to draw: a pup
    /// arrives as a complete miniature shark, the same shape of ladder the
    /// river stingray has. It runs one stage longer than the ray's because a
    /// blacktip reef shark takes four to five years to mature and the sub-adult
    /// is a real, drawable phase — the fins lengthen and the black tips sharpen
    /// against the pale margin below them well before the animal is grown.
    ///
    /// **`pup` reuses the ray's stage id but not its localization key**, which
    /// is the one place in the catalog those two fields diverge. Several
    /// languages have no generic word for a live-born young and name the animal
    /// instead — German *Jungrochen*, Japanese 稚エイ, Chinese 幼鳐 all say
    /// *young ray* — so pointing a shark at `GrowthStage.Pup` would misname it
    /// in four of the nine catalogs. The alternative, generalizing the ray's
    /// translations to *young animal*, degrades five correct strings to serve
    /// one species. The id stays `pup` because it is also the sprite-asset
    /// suffix, and it is already namespaced by the species (`…-pup`).
    private static let reefSharkStages: [GrowthStage] = [
        GrowthStage(id: "pup",       nameKey: "GrowthStage.SharkPup"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
    ]

    // MARK: Deep Sea growth-stage tables
    //
    // The theme's two later additions are both invertebrate-adjacent answers to
    // a roster that was three toothy predators, a jellyfish and a squid. They
    // deliberately stay off seven stages: `TropicalReefCatalogTests` asserts
    // that the reef is the *only* theme handing a player every bar density the
    // app ships, and that claim is the reef's, on the theme that fronts the
    // paywall.

    /// 5-stage holothurian lifecycle: auricularia → doliolaria → pentactula →
    /// juvenile → adult.
    ///
    /// The three larval names are the textbook echinoderm sequence, and each
    /// one is a different animal to draw: the **auricularia** is a transparent,
    /// bilaterally symmetrical larva wrapped in a single convoluted ciliated
    /// band and looks nothing like a sea cucumber; the **doliolaria** has
    /// rearranged that band into three to five transverse rings around a
    /// barrel; the **pentactula** puts out its first five feeding tentacles and
    /// settles to the bottom, which is the frame where it becomes recognisably
    /// a holothurian. Collapsing them into a generic `larva` throws away the
    /// most dramatic ladder in the catalog.
    ///
    /// **Caveat worth keeping, and it has a specific shape.** *Scotoplanes*
    /// development has not been observed directly - nothing has watched one
    /// spawn six kilometers down - so this is the holothurian pattern applied
    /// to an elasipodid rather than a species-specific observation. The
    /// particular risk is lecithotrophy: a yolk-fed, non-feeding holothurian
    /// larva can skip the auricularia outright and go from gastrula straight to
    /// a doliolaria-type form, and deep-sea species commonly do. So stage 1 is
    /// the part most likely to be wrong. It stays because no one has observed
    /// the alternative either, and because the ladder is a set of drawable
    /// frames rather than a claim about an individual animal - the same
    /// coarse-graining the giant squid's ladder makes, which is also why this
    /// one stops at five rather than splitting the larval phases further.
    ///
    /// Terminal `adult` rather than `mature`, on the Amazon precedent: the last
    /// transition is the enlarged tube feet reaching full length and the animal
    /// lifting clear of the mud, which is a change of body plan rather than the
    /// same animal at breeding size.
    private static let seaPigStages: [GrowthStage] = [
        GrowthStage(id: "auricularia", nameKey: "GrowthStage.Auricularia"),
        GrowthStage(id: "doliolaria",  nameKey: "GrowthStage.Doliolaria"),
        GrowthStage(id: "pentactula",  nameKey: "GrowthStage.Pentactula"),
        GrowthStage(id: "juvenile",    nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "adult",       nameKey: "GrowthStage.Adult"),
    ]

    /// 4-stage deep-sea sculpin lifecycle: hatchling → juvenile → sub-adult →
    /// adult.
    ///
    /// Psychrolutids guard benthic egg nests, but what happens after the eggs
    /// hatch is essentially undocumented at 1,000 m - so the ladder is coarse
    /// on purpose, exactly as the giant squid's is, rather than borrowing the
    /// pelagic larval phase its shallow-water cottoid relatives have. Reaching
    /// five by adding a speculative `larva` would also make this the *third*
    /// species in the theme on `larvalFishStages`, which is the opposite of
    /// what a new species is for.
    ///
    /// What the four sprites draw is the gelatinisation: a firm little sculpin
    /// with a normal fish's skin becomes a low-density, loose-skinned drifter
    /// with barely any muscle in it. That progression is the species, and it is
    /// the reason the ladder needs four frames rather than three.
    ///
    /// Terminal `adult`, matching its two short-laddered neighbours in the
    /// theme (the gulper eel and the giant squid) rather than the generic
    /// fish series' `mature`.
    private static let blobfishStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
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
    ///
    /// **Stage 2 keeps the id `larva` but not the fishes' key.**
    /// `GrowthStage.Larva` belongs to the larval fish (blue tang, anglerfish,
    /// viperfish, electric eel), and Japanese and Chinese have no word that
    /// covers both: a fish larva is 幼生, an insect's is 幼虫 - the word this
    /// ladder's own next stage is built on (終齢幼虫, 末龄幼虫). Borrowing the
    /// fish key read 幼生 then 終齢幼虫 in one ladder, so the firefly points at
    /// `GrowthStage.InsectLarva` instead, the same move as the shark's pup.
    /// The id cannot follow: it is the sprite suffix (`genji-firefly-larva`)
    /// and an analytics value. Tanks and gallery records saved while the
    /// firefly still borrowed the fish key are moved across when they decode,
    /// by `Species.repointedStageKeys`.
    private static let fireflyStages: [GrowthStage] = [
        GrowthStage(id: "egg",         nameKey: "GrowthStage.Egg"),
        GrowthStage(id: "larva",       nameKey: "GrowthStage.InsectLarva"),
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

    // MARK: Amazon growth-stage tables
    //
    // Two of the six below terminate on `adult` where the generic fish ladder
    // terminates on `mature`, and that is not a stylistic wobble: `mature` reads
    // as "grown to breeding size and still the same animal", which is right for
    // a goldfish and wrong for a species whose last transition is a change of
    // body plan. An arowana that has absorbed its yolk sac, an eel that has
    // finished developing its electric organ and a frog that has left the water
    // are all *adults* in a way the word `mature` undersells.

    /// 3-stage river-stingray lifecycle: pup → juvenile → adult. *Potamotrygon*
    /// are live-bearers — matrotrophic, in fact, the pups nourished by uterine
    /// secretions rather than a yolk — so there is no egg and no larva to draw,
    /// and a pup emerges as a fully-formed miniature of the adult disc.
    ///
    /// The short ladder is a pacing choice as much as a biological one: at two
    /// growth segments it gives the roster its "two big punches" rhythm (20,000
    /// steps per advance on a first tank) against the arapaima's and the frog's
    /// five.
    private static let stingrayStages: [GrowthStage] = [
        GrowthStage(id: "pup",      nameKey: "GrowthStage.Pup"),
        GrowthStage(id: "juvenile", nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "adult",    nameKey: "GrowthStage.Adult"),
    ]

    /// 4-stage boto lifecycle: calf → juvenile → sub-adult → adult — the
    /// standard cetacean ladder, and the app's only mammal.
    ///
    /// The visible payoff is colour rather than shape: *Inia geoffrensis* is
    /// born grey and pinkens with age, so much of the pink comes from scar
    /// tissue on the males that fight. The ladder is the one place in the
    /// catalog where the last two steps are almost entirely a hue change.
    private static let riverDolphinStages: [GrowthStage] = [
        GrowthStage(id: "calf",      nameKey: "GrowthStage.Calf"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
    ]

    /// 5-stage electric-eel lifecycle: hatchling → larva → juvenile →
    /// sub-adult → adult. Shares its first four ids with `larvalFishStages` and
    /// then diverges on the terminal one, so it is a table of its own rather
    /// than a reuse.
    ///
    /// The divergence is the point of the animal: the electric organs develop
    /// through the juvenile phase, and an adult *Electrophorus voltai* discharges
    /// at up to 860 volts — the strongest bioelectric output measured in any
    /// animal. "Fully developed weapon" is what `adult` says here.
    private static let electricEelStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "larva",     nameKey: "GrowthStage.Larva"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
    ]

    /// 5-stage silver-arowana lifecycle: yolk-sac fry → fry → juvenile →
    /// sub-adult → adult.
    ///
    /// Stage 1 is the rosy-bitterling move — the species' most remarkable fact
    /// used as a drawable stage rather than a generic egg. The father
    /// mouthbroods the clutch for roughly two months, and the fry he finally
    /// releases still carry a **yolk sac larger than their own heads**, which
    /// they swim around with while it is absorbed. That lopsided silhouette is
    /// unmistakable and is worth a segment.
    ///
    /// Deliberately *not* the brooded egg: that stage cannot be drawn without
    /// putting the father in frame, and the tank stars exactly one creature.
    /// `yolk-sac-fry` is also distinct from the moray's `yolk-sac-larva` — the
    /// two animals are at genuinely different developmental points and the
    /// sprites share nothing, so collapsing the ids to save a localization key
    /// would misname one of them.
    private static let arowanaStages: [GrowthStage] = [
        GrowthStage(id: "yolk-sac-fry", nameKey: "GrowthStage.YolkSacFry"),
        GrowthStage(id: "fry",          nameKey: "GrowthStage.Fry"),
        GrowthStage(id: "juvenile",     nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult",    nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",        nameKey: "GrowthStage.Adult"),
    ]

    /// 6-stage arapaima lifecycle: hatchling → head-gland larva → fingerling →
    /// juvenile → sub-adult → adult.
    ///
    /// Stage 2 is real biology and not padding. Arapaima young shoal in a tight
    /// cloud directly **above the father's head**, feeding on a white
    /// pheromone-bearing secretion released from glands in his skull that both
    /// nourishes them and holds the shoal together. It is one of the strangest
    /// parental-care systems in fresh water and it is the arapaima's answer to
    /// the arowana's mouthbrooding — two giant osteoglossids solving the same
    /// problem in opposite directions, which is why they sit in one roster.
    ///
    /// `fingerling` is the aquaculture term, and the right one: arapaima are
    /// farmed across Amazonia and that is the word the fisheries use for the
    /// stage between the shoal breaking up and a recognisable young fish.
    private static let arapaimaStages: [GrowthStage] = [
        GrowthStage(id: "hatchling",        nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "head-gland-larva", nameKey: "GrowthStage.HeadGlandLarva"),
        GrowthStage(id: "fingerling",       nameKey: "GrowthStage.Fingerling"),
        GrowthStage(id: "juvenile",         nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult",        nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",            nameKey: "GrowthStage.Adult"),
    ]

    /// 6-stage mimic-poison-frog lifecycle: egg → tadpole → hind-limb tadpole →
    /// four-limb tadpole → froglet → adult. The catalog's second **complete
    /// metamorphosis** after the genji firefly, and the densest ladder Amazon
    /// ships.
    ///
    /// Splitting the tadpole across three segments is the honest encoding of an
    /// anuran, not a way to reach six: hind limbs emerge well before forelimbs,
    /// and the froglet that climbs out still carries a stub of tail. Those are
    /// the three moments anyone who has watched a pond can name.
    ///
    /// *Ranitomeya imitator* also happens to be the textbook case of Müllerian
    /// mimicry in a vertebrate and one of the very few **monogamous** amphibians
    /// — the pair raise tadpoles one at a time in separate bromeliad pools, the
    /// female feeding each on unfertilised eggs. Encyclopedia material, but it
    /// is why this frog and not a commoner dendrobatid.
    ///
    /// **The adult leaves the water, exactly as the firefly's does.** That lives
    /// in the stage-6 sprite (the frog on a bromeliad leaf above the surface)
    /// and in nothing else — do not branch `TankScene` for it.
    private static let poisonFrogStages: [GrowthStage] = [
        GrowthStage(id: "egg",                nameKey: "GrowthStage.Egg"),
        GrowthStage(id: "tadpole",            nameKey: "GrowthStage.Tadpole"),
        GrowthStage(id: "hind-limb-tadpole",  nameKey: "GrowthStage.HindLimbTadpole"),
        GrowthStage(id: "four-limb-tadpole",  nameKey: "GrowthStage.FourLimbTadpole"),
        GrowthStage(id: "froglet",            nameKey: "GrowthStage.Froglet"),
        GrowthStage(id: "adult",              nameKey: "GrowthStage.Adult"),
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
        // The angelfish used to sit here and now lives under `.amazon` — see
        // the note on that roster.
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
        // The reef's first crustacean, and the roster's answer to being four
        // fish and a cephalopod. Six stages makes it the reef's densest
        // cadence outside the moray, and `ant.fill` follows the freshwater
        // crab: an arthropod glyph for an arthropod, which is as close as the
        // symbol set gets.
        Species(
            id: "mantis-shrimp",
            theme: .tropicalReef,
            scientificName: "Odontodactylus scyllarus",
            conservationStatus: .notEvaluated,
            growthStages: mantisShrimpStages,
            symbolPlaceholder: "ant.fill"
        ),
        // *Carcharhinus melanopterus*, not *C. limbatus* — the blacktip reef
        // shark and the blacktip shark are different animals sharing most of a
        // name, which is why the id carries `reef`. Vulnerable is its real
        // 2020 IUCN assessment rather than decoration, and `fish.fill` is
        // honest here rather than a compromise: a shark is a fish, unlike the
        // river dolphin wearing the same glyph.
        Species(
            id: "blacktip-reef-shark",
            theme: .tropicalReef,
            scientificName: "Carcharhinus melanopterus",
            conservationStatus: .vulnerable,
            growthStages: reefSharkStages,
            symbolPlaceholder: "fish.fill"
        ),

        // MARK: Deep Sea (paid)
        Species(
            id: "anglerfish",
            theme: .deepSea,
            scientificName: "Melanocetus johnsonii",
            conservationStatus: .leastConcern,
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
            conservationStatus: .notEvaluated,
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
        // The theme's two later additions, and both are counter-programming.
        // Deep Sea shipped as three toothy predators plus a jellyfish and a
        // squid, which on the paywall's gallery grid reads as a monster
        // cabinet rather than a set of creatures anyone wants to raise. A sea
        // pig and a blobfish are the two most-recognised *charming* animals the
        // biome has, and neither is a fourth set of teeth.
        //
        // The sea pig is also the app's **first echinoderm** - an eighth
        // non-fish class, and the theme's first animal that is neither fish,
        // cnidarian nor cephalopod. `oval.fill` follows the octopus's
        // `circle.hexagongrid.fill` and the river stingray's `diamond.fill`: a
        // shape standing in for a creature, which is what the symbol set offers
        // for a plump barrel on stilts.
        Species(
            id: "sea-pig",
            theme: .deepSea,
            scientificName: "Scotoplanes globosa",
            conservationStatus: .notEvaluated,
            growthStages: seaPigStages,
            symbolPlaceholder: "oval.fill"
        ),
        // *Psychrolutes marcidus*. `fish.fill` is honest here rather than a
        // compromise - a blobfish is a sculpin, and the famous blob is what
        // decompression does to one in a trawl net, not what it looks like at
        // depth. The sprites draw the living animal; the photograph is the
        // encyclopedia entry's job to take apart.
        Species(
            id: "blobfish",
            theme: .deepSea,
            scientificName: "Psychrolutes marcidus",
            conservationStatus: .notEvaluated,
            growthStages: blobfishStages,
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
        // catalog. The freshwater crab and pond turtle now have shipped art,
        // but these symbols remain the live path for Satoyama's other five
        // species. They are therefore chosen per silhouette rather than
        // defaulted to `fish.fill` — the roster's whole pitch is that these are
        // not all fish, and identical fish glyphs would contradict it on sight.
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
            // Assessed Data Deficient in 2013 and not revisited since. The
            // species is widespread and widely introduced outside its native
            // range, which is what makes `.leastConcern` the tempting guess —
            // but the assessment never resolved the range-wide picture, and the
            // badge can only report what the Red List actually says.
            conservationStatus: .dataDeficient,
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
            // Unassessed by the IUCN, so `.notEvaluated` rather than
            // `.dataDeficient` — nobody has assessed it, as opposed to having
            // assessed it and come up short. Local populations have declined
            // sharply with stream canalisation, which the entry says properly.
            conservationStatus: .notEvaluated,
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

        // MARK: Amazon (paid)
        //
        // The largest roster in the app at eight, and the second non-ocean one.
        // Four animal classes — a cartilaginous fish, five bony fishes, a mammal
        // and an amphibian — with the boto the only mammal Pixfin ships and the
        // stingray the only elasmobranch.
        //
        // **The angelfish heads it, and its presence here is a correction.**
        // *Pterophyllum scalare* is a South American cichlid; it shares a common
        // name with the saltwater angelfishes (Pomacanthidae) and nothing else,
        // which the Encyclopedia entry already said in as many words while the
        // catalog filed it under Tropical Reef. Only `theme` changed — the id,
        // the ladder and every shipped sprite, hero card, photo and localized
        // string are untouched, and an archived reef angelfish keeps rendering
        // because a `GalleryRecord` persists the species id and re-reads the
        // theme from this catalog. Tropical Reef drops to five.
        //
        // `symbolPlaceholder` is the *live* rendering path for the other seven
        // until the art lands, so the two non-fish and the eel are given their
        // own silhouettes rather than defaulting to `fish.fill`. The three that
        // do take `fish.fill` are genuinely fish and nothing in the symbol set
        // gets closer.
        Species(
            id: "angelfish",
            theme: .amazon,
            scientificName: "Pterophyllum scalare",
            conservationStatus: .leastConcern,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "river-stingray",
            theme: .amazon,
            scientificName: "Potamotrygon motoro",
            // Widespread and heavily traded for the aquarium hobby, and the
            // IUCN has not resolved what that pressure amounts to. `.leastConcern`
            // would overstate what is actually known.
            conservationStatus: .leastConcern,
            growthStages: stingrayStages,
            // No ray glyph exists. A rhombus is the disc's actual outline, and a
            // shape stands in for a creature here on the same precedent that put
            // `circle.hexagongrid.fill` on the octopus and `circle.dotted` on the
            // jellyfish — closer than any animal in the set.
            symbolPlaceholder: "diamond.fill"
        ),
        Species(
            id: "river-dolphin",
            theme: .amazon,
            scientificName: "Inia geoffrensis",
            conservationStatus: .endangered,
            growthStages: riverDolphinStages,
            // The one placeholder in this roster that is a known compromise: the
            // symbol set has no cetacean, and the single feature that separates
            // one from a fish — a horizontal fluke — is not drawable in any
            // available glyph. A dolphin does at least read as a large fish in
            // silhouette, which is more than `pawprint.fill` or `bird.fill` would
            // manage, so this is the least-wrong option rather than a default.
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "piranha",
            theme: .amazon,
            scientificName: "Pygocentrus nattereri",
            conservationStatus: .leastConcern,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "electric-eel",
            theme: .amazon,
            // *E. voltai* rather than the long-assumed *E. electricus*: the genus
            // was split in 2019 and this is the strongest-discharging of the
            // three, which is the animal everyone actually means.
            scientificName: "Electrophorus voltai",
            // Described in 2019 and not yet assessed.
            conservationStatus: .leastConcern,
            growthStages: electricEelStages,
            // A bolt rather than `fish.fill`, on two counts. It is the one thing
            // every person already knows about this animal, so it reads instantly
            // at cell size; and without it the roster would render four identical
            // fish glyphs in a row, which is the flat grid the per-silhouette rule
            // exists to prevent. The cost is that a lightning bolt can read as UI
            // chrome — acceptable next to the species name, and it goes away the
            // moment the sprites ship.
            symbolPlaceholder: "bolt.fill"
        ),
        Species(
            id: "silver-arowana",
            theme: .amazon,
            scientificName: "Osteoglossum bicirrhosum",
            conservationStatus: .leastConcern,
            growthStages: arowanaStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "arapaima",
            theme: .amazon,
            scientificName: "Arapaima gigas",
            // Assessed Data Deficient and left there for decades, which is itself
            // the story: it is one of the largest freshwater fish alive and is
            // locally fished out across much of its range, but the range-wide
            // data to call it threatened has never been gathered. The badge can
            // only say what is known; the encyclopedia entry has room for the
            // rest.
            conservationStatus: .dataDeficient,
            growthStages: arapaimaStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "poison-frog",
            theme: .amazon,
            scientificName: "Ranitomeya imitator",
            conservationStatus: .leastConcern,
            growthStages: poisonFrogStages,
            // There is no anuran glyph, so this reuses the salamander's tetrapod
            // silhouette — four legs and a body is the closest the set gets, tail
            // notwithstanding. Same reasoning that put `ant.fill` on a crab: the
            // right rough shape beats a technically-unrelated one.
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
