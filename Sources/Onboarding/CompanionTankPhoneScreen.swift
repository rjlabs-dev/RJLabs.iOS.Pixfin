import Models
import SharedUI
import SwiftUI

/// A phone's screen showing the reader's companion on the Tank tab, as onboarding page one draws
/// its betta (`OnboardingConceptTankScreen`): the tank's water, the creature swimming in it at
/// the stage before its last, a clear sky matching the photograph's time of day, and the tank's
/// weather layout. For the paywall's prices page, whose photographed phone shows it.
///
/// **Laid out at a phone's size and scaled to the space it is given**, filling it and centred, so
/// the chrome keeps the tank's measurements however small the photograph draws the phone. The
/// space is a phone screen's shape, near enough; what runs over is cut off.
///
/// Decorative to VoiceOver, and nothing on it takes a tap.
public struct CompanionTankPhoneScreen: View {

    let species: Species
    let journeyID: Journey.ID?
    let name: String
    let reduceMotion: Bool
    let now: Date
    let weather: CompanionTankWeather

    /// - Parameters:
    ///   - species: The creature in the tank.
    ///   - journeyID: The water it swims in, or `nil` for its theme's default scene.
    ///   - name: What the tank calls it, or empty for its species' suggested name.
    ///   - now: The moment the screen is dated from: its day count and today's walk.
    ///   - weather: The example sky's time of day, independent of the reader's clock.
    public init(
        species: Species,
        journeyID: Journey.ID?,
        name: String,
        reduceMotion: Bool,
        now: Date,
        weather: CompanionTankWeather = .clearDay
    ) {
        self.species = species
        self.journeyID = journeyID
        self.name = name
        self.reduceMotion = reduceMotion
        self.now = now
        self.weather = weather
    }

    public var body: some View {
        GeometryReader { proxy in
            let chrome = OnboardingConceptChrome.phone
            let screen = chrome.screen
            let scale = max(proxy.size.width / screen.width, proxy.size.height / screen.height)
            let sample = OnboardingConceptSample(now: now)
            OnboardingConceptTankScreen(
                sample: sample,
                tank: sample.tank(of: species, journeyID: journeyID, name: name),
                reduceMotion: reduceMotion,
                chrome: chrome,
                weather: weather
            )
            .frame(width: screen.width, height: screen.height)
            .scaleEffect(scale)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
