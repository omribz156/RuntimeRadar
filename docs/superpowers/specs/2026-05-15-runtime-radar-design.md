# Runtime Radar Design

Date: 2026-05-15

## Intent

Runtime Radar is a small open-source local dev utility for answering one daily question:

> What is running on my machine, where is it, and what does it belong to?

The first product target is a polished macOS menu bar app. The first build target is a CLI/core detector, because it is easier to verify and gives the UI trustworthy data.

## Product Shape

Runtime Radar starts read-only. It discovers local services, groups them into projects/workspaces when it can, and shows clear status:

- `local`: a port/process exists and is listening locally.
- `live`: an HTTP endpoint responds successfully.

Examples:

- `front` on `localhost:4173` can be `live`.
- `postgres` on `localhost:55432` can be `local`.

No start/stop/restart controls in v1. That avoids shell environment problems, accidental process kills, and permission mess. Control-center features can come later after the radar is trusted.

## Build Path

### Stage 1: CLI/Core Detector

Create a detector that can run from the terminal:

```bash
runtime-radar
runtime-radar --json
```

It reports active local services using a stable shared model. The CLI is the verification surface for detection logic before any native UI polish.

### Stage 2: macOS Menu Bar App

Create a macOS menu bar app that consumes the same detector/model. The default popover is grouped by project/workspace. Each row shows the service name, address, and status. Rows can expand to show detail actions:

- Open URL
- Copy URL
- Show process details

The UI should feel like a focused native utility: compact, readable, calm, polished. No dashboard cosplay.

## Shared Service Model

Each detected service should normalize to:

```json
{
  "id": "stable-ish-service-id",
  "project": "navi",
  "name": "front",
  "host": "localhost",
  "port": 4173,
  "url": "http://localhost:4173",
  "kind": "web",
  "status": "live",
  "pid": 12345,
  "processName": "node",
  "command": "vite --host 0.0.0.0",
  "source": ["port-scan", "process", "tmux"],
  "confidence": "inferred"
}
```

`project`, `name`, and `kind` may be inferred first and later user-labeled. The app should not pretend uncertain labels are facts.

## Detection Sources

V1 should combine:

- Listening localhost ports.
- Process metadata for the owning PID.
- HTTP probes for likely web ports.
- Tmux session/window/pane hints when available.
- A small app-managed label store in `~/Library/Application Support/Runtime Radar/`.

The first launch should be useful without configuration. Saved labels improve the grouping over time.

## UI Behavior

Default popover:

- Top summary: count of live/local services.
- Project sections, including `Unassigned` for unknown services.
- Compact rows with `name`, `host:port`, and `live/local`.
- Expandable row details for URL/process/action metadata.

V1 should prioritize recognition over control. A user should open it and immediately know “my front server is on 4173.”

## Error Handling

Detection should degrade gracefully:

- If tmux is unavailable, still show ports and processes.
- If HTTP probe fails, keep the service as `local` if the port is listening.
- If process metadata is unavailable, show host/port with unknown process.
- If labels are missing or stale, put the service under `Unassigned`.

Errors should not break the whole scan. Partial truth is useful if clearly marked.

## Testing

Core tests should cover:

- Parsing listening-port command output.
- Mapping ports to process metadata.
- HTTP status classification: `local` vs `live`.
- Tmux hint parsing.
- Label-store merge behavior.
- JSON output schema stability.

Manual verification should include running known dev servers, such as a frontend on `localhost:4173`, and confirming the CLI and UI agree.

## Out Of Scope For V1

- Starting services.
- Stopping or killing services.
- Restart buttons.
- Remote servers.
- Team sync.
- Repo config files as the primary source of truth.
- Complex health-check configuration.

## Open Source Notes

The project should be easy for other local-dev users to understand:

- Clear README with screenshots/gifs once UI exists.
- CLI examples before UI packaging is stable.
- Privacy-first posture: local-only discovery, no telemetry by default.
- Small architecture docs explaining detector core, label store, and macOS shell.
