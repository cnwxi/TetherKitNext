/// A single reader for the daemon's consumable status and log replies. Requests during an await share
/// one follow-up pass so a change made after the current read cannot be lost.
@MainActor
public final class PollingCoordinator {
    public typealias Work = PollingPolicy.Work
    private let poll: @MainActor (Set<Work>) async -> Duration?
    private var sleeper: Task<Void, Never>?
    private var running: Task<Void, Never>?
    private var pending: Set<Work>?

    public init(poll: @escaping @MainActor (Set<Work>) async -> Duration?) {
        self.poll = poll
    }

    /// Join the scheduled pass without starting a second timer. An immediate request cancels the
    /// sleep and becomes the pass we wait for instead.
    public func waitForNextPoll() async {
        await sleeper?.value
        await running?.value
    }

    /// A caller awaiting the result sees all work requested through this call.
    @discardableResult
    public func request(_ forced: Set<Work> = []) -> Task<Void, Never> {
        pending = (pending ?? []).union(forced)
        if let running { return running }

        sleeper?.cancel()
        sleeper = nil
        let task = Task { [self] in
            var delay: Duration?
            while let work = pending {
                pending = nil
                delay = await poll(work)
            }
            running = nil
            guard let delay else { return }
            sleeper = Task { [weak self] in
                do { try await Task.sleep(for: delay) } catch { return }
                guard !Task.isCancelled else { return }
                self?.request()
            }
        }
        running = task
        return task
    }
}
