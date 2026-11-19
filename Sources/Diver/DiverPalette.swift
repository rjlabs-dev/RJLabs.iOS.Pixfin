import Models
import SwiftUI

/// One colour of the diver's paint, as straight sRGB components from 0 to 1.
///
/// **Constants in code, not asset-catalog colours, on purpose.** These are paint on the suit and
/// light from the lamps: a yellow suit is the same yellow in light and dark mode, as the sprite
/// it is painted on is, so there is no dark variant to give them.
struct DiverPaint: Hashable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    /// The colour written as `0xRRGGBB`.
    init(hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }
}

/// The three stops a suit's shell is painted through: its brightness, from the darkest shell to
/// white, mapped to `dark`, `base` and `light` in turn, `base` sitting at `baseStop` of the way.
/// So the sprite's own shading - the highlights, the shadow under the collar - carries over into
/// the new colour.
struct DiverSuitRamp: Hashable, Sendable {
    let dark: DiverPaint
    let base: DiverPaint
    let light: DiverPaint

    /// Where `base` sits on the shell's brightness, from its darkest (0) to white (1). Most of
    /// the shell is painted a little above the middle of its range, so the base lands on it.
    static let baseStop = 0.55
}

/// The diver's colours: each suit's ramp and each lamp's light.
enum DiverPalette {

    /// The ramp a suit is painted through, or `nil` for the white suit, which is the sprite's own
    /// greys and is drawn without the recolouring.
    static func ramp(for suit: DiverAppearance.Suit) -> DiverSuitRamp? {
        switch suit {
        case .yellow:
            DiverSuitRamp(dark: .init(hex: 0x9C6A0C), base: .init(hex: 0xF2B632), light: .init(hex: 0xFFF3CF))
        case .teal:
            DiverSuitRamp(dark: .init(hex: 0x0F6272), base: .init(hex: 0x2BB3C9), light: .init(hex: 0xD2F5FA))
        case .red:
            DiverSuitRamp(dark: .init(hex: 0x86251E), base: .init(hex: 0xE2574C), light: .init(hex: 0xFFD8D2))
        case .navy:
            DiverSuitRamp(dark: .init(hex: 0x1B2D4C), base: .init(hex: 0x4A6A9C), light: .init(hex: 0xD3DEEF))
        case .white:
            nil
        case .brass:
            // Polished brass: a deep bronze in the shadows, a golden base and a pale champagne
            // highlight. The first ramp (#5E4524 #C8A165 #F6E6C6) was too grey at every stop and
            // read as flat khaki; each stop here is more saturated and a little further toward
            // orange, and the base is darker and more orange than the yellow suit's, so the two
            // never read as the same paint.
            DiverSuitRamp(dark: .init(hex: 0x5C3510), base: .init(hex: 0xCB872C), light: .init(hex: 0xFBE0B0))
        }
    }

    /// The light a lamp colour shines.
    static func light(for lamp: DiverAppearance.Lamp) -> DiverPaint {
        switch lamp {
        case .warmWhite: DiverPaint(hex: 0xFFF3B0)
        case .iceBlue:   DiverPaint(hex: 0x9FD8FF)
        case .seaGreen:  DiverPaint(hex: 0xA8F0B4)
        case .coralPink: DiverPaint(hex: 0xFFB3D1)
        }
    }

    /// The brightest the sprites' gunmetal parts are painted: no shell pixel is this dark.
    static let gunmetalCeiling = DiverPaint(hex: 0x5F6870)
    /// The darkest the sprites' shell is painted: no gunmetal pixel is this bright.
    static let shellFloor = DiverPaint(hex: 0x9AA3AA)

    /// The eyes' glow inside the viewport.
    static let eyes = DiverPaint(hex: 0x8FF0FF)
}

// MARK: - The recolouring

extension View {
    /// Paints the diver's shell in `suit`'s colour (`DiverPalette.ramp(for:)`), leaving the
    /// gunmetal parts as drawn; the white suit is drawn as it is, without the shader.
    ///
    /// The sprites keep a gap in brightness between the two (`DiverArtTests` pins it): every
    /// pixel brighter than the middle of the gap is shell and is painted through the ramp by its
    /// brightness, and every darker one is left exactly as it is. The shader measures a pixel's
    /// colour with its alpha divided out and multiplies it back after, so a soft edge keeps its
    /// alpha and gets no dark or light fringe.
    func diverShellPaint(_ suit: DiverAppearance.Suit) -> some View {
        let ramp = DiverPalette.ramp(for: suit)
        // Any ramp stands in for the white suit's, which the shader never runs for.
        let painted = ramp ?? DiverSuitRamp(dark: .init(hex: 0), base: .init(hex: 0), light: .init(hex: 0))
        let shader = ShaderLibrary.bundle(.module).diverShellRecolour(
            .color(DiverPalette.gunmetalCeiling.color),
            .color(DiverPalette.shellFloor.color),
            .color(painted.dark.color),
            .color(painted.base.color),
            .color(painted.light.color),
            .float(DiverSuitRamp.baseStop)
        )
        return colorEffect(shader, isEnabled: ramp != nil)
    }
}
