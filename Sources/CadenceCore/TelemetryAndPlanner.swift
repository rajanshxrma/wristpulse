import Foundation
import os
#if canImport(Darwin)
import Darwin
#endif

public enum CadenceCadencePolicy: Sendable {
    /// Throttles SwiftUI TimelineView refresh cadence from 1 Hz down to 15s when the wrist drops
    /// into Always-On Display luminance-reduced mode to save OLED and CPU power.
    public static func refreshInterval(isLuminanceReduced: Bool, isRunning: Bool) -> TimeInterval {
        guard isRunning else { return 60.0 }
        return isLuminanceReduced ? 15.0 : 1.0
    }
}

public struct ComplicationScheduleEntry: Equatable, Sendable {
    public let date: Date
    public let presetTitle: String
    public let phaseLabel: String
    public let roundIndex: Int
    public let totalRounds: Int
    public let phaseEndDate: Date?
    public let overallProgress: Double
    public let isRunning: Bool

    public init(
        date: Date,
        presetTitle: String,
        phaseLabel: String,
        roundIndex: Int,
        totalRounds: Int,
        phaseEndDate: Date?,
        overallProgress: Double,
        isRunning: Bool
    ) {
        self.date = date
        self.presetTitle = presetTitle
        self.phaseLabel = phaseLabel
        self.roundIndex = roundIndex
        self.totalRounds = totalRounds
        self.phaseEndDate = phaseEndDate
        self.overallProgress = overallProgress
        self.isRunning = isRunning
    }
}

public enum ComplicationTimelinePlanner {
    /// Generates budget-friendly WidgetKit entries strictly on phase boundaries (capped to watchOS daily budget).
    public static func entries(
        for snapshot: SessionSnapshot,
        now: Date,
        maxEntries: Int = 12
    ) -> [ComplicationScheduleEntry] {
        guard let current = snapshot.resolvedState(at: now) else { return [] }
        let totalRounds = snapshot.phases.map(\.roundIndex).max() ?? 1

        var timeline: [ComplicationScheduleEntry] = [
            ComplicationScheduleEntry(
                date: now,
                presetTitle: snapshot.presetTitle,
                phaseLabel: current.isCompleted ? "Done" : current.phase.kind.label,
                roundIndex: current.phase.roundIndex,
                totalRounds: totalRounds,
                phaseEndDate: current.phaseEndDate,
                overallProgress: current.overallProgress,
                isRunning: snapshot.isRunning && !current.isCompleted
            )
        ]

        guard snapshot.isRunning, !current.isCompleted, maxEntries > 1 else {
            return timeline
        }

        let transitions = snapshot.upcomingTransitionDates(from: now, limit: maxEntries - 1)
        for (fireDate, _) in transitions {
            if let stateAtBoundary = snapshot.resolvedState(at: fireDate.addingTimeInterval(0.05)) {
                timeline.append(
                    ComplicationScheduleEntry(
                        date: fireDate,
                        presetTitle: snapshot.presetTitle,
                        phaseLabel: stateAtBoundary.isCompleted ? "Done" : stateAtBoundary.phase.kind.label,
                        roundIndex: stateAtBoundary.phase.roundIndex,
                        totalRounds: totalRounds,
                        phaseEndDate: stateAtBoundary.phaseEndDate,
                        overallProgress: stateAtBoundary.overallProgress,
                        isRunning: !stateAtBoundary.isCompleted
                    )
                )
            }
        }
        return timeline
    }
}

public struct RuntimeMemoryTelemetry: Sendable {
    public static let subsystem = "com.rajansharma.cadencewatch"
    public static let logger = Logger(subsystem: subsystem, category: "telemetry")
    public static let signposter = OSSignposter(subsystem: subsystem, category: "session")

    /// Soft resident-set budget for watchOS continuous background stability (12 MB).
    public static let residentBudgetBytes: UInt64 = 12 * 1024 * 1024

    public static func currentResidentBytes() -> UInt64 {
        #if canImport(Darwin)
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard kerr == KERN_SUCCESS else { return 0 }
        return UInt64(info.resident_size)
        #else
        return 0
        #endif
    }
}
