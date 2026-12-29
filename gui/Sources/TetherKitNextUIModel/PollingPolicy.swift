import Foundation

/// Secondary work shares the status timer. Spacing is a minimum, rounded up to the next poll.
public enum PollingPolicy {
    public struct Context: Equatable, Sendable {
        public var windowVisible: Bool
        public var menuPanelVisible: Bool
        public var sessionActive: Bool
        public var menuBarShowsSpeed: Bool
        public var activityVisible: Bool
        public var changingSession: Bool
        public var installingHelper: Bool
        public var waitingForAddress: Bool

        public init(windowVisible: Bool, menuPanelVisible: Bool, sessionActive: Bool, menuBarShowsSpeed: Bool,
                    activityVisible: Bool = false, changingSession: Bool = false,
                    installingHelper: Bool = false, waitingForAddress: Bool = false) {
            self.windowVisible = windowVisible
            self.menuPanelVisible = menuPanelVisible
            self.sessionActive = sessionActive
            self.menuBarShowsSpeed = menuBarShowsSpeed
            self.activityVisible = activityVisible
            self.changingSession = changingSession
            self.installingHelper = installingHelper
            self.waitingForAddress = waitingForAddress
        }

        public var isForeground: Bool { windowVisible || menuPanelVisible }
    }

    public enum Work: CaseIterable, Sendable {
        case helperVersion, feed, network, devices
    }

    public struct Timing: Sendable {
        var foreground: Duration = .milliseconds(500)
        var liveRate: Duration = .seconds(1)
        var standby: Duration = .seconds(2)
        var version: TimeInterval = 10
        var feed: TimeInterval = 5
        var network: TimeInterval = 5
        var devices: TimeInterval = 2
        var windowFeed: TimeInterval = 1
        var activityFeed: TimeInterval = 0
        var windowNetwork: TimeInterval = 2
        var standbyNetwork: TimeInterval = .infinity
        var foregroundLimit: TimeInterval = .infinity

        public static let adaptive = Timing()

        /// A zero limit runs version, feed and network on every foreground tick.
        public static let fullForeground = Timing(standbyNetwork: 5, foregroundLimit: 0)
    }

    public static func interval(_ context: Context, timing: Timing = .adaptive) -> Duration {
        if context.isForeground || context.changingSession || context.waitingForAddress || context.installingHelper {
            return timing.foreground
        }
        if context.sessionActive && context.menuBarShowsSpeed { return timing.liveRate }
        return timing.standby
    }

    public static func spacing(for work: Work, _ context: Context, timing: Timing = .adaptive) -> TimeInterval {
        let limit = context.isForeground ? timing.foregroundLimit : .infinity
        switch work {
        case .helperVersion:
            return context.installingHelper ? 0 : min(limit, timing.version)
        case .feed:
            guard context.windowVisible else { return min(limit, timing.feed) }
            return min(limit, context.activityVisible ? timing.activityFeed : timing.windowFeed)
        case .network:
            if context.waitingForAddress { return 0 }
            if context.windowVisible { return min(limit, timing.windowNetwork) }
            if context.menuPanelVisible || (context.sessionActive && context.menuBarShowsSpeed) {
                return min(limit, timing.network)
            }
            return timing.standbyNetwork
        case .devices:
            return timing.devices
        }
    }

    public static func isDue(_ work: Work, lastRun: TimeInterval?, now: TimeInterval,
                             _ context: Context, timing: Timing = .adaptive) -> Bool {
        guard let lastRun else { return true }
        return now - lastRun >= spacing(for: work, context, timing: timing)
    }
}
