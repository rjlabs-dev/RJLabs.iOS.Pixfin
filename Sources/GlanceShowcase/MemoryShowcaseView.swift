#if os(iOS)
import AppDependencies
import Foundation
import Models
import SharedUI
import SwiftUI

/// The App Store deck's **05_Memories** frame: one memory share card alone on the screen, for the
/// studio to cut out and fan with the other two. The card is the app's own
/// (`ShareCardView(.memory)`, what a reader shares from a memory's viewer) drawn from a seeded
/// memory: one of three photos of an ordinary walk that ship with this target, the day's steps,
/// the reader's line and the date.
///
/// One card a launch, at the widest the screen allows: the studio draws the front card at about
/// 0.67 of an iPhone canvas, and a card drawn pixel for pixel stays sharp. Scaled with
/// `scaleEffect` from the card's authored size, which SwiftUI renders as vectors and the photo at
/// its own resolution, so nothing in it is soft.
///
/// Marketing-only: `RootView` swaps the whole app for this when
/// `UITestLaunchValue.screenshotMemory` names a card (DEBUG).
public struct MemoryShowcaseView: View {

    /// Which of the three memories: the park card in front of the fan, and the two behind it.
    public enum Card: String, Sendable {
        case park = "1"
        case seaside = "2"
        case retriever = "3"

        /// The photo's file in this target's `Memories` resources.
        var photo: String {
            switch self {
            case .park: "memory-park"
            case .seaside: "memory-seaside"
            case .retriever: "memory-retriever"
            }
        }

        /// The day's steps, as Health would give them for that day.
        var steps: Int {
            switch self {
            case .park: 8_412
            case .seaside: 6_930
            case .retriever: 11_205
            }
        }

        /// The reader's own line, as typed: kept in English in every language, as a reader's
        /// line is in the language they wrote it in.
        var caption: String {
            switch self {
            case .park: "Walked to the park after work"
            case .seaside: "Sunrise by the sea"
            case .retriever: "Max found the best stick"
            }
        }

        /// How many days before the capture it was kept: the three in one week, the park last.
        var daysAgo: Int {
            switch self {
            case .park: 1
            case .seaside: 6
            case .retriever: 3
            }
        }
    }

    let card: Card

    public init(card: Card) {
        self.card = card
    }

    public var body: some View {
        GeometryReader { geo in
            let format = ShareCardFormat.feed
            let scale = min(geo.size.width * 0.9 / format.size.width, geo.size.height * 0.8 / format.size.height)
            ZStack {
                Color.black
                    .accessibilityElement()
                    .accessibilityLabel(Text(verbatim: "05_Memories"))
                    .accessibilityIdentifier(AccessibilityID.MemoryShowcase.root)

                if let data = memory {
                    ShareCardView(content: .memory(data), format: format)
                        .scaleEffect(scale)
                        .frame(width: format.size.width * scale, height: format.size.height * scale)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: AccessibilityID.MemoryShowcase.card))
                        .accessibilityIdentifier(AccessibilityID.MemoryShowcase.card)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .statusBarHidden()
        // The cards follow the app's appearance, and the deck's captures are Light.
        .environment(\.colorScheme, .light)
    }

    /// The seeded memory: the photo, its line, its day's steps, on Still Water, the teal every
    /// tank in the deck swims in.
    private var memory: MemoryShareData? {
        guard
            let url = Bundle.module.url(forResource: card.photo, withExtension: "jpg"),
            let photo = try? Data(contentsOf: url)
        else { return nil }
        let date = Calendar.current.date(byAdding: .day, value: -card.daysAgo, to: Date()) ?? Date()
        let scene = BundledJourneyRepository().scene(
            journeyID: BundledJourneyRepository.JourneyID.stillWater, theme: .freshwater, progress: 0.4
        )
        return MemoryShareData(photo: photo, caption: card.caption, date: date, steps: card.steps, theme: .freshwater, scene: scene)
    }
}
#endif
