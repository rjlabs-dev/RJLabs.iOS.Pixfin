import Foundation
import Testing

@testable import Models

struct TankMemoryTests {

    static let tankA = UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!
    static let tankB = UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!
    static let now = Date(timeIntervalSince1970: 1_790_000_000)

    static func memory(_ id: Int, tank: UUID = tankA, stage: Int, caption: String? = nil) -> TankMemory {
        TankMemory(
            id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", id))!,
            tankID: tank, stageIndex: stage, createdAt: now, caption: caption
        )
    }

    @Test("a stage's first memory is appended")
    func upsertAppends() {
        var memories = [Self.memory(1, stage: 0)]
        let replaced = memories.upsert(Self.memory(2, stage: 1))
        #expect(replaced == false)
        #expect(memories == [Self.memory(1, stage: 0), Self.memory(2, stage: 1)])
    }

    @Test("a second memory for a stage replaces the first in its place")
    func upsertReplacesInPlace() {
        var memories = [Self.memory(1, stage: 0), Self.memory(2, stage: 1), Self.memory(3, stage: 2)]
        let replaced = memories.upsert(Self.memory(4, stage: 1, caption: "New"))
        #expect(replaced)
        #expect(memories == [Self.memory(1, stage: 0), Self.memory(4, stage: 1, caption: "New"), Self.memory(3, stage: 2)])
    }

    @Test("the same stage of another tank is a different memory")
    func stagesAreKeptPerTank() {
        var memories = [Self.memory(1, tank: Self.tankB, stage: 1)]
        #expect(memories.memory(tankID: Self.tankA, stageIndex: 1) == nil)
        #expect(memories.upsert(Self.memory(2, stage: 1)) == false)
        #expect(memories.count == 2)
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
}
