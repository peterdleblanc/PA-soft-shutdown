#!/usr/bin/env sh
set -eu

mode=${1:---offline}
fail=0
pass() { printf 'PASS  %s\n' "$1"; }
fail_check() { printf 'FAIL  %s\n' "$1" >&2; fail=1; }

for path in AGENTS.md .codex/config.toml HANDOFF.md ROADMAP.md DECISIONS.md; do
  if [ -r "$path" ]; then
    pass "$path is readable"
  else
    fail_check "$path is missing"
  fi
done

if [ "$mode" = "--live" ]; then
  if command -v codex >/dev/null 2>&1; then pass "Codex CLI is installed"; else fail_check "Codex CLI is not on PATH"; fi
  if [ -x /github/toolset-mcp/.venv/bin/python ]; then pass "toolset-mcp Python exists"; else fail_check "toolset-mcp Python is missing"; fi
  if curl --silent --fail --max-time 3 http://127.0.0.1:10002/health >/dev/null; then pass "PCC API responds"; else fail_check "PCC API is unavailable"; fi
  if curl --silent --fail --max-time 3 http://127.0.0.1:5050/ >/dev/null; then pass "ProjectAssessment responds"; else fail_check "ProjectAssessment is unavailable"; fi
elif [ "$mode" = "--project" ]; then
  [ "$fail" -eq 0 ] || exit 1
  if [ -x scripts/test.sh ]; then exec ./scripts/test.sh; fi
  exec sh scripts/test.sh
elif [ "$mode" != "--offline" ]; then
  echo "Usage: scripts/verify-codex-workspace.sh [--offline|--live|--project]" >&2
  exit 2
fi

[ "$fail" -eq 0 ]
