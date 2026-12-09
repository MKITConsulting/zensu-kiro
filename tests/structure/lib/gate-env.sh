#!/bin/bash

GATE_SCRUB_VARS=(ZENSU_MCP_GATE ZENSU_API_URL ZENSU_CONFIG CLAUDE_PROJECT_DIR ZENSU_TDD_GATE ZENSU_CHAIN CLAUDE_PLUGIN_DATA_OVERRIDE ZENSU_HOOK_LOG)

gate_scrubbed() {
  local name
  local -a drop=()
  for name in "${GATE_SCRUB_VARS[@]}"; do
    drop+=(-u "$name")
  done
  env "${drop[@]}" "$@"
}
