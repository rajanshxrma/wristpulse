import Foundation

public struct CompletedSessionRecord: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let presetTitle: String
    public let completedAt: Date
    public let activeSeconds: TimeInterval

    public init(id: UUID = UUID(), presetTitle: String, completedAt: Date, activeSeconds: TimeInterval) {
        self.id = id
        self.presetTitle = presetTitle
        self.completedAt = completedAt
        self.activeSeconds = activeSeconds
    }
}

/// Fixed-capacity ring buffer persisted to a shared App Group container so complication timelines
/// and the watch app share state within a deterministic memory ceiling.
public struct BoundedHistoryLog: Codable, Equatable, Sendable {
    public let capacity: Int
    private var storage: [CompletedSessionRecord]

    public init(capacity: Int = 64, records: [CompletedSessionRecord] = []) {
        let safeCap = max(1, capacity)
        self.capacity = safeCap
        if records.count > safeCap {
            self.storage = Array(records.suffix(safeCap))
        } else {
            self.storage = records
        }
    }

    public var records: [CompletedSessionRecord] {
        storage
    }

    public var count: Int {
        storage.count
    }

    public mutating func append(_ record: CompletedSessionRecord) {
        if storage.count == capacity {
            storage.removeFirst()
        }
        storage.append(record)
    }

    public func totalFocusedMinutes(since cutoff: Date) -> Int {
        let totalSeconds = storage
            .filter { $0.completedAt >= cutoff }
            .reduce(0.0) { $0 + $1.activeSeconds }
        return Int(totalSeconds / 60.0)
    }
}
