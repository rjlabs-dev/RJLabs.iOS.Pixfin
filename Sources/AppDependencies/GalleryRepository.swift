import Dependencies
import Foundation
import Models
import Sharing
import Synchronization

public protocol GalleryRepository: Sendable {
    /// Returns the user's lifetime gallery, sorted newest-matured first.
    func records() async -> [GalleryRecord]
}

/// Live `GalleryRepository` backed by the `@Shared(.galleryRecords)` slice.
///
/// This implementation is read-only on purpose: the gallery itself is a
/// pure view of the archived-tank list. Tank's archive flow (when it ships)
/// is the only writer — it'll mutate the same `@Shared` slice via
/// `state.$galleryRecords.withLock { $0.append(...) }` from inside its own
/// reducer, never through this repository. Keeping the protocol read-only
/// also fits the no-destructive-actions rule: there's no `delete(id:)` — a
/// matured creature stays in the gallery permanently.
public struct GalleryRepositoryImpl: GalleryRepository, Sendable {

    @Shared(.galleryRecords) private var galleryRecords: [GalleryRecord]

    public init() {}

    public func records() async -> [GalleryRecord] {
        galleryRecords.sorted { $0.completedAt > $1.completedAt }
    }
}

extension DependencyValues {

    public var galleryRepository: any GalleryRepository & Sendable {
        get { self[GalleryRepositoryKey.self] }
        set { self[GalleryRepositoryKey.self] = newValue }
    }

    public enum GalleryRepositoryKey: DependencyKey {
        // Reads the real archived-tank list from the `@Shared(.galleryRecords)`
        // slice in every configuration.
        public static let liveValue: any GalleryRepository & Sendable = GalleryRepositoryImpl()
    }
}

/// In-memory `GalleryRepository` seeded with 44 fixed-date records covering
/// every one of the 32 catalog species. Seven species are raised more than once -
/// see the `Repeat raisings` block above `Goldie` for the distribution and why
/// it is lopsided - and the other 25 have one record per
/// bundled species - all 32 - so dev runs and snapshot tests have a stable
/// gallery that exercises every creature's mature sprite.
///
/// The seed spans all five themes and every non-fish class in the roster
/// (octopus + giant squid cephalopods, jellyfish cnidarian, Satoyama's
/// crustacean, reptile, insect and amphibian, and Amazon's elasmobranch,
/// mammal and anuran) so every sprite path is covered. It uses descending
/// `tankOrdinal` 32 → 1 - newest first, so Deep Sea's two late additions head
/// the roster - with step totals scaled at roughly 10k/day over each tank's
/// length. Fixed
/// `Date(timeIntervalSince1970:)` constants keep the rendered captions
/// ("[species] · [N] days") and the newest-first sort deterministic across
/// runs.
///
/// **Every cell renders a real sprite.** For a long stretch it did not, and an
/// `illustratedSeed` filter existed to hand the marketing surfaces the subset
/// that had artwork. Every one of the 32 species now ships a full stage ladder
/// plus a hero card, so that subset is simply the seed and the filter is gone:
/// read `seed` everywhere.
public final class MockGalleryRepository: GalleryRepository, Sendable {

    /// Anchor: 2026-05-01 00:00 UTC. All seed records' `completedAt` /
    /// `startedAt` are derived from this anchor by integer-day offsets.
    private static let anchor = Date(timeIntervalSince1970: 1_778_025_600)
    private static let secondsPerDay: TimeInterval = 86_400

    public static let seed: [GalleryRecord] = [
        // Amazon — seven tanks that headed the dev gallery until the reef's two
        // additions landed above them, exactly as this theme once displaced
        // Satoyama. Names follow the roster's habit of reaching for the local
        // vocabulary rather than translating it away (the same call the koi's
        // `sansai` makes). **Encantado** is the boto
        // encantado, the Amazonian legend of the river dolphin that steps ashore
        // as a man at night; **Iara** is the water siren of the same tradition;
        // **Poraquê** is the Tupi name Brazil uses for the electric eel;
        // **Varadero** is the orange-headed morph of *Ranitomeya imitator* and
        // the Peruvian town it is named for, hobby vocabulary like Kohaku; and
        // **Prata**, **Pérola** and **Rubi** are colour names in Momo's register
        // (the ocellate stingray is sold as the pearl ray).
        //
        // **Three of these were renamed once the Portuguese species names were
        // written.** The arapaima, the arowana and the stingray were first
        // called Pirarucu, Aruanã and Arraia — which are precisely what those
        // species are *called* in Brazilian Portuguese, so a `pt` gallery cell
        // read "Pirarucu" over the caption "Pirarucu · 13 dias". A pet name has
        // to be a name, not the animal's own word for itself, and that is only
        // visible once the locale is authored.
        //
        // Note what is *not* here: the angelfish. It already had a record long
        // before the biology correction moved it into this theme, so it keeps
        // its place further down the list — and it is the only Amazon cell in
        // the dev gallery that renders a real sprite rather than a placeholder.
        // Deep Sea - the two newest tanks, and the reason this theme now heads
        // the dev gallery the way the reef did before it. **Spud** is the sea
        // pig, which is a potato on stilts before it is anything else, and
        // **Pudding** the blobfish, for the obvious reason and because the name
        // has to survive the sprite eventually replacing the placeholder: at
        // depth the animal is a perfectly ordinary sculpin, so a name leaning on
        // the trawl-deck photograph would stop fitting the moment the art lands.
        record(
            id: "0a000000-0000-0000-0000-000000000032",
            tankID: "0b000000-0000-0000-0000-000000000032",
            ordinal: 32,
            name: "Spud",
            speciesID: "sea-pig",
            theme: .deepSea,
            completedDaysAgo: 1,
            daysToComplete: 10,
            totalSteps: 89_700,
            seed: 0x0000_0000_0000_0020
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000031",
            tankID: "0b000000-0000-0000-0000-000000000031",
            ordinal: 31,
            name: "Pudding",
            speciesID: "blobfish",
            theme: .deepSea,
            completedDaysAgo: 2,
            daysToComplete: 11,
            totalSteps: 104_200,
            seed: 0x0000_0000_0000_001F
        ),
        // Tropical Reef - displaced off the top of the dev gallery by Deep Sea,
        // exactly as this pair once displaced Amazon. Reef pet names stay warm
        // English (Sunny, Noodle, Pegasus) rather than local vocabulary, which
        // is a Satoyama and Amazon habit: **Rocky** is the puncher living in the
        // rubble, **Domino** the black-on-pale fin tips.
        record(
            id: "0a000000-0000-0000-0000-000000000030",
            tankID: "0b000000-0000-0000-0000-000000000030",
            ordinal: 30,
            name: "Domino",
            speciesID: "blacktip-reef-shark",
            theme: .tropicalReef,
            completedDaysAgo: 3,
            daysToComplete: 9,
            totalSteps: 83_500,
            seed: 0x0000_0000_0000_001E
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000029",
            tankID: "0b000000-0000-0000-0000-000000000029",
            ordinal: 29,
            name: "Rocky",
            speciesID: "mantis-shrimp",
            theme: .tropicalReef,
            completedDaysAgo: 4,
            daysToComplete: 12,
            totalSteps: 68_400,
            seed: 0x0000_0000_0000_001D
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000028",
            tankID: "0b000000-0000-0000-0000-000000000028",
            ordinal: 28,
            name: "Encantado",
            speciesID: "river-dolphin",
            theme: .amazon,
            completedDaysAgo: 5,
            daysToComplete: 11,
            totalSteps: 114_700,
            seed: 0x0000_0000_0000_001C
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000027",
            tankID: "0b000000-0000-0000-0000-000000000027",
            ordinal: 27,
            name: "Iara",
            speciesID: "arapaima",
            theme: .amazon,
            completedDaysAgo: 12,
            daysToComplete: 13,
            totalSteps: 135_200,
            seed: 0x0000_0000_0000_001B
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000026",
            tankID: "0b000000-0000-0000-0000-000000000026",
            ordinal: 26,
            name: "Poraquê",
            speciesID: "electric-eel",
            theme: .amazon,
            completedDaysAgo: 21,
            daysToComplete: 10,
            totalSteps: 103_900,
            seed: 0x0000_0000_0000_001A
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000025",
            tankID: "0b000000-0000-0000-0000-000000000025",
            ordinal: 25,
            name: "Prata",
            speciesID: "silver-arowana",
            theme: .amazon,
            completedDaysAgo: 30,
            daysToComplete: 9,
            totalSteps: 94_600,
            seed: 0x0000_0000_0000_0019
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000024",
            tankID: "0b000000-0000-0000-0000-000000000024",
            ordinal: 24,
            name: "Pérola",
            speciesID: "river-stingray",
            theme: .amazon,
            completedDaysAgo: 39,
            daysToComplete: 7,
            totalSteps: 72_800,
            seed: 0x0000_0000_0000_0018
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000023",
            tankID: "0b000000-0000-0000-0000-000000000023",
            ordinal: 23,
            name: "Varadero",
            speciesID: "poison-frog",
            theme: .amazon,
            completedDaysAgo: 47,
            daysToComplete: 12,
            totalSteps: 125_100,
            seed: 0x0000_0000_0000_0017
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000022",
            tankID: "0b000000-0000-0000-0000-000000000022",
            ordinal: 22,
            name: "Rubi",
            speciesID: "piranha",
            theme: .amazon,
            completedDaysAgo: 54,
            daysToComplete: 8,
            totalSteps: 83_400,
            seed: 0x0000_0000_0000_0016
        ),

        // Satoyama — the seven tanks before those. Names follow the marine
        // roster's registers: a mythic one
        // (Kappa, the water yokai; Hanzaki, the real folk name for the giant
        // salamander), a colour one (Momo, peach, for the rosy bitterling),
        // and small playful ones (Sawa, Mame). Kohaku is the classic
        // red-and-white nishikigoi variety, matching the theme's habit of
        // using the hobby's own vocabulary.
        record(
            id: "0a000000-0000-0000-0000-000000000021",
            tankID: "0b000000-0000-0000-0000-000000000021",
            ordinal: 21,
            name: "Kohaku",
            speciesID: "koi",
            theme: .satoyama,
            completedDaysAgo: 63,
            daysToComplete: 12,
            totalSteps: 124_600,
            seed: 0x0000_0000_0000_0015
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000020",
            tankID: "0b000000-0000-0000-0000-000000000020",
            ordinal: 20,
            name: "Hotaru",
            speciesID: "genji-firefly",
            theme: .satoyama,
            completedDaysAgo: 73,
            daysToComplete: 9,
            totalSteps: 97_200,
            seed: 0x0000_0000_0000_0014
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000019",
            tankID: "0b000000-0000-0000-0000-000000000019",
            ordinal: 19,
            name: "Kappa",
            speciesID: "japanese-pond-turtle",
            theme: .satoyama,
            completedDaysAgo: 82,
            daysToComplete: 11,
            totalSteps: 113_800,
            seed: 0x0000_0000_0000_0013
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000018",
            tankID: "0b000000-0000-0000-0000-000000000018",
            ordinal: 18,
            name: "Hanzaki",
            speciesID: "giant-salamander",
            theme: .satoyama,
            completedDaysAgo: 92,
            daysToComplete: 14,
            totalSteps: 145_100,
            seed: 0x0000_0000_0000_0012
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000017",
            tankID: "0b000000-0000-0000-0000-000000000017",
            ordinal: 17,
            name: "Sawa",
            speciesID: "freshwater-crab",
            theme: .satoyama,
            completedDaysAgo: 101,
            daysToComplete: 7,
            totalSteps: 73_500,
            seed: 0x0000_0000_0000_0011
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000016",
            tankID: "0b000000-0000-0000-0000-000000000016",
            ordinal: 16,
            name: "Mame",
            speciesID: "medaka",
            theme: .satoyama,
            completedDaysAgo: 109,
            daysToComplete: 8,
            totalSteps: 86_400,
            seed: 0x0000_0000_0000_0010
        ),
        record(
            id: "0a000000-0000-0000-0000-000000000015",
            tankID: "0b000000-0000-0000-0000-000000000015",
            ordinal: 15,
            name: "Momo",
            speciesID: "rosy-bitterling",
            theme: .satoyama,
            completedDaysAgo: 116,
            daysToComplete: 10,
            totalSteps: 106_900,
            seed: 0x0000_0000_0000_000F
        ),
        record(
            id: "11111111-1111-1111-1111-111111111111",
            tankID: "21111111-1111-1111-1111-111111111111",
            ordinal: 14,
            // Not "Bubbles", which is the betta that stars in the App Store screenshots and the
            // preview video. A moon jellyfish, so the moon's name.
            name: "Luna",
            speciesID: "jellyfish",
            theme: .deepSea,
            completedDaysAgo: 126,
            daysToComplete: 14,
            totalSteps: 142_300,
            seed: 0x0000_0000_0000_000E
        ),
        record(
            id: "22222222-2222-2222-2222-222222222222",
            tankID: "32222222-2222-2222-2222-222222222222",
            ordinal: 13,
            name: "Octavia",
            speciesID: "octopus",
            theme: .tropicalReef,
            completedDaysAgo: 134,
            daysToComplete: 11,
            totalSteps: 118_500,
            seed: 0x0000_0000_0000_000D
        ),
        record(
            id: "33333333-3333-3333-3333-333333333333",
            tankID: "43333333-3333-3333-3333-333333333333",
            ordinal: 12,
            name: "Lanterna",
            speciesID: "anglerfish",
            theme: .deepSea,
            completedDaysAgo: 142,
            daysToComplete: 9,
            totalSteps: 102_700,
            seed: 0x0000_0000_0000_000C
        ),
        record(
            id: "44444444-4444-4444-4444-444444444444",
            tankID: "54444444-4444-4444-4444-444444444444",
            ordinal: 11,
            name: "Sunny",
            speciesID: "clownfish",
            theme: .tropicalReef,
            completedDaysAgo: 151,
            daysToComplete: 8,
            totalSteps: 95_400,
            seed: 0x0000_0000_0000_000B
        ),
        record(
            id: "77777777-7777-7777-7777-777777777777",
            tankID: "87777777-7777-7777-7777-777777777777",
            ordinal: 10,
            name: "Kraken",
            speciesID: "giant-squid",
            theme: .deepSea,
            completedDaysAgo: 160,
            daysToComplete: 13,
            totalSteps: 138_900,
            seed: 0x0000_0000_0000_000A
        ),
        record(
            id: "88888888-8888-8888-8888-888888888888",
            tankID: "98888888-8888-8888-8888-888888888888",
            ordinal: 9,
            name: "Noodle",
            speciesID: "snowflake-moray",
            theme: .tropicalReef,
            completedDaysAgo: 169,
            daysToComplete: 14,
            totalSteps: 131_400,
            seed: 0x0000_0000_0000_0009
        ),
        record(
            id: "99999999-9999-9999-9999-999999999999",
            tankID: "a9999999-9999-9999-9999-999999999999",
            ordinal: 8,
            name: "Pegasus",
            speciesID: "seahorse",
            theme: .tropicalReef,
            completedDaysAgo: 178,
            daysToComplete: 9,
            totalSteps: 116_800,
            seed: 0x0000_0000_0000_0008
        ),
        record(
            id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
            tankID: "baaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
            ordinal: 7,
            name: "Fang",
            speciesID: "viperfish",
            theme: .deepSea,
            completedDaysAgo: 187,
            daysToComplete: 10,
            totalSteps: 126_700,
            seed: 0x0000_0000_0000_0007
        ),
        record(
            id: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb",
            tankID: "cbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb",
            ordinal: 6,
            name: "Pip",
            speciesID: "guppy",
            theme: .freshwater,
            completedDaysAgo: 197,
            daysToComplete: 7,
            totalSteps: 104_900,
            seed: 0x0000_0000_0000_0006,
            variantID: "japan-blue"
        ),
        record(
            id: "cccccccc-cccc-cccc-cccc-cccccccccccc",
            tankID: "dccccccc-cccc-cccc-cccc-cccccccccccc",
            ordinal: 5,
            name: "Azure",
            speciesID: "blue-tang",
            theme: .tropicalReef,
            completedDaysAgo: 208,
            daysToComplete: 10,
            totalSteps: 112_500,
            seed: 0x0000_0000_0000_0005
        ),
        record(
            id: "dddddddd-dddd-dddd-dddd-dddddddddddd",
            tankID: "eddddddd-dddd-dddd-dddd-dddddddddddd",
            ordinal: 4,
            name: "Pelican",
            speciesID: "gulper-eel",
            theme: .deepSea,
            completedDaysAgo: 220,
            daysToComplete: 12,
            totalSteps: 121_300,
            seed: 0x0000_0000_0000_0004
        ),
        record(
            id: "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee",
            tankID: "feeeeeee-eeee-eeee-eeee-eeeeeeeeeeee",
            ordinal: 3,
            name: "Seraph",
            speciesID: "angelfish",
            // Follows the catalog rather than preserving what a genuinely
            // pre-correction archive would hold. A real `GalleryRecord` freezes
            // its theme, so a tank raised before the angelfish moved really
            // would still read Tropical Reef — but this is a dev fixture whose
            // job is to demo the current catalog, and a reef-tinted South
            // American cichlid in it is just a lie that costs a re-record.
            theme: .amazon,
            completedDaysAgo: 233,
            daysToComplete: 8,
            totalSteps: 108_300,
            seed: 0x0000_0000_0000_0003
        ),
        record(
            id: "55555555-5555-5555-5555-555555555555",
            tankID: "65555555-5555-5555-5555-555555555555",
            ordinal: 2,
            // A distinct name keeps this betta separate from the goldfish and clownfish
            // when their roster entries appear together in the Gallery.
            name: "Lucky",
            speciesID: "betta",
            theme: .freshwater,
            completedDaysAgo: 247,
            daysToComplete: 6,
            totalSteps: 80_200,
            seed: 0x0000_0000_0000_0002,
            variantID: "butterfly"
        ),
        // MARK: Repeat raisings
        //
        // Fifteen records that give eight species more than one creature, so
        // the grid shows a believable spread of `xN` badges rather than a
        // uniform wall of ones. The distribution is deliberately lopsided -
        // goldfish 5, betta / clownfish / guppy / koi 3, seahorse / jellyfish /
        // angelfish 2, and the remaining 24 species exactly 1 - because that is
        // what a real roster looks like: a couple of favourites returned to,
        // and a long tail raised once. A grid where every cell carried a badge
        // would say nothing, and one where none did could not demo the
        // per-species roster at all, since a cell holding one creature routes
        // straight past it.
        //
        // The repeats are placed where the App Store gallery frame can see
        // them. The grid renders in catalog order - Freshwater first, then
        // Tropical Reef - so goldfish, betta, clownfish and seahorse all land
        // in the first two rows, while blue-tang and octopus stay at one beside
        // them. Contrast is the point: a badge only reads as meaningful next to
        // a cell without one.
        //
        // **Freshwater's whole row carries a badge now, and that is a cost
        // taken deliberately.** The guppy was the bare cell in row one until it
        // went to five morphs, at which point one record could show one of
        // them - and the roster, where a morph is actually read, had no second
        // row to compare against. Three rows against a slightly weaker first
        // row was the trade. Blue-tang carries the contrast in row two now, so
        // if that species ever gains a repeat, put one of these back.
        //
        // Journeys alternate within a species. The roster's rows differ by
        // name, scene, days and date; five goldfish all on `freshwater-drift`
        // would exercise the layout without exercising the thing it is for.
        //
        // Names follow each theme's own register, which is also why they are
        // worth reading before adding more: Freshwater and the reef take plain
        // English pet names, Satoyama takes Japanese (the koi repeats are real
        // nishikigoi varieties, like Kohaku), and Amazon takes Portuguese.
        //
        // **Their ordinals sit above the rest of the seed rather than in date
        // order.** Every ordinal from 1 to 32 is already spoken for, and
        // renumbering 32 hand-authored records would buy nothing visible:
        // `tankOrdinal` is never rendered, only carried into analytics.
        record(
            id: "66666666-6666-6666-6666-666666666033",
            tankID: "76666666-6666-6666-6666-666666666033",
            ordinal: 33,
            name: "Saffron",
            speciesID: "goldfish",
            theme: .freshwater,
            completedDaysAgo: 35,
            daysToComplete: 12,
            totalSteps: 112_600,
            seed: 0x0000_0000_0000_0021,
            journeyID: "quiet-pond",
            variantID: "bubble-eye"
        ),
        record(
            id: "66666666-6666-6666-6666-666666666034",
            tankID: "76666666-6666-6666-6666-666666666034",
            ordinal: 34,
            // Not "Pip": that is the guppy's name, and both are Freshwater, so
            // the two sit in the same first row of the grid. Same collision the
            // betta's comment records. Comet is a real goldfish
            // variety, which puts it in the koi's register.
            name: "Comet",
            speciesID: "goldfish",
            theme: .freshwater,
            completedDaysAgo: 25,
            daysToComplete: 10,
            totalSteps: 97_500,
            seed: 0x0000_0000_0000_0022,
            variantID: "tancho"
        ),
        record(
            id: "66666666-6666-6666-6666-666666666035",
            tankID: "76666666-6666-6666-6666-666666666035",
            ordinal: 35,
            name: "Marigold",
            speciesID: "goldfish",
            theme: .freshwater,
            completedDaysAgo: 16,
            daysToComplete: 11,
            totalSteps: 104_800,
            seed: 0x0000_0000_0000_0023,
            journeyID: "quiet-pond",
            variantID: "sarasa"
        ),
        record(
            id: "66666666-6666-6666-6666-666666666036",
            tankID: "76666666-6666-6666-6666-666666666036",
            ordinal: 36,
            name: "Goldie",
            speciesID: "goldfish",
            theme: .freshwater,
            completedDaysAgo: 8,
            daysToComplete: 9,
            totalSteps: 92_400,
            seed: 0x0000_0000_0000_0024,
            variantID: "shubunkin"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000037",
            tankID: "6b000000-0000-0000-0000-000000000037",
            ordinal: 37,
            name: "Cinder",
            speciesID: "betta",
            theme: .freshwater,
            completedDaysAgo: 6,
            daysToComplete: 9,
            totalSteps: 91_200,
            seed: 0x0000_0000_0000_0025,
            journeyID: "quiet-pond",
            // The newest betta, so this is the morph the grid cell draws.
            variantID: "nemo"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000038",
            tankID: "6b000000-0000-0000-0000-000000000038",
            ordinal: 38,
            name: "Marmalade",
            speciesID: "clownfish",
            theme: .tropicalReef,
            completedDaysAgo: 11,
            daysToComplete: 11,
            totalSteps: 105_400,
            seed: 0x0000_0000_0000_0026,
            journeyID: "sunset-reef"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000039",
            tankID: "6b000000-0000-0000-0000-000000000039",
            ordinal: 39,
            name: "Bandit",
            speciesID: "clownfish",
            theme: .tropicalReef,
            completedDaysAgo: 18,
            daysToComplete: 10,
            totalSteps: 98_100,
            seed: 0x0000_0000_0000_0027,
            journeyID: "moonlit-reef"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000040",
            tankID: "6b000000-0000-0000-0000-000000000040",
            ordinal: 40,
            name: "Sable",
            speciesID: "seahorse",
            theme: .tropicalReef,
            completedDaysAgo: 27,
            daysToComplete: 12,
            totalSteps: 114_700,
            seed: 0x0000_0000_0000_0028,
            journeyID: "moonlit-reef"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000041",
            tankID: "6b000000-0000-0000-0000-000000000041",
            ordinal: 41,
            name: "Halo",
            speciesID: "jellyfish",
            theme: .deepSea,
            completedDaysAgo: 44,
            daysToComplete: 10,
            totalSteps: 96_800,
            seed: 0x0000_0000_0000_0029,
            journeyID: "marine-snow"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000042",
            tankID: "6b000000-0000-0000-0000-000000000042",
            ordinal: 42,
            name: "Sanke",
            speciesID: "koi",
            theme: .satoyama,
            completedDaysAgo: 58,
            daysToComplete: 11,
            totalSteps: 107_300,
            seed: 0x0000_0000_0000_002A,
            journeyID: "petal-raft"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000043",
            tankID: "6b000000-0000-0000-0000-000000000043",
            ordinal: 43,
            name: "Ogon",
            speciesID: "koi",
            theme: .satoyama,
            completedDaysAgo: 78,
            daysToComplete: 12,
            totalSteps: 113_500,
            seed: 0x0000_0000_0000_002B,
            journeyID: "maple-fall"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000044",
            tankID: "6b000000-0000-0000-0000-000000000044",
            ordinal: 44,
            name: "Tuíra",
            speciesID: "angelfish",
            theme: .amazon,
            completedDaysAgo: 96,
            daysToComplete: 10,
            totalSteps: 99_600,
            seed: 0x0000_0000_0000_002C,
            journeyID: "blackwater-night"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000045",
            tankID: "6b000000-0000-0000-0000-000000000045",
            ordinal: 45,
            // The betta's third raising, added when it went to five morphs.
            // Two records could only ever show two of them, and the species
            // roster is where a morph is actually read - one row per raising,
            // each with its own disc - so a species carrying as many varieties
            // as the goldfish wants as many rows as the archive can spare.
            //
            // Dated behind Marigold rather than at the head of the roster. That
            // was load-bearing while a free gallery cap kept the newest three
            // creatures, which nothing does any more; it still leaves Cinder
            // as the betta's newest raising, the one its grid cell draws.
            name: "Blaze",
            speciesID: "betta",
            theme: .freshwater,
            completedDaysAgo: 20,
            daysToComplete: 10,
            totalSteps: 96_800,
            seed: 0x0000_0000_0000_002D,
            variantID: "mustard-gas"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000046",
            tankID: "6b000000-0000-0000-0000-000000000046",
            ordinal: 46,
            // The guppy's second and third raisings, added when it went to
            // five morphs and for the same reason the betta got a third: the
            // species roster is where a morph is read, one row per raising
            // with its own disc, and a species holding one record can only
            // ever show one variety of the five it offers.
            //
            // Both are dated well behind Marigold, as Blaze above is.
            //
            // Ruby is the newest of the three, so this is the morph the grid
            // cell draws - red on white being the one that survives the ~40pt
            // a cell is rendered at.
            name: "Ruby",
            speciesID: "guppy",
            theme: .freshwater,
            completedDaysAgo: 34,
            daysToComplete: 9,
            totalSteps: 97_400,
            seed: 0x0000_0000_0000_002E,
            variantID: "red-koi"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000047",
            tankID: "6b000000-0000-0000-0000-000000000047",
            ordinal: 47,
            // Not "Sable": that is the seahorse's name, and one name per
            // creature keeps the roster's rows telling them apart.
            name: "Onyx",
            speciesID: "guppy",
            theme: .freshwater,
            completedDaysAgo: 96,
            daysToComplete: 11,
            totalSteps: 112_600,
            seed: 0x0000_0000_0000_002F,
            // Freshwater ships two journeys and the guppy now has three rows,
            // so one pair has to share. Putting the pond in the middle leaves
            // the roster alternating rather than ending on a repeat.
            journeyID: "quiet-pond",
            variantID: "half-black-red"
        ),
        // The last four morphs the dev roster was missing. Eleven of the
        // fifteen already had a record; these are betta `marble` and
        // `cambodian` and guppy `tuxedo` and `albino`, so every variety the
        // catalog sells is now readable on a species roster without buying one.
        //
        // **All four are dated older than Marigold's 16 days.** That kept them
        // out of the free gallery cap's three kept slots while the cap existed;
        // what still depends on it is that each species' newest raising is
        // untouched, so no grid cell changes the morph it draws.
        //
        // Journeys follow the Onyx rule. The guppy comes out alternating
        // outright - drift, pond, drift, pond, drift - because its two fixed
        // ends happen to differ. The betta's do not: its newest is the pond and
        // its oldest is the drift, so five rows over two scenes must repeat
        // once, and it goes in the middle (pond, drift, drift, pond, drift)
        // rather than at the tail.
        //
        // Pepper is dated behind Ruby rather than ahead of it, which is the
        // other constraint here: the grid cell draws the species' most recent
        // raising, and Ruby's own note picks red-koi for that job because red
        // on white is what survives the ~40pt a cell renders at. A newer guppy
        // would silently take that cell over.
        //
        // Names stay in Freshwater's colour-and-material register (Saffron,
        // Cinder, Onyx, Ivory) rather than naming the variety - the same rule
        // that renamed Pirarucu, and the reason none of these is "Marble".
        record(
            id: "6a000000-0000-0000-0000-000000000048",
            tankID: "6b000000-0000-0000-0000-000000000048",
            ordinal: 48,
            name: "Magpie",
            speciesID: "betta",
            theme: .freshwater,
            completedDaysAgo: 28,
            daysToComplete: 11,
            totalSteps: 103_900,
            seed: 0x0000_0000_0000_0030,
            journeyID: "quiet-pond",
            variantID: "marble"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000049",
            tankID: "6b000000-0000-0000-0000-000000000049",
            ordinal: 49,
            name: "Blush",
            speciesID: "betta",
            theme: .freshwater,
            completedDaysAgo: 62,
            daysToComplete: 10,
            totalSteps: 94_600,
            seed: 0x0000_0000_0000_0031,
            variantID: "cambodian"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000050",
            tankID: "6b000000-0000-0000-0000-000000000050",
            ordinal: 50,
            name: "Pepper",
            speciesID: "guppy",
            theme: .freshwater,
            completedDaysAgo: 48,
            daysToComplete: 12,
            totalSteps: 108_300,
            seed: 0x0000_0000_0000_0032,
            journeyID: "quiet-pond",
            variantID: "tuxedo"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000051",
            tankID: "6b000000-0000-0000-0000-000000000051",
            ordinal: 51,
            name: "Ivory",
            speciesID: "guppy",
            theme: .freshwater,
            completedDaysAgo: 66,
            daysToComplete: 9,
            totalSteps: 88_500,
            seed: 0x0000_0000_0000_0033,
            variantID: "albino"
        ),
        // One canonical raising per free species, and the only records in the
        // seed that deliberately carry no morph on a species that sells them.
        //
        // The roster row renders `variantID: nil` differently rather than just
        // less: the 36pt disc draws the canonical sprite, and the morph-name
        // line under the creature's own name is *absent* rather than empty. No
        // Freshwater record demonstrated that until now, because every one of
        // the fifteen morph records covers a variety - so the one row state a
        // user reaches by never opening the morph sheet, or by reverting, was
        // the one state the dev gallery could not show. It is also the
        // comparison the strip's first entry is for: a roster that is six
        // morphs deep with no plain fish in it cannot show what the morphs are
        // a departure *from*.
        //
        // Dated mid-roster rather than oldest. The narrative pull is to make
        // the plain fish the first-ever tank, but ordinal 1 is already Goldie
        // and is already spoken for as the roster's one real purchase, so these
        // sit between the newer morphs and the oldest records instead - old
        // enough to stay clear of each species' newest raising, which is what
        // decides the grid cell's art.
        record(
            id: "6a000000-0000-0000-0000-000000000052",
            tankID: "6b000000-0000-0000-0000-000000000052",
            ordinal: 52,
            name: "Copper",
            speciesID: "goldfish",
            theme: .freshwater,
            completedDaysAgo: 120,
            daysToComplete: 10,
            totalSteps: 98_200,
            seed: 0x0000_0000_0000_0034,
            journeyID: "quiet-pond"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000053",
            tankID: "6b000000-0000-0000-0000-000000000053",
            ordinal: 53,
            name: "Cobalt",
            speciesID: "betta",
            theme: .freshwater,
            completedDaysAgo: 140,
            daysToComplete: 12,
            totalSteps: 111_400,
            seed: 0x0000_0000_0000_0035,
            journeyID: "quiet-pond"
        ),
        record(
            id: "6a000000-0000-0000-0000-000000000054",
            tankID: "6b000000-0000-0000-0000-000000000054",
            ordinal: 54,
            name: "Opal",
            speciesID: "guppy",
            theme: .freshwater,
            completedDaysAgo: 150,
            daysToComplete: 9,
            totalSteps: 89_600,
            seed: 0x0000_0000_0000_0036,
            journeyID: "quiet-pond"
        ),
        record(
            id: "66666666-6666-6666-6666-666666666666",
            tankID: "76666666-6666-6666-6666-666666666666",
            ordinal: 1,
            name: "Goldie",
            speciesID: "goldfish",
            theme: .freshwater,
            completedDaysAgo: 263,
            daysToComplete: 5,
            totalSteps: 50_100,
            seed: 0x0000_0000_0000_0001,
            variantID: "black-moor"
        ),
    ]

    /// Look up a seed record by species id. Prefer this over `seed[i]` in
    /// tests: an index silently re-points at a different creature the next
    /// time a species is added to the roster, which is exactly what adding
    /// Satoyama at the head of the seed would have done.
    ///
    /// Traps on an unknown id — the ids here are pinned in the bundled
    /// catalog, so a miss is a typo, not a runtime condition.
    public static func seedRecord(speciesID: String) -> GalleryRecord {
        guard let record = seed.first(where: { $0.species.id == speciesID }) else {
            fatalError("No seed record for species id '\(speciesID)'")
        }
        return record
    }

    private static func record(
        id: String,
        tankID: String,
        ordinal: Int,
        name: String,
        speciesID: String,
        theme: SpeciesTheme,
        completedDaysAgo: Int,
        daysToComplete: Int,
        totalSteps: Int,
        seed: UInt64,
        // Defaults to the theme's canonical journey rather than the model's own
        // `""`. An empty id resolves to no journey at all, which is invisible
        // everywhere except a species roster, where it is the row caption - so
        // the dev fixture would demo that screen with every scene name missing.
        journeyID: String? = nil,
        // The colour morph this creature was raised in, frozen at archival.
        // Defaulted, so the thirty-odd canonical records below are untouched.
        variantID: String? = nil
    ) -> GalleryRecord {
        let completedAt = anchor.addingTimeInterval(-Double(completedDaysAgo) * secondsPerDay)
        let startedAt = completedAt.addingTimeInterval(-Double(daysToComplete) * secondsPerDay)
        // Force-unwrap is safe: the seed reaches into `BundledSpeciesRepository`'s
        // canonical catalog by id, and these ids are pinned in the catalog.
        let species = BundledSpeciesRepository().species(id: speciesID)!
        return GalleryRecord(
            id: UUID(uuidString: id)!,
            tankID: UUID(uuidString: tankID)!,
            tankOrdinal: ordinal,
            creatureName: name,
            species: species,
            theme: theme,
            journeyID: journeyID ?? BundledJourneyRepository().defaultJourney(for: theme).id,
            startedAt: startedAt,
            completedAt: completedAt,
            daysToComplete: daysToComplete,
            totalSteps: totalSteps,
            seed: seed,
            dailyEffort: dailyEffort(
                days: daysToComplete,
                totalSteps: totalSteps,
                seed: seed
            ),
            variantID: variantID
        )
    }

    /// A deterministic per-day breakdown for a seed record so the dev gallery's
    /// per-tank breakdown looks realistic — varied (not flat) bars whose columns
    /// sum to the record's total. Production records instead get their
    /// `dailyEffort` from the archival HealthKit query at completion.
    private static func dailyEffort(
        days: Int,
        totalSteps: Int,
        seed: UInt64
    ) -> [DayEffort] {
        guard days > 0 else { return [] }
        // Per-day weights in 0.5...1.5 from the seed so days differ.
        let weights = (0..<days).map { day -> Double in
            let hash = seed ^ (UInt64(day &+ 1) &* 0x9E37_79B9_7F4A_7C15)
            return 0.5 + Double(hash % 1_000) / 1_000.0
        }
        let weightSum = weights.reduce(0, +)
        var stepsAssigned = 0
        return (0..<days).map { day in
            // The last day absorbs the rounding remainder so the columns sum
            // exactly to `totalSteps`.
            if day == days - 1 {
                return DayEffort(steps: max(0, totalSteps - stepsAssigned))
            }
            let steps = Int((Double(totalSteps) * weights[day] / weightSum).rounded())
            stepsAssigned += steps
            return DayEffort(steps: steps)
        }
    }

    private let storage: Mutex<[GalleryRecord]>

    public init(initial: [GalleryRecord] = MockGalleryRepository.seed) {
        self.storage = Mutex<[GalleryRecord]>(initial)
    }

    public func records() async -> [GalleryRecord] {
        storage.withLock { records in
            records.sorted { $0.completedAt > $1.completedAt }
        }
    }
}

// MARK: - A believable history (DEBUG launches)

extension MockGalleryRepository {

    /// The dev roster laid out as one person's history, ending just before `end` (the running
    /// tank's start, or now with none): every tank after the one before it, none overlapping,
    /// the newest finishing on the day the running tank began or a day or two earlier. The
    /// fixed-date `seed` is for tests and snapshots, which must not move with the clock; this is
    /// what a DEBUG launch writes, so the Gallery reads like a real reader's year.
    ///
    /// What makes it believable:
    /// - **Order.** The tanks keep `seed`'s order (by its completion dates) and are renumbered
    ///   1, 2, 3... from the oldest, as `tankOrdinal` counts in the app.
    /// - **Gaps.** Most tanks start on the evening the last one finished, a few minutes after
    ///   (the reader tapped "Start a new tank" on the spot); some a day or a few later.
    /// - **Days.** Each keeps its seeded `daysToComplete`, counted as the app counts them
    ///   (`TankDayCounter`): started one morning (or that evening), finished on the last day's
    ///   evening.
    /// - **Steps, never capped.** A tank archives when the app sees its bar full, and its total
    ///   is every step walked from its start to then (`totalSteps`), past the budget too. Most
    ///   readers open the app most days, so most tanks land a little over their ordinal's budget
    ///   (`stepsBudget`, the app's `ProgressionBudgets`): the last day's walk past the line.
    /// - **Time away.** About one tank in seven was left a while (9 to 30 more days) after its
    ///   bar filled, before the reader came back and it archived: its days run on, and its total
    ///   carries every step of that time at the reader's own pace (5,000 to 11,000 a day), so it
    ///   reads like 200,000 steps over five weeks, as the archive records a real return.
    public static func chronologicalSeed(
        endingBefore end: Date,
        stepsBudget: (Int) -> Int,
        calendar: Calendar = .current
    ) -> [GalleryRecord] {
        let ordered = seed.sorted {
            $0.completedAt != $1.completedAt ? $0.completedAt < $1.completedAt : $0.tankOrdinal < $1.tankOrdinal
        }
        guard !ordered.isEmpty else { return [] }

        // Days between one tank's completion and the next one's start: mostly the same day.
        func gapDays(after record: GalleryRecord) -> Int {
            [0, 0, 0, 0, 1, 0, 2, 0, 1, 5][Int(record.seed % 10)]
        }
        func minutes(_ record: GalleryRecord, _ salt: UInt64, upTo limit: Int) -> Int {
            Int((record.seed &* 0x9E37_79B9 &+ salt) % UInt64(limit))
        }
        func day(_ date: Date, plus days: Int) -> Date {
            calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: date))!
        }
        func at(_ dayStart: Date, minutesIn: Int) -> Date {
            dayStart.addingTimeInterval(TimeInterval(minutesIn * 60))
        }

        // Days a tank sat full before the reader came back: mostly none.
        // Hashed, since the seeds are small consecutive numbers: spread through the history.
        func awayDays(_ record: GalleryRecord) -> Int {
            let hash = (record.seed &* 0x9E37_79B9_7F4A_7C15) >> 40
            return hash % 7 == 3 ? 9 + Int(hash % 22) : 0
        }
        // The reader's own pace, steps a day.
        func pace(_ record: GalleryRecord) -> Int {
            5_000 + Int((record.seed &* 0x2545_F491) % 6_000)
        }
        func runDays(_ record: GalleryRecord) -> Int {
            max(1, record.daysToComplete) + awayDays(record)
        }

        // How far back the oldest tank starts: every tank's span plus the gap after it.
        let span = ordered.reduce(0) { $0 + runDays($1) - 1 + gapDays(after: $1) }
        var startDay = day(end, plus: -span)
        var previousCompletedAt: Date?
        var previousGap = 1

        var records: [GalleryRecord] = []
        for (index, record) in ordered.enumerated() {
            let days = runDays(record)
            // Straight after the last one finished, or one morning (07:30-09:30) after a gap.
            let startedAt: Date
            if let previous = previousCompletedAt, previousGap == 0 {
                startedAt = previous.addingTimeInterval(TimeInterval((3 + minutes(record, 1, upTo: 20)) * 60))
            } else {
                startedAt = at(startDay, minutesIn: 7 * 60 + 30 + minutes(record, 2, upTo: 120))
            }
            let lastDay = day(startedAt, plus: days - 1)
            // The last day's evening walk (18:00-21:00) fills the bar.
            var completedAt = at(lastDay, minutesIn: 18 * 60 + minutes(record, 3, upTo: 180))
            let isNewest = index == ordered.count - 1
            if isNewest {
                // Never after the running tank began.
                completedAt = min(completedAt, end.addingTimeInterval(-15 * 60))
            }
            completedAt = max(completedAt, startedAt.addingTimeInterval(60 * 60))

            let ordinal = index + 1
            // The bar filled partway through a day, and the rest of that day's walk counts too;
            // then every day away at the reader's pace.
            let totalSteps = stepsBudget(ordinal) + 300 + minutes(record, 4, upTo: 1_700)
                + awayDays(record) * pace(record)
            records.append(GalleryRecord(
                id: record.id,
                tankID: record.tankID,
                tankOrdinal: ordinal,
                creatureName: record.creatureName,
                species: record.species,
                theme: record.theme,
                journeyID: record.journeyID,
                growthSegmentsPerBar: record.growthSegmentsPerBar,
                stepsSegmentsPerBar: record.stepsSegmentsPerBar,
                startedAt: startedAt,
                completedAt: completedAt,
                daysToComplete: TankDayCounter.dayNumber(startedAt: startedAt, now: completedAt, calendar: calendar),
                totalSteps: totalSteps,
                decorPlacements: record.decorPlacements,
                seed: record.seed,
                dailyEffort: dailyEffort(days: days, totalSteps: totalSteps, seed: record.seed),
                variantID: record.variantID
            ))

            previousCompletedAt = completedAt
            previousGap = gapDays(after: record)
            startDay = day(completedAt, plus: previousGap)
        }
        return records
    }
}

// MARK: - Memories

extension MockGalleryRepository {

    /// Which seeded tanks kept memories, on which of their days, and what: ten of them, the
    /// rest none, so the Gallery's Memories segment lists a mix and most entries show no
    /// Memories section at all. Varied on purpose, so every way a memory is drawn shows up: a
    /// photo with a line or without one (a memory always has a photo); one-word lines and lines
    /// at the 60-Character cap (`TankMemory.captionMaxLength`); one memory on a tank and one most days
    /// (the reef shark, Domino); canonical creatures and a colour morph (Cinder).
    ///
    /// Days are the tank's own (Day 1 the day it began), clamped to how long it ran, one memory
    /// per day as the app keeps them.
    private static let memorySpec: [(tankID: String, memories: [(day: Int, caption: String?)])] = [
        // Spud, the sea pig: two photos with short lines.
        ("0b000000-0000-0000-0000-000000000032", [
            (2, "First walk"),
            (4, "Rain again"),
        ]),
        // Domino, the reef shark: most days, all kinds.
        ("0b000000-0000-0000-0000-000000000030", [
            (1, "Walked the long way home through the park and saw two herons"),
            (2, nil),
            (3, "Beach day!"),
            (5, "Sunday stroll"),
            (6, nil),
            (8, "Beach day again!"),
            (9, "Made it!"),
        ]),
        // Encantado, the river dolphin: a single photo, no line.
        ("0b000000-0000-0000-0000-000000000028", [
            (6, nil),
        ]),
        // Kohaku, the koi: three, the middle one with a line at the cap.
        ("0b000000-0000-0000-0000-000000000021", [
            (1, "Late night loop"),
            (5, "Took the stairs all week and finally beat my old step record"),
            (11, nil),
        ]),
        // Hotaru, the firefly: one photo with a long line.
        ("0b000000-0000-0000-0000-000000000020", [
            (7, "Night walk under the full moon, the whole street was silent"),
        ]),
        // Goldie, a goldfish: several, from a two-letter line to one at the cap.
        ("76666666-6666-6666-6666-666666666036", [
            (1, "Ok"),
            (3, "Lunch break laps around the block with Sam, then ice cream!!"),
            (4, nil),
            (9, "Made it!"),
        ]),
        // Cinder, a betta in a colour morph: a photo alone and a long line with a photo.
        ("6b000000-0000-0000-0000-000000000037", [
            (2, nil),
            (7, "Skipped the bus on purpose and walked all the way to work :)"),
        ]),
        // Octavia, the octopus: two photos with lines.
        ("32222222-2222-2222-2222-222222222222", [
            (3, "Foggy pier"),
            (10, "Walked to the market instead of driving"),
        ]),
        // Sunny, the clownfish: one photo with a line at the cap.
        ("54444444-4444-4444-4444-444444444444", [
            (4, "Walked the long way home through the park and saw two herons"),
        ]),
        // Halo, the jellyfish: two photos with short lines.
        ("6b000000-0000-0000-0000-000000000041", [
            (1, "Snow!"),
            (6, "Dog walk"),
        ]),
    ]

    /// The seeded memories for `records` (the roster as the launch laid it out,
    /// `chronologicalSeed`): each on its tank's day, in the evening (or just before the tank
    /// finished, on its last day), at the stage the creature would have reached by then. Ids
    /// are fixed, so the photo files written for them (`memorySeedPhotoIDs`) are found again,
    /// and a later launch can replace exactly these.
    public static func memorySeed(for records: [GalleryRecord], calendar: Calendar = .current) -> [TankMemory] {
        var memories: [TankMemory] = []
        for (tankIndex, spec) in memorySpec.enumerated() {
            guard let record = records.first(where: { $0.tankID.uuidString.lowercased() == spec.tankID }) else {
                continue
            }
            let days = max(1, record.daysToComplete)
            let lastStage = max(0, record.species.growthStages.count - 1)
            var daysKept: Set<Int> = []
            for (entryIndex, entry) in spec.memories.enumerated() {
                let tankDay = min(max(1, entry.day), days)
                guard daysKept.insert(tankDay).inserted else { continue }
                let dayStart = calendar.date(
                    byAdding: .day, value: tankDay - 1, to: calendar.startOfDay(for: record.startedAt)
                )!
                // An evening walk, kept inside the tank's run.
                let evening = dayStart.addingTimeInterval(TimeInterval((17 * 60 + entryIndex * 23) * 60))
                let createdAt = min(
                    max(evening, record.startedAt.addingTimeInterval(30 * 60)),
                    record.completedAt.addingTimeInterval(-10 * 60)
                )
                // The bar fills about evenly over the run, a stage per growth segment.
                let progress = Double(tankDay - 1) / Double(days)
                let stage = min(lastStage, Int(progress * Double(lastStage + 1)))
                let n = tankIndex * 16 + entryIndex + 1
                memories.append(TankMemory(
                    id: seedUUID(prefix: "0c", n),
                    tankID: record.tankID,
                    stageIndex: stage,
                    createdAt: createdAt,
                    caption: entry.caption,
                    photoID: seedUUID(prefix: "0d", n)
                ))
            }
        }
        return memories
    }

    /// Every seeded memory's id, whatever the roster's dates: a launch replaces these.
    public static var memorySeedIDs: Set<UUID> {
        Set(memorySpec.enumerated().flatMap { tankIndex, spec in
            spec.memories.indices.map { seedUUID(prefix: "0c", tankIndex * 16 + $0 + 1) }
        })
    }

    /// Every photo the memory seed refers to, for the DEBUG launch that draws a stand-in
    /// picture for each.
    public static var memorySeedPhotoIDs: [UUID] {
        memorySpec.enumerated().flatMap { tankIndex, spec in
            spec.memories.indices.map { seedUUID(prefix: "0d", tankIndex * 16 + $0 + 1) }
        }
    }

    private static func seedUUID(prefix: String, _ n: Int) -> UUID {
        UUID(uuidString: "\(prefix)000000-0000-0000-0000-\(String(format: "%012d", n))")!
    }
}
