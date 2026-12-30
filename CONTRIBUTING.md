# Contributing

Bug reports, ideas and pull requests are welcome.

## Before you start

Open an issue first for a new feature or a large change. Small fixes can go straight to a pull request.

Pulltide only reads data from GitHub. Pull requests that add actions such as merge, approve or re-run do not fit the project now.

## Work on the code

1. Fork and clone the repository.
2. Open `Pulltide.xcodeproj` in Xcode, or build from the command line as the README shows.
3. Start the app with `--demo` to work on the interface without a GitHub account. In Xcode, turn on this argument in the scheme.
4. Put logic in `PulltideKit` and cover it with tests. Keep `Pulltide` for the interface.
5. Run `swift test --package-path PulltideKit`.

Please do not add third-party dependencies without a discussion.

## Before you send a pull request

- The tests pass and the build has no new warnings.
- Status is readable without color: use a shape or text too.
- Changed views look right in light and dark mode.
- Test data and screenshots contain no real repositories, names or tokens.

## Report a bug

Include the macOS version, the Pulltide version or commit, what you expected and what happened. Never paste a token. Do not attach `state.json`: it contains names of your private repositories and pull requests.
