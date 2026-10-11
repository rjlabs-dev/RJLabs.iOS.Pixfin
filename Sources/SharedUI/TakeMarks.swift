#if DEBUG && os(iOS)
import Foundation
import SwiftUI
import UIKit

/// The moments a take for the App Store preview is cut on, which the app writes down while the
/// take is recorded (`TakeMarks`).
///
/// Each is the moment something happens on screen rather than the moment a reducer decided it,
/// since the edit cuts on what the viewer sees.
public enum TakeMark: String, Sendable {

    /// The clap's first frame drawn: the app's window solid magenta.
    case clap

    /// The clap came down, and the app's own screen took its place. The recorder finds this
    /// frame in the video and measures every other mark from it, so how long the launch took
    /// never matters.
    case launch

    /// A stage-up's flourish starting - the glow and the bubbles, as the steps bar stops at its
    /// line. Carries the stage the creature grows into.
    case stageUp

    /// The finished tank's screen appearing: "Tank complete!".
    case complete

    /// The day's goal cheered: the creature's loop-the-loop.
    case cheer

    /// The Gallery starting to scroll by itself (`VideoShot.galleryScroll`): the first frame it
    /// moves.
    case scroll

    /// The onboarding plan page's line starting to climb toward 8,000 a day (`VideoShot.plan`):
    /// the first frame of its drawing.
    case planLine

    /// The tank's creature drawn again after the span it was hidden for from the launch
    /// (`UITestLaunchValue.videoCreatureArrives`): the studio's own copy of the sprite has swum in
    /// and landed where the app draws it, and hands it over here. Carries where it is drawn
    /// (`TakeCreatureFrame`).
    case creatureShown

    /// The tank's creature hidden at a stage-up's swap (`UITestLaunchArgument.videoCreatureLeaves`),
    /// the trough of the flourish where the old stage has faded to almost nothing: the studio's
    /// copy of the new stage takes over from the same place and swims out of the phone. Carries
    /// where it was drawn (`TakeCreatureFrame`).
    case creatureHidden

    /// A water take's water on screen (`UITestLaunchValue.videoWater`), written once the clap has
    /// come down: what such a take runs until, since nothing happens in it.
    case water

    /// The tank's steps panel - the bar and today's walk, in their glass - on screen, and again
    /// each time it moves or changes size: the social reel lifts it out of the phone as a close-up
    /// laid over it, so the studio cuts it from where the app says it is rather than from a
    /// capture whose words, and so whose height, can differ. Carries where (`TakeViewFrame`).
    case stepsPanel

    /// The tank's steps bar alone - "Steps", the bar and its count - on screen, and again each time
    /// it moves or changes size: the social reel's close-up of it. Carries where (`TakeViewFrame`).
    case stepsBar
}

/// Where a view is drawn, as a mark's detail: `x,y,w,h,screenW,screenH`, its frame and the
/// window's size in the window's points, so the studio can find it in the take whatever its scale.
public enum TakeViewFrame {

    public static func detail(frame: CGRect, screen: CGSize) -> String {
        [frame.minX, frame.minY, frame.width, frame.height, screen.width, screen.height]
            .map { String(format: "%.3f", Double($0)) }
            .joined(separator: ",")
    }
}

/// Where a take's creature is drawn, as a mark's detail: `cx,cy,w,h,rotation,screenW,screenH`,
/// the sprite's centre and its unrotated size in the window's points, its rotation in radians
/// clockwise on screen, and the window's size in points - so the studio can draw the app's own
/// sprite on exactly those pixels of the take, whatever its scale.
public enum TakeCreatureFrame {

    public static func detail(center: CGPoint, size: CGSize, clockwiseRotation: CGFloat, screen: CGSize) -> String {
        [center.x, center.y, size.width, size.height, clockwiseRotation, screen.width, screen.height]
            .map { String(format: "%.3f", Double($0)) }
            .joined(separator: ",")
    }
}

/// The marks a take is cut on, written into the app's own container while the studio's take
/// recorder films the app (`UITestLaunchArgument.recordTake`).
///
/// **Times are the Mac's wall clock**, which the simulator shares. The recorder reads them as the
/// take runs, to know when it has played out, but times the take against the video: it finds
/// the clap coming down (`TakeMark.launch`) and measures every other mark from that one, so the
/// launch's latency, and whenever the recording happened to start, cancel out.
///
/// The file is rewritten whole, atomically, at every mark, so it is a complete JSON document
/// whenever the recorder reads it - which it does while the take runs, to know when the moment
/// that ends the take has passed:
///
/// ```json
/// {
///   "language": "en",
///   "locale": "en_US",
///   "timeScale": 8,
///   "marks": [
///     { "mark": "clap", "time": 1791021320.031 },
///     { "mark": "launch", "time": 1791021321.534 },
///     { "mark": "stageUp", "time": 1791021405.177, "detail": "mature" }
///   ]
/// }
/// ```
///
/// The language, the region and the time scale are what the app actually ran with, so the
/// recorder can refuse a take whose launch values didn't land - a take recorded in English for
/// another locale, or at real time.
///
/// DEBUG only, and only on a UI-test launch carrying `recordTake`: anywhere else `record(_:)`
/// does nothing.
public enum TakeMarks {

    /// Whether this launch is being recorded as a take.
    public static let isRecording: Bool =
        UITestLaunchArgument.uiTestRun.isEnabled && UITestLaunchArgument.recordTake.isEnabled

    /// Where the marks are written: the app's own container, which the recorder reaches from the
    /// Mac through `xcrun simctl get_app_container`.
    public static let file: URL = URL.cachesDirectory.appending(path: "take-marks.json")

    /// When the clap came down, on the display's clock (`CACurrentMediaTime()`): the take's
    /// first moment. Nil while the clap is up, and on any launch that isn't a take.
    ///
    /// What an action timed on screen counts its beat from (`View.scrollsByItself`), so the
    /// beat lasts as long into the take however long the launch took.
    @MainActor public fileprivate(set) static var launchedAt: CFTimeInterval?

    /// Writes `mark` down, stamped now. Nothing unless this launch is a take.
    ///
    /// Stamped on the caller's thread, written on a queue of its own, so a mark costs the frame
    /// it is recorded in nothing measurable: a stall is what fails a take.
    public static func record(_ mark: TakeMark, detail: String? = nil) {
        guard isRecording else { return }
        let entry = Entry(mark: mark.rawValue, time: Date().timeIntervalSince1970, detail: detail)
        writer.async {
            entries.append(entry)
            write(entries)
        }
    }

    // MARK: The clap

    /// The clap's colour: one nothing else in the app comes near, so the recorder can't mistake
    /// any other frame for it.
    static let clapColor = Color(red: 1, green: 0, blue: 1)

    /// How long the clap stays up once the app is drawing steadily, in seconds of real time:
    /// long enough for the recording to hold it for many frames, and for the app under it to have
    /// settled, so the frame that replaces it lands on time.
    static let clapLength: CFTimeInterval = 2

    /// The longest pause between two frames that still counts as drawing steadily. A longer one
    /// starts the clap's count again: the app was still busy with its launch.
    static let clapHitch: CFTimeInterval = 0.25

    // MARK: Writing

    private struct Entry: Encodable, Sendable {
        let mark: String
        let time: Double
        let detail: String?
    }

    private struct Document: Encodable {
        let language: String?
        let locale: String
        let timeScale: Double
        let marks: [Entry]
    }

    private static let writer = DispatchQueue(label: "app.rjlabs.pixfin.take-marks", qos: .utility)

    /// Every mark of this launch, in order. Only ever touched on `writer`.
    private nonisolated(unsafe) static var entries: [Entry] = []

    private static func write(_ entries: [Entry]) {
        let document = Document(
            language: Bundle.main.preferredLocalizations.first,
            locale: Locale.current.identifier,
            timeScale: TimeScale.factor,
            marks: entries
        )
        guard let data = try? JSONEncoder().encode(document) else { return }
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: file, options: .atomic)
    }
}

extension View {

    /// Opens a take on the clap: the window solid magenta for a moment, then the app. The
    /// recorder finds the frame that replaces the clap in the video, and every mark is timed
    /// from it. No modifier at all unless this launch is a take.
    ///
    /// It goes on the window's root, above everything the app draws.
    public func takeClap() -> some View {
        modifier(TakeClap())
    }

    /// Writes `mark` with where this view is drawn (`TakeViewFrame`) once the clap is down, and
    /// again whenever its frame changes. No modifier at all unless this launch is a take.
    public func takeFrameMark(_ mark: TakeMark) -> some View {
        modifier(TakeFrameMark(mark: mark))
    }
}

/// `View.takeFrameMark(_:)`.
private struct TakeFrameMark: ViewModifier {

    let mark: TakeMark
    @State private var frame: CGRect = .zero
    @State private var recorded: CGRect?

    @ViewBuilder
    func body(content: Content) -> some View {
        if TakeMarks.isRecording {
            content
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { newFrame in
                    frame = newFrame
                    recordIfMoved()
                }
                .task {
                    while TakeMarks.launchedAt == nil {
                        try? await Task.sleep(for: .milliseconds(16))
                    }
                    recordIfMoved()
                }
        } else {
            content
        }
    }

    /// Records the frame once the clap is down, unless it is within half a point of the last.
    private func recordIfMoved() {
        guard TakeMarks.launchedAt != nil, frame.width > 0 else { return }
        if let recorded,
           abs(recorded.minX - frame.minX) < 0.5, abs(recorded.minY - frame.minY) < 0.5,
           abs(recorded.width - frame.width) < 0.5, abs(recorded.height - frame.height) < 0.5 {
            return
        }
        recorded = frame
        let screen = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first?.bounds.size }
            .first ?? .zero
        TakeMarks.record(mark, detail: TakeViewFrame.detail(frame: frame, screen: screen))
    }
}

/// `View.takeClap()`.
///
/// **The clap counts only once the app is drawing frames steadily, never from a moment in its
/// launch.** Counted from its view's task, or from the scene turning active, it came down unseen
/// on the iPad simulator: the launch screen stays up until the app's first frame is drawn, and
/// the tank's first frame there came over two seconds after the scene was active, so a clap
/// counted from either was gone, or only fading in, by the time the window appeared. Frames
/// arriving steadily, every one of them the clap, are frames on screen.
private struct TakeClap: ViewModifier {

    @State private var isUp = true

    @ViewBuilder
    func body(content: Content) -> some View {
        if TakeMarks.isRecording {
            content.overlay {
                if isUp {
                    TakeMarks.clapColor
                        .ignoresSafeArea()
                        .background {
                            SteadyFrames(length: TakeMarks.clapLength, hitch: TakeMarks.clapHitch) {
                                TakeMarks.record(.clap)
                            } onSteady: {
                                // Down in one frame, never animated: the frame that replaces it
                                // is what the take is timed from.
                                var transaction = Transaction()
                                transaction.disablesAnimations = true
                                withTransaction(transaction) { isUp = false }
                                TakeMarks.launchedAt = CACurrentMediaTime()
                                TakeMarks.record(.launch)
                            }
                        }
                }
            }
        } else {
            content
        }
    }
}

/// Calls `onSteady` once its window has drawn frames for `length` seconds with no pause between
/// two of them longer than `hitch`, and `onFirst` at the first frame it sees. Driven by the
/// display, so a launch still busy with its first frame counts for nothing.
private struct SteadyFrames: UIViewRepresentable {

    let length: CFTimeInterval
    let hitch: CFTimeInterval
    let onFirst: () -> Void
    let onSteady: () -> Void

    func makeUIView(context: Context) -> Probe {
        Probe(length: length, hitch: hitch, onFirst: onFirst, onSteady: onSteady)
    }

    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {

        private let length: CFTimeInterval
        private let hitch: CFTimeInterval
        private let onFirst: () -> Void
        private let onSteady: () -> Void
        private var link: CADisplayLink?
        private var steadySince: CFTimeInterval?
        private var last: CFTimeInterval?
        private var sawFirst = false

        init(
            length: CFTimeInterval,
            hitch: CFTimeInterval,
            onFirst: @escaping () -> Void,
            onSteady: @escaping () -> Void
        ) {
            self.length = length
            self.hitch = hitch
            self.onFirst = onFirst
            self.onSteady = onSteady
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
            guard window != nil else { return }
            let link = CADisplayLink(target: self, selector: #selector(drew(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        @objc private func drew(_ link: CADisplayLink) {
            let now = link.timestamp
            if !sawFirst {
                sawFirst = true
                onFirst()
            }
            if let last, now - last > hitch { steadySince = nil }
            last = now
            let since = steadySince ?? now
            steadySince = since
            guard now - since >= length else { return }
            link.invalidate()
            self.link = nil
            onSteady()
        }
    }
}
#endif
