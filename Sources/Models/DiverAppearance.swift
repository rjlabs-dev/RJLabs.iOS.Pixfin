import Foundation

/// How the diving buddy is dressed: the colour its suit is painted and the colour its helmet
/// lamps shine.
///
/// **The raw values are persisted and frozen**: a stored appearance is decoded by them, so a
/// case may be added but never renamed. They are kebab-case like every other persisted id.
///
/// Equipment (a tank, a torch, a flag) is meant to join it later as another stored property
/// with a default, which an older stored appearance decodes to; nothing is reserved for it yet.
public struct DiverAppearance: Codable, Hashable, Sendable {

    /// The colour the suit's shell is painted.
    public var suit: Suit
    /// The colour the helmet's two lamps shine.
    public var lamp: Lamp

    /// A yellow suit with warm white lamps, the diver as the user first meets it.
    public static let `default` = DiverAppearance(suit: .yellow, lamp: .warmWhite)

    public init(suit: Suit = .yellow, lamp: Lamp = .warmWhite) {
        self.suit = suit
        self.lamp = lamp
    }

    /// A suit colour. Frozen raw values (persisted).
    public enum Suit: String, Codable, CaseIterable, Hashable, Sendable {
        case yellow
        case teal
        case red
        case navy
        /// The sprite's own pale greys, unpainted.
        case white
        case brass
    }

    /// A lamp colour. Frozen raw values (persisted).
    public enum Lamp: String, Codable, CaseIterable, Hashable, Sendable {
        case warmWhite = "warm-white"
        case iceBlue = "ice-blue"
        case seaGreen = "sea-green"
        case coralPink = "coral-pink"
    }
}
