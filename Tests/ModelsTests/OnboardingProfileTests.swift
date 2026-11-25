import Foundation
import Models
import Testing

/// The onboarding tour's answers (`OnboardingProfile`): what a new profile holds, what
/// survives being stored, and the option ids, which are stored values, analytics answers
/// and accessibility ids at once.
struct OnboardingProfileTests {

    @Test("a new profile has asked nothing: every field is nil")
    func newProfileAskedNothing() {
        let profile = OnboardingProfile()
        #expect(profile.companionSpeciesID == nil)
        #expect(profile.companionJourneyID == nil)
        #expect(profile.companionName == nil)
        #expect(profile.goals == nil)
        #expect(profile.activity == nil)
        #expect(profile.obstacles == nil)
        #expect(profile.triedOtherApps == nil)
        #expect(profile.otherAppsReasons == nil)
        #expect(profile.source == nil)
        #expect(profile.placements == nil)
        #expect(profile.walkTime == nil)
    }

    @Test("a profile with every field answered survives being stored and read back")
    func roundTrips() throws {
        let profile = OnboardingProfile(
            companionSpeciesID: "river-dolphin",
            companionJourneyID: "night-lilies",
            companionName: "Pinky",
            goals: [.energy, .mood],
            activity: .onFeet,
            obstacles: [.forget, .weather],
            triedOtherApps: .yes,
            otherAppsReasons: [.streak, .boring],
            source: .appStore,
            placements: [.homeScreen, .watch],
            walkTime: OnboardingProfile.WalkTime(option: .lunch, hour: 12, minute: 30)
        )
        let data = try JSONEncoder().encode(profile)
        #expect(try JSONDecoder().decode(OnboardingProfile.self, from: data) == profile)
    }

    /// Pages ship one build at a time, so a profile written before a question existed is
    /// read by a build that asks it. The field it never had has to read as not asked.
    @Test("a profile stored before a field existed reads that field as not asked")
    func missingFieldsReadAsNotAsked() throws {
        let empty = try JSONDecoder().decode(OnboardingProfile.self, from: Data("{}".utf8))
        #expect(empty == OnboardingProfile())

        let named = try JSONDecoder().decode(
            OnboardingProfile.self,
            from: Data(#"{"companionName":"Squirt","activity":"on_feet"}"#.utf8)
        )
        #expect(named == OnboardingProfile(companionName: "Squirt", activity: .onFeet))
    }

    @Test("a profile with a retired source keeps its other answers")
    func retiredSourceReadsAsUnanswered() throws {
        let profile = try JSONDecoder().decode(
            OnboardingProfile.self,
            from: Data(#"{"companionName":"Squirt","source":"retired_source"}"#.utf8)
        )
        #expect(profile == OnboardingProfile(companionName: "Squirt"))
    }

    /// Whether the reader has tried other apps is stored as the option id the tour reports and
    /// names its row with, `yes` or `no`, as every other answer is - not as a Bool, which would
    /// spell the same answer a second way.
    @Test("the other-apps answer is stored as its option id")
    func otherAppsIsStoredAsItsOptionID() throws {
        let data = try JSONEncoder().encode(OnboardingProfile(triedOtherApps: .no))
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json == #"{"triedOtherApps":"no"}"#)

        let read = try JSONDecoder().decode(OnboardingProfile.self, from: Data(#"{"triedOtherApps":"yes"}"#.utf8))
        #expect(read == OnboardingProfile(triedOtherApps: .yes))
    }

    /// The reasons page took one answer before it took several, and saved its reason as a single
    /// value under the same key. A profile saved then reads back with that reason as a set of one,
    /// rather than failing to decode and losing every other answer with it; one saved now keeps
    /// the key and stores the set.
    @Test("a single other-apps reason saved by the one-answer page reads back as a set of it")
    func singleOtherAppsReasonReadsBackAsASet() throws {
        let old = try JSONDecoder().decode(
            OnboardingProfile.self,
            from: Data(#"{"triedOtherApps":"yes","otherAppsReason":"forgot","source":"tiktok"}"#.utf8)
        )
        #expect(old == OnboardingProfile(triedOtherApps: .yes, otherAppsReasons: [.forgot], source: .tiktok))

        let data = try JSONEncoder().encode(OnboardingProfile(otherAppsReasons: [.effort]))
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json == #"{"otherAppsReason":["effort"]}"#)
    }

    /// A time the reader can walk at is stored with its option; "it changes day to day"
    /// sets no reminder, and so no time.
    @Test("a walk time without a time reads back without one")
    func walkTimeWithoutATime() throws {
        let varies = OnboardingProfile(walkTime: OnboardingProfile.WalkTime(option: .varies))
        let data = try JSONEncoder().encode(varies)
        let decoded = try JSONDecoder().decode(OnboardingProfile.self, from: data)
        #expect(decoded.walkTime?.option == .varies)
        #expect(decoded.walkTime?.hour == nil)
        #expect(decoded.walkTime?.minute == nil)
    }

    /// The raw values are what a stored profile holds, what the tour reports as an answer
    /// and, hyphenated, the last part of each option row's accessibility id, so none may
    /// change once shipped. Each enum lists its cases in the order its page shows them,
    /// which is the order a multiple-choice answer is reported in.
    @Test("the option ids, in the order their pages show them")
    func optionIDs() {
        #expect(OnboardingProfile.Goal.allCases.map(\.rawValue)
            == ["energy", "mood", "weight", "fitness", "habit", "outside"])
        #expect(OnboardingProfile.Activity.allCases.map(\.rawValue)
            == ["sitting", "some", "on_feet", "very"])
        #expect(OnboardingProfile.Obstacle.allCases.map(\.rawValue)
            == ["forget", "busy", "scrolling", "weather", "boring", "motivation", "start"])
        #expect(OnboardingProfile.OtherApps.allCases.map(\.rawValue)
            == ["yes", "no"])
        #expect(OnboardingProfile.OtherAppsReason.allCases.map(\.rawValue)
            == ["streak", "meaning", "forgot", "effort", "boring"])
        #expect(OnboardingProfile.Source.allCases.map(\.rawValue)
            == ["app_store", "web_search", "ai", "x", "tiktok", "instagram", "friend", "other"])
        #expect(OnboardingProfile.Placement.allCases.map(\.rawValue)
            == ["home_screen", "lock_screen", "watch", "app_only"])
        #expect(OnboardingProfile.WalkTime.Option.allCases.map(\.rawValue)
            == ["morning", "lunch", "after_work", "evening", "varies"])
    }
}
