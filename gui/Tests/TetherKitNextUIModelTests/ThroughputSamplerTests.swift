import Foundation
import TetherKitNextIPC
import TetherKitNextUIModel
import XCTest

final class ThroughputSamplerTests: XCTestCase {
    func testHistorySurvivesBackgroundPollingAndWrapsInOrder() {
        var sampler = ThroughputSampler()
        var status = SessionStatus.idle
        status.runState = .running
        let start = Date(timeIntervalSinceReferenceDate: 0)
        sampler.record(status, at: start)
        XCTAssertNil(sampler.lastSampleID)
        for i in 1...365 {
            status.monotonicNanos += 2_000_000_000
            status.rxBytes += UInt64(i)
            sampler.record(status, at: start.addingTimeInterval(Double(i) * 2))
            XCTAssertEqual(sampler.lastSampleID, sampler.latest.id)
        }
        let history = sampler.history
        XCTAssertEqual(history.count, 120)
        XCTAssertEqual(history.first?.timestamp, start.addingTimeInterval(492))
        XCTAssertEqual(history.last, sampler.latest)
        for (offset, sample) in history.enumerated() {
            XCTAssertEqual(sample.receiveBitsPerSecond, Double(offset + 246) * 4)
        }

        status.monotonicNanos += 500_000_000
        status.rxBytes += 100
        status.txBytes += 500
        status.rxFrames += 10
        status.txFrames += 30
        sampler.record(status, at: start.addingTimeInterval(730.5))
        XCTAssertEqual(sampler.latest.receiveBitsPerSecond, 1_600)
        XCTAssertEqual(sampler.latest.transmitBitsPerSecond, 8_000)
        XCTAssertEqual(sampler.latest.receivePacketsPerSecond, 20)
        XCTAssertEqual(sampler.latest.transmitPacketsPerSecond, 60)
        XCTAssertEqual(sampler.history.first, history[1])
        XCTAssertEqual(sampler.history.last, sampler.latest)
    }

    func testInvalidSamplesPreserveLastRateAndHistory() {
        var sampler = ThroughputSampler()
        var status = SessionStatus.idle
        status.runState = .running
        sampler.record(status, at: .distantPast)
        status.rxBytes = 100
        status.monotonicNanos = 1_000_000_000
        sampler.record(status, at: .distantPast)
        let valid = sampler.latest
        sampler.record(status, at: .distantPast)
        XCTAssertEqual(sampler.latest, valid)
        status.rxBytes = 0
        status.monotonicNanos += 1_000_000_000
        sampler.record(status, at: .distantPast)
        XCTAssertEqual(sampler.latest, valid)
        XCTAssertEqual(sampler.history, [valid])

        status.runState = .stopped
        sampler.record(status, at: .distantPast)
        XCTAssertEqual(sampler.latest, .zero)
        XCTAssertEqual(sampler.history, [valid])
        sampler = ThroughputSampler()
        status.runState = .running
        status.monotonicNanos += 1_000_000_000
        sampler.record(status, at: .distantPast)
        XCTAssertEqual(sampler.latest, .zero)
        XCTAssertEqual(sampler.history, [])
    }
}
