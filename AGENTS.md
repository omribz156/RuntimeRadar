# Runtime Radar Agent Notes

Work style:
- keep changes small and repo-shaped
- discuss product structure before expensive rewrites
- prefer direct verification over optimistic summaries
- do not commit unless explicitly asked
- do not move the repo folder unless explicitly asked

Project shape:
- SwiftPM package
- macOS menu bar app target: `RuntimeRadarMenu`
- CLI target: `runtime-radar`
- shared detector/model code: `Sources/RuntimeRadarCore`
- public app name: `Runtime Radar`

Important commands:

```bash
swift test
RUNTIME_RADAR_TEST_PORT=auto ./script/live_port_hold_test.sh
./script/build_and_run.sh --install
./script/package_release.sh
./script/check_repo_ready.sh
```

Release notes:
- release zip is `dist/RuntimeRadar.zip`
- installed app path is `~/Applications/Runtime Radar.app`
- app bundle id is `dev.runtimeradar.RuntimeRadar`
- public install script currently assumes GitHub repo `omribz156/RuntimeRadar`

Runtime data:
- labels: `~/Library/Application Support/Runtime Radar/labels.json`
- project order: `~/Library/Application Support/Runtime Radar/project-order.json`
- hidden projects: `~/Library/Application Support/Runtime Radar/hidden-projects.json`

Git hygiene:
- `.build/`, `dist/`, local derived data, and `.superpowers/` stay ignored
- do not commit local Application Support data
- before public push, run the repo-ready script and inspect `git status --short`
