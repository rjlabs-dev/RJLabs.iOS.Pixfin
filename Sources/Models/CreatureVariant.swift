import Foundation

/// A colour morph: one real, named genetic variety of a species, chosen for a
/// single tank - free to anyone who can open the app - and frozen into the
/// archived record.
///
/// **Pigment and pattern only.** A morph shares its species' body, fins, pose
/// and on-screen size exactly; only its colouring differs. That is what a
/// colour morph is in the animal, and it is also what keeps the sprite
/// readable: the creature's growth stage is read from form at a constant size,
/// so a silhouette that changed with the morph would corrupt the one signal the
/// sprite carries.
///
/// Deliberately thin. Everything else about a variant is derived rather than
/// stored - the display name and blurb from the localization keys below, the
/// sprite names from `Species.assetName(_:variant:)` - so there is exactly one
/// place a variant can be wrong.
///
/// **Ids are globally unique, not unique per species.** `Morph.<id>.Name` has no
/// species in it, so two species cannot both carry an `albino` without
/// colliding on every string. Pick a distinct name; where a variety genuinely
/// belongs to several animals, qualify it (`albino-guppy`).
///
/// `id` is kebab-case and **frozen once shipped**, for two independent reasons:
/// it is the sprite-asset infix (`goldfish-shubunkin-mature`) and it is the
/// segment in `Morph.<id>.Name`. That second one carries the hazard the species
/// catalog already records - a `Text(LocalizedStringKey(...))` for a key that
/// does not exist draws the raw key on screen rather than failing - so a
/// renamed id is a rename that shows up in the UI as itself.
public struct CreatureVariant: Hashable, Codable, Sendable, Identifiable {

    public let id: String
    public let speciesID: String

    public init(id: String, speciesID: String) {
        self.id = id
        self.speciesID = speciesID
    }

    /// Localization key for the morph's proper name, e.g. `Morph.shubunkin.Name`.
    ///
    /// Morph names are proper nouns and are adapted to each locale's
    /// orthography rather than translated away - the same treatment
    /// `leptocephalus` and the koi age classes get. Shubunkin is 朱文金 in `ja`;
    /// the Latin-script locales keep the romanization the international hobby
    /// already uses.
    public var displayNameKey: String { Self.displayNameKey(id: id) }

    /// The same key for a caller holding only the id, which is what a `Tank`
    /// and a `GalleryRecord` store. Naming the morph a creature is wearing
    /// should not require resolving the catalog entry behind it, and the key
    /// shape lives here either way so the two cannot drift.
    public static func displayNameKey(id: String) -> String { "Morph.\(id).Name" }

    /// Localization key for the one-line description of what the morph looks
    /// like. Unlike the name this is prose and really is translated.
    public var blurbKey: String { "Morph.\(id).Blurb" }

    /// Localization key for the morph's full encyclopedia prose - a couple of
    /// paragraphs in the register of `Encyclopedia.Species.<id>.Description`,
    /// which is what it stands in for on a creature wearing this morph.
    ///
    /// **Optional, unlike every other key here.** The blurb is written for the
    /// offer sheet, where one line under a large name is the right size; the
    /// species page it replaces carries two paragraphs, and a one-liner there
    /// reads as a stub. Where this has not been written the reader gets the
    /// blurb, which is what shipped before it existed - so the prose can land
    /// per morph rather than all at once, the same way the art does.
    public var descriptionKey: String { "Morph.\(id).Description" }

    /// Localization key for a short provenance line - where and roughly when
    /// the variety was bred, e.g. "Bred in Tokyo, c. 1900".
    ///
    /// This is how the offer conveys **rarity** without a rarity tier. A morph
    /// is rare because it is a specific cultivated variety with a history, not
    /// because a star rating says so - and stating the history is both truer
    /// and more interesting than any tier would be. Tiers are the first brick
    /// of the gacha economy this app is defined against.
    public var originKey: String { "Morph.\(id).Origin" }

    /// Localization key for one of the three "did you know" facts, 1-indexed.
    /// Mirrors the Encyclopedia's `Encyclopedia.Species.<id>.Fact<N>` shape so
    /// the two read as the same kind of content.
    public func factKey(_ index: Int) -> String { "Morph.\(id).Fact\(index)" }

    /// How many facts every morph carries, matching the Encyclopedia's three.
    public static let factCount = 3
}
