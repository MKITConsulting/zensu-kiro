#!/usr/bin/env bash
# S03 — TDD phase-gate must understand Kiro CLI write payloads.
# Kiro preToolUse stdin: {"session_id","cwd","tool_name","tool_input":{...}}.
# The write tool's canonical name is "write" (aliases fs_write, fsWrite) and the
# edited file arrives as tool_input.path. The gate must apply the same FSM rules
# it applies to Claude Edit/Write/MultiEdit and Codex apply_patch payloads, and
# it must still emit the engine-neutral deny JSON (the kiro-shim translates it).
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$*"; }

command -v node >/dev/null 2>&1 || { echo "node required"; exit 1; }

TMP="$(mktemp -d)"; OUTSIDE="$(mktemp -d)"; BARE="$(env -u TMPDIR mktemp -d)"; trap 'rm -rf "$TMP" "$OUTSIDE" "$BARE"' EXIT
export TDD_STATE_DIR="$TMP/state"
export CLAUDE_PLUGIN_ROOT="$ROOT"
. "$ROOT/tests/structure/lib/gate-env.sh"
unset "${GATE_SCRUB_VARS[@]}"
mkdir -p "$TMP/home" "$TDD_STATE_DIR"
export HOME="$TMP/home"   # isolate ~/.zensu lookups
SID="s03-kiro-gate"
LOG="$ROOT/hooks/lib/zensu-log.sh"
GATE="$ROOT/hooks/pre-edit-tdd-reminder.sh"

# Kiro write payload: tool_input.path carries the target file.
mk_kiro_write() { # $1=session $2=tool_name $3=path
  printf '{"tool_name":"%s","session_id":"%s","cwd":"%s","tool_input":{"command":"create","path":"%s","file_text":"x"}}' "$2" "$1" "$TMP" "$3"
}
mk_claude_edit() { # $1=session $2=file_path
  printf '{"tool_name":"Edit","session_id":"%s","cwd":"%s","tool_input":{"file_path":"%s"}}' "$1" "$TMP" "$2"
}

run_gate() { local out; out="$(printf '%s' "$1" | bash "$GATE" 2>/dev/null)"; case "$out" in *'permissionDecision":"deny"'*) echo DENY ;; *) echo ALLOW ;; esac; }
expect() { if [ "$2" = "$3" ]; then ok "$1 -> $3"; else bad "$1 -> got $3, expected $2"; fi; }

# 0) inactive session: pass-through even for Kiro payloads
expect "inactive session, fs_write prod" ALLOW "$(run_gate "$(mk_kiro_write nosess fs_write src/app.js)")"

bash "$LOG" --tdd-begin --session "$SID" >/dev/null 2>&1
bash "$LOG" --phase RED_WRITE --step s1 --session "$SID" >/dev/null 2>&1
# 1) RED_WRITE: anything goes
expect "RED_WRITE, fs_write prod" ALLOW "$(run_gate "$(mk_kiro_write "$SID" fs_write src/app.js)")"

bash "$LOG" --phase RED_FAIL --step s1 --session "$SID" >/dev/null 2>&1
# 2) RED_FAIL: prod denied for every Kiro alias, test path allowed
expect "RED_FAIL, fs_write prod"  DENY  "$(run_gate "$(mk_kiro_write "$SID" fs_write src/app.js)")"
expect "RED_FAIL, write prod"     DENY  "$(run_gate "$(mk_kiro_write "$SID" write src/app.js)")"
expect "RED_FAIL, fsWrite prod"   DENY  "$(run_gate "$(mk_kiro_write "$SID" fsWrite src/app.js)")"
expect "RED_FAIL, fs_write test"  ALLOW "$(run_gate "$(mk_kiro_write "$SID" fs_write src/app.test.js)")"
# 2b) unrelated Kiro tools must never be gated
expect "RED_FAIL, shell tool"     ALLOW "$(run_gate "$(mk_kiro_write "$SID" shell src/app.js)")"
expect "RED_FAIL, fs_read tool"   ALLOW "$(run_gate "$(mk_kiro_write "$SID" fs_read src/app.js)")"
# 2c) Claude-style Edit still denied (cross-engine regression guard)
expect "RED_FAIL, Edit prod (Claude)" DENY "$(run_gate "$(mk_claude_edit "$SID" src/app.js)")"
# 2d) file CONTENT containing an apply_patch envelope must not inject phantom
#     paths: a legitimate TEST-file write whose body documents a patch touching
#     a production path stays ALLOWED (the envelope scan applies to apply_patch
#     payloads, not to explicit-path write payloads)
ENVELOPE_PAYLOAD="$(printf '{"tool_name":"fs_write","session_id":"%s","cwd":"%s","tool_input":{"command":"create","path":"src/app.test.js","file_text":"fixture: *** Begin Patch\\n*** Update File: src/app.js\\n+x\\n*** End Patch"}}' "$SID" "$TMP")"
expect "RED_FAIL, test write with envelope-looking content" ALLOW "$(run_gate "$ENVELOPE_PAYLOAD")"

bash "$LOG" --phase IMPL --step s1 --session "$SID" >/dev/null 2>&1
# 3) IMPL after RED_FAIL: prod allowed
expect "IMPL, fs_write prod" ALLOW "$(run_gate "$(mk_kiro_write "$SID" fs_write src/app.js)")"

# 4) env bypass
bash "$LOG" --phase RED_FAIL --step s1 --session "$SID" >/dev/null 2>&1
out="$(printf '%s' "$(mk_kiro_write "$SID" fs_write src/app.js)" | ZENSU_TDD_GATE=off bash "$GATE" 2>/dev/null)"
case "$out" in *'permissionDecision":"deny"'*) bad "gate OFF bypass -> DENY" ;; *) ok "gate OFF bypass -> ALLOW" ;; esac

bash "$LOG" --phase GREEN_PASS --step s1 --session "$SID" >/dev/null 2>&1
mkdir -p "$TMP/src"
: > "$TMP/src/app.js"
: > "$OUTSIDE/rewrite.md"
: > "$OUTSIDE/linked.md"
ln "$OUTSIDE/linked.md" "$OUTSIDE/second-link.md" 2>/dev/null
ln -s "$TMP/src/app.js" "$OUTSIDE/into-project.md" 2>/dev/null
ln -s "$TMP/src/new.js" "$OUTSIDE/dangling.md" 2>/dev/null
ln -s "$TMP/src" "$OUTSIDE/project-dir" 2>/dev/null
expect "GREEN_PASS, write new temp file outside project" ALLOW "$(run_gate "$(mk_kiro_write "$SID" write "$OUTSIDE/doc.md")")"
expect "GREEN_PASS, fs_write existing temp file outside project" ALLOW "$(run_gate "$(mk_kiro_write "$SID" fs_write "$OUTSIDE/rewrite.md")")"
NO_TMPDIR="$(printf '%s' "$(mk_kiro_write "$SID" write "$BARE/doc.md")" | env -u TMPDIR bash "$GATE" 2>/dev/null)"
case "$NO_TMPDIR" in *'permissionDecision":"deny"'*) NO_TMPDIR=DENY ;; *) NO_TMPDIR=ALLOW ;; esac
expect "GREEN_PASS, TMPDIR unset, write new mktemp -d file outside project" ALLOW "$NO_TMPDIR"
darwin_root() {
  grep -qF 'execFileSync("getconf", ["DARWIN_USER_TEMP_DIR"]' "$1" \
    && grep -qE 'const tmpRoots = \[[^]]*darwinTmp\(\)' "$1"
}
sed 's/darwinTmp(), //' "$GATE" > "$TMP/gate-without-darwin-root.sh"
sed 's/"DARWIN_USER_TEMP_DIR"/"USER_TEMP_DIR"/' "$GATE" > "$TMP/gate-without-getconf.sh"
if darwin_root "$GATE" && ! darwin_root "$TMP/gate-without-darwin-root.sh" && ! darwin_root "$TMP/gate-without-getconf.sh"; then
  ok "the gate keeps the macOS per-user temp directory (getconf DARWIN_USER_TEMP_DIR) among its temp roots on every platform, and the check fails copies that drop it"
else
  bad "the gate no longer lists the macOS per-user temp directory (getconf DARWIN_USER_TEMP_DIR) among its temp roots, or the check misses a copy that drops it"
fi
expect "GREEN_PASS, write prod in project" DENY "$(run_gate "$(mk_kiro_write "$SID" write src/app.js)")"
expect "GREEN_PASS, write project file under temp by absolute path" DENY "$(run_gate "$(mk_kiro_write "$SID" write "$TMP/src/app.js")")"
symlinked() {
  if [ -L "$OUTSIDE/$1" ]; then
    expect "$2" DENY "$(run_gate "$(mk_kiro_write "$SID" write "$OUTSIDE/$3")")"
  else
    ok "$2 SKIPPED — symlinks unavailable on this platform"
  fi
}
symlinked into-project.md "GREEN_PASS, temp symlink into project" into-project.md
symlinked dangling.md "GREEN_PASS, dangling temp symlink into project" dangling.md
symlinked project-dir "GREEN_PASS, temp directory symlinked into project" project-dir/new.js
symlinked project-dir "GREEN_PASS, dot-dot through a temp symlink into project" project-dir/../app.js
mkdir -p "$OUTSIDE/sub"
expect "GREEN_PASS, dot-dot path inside temp stays gated" DENY "$(run_gate "$(mk_kiro_write "$SID" write "$OUTSIDE/sub/../doc.md")")"
if [ "$(node -e 'process.stdout.write(String(require("fs").statSync(process.argv[1]).nlink))' "$OUTSIDE/second-link.md" 2>/dev/null)" = 2 ]; then
  expect "GREEN_PASS, hard-linked temp file" DENY "$(run_gate "$(mk_kiro_write "$SID" write "$OUTSIDE/second-link.md")")"
else
  ok "GREEN_PASS, hard-linked temp file SKIPPED — hard links unavailable on this platform"
fi
expect "GREEN_PASS, temp file in missing directory" DENY "$(run_gate "$(mk_kiro_write "$SID" write "$OUTSIDE/missing/doc.md")")"

printf 'Result: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
