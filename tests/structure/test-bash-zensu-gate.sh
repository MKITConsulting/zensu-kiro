#!/usr/bin/env bash
# B-series — Kiro CLI write-gate (pre-bash-zensu-gate.sh) via kiro-shim.sh: a
# freelance `zensu` mutation denies (exit 2), the same mutation inside a declared
# workflow window allows (exit 0), reads/--help/inline-off/localhost/non-zensu
# never gate. Ported from the cc gate test; assertions are on the shim exit code,
# not raw JSON (the shim translates permissionDecision:deny -> exit 2).
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/tests/structure/lib/gate-env.sh"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$*"; }

command -v node >/dev/null 2>&1 || { echo "node required"; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
export TDD_STATE_DIR="$TMP/state"
unset GATE_SET 2>/dev/null || true
mkdir -p "$TMP/home" "$TDD_STATE_DIR"
export HOME="$TMP/home"
SID="b-cli-gate"
SHIM="$ROOT/hooks/kiro/kiro-shim.sh"
LOG="$ROOT/hooks/lib/zensu-log.sh"

payload() { # $1=command  $2=session(optional)
  CMD="$1" SID="${2:-$SID}" AT="${3:-}" CWD="$TMP" node -e '
    process.stdout.write(JSON.stringify({
      ...(process.env.AT ? { agent_type: process.env.AT } : {}),
      tool_name: "shell",
      session_id: process.env.SID,
      cwd: process.env.CWD,
      tool_input: { command: process.env.CMD }
    }));
  '
}

gate_env() {
  gate_scrubbed CLAUDE_PLUGIN_ROOT="$ROOT" "$@"
}

# gate <label> <command> <expected-rc> [session]
gate() { # expected-rc: 2 = DENY, 0 = ALLOW
  local label="$1" cmd="$2" exp="$3" sid="${4:-$SID}" rc
  payload "$cmd" "$sid" "${5:-}" | gate_env ${GATE_SET:+"$GATE_SET"} bash "$SHIM" pre-bash-zensu-gate.sh >/dev/null 2>&1
  rc=$?
  if [ "$rc" -eq "$exp" ]; then
    ok "$label -> rc=$exp"
  else
    bad "$label -> got rc=$rc, expected rc=$exp"
  fi
}

window() {
  gate_env ${GATE_SET:+"$GATE_SET"} bash "$LOG" "$@" >/dev/null 2>&1
}

gate "capture start in direct mode" "zensu ai-work start --id goal --title agreed" 0
gate "capture submit in direct mode" "zensu ai-work submit goal --event-id event" 0
gate "capture cannot open unrelated writes" "zensu ai-work start --id goal && zensu features create --name X" 2
gate "capture reads" "zensu ai-work context && zensu ai-work get goal" 0
gate "child capture denied" "zensu ai-work start --id goal" 2 "$SID" reviewer
gate "PLM capture denied" "zensu ai-work submit goal" 2 "$SID" zensu-plm

# 1) Freelance mutation, no workflow active -> DENY
gate "B1 freelance mutation (features create)" "zensu features create --name X --description d" 2

# 3) Read command -> ALLOW (no workflow needed)
gate "B3 read (features list)" "zensu features list --product p" 0

# 4) Narrowing cases — reads/--help, inline ZENSU_MCP_GATE=off, localhost, non-zensu
gate "B4a mutation + --help (a read)"          "zensu features create --help" 0
gate "B4a2 mutation + -h (a read)"             "zensu features create -h" 0
gate "B4b inline ZENSU_MCP_GATE=off"           "ZENSU_MCP_GATE=off zensu features create --name X" 0
gate "B4b2 inline gate value not off -> DENY"  "ZENSU_MCP_GATE=on zensu features create --name X" 2
gate "B4c --api-url localhost"                 "zensu --api-url http://localhost:8080 features create --name X" 0
gate "B4c2 inline ZENSU_API_URL 127.0.0.1"     "ZENSU_API_URL=http://127.0.0.1:8080 zensu features create --name X" 0
gate "B4c3 --api-url prod still -> DENY"        "zensu --api-url https://api.zensu.dev features create --name X" 2
gate "B4d non-zensu command (git) -> ALLOW"    "git status" 0

# 5) Wrapper / env-prefix mutations still classify -> DENY
gate "B5a wrapper command + mutation"          "command zensu features create --name X" 2
gate "B5b env-prefix mutation"                 "FOO=bar zensu features create --name X" 2

# 2) Same mutation INSIDE an open workflow window that declared create_feature -> ALLOW
WS="wf-$SID"
window --workflow-begin --tools "create_feature" --session "$WS"
gate "B2 mutation inside declared workflow"        "zensu features create --name X" 0 "$WS"
gate "B2b out-of-scope mutation in workflow -> DENY" "zensu security classify f1 --classification confidential" 2 "$WS"
window --workflow-end --session "$WS"
gate "B2c mutation after workflow-end -> DENY"     "zensu features create --name X" 2 "$WS"

gate "B6a flag between noun and verb -> DENY"            "zensu features --json update f1 --priority high" 2
gate "B6b --api-url value between noun and verb -> DENY" "zensu features --api-url https://api.zensu.dev update f1 --priority high" 2
gate "B6c --api-url=value before the noun -> DENY"       "zensu --api-url=https://api.zensu.dev security classify f1 --classification internal" 2
WU="wf-update-$SID"
window --workflow-begin --tools "update_feature" --session "$WU"
gate "B6d the flag and --api-url forms resolve to update_feature" "zensu features --json update f1 --priority high && zensu --api-url https://api.zensu.dev features update f1 --priority high && zensu features --api-url https://api.zensu.dev update f1 --priority high" 0 "$WU"
window --workflow-end --session "$WU"
WC="wf-classify-$SID"
window --workflow-begin --tools "set_security_classification" --session "$WC"
gate "B6e the --api-url=value form resolves to set_security_classification" "zensu --api-url=https://api.zensu.dev security classify f1 --classification internal" 0 "$WC"
window --workflow-end --session "$WC"

printf '%s' '{"hooks":{"mcpGate":false}}' > "$TMP/gate-off.json"
mkdir -p "$TMP/gate-off-project/.zensu"
cp "$TMP/gate-off.json" "$TMP/gate-off-project/.zensu/config.json"
ZENSU_MCP_GATE=off gate "B7a a ZENSU_MCP_GATE=off exported by the caller does not reach the gate -> DENY" "zensu features create --name X" 2
ZENSU_API_URL=http://localhost:8080 gate "B7b a local ZENSU_API_URL exported by the caller does not reach the gate -> DENY" "zensu features create --name X" 2
ZENSU_CONFIG="$TMP/gate-off.json" gate "B7c a ZENSU_CONFIG exported by the caller does not reach the gate -> DENY" "zensu features create --name X" 2
WR="wf-root-$SID"
CLAUDE_PLUGIN_ROOT="$TMP/not-a-plugin-root" window --workflow-begin --tools "create_feature" --session "$WR"
gate "B7d a CLAUDE_PLUGIN_ROOT exported by the caller does not redirect the workflow window" "zensu features create --name X" 0 "$WR"
window --workflow-end --session "$WR"
CLAUDE_PROJECT_DIR="$TMP/gate-off-project" gate "B7e a CLAUDE_PROJECT_DIR exported by the caller does not reach the gate's config -> DENY" "zensu features create --name X" 2
GATE_SET=ZENSU_MCP_GATE=off gate "B7a2 the same ZENSU_MCP_GATE=off set past the scrub turns the gate off" "zensu features create --name X" 0
GATE_SET=ZENSU_API_URL=http://localhost:8080 gate "B7b2 the same local ZENSU_API_URL set past the scrub skips the gate" "zensu features create --name X" 0
GATE_SET="ZENSU_CONFIG=$TMP/gate-off.json" gate "B7c2 the same ZENSU_CONFIG set past the scrub turns the gate off" "zensu features create --name X" 0
WP="wf-root-past-$SID"
GATE_SET="CLAUDE_PLUGIN_ROOT=$TMP/not-a-plugin-root" window --workflow-begin --tools "create_feature" --session "$WP"
gate "B7d2 the same CLAUDE_PLUGIN_ROOT set past the scrub keeps the workflow window closed -> DENY" "zensu features create --name X" 2 "$WP"
window --workflow-end --session "$WP"
GATE_SET="CLAUDE_PROJECT_DIR=$TMP/gate-off-project" gate "B7e2 the same CLAUDE_PROJECT_DIR set past the scrub turns the gate off" "zensu features create --name X" 0

gate "B8a a backtick ends a zensu command" 'zensu features --json` update f1 --priority high' 0
gate "B8b ( ends a zensu command"          'zensu features --json( update f1 --priority high' 0
gate "B8c ) ends a zensu command"          'zensu features --json) update f1 --priority high' 0
gate "B8d ; ends a zensu command"          'zensu features --json; update f1 --priority high' 0
gate "B8e | ends a zensu command"          'zensu features --json| update f1 --priority high' 0
gate "B8f & ends a zensu command"          'zensu features --json& update f1 --priority high' 0
gate "B8g a newline ends a zensu command"  $'zensu features --json\nupdate f1 --priority high' 0
gate "B8a2 a zensu mutation after a backtick is judged on its own -> DENY" 'zensu features list --product p` zensu features update f1 --priority high' 2
gate "B8b2 a zensu mutation after ( is judged on its own -> DENY"          'zensu features list --product p( zensu features update f1 --priority high' 2
gate "B8c2 a zensu mutation after ) is judged on its own -> DENY"          'zensu features list --product p) zensu features update f1 --priority high' 2
gate "B8d2 a zensu mutation after ; is judged on its own -> DENY"          'zensu features list --product p; zensu features update f1 --priority high' 2
gate "B8e2 a zensu mutation after | is judged on its own -> DENY"          'zensu features list --product p| zensu features update f1 --priority high' 2
gate "B8f2 a zensu mutation after & is judged on its own -> DENY"          'zensu features list --product p& zensu features update f1 --priority high' 2
gate "B8g2 a zensu mutation after a newline is judged on its own -> DENY"  $'zensu features list --product p\nzensu features update f1 --priority high' 2

printf 'Result: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
