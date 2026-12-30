import PulltideKit
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general, toReview, myPRs, actions, notifications, account

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .general: "General"
        case .toReview: "To review"
        case .myPRs: "My PRs"
        case .actions: "Actions"
        case .notifications: "Notifications"
        case .account: "Account"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .toReview: "bubble.left"
        case .myPRs: "arrow.triangle.branch"
        case .actions: "play"
        case .notifications: "bell"
        case .account: "person.crop.circle"
        }
    }
}

struct SettingsView: View {
    @Bindable var model: AppModel
    @Bindable var navigation: SettingsNavigation

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: Binding(
                get: { navigation.section }, set: { navigation.section = $0 ?? navigation.section }
            )) { section in
                Label(section.title, systemImage: section.symbol).tag(section)
            }
            .navigationSplitViewColumnWidth(180)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Form {
                switch navigation.section {
                case .general: GeneralSettings(settings: $model.settings)
                case .toReview: ToReviewSettings(settings: $model.settings, teams: model.snapshot?.teams ?? [])
                case .myPRs: MyPRsSettings(settings: $model.settings)
                case .actions: ActionsSettings(model: model)
                case .notifications: NotificationSettings(settings: $model.settings)
                case .account: AccountSettings(model: model)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(navigation.section.title)
        }
        .frame(minWidth: 620, minHeight: 420)
    }
}

private struct GeneralSettings: View {
    @Binding var settings: AppSettings

    var body: some View {
        Picker("Update every", selection: $settings.refreshInterval) {
            Text("30 seconds").tag(30)
            Text("1 minute").tag(60)
            Text("2 minutes").tag(120)
            Text("5 minutes").tag(300)
        }
        Section {
            Toggle("PRs to review", isOn: $settings.countToReview)
            Toggle("My PRs that need action", isOn: $settings.countNeedsAction)
            Toggle("My PRs ready to merge", isOn: $settings.countReadyToMerge)
        } header: {
            Text("Number in the menu bar")
        } footer: {
            Text("The number is the sum of the selected groups.")
        }
        Section {
            Button("Quit Pulltide") { NSApp.terminate(nil) }
        }
    }
}

private struct ToReviewSettings: View {
    @Binding var settings: AppSettings
    let teams: [String]

    var body: some View {
        Section("Show") {
            Toggle("Requested from me", isOn: $settings.showRequestedFromMe)
            Toggle("Requested from my team", isOn: $settings.showRequestedFromTeam)
            Toggle("Updated since my review", isOn: $settings.showUpdatedSinceReview)
        }
        Section("Teams") {
            if teams.isEmpty {
                Text("No teams found").foregroundStyle(.secondary)
            }
            ForEach(teams, id: \.self) { team in
                Toggle(team, isOn: Binding(
                    get: { !settings.hiddenTeams.contains(team) },
                    set: { isOn in
                        if isOn { settings.hiddenTeams.remove(team) } else { settings.hiddenTeams.insert(team) }
                    }
                ))
                .toggleStyle(.checkbox)
            }
        }
        .disabled(!settings.showRequestedFromTeam)
        Section {
            Stepper(value: $settings.highlightAfterDays, in: 0...30) {
                LabeledContent("Highlight PRs older than") {
                    if settings.highlightAfterDays == 0 {
                        Text("Off")
                    } else {
                        Text("\(settings.highlightAfterDays) days")
                    }
                }
            }
        }
    }
}

private struct MyPRsSettings: View {
    @Binding var settings: AppSettings

    var body: some View {
        Toggle("Show my drafts", isOn: $settings.showMyDrafts)
    }
}

private struct ActionsSettings: View {
    @Bindable var model: AppModel

    var body: some View {
        Section("Show runs started by") {
            trigger("Manual start", .manual)
            trigger("Pull request", .pullRequest)
            trigger("Push", .push)
            trigger("Other events", .other)
        }
        Section {
            Picker("Show finished runs for", selection: $model.settings.runPeriodHours) {
                Text("6 hours").tag(6)
                Text("12 hours").tag(12)
                Text("24 hours").tag(24)
                Text("48 hours").tag(48)
            }
        }
        RepositoryList(
            title: "Always watch", footer: "Repositories with a push in the last 30 days are watched automatically, up to 20.",
            repositories: $model.settings.pinnedRepositories, suggestions: suggestions, changed: model.refresh
        )
        RepositoryList(
            title: "Never watch", footer: nil,
            repositories: $model.settings.excludedRepositories, suggestions: suggestions, changed: model.refresh
        )
    }

    private var suggestions: [String] {
        let used = Set(model.settings.pinnedRepositories + model.settings.excludedRepositories)
        return (model.snapshot?.repositories ?? []).filter { !used.contains($0) }
    }

    private func trigger(_ title: LocalizedStringKey, _ trigger: RunTrigger) -> some View {
        Toggle(title, isOn: Binding(
            get: { model.settings.runTriggers.contains(trigger) },
            set: { isOn in
                if isOn { model.settings.runTriggers.insert(trigger) } else { model.settings.runTriggers.remove(trigger) }
            }
        ))
    }
}

private struct RepositoryList: View {
    let title: LocalizedStringKey
    let footer: LocalizedStringKey?
    @Binding var repositories: [String]
    let suggestions: [String]
    let changed: () -> Void

    @State private var text = ""

    var body: some View {
        Section {
            ForEach(repositories, id: \.self) { repository in
                HStack {
                    Text(repository)
                    Spacer()
                    Button {
                        repositories.removeAll { $0 == repository }
                        changed()
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(repository)")
                }
            }
            HStack {
                TextField("Repository", text: $text, prompt: Text(verbatim: "owner/name"))
                    .labelsHidden()
                    .onSubmit(addText)
                Button("Add", action: addText).disabled(AppSettings.repositoryName(from: text) == nil)
                Menu("Recent") {
                    ForEach(suggestions, id: \.self) { repository in Button(repository) { add(repository) } }
                }
                .fixedSize()
                .disabled(suggestions.isEmpty)
            }
        } header: {
            Text(title)
        } footer: {
            if let footer { Text(footer) }
        }
    }

    private func addText() {
        guard let name = AppSettings.repositoryName(from: text) else { return }
        add(name)
        text = ""
    }

    private func add(_ name: String) {
        guard !repositories.contains(name) else { return }
        repositories.append(name)
        changed()
    }
}

private struct NotificationSettings: View {
    @Binding var settings: AppSettings

    var body: some View {
        Section {
            ForEach(NotificationKind.allCases, id: \.self) { kind in
                Toggle(title(kind), isOn: Binding(
                    get: { !settings.mutedNotifications.contains(kind) },
                    set: { isOn in
                        if isOn { settings.mutedNotifications.remove(kind) } else { settings.mutedNotifications.insert(kind) }
                    }
                ))
            }
        } header: {
            Text("Notify me about")
        } footer: {
            Text("macOS must also allow notifications from Pulltide.")
        }
        Button("Open macOS notification settings") {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
        }
    }

    private func title(_ kind: NotificationKind) -> LocalizedStringKey {
        switch kind {
        case .reviewRequested: "New review request"
        case .ciFailed: "CI failed in my PR"
        case .approved: "My PR approved"
        case .changesRequested: "Changes requested in my PR"
        case .manualRunFinished: "Manual run finished"
        }
    }
}

private struct AccountSettings: View {
    @Bindable var model: AppModel

    @State private var token = ""
    @State private var message: LocalizedStringKey?

    var body: some View {
        Section {
            LabeledContent("GitHub account") { Text(account) }
            LabeledContent("Token source") {
                switch model.tokenOrigin {
                case .gitHubCLI: Text("GitHub CLI")
                case .keychain: Text("Keychain")
                case nil: Text("None")
                }
            }
        }
        Section {
            TextField("Path to gh", text: $model.settings.ghPath, prompt: Text(verbatim: model.gh.executablePath() ?? "/opt/homebrew/bin/gh"))
            Button("Read token again", action: model.reloadToken)
        } header: {
            Text("GitHub CLI")
        } footer: {
            Text("Pulltide uses the account of gh auth login. An empty path means automatic search.")
        }
        Section {
            SecureField("Token", text: $token)
            HStack {
                Button("Save") {
                    let isSaved = model.keychain.save(token)
                    message = isSaved ? "Saved in Keychain." : "Keychain refused the token."
                    if isSaved {
                        token = ""
                        model.reloadToken()
                    }
                }
                .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("Delete saved token") {
                    message = model.keychain.delete() ? "Deleted." : "Keychain refused the change."
                    model.reloadToken()
                }
                if let message { Text(message).foregroundStyle(.secondary) }
            }
        } header: {
            Text("Personal access token")
        } footer: {
            Text("Used only when GitHub CLI gives no token. Scopes: repo, read:org.")
        }
    }

    private var account: String {
        if model.error == .notSignedIn || model.error == .unauthorized { return String(localized: "Not signed in") }
        return model.snapshot?.viewer ?? "–"
    }
}
