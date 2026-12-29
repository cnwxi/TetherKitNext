import TetherKitNextUIModel
import XCTest

final class PollingCoordinatorTests: XCTestCase {
    @MainActor
    func testRequestsBeforeFirstPassShareOneRead() async {
        var passes: [Set<PollingPolicy.Work>] = []
        let coordinator = PollingCoordinator { work in
            passes.append(work)
            return nil
        }
        let first = coordinator.request()
        coordinator.request([.feed])
        coordinator.request([.network, .feed])
        await first.value
        XCTAssertEqual(passes, [[.feed, .network]])
    }

    @MainActor
    func testRequestsDuringReadAreSerializedAndMerged() async {
        var passes: [Set<PollingPolicy.Work>] = []
        var published: [Int] = []
        let (started, signal) = AsyncStream.makeStream(of: Void.self)
        let (replies, reply) = AsyncStream.makeStream(of: Void.self)
        let coordinator = PollingCoordinator { work in
            let snapshot = passes.count + 1
            passes.append(work)
            if snapshot == 1 {
                signal.yield()
                for await _ in replies { break }
            }
            published.append(snapshot)
            return nil
        }
        let initial = coordinator.request()
        for await _ in started { break }
        for _ in 0..<100 { coordinator.request([.network]) }
        let last = coordinator.request([.helperVersion])
        await Task.yield()
        XCTAssertEqual(passes, [[]])
        reply.yield()
        await last.value
        XCTAssertEqual(published, [1, 2])
        XCTAssertEqual(passes, [[], [.network, .helperVersion]])
        await initial.value
    }

    @MainActor
    func testAutomaticTickResumesAfterImmediateRequest() async {
        var passes: [Set<PollingPolicy.Work>] = []
        let (finished, signal) = AsyncStream.makeStream(of: Void.self)
        let coordinator = PollingCoordinator { work in
            passes.append(work)
            switch passes.count {
            case 1: return .seconds(60)
            case 2: return .zero
            default:
                signal.yield()
                return nil
            }
        }
        await coordinator.request().value
        await coordinator.request([.devices]).value
        for await _ in finished { break }
        XCTAssertEqual(passes, [[], [.devices], []])
    }

    @MainActor
    func testWaitingForScheduledPassDoesNotStartAnotherRead() async {
        var passes: [Set<PollingPolicy.Work>] = []
        let coordinator = PollingCoordinator { work in
            passes.append(work)
            return passes.count == 1 ? .seconds(60) : nil
        }
        await coordinator.request().value
        let waiter = Task { await coordinator.waitForNextPoll() }
        await Task.yield()
        coordinator.request([.helperVersion])
        await waiter.value
        XCTAssertEqual(passes, [[], [.helperVersion]])
    }
}
