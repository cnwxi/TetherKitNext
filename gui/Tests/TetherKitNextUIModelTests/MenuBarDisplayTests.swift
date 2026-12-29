import Observation
import TetherKitNextIPC
import TetherKitNextUIModel
import XCTest

final class MenuBarDisplayTests: XCTestCase {
    @MainActor
    func testIconOnlyIgnoresCounters() async {
        let display = MenuBarDisplay()
        var status = SessionStatus.idle
        status.runState = .running
        status.linkUp = true
        display.update(status: status, showsSpeed: false, receive: 0, transmit: 0)
        withObservationTracking {
            _ = display.symbol
            _ = display.speedText
        } onChange: {
            XCTFail("The icon and text are unchanged")
        }
        for _ in 0..<1_000 {
            status.rxBytes += 100
            status.monotonicNanos += 2_000_000_000
            display.update(status: status, showsSpeed: false, receive: Double(status.rxBytes), transmit: 0)
        }
        XCTAssertNil(display.speedText)
        XCTAssertEqual(display.symbol, "bolt.horizontal.fill")
    }

    @MainActor
    func testVisibleRatesOnlyInvalidateWhenFormattedTextChanges() async {
        let display = MenuBarDisplay()
        var status = SessionStatus.idle
        status.runState = .running
        status.linkUp = true
        display.update(status: status, showsSpeed: true, receive: 12_000, transmit: 0)
        let text = display.speedText
        withObservationTracking {
            _ = display.speedText
        } onChange: {
            XCTFail("Both rates round to 12K")
        }
        display.update(status: status, showsSpeed: true, receive: 12_300, transmit: 0)
        XCTAssertEqual(display.speedText, text)
        XCTAssertEqual(display.symbol, "bolt.horizontal.fill")
    }

    @MainActor
    func testSpeedChangesLeaveIconAlone() async {
        let display = MenuBarDisplay()
        var status = SessionStatus.idle
        status.runState = .running
        status.linkUp = true
        display.update(status: status, showsSpeed: true, receive: 0, transmit: 0)
        withObservationTracking {
            _ = display.symbol
        } onChange: {
            XCTFail("Changing the text should leave the icon alone")
        }
        let text = display.speedText
        display.update(status: status, showsSpeed: true, receive: 42_000, transmit: 0)
        XCTAssertNotEqual(display.speedText, text)
        display.update(status: status, showsSpeed: false, receive: 42_000, transmit: 0)
        XCTAssertNil(display.speedText)
        display.update(status: status, showsSpeed: true, receive: 42_000, transmit: 0)
        XCTAssertNotNil(display.speedText)
    }

    @MainActor
    func testEquivalentSymbolsDoNotInvalidateIcon() async {
        let display = MenuBarDisplay()
        withObservationTracking {
            _ = display.symbol
        } onChange: {
            XCTFail("Idle, link down and stopped share the same symbol")
        }
        var status = SessionStatus.idle
        for state in [RunState.running, .stopped, .idle] {
            status.runState = state
            display.update(status: status, showsSpeed: false, receive: 0, transmit: 0)
        }
    }

    @MainActor
    func testLinkAndRunStateChanges() async {
        let display = MenuBarDisplay()
        var status = SessionStatus.idle
        status.runState = .running
        status.linkUp = true
        display.update(status: status, showsSpeed: true, receive: 0, transmit: 0)
        XCTAssertNotNil(display.speedText)
        status.linkUp = false
        display.update(status: status, showsSpeed: true, receive: 0, transmit: 0)
        XCTAssertEqual(display.symbol, "bolt.horizontal")
        status.runState = .failed
        display.update(status: status, showsSpeed: true, receive: 0, transmit: 0)
        XCTAssertEqual(display.symbol, "exclamationmark.triangle.fill")
        XCTAssertNil(display.speedText)
    }
}
