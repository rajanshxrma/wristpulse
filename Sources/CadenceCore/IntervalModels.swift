import Foundation

public enum PhaseKind: String, Codable, Sendable, CaseIterable {
    case work
    case rest
    case cooldown

    public var label: String {
        switch self {
        case .work: return "Focus"
        case .rest: return "Recover"
        case .cooldown: return "Cooldown"
        }
    }
}

public struct IntervalPhase: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let kind: PhaseKind
    public let durationSeconds: TimeInterval
    public let roundIndex: Int

    public init(id: UUID = UUID(), kind: PhaseKind, durationSeconds: TimeInterval, roundIndex: Int) {
        self.id = id
        self.kind = kind
        self.durationSeconds = max(1, durationSeconds)
        self.roundIndex = roundIndex
    }
}

public struct IntervalPreset: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let workSeconds: TimeInterval
    public let restSeconds: TimeInterval
    public let rounds: Int
    public let cooldownSeconds: TimeInterval

    public init(
        id: String,
        title: String,
        workSeconds: TimeInterval,
        restSeconds: TimeInterval,
        rounds: Int,
        cooldownSeconds: TimeInterval = 0
    ) {
        self.id = id
        self.title = title
        self.workSeconds = max(5, workSeconds)
        self.restSeconds = max(0, restSeconds)
        self.rounds = max(1, rounds)
        self.cooldownSeconds = max(0, cooldownSeconds)
    }

    public func buildSchedule() -> [IntervalPhase] {
        var phases: [IntervalPhase] = []
        phases.reserveCapacity(rounds * 2 + 1)
        for round in 1...rounds {
            phases.append(IntervalPhase(kind: .work, durationSeconds: workSeconds, roundIndex: round))
            if restSeconds > 0 && round < rounds {
                phases.append(IntervalPhase(kind: .rest, durationSeconds: restSeconds, roundIndex: round))
            }
        }
        if cooldownSeconds > 0 {
            phases.append(IntervalPhase(kind: .cooldown, durationSeconds: cooldownSeconds, roundIndex: rounds))
        }
        return phases
    }

    public var totalDurationSeconds: TimeInterval {
        buildSchedule().reduce(0) { $0 + $1.durationSeconds }
    }

    public static let defaults: [IntervalPreset] = [
        IntervalPreset(id: "pomodoro-25", title: "Study 25/5", workSeconds: 25 * 60, restSeconds: 5 * 60, rounds: 4),
        IntervalPreset(id: "track-400", title: "Track Repeats", workSeconds: 90, restSeconds: 60, rounds: 6, cooldownSeconds: 180),
        IntervalPreset(id: "lab-bench", title: "Lab Bench 10m", workSeconds: 10 * 60, restSeconds: 2 * 60, rounds: 3)
    ]
}
