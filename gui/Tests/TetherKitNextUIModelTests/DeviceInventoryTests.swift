import TetherKitNextIPC
import TetherKitNextUIModel
import XCTest

final class DeviceInventoryTests: XCTestCase {
    @MainActor
    func testFailedRescanAfterDisconnectPreservesSelectionAndHandledDevices() async {
        let device = DeviceDescriptor(vendorID: 1, productID: 2, busNumber: 3, deviceAddress: 4,
                                      manufacturer: "", product: "", serial: "", summary: "",
                                      usedAndroidQuirk: false)
        let inventory = DeviceInventory()
        var policy = AutoConnectPolicy()
        func evaluate(at time: Double, idle: Bool) -> AutoConnectPolicy.Decision {
            policy.evaluate(.init(enabled: true, deviceIDs: inventory.devices.map(\.id),
                                  preferredDeviceID: inventory.selectedID, idle: idle,
                                  hasOtherNetwork: false, now: time))
        }

        inventory.accept([device])
        inventory.selectedID = device.id
        XCTAssertEqual(evaluate(at: 0, idle: false), .none)
        policy.markAllHandled()

        inventory.invalidateScan()
        // The helper throws before returning a list.
        XCTAssertFalse(inventory.scanSucceeded)
        XCTAssertEqual(inventory.selectedID, device.id)
        XCTAssertEqual(inventory.devices, [device])
        XCTAssertEqual(evaluate(at: 20, idle: false), .none)

        inventory.accept([device])
        XCTAssertTrue(inventory.scanSucceeded)
        XCTAssertEqual(evaluate(at: 22, idle: true), .none)

        inventory.accept([])
        XCTAssertNil(inventory.selectedID)
        XCTAssertEqual(evaluate(at: 24, idle: true), .none)
        inventory.accept([device])
        XCTAssertEqual(evaluate(at: 26, idle: true), .connect(deviceID: device.id))
    }
}
