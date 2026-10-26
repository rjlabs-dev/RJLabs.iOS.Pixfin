import SharedUI
import SwiftUI

/// A quiet introduction after the reader explores growth. The postcard is exactly what the
/// Share action exports; the shell keeps both Share and Continue pinned below it.
struct OnboardingCompanionShareScreen: View {
    let introduction: CompanionIntroductionShareData?
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 12)

                    title
                        .font(.largeTitle.bold())
                        .sceneOverlayForegroundStyle()
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused(focusedStep, equals: .companionShare)

                    if let introduction {
                        postcard(introduction, viewport: viewport.size)
                    }

                    Spacer(minLength: 12)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, minHeight: viewport.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var title: Text {
        guard let introduction else { return Text("Onboarding.CompanionShare.Title.NoName", bundle: .module) }
        return Text("Onboarding.CompanionShare.Title \(introduction.name)", bundle: .module)
    }

    private func postcard(_ introduction: CompanionIntroductionShareData, viewport: CGSize) -> some View {
        let size = ShareCardFormat.feed.size
        let availableWidth = max(0, viewport.width - 48)
        let comfortableWidth = max(180, (viewport.height - 160) / 1.25)
        let width = min(320, min(availableWidth, comfortableWidth))
        let scale = width / size.width
        return CompanionIntroductionCard(data: introduction)
            .scaleEffect(scale)
            .frame(width: width, height: size.height * scale)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.primary.opacity(0.12), lineWidth: 1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Onboarding.CompanionShare.Preview \(introduction.name)", bundle: .module))
            .accessibilityIdentifier(AccessibilityID.Onboarding.companionSharePreview)
    }
}
