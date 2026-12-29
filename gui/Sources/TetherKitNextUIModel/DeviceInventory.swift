import Observation
import TetherKitNextIPC

/// Keep the last known USB list for display and auto-connect until a scan confirms an unplug.
/// Starting a session requires a successful scan because Android can change its bus address.
@MainActor
@Observable
public final class DeviceInventory {
    public private(set) var devices: [DeviceDescriptor] = []
    public var selectedID: String?
    @ObservationIgnored public private(set) var scanSucceeded = false

    public init() {}

    public var selected: DeviceDescriptor? {
        guard let selectedID else { return devices.first }
        return devices.first { $0.id == selectedID }
    }

    public func invalidateScan() {
        scanSucceeded = false
    }

    public func accept(_ result: [DeviceDescriptor]) {
        scanSucceeded = true
        if devices != result { devices = result }
        if selectedID != nil, selected == nil { selectedID = nil }
    }
}
