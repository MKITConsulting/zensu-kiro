#!/bin/bash

GATE_SCRUB_VARS=(ZENSU_MCP_GATE ZENSU_API_URL ZENSU_CONFIG CLAUDE_PROJECT_DIR)

gate_scrubbed() {
  local name
  local -a drop=()
  for name in "${GATE_SCRUB_VARS[@]}"; do
    drop+=(-u "$name")
  done
  env "${drop[@]}" "$@"
}
