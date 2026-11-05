import CreatureCarousel
import Models
import SharedUI
import SwiftUI

/// The tour's page after the walk-time page: "Pip will know when it's dry", and the ask for
/// location that lets Pixfin check the forecast for the time the reader walks. Its controls are
/// in the shell's pinned bar below the page (`OnboardingStepControls`): the Continue that presents
/// the system location prompt, or, once iOS has declined, Open Settings with Not now beside it.
///
/// **The title names the payoff, not the permission.** Nobody wants to share their location; a
/// reader who said the weather gets in the way does want to know when it is dry. The line under
/// it leads with that obstacle when the reader ticked it on the obstacles page.
///
/// **The picture promises nothing it cannot keep**: a sky over the companion's tank, with the
/// reader's own walk time from the walk-time page. No temperature and no "dry until" time,
/// since nothing has been forecast yet - the page only asks. With no time kept ("It changes day to
/// day") the sky is drawn without one.
///
/// **It scrolls only when it must**, the reminders page's rule: the title carries a name of up to
/// 32 characters, which a larger text size can push past the page.
struct OnboardingWeatherScreen: View {

    /// The name to say, or `nil` for the page's no-name copy.
    let name: String?
    /// The creature whose tank the picture draws, or `nil`, which draws the sky alone.
    let companion: Species?
    /// The time the walk-time page kept, or `nil` after "It changes day to day" and in the
    /// Settings replay, which asks no questions.
    let walkTime: (hour: Int, minute: Int)?
    /// Whether the reader ticked "The weather" on the obstacles page, which the line under the
    /// title leads with.
    let saidWeather: Bool
    let reduceMotion: Bool
    /// The screen's height with its safe areas, which the commit page's tank is a third of. The
    /// picture's tank takes that size on an iPad, where the phone's size left it small in the
    /// middle of a page with room to spare.
    let screenHeight: CGFloat
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    /// Not `private`: a private stored property would make the memberwise initializer private
    /// too, out of reach of the shell that builds this screen.
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.verticalSizeClass) var verticalSizeClass
    @Environment(\.displayScale) var displayScale

    /// How much larger than a phone's the picture is drawn: on a regular-by-regular screen, as
    /// large as the commit page's tank, so the two pages draw the companion at one size; on a
    /// phone, as it always was.
    private var pictureScale: CGFloat {
        guard horizontalSizeClass == .regular, verticalSizeClass == .regular else { return 1 }
        let side = CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale)
        return max(1, side / OnboardingWeatherPicture.tankSide)
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            page
            ScrollView {
                page
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var page: some View {
        // The reminders page's layout: the title block where a centred stack would put it, and
        // the picture centred in the space above it.
        OnboardingRemindersLayout(spacing: 24) {
            // Dropped at accessibility sizes, where the page needs every point for its copy, on
            // the reminders page's rule.
            if !dynamicTypeSize.isAccessibilitySize {
                OnboardingWeatherPicture(
                    companion: companion,
                    walkTime: walkTime,
                    reduceMotion: reduceMotion,
                    scale: pictureScale
                )
                    .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
                    // A picture of what the title promises, which the title and the line under
                    // it say in words.
                    .accessibilityHidden(true)
            }

            VStack(spacing: 12) {
                title
                    .font(.largeTitle.bold())
                    .sceneOverlayForegroundStyle()
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, OnboardingPitchArt.Metrics.horizontalMargin)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .weather)

                subtitle
                    .font(.body)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
        }
    }

    /// "Pip will know when it's dry", or "Know when it's dry" with no name. The name is the
    /// reader's own text, so it goes in as an argument, never as part of a key.
    private var title: Text {
        guard let name else { return Text("Onboarding.Weather.Title.NoName", bundle: .module) }
        return Text("Onboarding.Weather.Title \(name)", bundle: .module)
    }

    /// What the reader gets, led by the obstacle when they named it.
    private var subtitle: Text {
        saidWeather
            ? Text("Onboarding.Weather.Subtitle.SaidWeather", bundle: .module)
            : Text("Onboarding.Weather.Subtitle", bundle: .module)
    }
}

/// The weather page's picture: a band of sky - a sun, and a cloud beside it - over the top of the
/// companion's tank, with the reader's walk time on a glass chip in the sky.
///
/// **Still**, so Reduce Motion has nothing to take from it but the tank's own water, which it
/// passes on. **Held to the default text size**, as the tour holds its pictures: the chip is part
/// of a picture, not text to read, and the page says the same in words.
///
/// **The sky's colours are the system's**, never hex literals: a blue that deepens in Dark mode,
/// and the system yellow and white for the sun and the cloud.
struct OnboardingWeatherPicture: View {

    let companion: Species?
    let walkTime: (hour: Int, minute: Int)?
    let reduceMotion: Bool
    /// How much larger than a phone's the whole picture is drawn - the sky, its sun, cloud and
    /// chip, and the tank together, so on an iPad it is the phone's picture at a larger size.
    var scale: CGFloat = 1

    /// The picture's widest on a phone: about the tank the commit page draws, so the page reads
    /// as the same tank under a sky rather than a new picture.
    static let maxWidth: CGFloat = 260
    /// How far the tank is inset from the sky's sides on a phone.
    static let tankInset: CGFloat = 24
    /// The tank's side on a phone, which `scale` multiplies.
    static var tankSide: CGFloat { maxWidth - 2 * tankInset }

    var body: some View {
        // A gap rather than an overlap: overlapping, the tank's rim cut through the sky's lower
        // edge, and the two read as cards colliding rather than a sky above the water.
        VStack(spacing: 12 * scale) {
            sky
            if let companion {
                CreatureCarouselTank(species: companion, reduceMotion: reduceMotion)
                    .aspectRatio(1, contentMode: .fit)
                    .padding(.horizontal, Self.tankInset * scale)
            }
        }
        .frame(maxWidth: Self.maxWidth * scale)
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    private var sky: some View {
        let shape = RoundedRectangle(cornerRadius: 22 * scale, style: .continuous)
        return ZStack {
            shape
                .fill(LinearGradient(
                    colors: [Color.blue.opacity(0.75), Color.cyan.opacity(0.55)],
                    startPoint: .top,
                    endPoint: .bottom
                ))

            HStack(alignment: .center, spacing: 0) {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 40 * scale))
                    .foregroundStyle(.yellow)
                    .padding(.leading, 18 * scale)
                Image(systemName: "cloud.fill")
                    .font(.system(size: 30 * scale))
                    .foregroundStyle(.white)
                    .offset(x: -10 * scale, y: 10 * scale)
                Spacer(minLength: 8 * scale)
                if let walkTime {
                    timeChip(walkTime)
                        .padding(.trailing, 14 * scale)
                }
            }
        }
        .frame(height: 84 * scale)
        .overlay {
            shape.strokeBorder(Color.white.opacity(0.85), lineWidth: 2)
        }
    }

    /// The walk time on a glass chip: the reader's own, in their own 12- or 24-hour clock.
    private func timeChip(_ time: (hour: Int, minute: Int)) -> some View {
        HStack(spacing: 6 * scale) {
            Image(systemName: "figure.walk")
            Text(
                OnboardingWalkTimeClock.date(hour: time.hour, minute: time.minute),
                format: .dateTime.hour().minute()
            )
            .monospacedDigit()
        }
        // On an iPad, the subheadline's size at the default text size, which the picture is
        // held to, grown with the rest of the picture.
        .font(scale == 1 ? .subheadline.weight(.semibold) : .system(size: 15 * scale, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 12 * scale)
        .padding(.vertical, 8 * scale)
        .glassSurface(in: Capsule(), clear: true)
    }
}
