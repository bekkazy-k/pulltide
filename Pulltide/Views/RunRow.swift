import PulltideKit
import SwiftUI

struct RunList: View {
    let model: AppModel
    let open: (URL) -> Void

    var body: some View {
        if !model.dashboard.activeRuns.isEmpty {
            SectionHeader(title: "Running", count: model.dashboard.activeRuns.count)
            ForEach(model.dashboard.activeRuns) { run in RunRow(run: run) { open(run.url) } }
        }
        if !model.dashboard.finishedRuns.isEmpty {
            SectionHeader(title: "Last \(model.settings.runPeriodHours) hours", count: model.dashboard.finishedRuns.count)
            ForEach(model.dashboard.finishedRuns) { run in RunRow(run: run) { open(run.url) } }
        }
    }
}

private struct RunRow: View {
    let run: WorkflowRun
    let open: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RunStateIcon(run: run)
            VStack(alignment: .leading, spacing: 2) {
                Text(run.workflow).lineLimit(1)
                Text(verbatim: "\(run.repositoryName) · \(target)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .help("\(run.repository) · \(run.branch)")
                if run.state == .active { activeDetails }
            }
            Spacer(minLength: 4)
            if run.state != .active { finishedDetails }
        }
        .modifier(RowStyle(isHovered: isHovered, action: open))
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Open in browser", action: open)
            Button("Copy link") { copyToPasteboard(run.url.absoluteString) }
        }
    }

    private var target: String {
        guard let number = run.pullRequestNumber else { return run.branch.isEmpty ? run.title : run.branch }
        return run.title.isEmpty ? "#\(number)" : "#\(number) \(run.title)"
    }

    private var activeDetails: some View {
        VStack(alignment: .leading, spacing: 4) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 4) {
                    if let progress = run.progress {
                        Text(progress.currentJob ?? String(localized: "Queued")).truncationMode(.tail)
                        Text(verbatim: "·")
                        Text("\(progress.completedJobs) of \(progress.totalJobs) jobs").fixedSize()
                        Text(verbatim: "·")
                    }
                    Text(ShortTime.duration(context.date.timeIntervalSince(run.startedAt)))
                        .monospacedDigit()
                        .fixedSize()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            if let progress = run.progress, progress.totalJobs > 0 {
                ProgressView(value: Double(progress.completedJobs), total: Double(progress.totalJobs))
                    .controlSize(.mini)
                    .accessibilityHidden(true)
            }
        }
    }

    private var finishedDetails: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .trailing, spacing: 2) {
                Text(ShortTime.duration(run.duration)).monospacedDigit()
                Text("\(ShortTime.age(context.date.timeIntervalSince(run.updatedAt))) ago").foregroundStyle(.secondary)
            }
            .font(.caption)
            .fixedSize()
        }
    }
}

private struct RunStateIcon: View {
    let run: WorkflowRun

    var body: some View {
        Group {
            switch run.state {
            case .active: RunningIcon(color: .blue)
            case .succeeded: Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .green)
            case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(.white, .red)
            case .cancelled: Image(systemName: "minus.circle.fill").foregroundStyle(.white, .gray)
            case .neutral: Image(systemName: "circle.fill").imageScale(.small).foregroundStyle(.tertiary)
            }
        }
        .font(.system(size: 16))
        .frame(width: 20, height: 20)
        .help(text)
        .accessibilityLabel(text)
    }

    private var text: Text {
        switch run.state {
        case .active: Text("Running")
        case .succeeded: Text("Succeeded")
        case .failed: Text("Failed")
        case .cancelled: Text("Cancelled")
        case .neutral: Text("Skipped or neutral")
        }
    }
}
