import Foundation
import TetherKitNextIPC

public struct ThroughputSample: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let timestamp: Date
    public let receiveBitsPerSecond: Double
    public let transmitBitsPerSecond: Double
    public let receivePacketsPerSecond: Double
    public let transmitPacketsPerSecond: Double

    public init(timestamp: Date, receiveBitsPerSecond: Double, transmitBitsPerSecond: Double,
                receivePacketsPerSecond: Double, transmitPacketsPerSecond: Double) {
        self.timestamp = timestamp
        self.receiveBitsPerSecond = receiveBitsPerSecond
        self.transmitBitsPerSecond = transmitBitsPerSecond
        self.receivePacketsPerSecond = receivePacketsPerSecond
        self.transmitPacketsPerSecond = transmitPacketsPerSecond
    }

    public static let zero = ThroughputSample(timestamp: .distantPast, receiveBitsPerSecond: 0,
                                              transmitBitsPerSecond: 0, receivePacketsPerSecond: 0,
                                              transmitPacketsPerSecond: 0)
}

/// Sampling continues at the polling cadence even when no chart is visible.
public struct ThroughputSampler {
    public static let capacity = 120
    public private(set) var latest: ThroughputSample = .zero
    private var previous: SessionStatus?
    private var samples: [ThroughputSample] = []
    private var oldest = 0

    public init() {
        samples.reserveCapacity(Self.capacity)
    }

    public var lastSampleID: UUID? {
        guard !samples.isEmpty else { return nil }
        return samples[oldest == 0 ? samples.count - 1 : oldest - 1].id
    }

    /// Only the main window needs a chronological snapshot. Background writes overwrite one slot in place.
    public var history: [ThroughputSample] {
        guard oldest != 0 else { return samples }
        var ordered: [ThroughputSample] = []
        ordered.reserveCapacity(samples.count)
        ordered.append(contentsOf: samples[oldest...])
        ordered.append(contentsOf: samples[..<oldest])
        return ordered
    }

    public mutating func record(_ fresh: SessionStatus, at timestamp: Date) {
        defer { previous = fresh }
        guard fresh.runState == .running else {
            latest = .zero
            return
        }
        // A reconnect can reset counters. A wrapped delta would freeze chart layout.
        guard let previous, previous.runState == .running,
              fresh.monotonicNanos > previous.monotonicNanos,
              fresh.rxBytes >= previous.rxBytes, fresh.txBytes >= previous.txBytes,
              fresh.rxFrames >= previous.rxFrames, fresh.txFrames >= previous.txFrames else { return }

        let seconds = Double(fresh.monotonicNanos - previous.monotonicNanos) / 1_000_000_000
        latest = ThroughputSample(
            timestamp: timestamp,
            receiveBitsPerSecond: Double(fresh.rxBytes - previous.rxBytes) * 8 / seconds,
            transmitBitsPerSecond: Double(fresh.txBytes - previous.txBytes) * 8 / seconds,
            receivePacketsPerSecond: Double(fresh.rxFrames - previous.rxFrames) / seconds,
            transmitPacketsPerSecond: Double(fresh.txFrames - previous.txFrames) / seconds)

        if samples.count < Self.capacity {
            samples.append(latest)
        } else {
            samples[oldest] = latest
            oldest = (oldest + 1) % Self.capacity
        }
    }
}
