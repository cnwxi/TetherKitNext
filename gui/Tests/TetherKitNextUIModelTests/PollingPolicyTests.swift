import XCTest

@testable import TetherKitNextUIModel

/// Poll pacing. Polling at the foreground pace with only the menu bar item visible cost ~17% CPU.
final class PollingPolicyTests: XCTestCase {
    private func context(window: Bool = false, panel: Bool = false, session: Bool = false,
                         speed: Bool = true) -> PollingPolicy.Context {
        .init(windowVisible: window, menuPanelVisible: panel, sessionActive: session, menuBarShowsSpeed: speed)
    }

    func testForegroundPollsAtFullPace() {
        XCTAssertEqual(PollingPolicy.interval(context(window: true)), .milliseconds(500))
        XCTAssertEqual(PollingPolicy.interval(context(panel: true, session: true)), .milliseconds(500))
    }

    func testMenuBarOnlyWithLiveRatesPollsOncePerSecond() {
        XCTAssertEqual(PollingPolicy.interval(context(session: true)), .seconds(1))
    }

    func testMenuBarOnlyWithoutRatesOrSessionPollsEveryTwoSeconds() {
        XCTAssertEqual(PollingPolicy.interval(context(session: true, speed: false)), .seconds(2))
        XCTAssertEqual(PollingPolicy.interval(context()), .seconds(2))
    }

    func testSteadyStateRequestBudgetOverTenSeconds() {
        func calls(_ context: PollingPolicy.Context, timing: PollingPolicy.Timing = .adaptive) -> Int {
            let interval = PollingPolicy.interval(context, timing: timing)
            let step = Double(interval / Duration.seconds(1))
            var last: [PollingPolicy.Work: TimeInterval] = [:]
            var count = 0
            for now in stride(from: 0.0, to: 10.0, by: step) {
                count += 1
                for work in PollingPolicy.Work.allCases where work != .devices {
                    guard PollingPolicy.isDue(work, lastRun: last[work], now: now, context, timing: timing)
                    else { continue }
                    count += 1
                    last[work] = now
                }
            }
            return count
        }

        let panel = context(panel: true, session: true)
        XCTAssertEqual(calls(panel), 25)
        XCTAssertEqual(calls(panel, timing: .fullForeground), 80)
        XCTAssertEqual(calls(context(session: true)), 15)
        var window = context(window: true, session: true)
        XCTAssertEqual(calls(window), 36)
        XCTAssertEqual(calls(window, timing: .fullForeground), 80)
        window.activityVisible = true
        XCTAssertEqual(calls(window), 46)
        XCTAssertEqual(calls(window, timing: .fullForeground), 80)
    }

    func testVisibleWindowTakesPrecedenceOverPanel() {
        var c = context(window: true, panel: true, session: true)
        XCTAssertEqual(PollingPolicy.spacing(for: .feed, c), 1)
        c.activityVisible = true
        XCTAssertEqual(PollingPolicy.spacing(for: .feed, c), 0)
        XCTAssertEqual(PollingPolicy.spacing(for: .network, c), 2)
        XCTAssertEqual(PollingPolicy.spacing(for: .helperVersion, c), 10)
        c.windowVisible = false
        XCTAssertEqual(PollingPolicy.spacing(for: .network, c), 5)
        XCTAssertEqual(PollingPolicy.spacing(for: .feed, c), 5)
    }

    func testStandbyNetworkOnlyRunsOnDemand() {
        let c = context(session: true, speed: false)
        XCTAssertTrue(PollingPolicy.isDue(.network, lastRun: nil, now: 0, c))
        XCTAssertFalse(PollingPolicy.isDue(.network, lastRun: 0, now: 3600, c))
        XCTAssertTrue(PollingPolicy.isDue(.network, lastRun: 0, now: 5, c, timing: .fullForeground))
    }

    func testBackgroundOperationsWakeAtForegroundPace() {
        var c = context(session: true, speed: false)
        c.changingSession = true
        XCTAssertEqual(PollingPolicy.interval(c), .milliseconds(500))
        XCTAssertEqual(PollingPolicy.spacing(for: .helperVersion, c), 10)
        c.changingSession = false
        c.installingHelper = true
        XCTAssertEqual(PollingPolicy.interval(c), .milliseconds(500))
        XCTAssertEqual(PollingPolicy.spacing(for: .helperVersion, c), 0)
        XCTAssertEqual(PollingPolicy.spacing(for: .devices, c), 2)
        c.installingHelper = false
        XCTAssertEqual(PollingPolicy.interval(c), .seconds(2))
    }

    func testWaitingForAddressOnlyAcceleratesNetwork() {
        var c = context(session: true, speed: false)
        c.waitingForAddress = true
        XCTAssertEqual(PollingPolicy.interval(c), .milliseconds(500))
        XCTAssertTrue(PollingPolicy.isDue(.network, lastRun: 0, now: 0.5, c))
        for work in [PollingPolicy.Work.feed, .helperVersion, .devices] {
            XCTAssertFalse(PollingPolicy.isDue(work, lastRun: 0, now: 0.5, c))
        }
        c.waitingForAddress = false
        XCTAssertFalse(PollingPolicy.isDue(.network, lastRun: 0, now: 0.5, c))
    }

    func testHidingWindowsResumesBackgroundSpacingFromTheLastRead() {
        var c = context(window: true, session: true)
        c.activityVisible = true
        XCTAssertTrue(PollingPolicy.isDue(.feed, lastRun: 10, now: 10.5, c))
        c.windowVisible = false
        c.menuPanelVisible = true
        XCTAssertFalse(PollingPolicy.isDue(.feed, lastRun: 10, now: 11, c))
        XCTAssertFalse(PollingPolicy.isDue(.network, lastRun: 10, now: 12, c))
        c.menuPanelVisible = false
        XCTAssertTrue(PollingPolicy.isDue(.feed, lastRun: 10, now: 15, c))
        XCTAssertTrue(PollingPolicy.isDue(.network, lastRun: 10, now: 15, c))
        XCTAssertFalse(PollingPolicy.isDue(.helperVersion, lastRun: 10, now: 15, c))
    }

    func testIdleUSBEnumerationKeepsTwoSecondMinimum() {
        for c in [context(), context(panel: true), context(window: true)] {
            XCTAssertFalse(PollingPolicy.isDue(.devices, lastRun: 0, now: 1.5, c))
            XCTAssertTrue(PollingPolicy.isDue(.devices, lastRun: 0, now: 2, c))
        }
    }

    func testFullForegroundKeepsLiveRateAndUSBIntervals() {
        for work in PollingPolicy.Work.allCases {
            let c = context(session: true)
            XCTAssertEqual(PollingPolicy.spacing(for: work, c, timing: .fullForeground),
                           PollingPolicy.spacing(for: work, c))
            XCTAssertEqual(PollingPolicy.spacing(for: work, context(window: true), timing: .fullForeground),
                           work == .devices ? 2 : 0)
        }
    }

    func testBackgroundSpacesOutTheSecondaryParts() {
        let background = context(session: true)
        XCTAssertFalse(PollingPolicy.isDue(.helperVersion, lastRun: 100, now: 105, background))
        XCTAssertTrue(PollingPolicy.isDue(.helperVersion, lastRun: 100, now: 110, background))
        XCTAssertFalse(PollingPolicy.isDue(.feed, lastRun: 100, now: 104, background))
        XCTAssertTrue(PollingPolicy.isDue(.feed, lastRun: 100, now: 105, background))
        XCTAssertTrue(PollingPolicy.isDue(.network, lastRun: 100, now: 105, background))
    }

    func testNeverRunWorkIsAlwaysDue() {
        for work in PollingPolicy.Work.allCases {
            XCTAssertTrue(PollingPolicy.isDue(work, lastRun: nil, now: 0, context()))
        }
    }
}
