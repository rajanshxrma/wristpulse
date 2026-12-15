import SwiftUI
import WidgetKit
import CadenceCore

struct CadenceWidgetEntry: TimelineEntry {
    let entry: ComplicationScheduleEntry
    var date: Date { entry.date }
    var relevance: TimelineEntryRelevance? {
        entry.isRunning ? TimelineEntryRelevance(score: 90, duration: 300) : TimelineEntryRelevance(score: 10, duration: 0)
    }
}

struct CadenceTimelineProvider: TimelineProvider {
    private let store = SharedSessionStore()

    func placeholder(in context: Context) -> CadenceWidgetEntry {
        CadenceWidgetEntry(
            entry: ComplicationScheduleEntry(
                date: .now,
                presetTitle: "Study 25/5",
                phaseLabel: "Focus",
                roundIndex: 1,
                totalRounds: 4,
                phaseEndDate: .now.addingTimeInterval(900),
                overallProgress: 0.4,
                isRunning: true
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (CadenceWidgetEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CadenceWidgetEntry>) -> Void) {
        nonisolated(unsafe) let finish = completion
        let localStore = store
        Task {
            let now = Date()
            let snapshot = await localStore.loadSnapshot() ?? SessionSnapshot(preset: IntervalPreset.defaults[0])
            let planned = ComplicationTimelinePlanner.entries(for: snapshot, now: now, maxEntries: 12)
                .map { CadenceWidgetEntry(entry: $0) }
            finish(Timeline(entries: planned, policy: .atEnd))
        }
    }
}

struct CadenceComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let item: ComplicationScheduleEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: item.overallProgress) {
                Text("R\(item.roundIndex)")
            } currentValueLabel: {
                Text(String(item.phaseLabel.prefix(3)))
                    .font(.caption2.bold())
            }
            .gaugeStyle(.accessoryCircular)

        case .accessoryInline:
            Text("\(item.phaseLabel) R\(item.roundIndex)/\(item.totalRounds)")

        case .accessoryCorner:
            Text("R\(item.roundIndex)")
                .widgetCurvesContent()
                .widgetLabel {
                    ProgressView(value: item.overallProgress)
                }

        default:
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(item.phaseLabel)
                        .font(.headline)
                    Spacer()
                    Text("R\(item.roundIndex)/\(item.totalRounds)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let endDate = item.phaseEndDate, item.isRunning {
                    Text(timerInterval: item.date...endDate, countsDown: true)
                        .font(.system(.body, design: .rounded).monospacedDigit())
                } else {
                    Text(item.presetTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: item.overallProgress)
            }
        }
    }
}

@main
struct CadenceComplicationsBundle: WidgetBundle {
    var body: some Widget {
        CadenceComplicationWidget()
    }
}

struct CadenceComplicationWidget: Widget {
    let kind = "CadenceComplicationWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CadenceTimelineProvider()) { entry in
            CadenceComplicationView(item: entry.entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Cadence Timer")
        .description("Live phase progress and Smart Stack countdowns.")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
            .accessoryCorner
        ])
    }
}
