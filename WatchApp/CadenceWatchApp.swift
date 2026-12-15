import SwiftUI
import CadenceCore

@main
struct CadenceWatchApp: App {
    @StateObject private var controller = WatchSessionController()

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                SessionRootView(controller: controller)
            }
        }
    }
}

struct SessionRootView: View {
    @ObservedObject var controller: WatchSessionController
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        let interval = CadenceCadencePolicy.refreshInterval(
            isLuminanceReduced: isLuminanceReduced,
            isRunning: controller.snapshot.isRunning
        )

        TimelineView(.periodic(from: .now, by: interval)) { context in
            if let resolved = controller.snapshot.resolvedState(at: context.date) {
                TabView {
                    activeTimerPage(resolved: resolved, now: context.date)
                    presetPickerPage()
                }
                .tabViewStyle(.verticalPage)
            }
        }
    }

    @ViewBuilder
    private func activeTimerPage(resolved: SessionSnapshot.ResolvedPhase, now: Date) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(resolved.isCompleted ? "Done" : resolved.phase.kind.label)
                    .font(.headline)
                    .foregroundStyle(phaseTint(for: resolved.phase.kind))
                Spacer()
                Text("R\(resolved.phase.roundIndex)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if let endDate = resolved.phaseEndDate, controller.snapshot.isRunning && !isLuminanceReduced {
                Text(timerInterval: now...endDate, countsDown: true)
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            } else {
                Text(formatSeconds(resolved.phaseRemaining))
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }

            ProgressView(value: resolved.overallProgress)
                .tint(phaseTint(for: resolved.phase.kind))

            if !isLuminanceReduced {
                HStack(spacing: 8) {
                    Button(controller.snapshot.isRunning ? "Pause" : "Start") {
                        controller.toggleRunPause()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(controller.snapshot.isRunning ? .orange : .green)

                    Button("Skip") {
                        controller.skipPhase()
                    }
                    .buttonStyle(.bordered)
                    .disabled(!controller.snapshot.isRunning && !controller.snapshot.isPaused)
                }

                Text(String(format: "%.1f MB, %d logged", controller.residentMegabytes, controller.historyCount))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .navigationTitle(controller.snapshot.presetTitle)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func presetPickerPage() -> some View {
        List {
            Section("Presets") {
                ForEach(IntervalPreset.defaults) { preset in
                    Button {
                        controller.selectPreset(preset)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.title)
                                .font(.footnote.weight(.medium))
                            Text("\(preset.rounds)x \(Int(preset.workSeconds / 60))m")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Button("Reset Active Timer", role: .destructive) {
                controller.resetSession()
            }
        }
    }

    private func phaseTint(for kind: PhaseKind) -> Color {
        switch kind {
        case .work: return .green
        case .rest: return .cyan
        case .cooldown: return .mint
        }
    }

    private func formatSeconds(_ value: TimeInterval) -> String {
        let clamped = max(0, Int(value.rounded()))
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }
}
