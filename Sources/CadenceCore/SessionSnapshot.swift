import Foundation

/// Anchor-based timer state so the phase is recomputed from timestamps after watchOS suspends the app on wrist-down, with no background polling.
public struct SessionSnapshot: Codable, Equatable, Sendable {
    public let presetTitle: String
    public let phases: [IntervalPhase]
    public private(set) var startedAt: Date?
    public private(set) var pausedAt: Date?
    public private(set) var accumulatedPauseSeconds: TimeInterval

    public init(preset: IntervalPreset) {
        self.presetTitle = preset.title
        self.phases = preset.buildSchedule()
        self.startedAt = nil
        self.pausedAt = nil
        self.accumulatedPauseSeconds = 0
    }

    public var isRunning: Bool {
        startedAt != nil && pausedAt == nil
    }

    public var isPaused: Bool {
        startedAt != nil && pausedAt != nil
    }

    public var totalDuration: TimeInterval {
        phases.reduce(0) { $0 + $1.durationSeconds }
    }

    public mutating func start(at now: Date) {
        guard startedAt == nil else { return }
        startedAt = now
        pausedAt = nil
        accumulatedPauseSeconds = 0
    }

    public mutating func pause(at now: Date) {
        guard startedAt != nil, pausedAt == nil else { return }
        pausedAt = now
    }

    public mutating func resume(at now: Date) {
        guard let paused = pausedAt else { return }
        accumulatedPauseSeconds += max(0, now.timeIntervalSince(paused))
        pausedAt = nil
    }

    public mutating func skipCurrentPhase(at now: Date) {
        guard let active = resolvedState(at: now), !active.isCompleted else { return }
        let jump = active.phaseRemaining
        accumulatedPauseSeconds -= jump
    }

    public func elapsedActiveSeconds(at now: Date) -> TimeInterval {
        guard let start = startedAt else { return 0 }
        let reference = pausedAt ?? now
        let raw = reference.timeIntervalSince(start) - accumulatedPauseSeconds
        return min(max(0, raw), totalDuration)
    }

    public struct ResolvedPhase: Equatable, Sendable {
        public let phaseIndex: Int
        public let phase: IntervalPhase
        public let phaseElapsed: TimeInterval
        public let phaseRemaining: TimeInterval
        public let phaseEndDate: Date?
        public let overallProgress: Double
        public let isCompleted: Bool

        public var phaseProgress: Double {
            guard phase.durationSeconds > 0 else { return 1 }
            return min(1, max(0, phaseElapsed / phase.durationSeconds))
        }
    }

    public func resolvedState(at now: Date) -> ResolvedPhase? {
        guard !phases.isEmpty else { return nil }
        let elapsed = elapsedActiveSeconds(at: now)
        let total = totalDuration

        if elapsed >= total, let last = phases.last {
            return ResolvedPhase(
                phaseIndex: phases.count - 1,
                phase: last,
                phaseElapsed: last.durationSeconds,
                phaseRemaining: 0,
                phaseEndDate: nil,
                overallProgress: 1.0,
                isCompleted: true
            )
        }

        var cursor: TimeInterval = 0
        for (index, phase) in phases.enumerated() {
            let nextCursor = cursor + phase.durationSeconds
            if elapsed < nextCursor {
                let inPhase = elapsed - cursor
                let remaining = phase.durationSeconds - inPhase
                let endDate: Date? = isRunning ? now.addingTimeInterval(remaining) : nil
                let progress = total > 0 ? (elapsed / total) : 0
                return ResolvedPhase(
                    phaseIndex: index,
                    phase: phase,
                    phaseElapsed: inPhase,
                    phaseRemaining: remaining,
                    phaseEndDate: endDate,
                    overallProgress: progress,
                    isCompleted: false
                )
            }
            cursor = nextCursor
        }
        return nil
    }

    /// Computes exact future phase transition timestamps while running so WidgetKit and UserNotifications
    /// only wake the watch at real state changes instead of polling every minute.
    public func upcomingTransitionDates(from now: Date, limit: Int = 16) -> [(date: Date, nextPhase: IntervalPhase?)] {
        guard isRunning, let start = startedAt, limit > 0 else { return [] }
        var results: [(Date, IntervalPhase?)] = []
        var cumulative: TimeInterval = 0
        for index in phases.indices {
            cumulative += phases[index].durationSeconds
            let fireDate = start.addingTimeInterval(cumulative + accumulatedPauseSeconds)
            if fireDate > now {
                let nextPhase = (index + 1 < phases.count) ? phases[index + 1] : nil
                results.append((fireDate, nextPhase))
                if results.count >= limit { break }
            }
        }
        return results
    }
}
