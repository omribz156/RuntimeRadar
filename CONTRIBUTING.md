# Contributing

Thanks for taking a look at Runtime Radar.

The project is intentionally small: detector truth first, polished menu surface
second, process controls later.

## Local Setup

```bash
swift test
./script/build_and_run.sh
RUNTIME_RADAR_TEST_PORT=auto ./script/live_port_hold_test.sh
```

## Pull Requests

- Keep changes scoped.
- Add or update tests for detector behavior.
- Keep UI wording compact; this is a menu bar utility, not a dashboard.
- Avoid adding network calls or telemetry.
- Document new runtime sources in `docs/architecture.md`.

## Design Principles

- Read-only by default.
- Local-first by default.
- Prefer clear labels over clever labels.
- Hide noise without deleting truth.
- Make uncertain inference visible rather than pretending it is fact.
