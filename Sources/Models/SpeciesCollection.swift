import Foundation

/// The Gallery's collection axis: every species in the bundled catalog, grouped
/// by biome, joined against the creatures the user has actually raised.
///
/// This is the inversion the Gallery grid is built on. `GalleryStats` answers
/// "how much have I done"; a plain `[GalleryRecord]` answers "what have I
/// raised". Neither can answer "what is there left to raise", which is the
/// question that turns a scrapbook into a set worth completing - and the
/// question that makes an un-raised cell worth tapping.
///
/// Pure by construction: the catalog arrives as a parameter rather than through
/// `SpeciesRepository`, because `Models` sits at the bottom of the dependency
/// graph and cannot import `AppDependencies`. Same shape as
/// `GalleryStats.contributed(records:...)`, which takes its records the same way.
public struct SpeciesCollection: Hashable, Sendable {

    /// One grid cell: a catalog species and every creature of it the user has
    /// raised. `records` empty means the cell is a silhouette.
    public struct Entry: Identifiable, Hashable, Sendable {

        /// The species as the **catalog** currently ships it, not as any record
        /// archived it. A record captures its species by value so history can
        /// never be rewritten by a catalog revision, but the cell is a slot in
        /// today's catalog, so it renders today's species. The individual
        /// records keep their own archived copies for the detail screen.
        public let species: Species

        /// Newest-matured first, matching every other record ordering in the app.
        public let records: [GalleryRecord]

        public var id: String { species.id }
        public var raisedCount: Int { records.count }

        /// The colour morph of the most recent raising, or `nil` where that one
        /// was canonical - which is what the grid cell draws.
        ///
        /// Safe to read as `records.first` only because the array above is
        /// sorted newest-matured first; an unsorted one would make the cell's
        /// sprite depend on insertion order.
        public var latestVariantID: String? { records.first?.variantID }
        public var isCollected: Bool { !records.isEmpty }

        public init(species: Species, records: [GalleryRecord]) {
            self.species = species
            self.records = records
        }
    }

    /// One biome's worth of cells, in catalog order.
    public struct Section: Identifiable, Hashable, Sendable {

        public let theme: SpeciesTheme
        public let entries: [Entry]

        public var id: SpeciesTheme { theme }

        public init(theme: SpeciesTheme, entries: [Entry]) {
            self.theme = theme
            self.entries = entries
        }

        public var total: Int { entries.count }
        public var collected: Int { entries.filter(\.isCollected).count }
        public var remaining: Int { total - collected }

        /// A biome with no species in the catalog is never "complete" - it is
        /// malformed data, and reporting it as done would inflate the header's
        /// biome count for free.
        public var isComplete: Bool { total > 0 && collected == total }
    }

    /// In `SpeciesTheme.allCases` order, which is the order every other
    /// theme-grouped surface in the app renders (Encyclopedia, ThemePicker).
    public let sections: [Section]

    public init(sections: [Section]) {
        self.sections = sections
    }

    public static let empty = SpeciesCollection(sections: [])

    public var speciesTotal: Int { sections.reduce(0) { $0 + $1.total } }
    public var speciesCollected: Int { sections.reduce(0) { $0 + $1.collected } }
    public var biomeTotal: Int { sections.count }
    public var biomesComplete: Int { sections.filter(\.isComplete).count }

    /// True before the user's first tank archives - the grid still renders 32
    /// silhouettes, so the empty state is a line above it rather than a
    /// replacement for it.
    public var hasNoCreatures: Bool { speciesCollected == 0 }

    public func entry(forSpeciesID id: String) -> Entry? {
        for section in sections {
            if let match = section.entries.first(where: { $0.id == id }) { return match }
        }
        return nil
    }

    /// The header's nudge target: the incomplete biome needing the fewest
    /// further species. `unlockedOnly` drops the premium biomes for a free
    /// user, who would otherwise be nudged toward a set they cannot start.
    ///
    /// Ties resolve to the earliest biome, because `sections` is already in
    /// `SpeciesTheme.allCases` order and `min(by:)` keeps the first of equal
    /// minima. That matters for stability: two biomes tied at "2 to go" must
    /// not swap places between renders.
    public func closestSection(unlockedOnly: Bool) -> Section? {
        sections
            .filter { section in
                guard !section.isComplete, section.total > 0 else { return false }
                return unlockedOnly ? !section.theme.isPremium : true
            }
            .min { $0.remaining < $1.remaining }
    }

    /// Joins the catalog against the archived roster on `Species.id`.
    ///
    /// A record whose species id is absent from the catalog contributes no cell
    /// and is silently skipped. That is unreachable today - species ids are
    /// frozen once shipped and catalog entries are a permanent registry - but a
    /// missing id must never crash a screen the user has already earned, and
    /// the record still counts toward "creatures raised", which reads off the
    /// raw roster rather than off this type.
    public static func make(catalog: [Species], records: [GalleryRecord]) -> Self {
        let recordsBySpecies = Dictionary(grouping: records, by: \.species.id)
        let catalogByTheme = Dictionary(grouping: catalog, by: \.theme)

        let sections = SpeciesTheme.allCases.compactMap { theme -> Section? in
            // `Dictionary(grouping:by:)` preserves source order within a group,
            // so this keeps catalog order inside the biome.
            guard let species = catalogByTheme[theme], !species.isEmpty else { return nil }
            let entries = species.map { item in
                Entry(
                    species: item,
                    records: (recordsBySpecies[item.id] ?? [])
                        .sorted { $0.completedAt > $1.completedAt }
                )
            }
            return Section(theme: theme, entries: entries)
        }

        return SpeciesCollection(sections: sections)
    }
}
