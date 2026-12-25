# wristpulse

Standalone watchOS interval timer and Smart Stack complication suite written in Swift 6 and SwiftUI. Built for track repeats, lab timers, and 25/5 focus blocks when your phone is not with you, without drifting when your wrist drops.

## Why I built it this way

Naive watchOS timers that decrement a counter on a 1-second `Timer` freeze as soon as watchOS suspends the process on wrist-down, or burn power trying to keep an extended runtime session alive. `wristpulse` stores an anchor timestamp plus accumulated pause offset inside an App Group container (`SharedSessionStore`), so nothing has to keep running while suspended and phase state resolves deterministically on wake.

- **Timestamp-based suspension model (`Sources/CadenceCore/SessionSnapshot.swift`)**: Resolves active phase, remaining seconds, and overall progress purely from monotonic wall-clock anchors across arbitrary watchOS suspension intervals.
- **Budget-aware WidgetKit complications (`Complications/CadenceComplications.swift`)**: Supports `accessoryCircular`, `accessoryRectangular`, `accessoryInline`, and `accessoryCorner` plus Smart Stack `TimelineEntryRelevance`. `ComplicationTimelinePlanner` schedules timeline entries strictly on phase boundaries instead of polling every minute so it does not exhaust the daily WidgetKit reload budget.
- **Always-On Display & memory budget (`TelemetryAndPlanner.swift`)**: Throttles `TimelineView` refresh cadence from `1 Hz` down to `15s` when `@Environment(\.isLuminanceReduced)` is active, instruments transitions with `OSSignposter`, caps session history in a fixed 64-entry ring buffer (`BoundedHistoryLog`), and samples `mach_task_basic_info` resident memory against a `12 MB` ceiling.
- **Actionable wrist notifications (`WatchApp/WatchSessionController.swift`)**: Schedules `UNTimeIntervalNotificationTrigger` phase alerts with `Next Phase` and `Pause` actions plus `WKInterfaceDevice` haptics.

## Build & Test

```bash
# Run the core state-machine, complication planner, and persistence unit tests
swift test

# Build the watchOS app + WidgetKit complication targets for simulator
xcodebuild -project CadenceWatch.xcodeproj \
  -scheme CadenceWatchApp \
  -sdk watchsimulator \
  CODE_SIGNING_ALLOWED=NO build
```

## Targets

- `CadenceCore` (Swift 6 package, strict concurrency): interval engine, complication boundary planner, bounded ring buffer, `OSSignposter` / `mach_task_basic_info` telemetry, and shared `ActivityAttributes` schema.
- `CadenceWatchApp` (`watchOS`): SwiftUI vertical-page watch app with luminance-aware countdowns and presets.
- `CadenceComplications` (`WidgetKit` extension): watch face complications and Smart Stack timeline provider.

If you found this useful, consider starring the repo. It helps other people find it.
