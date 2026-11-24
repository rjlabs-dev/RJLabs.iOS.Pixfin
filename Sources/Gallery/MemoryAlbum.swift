import Foundation
import Models

/// One tank's memories as the Gallery's Memories segment shows them: who the creature is (its
/// species, colour morph and name), when the tank ran, and its memories in the order the
/// creature grew.
struct MemoryTankGroup: Equatable, Identifiable, Sendable {

    /// The tank's id.
    let id: Tank.ID
    let species: Species
    let variantID: String?
    /// The frozen name of an archived creature, or the running one's live name.
    let name: String
    let journeyID: String
    let startedAt: Date
    /// `nil` while the tank is running.
    let completedAt: Date?
    /// How many days the tank took, as the roster states it (`daysToComplete`). Not drawn
    /// while the tank runs (its day so far is `day(now:)`).
    let days: Int
    /// The steps walked in the tank: the archived total, or the running tank's so far.
    let steps: Int
    /// One per day at most, in the order they were kept. Never empty: a tank with none has no
    /// group.
    let memories: [TankMemory]

    var isRunning: Bool { completedAt == nil }

    /// The tank's day: how many it took once archived, the day it is on while it runs (Day 1 the
    /// day it began, `TankDayCounter`).
    func day(now: Date, calendar: Calendar = .current) -> Int {
        guard isRunning else { return max(1, days) }
        return TankDayCounter.dayNumber(startedAt: startedAt, now: now, calendar: calendar)
    }

    /// The tank's average steps a day, rounded: its steps over its days (so far, while it runs).
    /// `nil` with no steps to tell (an unreadable Health store on the running tank), so the
    /// header says nothing rather than "0 steps a day".
    func averageStepsPerDay(now: Date, calendar: Calendar = .current) -> Int? {
        guard steps > 0 else { return nil }
        return Int((Double(steps) / Double(day(now: now, calendar: calendar))).rounded())
    }
}

/// Every tank that kept a memory, as the Gallery's Memories segment lists them.
enum MemoryAlbum {

    /// The running tank first when it has any memories, then the archived tanks newest-completed
    /// first, each with its memories in the order they were kept. A tank without memories is
    /// left out, and so is a memory whose tank is neither running nor archived (nothing to name
    /// it by).
    ///
    /// A completed tank still on the Home tab is archived already, so it comes from its record
    /// (the frozen name), and from the tank only in the moment before the roster reloads.
    static func make(
        memories: [TankMemory],
        currentTank: Tank?,
        currentTankSteps: Int = 0,
        records: [GalleryRecord]
    ) -> [MemoryTankGroup] {
        let byTank = Dictionary(grouping: memories, by: \.tankID)
        func inOrderKept(_ tankID: Tank.ID) -> [TankMemory]? {
            guard let kept = byTank[tankID], !kept.isEmpty else { return nil }
            return kept.sorted(by: TankMemory.chronological)
        }

        var running: MemoryTankGroup?
        var archived: [MemoryTankGroup] = []
        var seen: Set<Tank.ID> = []

        for record in records where !seen.contains(record.tankID) {
            seen.insert(record.tankID)
            guard let kept = inOrderKept(record.tankID) else { continue }
            archived.append(MemoryTankGroup(
                id: record.tankID,
                species: record.species,
                variantID: record.variantID,
                name: record.creatureName,
                journeyID: record.journeyID,
                startedAt: record.startedAt,
                completedAt: record.completedAt,
                days: record.daysToComplete,
                steps: record.totalSteps,
                memories: kept
            ))
        }

        if let tank = currentTank, !seen.contains(tank.id), let kept = inOrderKept(tank.id) {
            let group = MemoryTankGroup(
                id: tank.id,
                species: tank.companionSpecies,
                variantID: tank.variantID,
                name: tank.companionName,
                journeyID: tank.journeyID,
                startedAt: tank.startedAt,
                completedAt: tank.completedAt,
                // Drawn only once the tank is complete; while it runs, its header says "- Now".
                days: TankDayCounter.dayNumber(startedAt: tank.startedAt, now: tank.completedAt ?? tank.startedAt),
                steps: currentTankSteps,
                memories: kept
            )
            if tank.isCompleted {
                archived.append(group)
            } else {
                running = group
            }
        }

        archived.sort { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        return (running.map { [$0] } ?? []) + archived
    }
}
