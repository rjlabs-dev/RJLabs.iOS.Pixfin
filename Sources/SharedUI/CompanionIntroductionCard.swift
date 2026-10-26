import Models
import SwiftUI

/// The same postcard shown in onboarding and rendered by the sharing service. It introduces
/// a companion without borrowing the completion portrait's achievement banner or statistics.
public struct CompanionIntroductionCard: View {
    private let data: CompanionIntroductionShareData
    private let format: ShareCardFormat

    @Environment(\.colorScheme) private var colorScheme

    public init(data: CompanionIntroductionShareData, format: ShareCardFormat = .feed) {
        self.data = data
        self.format = format
    }

    private var ink: ShareCardInk {
        ShareCardInk.resolve(scene: data.scene, theme: data.species.theme, colorScheme: colorScheme)
    }

    public var body: some View {
        VStack(spacing: 16) {
            creature
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text(verbatim: data.name)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(ink.tier())

                Text("Share.Introduction.Companion", bundle: .module)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(ink.tier(0.85))
            }
            .multilineTextAlignment(.center)

            Text(verbatim: "Pixfin")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(3)
                .foregroundStyle(ink.wordmark)
        }
        .padding(28)
        .frame(width: format.size.width, height: format.size.height)
        .background { ShareWaterBackdrop(scene: data.scene, theme: data.species.theme) }
    }

    @ViewBuilder
    private var creature: some View {
        // Shipped creature art faces right. Keep its native orientation in the preview and
        // the exported card, with aspect-fit sizing for every species.
        if let stage = data.species.growthStages.last,
           let art = data.species.image(.stage(stage)) {
            art.resizable().scaledToFit()
        } else {
            Image(systemName: data.species.symbolPlaceholder)
                .font(.system(size: 96, weight: .light))
                .foregroundStyle(ink.tier())
                .symbolRenderingMode(.hierarchical)
        }
    }
}
