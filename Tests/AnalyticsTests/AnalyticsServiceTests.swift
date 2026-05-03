import Analytics
import Testing

actor RecordingAnalyticsProvider: AnalyticsProvider {
    private(set) var commands: [AnalyticsCommand] = []

    func handle(_ command: AnalyticsCommand) async {
        commands.append(command)
    }
}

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
