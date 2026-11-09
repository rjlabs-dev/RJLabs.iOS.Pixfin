import Foundation

/// The reader's answers to the onboarding tour, one field per question.
///
/// **Every field is optional, and `nil` means "not asked".** The tour's pages ship one
/// build at a time, a returning subscriber skips the questions, and the Settings replay
/// asks none of them, so whatever reads a field has to handle it being absent: a
/// no-name variant for every string that says the companion's name, and a default
/// wherever an answer sets a number.
///
/// **Each page writes its own field, when its Continue is tapped, and nothing else
/// writes here.** The Settings replay reads the profile and never writes it.
///
/// **It records one install's run through the tour, not progress**, so it is stored on
/// the device alone and never mirrored to CloudKit (`@Shared(.onboardingProfile)`).
///
/// **Nothing HealthKit-derived is stored here.** The plan's numbers are read from Health,
/// shown and dropped. Which answers may ride an analytics event is decided per field:
/// the companion's species and journey may, and so may the obstacles, the other-apps
/// answers, the source and the placements. The companion's name never does, being the
/// reader's own text; nor do the goals or the activity level, which are health and
/// fitness data about the reader; and of the walk time only its option may, never the
/// time itself.
///
/// **The stored JSON is the property names and the enums' raw values**, so neither may be
/// renamed: a renamed one reads a saved profile back as unanswered. The raw values are
/// also the option ids the tour reports as an answer and puts, hyphenated, on each
/// option's accessibility id, and each enum lists its cases in the order its page shows
/// them.
public struct OnboardingProfile: Codable, Hashable, Sendable {

    /// The species the reader chose to walk with (`Species.id`), on the tour's
    /// `companion` page.
    public var companionSpeciesID: String?
    /// The journey that species' carousel tank was drawn in (`Journey.id`), which is the
    /// water the rest of the tour swims in and the tank the purchase starts.
    public var companionJourneyID: String?
    /// The name the reader gave their companion, trimmed and at most 32 characters.
    public var companionName: String?
    /// What the reader wants from walking. Several may be chosen.
    public var goals: Set<Goal>?
    /// How active the reader's days are, which sets the plan's starting goal when Apple
    /// Health cannot.
    public var activity: Activity?
    /// What gets in the way of walking more. Several may be chosen.
    public var obstacles: Set<Obstacle>?
    /// Whether the reader has tried other step or habit apps: `yes`, or `no` when Pixfin is
    /// their first.
    public var triedOtherApps: OtherApps?
    /// What made the reader stop using them. Asked only after a yes. Several may be chosen.
    ///
    /// **It counts only while `triedOtherApps` is `yes`.** A reader who kept reasons, went
    /// back and answered no keeps them here, since each page writes only its own field;
    /// answering yes again finds them chosen. Whatever reads it has to check the yes as well.
    ///
    /// **Stored under its old key, `otherAppsReason`**, from when the page took one answer, and
    /// a profile saved then, holding a single reason there, reads back as a set of that one
    /// (`init(from:)`).
    public var otherAppsReasons: Set<OtherAppsReason>?
    /// Where the reader heard about Pixfin.
    public var source: Source?
    /// Where the reader wants their companion to live. Several may be chosen.
    public var placements: Set<Placement>?
    /// When the reader can usually walk, and the time a reminder was set for.
    public var walkTime: WalkTime?

    public init(
        companionSpeciesID: String? = nil,
        companionJourneyID: String? = nil,
        companionName: String? = nil,
        goals: Set<Goal>? = nil,
        activity: Activity? = nil,
        obstacles: Set<Obstacle>? = nil,
        triedOtherApps: OtherApps? = nil,
        otherAppsReasons: Set<OtherAppsReason>? = nil,
        source: Source? = nil,
        placements: Set<Placement>? = nil,
        walkTime: WalkTime? = nil
    ) {
        self.companionSpeciesID = companionSpeciesID
        self.companionJourneyID = companionJourneyID
        self.companionName = companionName
        self.goals = goals
        self.activity = activity
        self.obstacles = obstacles
        self.triedOtherApps = triedOtherApps
        self.otherAppsReasons = otherAppsReasons
        self.source = source
        self.placements = placements
        self.walkTime = walkTime
    }

    private enum CodingKeys: String, CodingKey {
        case companionSpeciesID, companionJourneyID, companionName, goals, activity, obstacles
        case triedOtherApps
        case otherAppsReasons = "otherAppsReason"
        case source, placements, walkTime
    }

    /// Written out for the reasons alone, which were one answer before the page took several:
    /// a saved single reason reads back as a set of it, where the synthesized decoder would
    /// fail on it and lose the whole profile. Every other field decodes as it always has.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        companionSpeciesID = try container.decodeIfPresent(String.self, forKey: .companionSpeciesID)
        companionJourneyID = try container.decodeIfPresent(String.self, forKey: .companionJourneyID)
        companionName = try container.decodeIfPresent(String.self, forKey: .companionName)
        goals = try container.decodeIfPresent(Set<Goal>.self, forKey: .goals)
        activity = try container.decodeIfPresent(Activity.self, forKey: .activity)
        obstacles = try container.decodeIfPresent(Set<Obstacle>.self, forKey: .obstacles)
        triedOtherApps = try container.decodeIfPresent(OtherApps.self, forKey: .triedOtherApps)
        if let reasons = try? container.decodeIfPresent(Set<OtherAppsReason>.self, forKey: .otherAppsReasons) {
            otherAppsReasons = reasons
        } else {
            otherAppsReasons = try container.decodeIfPresent(OtherAppsReason.self, forKey: .otherAppsReasons).map { [$0] }
        }
        source = try container.decodeIfPresent(Source.self, forKey: .source)
        placements = try container.decodeIfPresent(Set<Placement>.self, forKey: .placements)
        walkTime = try container.decodeIfPresent(WalkTime.self, forKey: .walkTime)
    }
}

extension OnboardingProfile {

    /// What the reader wants from walking. Handed back on the plan page.
    public enum Goal: String, Codable, CaseIterable, Hashable, Sendable {
        case energy
        case mood
        case weight
        case fitness
        case habit
        case outside
    }

    /// How active the reader's days are. Sets the day's walking goal while Apple Health
    /// has too little of their week to set it from.
    public enum Activity: String, Codable, CaseIterable, Hashable, Sendable {
        case sitting
        /// "Some walking". Stored and reported as `some`, but never named `some` in Swift:
        /// the answer is read as an optional, and in a switch over an optional `case .some`
        /// is `Optional.some`, which matches every answer given, without a warning.
        case someWalking = "some"
        case onFeet = "on_feet"
        case very
    }

    /// What gets in the way of walking more. Each one comes back on the page after it,
    /// with the thing Pixfin does about it.
    public enum Obstacle: String, Codable, CaseIterable, Hashable, Sendable {
        case forget
        case busy
        case scrolling
        case weather
        case boring
        case motivation
        case start
    }

    /// Whether the reader has tried other step or habit apps. After a yes the tour asks what
    /// made them stop, and the page after that answers their reason.
    ///
    /// **An enum rather than a `Bool`**, so the stored value is the option id, as every other
    /// answer's is: `yes` or `no` is what the profile holds, what the tour reports as the
    /// answer and, hyphenated, the end of its row's accessibility id. Neither case is named
    /// `some` or `none`, which a switch over the optional answer would read as `Optional`'s.
    public enum OtherApps: String, Codable, CaseIterable, Hashable, Sendable {
        case yes
        case no
    }

    /// What made the reader stop using another step or habit app, asked after a yes. The page
    /// after it answers the reasons with how Pixfin works differently.
    public enum OtherAppsReason: String, Codable, CaseIterable, Hashable, Sendable {
        case streak
        case meaning
        case forgot
        case effort
        case boring
    }

    /// Where the reader heard about Pixfin: the only per-reader channel data the app
    /// can have, with no attribution SDK and no person profiles.
    ///
    /// The cases are in the page's order. A stored value is what a saved answer and every
    /// `acquisition_source` row hold, so a case may move but is never renamed.
    public enum Source: String, Codable, CaseIterable, Hashable, Sendable {
        case appStore = "app_store"
        case webSearch = "web_search"
        case x
        case facebook
        case instagram
        case tiktok
        case ai
        case friend
        case other
    }

    /// Where the reader wants their companion to live, acted on after the purchase.
    public enum Placement: String, Codable, CaseIterable, Hashable, Sendable {
        case homeScreen = "home_screen"
        case lockScreen = "lock_screen"
        case watch
        case appOnly = "app_only"
    }

    /// When the reader can usually walk.
    ///
    /// **The time is the reader's, and never leaves the device**; only `option` may ride
    /// an analytics event. `hour` and `minute` are `nil` for `varies`, which sets no
    /// reminder.
    public struct WalkTime: Codable, Hashable, Sendable {

        public enum Option: String, Codable, CaseIterable, Hashable, Sendable {
            case morning
            case lunch
            case afterWork = "after_work"
            case evening
            case varies
        }

        public var option: Option
        public var hour: Int?
        public var minute: Int?

        public init(option: Option, hour: Int? = nil, minute: Int? = nil) {
            self.option = option
            self.hour = hour
            self.minute = minute
        }
    }
}
