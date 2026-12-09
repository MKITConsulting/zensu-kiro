#!/usr/bin/env bash
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$*"; }

command -v node >/dev/null 2>&1 || { echo "node required"; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
. "$ROOT/tests/structure/lib/gate-env.sh"
RUN=0

hostile_env() {
  HOSTILE=(
    "CLAUDE_PLUGIN_ROOT=/nonexistent"
    "ZENSU_CONFIG=$1/proj/.zensu/config.json"
    "CLAUDE_PROJECT_DIR=$1/proj"
    "ZENSU_TDD_GATE=off"
    "ZENSU_CHAIN=off"
    "ZENSU_MCP_GATE=off"
    "ZENSU_TEST_WITNESS=off"
    "ZENSU_API_URL=http://127.0.0.1:9"
    "CLAUDE_PLUGIN_DATA_OVERRIDE=$1/override"
    "ZENSU_HOOK_LOG=$1/hook.log"
    "TDD_STATE_DIR=$1/state"
    "CLAUDE_SESSION_ID=hostile-session"
    "ZENSU_PROJECTS_DIR=$1/projects"
    "ZENSU_BASH_START=100000000000000000"
  )
}

run_hostile() {
  RUN=$((RUN+1)); H="$TMP/hostile-$RUN"
  mkdir -p "$H/proj/.zensu"
  printf '%s\n' '{"hooks":{"tddImplementation":false,"chainEnforcer":false,"mcpGate":false,"tddReminder":false,"sessionBanner":false,"selfReview":false}}' > "$H/proj/.zensu/config.json"
  hostile_env "$H"
  env "${HOSTILE[@]}" "${@:2}" bash "$1" >"$H/out" 2>&1
  RC=$?
  RESULT="$(grep -E '^Result:' "$H/out" | tail -1)"
  LANDED="$(cd "$H" && find . -mindepth 1 ! -path ./out ! -path ./proj ! -path ./proj/.zensu ! -path ./proj/.zensu/config.json | sort | tr '\n' ' ')"
}

mutant() {
  local expr
  local -a args=(-e 's/^ROOT=.*/ROOT="$MUTANT_ROOT"/')
  for expr in "${@:2}"; do args+=(-e "$expr"); done
  M="$TMP/$1"
  sed "${args[@]}" "$ROOT/tests/structure/$1" > "$M"
}

hostile_env "$TMP/probe"
MISSING=""
for name in "${GATE_SCRUB_VARS[@]}"; do
  printf '%s\n' "${HOSTILE[@]}" | grep -q "^$name=" || MISSING="$MISSING $name"
done
[ -z "$MISSING" ] && ok "every GATE_SCRUB_VARS name gets a hostile value" || bad "no hostile value for:$MISSING"

for suite in test-agentspawn-hooks.sh test-post-review-delegate.sh test-session-resolution.sh; do
  run_hostile "$ROOT/tests/structure/$suite"
  if [ "$RC" -eq 0 ] && printf '%s' "$RESULT" | grep -qE ' 0 failed$'; then
    ok "$suite passes under a hostile caller environment"
  else
    bad "$suite under a hostile caller environment: rc=$RC, ${RESULT:-no result line}"
  fi
  [ -z "$LANDED" ] && ok "$suite writes nothing into the hostile override, state, hook-log or project paths" || bad "$suite wrote into the hostile paths: $LANDED"
done

mutant test-agentspawn-hooks.sh '/^unset "\${GATE_SCRUB_VARS\[@\]}"/d'
run_hostile "$M" MUTANT_ROOT="$ROOT"
if [ "$RC" -ne 0 ] && [ -f "$H/proj/.zensu/state/session-id-current.txt" ]; then
  ok "control: without its header unset, test-agentspawn-hooks.sh fails and writes into the hostile project directory"
else
  bad "control: test-agentspawn-hooks.sh without its header unset: rc=$RC, ${RESULT:-no result line}, landed: ${LANDED:-nothing}"
fi

mutant test-post-review-delegate.sh '/^unset "\${GATE_SCRUB_VARS\[@\]}"/d'
run_hostile "$M" MUTANT_ROOT="$ROOT"
if [ "$RC" -ne 0 ] && [ -n "$(find "$H/override" -name 'rounds-*.json' 2>/dev/null)" ]; then
  ok "control: without its header unset, test-post-review-delegate.sh fails and writes its rounds counter into the hostile override directory"
else
  bad "control: test-post-review-delegate.sh without its header unset: rc=$RC, ${RESULT:-no result line}, landed: ${LANDED:-nothing}"
fi

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) ok "skipped: the session-resolution control needs check 4d, which is vacuous on Windows path semantics" ;;
  *)
    mutant test-session-resolution.sh '/^unset "\${GATE_SCRUB_VARS/s/ ZENSU_PROJECTS_DIR//' '/^unset "\${GATE_SCRUB_VARS/s/ ZENSU_BASH_START//'
    run_hostile "$M" MUTANT_ROOT="$ROOT"
    if [ "$RC" -ne 0 ] && printf '%s' "$RESULT" | grep -qE ' 1 failed$'; then
      ok "control: without ZENSU_PROJECTS_DIR and ZENSU_BASH_START in its header unset, test-session-resolution.sh fails exactly one check"
    else
      bad "control: test-session-resolution.sh without ZENSU_PROJECTS_DIR and ZENSU_BASH_START: rc=$RC, ${RESULT:-no result line}"
    fi
    ;;
esac

printf 'Result: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
