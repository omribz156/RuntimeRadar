# Runtime Radar

> Local ports, tmux sessions, and dev workers in your menu bar.

![Latest release](https://img.shields.io/github/v/release/omribz156/RuntimeRadar?style=flat-square)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue?style=flat-square)
![Swift](https://img.shields.io/badge/Swift-5.10-orange?style=flat-square)
![CI](https://img.shields.io/github/actions/workflow/status/omribz156/RuntimeRadar/ci.yml?branch=main&style=flat-square)
![License: MIT](https://img.shields.io/badge/License-MIT-green?style=flat-square)

Tiny macOS menu bar app for answering the daily local-dev question:

> What is running on this machine, where is it, and what does it belong to?

Runtime Radar discovers local listening ports, probes likely web endpoints,
connects ports to tmux panes when possible, groups services by project, and
keeps expected services visible when they go offline.

<img src="assets/screenshot.png" alt="Runtime Radar menu popover showing grouped local ports and tmux sessions" width="342" />

## Why

- Stop guessing which local server owns port `3000`, `4173`, or `8080`.
- See project runtimes first, with noisy macOS/system listeners tucked away.
- Catch expected services that quietly stopped listening.
- Understand tmux-backed workers without attaching to every session.
- Release old expected ports manually when you are done with them.

## Install

### Requirements

- macOS 13+
- `lsof`
- `tmux` for tmux enrichment

### GitHub Releases

Download: <https://github.com/omribz156/RuntimeRadar/releases>

### One-line installer

```bash
curl -fsSL https://raw.githubusercontent.com/omribz156/RuntimeRadar/main/script/install.sh | bash
```

The installer downloads the latest release zip, installs `Runtime Radar.app`
into `~/Applications`, registers it with macOS Launch Services, and opens the
menu bar app.

Runtime Radar is currently ad-hoc signed, not notarized. macOS may show a first
run warning until Developer ID signing and notarization are added.

## First Run

- Open `Runtime Radar` from Spotlight, Raycast, Finder, or the installer.
- Click the menu bar icon.
- Expand a port row to label it with a friendly name and project.
- Offline labeled ports stay visible until you click `Release`.

## Features

- Project-first menu bar view with nested `Ports` and `tmux` sections.
- `live`, `local`, and `offline` status for local services.
- HTTP probing for loopback web endpoints.
- tmux pane/session enrichment for matching ports.
- Codex, Claude, Gemini, and similar tmux worker detection.
- Attached/detached tmux state.
- Git project grouping and dirty-state summaries.
- Dev, All, and System filters to keep OS/tool noise out of the way.
- Manual project reorder and hide controls.
- Local labels for important ports, including expected offline services.
- Background refresh while the popover is closed.
- CLI output for table, JSON, and project-first snapshots.

## CLI

```bash
swift run runtime-radar
swift run runtime-radar --json
swift run runtime-radar --snapshot
```

The default table output is meant for humans. `--json` and `--snapshot` are
stable enough for local scripts and tests.

## Local Data

Labels are stored in:

```text
~/Library/Application Support/Runtime Radar/labels.json
```

Project order is stored in:

```text
~/Library/Application Support/Runtime Radar/project-order.json
```

Hidden projects are stored in:

```text
~/Library/Application Support/Runtime Radar/hidden-projects.json
```

## Privacy Note

Runtime Radar is local-first and read-only.

- It scans local listening TCP ports with `lsof`.
- It probes loopback HTTP endpoints.
- It reads tmux pane metadata when tmux is available.
- It reads git roots only for paths already reported by tmux/process metadata.
- It stores labels locally in your Application Support folder.

It does not send telemetry, phone home, or store API keys.

## Docs

- Architecture: [docs/architecture.md](docs/architecture.md)
- Testing: [docs/testing.md](docs/testing.md)
- Release packaging: [docs/release.md](docs/release.md)
- Development: [docs/development.md](docs/development.md)
- Changelog: [CHANGELOG.md](CHANGELOG.md)

## Build From Source

Requires macOS 13+ and Swift 5.10+.

```bash
./script/build_and_run.sh
```

Install into `~/Applications`:

```bash
./script/build_and_run.sh --install
```

Package a release zip:

```bash
./script/package_release.sh
```

Run checks:

```bash
swift test
RUNTIME_RADAR_TEST_PORT=auto ./script/live_port_hold_test.sh
./script/check_repo_ready.sh
```

## Credits

Inspired by the quiet usefulness of small macOS menu bar tools like
[CodexBar](https://github.com/steipete/CodexBar).

## License

MIT. See [LICENSE](LICENSE).
