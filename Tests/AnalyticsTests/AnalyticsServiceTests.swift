import Analytics
import AppTesting
import Testing

struct AnalyticsServiceTests {

    @Test("identify is broadcast to every registered provider")
    func identifyBroadcastsToAllProviders() async {
        let provider1 = RecordingAnalyticsProvider()
        let provider2 = RecordingAnalyticsProvider()
        let service = AnalyticsServiceImpl(providers: [provider1, provider2])

        await service.identify(
            userId: "u-1",
            traits: ["plan": .string("pro"), "age": .int(42)]
        )

        let expected: [AnalyticsCommand] = [
            .identify(userId: "u-1", traits: ["plan": .string("pro"), "age": .int(42)])
        ]
        let recorded1 = await provider1.commands
        let recorded2 = await provider2.commands
        #expect(recorded1 == expected)
        #expect(recorded2 == expected)
    }

    @Test("reset is broadcast to every registered provider")
    func resetBroadcastsToAllProviders() async {
        let provider = RecordingAnalyticsProvider()
        let service = AnalyticsServiceImpl(providers: [provider])

        await service.reset()

        let recorded = await provider.commands
        #expect(recorded == [.reset])
    }

    @Test("send delivers an array of commands to providers in order")
    func sendDeliversCommandsInOrder() async {
        let provider = RecordingAnalyticsProvider()
        let service = AnalyticsServiceImpl(providers: [provider])

        let commands: [AnalyticsCommand] = [
            .reset,
            .identify(userId: "u-1", traits: [:]),
            .reset,
        ]
        await service.send(commands)

        let recorded = await provider.commands
        #expect(recorded == commands)
    }

    /// The ordering guarantee, tested at the level that provides it.
    ///
    /// `AnalyticsReducer` records synchronously from the reducer body and then returns one
    /// flush per action, so several flushes are in flight over a single queue. Delivery has to
    /// follow the order the batches were RECORDED in rather than the order the flushes
    /// happened to start, which is exactly what the older detached-send version got wrong: it
    /// put two actions' events in a race and inverted causally linked pairs on device.
    ///
    /// Started as a group so no one flush is privileged, and asserted flattened so a dropped
    /// batch fails as loudly as a reordered one - the two failure modes this design has to
    /// avoid together, since claiming delivery and appending share a lock precisely so that a
    /// caller who finds the queue claimed can be sure someone else will carry its batch.
    @Test("batches are delivered in the order they were recorded, whatever order flushes run in")
    func enqueuedBatchesDeliverInRecordedOrder() async {
        let provider = RecordingAnalyticsProvider()
        let service = AnalyticsServiceImpl(providers: [provider])

        let batches: [[AnalyticsCommand]] = (0..<8).map { index in
            [.identify(userId: "u-\(index)", traits: [:]), .reset]
        }
        for batch in batches {
            service.enqueue(batch)
        }

        await withTaskGroup(of: Void.self) { group in
            for _ in batches {
                group.addTask { await service.flush() }
            }
        }

        let recorded = await provider.commands
        #expect(recorded == batches.flatMap { $0 })
    }

    @Test("multiple providers receive commands in registration order")
    func multipleProvidersReceiveInRegistrationOrder() async {
        let tracker = OrderTracker()
        let service = AnalyticsServiceImpl(providers: [
            OrderedProvider(id: "first", tracker: tracker),
            OrderedProvider(id: "second", tracker: tracker),
            OrderedProvider(id: "third", tracker: tracker),
        ])

        await service.reset()

        let order = await tracker.order
        #expect(order == ["first", "second", "third"])
    }

    @Test("zero providers is a no-op")
    func zeroProvidersIsNoOp() async {
        let service = AnalyticsServiceImpl(providers: [])
        await service.reset()
        await service.identify(userId: "u-1", traits: [:])
    }
}

private actor OrderTracker {
    private(set) var order: [String] = []
    func record(_ id: String) { order.append(id) }
}

private struct OrderedProvider: AnalyticsProvider {
    let id: String
    let tracker: OrderTracker

    func handle(_ command: AnalyticsCommand) async {
        await tracker.record(id)
    }
}
