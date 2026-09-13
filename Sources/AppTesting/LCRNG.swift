/// A small seeded linear-congruential generator, so reducer code that draws from
/// `@Dependency(\.withRandomNumberGenerator)` is reproducible in tests.
///
/// That dependency has no test value of its own - reading it unset records an
/// issue - so any test whose reducer reaches a random pick has to supply one:
///
///     $0.withRandomNumberGenerator = WithRandomNumberGenerator(LCRNG(seed: 1))
///
/// Well distributed rather than constant, which matters: `randomElement(using:)`
/// rejection-samples, so a generator that returns one value forever can loop
/// instead of picking.
public struct LCRNG: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { self.state = seed }

    public mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state
    }
}
