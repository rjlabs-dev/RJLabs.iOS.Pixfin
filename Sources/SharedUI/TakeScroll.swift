#if DEBUG && os(iOS)
import SwiftUI
import UIKit

extension View {

    /// Scrolls the scroll view this content sits in from its top to its bottom by itself, for a
    /// take that films a scroll (`VideoShot.galleryScroll`): `hold` seconds into the take, over
    /// `duration` seconds, eased at both ends. Nothing at all unless `isOn`.
    ///
    /// **Driven by the display, on the take's own time.** Each frame puts the scroll view where
    /// the eased curve says it is by now, so the scroll runs at the capture's time scale by
    /// construction - seconds of the take are `TimeScale.factor` seconds of the display's - and a
    /// stalled frame is followed by one in the right place rather than a scroll that falls
    /// behind. An XCUITest swipe can't be slowed, and a scroll animated by SwiftUI or UIKit would
    /// have to be found and slowed wherever it keeps its time.
    ///
    /// The beat is counted from the clap coming down (`TakeMarks.launchedAt`), so the scroll
    /// starts as far into every take whatever the launch cost; on a launch that isn't a take,
    /// from the content first being on screen. Writes `TakeMark.scroll` on the frame the scroll
    /// starts.
    ///
    /// It goes on the scroll view's content, inside the `ScrollView`: it finds the scroll view
    /// by walking up from there.
    public func scrollsByItself(_ isOn: Bool, after hold: Double, over duration: Double) -> some View {
        modifier(ScrollsByItself(isOn: isOn, hold: hold, duration: duration))
    }
}

/// `View.scrollsByItself(_:after:over:)`: no modifier at all when it is off.
private struct ScrollsByItself: ViewModifier {

    let isOn: Bool
    let hold: Double
    let duration: Double

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOn {
            content.background(SelfScroller(hold: hold, duration: duration))
        } else {
            content
        }
    }
}

/// Moves the scroll view it lands in, a frame at a time, down the eased curve.
private struct SelfScroller: UIViewRepresentable {

    let hold: Double
    let duration: Double

    func makeUIView(context: Context) -> Probe {
        Probe(hold: hold, duration: duration)
    }

    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {

        private let hold: Double
        private let duration: Double
        private var link: CADisplayLink?
        /// When the content was first on screen, the beat's start on a launch that isn't a take.
        private var appeared: CFTimeInterval?
        /// Where the scroll started from: the top, wherever the bars put it then. Kept rather than
        /// read again, since a large title collapsing as the scroll goes moves the insets.
        private var from: CGFloat?
        private var finished = false

        init(hold: Double, duration: Double) {
            self.hold = hold
            self.duration = max(duration, 0.001)
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            link?.invalidate()
            link = nil
            guard window != nil, !finished else { return }
            let link = CADisplayLink(target: self, selector: #selector(drew(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        /// The nearest scroll view above this one: the one the content scrolls in.
        private var scrollView: UIScrollView? {
            var view = superview
            while let candidate = view {
                if let scrollView = candidate as? UIScrollView { return scrollView }
                view = candidate.superview
            }
            return nil
        }

        @objc private func drew(_ link: CADisplayLink) {
            guard let scrollView else { return }
            let now = link.timestamp
            let start: CFTimeInterval
            if TakeMarks.isRecording {
                // Not until the clap is down: the take starts there.
                guard let launched = TakeMarks.launchedAt else { return }
                start = launched
            } else {
                let appeared = self.appeared ?? now
                self.appeared = appeared
                start = appeared
            }
            let elapsed = (now - start) / TimeScale.factor - hold
            guard elapsed >= 0 else { return }

            let from = self.from ?? scrollView.contentOffset.y
            if self.from == nil {
                self.from = from
                TakeMarks.record(.scroll)
            }
            // The bottom is read every frame: a lazy grid can settle its height as rows come on
            // screen.
            let bottom = max(
                from,
                scrollView.contentSize.height + scrollView.adjustedContentInset.bottom - scrollView.bounds.height
            )
            let progress = min(1, elapsed / duration)
            let eased = progress * progress * (3 - 2 * progress)
            scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: from + (bottom - from) * eased)
            if progress >= 1 {
                finished = true
                link.invalidate()
                self.link = nil
            }
        }
    }
}
#endif
