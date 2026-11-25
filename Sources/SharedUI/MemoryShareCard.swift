#if os(iOS)
import Models
import SwiftUI
import UIKit

/// The shareable card for one memory: the steps the reader walked that day, over their photo,
/// on their tank's water.
///
/// **What a reader is proud of is the walk.** The card leads with it ("8,412 steps"), the photo
/// says where it went, and the line under it is theirs. Nothing of the app's own bookkeeping: no
/// creature in the corner and no name (they made it read as an app screenshot rather than the
/// reader's moment), and no "Day 12", which only means something inside the app. Posted as the
/// other cards are (4:5 feed), with the wordmark, so a friend sees where it came from.
///
/// Anatomy, top to bottom: the day's steps as the headline (left out when Health has none to
/// give, never a zero), the photo (cropped to fill a rounded frame), then the line and the date
/// beside the wordmark. The water is the tank's gradient and light without its particles: the
/// photo is the subject, and specks and fish drifting around it read as clutter.
///
/// `internal`: only `SharingService` builds it, and `@testable import SharedUI` exposes it to
/// snapshot tests.
struct MemoryShareCard: View {

    let data: MemoryShareData
    let format: ShareCardFormat

    /// The steps and the date follow the context's locale rather than the process's, as the
    /// other cards' numbers do, so a snapshot suite can pin it.
    @Environment(\.locale) private var locale

    /// Follows the app's appearance, as the other cards do: `SharingService` injects it.
    @Environment(\.colorScheme) private var colorScheme

    private var ink: ShareCardInk {
        ShareCardInk.resolve(scene: data.scene, theme: data.theme, colorScheme: colorScheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let steps = data.steps {
                stepsHeadline(steps)
                    .padding(.bottom, 16)
            }

            picture
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            footer
                .padding(.top, 18)
        }
        .padding(28)
        .frame(width: format.size.width, height: format.size.height)
        .shareWaterBackground(scene: data.scene, theme: data.theme, showsParticles: false)
    }

    // MARK: Header

    /// The day's walk, the one number on the card.
    private func stepsHeadline(_ steps: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "figure.walk")
                .font(.system(size: 26, weight: .bold))
            Text("Share.Memory.Steps \(steps.formatted(.number.locale(locale)))", bundle: .module)
                .font(.system(size: 32, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(ink.tier())
    }

    // MARK: Picture

    /// Filled and cropped, so every card keeps one frame whatever way the phone was held. A
    /// photo that cannot be decoded leaves the frame as a plain panel.
    @ViewBuilder
    private var picture: some View {
        if let image = UIImage(data: data.photo) {
            Color.clear
                .overlay {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
        } else {
            ink.panelFill(0.16)
        }
    }

    // MARK: Footer

    /// The line, then the date with the wordmark trailing.
    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let caption = data.caption {
                Text(verbatim: caption)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(ink.tier())
            }
            HStack(alignment: .firstTextBaseline) {
                Text(data.date, format: .dateTime.day().month(.wide).year().locale(locale))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.tier(0.85))
                Spacer(minLength: 12)
                Text(verbatim: "Pixfin")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .tracking(3)
                    .foregroundStyle(ink.wordmark)
            }
        }
    }
}
#endif
