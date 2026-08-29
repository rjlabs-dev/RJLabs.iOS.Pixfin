import Models

extension WatchTankSnapshot {

    /// The species and growth stage every glance surface renders for this
    /// snapshot, or `nil` when there is no active tank.
    ///
    /// Both ends of the watch link need this answer and must reach the same
    /// one: the phone to decide *which* sprite to transfer, the wrist to decide
    /// which sprite to look for in `CreatureSpriteCache`. Derived here, from the
    /// same `ProgressionBudgets` rules the bars use, rather than computed
    /// separately on each side - two copies of this arithmetic would drift on
    /// the first change to segment handling and the symptom would be a creature
    /// that silently stops appearing on the watch.
    public var creature: (species: Species, stage: GrowthStage)? {
        guard let tank else { return nil }
        let species = tank.companionSpecies
        let segment = ProgressionBudgets.waterSegment(
            logCount: tankWaterLogCount,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.waterSegmentsPerBar
        )
        return (species, species.growthStage(forWaterSegment: segment))
    }
}
