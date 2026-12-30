import PulltideKit
import SwiftUI

extension DashboardTab {
    var title: LocalizedStringKey {
        switch self {
        case .toReview: "To review"
        case .myPRs: "My PRs"
        case .actions: "Actions"
        }
    }

    var symbol: String {
        switch self {
        case .toReview: "bubble.left"
        case .myPRs: "arrow.triangle.branch"
        case .actions: "play"
        }
    }
}

extension PullRequestGroup {
    var title: LocalizedStringKey {
        switch self {
        case .requestedFromMe: "Requested from me"
        case .requestedFromTeam: "Requested from my team"
        case .updatedSinceReview: "Updated since my review"
        case .needsAction: "Needs action"
        case .readyToMerge: "Ready to merge"
        case .waitingForOthers: "Waiting for others"
        }
    }
}

extension GitHubError {
    var shortText: String {
        switch self {
        case .notSignedIn: String(localized: "Not signed in")
        case .unauthorized: String(localized: "GitHub refused the token")
        case .rateLimited(let date): String(localized: "Rate limit until \(date.formatted(date: .omitted, time: .shortened))")
        case .offline: String(localized: "No connection")
        case .http(let status, _): String(localized: "GitHub error \(status)")
        case .invalidResponse: String(localized: "Unexpected GitHub response")
        }
    }

    var explanation: String {
        switch self {
        case .notSignedIn: String(localized: "Run gh auth login in Terminal, or add a token in Settings.")
        case .unauthorized: String(localized: "Sign in again with gh auth login, or replace the token in Settings.")
        case .rateLimited: String(localized: "Updates continue automatically after this time.")
        case .offline: String(localized: "Pulltide tries again automatically.")
        case .http(_, let message): message ?? String(localized: "Pulltide tries again automatically.")
        case .invalidResponse(let details): details
        }
    }
}

/// Status is readable by shape and by color.
struct CIStatusIcon: View {
    let status: CIStatus

    var body: some View {
        Group {
            switch status {
            case .passed: Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .green)
            case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(.white, .red)
            case .running: RunningIcon(color: .orange)
            case .none: Image(systemName: "circle.fill").imageScale(.small).foregroundStyle(.tertiary)
            }
        }
        .font(.system(size: 16))
        .frame(width: 20, height: 20)
        .help(text)
        .accessibilityLabel(text)
    }

    private var text: Text {
        switch status {
        case .passed: Text("CI passed")
        case .failed: Text("CI failed")
        case .running: Text("CI is running")
        case .none: Text("No checks")
        }
    }
}

/// An open ring. It does not move, so it does not distract.
struct RunningIcon: View {
    let color: Color
    var fraction = 0.75

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.25), lineWidth: 2.5)
            Circle().trim(from: 0, to: fraction)
                .stroke(color, style: .init(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 13, height: 13)
    }
}

struct SectionHeader: View {
    let title: LocalizedStringKey
    let count: Int

    var body: some View {
        HStack(spacing: 5) {
            Text(title).fontWeight(.semibold)
            Text(count, format: .number).foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Shared look and click behavior of PR and run rows.
struct RowStyle: ViewModifier {
    let isHovered: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(isHovered ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 7))
            .contentShape(.rect)
            .onTapGesture(perform: action)
            .padding(.horizontal, 6)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
    }
}
