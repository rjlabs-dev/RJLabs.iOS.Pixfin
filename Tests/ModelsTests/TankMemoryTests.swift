import Foundation
import Testing

@testable import Models

struct TankMemoryTests {

    static let tankA = UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!
    static let tankB = UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!
    static let now = Date(timeIntervalSince1970: 1_790_000_000)

    /// Every memory has a photo: `photo(id)` unless one is given.
    static func memory(
        _ id: Int, tank: UUID = tankA, stage: Int = 0, at date: Date = now, caption: String? = nil,
        photo: UUID? = nil
    ) -> TankMemory {
        TankMemory(
            id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", id))!,
            tankID: tank, stageIndex: stage, createdAt: date, caption: caption,
            photoID: photo ?? Self.photo(id)
        )
    }

    static func photo(_ id: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", 1_000 + id))!
    }

    /// A fixed calendar, so "the same day" never depends on where the tests run.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Vilnius")!
        return calendar
    }()

    static func daysLater(_ days: Int, hours: Int = 0) -> Date {
        now.addingTimeInterval(TimeInterval(days * 86_400 + hours * 3_600))
    }

    @Test("a day's first memory is appended")
    func upsertAppends() {
        var memories = [Self.memory(1)]
        let replaced = memories.upsert(Self.memory(2, at: Self.daysLater(1)), calendar: Self.calendar)
        #expect(replaced == false)
        #expect(memories == [Self.memory(1), Self.memory(2, at: Self.daysLater(1))])
    }

    @Test("a second memory on the same day replaces the first in its place, whatever its stage")
    func upsertReplacesInPlace() {
        var memories = [Self.memory(1), Self.memory(2, at: Self.daysLater(1)), Self.memory(3, at: Self.daysLater(2))]
        // An hour later the same day, a stage further on: still that day's one memory.
        let newer = Self.memory(4, stage: 1, at: Self.daysLater(1, hours: 1), caption: "New")
        let replaced = memories.upsert(newer, calendar: Self.calendar)
        #expect(replaced)
        #expect(memories == [Self.memory(1), newer, Self.memory(3, at: Self.daysLater(2))])
    }

    @Test("two memories on different days of one stage are both kept")
    func oneStageManyDays() {
        var memories = [Self.memory(1, stage: 2)]
        #expect(memories.upsert(Self.memory(2, stage: 2, at: Self.daysLater(1)), calendar: Self.calendar) == false)
        #expect(memories.count == 2)
    }

    @Test("the same day of another tank is a different memory")
    func daysAreKeptPerTank() {
        var memories = [Self.memory(1, tank: Self.tankB)]
        #expect(memories.memory(tankID: Self.tankA, keptOnSameDayAs: Self.now, calendar: Self.calendar) == nil)
        #expect(memories.upsert(Self.memory(2), calendar: Self.calendar) == false)
        #expect(memories.count == 2)
    }

    @Test("a tank's memories come back in the order they were kept, ties by stage")
    func memoriesOfATankInOrderKept() {
        let memories = [
            Self.memory(1, at: Self.daysLater(2)),
            Self.memory(2, tank: Self.tankB),
            Self.memory(3, stage: 1),
            Self.memory(4, stage: 0),
        ]
        #expect(memories.memories(ofTank: Self.tankA).map(\.id) == [4, 3, 1].map {
            UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", $0))!
        })
    }

    @Test("a caption loses its newlines and is cut to the cap in Characters")
    func sanitizedCaption() {
        #expect(TankMemory.sanitizedCaption("a\nb\r\nc") == "abc")
        let flags = String(repeating: "🇱🇹", count: TankMemory.captionMaxLength + 3)
        #expect(TankMemory.sanitizedCaption(flags).count == TankMemory.captionMaxLength)
    }

    @Test("an empty or blank caption is stored as none, and a real one trimmed")
    func normalizedCaption() {
        #expect(TankMemory.normalizedCaption("") == nil)
        #expect(TankMemory.normalizedCaption("  \n ") == nil)
        #expect(TankMemory.normalizedCaption("  Sunny walk ") == "Sunny walk")
    }

    @Test("a memory round-trips through JSON")
    func codableRoundTrip() throws {
        var memory = Self.memory(1, stage: 3, caption: "Hi")
        memory.photoID = Self.tankB
        let decoded = try JSONDecoder().decode(TankMemory.self, from: JSONEncoder().encode(memory))
        #expect(decoded == memory)
    }

    // MARK: - Merging another device's memories

    @Test("cloud memories on days this device has none are added, in the order they were kept")
    func mergingAddsNewDays() {
        let local = [Self.memory(1, at: Self.daysLater(1))]
        let cloud = [Self.memory(2), Self.memory(1, at: Self.daysLater(1))]
        let result = local.merging(cloud: cloud, calendar: Self.calendar)
        #expect(result.memories == [Self.memory(2), Self.memory(1, at: Self.daysLater(1))])
        #expect(result.displacedPhotoIDs == [])
    }

    @Test("a later cloud memory for a day takes that day's place and gives up the old photo")
    func mergingLaterMemoryReplacesTheDay() {
        let local = [Self.memory(1, photo: Self.photo(1)), Self.memory(3, at: Self.daysLater(1))]
        let later = Self.memory(2, stage: 1, at: Self.daysLater(0, hours: 1), photo: Self.photo(2))
        let result = local.merging(cloud: [later], calendar: Self.calendar)
        #expect(result.memories == [later, Self.memory(3, at: Self.daysLater(1))])
        #expect(result.displacedPhotoIDs == [Self.photo(1)])
    }

    @Test("an earlier cloud memory for a day this device replaced changes nothing")
    func mergingEarlierMemoryIsLeftOut() {
        let local = [Self.memory(1, at: Self.daysLater(0, hours: 1), photo: Self.photo(1))]
        let earlier = Self.memory(2, photo: Self.photo(2))
        let result = local.merging(cloud: [earlier], calendar: Self.calendar)
        #expect(result.memories == local)
        #expect(result.displacedPhotoIDs == [])
    }

    @Test("with nothing new, the memories come back as they were, in their own order")
    func mergingNothingNewKeepsTheOrder() {
        // Out of order on purpose: an unchanged collection is not re-sorted (or re-written).
        let local = [Self.memory(1, at: Self.daysLater(1)), Self.memory(2)]
        let result = local.merging(cloud: [Self.memory(2)], calendar: Self.calendar)
        #expect(result.memories == local)
    }

    @Test("the same day of another tank is never replaced")
    func mergingKeepsTanksApart() {
        let local = [Self.memory(1, tank: Self.tankA)]
        let other = Self.memory(2, tank: Self.tankB, at: Self.daysLater(0, hours: 1))
        let result = local.merging(cloud: [other], calendar: Self.calendar)
        #expect(result.memories == [Self.memory(1, tank: Self.tankA), other])
    }
}
