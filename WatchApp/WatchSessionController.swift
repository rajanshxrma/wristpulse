import SwiftUI
import UserNotifications
import WidgetKit
#if os(watchOS)
import WatchKit
#endif
import CadenceCore

@MainActor
final class WatchSessionController: NSObject, ObservableObject, @preconcurrency UNUserNotificationCenterDelegate {
    static let notificationCategory = "CADENCE_PHASE_TRANSITION"
    static let skipActionID = "SKIP_PHASE"
    static let pauseActionID = "PAUSE_SESSION"

    @Published private(set) var snapshot: SessionSnapshot
    @Published private(set) var historyCount: Int = 0
    @Published private(set) var residentMegabytes: Double = 0

    private let store = SharedSessionStore()

    override init() {
        self.snapshot = SessionSnapshot(preset: IntervalPreset.defaults[0])
        super.init()
        UNUserNotificationCenter.current().delegate = self
        registerNotificationActions()
        Task { await restorePersistedState() }
    }

    func selectPreset(_ preset: IntervalPreset) {
        let state = RuntimeMemoryTelemetry.signposter.beginInterval("SelectPreset")
        defer { RuntimeMemoryTelemetry.signposter.endInterval("SelectPreset", state) }

        snapshot = SessionSnapshot(preset: preset)
        cancelScheduledNotifications()
        persistAndReloadWidgets()
    }

    func toggleRunPause() {
        let now = Date()
        if !snapshot.isRunning && !snapshot.isPaused {
            requestNotificationPermissionIfNeeded()
            snapshot.start(at: now)
            playWristHaptic(isStart: true)
            schedulePhaseNotifications(from: now)
        } else if snapshot.isRunning {
            snapshot.pause(at: now)
            playWristHaptic(isStart: false)
            cancelScheduledNotifications()
        } else {
            snapshot.resume(at: now)
            playWristHaptic(isStart: true)
            schedulePhaseNotifications(from: now)
        }
        persistAndReloadWidgets()
    }

    func skipPhase() {
        let now = Date()
        snapshot.skipCurrentPhase(at: now)
        playWristHaptic(isStart: true)
        cancelScheduledNotifications()
        if snapshot.isRunning {
            schedulePhaseNotifications(from: now)
        }
        checkCompletionAndLogIfNeeded(at: now)
        persistAndReloadWidgets()
    }

    func resetSession() {
        let currentTitle = snapshot.presetTitle
        let preset = IntervalPreset.defaults.first { $0.title == currentTitle } ?? IntervalPreset.defaults[0]
        snapshot = SessionSnapshot(preset: preset)
        cancelScheduledNotifications()
        persistAndReloadWidgets()
    }

    func sampleMemoryFootprint() {
        let bytes = RuntimeMemoryTelemetry.currentResidentBytes()
        residentMegabytes = Double(bytes) / (1024.0 * 1024.0)
        if bytes > RuntimeMemoryTelemetry.residentBudgetBytes {
            RuntimeMemoryTelemetry.logger.warning("Resident footprint exceeded 12 MB target: \(bytes) bytes")
        }
    }

    private func restorePersistedState() async {
        if let saved = await store.loadSnapshot() {
            snapshot = saved
        }
        let log = await store.loadHistory()
        historyCount = log.count
        sampleMemoryFootprint()
    }

    private func checkCompletionAndLogIfNeeded(at now: Date) {
        guard let resolved = snapshot.resolvedState(at: now), resolved.isCompleted else { return }
        let record = CompletedSessionRecord(
            presetTitle: snapshot.presetTitle,
            completedAt: now,
            activeSeconds: snapshot.totalDuration
        )
        Task {
            try? await store.appendCompleted(record)
            let updated = await store.loadHistory()
            historyCount = updated.count
        }
    }

    private func persistAndReloadWidgets() {
        sampleMemoryFootprint()
        let copy = snapshot
        Task {
            try? await store.saveSnapshot(copy)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func playWristHaptic(isStart: Bool) {
        #if os(watchOS)
        WKInterfaceDevice.current().play(isStart ? .start : .stop)
        #endif
    }

    private func registerNotificationActions() {
        let skip = UNNotificationAction(identifier: Self.skipActionID, title: "Next Phase", options: [])
        let pause = UNNotificationAction(identifier: Self.pauseActionID, title: "Pause", options: [])
        let category = UNNotificationCategory(
            identifier: Self.notificationCategory,
            actions: [skip, pause],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    private func requestNotificationPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func cancelScheduledNotifications() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    private func schedulePhaseNotifications(from now: Date) {
        cancelScheduledNotifications()
        let transitions = snapshot.upcomingTransitionDates(from: now, limit: 12)
        for (idx, item) in transitions.enumerated() {
            let delta = item.date.timeIntervalSince(now)
            guard delta >= 1 else { continue }

            let content = UNMutableNotificationContent()
            if let next = item.nextPhase {
                content.title = "\(next.kind.label) - Round \(next.roundIndex)"
                content.body = "\(Int(next.durationSeconds / 60))m \(Int(next.durationSeconds.truncatingRemainder(dividingBy: 60)))s remaining"
            } else {
                content.title = "\(snapshot.presetTitle) Complete"
                content.body = "All interval rounds finished."
            }
            content.sound = .default
            content.categoryIdentifier = Self.notificationCategory

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delta, repeats: false)
            let req = UNNotificationRequest(identifier: "cadence-phase-\(idx)", content: content, trigger: trigger)
            UNUserNotificationCenter.current().add(req)
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let actionID = response.actionIdentifier
        if actionID == Self.skipActionID {
            skipPhase()
        } else if actionID == Self.pauseActionID && snapshot.isRunning {
            toggleRunPause()
        }
    }
}
