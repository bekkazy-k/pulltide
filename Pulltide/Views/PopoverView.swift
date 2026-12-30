import PulltideKit
import SwiftUI

struct PopoverView: View {
    static let size = NSSize(width: 390, height: 500)

    @Bindable var model: AppModel
    let open: (URL) -> Void
    let openSettings: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TabBar(model: model)
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            FooterView(model: model, openSettings: openSettings)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    @ViewBuilder private var content: some View {
        if model.snapshot == nil || model.error == .notSignedIn || model.error == .unauthorized {
            if let error = model.error {
                ErrorStateView(error: error, retry: model.refresh, openSettings: openSettings)
            } else {
                ProgressView().controlSize(.small)
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    switch model.tab {
                    case .toReview: PullRequestList(sections: model.dashboard.toReview, showsAuthor: true, model: model, open: open)
                    case .myPRs: PullRequestList(sections: model.dashboard.myPRs, showsAuthor: false, model: model, open: open)
                    case .actions: RunList(model: model, open: open)
                    }
                }
                .padding(.vertical, 6)
            }
            .id(model.tab)
            .overlay {
                if isEmpty { emptyState }
            }
        }
    }

    private var isEmpty: Bool {
        switch model.tab {
        case .toReview: model.dashboard.toReview.isEmpty
        case .myPRs: model.dashboard.myPRs.isEmpty
        case .actions: model.dashboard.activeRuns.isEmpty && model.dashboard.finishedRuns.isEmpty
        }
    }

    @ViewBuilder private var emptyState: some View {
        switch model.tab {
        case .toReview: ContentUnavailableView("Nothing to review", systemImage: "checkmark.circle")
        case .myPRs: ContentUnavailableView("No open pull requests", systemImage: "arrow.triangle.pull")
        case .actions: ContentUnavailableView("No recent runs", systemImage: "play.circle")
        }
    }
}

private struct TabBar: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 4) {
            ForEach(DashboardTab.allCases, id: \.self) { tab in
                Button { model.tab = tab } label: { label(tab) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(model.tab == tab ? .isSelected : [])
            }
        }
        .padding(8)
    }

    private func label(_ tab: DashboardTab) -> some View {
        HStack(spacing: 5) {
            Image(systemName: tab.symbol).imageScale(.small)
            Text(tab.title).fontWeight(model.tab == tab ? .semibold : .regular)
            let count = model.dashboard.count(tab)
            if count > 0 { CounterView(count: count, color: .secondary) }
            let failures = model.dashboard.unseenCount(tab)
            if failures > 0 {
                CounterView(count: failures, color: .red)
                    .accessibilityLabel(Text("\(failures) new failures"))
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(model.tab == tab ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 7))
        .contentShape(.rect)
    }
}

private struct CounterView: View {
    let count: Int
    let color: Color

    var body: some View {
        Text(count, format: .number)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(color == .red ? .white : .secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(color == .red ? AnyShapeStyle(.red) : AnyShapeStyle(.quaternary), in: .capsule)
    }
}

private struct FooterView: View {
    let model: AppModel
    let openSettings: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            status.font(.caption).foregroundStyle(.secondary).lineLimit(1)
            Spacer()
            Button(action: model.refresh) {
                Image(systemName: "arrow.clockwise")
                    .opacity(model.isRefreshing ? 0 : 1)
                    .overlay { if model.isRefreshing { ProgressView().controlSize(.mini) } }
            }
            .help("Refresh")
            .accessibilityLabel("Refresh")
            Button(action: openSettings) { Image(systemName: "gearshape") }
                .help("Settings")
                .accessibilityLabel("Settings")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    @ViewBuilder private var status: some View {
        if let error = model.error {
            Label(error.shortText, systemImage: "exclamationmark.triangle").help(error.explanation)
        } else if !model.skippedRepositories.isEmpty {
            Label("\(model.skippedRepositories.count) repositories skipped", systemImage: "exclamationmark.triangle")
                .help("GitHub does not give access to runs in: \(model.skippedRepositories.joined(separator: ", "))")
        } else if model.saveFailed {
            Label("Cannot save data", systemImage: "exclamationmark.triangle")
        } else if let date = model.snapshot?.fetchedAt {
            TimelineView(.periodic(from: .now, by: 5)) { context in
                Text("Updated \(ShortTime.age(context.date.timeIntervalSince(date))) ago")
            }
        }
    }
}

private struct ErrorStateView: View {
    let error: GitHubError
    let retry: () -> Void
    let openSettings: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(error.shortText, systemImage: "exclamationmark.triangle")
        } description: {
            Text(error.explanation)
        } actions: {
            Button("Try again", action: retry)
            if error == .notSignedIn || error == .unauthorized {
                Button("Open settings", action: openSettings)
            }
        }
    }
}
