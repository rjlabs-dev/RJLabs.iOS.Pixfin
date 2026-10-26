import SharedUI
import SwiftUI

/// A quiet introduction after the reader explores growth. A generic social feed shows the
/// actual share caption and postcard together; Share and Continue stay pinned below it.
struct OnboardingCompanionShareScreen: View {
    let introduction: CompanionIntroductionShareData?
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    @State private var naturalPreviewHeight: CGFloat = 0

    var body: some View {
        GeometryReader { viewport in
            VStack(spacing: 24) {
                title
                    .font(.largeTitle.bold())
                    .sceneOverlayForegroundStyle()
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .companionShare)

                if let introduction {
                    socialFeed(introduction)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .frame(width: viewport.size.width, height: viewport.size.height)
        }
    }

    private var title: Text {
        guard let introduction else { return Text("Onboarding.CompanionShare.Title.NoName", bundle: .module) }
        return Text("Onboarding.CompanionShare.Title \(introduction.name)", bundle: .module)
    }

    private func socialFeed(_ introduction: CompanionIntroductionShareData) -> some View {
        GeometryReader { room in
            let availableWidth = max(0, room.size.width) * 0.9
            let width = min(380, availableWidth)
            let widthScale = availableWidth / max(1, width)
            let heightScale = max(0, room.size.height) / max(1, naturalPreviewHeight)
            let scale = min(1.35, min(widthScale, heightScale))

            OnboardingSocialFeedPreview(introduction: introduction, width: width)
                // Measure the complete post at its natural size, including the footer and
                // rounded background, before fitting it into the space below the title.
                // Enlarge modestly on wider windows so the title stays prominent and the
                // post keeps breathing room. Both dimensions still keep the footer visible.
                .fixedSize(horizontal: true, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    naturalPreviewHeight = $0
                }
                .scaleEffect(scale)
                .opacity(naturalPreviewHeight > 0 ? 1 : 0)
                .frame(width: room.size.width, height: room.size.height)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Onboarding.CompanionShare.Preview \(introduction.caption)", bundle: .module))
                .accessibilityIdentifier(AccessibilityID.Onboarding.companionSharePreview)
        }
    }
}
