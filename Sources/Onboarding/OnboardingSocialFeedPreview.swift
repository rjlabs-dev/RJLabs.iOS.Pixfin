import Foundation
import SharedUI
import SwiftUI

/// A social post illustration with the actual caption and card. Its decorative action row
/// carries no engagement counts, and sharing happens through the shell's real Share button.
struct OnboardingSocialFeedPreview: View {
    let introduction: CompanionIntroductionShareData
    let width: CGFloat

    private enum Metrics {
        static let inset: CGFloat = 12
        static let cornerRadius: CGFloat = 20
    }

    var body: some View {
        post
            .frame(width: width)
            .foregroundStyle(.primary)
            .background(.background)
            .clipShape(RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
                    .strokeBorder(.primary.opacity(0.12), lineWidth: 1)
            }
            // These familiar feed controls frame the preview; the real Share action lives in
            // the shell. Scroll gestures still belong to the screen's surrounding scroll view.
            .allowsHitTesting(false)
    }

    private var post: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(caption)
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            attachment
            actions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Metrics.inset)
    }

    /// The real caption with only its hashtag colored, as a feed would render it. User-
    /// entered names remain literal text, even if they contain Markdown or another hashtag.
    private var caption: AttributedString {
        var text = AttributedString(introduction.caption)
        if let range = text.range(of: "#Pixfin", options: .backwards) {
            text[range].foregroundColor = Color(red: 0.12, green: 0.61, blue: 0.95)
        }
        return text
    }

    private var attachment: some View {
        let size = ShareCardFormat.feed.size
        let attachmentWidth = max(0, width - 2 * Metrics.inset)
        let scale = attachmentWidth / size.width

        return CompanionIntroductionCard(data: introduction)
            .scaleEffect(scale)
            .frame(width: attachmentWidth, height: size.height * scale)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.primary.opacity(0.1), lineWidth: 0.5)
            }
    }

    private var actions: some View {
        HStack(spacing: 0) {
            ForEach(["heart", "bubble.left", "square.and.arrow.up"], id: \.self) { symbol in
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 24)
            }
        }
        .font(.system(size: 13))
        .accessibilityHidden(true)
    }
}
