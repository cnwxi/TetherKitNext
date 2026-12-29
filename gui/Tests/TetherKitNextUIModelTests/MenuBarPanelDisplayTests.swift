import Observation
import TetherKitNextUIModel
import XCTest

final class MenuBarPanelDisplayTests: XCTestCase {
    @MainActor
    func testUnchangedTextAndSubsecondTicksDoNotInvalidateRows() async {
        let display = MenuBarPanelDisplay()
        var formats = 0
        func update(_ down: Double, _ seconds: Double) {
            display.update(label: "Connected", duration: seconds, interface: "feth0", address: "192.0.2.1",
                           receive: down, transmit: 20) { value in
                formats += 1
                return String(Int(value))
            }
        }
        update(10, 1)
        withObservationTracking {
            _ = (display.download, display.upload, display.label, display.seconds, display.interface, display.address)
        } onChange: {
            XCTFail("No displayed value changed")
        }
        for _ in 0..<1_000 { update(10, 1.5) }
        XCTAssertEqual(formats, 2)
        update(10.1, 1.9)
        XCTAssertEqual(formats, 3)
    }

    @MainActor
    func testRateAndClockChangesAreIndependent() async {
        let display = MenuBarPanelDisplay()
        display.update(label: "Connected", duration: 1, interface: "feth0", address: nil,
                       receive: 10, transmit: 20, format: String.init(describing:))
        withObservationTracking {
            _ = (display.upload, display.label, display.interface)
        } onChange: {
            XCTFail("The upload and header did not change")
        }
        display.update(label: "Connected", duration: 2, interface: "feth0", address: "192.0.2.2",
                       receive: 30, transmit: 20, format: String.init(describing:))
        XCTAssertEqual(display.seconds, 2)
        XCTAssertEqual(display.address, "192.0.2.2")
        XCTAssertEqual(display.download, "30.0")
    }

    @MainActor
    func testDisconnectClearsThePreviousInterfaceAndClock() async {
        let display = MenuBarPanelDisplay()
        display.update(label: "Connected", duration: 42.9, interface: "feth0", address: "192.0.2.1",
                       receive: 10, transmit: 20, format: String.init(describing:))
        XCTAssertEqual(display.seconds, 42)
        display.update(label: "Disconnected", duration: nil, interface: "", address: nil,
                       receive: 0, transmit: 0, format: String.init(describing:))
        XCTAssertNil(display.seconds)
        XCTAssertNil(display.address)
        XCTAssertTrue(display.interface.isEmpty)
        XCTAssertEqual(display.label, "Disconnected")
        XCTAssertEqual(display.download, "0.0")
        XCTAssertEqual(display.upload, "0.0")
    }
}
