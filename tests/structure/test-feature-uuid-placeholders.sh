#!/bin/bash
set -u

PLUGIN_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
. "$PLUGIN_DIR/tests/structure/lib/text-checks.sh"
ORCH="$PLUGIN_DIR/agents/prompts/zensu-orchestrator.md"
STEERING="$PLUGIN_DIR/steering/zensu-conventions.md"
GUIDE="$PLUGIN_DIR/docs/documentation-guide.md"

F1_MISSING=""
for f in "$ORCH" "$STEERING" "$GUIDE" "$PLUGIN_DIR/POWER.md" "$PLUGIN_DIR/README.md"; do
  [ -f "$f" ] || F1_MISSING="$F1_MISSING ${f#"$PLUGIN_DIR"/}"
done
if [ -n "$F1_MISSING" ]; then
  check "F1 the orchestrator prompt, steering, the documentation guide, POWER.md and README.md exist (missing:$F1_MISSING)" FAIL
  echo "----"
  echo "test-feature-uuid-placeholders: $PASS PASS / $FAIL FAIL"
  exit 1
fi
check "F1 the orchestrator prompt, steering, the documentation guide, POWER.md and README.md exist" PASS

offenders() {
  local f text
  for f in "$@"; do
    [ -f "$f" ] || continue
    text="$(tr -s '[:space:]' ' ' < "$f")"
    {
      uuid_offenders "$text" "$FEATURE_CMD_RE"
      uuid_offenders "$text" "$PROMOTE_CMD_RE" '<subfeature-uuid>'
    } | sed "s|^|${f#"$PLUGIN_DIR"/}: |"
  done
}
surfaces() {
  local f
  for f in "$PLUGIN_DIR"/skills/*/SKILL.md "$PLUGIN_DIR"/skills/*/references/*.md "$PLUGIN_DIR"/agents/prompts/*.md \
    "$PLUGIN_DIR"/agents/ide/*.md "$PLUGIN_DIR"/steering/*.md "$PLUGIN_DIR"/docs/*.md "$PLUGIN_DIR/POWER.md" "$PLUGIN_DIR/README.md"; do
    [ -f "$f" ] && printf '%s\n' "$f"
  done
}

SURFACE_COUNT="$(surfaces | wc -l | tr -d ' ')"
F2_OFFENDERS="$(surfaces | while IFS= read -r f; do offenders "$f"; done)"
[ -z "$F2_OFFENDERS" ] || printf '%s\n' "$F2_OFFENDERS" | sed 's/^/      /'
check "F2 every feature-scoped zensu command in the $SURFACE_COUNT shipped skill, agent, steering and doc files names <feature-uuid>, and subfeatures promote names <subfeature-uuid>" \
  "$([ "$SURFACE_COUNT" -ge 20 ] && [ -z "$F2_OFFENDERS" ] && echo PASS || echo FAIL)"

F3_FIX="$(mktemp -d)"
printf '%s\n' 'Run `zensu features get <feature-uuid>`, then `zensu subfeatures promote <feature-uuid> <subfeature-uuid>`.' > "$F3_FIX/good.md"
printf '%s\n' 'Run `zensu security posture <product-id>` and `zensu knowledge context-pack <feature-ref> --json`.' > "$F3_FIX/other.md"
printf '%s\n' 'Run `zensu doc gen-context <feature-id> --doc-type <type>`.' > "$F3_FIX/key.md"
printf '%s\n' 'Run `zensu features status' '<id> <status>`.' > "$F3_FIX/wrapped.md"
printf '%s\n' 'Run `zensu mocks get <feature-id> <mock-id>`.' > "$F3_FIX/mocks.md"
printf '%s\n' 'Run `zensu subfeatures promote <feature-uuid> <sub-id>`.' > "$F3_FIX/promote.md"
F3_CLEAN="$(offenders "$F3_FIX/good.md" "$F3_FIX/other.md" | wc -l | tr -d ' ')"
F3_FLAGGED="$(offenders "$F3_FIX/key.md" "$F3_FIX/wrapped.md" "$F3_FIX/mocks.md" "$F3_FIX/promote.md" | wc -l | tr -d ' ')"
rm -rf "$F3_FIX"
check "F3 the placeholder scan passes UUID-only and non-feature commands and flags a <feature-id>, a wrapped <id>, a mocks <feature-id> and a promote <sub-id> (clean=$F3_CLEAN flagged=$F3_FLAGGED)" \
  "$([ "$F3_CLEAN" = 0 ] && [ "$F3_FLAGGED" = 4 ] && echo PASS || echo FAIL)"

echo "----"
echo "test-feature-uuid-placeholders: $PASS PASS / $FAIL FAIL"
[ "$FAIL" -eq 0 ]
