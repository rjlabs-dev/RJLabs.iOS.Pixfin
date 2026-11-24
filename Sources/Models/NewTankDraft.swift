import Foundation

/// A new tank chosen and named in the new-tank flow and stopped at the hard paywall, kept
/// until it starts.
///
/// Past the free first tank, starting a tank is a premium act, and the door is the naming
/// step's confirm: the reader has chosen a biome, a scene and a creature and named it, and
/// the paywall opens on that creature. Declining must not throw any of that away, so the
/// choice is kept here. Every paywall that follows (the next launch's, the Home Screen
/// gift's) opens on it, and a purchase, a restore or a redeemed code starts this tank.
/// Cleared when any tank starts.
public struct NewTankDraft: Codable, Hashable, Sendable {
    public let species: Species
    public let journeyID: Journey.ID
    /// The name the reader typed, or the species' suggested name when they left the field
    /// empty, as the naming step confirms it. Never reported: it is the reader's own text.
    public let name: String
    /// The colour morph picked on the naming step, or `nil` for the species' own colouring.
    public let variantID: String?

    public init(species: Species, journeyID: Journey.ID, name: String, variantID: String?) {
        self.species = species
        self.journeyID = journeyID
        self.name = name
        self.variantID = variantID
    }
}
