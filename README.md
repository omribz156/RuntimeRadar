# PBJ / Runtime Radar

Runtime Radar is a local discovery utility for your machine.

It reports local listening services and classifies them as either:

- `live` — HTTP responders that reply successfully.
- `local` — listening services that are not confirmed as HTTP responders.

## Current status

- Implemented: Swift CLI + shared detector core.
- Implemented: SwiftPM macOS menu bar app shell using the same core model.
- Scope (v1): read-only detector, no start/stop/restart controls.

## Detection behavior

- Detects listening local TCP ports via `lsof` (`-iTCP -sTCP:LISTEN`).
- Probes likely HTTP endpoints to mark responders as `live`.
- Keeps non-HTTP listeners as `local`.
- De-duplicates exact duplicate listening observations before rendering output.
- Enriches services with tmux session/window metadata when the port process
  belongs to a tmux pane.

## Output

- Table (default): tab-separated columns (`PROJECT`, `NAME`, `ADDRESS`, `STATUS`, `KIND`).
- JSON: machine-readable, stable shape including `id`, `project`, `name`, `host`, `port`,
  `url`, `kind`, `status`, `pid`, `processName`, `command`, `source`, and `confidence`.

## CLI usage

```bash
swift run runtime-radar
swift run runtime-radar --json
```

Unknown arguments fail with usage output.

## Menu bar app

Build and launch the bundled macOS app:

```bash
./script/build_and_run.sh
```

Verify that the app launches:

```bash
./script/build_and_run.sh --verify
```

The script stages a local app bundle at `dist/Runtime Radar.app`. The bundle is
ignored by git.

Expand a service row to edit its display name and project. Labels are saved to
`~/Library/Application Support/Runtime Radar/labels.json` and used on the next
refresh.

When a service process belongs to tmux, the row shows the tmux session and
whether the session is attached or detached.

## Status meanings

- `local`: listening observed, not confirmed live HTTP.
- `live`: HTTP probe returned a successful response class (200-499).

## Notes

- Process lifecycle controls are intentionally out of scope in v1.
- HTTP probe cancellation is propagated as cancellation (not downgraded to `local`).
