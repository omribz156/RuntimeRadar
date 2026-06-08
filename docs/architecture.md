# Architecture

Runtime Radar has one shared detector core and two presentation surfaces:

- `RuntimeRadarCore`: port scanning, probing, tmux inspection, labels, project
  grouping, and snapshot building.
- `runtime-radar`: CLI renderer for table, JSON, and snapshot output.
- `RuntimeRadarMenu`: macOS menu bar app using the same snapshot model.

## Detector Flow

1. Scan local listening TCP ports with `lsof`.
2. Read process metadata for each owning PID.
3. Inspect tmux panes when tmux is available.
4. Attach tmux metadata to ports by direct pane PID or process ancestry.
5. Infer project identity from tmux/process paths and git roots.
6. Probe likely HTTP loopback endpoints.
7. Merge local labels and add offline expected services.
8. Build a project-first snapshot:
   - project services
   - project tmux workers
   - git state
   - tools
   - system noise

If tmux is unavailable, Runtime Radar still reports ports.

## Model Boundaries

`Service` represents an observed or expected port.

`RuntimeWorker` represents an agent-style tmux pane/session, such as Codex,
Claude, or Gemini.

`RuntimeSnapshot` groups services and workers into a menu-friendly structure.

The menu should not duplicate detector logic. If a view needs better data, add
it to the core model first.

## Labels

Labels are local user preferences stored in:

```text
~/Library/Application Support/Runtime Radar/labels.json
```

A label can keep a service visible as `offline` when its port disappears.

Project order is another local preference stored in:

```text
~/Library/Application Support/Runtime Radar/project-order.json
```

Hidden projects are stored in:

```text
~/Library/Application Support/Runtime Radar/hidden-projects.json
```

The detector snapshot stays source-ordered and factual. The menu applies project
ordering and hiding as presentation preferences.

## Privacy

Runtime Radar reads local runtime metadata only:

- `lsof` output
- process metadata
- tmux pane metadata
- git roots for known paths
- local labels

It does not send telemetry or perform remote network requests.
