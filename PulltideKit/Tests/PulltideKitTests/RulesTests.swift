import Foundation
import Testing
@testable import PulltideKit

@Suite struct GroupingTests {
    @Test func pullRequestAppearsOnceInFirstGroup() {
        let both = pr("a", author: "anna", updated: true)
        let sections = PullRequestGrouper.toReview(
            snapshot(direct: [both], requested: [both], reviewed: [both]), AppSettings()
        )
        #expect(sections.map(\.group) == [.requestedFromMe])
        #expect(sections.flatMap(\.pullRequests).count == 1)
    }

    @Test func draftsOfOthersAreNeverVisible() {
        let draft = pr("a", author: "anna", draft: true, updated: true)
        #expect(PullRequestGrouper.toReview(
            snapshot(direct: [draft], requested: [draft], reviewed: [draft]), AppSettings()
        ).isEmpty)
    }

    @Test func reviewedWithoutNewCommitsIsHidden() {
        let sections = PullRequestGrouper.toReview(
            snapshot(reviewed: [pr("a", author: "anna"), pr("b", author: "anna", updated: true)]), AppSettings()
        )
        #expect(sections.flatMap(\.pullRequests).map(\.id) == ["b"])
    }

    @Test func hiddenTeamFiltersOnlyItsOwnRequests() {
        var settings = AppSettings()
        settings.hiddenTeams = ["acme/mobile"]
        let list = [
            pr("mobile", author: "anna", teams: ["acme/mobile", "acme/foreign"]),
            pr("both", author: "anna", teams: ["acme/mobile", "acme/web"]),
            pr("parent", author: "anna", teams: ["acme/everyone"]),
        ]
        let sections = PullRequestGrouper.toReview(
            snapshot(requested: list, teams: ["acme/mobile", "acme/web"]), settings
        )
        #expect(Set(sections.flatMap(\.pullRequests).map(\.id)) == ["both", "parent"])
    }

    @Test func disabledGroupReleasesPullRequestToNextGroup() {
        var settings = AppSettings()
        settings.showRequestedFromMe = false
        let item = pr("a", author: "anna", updated: true)
        let sections = PullRequestGrouper.toReview(
            snapshot(direct: [item], requested: [item], reviewed: [item]), settings
        )
        #expect(sections.map(\.group) == [.updatedSinceReview])
    }

    @Test(arguments: [
        (pr("a", ci: .failed, review: .approved), PullRequestGroup.needsAction),
        (pr("a", merge: .conflicting), .needsAction),
        (pr("a", review: .changesRequested), .needsAction),
        (pr("a", review: .approved), .readyToMerge),
        (pr("a", ci: .none, review: .approved), .readyToMerge),
        (pr("a", ci: .running, review: .approved), .waitingForOthers),
        (pr("a", merge: .blocked, review: .approved), .waitingForOthers),
        (pr("a", merge: .unknown, review: .approved), .waitingForOthers),
        (pr("a"), .waitingForOthers),
        (pr("a", draft: true, ci: .failed), .waitingForOthers),
    ])
    func mine(_ pullRequest: PullRequest, _ expected: PullRequestGroup) {
        #expect(PullRequestGrouper.group(ofMine: pullRequest) == expected)
    }

    @Test func unknownMergeStateKeepsPreviousOnlyForSameCommit() {
        let old = pr("a", merge: .conflicting)
        #expect(pr("a", merge: .unknown).keepingMergeability(from: old).mergeability == .conflicting)
        #expect(pr("a", head: "h2", merge: .unknown).keepingMergeability(from: old).mergeability == .unknown)
    }
}

@Suite struct DashboardTests {
    private func dashboard(_ snapshot: Snapshot, _ settings: AppSettings = .init(), seen: Set<String> = []) -> Dashboard {
        Dashboard(snapshot: snapshot, settings: settings, seen: seen, now: now)
    }

    @Test func badgeCountsReviewsAndNeedsAction() {
        let data = snapshot(
            mine: [pr("1", ci: .failed), pr("2", review: .approved), pr("3")],
            direct: [pr("4", author: "anna"), pr("5", author: "anna")]
        )
        #expect(dashboard(data).badge == 3)
        var settings = AppSettings()
        settings.countReadyToMerge = true
        settings.countToReview = false
        #expect(dashboard(data, settings).badge == 2)
    }

    @Test func attentionPrefersUnseenFailure() {
        let data = snapshot(runs: [run(1, state: .active), run(2, state: .failed)])
        #expect(dashboard(data).attention == .failure)
        #expect(dashboard(data).unseenCount(.actions) == 1)
        #expect(dashboard(data, seen: ["run:2:1"]).attention == .active)
        #expect(dashboard(snapshot()).attention == .none)
    }

    @Test func failedRetryIsUnseenAgain() {
        let data = snapshot(runs: [run(2, attempt: 2, state: .failed)])
        #expect(dashboard(data, seen: ["run:2:1"]).attention == .failure)
    }

    @Test func periodLimitsFinishedRunsButNotActiveOnes() {
        let day: TimeInterval = 25 * 3600
        let data = snapshot(runs: [run(1, state: .active, started: day), run(2, started: day), run(3)])
        #expect(dashboard(data).activeRuns.map(\.runID) == [1])
        #expect(dashboard(data).finishedRuns.map(\.runID) == [3])
    }

    @Test func triggerAndRepositoryFilters() {
        var settings = AppSettings()
        settings.runTriggers = [.manual]
        settings.excludedRepositories = ["acme/api"]
        let data = snapshot(runs: [
            run(1), run(2, trigger: .manual), run(3, repository: "acme/api", trigger: .manual),
        ])
        #expect(dashboard(data, settings).finishedRuns.map(\.runID) == [2])
    }

    @Test func runLinksToPullRequest() {
        let mine = [pr("a", number: 412, branch: "fix", head: "abc")]
        #expect(run(1, pr: 412).linked(to: mine).title == "PR a")
        #expect(run(1, sha: "abc").linked(to: mine).pullRequestNumber == 412)
        #expect(run(1, branch: "fix", trigger: .pullRequest).linked(to: mine).pullRequestNumber == 412)
        #expect(run(1, branch: "fix", trigger: .push).linked(to: mine).pullRequestNumber == nil)
        #expect(run(1, repository: "acme/api", sha: "abc").linked(to: mine).pullRequestNumber == nil)
    }
}

@Suite struct DifferTests {
    private func kinds(_ old: Snapshot?, _ new: Snapshot, _ settings: AppSettings = .init()) -> [NotificationKind] {
        SnapshotDiffer.events(from: old, to: new, settings: settings).map(\.kind)
    }

    @Test func firstLoadAndOtherAccountAreSilent() {
        let new = snapshot(mine: [pr("1", ci: .failed)], direct: [pr("2", author: "anna")])
        #expect(kinds(nil, new).isEmpty)
        #expect(kinds(snapshot(viewer: "other"), new).isEmpty)
    }

    @Test func reportsEachEventOnce() {
        let old = snapshot(
            mine: [pr("1", ci: .running), pr("2"), pr("3")],
            runs: [run(1, trigger: .manual, state: .active), run(2, state: .active)]
        )
        let new = snapshot(
            mine: [pr("1", ci: .failed), pr("2", review: .approved), pr("3", review: .changesRequested)],
            direct: [pr("4", author: "anna")],
            runs: [run(1, trigger: .manual), run(2)]
        )
        #expect(kinds(old, new) == [.reviewRequested, .ciFailed, .approved, .changesRequested, .manualRunFinished])
        #expect(kinds(new, new).isEmpty)
    }

    @Test func teamRequestThatBecomesPersonalIsNotNew() {
        let item = pr("4", author: "anna")
        #expect(kinds(snapshot(requested: [item]), snapshot(direct: [item], requested: [item])).isEmpty)
    }

    @Test func newFailedCommitIsReportedAgain() {
        #expect(kinds(snapshot(mine: [pr("1", ci: .failed)]), snapshot(mine: [pr("1", head: "h2", ci: .failed)])) == [.ciFailed])
    }

    @Test func shortManualRunIsReportedAndOldOneIsNot() {
        let new = snapshot(runs: [run(1, trigger: .manual, updated: 100), run(2, trigger: .manual, updated: 5000)])
        #expect(SnapshotDiffer.events(from: snapshot(), to: new, settings: .init()).map(\.id) == ["run:1:1"])
    }

    @Test func mutedKindIsSilent() {
        var settings = AppSettings()
        settings.mutedNotifications = [.ciFailed]
        #expect(kinds(snapshot(mine: [pr("1")]), snapshot(mine: [pr("1", ci: .failed)]), settings).isEmpty)
    }
}

@Suite struct SettingsAndScheduleTests {
    @Test func missingKeysKeepDefaults() throws {
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"refreshInterval":120}"#.utf8))
        #expect(decoded.refreshInterval == 120)
        #expect(decoded.showRequestedFromTeam && decoded.runTriggers.count == RunTrigger.allCases.count)
    }

    @Test func watchedRepositories() {
        var settings = AppSettings()
        settings.pinnedRepositories = ["a/pinned", "a/1"]
        settings.excludedRepositories = ["a/2"]
        #expect(settings.repositoriesToWatch(recent: ["a/1", "a/2", "a/3"]) == ["a/pinned", "a/1", "a/3"])
        #expect(settings.repositoriesToWatch(recent: (10..<50).map { "a/\($0)" }).count == 22)
    }

    @Test func repositoryNameParsing() {
        #expect(AppSettings.repositoryName(from: " https://github.com/acme/web-app/pull/1 ") == "acme/web-app")
        #expect(AppSettings.repositoryName(from: "acme/web.app") == "acme/web.app")
        #expect(AppSettings.repositoryName(from: "acme") == nil)
        #expect(AppSettings.repositoryName(from: "../user") == nil)
        #expect(AppSettings.repositoryName(from: "a b/c?d") == nil)
    }

    @Test func schedule() {
        var schedule = SyncSchedule()
        #expect(schedule.action(now: now, interval: 60, hasActiveRuns: false) == .full)
        schedule.lastFull = now
        func action(_ after: TimeInterval, active: Bool = false) -> SyncSchedule.Action {
            schedule.action(now: now.addingTimeInterval(after), interval: 60, hasActiveRuns: active)
        }
        #expect(action(20) == .none)
        #expect(action(20, active: true) == .activeRuns)
        #expect(action(60, active: true) == .full)
        schedule.lastActive = now.addingTimeInterval(15)
        #expect(action(20, active: true) == .none)
        schedule.lastError = .offline
        #expect(action(15) == .full)
        schedule.lastError = .rateLimited(until: now.addingTimeInterval(600))
        #expect(action(599) == .none)
        #expect(action(600) == .full)
    }

    @Test func shortTime() {
        #expect([5, 720, 18000, 172_800].map { ShortTime.age($0) } == ["5s", "12m", "5h", "2d"])
        #expect([14, 134, 3900].map { ShortTime.duration($0) } == ["14s", "2m 14s", "1h 05m"])
    }

    @Test func storeRoundTripAndDamagedFile() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SnapshotStore(directory: directory)
        #expect(store.load() == StoredState())
        let state = StoredState(snapshot: snapshot(mine: [pr("1")], runs: [run(1)]), seenFailures: ["x"])
        try store.save(state)
        #expect(store.load() == state)
        try Data("broken".utf8).write(to: directory.appending(path: "state.json"))
        #expect(store.load() == StoredState())
    }
}
