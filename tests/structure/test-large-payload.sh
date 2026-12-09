#!/usr/bin/env bash
# F02 — large payloads must not bypass the gates. Passing the whole hook
# payload to node through an environment variable hits execve limits
# (E2BIG: ~128 KiB per string on Linux, ~1 MiB total on macOS); node then
# never runs, extraction returns empty, and the hook exits 0 — i.e. a big
# `write` (large file_text) or a big MCP argument silently disarms the TDD
# phase-gate and the MCP write-gate. Payloads must reach node via stdin
# (the witness already does this). These cases use a ~3 MiB payload to
# exceed both platforms' limits.
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/tests/structure/lib/gate-env.sh"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$*"; }

command -v node >/dev/null 2>&1 || { echo "node required"; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
export TDD_STATE_DIR="$TMP/state"
mkdir -p "$TMP/home" "$TDD_STATE_DIR"
export HOME="$TMP/home"
SID="f02-large"
SHIM="$ROOT/hooks/kiro/kiro-shim.sh"
LOG="$ROOT/hooks/lib/zensu-log.sh"
VANILLA="$TMP/vanilla.json"
printf '{"hooks":{"tddImplementation":false}}\n' > "$VANILLA"
hook_env() {
  gate_scrubbed CLAUDE_PLUGIN_ROOT="$ROOT" CLAUDE_PROJECT_DIR="$TMP" "$@"
}

BIG="$TMP/big.json"
node -e '
  const fs = require("fs");
  const filler = "x".repeat(3 * 1024 * 1024);
  fs.writeFileSync(process.argv[1], JSON.stringify({
    tool_name: "fs_write",
    session_id: "f02-large",
    cwd: process.argv[2],
    tool_input: { command: "create", path: "src/app.js", file_text: filler }
  }));
' "$BIG" "$TMP"

arm() {
  MODE="$(hook_env "$@" bash "$LOG" --tdd-begin --session "$SID" 2>/dev/null)"
  hook_env "$@" bash "$LOG" --phase RED_WRITE --step s1 --session "$SID" >/dev/null 2>&1
  hook_env "$@" bash "$LOG" --phase RED_FAIL --step s1 --session "$SID" >/dev/null 2>&1
}
tdd_gate() {
  hook_env "$@" bash "$SHIM" pre-edit-tdd-reminder.sh < "$BIG" >"$TMP/o" 2>"$TMP/e"
}

# 1) TDD gate must still DENY a 3 MiB prod write in RED_FAIL
ZENSU_CONFIG="$VANILLA" arm
tdd_gate
RC=$?
[ "$MODE" = "mode: strict" ] && [ "$RC" -eq 2 ] && ok "a vanilla ZENSU_CONFIG exported by the caller does not reach the state setup -> strict mode, the 3MiB write is still denied" || bad "state setup under a caller-exported vanilla ZENSU_CONFIG: '$MODE', TDD gate rc=$RC (expected mode: strict, rc 2)"
arm ZENSU_CONFIG="$VANILLA"
tdd_gate
RC=$?
[ "$MODE" = "mode: vanilla" ] && [ "$RC" -eq 0 ] && ok "the same vanilla ZENSU_CONFIG set past the scrub freezes vanilla mode and lets the 3MiB write through" || bad "state setup with a vanilla ZENSU_CONFIG set past the scrub: '$MODE', TDD gate rc=$RC (expected mode: vanilla, rc 0) — the setup scrub check proves nothing"
mkdir -p "$TMP/override"
: > "$TMP/override/rounds-$SID.json"
CLAUDE_PLUGIN_DATA_OVERRIDE="$TMP/override" arm
[ -f "$TMP/override/rounds-$SID.json" ] && ok "a CLAUDE_PLUGIN_DATA_OVERRIDE exported by the caller does not reach the state setup -> its rounds counter survives --tdd-begin" || bad "--tdd-begin deleted the rounds counter under a caller-exported CLAUDE_PLUGIN_DATA_OVERRIDE"
arm CLAUDE_PLUGIN_DATA_OVERRIDE="$TMP/override"
[ -f "$TMP/override/rounds-$SID.json" ] && bad "--tdd-begin kept the rounds counter under a CLAUDE_PLUGIN_DATA_OVERRIDE set past the scrub — the scrub check proves nothing" || ok "the same CLAUDE_PLUGIN_DATA_OVERRIDE set past the scrub lets --tdd-begin reset the rounds counter there"
arm
tdd_gate
RC=$?
[ "$RC" -eq 2 ] && ok "TDD gate denies 3MiB prod write" || bad "TDD gate rc=$RC on 3MiB payload (expected 2) — large-payload bypass"
ZENSU_TDD_GATE=off tdd_gate
RC=$?
[ "$RC" -eq 2 ] && ok "a ZENSU_TDD_GATE=off exported by the caller does not reach the 3MiB TDD-gate call -> DENY" || bad "TDD gate rc=$RC with a caller-exported ZENSU_TDD_GATE=off (expected 2)"
tdd_gate ZENSU_TDD_GATE=off
RC=$?
[ "$RC" -eq 0 ] && ok "the same ZENSU_TDD_GATE=off set past the scrub turns the TDD gate off" || bad "TDD gate rc=$RC with ZENSU_TDD_GATE=off set past the scrub (expected 0) — the scrub check proves nothing"
ZENSU_HOOK_LOG="$TMP/caller-hook.log" tdd_gate
RC=$?
[ "$RC" -eq 2 ] && [ ! -e "$TMP/caller-hook.log" ] && ok "a ZENSU_HOOK_LOG exported by the caller receives nothing from the 3MiB TDD-gate deny" || bad "TDD gate rc=$RC with a caller-exported ZENSU_HOOK_LOG (expected 2 and no log file)"
tdd_gate ZENSU_HOOK_LOG="$TMP/past-hook.log"
RC=$?
[ "$RC" -eq 2 ] && [ -s "$TMP/past-hook.log" ] && ok "the same ZENSU_HOOK_LOG set past the scrub records the deny" || bad "TDD gate rc=$RC with ZENSU_HOOK_LOG set past the scrub (expected 2 and a non-empty log) — the scrub check proves nothing"

# 2) CLI write-gate must still DENY a 3 MiB `zensu` mutation command
node -e '
  const fs = require("fs");
  const filler = "y".repeat(3 * 1024 * 1024);
  fs.writeFileSync(process.argv[1], JSON.stringify({
    tool_name: "shell",
    session_id: "f02-large",
    cwd: process.argv[2],
    tool_input: { command: "zensu features create --name X --description " + filler }
  }));
' "$BIG" "$TMP"
cli_gate() {
  hook_env "$@" bash "$SHIM" pre-bash-zensu-gate.sh < "$BIG" >"$TMP/o" 2>"$TMP/e"
}
cli_gate
RC=$?
[ "$RC" -eq 2 ] && ok "CLI gate denies 3MiB mutation command" || bad "CLI gate rc=$RC on 3MiB payload (expected 2) — large-payload bypass"
ZENSU_MCP_GATE=off cli_gate
RC=$?
[ "$RC" -eq 2 ] && ok "a ZENSU_MCP_GATE=off exported by the caller does not reach the 3MiB CLI-gate call -> DENY" || bad "CLI gate rc=$RC with a caller-exported ZENSU_MCP_GATE=off (expected 2)"
cli_gate ZENSU_MCP_GATE=off
RC=$?
[ "$RC" -eq 0 ] && ok "the same ZENSU_MCP_GATE=off set past the scrub turns the CLI gate off" || bad "CLI gate rc=$RC with ZENSU_MCP_GATE=off set past the scrub (expected 0) — the scrub check proves nothing"

# 3) stop enforcer must still block with a 3 MiB stop payload field
hook_env bash "$LOG" --tdd-complete --session "$SID" >/dev/null 2>&1
node -e '
  const fs = require("fs");
  const filler = "z".repeat(3 * 1024 * 1024);
  fs.writeFileSync(process.argv[1], JSON.stringify({
    session_id: "f02-large",
    cwd: process.argv[2],
    last_response: filler
  }));
' "$BIG" "$TMP"
stop_gate() {
  hook_env "$@" bash "$SHIM" stop-chain-enforcer.sh < "$BIG" 2>/dev/null
}
OUT="$(stop_gate)"
printf '%s' "$OUT" | grep -q '"decision":"block"' && ok "stop enforcer blocks with 3MiB payload" || bad "stop enforcer silent on 3MiB payload — large-payload bypass"
OUT="$(ZENSU_CHAIN=off stop_gate)"
printf '%s' "$OUT" | grep -q '"decision":"block"' && ok "a ZENSU_CHAIN=off exported by the caller does not reach the 3MiB stop-enforcer call -> block" || bad "stop enforcer silent with a caller-exported ZENSU_CHAIN=off (expected a block)"
OUT="$(stop_gate ZENSU_CHAIN=off)"
! printf '%s' "$OUT" | grep -q '"decision":"block"' && ok "the same ZENSU_CHAIN=off set past the scrub turns the stop enforcer off" || bad "stop enforcer blocks with ZENSU_CHAIN=off set past the scrub (expected no block) — the scrub check proves nothing"

printf 'Result: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
