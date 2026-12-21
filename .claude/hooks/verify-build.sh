#!/bin/sh
# Stop hook: run frontend lint + build when frontend files changed.
# Exit 0 to allow stop. On failure, print Stop decision JSON and still exit 0.

set -eu

ROOT=${CLAUDE_PROJECT_DIR:-}
if [ -z "$ROOT" ]; then
  ROOT=$(pwd)
fi

INPUT=$(cat || true)

STOP_ACTIVE=$(printf '%s' "$INPUT" | python3 -c '
import json, sys
raw = sys.stdin.read().strip()
if not raw:
    print("false")
    raise SystemExit(0)
try:
    payload = json.loads(raw)
except Exception:
    print("false")
    raise SystemExit(0)
print("true" if payload.get("stop_hook_active") else "false")
' 2>/dev/null || printf 'false\n')

if [ "$STOP_ACTIVE" = "true" ]; then
  exit 0
fi

block() {
  reason=$1
  printf '%s\n' "$reason" >&2
  python3 -c 'import json,sys; print(json.dumps({"decision":"block","reason":sys.argv[1]}))' "$reason"
  exit 0
}

if [ ! -d "$ROOT/frontend" ]; then
  exit 0
fi

if [ ! -d "$ROOT/frontend/node_modules" ]; then
  printf '%s\n' "verify-build: frontend/node_modules missing; skip lint/build." >&2
  exit 0
fi

CHANGED=0
if command -v git >/dev/null 2>&1 && git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  FILES=$(git -C "$ROOT" status --porcelain -- frontend || true)
  if [ -n "$FILES" ]; then
    CHANGED=1
  fi
else
  CHANGED=1
fi

if [ "$CHANGED" -eq 0 ]; then
  exit 0
fi

cd "$ROOT/frontend"

if ! npm run lint >&2; then
  block "Frontend lint failed. Fix npm run lint in frontend/ before finishing."
fi

if ! npm run build >&2; then
  block "Frontend build failed. Fix npm run build in frontend/ before finishing."
fi

exit 0
