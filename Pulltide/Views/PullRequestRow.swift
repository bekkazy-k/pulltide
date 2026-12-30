import AppKit
import PulltideKit
import SwiftUI

struct PullRequestList: View {
    let sections: [PullRequestSection]
    let showsAuthor: Bool
    let model: AppModel
    let open: (URL) -> Void

    var body: some View {
        ForEach(sections) { section in
            SectionHeader(title: section.group.title, count: section.pullRequests.count)
            ForEach(section.pullRequests) { pullRequest in
                PullRequestRow(
                    pullRequest: pullRequest,
                    showsAuthor: showsAuthor,
                    highlightAfterDays: showsAuthor ? model.settings.highlightAfterDays : nil,
                    open: { open(pullRequest.url) }
                )
            }
        }
    }
}

/// The same row for my PRs and for PRs of others. Only the author is optional.
struct PullRequestRow: View {
    let pullRequest: PullRequest
    let showsAuthor: Bool
    let highlightAfterDays: Int?
    let open: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            CIStatusIcon(status: pullRequest.ci)
            VStack(alignment: .leading, spacing: 2) {
                Text(pullRequest.title).lineLimit(1).help(pullRequest.title)
                details
            }
            Spacer(minLength: 4)
            HStack(spacing: 8) {
                if isHovered {
                    CopyButton(symbol: "link", help: "Copy link", value: pullRequest.url.absoluteString)
                    CopyButton(symbol: "arrow.triangle.branch", help: "Copy branch name", value: pullRequest.branch)
                }
                badges
            }
            .transition(.opacity)
        }
        .opacity(pullRequest.isDraft ? 0.6 : 1)
        .modifier(RowStyle(isHovered: isHovered, action: open))
        .onHover { hovering in withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering } }
        .contextMenu {
            Button("Open in browser", action: open)
            Divider()
            Button("Copy link") { copyToPasteboard(pullRequest.url.absoluteString) }
            Button("Copy branch name") { copyToPasteboard(pullRequest.branch) }
        }
        .accessibilityAction(named: "Copy link") { copyToPasteboard(pullRequest.url.absoluteString) }
        .accessibilityAction(named: "Copy branch name") { copyToPasteboard(pullRequest.branch) }
    }

    private var details: some View {
        HStack(spacing: 4) {
            if showsAuthor {
                AvatarView(url: pullRequest.avatarURL)
                Text(pullRequest.author).truncationMode(.tail)
                Text(verbatim: "·")
            }
            Text(verbatim: "\(pullRequest.repositoryName) #\(pullRequest.number)")
                .truncationMode(.middle)
                .help(pullRequest.repository)
            Text(verbatim: "·")
            Text(ShortTime.age(Date().timeIntervalSince(pullRequest.createdAt)))
                .foregroundStyle(isOld ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                .fontWeight(isOld ? .semibold : .regular)
                .help("Opened \(pullRequest.createdAt.formatted(date: .abbreviated, time: .shortened))")
                .fixedSize()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private var isOld: Bool {
        guard let days = highlightAfterDays, days > 0 else { return false }
        return Date().timeIntervalSince(pullRequest.createdAt) > Double(days) * 86400
    }

    @ViewBuilder private var badges: some View {
        if pullRequest.isDraft {
            Text("Draft")
                .font(.caption)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.quaternary, in: .capsule)
                .fixedSize()
        }
        if pullRequest.mergeability == .conflicting {
            badge("exclamationmark.triangle", .red, "Merge conflict")
        }
        if pullRequest.unresolvedThreads > 0 {
            HStack(spacing: 3) {
                Image(systemName: "bubble.left")
                Text(pullRequest.unresolvedThreads, format: .number).monospacedDigit()
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize()
            .help("Unresolved conversations")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(pullRequest.unresolvedThreads) unresolved conversations")
        }
        switch pullRequest.review {
        case .approved: badge("checkmark.seal", .green, "Approved")
        case .changesRequested: badge("pencil.line", .orange, "Changes requested")
        case .pending: EmptyView()
        }
    }

    private func badge(_ symbol: String, _ color: Color, _ text: LocalizedStringKey) -> some View {
        Image(systemName: symbol).foregroundStyle(color).help(text).accessibilityLabel(text)
    }
}

private struct AvatarView: View {
    let url: URL?

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable()
        } placeholder: {
            Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.tertiary)
        }
        .frame(width: 14, height: 14)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

private struct CopyButton: View {
    let symbol: String
    let help: LocalizedStringKey
    let value: String

    @State private var copies = 0
    @State private var isCopied = false

    var body: some View {
        Button {
            copyToPasteboard(value)
            copies += 1
        } label: {
            Image(systemName: isCopied ? "checkmark" : symbol)
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isCopied ? AnyShapeStyle(.green) : AnyShapeStyle(.primary))
                .frame(width: 22, height: 20)
                .background(.quaternary, in: .rect(cornerRadius: 5))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .task(id: copies) {
            guard copies > 0 else { return }
            isCopied = true
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { isCopied = false }
        }
    }
}

func copyToPasteboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}
