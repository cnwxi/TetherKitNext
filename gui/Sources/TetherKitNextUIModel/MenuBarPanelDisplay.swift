import Foundation
import Observation

/// Only the visible panel needs formatted rates. Each row observes its own text, independent of
/// the sample ID, packet counters and other fields in the session snapshot.
@MainActor
@Observable
public final class MenuBarPanelDisplay {
    public private(set) var label = ""
    public private(set) var seconds: Int?
    public private(set) var interface = ""
    public private(set) var address: String?
    public private(set) var download = ""
    public private(set) var upload = ""

    @ObservationIgnored private var lastReceive: Double?
    @ObservationIgnored private var lastTransmit: Double?

    public init() {}

    public func update(label: String, duration: TimeInterval?, interface: String, address: String?,
                       receive: Double, transmit: Double, format: (Double) -> String) {
        if self.label != label { self.label = label }
        let elapsed = duration.map { Int(max(0, $0)) }
        if seconds != elapsed { seconds = elapsed }
        if self.interface != interface { self.interface = interface }
        if self.address != address { self.address = address }
        if lastReceive != receive {
            lastReceive = receive
            let text = format(receive)
            if download != text { download = text }
        }
        if lastTransmit != transmit {
            lastTransmit = transmit
            let text = format(transmit)
            if upload != text { upload = text }
        }
    }
}
