import Foundation

/// What the diving buddy has already said, so its next line can be a new one: how far its
/// hello story has got, which lines it has used, and how many lines taps and calls have drawn
/// today. The picker (`DiverLinePicker` in `Diver`) reads it and hands back the next value; it
/// is persisted between launches.
///
/// Lines are named by their stable keys (`Diver.Line.Joke.07`), which are frozen once shipped,
/// so a stored history keeps meaning the same lines across updates. Every field decodes to its
/// starting value when it is missing, so a field added later reads an older history as fresh.
public struct DiverLineHistory: Codable, Equatable, Sendable {

    /// How many parts of the hello story have been told. The story advances one part per
    /// hello, by visit and never by date, so a day without a visit loses nothing.
    public var storyPartsTold: Int
    /// How many hellos have come since the story ended, which spaces out the weather and
    /// time-of-day reactions among them.
    public var hellosAfterStory: Int
    /// The keys of the lines used in each pool's current round. A pool's lines come back only
    /// once all of them have been used.
    public var shown: Set<String>
    /// The key of the last line drawn from each pool, by pool, so a pool that starts a new
    /// round never opens it with the line it just closed on.
    public var lastShown: [String: String]
    /// The day `linesToday` and `shownToday` count, or `nil` before any tap or call.
    public var day: DayKey?
    /// How many lines taps and calls have drawn on `day`, the out-of-lines one included.
    public var linesToday: Int
    /// The keys taps and calls drew on `day` in order, which they repeat once the day's new
    /// lines run out.
    public var shownToday: [String]
    /// The day and stage the hello last opened on, so it opens on them again only once one has
    /// changed (or the tank has); `nil` before the first announcement.
    public var announcedProgress: AnnouncedProgress?

    /// The tank, its day number and the creature's stage index a hello announced.
    public struct AnnouncedProgress: Codable, Equatable, Sendable {
        public var tankID: UUID
        public var day: Int
        public var stageIndex: Int

        public init(tankID: UUID, day: Int, stageIndex: Int) {
            self.tankID = tankID
            self.day = day
            self.stageIndex = stageIndex
        }
    }

    public init(
        storyPartsTold: Int = 0,
        hellosAfterStory: Int = 0,
        shown: Set<String> = [],
        lastShown: [String: String] = [:],
        day: DayKey? = nil,
        linesToday: Int = 0,
        shownToday: [String] = [],
        announcedProgress: AnnouncedProgress? = nil
    ) {
        self.storyPartsTold = storyPartsTold
        self.hellosAfterStory = hellosAfterStory
        self.shown = shown
        self.lastShown = lastShown
        self.day = day
        self.linesToday = linesToday
        self.shownToday = shownToday
        self.announcedProgress = announcedProgress
    }

    /// A buddy that has said nothing yet.
    public static let fresh = DiverLineHistory()

    private enum CodingKeys: String, CodingKey {
        case storyPartsTold, hellosAfterStory, shown, lastShown, day, linesToday, shownToday
        case announcedProgress
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.storyPartsTold = try container.decodeIfPresent(Int.self, forKey: .storyPartsTold) ?? 0
        self.hellosAfterStory = try container.decodeIfPresent(Int.self, forKey: .hellosAfterStory) ?? 0
        self.shown = try container.decodeIfPresent(Set<String>.self, forKey: .shown) ?? []
        self.lastShown = try container.decodeIfPresent([String: String].self, forKey: .lastShown) ?? [:]
        self.day = try container.decodeIfPresent(DayKey.self, forKey: .day)
        self.linesToday = try container.decodeIfPresent(Int.self, forKey: .linesToday) ?? 0
        self.shownToday = try container.decodeIfPresent([String].self, forKey: .shownToday) ?? []
        self.announcedProgress = try container.decodeIfPresent(AnnouncedProgress.self, forKey: .announcedProgress)
    }
}
