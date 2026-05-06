import SwiftUI

extension View {

    /// Runs `action` exactly once per view identity, the first time the view's
    /// underlying `.task` fires. Backed by an `@State` flag, so subsequent
    /// re-appearances of the same view (e.g. after backgrounding) won't
    /// re-trigger — the canonical place to dispatch a one-shot "view loaded"
    /// action to a TCA store. If the view's identity is replaced, the flag
    /// resets and the action will fire again on the new identity.
    public func onLoad(perform action: @escaping () -> Void) -> some View {
        modifier(ViewDidLoadModifier(perform: action))
    }
}

private struct ViewDidLoadModifier: ViewModifier {

    @State private var didLoad = false
    private let action: () -> Void

    init(perform action: @escaping () -> Void) {
        self.action = action
    }

    func body(content: Content) -> some View {
        content.task {
            guard !didLoad else { return }
            didLoad = true
            action()
        }
    }
}
