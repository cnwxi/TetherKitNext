import Observation
import TetherKitNextIPC

/// The resident label observes only values that can actually change its appearance.
@MainActor
@Observable
public final class MenuBarDisplay {
    public private(set) var symbol = MenuBarDisplay.symbol(for: .idle)
    public private(set) var speedText: String?

    @ObservationIgnored private var lastReceive = 0.0
    @ObservationIgnored private var lastTransmit = 0.0

    public init() {}

    public nonisolated static func symbol(for status: SessionStatus) -> String {
        switch status.runState {
        case .idle, .stopped: return "bolt.horizontal"
        case .starting, .stopping: return "arrow.triangle.2.circlepath"
        case .running: return status.linkUp ? "bolt.horizontal.fill" : "bolt.horizontal"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    public func update(status: SessionStatus, showsSpeed: Bool, receive: Double, transmit: Double) {
        let nextSymbol = Self.symbol(for: status)
        if symbol != nextSymbol { symbol = nextSymbol }
        guard showsSpeed, status.runState == .running else {
            if speedText != nil { speedText = nil }
            return
        }
        guard speedText == nil || lastReceive != receive || lastTransmit != transmit else { return }
        lastReceive = receive
        lastTransmit = transmit
        let text = "↓\(RateFormat.compact(receive)) ↑\(RateFormat.compact(transmit))"
        if speedText != text { speedText = text }
    }
}
