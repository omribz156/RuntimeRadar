#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "== whitespace =="
git diff --check

echo "== tests =="
swift test

echo "== live port smoke =="
RUNTIME_RADAR_TEST_PORT=auto ./script/live_port_hold_test.sh

echo "== package =="
./script/package_release.sh

echo "== release artifacts =="
test -f dist/RuntimeRadar.zip
test -f dist/RuntimeRadar-0.1.0.zip
test -f dist/RuntimeRadar-0.1.0.sha256
test ! -d "dist/Runtime Radar.app"

echo "== installed app =="
RUNTIME_RADAR_ZIP_URL="file://$ROOT_DIR/dist/RuntimeRadar.zip" ./script/install.sh
sleep 1
test "$(pgrep -x RuntimeRadarMenu | wc -l | tr -d ' ')" = "1"
codesign --verify --deep --strict --verbose=2 "$HOME/Applications/Runtime Radar.app"

echo "== secret scan =="
if rg -n --hidden --glob '!.git/**' --glob '!.build/**' --glob '!dist/**' \
  --glob '!script/check_repo_ready.sh' \
  'sk-[A-Za-z0-9_-]{20,}|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|AWS_SECRET_ACCESS_KEY|GITHUB_TOKEN|OPENAI_API_KEY|ANTHROPIC_API_KEY' .; then
  echo "Potential secret found." >&2
  exit 1
fi

echo "== git status =="
git status --short

echo "Repo ready checks passed."
