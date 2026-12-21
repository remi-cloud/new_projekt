#!/bin/sh
# PreToolUse guard: block .env writes and obvious secrets.
# Reads Claude Code hook JSON on stdin. Exit 0 always; deny via JSON.

set -eu

deny() {
  reason=$1
  printf '%s\n' "$reason" >&2
  python3 -c 'import json,sys; print(json.dumps({"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":sys.argv[1]}}))' "$reason"
  exit 0
}

if ! command -v python3 >/dev/null 2>&1; then
  deny "Secret guard could not run: python3 is required."
fi

INPUT=$(cat)
if [ -z "$INPUT" ]; then
  deny "Secret guard could not read hook input."
fi

PYFILE=$(mktemp)
trap 'rm -f "$PYFILE"' EXIT

cat > "$PYFILE" << 'PY'
import json
import os
import re
import subprocess
import sys

try:
    payload = json.load(sys.stdin)
except Exception:
    print("DENY:Secret guard could not parse hook input.")
    raise SystemExit(0)

tool = str(payload.get("tool_name") or "")
inp = payload.get("tool_input") or {}
if not isinstance(inp, dict):
    inp = {}

SECRET_PATTERNS = [
    (re.compile(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----"), "private key block"),
    (re.compile(r"\bAKIA[0-9A-Z]{16}\b"), "AWS access key"),
    (re.compile(r"\bgh[pousr]_[A-Za-z0-9]{20,}\b"), "GitHub token"),
    (re.compile(r"\bgithub_pat_[A-Za-z0-9_]{20,}\b"), "GitHub PAT"),
    (re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}\b"), "Slack token"),
    (re.compile(r"\bsk-(?:proj-|live-|ant-)?[A-Za-z0-9_-]{20,}\b"), "API secret key"),
    (re.compile(r"\bsk_live_[A-Za-z0-9]{16,}\b"), "Stripe live secret"),
    (re.compile(r"\brk_live_[A-Za-z0-9]{16,}\b"), "Stripe restricted key"),
]

ENV_ASSIGN = re.compile(
    r"(?i)\b(?:api[_-]?key|secret|token|password|private[_-]?key)\b\s*[:=]\s*[\"'][^\"']{12,}[\"']"
)


def basename(path):
    path = (path or "").replace("\\", "/")
    return os.path.basename(path.rstrip("/"))


def is_blocked_env_name(name):
    if name == ".env.example":
        return False
    return name == ".env" or name.startswith(".env.")


def find_secret(text):
    if not text:
        return None
    for pattern, label in SECRET_PATTERNS:
        if pattern.search(text):
            return label
    if ENV_ASSIGN.search(text):
        return "credential assignment"
    return None


def collect_paths_and_text():
    paths = []
    chunks = []
    for key in ("file_path", "notebook_path", "path"):
        value = inp.get(key)
        if isinstance(value, str) and value:
            paths.append(value)
    for key in ("content", "new_string", "new_source", "command"):
        value = inp.get(key)
        if isinstance(value, str) and value:
            chunks.append(value)
    edits = inp.get("edits")
    if isinstance(edits, list):
        for edit in edits:
            if isinstance(edit, dict):
                new_string = edit.get("new_string")
                if isinstance(new_string, str):
                    chunks.append(new_string)
    return paths, "\n".join(chunks)


paths, text = collect_paths_and_text()

for path in paths:
    name = basename(path)
    if is_blocked_env_name(name):
        print(
            "DENY:Writing or modifying %s is blocked. Keep secrets in a local .env file and never commit them."
            % name
        )
        raise SystemExit(0)

if tool in ("Bash", "PowerShell"):
    command = str(inp.get("command") or "")
    mentioned = re.findall(r"(?:^|[\s/\\'\"=])(\.env(?:\.[A-Za-z0-9._-]+)?)", command)
    blocked_names = [name for name in mentioned if is_blocked_env_name(name)]
    write_like = re.search(
        r"(?:^|[\s;|&])(?:cp|mv|install|tee|touch|rm|truncate|git\s+(?:add|commit|mv|rm))\b",
        command,
    )
    redirect = re.search(r">>?\s*[^\s]*\.env(?:\.[A-Za-z0-9._-]+)?\b", command)
    if blocked_names and (write_like or redirect):
        print(
            "DENY:Shell command would write, stage, or commit %s. Do not commit .env files or secrets."
            % blocked_names[0]
        )
        raise SystemExit(0)
    if re.search(r"\bgit\s+commit\b", command):
        try:
            staged = subprocess.check_output(
                ["git", "diff", "--cached", "--name-only"],
                stderr=subprocess.DEVNULL,
                text=True,
            )
        except Exception:
            staged = ""
        for line in staged.splitlines():
            name = basename(line)
            if is_blocked_env_name(name):
                print(
                    "DENY:Refusing git commit while %s is staged. Unstage .env files and secrets first."
                    % name
                )
                raise SystemExit(0)

secret = find_secret(text)
if secret:
    print(
        "DENY:Blocked obvious secret material (%s). Never write API keys, tokens, or private keys into the repo."
        % secret
    )
    raise SystemExit(0)

print("ALLOW")
PY

RESULT=$(printf '%s' "$INPUT" | python3 "$PYFILE")

case "$RESULT" in
  ALLOW) exit 0 ;;
  DENY*)
    deny "${RESULT#DENY:}"
    ;;
  *)
    deny "Secret guard returned an unexpected result."
    ;;
esac
