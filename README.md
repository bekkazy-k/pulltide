# Pulltide

A macOS menu bar app for your GitHub pull requests and Actions runs. It only reads data: a click opens the page in the browser.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-dark.png">
  <img alt="Pulltide tabs: To review, My PRs and Actions" src="docs/screenshot-light.png">
</picture>

## What it shows

- **To review**: PRs that wait for you or your team, and PRs with new commits after your review.
- **My PRs**: what needs action, what is ready to merge, what waits for others.
- **Actions**: your active runs with progress, and recent finished runs.
- Notifications about review requests, failed CI, approvals, requested changes and finished manual runs.

Hover over a pull request to copy its link or branch name. Filters, teams, repositories, notifications and the update interval are in Settings.

The number in the menu bar counts PRs that need you. A red dot means a new failure. A blue dot means an active run.

## Requirements

macOS 15 or later, Xcode 26 or later to build, and one of:

- [GitHub CLI](https://cli.github.com) after `gh auth login` (recommended)
- a personal access token with the `repo` and `read:org` scopes, entered in Settings

Only github.com is supported.

## Install

There is no ready-made download yet, so build the app from source.

1. Sign in to GitHub CLI, if you have not done it yet:

   ```bash
   gh auth login
   ```

2. Clone and build:

   ```bash
   git clone https://github.com/bekkazy-k/pulltide.git
   cd pulltide
   xcodebuild -project Pulltide.xcodeproj -scheme Pulltide -configuration Release -derivedDataPath build build
   ```

3. Copy the app to Applications and start it:

   ```bash
   cp -R build/Build/Products/Release/Pulltide.app /Applications/
   open /Applications/Pulltide.app
   ```

4. Allow notifications when macOS asks.

Pulltide has no Dock icon. Look for the two waves in the menu bar. To quit, open Settings → General → Quit Pulltide.

The default signature is ad hoc. If you build often, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and set your team. Then macOS keeps Keychain and notification permissions between builds.

## Problems

| Message | What to do |
|---|---|
| Not signed in | Run `gh auth login`, or add a token in Settings → Account. If `gh` is in an unusual place, set its path there. |
| GitHub refused the token | Sign in again, then press Read token again in Settings → Account. |
| Repositories skipped | The token cannot read Actions there. The organization may require SSO authorization for the token. |
| Rate limit | Wait. Updates continue automatically. A longer update interval helps. |

## Development

`PulltideKit` contains all logic and has no UI. `Pulltide` contains the app.

```bash
swift test --package-path PulltideKit
```

Start the app with `--demo` to see invented data without network. Extra demo options: `--open`, `--tab toReview|myPRs|actions`, `--settings general|toReview|myPRs|actions|notifications|account`, `--light`, `--dark`.

## Privacy

Pulltide talks only to `api.github.com` and loads avatars from GitHub. The GitHub CLI token stays in memory. A token that you enter is stored in Keychain. The last loaded data is stored in `~/Library/Application Support/Pulltide`.

## Known limits

- GitHub has no list of all your runs, so Pulltide asks each repository: up to 20 with a push in the last 30 days, plus the pinned ones.
- A retry of a run that another person started is not visible.
- The last 50 runs per repository are read.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report vulnerabilities as [SECURITY.md](SECURITY.md) describes.

## License

[MIT](LICENSE)

Pulltide is an independent project. It is not affiliated with GitHub.
