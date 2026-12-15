import Foundation
#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// Shared Live Activity payload when paired with an iOS companion target.
public struct CadenceLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var phaseLabel: String
        public var roundIndex: Int
        public var totalRounds: Int
        public var phaseEndDate: Date
        public var overallProgress: Double

        public init(
            phaseLabel: String,
            roundIndex: Int,
            totalRounds: Int,
            phaseEndDate: Date,
            overallProgress: Double
        ) {
            self.phaseLabel = phaseLabel
            self.roundIndex = roundIndex
            self.totalRounds = totalRounds
            self.phaseEndDate = phaseEndDate
            self.overallProgress = overallProgress
        }
    }

    public var presetTitle: String

    public init(presetTitle: String) {
        self.presetTitle = presetTitle
    }
}
#endif
