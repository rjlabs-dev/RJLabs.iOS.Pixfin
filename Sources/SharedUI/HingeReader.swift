#if os(iOS)
import SwiftUI
import UIKit

extension View {

    /// Reports the posture of the device's hinge to `onChange`: folded while it is shut, open while
    /// it is partly or fully open, and `nil` on a device with no hinge, which is every device but
    /// an iPhone Duo. Called with the first answer once the view is in a window, and again on every
    /// change.
    ///
    /// **Read from UIKit's hinge interaction**, iOS 27.1's (`UIHingeInteraction`), on an invisible
    /// view behind this one: SwiftUI has no hinge of its own. Before iOS 27.1 nothing is reported,
    /// which leaves the caller's own default, no hinge.
    ///
    /// **Partly open counts as open**: the app is on the inner screen from the moment the Duo is
    /// opened, and the outer one is dark.
    public func onHingePostureChange(_ onChange: @escaping @MainActor (DuoPosture?) -> Void) -> some View {
        background {
            HingeReader(onChange: onChange)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }
}

/// The invisible view `onHingePostureChange` reads the hinge through.
private struct HingeReader: UIViewRepresentable {

    let onChange: @MainActor (DuoPosture?) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        if #available(iOS 27.1, *) {
            let interaction = UIHingeInteraction { _, update in
                // UIKit calls it on the main thread, as it does every interaction's handler.
                MainActor.assumeIsolated {
                    onChange(Self.posture(of: update.hinge))
                }
            }
            view.addInteraction(interaction)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}

    @available(iOS 27.1, *)
    @MainActor
    private static func posture(of hinge: UIHinge?) -> DuoPosture? {
        guard let hinge else { return nil }
        switch hinge.status {
        case .closed:
            return .folded
        case .partiallyOpen, .fullyOpen:
            return .open
        default:
            return nil
        }
    }
}
#endif
