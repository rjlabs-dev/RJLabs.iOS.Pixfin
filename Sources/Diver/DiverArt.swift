import SwiftUI

/// The diving buddy's sprites, resolved from this target's own bundle.
///
/// The body is the helmet and suit with an empty shoulder socket on each side;
/// the arm is drawn once and plugs into either socket. Both are painted as a
/// pale shell over dark gunmetal parts, and the two never share a brightness,
/// which is what lets the shell be recoloured on its own.
public enum DiverArt {
    /// Asset name of the helmet-and-suit sprite.
    public static let bodyAssetName = "diver-body"
    /// Asset name of the arm sprite, shoulder plug at the bottom.
    public static let armAssetName = "diver-arm"
    /// Asset name of the long upper arm, shoulder plug at the bottom and a flat end at the top
    /// where the elbow goes: the bent arms of a push draw it in place of the arm's own short one.
    public static let upperArmAssetName = "diver-upper-arm"

    /// The helmet-and-suit sprite.
    public static var body: Image { Image(bodyAssetName, bundle: bundle) }
    /// The arm sprite.
    public static var arm: Image { Image(armAssetName, bundle: bundle) }
    /// The long upper-arm sprite.
    public static var upperArm: Image { Image(upperArmAssetName, bundle: bundle) }

    /// The bundle the sprites ship in. Internal: other targets reach the art
    /// through `body` and `arm`; the tests read the pixels from here.
    static let bundle = Bundle.module
}
