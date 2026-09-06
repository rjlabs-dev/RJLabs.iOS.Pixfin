import Foundation

/// A colour morph: one real, named genetic variety of a species, sold once per
/// tank as a $0.99 consumable and frozen into the archived record.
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
    public var displayNameKey: String { "Morph.\(id).Name" }

    /// Localization key for the one-line description of what the morph looks
    /// like. Unlike the name this is prose and really is translated.
    public var blurbKey: String { "Morph.\(id).Blurb" }
}
