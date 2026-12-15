import Foundation

public actor SharedSessionStore {
    public static let appGroupIdentifier = "group.com.rajansharma.cadencewatch"
    private let directoryURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(directoryURL: URL? = nil) {
        if let directoryURL {
            self.directoryURL = directoryURL
        } else if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier) {
            self.directoryURL = groupURL
        } else {
            self.directoryURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        }
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    private var snapshotURL: URL {
        directoryURL.appendingPathComponent("active_session.json")
    }

    private var historyURL: URL {
        directoryURL.appendingPathComponent("history_ring.json")
    }

    public func loadSnapshot() -> SessionSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL) else { return nil }
        return try? decoder.decode(SessionSnapshot.self, from: data)
    }

    public func saveSnapshot(_ snapshot: SessionSnapshot?) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        guard let snapshot else {
            try? FileManager.default.removeItem(at: snapshotURL)
            return
        }
        let data = try encoder.encode(snapshot)
        try data.write(to: snapshotURL, options: .atomic)
    }

    public func loadHistory() -> BoundedHistoryLog {
        guard let data = try? Data(contentsOf: historyURL),
              let log = try? decoder.decode(BoundedHistoryLog.self, from: data) else {
            return BoundedHistoryLog(capacity: 64)
        }
        return log
    }

    public func appendCompleted(_ record: CompletedSessionRecord) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        var log = loadHistory()
        log.append(record)
        let data = try encoder.encode(log)
        try data.write(to: historyURL, options: .atomic)
    }
}
