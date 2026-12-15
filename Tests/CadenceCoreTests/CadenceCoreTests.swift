import XCTest
@testable import CadenceCore

final class CadenceCoreTests: XCTestCase {
    func testZeroDriftAcrossFortyFiveMinuteSuspension() {
        let preset = IntervalPreset(id: "study", title: "Study 25/5", workSeconds: 1500, restSeconds: 300, rounds: 2)
        var session = SessionSnapshot(preset: preset)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        session.start(at: t0)

        // Simulate watchOS suspending the app while user lowers wrist for 27 minutes (1620s).
        let tWake = t0.addingTimeInterval(1620)
        let state = session.resolvedState(at: tWake)

        XCTAssertNotNil(state)
        XCTAssertEqual(state?.phaseIndex, 1)
        XCTAssertEqual(state?.phase.kind, .rest)
        XCTAssertEqual(state?.phaseElapsed ?? -1, 120, accuracy: 0.001)
        XCTAssertEqual(state?.phaseRemaining ?? -1, 180, accuracy: 0.001)
        XCTAssertFalse(state?.isCompleted ?? true)
    }

    func testPauseAndResumeExcludesSuspendedDuration() {
        let preset = IntervalPreset(id: "repeats", title: "Repeats", workSeconds: 90, restSeconds: 30, rounds: 2)
        var session = SessionSnapshot(preset: preset)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        session.start(at: t0)

        session.pause(at: t0.addingTimeInterval(40))
        // Paused for 500 seconds
        session.resume(at: t0.addingTimeInterval(540))

        let state = session.resolvedState(at: t0.addingTimeInterval(560))
        XCTAssertEqual(state?.phaseIndex, 0)
        XCTAssertEqual(state?.phaseElapsed ?? -1, 60, accuracy: 0.001)
        XCTAssertEqual(state?.phaseRemaining ?? -1, 30, accuracy: 0.001)
    }

    func testSkipPhaseAdvancesImmediatelyToNextBoundary() {
        let preset = IntervalPreset(id: "lab", title: "Lab", workSeconds: 600, restSeconds: 120, rounds: 2)
        var session = SessionSnapshot(preset: preset)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        session.start(at: t0)

        let tMid = t0.addingTimeInterval(125)
        session.skipCurrentPhase(at: tMid)

        let state = session.resolvedState(at: tMid)
        XCTAssertEqual(state?.phaseIndex, 1)
        XCTAssertEqual(state?.phase.kind, .rest)
        XCTAssertEqual(state?.phaseRemaining ?? -1, 120, accuracy: 0.001)
    }

    func testComplicationPlannerEmitsPhaseBoundariesOnly() {
        let preset = IntervalPreset(id: "short", title: "Short", workSeconds: 60, restSeconds: 30, rounds: 2)
        var session = SessionSnapshot(preset: preset)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        session.start(at: t0)

        let entries = ComplicationTimelinePlanner.entries(for: session, now: t0, maxEntries: 10)
        // Expected entries: t0 (Work R1), t0+60 (Rest R1), t0+90 (Work R2), t0+150 (Done)
        XCTAssertEqual(entries.count, 4)
        XCTAssertEqual(entries[0].phaseLabel, "Focus")
        XCTAssertEqual(entries[1].phaseLabel, "Recover")
        XCTAssertEqual(entries[2].phaseLabel, "Focus")
        XCTAssertEqual(entries[3].phaseLabel, "Done")
        XCTAssertFalse(entries[3].isRunning)
    }

    func testBoundedHistoryRingBufferEvictsOldestAtCapacity() {
        var log = BoundedHistoryLog(capacity: 4)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        for idx in 0..<6 {
            log.append(
                CompletedSessionRecord(
                    presetTitle: "Run-\(idx)",
                    completedAt: base.addingTimeInterval(Double(idx) * 60),
                    activeSeconds: 300
                )
            )
        }
        XCTAssertEqual(log.count, 4)
        XCTAssertEqual(log.records.first?.presetTitle, "Run-2")
        XCTAssertEqual(log.records.last?.presetTitle, "Run-5")
        XCTAssertEqual(log.totalFocusedMinutes(since: base), 20)
    }

    func testAlwaysOnDisplayThrottlesRefreshCadence() {
        XCTAssertEqual(CadenceCadencePolicy.refreshInterval(isLuminanceReduced: false, isRunning: true), 1.0)
        XCTAssertEqual(CadenceCadencePolicy.refreshInterval(isLuminanceReduced: true, isRunning: true), 15.0)
        XCTAssertEqual(CadenceCadencePolicy.refreshInterval(isLuminanceReduced: false, isRunning: false), 60.0)
    }

    func testSharedSessionStoreAtomicRoundTrip() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = SharedSessionStore(directoryURL: tempDir)

        var snapshot = SessionSnapshot(preset: IntervalPreset.defaults[0])
        snapshot.start(at: Date(timeIntervalSince1970: 1_700_000_000))
        try await store.saveSnapshot(snapshot)

        let loaded = await store.loadSnapshot()
        XCTAssertEqual(loaded?.presetTitle, snapshot.presetTitle)
        XCTAssertEqual(loaded?.isRunning, true)
        XCTAssertGreaterThan(RuntimeMemoryTelemetry.currentResidentBytes(), 0)
    }
}
