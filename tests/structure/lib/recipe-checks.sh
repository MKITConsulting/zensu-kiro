#!/bin/bash

NL='
'
RECIPE_STUB='zensu() {
  printf "%s\n" "$*" > "$RECIPE_OUT/args"
  while [ "$#" -gt 1 ]; do
    case "$1" in
      --*-file) printf "%s\n" "$2" > "$RECIPE_OUT/${1#--}"; cat "$2" > "$RECIPE_OUT/${1#--}.text" ;;
      --*) printf "%s\n" "$2" > "$RECIPE_OUT/${1#--}" ;;
    esac
    shift
  done
}
mktemp() { command mktemp "$RECIPE_TMP/tmp.XXXXXXXX"; }'

recipe_setup() {
  RECIPE_DIR="$(mktemp -d)"
  trap 'rm -rf "$RECIPE_DIR"' EXIT
  mkdir -p "$RECIPE_DIR/tmp" "$RECIPE_DIR/out" "$RECIPE_DIR/empty-cli" "$RECIPE_DIR/gate-home" "$RECIPE_DIR/gate-state"
}

fenced_bash() {
  raw_section "$1" "$2" | awk -v want="${3:-1}" '{l = $0; sub(/^   /, "", l)} !p && l == "```bash" {if (++n == want) p = 1; next} p && l == "```" {exit} p {print l}'
}

fill_recipe() {
  local recipe="$1" body_line="$2" body="$3" n=0
  local -a pairs=()
  shift 3
  while [ "$#" -ge 2 ]; do
    n=$((n + 1))
    pairs+=("K$n=$1" "V$n=$2")
    shift 2
  done
  env ${pairs[@]+"${pairs[@]}"} N="$n" R="$recipe" L="$body_line" T="$body" awk '
    function rep(s, from, to,    out, k) {
      out = ""
      while ((k = index(s, from)) > 0) { out = out substr(s, 1, k - 1) to; s = substr(s, k + length(from)) }
      return out s
    }
    BEGIN {
      m = ENVIRON["N"] + 0
      n = split(ENVIRON["R"], lines, "\n")
      for (i = 1; i <= n; i++) {
        l = lines[i]
        if (l == ENVIRON["L"]) { print ENVIRON["T"]; continue }
        for (j = 1; j <= m; j++) l = rep(l, ENVIRON["K" j], ENVIRON["V" j])
        print l
      }
    }'
}

run_recipe() {
  rm -rf "$RECIPE_DIR/out" && mkdir -p "$RECIPE_DIR/out" || return 1
  ZENSU_CONFIG_DIR="$RECIPE_DIR/empty-cli" ZENSU_API_URL=http://127.0.0.1:9 ZENSU_NO_UPDATE_CHECK=1 \
    RECIPE_OUT="$RECIPE_DIR/out" RECIPE_TMP="$RECIPE_DIR/tmp" \
    bash -c "$RECIPE_STUB$NL$1" >/dev/null 2>&1
}

sq() { printf '%s' "$1" | sed "s/'/'\\\\''/g"; }
same() { [ -f "$1" ] && [ "$(cat "$1"; printf x)" = "$2${NL}x" ]; }
in_tmp() { case "$1" in "$RECIPE_DIR/tmp/"*) return 0 ;; *) return 1 ;; esac; }

gate_env() {
  env -u ZENSU_MCP_GATE -u ZENSU_API_URL -u ZENSU_CONFIG -u ZENSU_PLUGIN_ROOT -u CLAUDE_PROJECT_DIR \
    HOME="$RECIPE_DIR/gate-home" TDD_STATE_DIR="$RECIPE_DIR/gate-state" CLAUDE_PLUGIN_ROOT="$PLUGIN_DIR" "$@"
}
gate_rc() {
  CMD="$1" CWD="$RECIPE_DIR" SID="$RECIPE_SESSION" node -e '
    process.stdout.write(JSON.stringify({
      tool_name: "shell",
      session_id: process.env.SID,
      cwd: process.env.CWD,
      tool_input: { command: process.env.CMD }
    }));
  ' | gate_env bash "$PLUGIN_DIR/hooks/kiro/kiro-shim.sh" pre-bash-zensu-gate.sh >/dev/null 2>&1
  echo "$?"
}
gate_window() {
  gate_env bash "$PLUGIN_DIR/hooks/lib/zensu-log.sh" "$@" --session "$RECIPE_SESSION" >/dev/null 2>&1
}
