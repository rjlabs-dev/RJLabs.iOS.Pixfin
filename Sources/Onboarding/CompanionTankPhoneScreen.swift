import CreatureSimulation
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
    let progress: CompanionTankProgress?
    let device: MockupDevice
    let completion: CompanionTankCompletion?
    let cue: CreatureShowcaseView.Cue?
    let growsInPlace: Bool

    /// - Parameters:
    ///   - species: The creature in the tank.
    ///   - journeyID: The water it swims in, or `nil` for its theme's default scene.
    ///   - name: What the tank calls it, or empty for its species' suggested name.
    ///   - now: The moment the screen is dated from: its day count and today's walk.
    ///   - weather: The example sky's time of day, independent of the reader's clock.
    ///   - progress: A point in the reader's own first tank, or `nil` for page one's example tank.
    ///   - device: The device whose screen this is, whose layout the tank takes. An iPhone by
    ///     default: the prices page's photograph is always of one.
    ///   - completion: Where in its celebration to draw the tank's completed screen - its
    ///     creature under the celebration's aura over "Tank complete!", its stats and "Start a
    ///     new tank" - as the paywall's showcase ends its loop, or `nil` for the active tank.
    ///     No sky on it, as the app draws none there.
    ///   - cue: A tank reaction for the creature to play, once each time its id changes, or
    ///     `nil`. The caller plays its sound and its tap, and hands none under Reduce Motion.
    ///   - growsInPlace: Whether a later stage plays the tank's stage-up, as by default, or
    ///     swaps in at once, for a caller that moved on to it out of sight.
    public init(
        species: Species,
        journeyID: Journey.ID?,
        name: String,
        reduceMotion: Bool,
        now: Date,
        weather: CompanionTankWeather = .clearDay,
        progress: CompanionTankProgress? = nil,
        device: MockupDevice = .iPhone,
        completion: CompanionTankCompletion? = nil,
        cue: CreatureShowcaseView.Cue? = nil,
        growsInPlace: Bool = true
    ) {
        self.growsInPlace = growsInPlace
        self.species = species
        self.journeyID = journeyID
        self.name = name
        self.reduceMotion = reduceMotion
        self.now = now
        self.weather = weather
        self.progress = progress
        self.device = device
        self.completion = completion
        self.cue = cue
    }

    /// Where the steps panel, with today's walk under the bar, sits on `device`'s screen, in
    /// points of `device.screen`: between the content's margins, its foot the tank's own distance
    /// above the tab bar. What the paywall's showcase zooms in on.
    public static func walkPanelFrame(on device: MockupDevice) -> CGRect {
        let chrome = device.conceptChrome
        let tank = OnboardingConceptTankScreen.TankChrome.self
        return CGRect(
            x: chrome.margin,
            y: tank.panelTop(in: chrome),
            width: chrome.contentWidth - 2 * chrome.margin,
            height: tank.panelHeight
        )
    }

    /// Where a notification banner lands on `device`'s screen, in points of `device.screen`:
    /// under the status bar, as wide as the screen allows up to a banner's width on an iPad, and
    /// about a two-line reminder tall. What the paywall's showcase drops the walk reminder into,
    /// and zooms in on.
    public static func notificationBannerFrame(on device: MockupDevice) -> CGRect {
        let chrome = device.conceptChrome
        let width = min(chrome.screen.width - 16, 420)
        return CGRect(
            x: (chrome.screen.width - width) / 2,
            y: max(chrome.safeAreaTop, 12) + 2,
            width: width,
            height: 96
        )
    }

    /// Where the sky sits on `device`'s screen, in points of `device.screen`: the band across the
    /// top with the sun and the weather readout, down to the waterline. What the paywall's
    /// showcase zooms in on for a reader whose obstacle is the weather.
    public static func skyFrame(on device: MockupDevice) -> CGRect {
        let chrome = device.conceptChrome
        return CGRect(
            x: 0,
            y: 0,
            width: chrome.contentWidth,
            height: OnboardingConceptWeatherSky.skyHeight(in: chrome)
        )
    }

    /// The tank this screen draws, as the widget and the watch would draw it: page one's example
    /// tank with `species` in it, or, with `progress`, the reader's own first tank at that point.
    /// The paywall's showcase hands the same snapshot to its widget and its watch, so the three
    /// show one tank.
    public static func snapshot(
        species: Species,
        journeyID: Journey.ID?,
        name: String,
        progress: CompanionTankProgress?,
        now: Date
    ) -> WatchTankSnapshot {
        let sample = OnboardingConceptSample(now: now)
        if let progress {
            return sample.tank(of: species, journeyID: journeyID, name: name, progress: progress)
        }
        return sample.tank(of: species, journeyID: journeyID, name: name)
    }

    public var body: some View {
        GeometryReader { proxy in
            // The tank tab as the app lays it out on `device`: a phone's, an iPad's, or a Duo's
            // in the posture it is held in.
            let chrome = device.conceptChrome
            let screen = chrome.screen
            let scale = max(proxy.size.width / screen.width, proxy.size.height / screen.height)
            let sample = OnboardingConceptSample(now: now)
            OnboardingConceptTankScreen(
                sample: sample,
                tank: Self.snapshot(species: species, journeyID: journeyID, name: name, progress: progress, now: now),
                reduceMotion: reduceMotion,
                chrome: chrome,
                weather: weather,
                completion: completion,
                cue: cue,
                growsInPlace: growsInPlace
            )
            .frame(width: screen.width, height: screen.height)
            // Never turned, so the glass can be real and blur the particles under the panel.
            .environment(\.onboardingConceptLiveGlass, true)
            .scaleEffect(scale)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Where the completed screen is in its celebration, as the paywall's showcase plays it: it
/// arrives with its creature still a stage short of grown, and the creature grows on it once -
/// the tank's stage-up, its rings and bubbles. What it does after, a spin say, is a cue.
public enum CompanionTankCompletion: Hashable, Sendable {
    /// The screen just up, the aura arriving, its creature a stage short of its last.
    case arriving
    /// The creature at its last stage: handed after `arriving`, it plays the stage-up.
    case grown
}

/// A point in the reader's own first tank, for the paywall's showcase to draw it at: how many of
/// the tank's steps are walked, how far today's walk has got against its goal, and which day of
/// the tank it is. The tank is a first one, so it asks for the first tank's budget.
public struct CompanionTankProgress: Hashable, Sendable {
    /// The tank's steps so far, of the first tank's budget.
    public let tankSteps: Int
    /// Today's steps so far.
    public let walkSteps: Int
    /// Today's goal.
    public let walkGoal: Int
    /// Which day of the tank it is, from 1.
    public let dayNumber: Int

    public init(tankSteps: Int, walkSteps: Int, walkGoal: Int, dayNumber: Int) {
        self.tankSteps = tankSteps
        self.walkSteps = walkSteps
        self.walkGoal = walkGoal
        self.dayNumber = max(1, dayNumber)
    }
}
