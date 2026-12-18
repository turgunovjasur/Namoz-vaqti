import ActivityKit
import SwiftUI
import WidgetKit

@available(iOSApplicationExtension 18.0, *)
struct LedgerRecordingWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LedgerRecordingAttributes.self) { context in
            HStack(spacing: 12) {
                Image(systemName: "waveform").foregroundStyle(.mint)
                VStack(alignment: .leading) {
                    Text("Ovoz yozilmoqda").font(.headline)
                    Text(context.attributes.started, style: .timer).monospacedDigit()
                }
                Spacer()
                stop(context.attributes.recordingID)
            }.padding().activityBackgroundTint(.black).foregroundStyle(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label("Ovozli yozuv", systemImage: "mic.fill") }
                DynamicIslandExpandedRegion(.trailing) { stop(context.attributes.recordingID) }
                DynamicIslandExpandedRegion(.bottom) { Text(context.attributes.started, style: .timer).monospacedDigit() }
            } compactLeading: { Image(systemName: "mic.fill").foregroundStyle(.mint) }
            compactTrailing: { Image(systemName: "waveform").foregroundStyle(.mint) }
            minimal: { Image(systemName: "mic.fill") }
        }
    }

    private func stop(_ id: UUID) -> some View {
        Button(intent: StopLedgerRecording(id)) { Image(systemName: "stop.fill").foregroundStyle(.red) }
            .accessibilityLabel("Yozuvni tugatish")
    }
}
