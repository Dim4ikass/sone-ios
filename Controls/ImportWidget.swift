import ActivityKit
import SwiftUI
import WidgetKit

/// Only aggregate counts go to the extension. Opening either presentation returns to the import controls.
struct ImportWidget: Widget {
    private let destination = URL(string: "sone://import")

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ImportActivity.self) { context in
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(context.state.title, systemImage: "music.note.list").font(.headline)
                    Spacer(minLength: 4)
                    fraction(context)
                }
                progress(context)
            }
            .foregroundStyle(.white)
            .padding(16)
            .activityBackgroundTint(.black.opacity(0.84))
            .widgetURL(destination)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.state.title, systemImage: "music.note.list").font(.subheadline.bold()).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) { fraction(context) }
                DynamicIslandExpandedRegion(.bottom) { progress(context) }
            } compactLeading: {
                Image(systemName: "music.note.list").foregroundStyle(.mint)
            } compactTrailing: {
                fraction(context)
            } minimal: {
                Gauge(value: Double(context.state.percent), in: 0...100) {
                    Image(systemName: "music.note")
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(.mint)
                .accessibilityLabel(context.state.processed)
            }
            .widgetURL(destination)
            .keylineTint(.mint)
        }
    }

    private func fraction(_ context: ActivityViewContext<ImportActivity>) -> some View {
        Text(verbatim: "\(context.state.percent)%")
            .font(.subheadline.bold()).monospacedDigit().foregroundStyle(.mint)
    }

    private func progress(_ context: ActivityViewContext<ImportActivity>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: Double(context.state.percent), total: 100).tint(.mint)
            Text(verbatim: context.isStale ? context.state.stale : context.state.status)
                .font(.caption.weight(.semibold))
            Text(verbatim: context.state.processed)
                .font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(2)
        }
    }
}
