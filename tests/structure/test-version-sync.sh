#!/usr/bin/env bash
# S17 — the version invariant (lesson from upstream's marketplace.json drift):
# VERSION == POWER.md metadata.version == README badge == newest CHANGELOG
# heading, all in the same commit. Machine-enforced here, used by release.yml.
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$*"; }

V="$(tr -d '[:space:]' < "$ROOT/VERSION" 2>/dev/null)"
printf '%s' "$V" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' && ok "VERSION is semver ($V)" || bad "VERSION malformed: '$V'"

PV="$(awk '/^---$/{c++; next} c==1 && /^  version:/{sub(/^  version:[[:space:]]*/,""); print; exit}' "$ROOT/POWER.md" 2>/dev/null)"
[ "$PV" = "$V" ] && ok "POWER.md metadata.version == VERSION" || bad "POWER.md version '$PV' != '$V'"

NL='
'
floor_ok() {
  local flat name later paren
  flat="$(printf '%s' "$1" | tr -s '[:space:]' ' ')"
  name='\[?`?[Zz]ensu(`? CLI|-cli`?)(]\([^)]*\))?'
  later="$(printf '%s' "$flat" | grep -oE "$name [0-9][0-9.]* or later" | sed -E 's/.* ([0-9][0-9.]*) or later$/\1/')"
  paren="$(printf '%s' "$flat" | grep -oE "$name \(≥ [0-9][0-9.]*\)" | sed -E 's/.*\(≥ ([0-9.]*)\)$/\1/')"
  [ -n "$2" ] && [ -n "$later" ] && [ -n "$paren" ] \
    && ! printf '%s\n%s\n' "$later" "$paren" | grep -vxF -- "$2" | grep -q .
}

if [ -f "$ROOT/README.md" ]; then
  grep -qE "badge/version-$V-" "$ROOT/README.md" && ok "README badge carries $V" || bad "README badge does not carry $V"
  MIN="$(sed -n "s/^const MIN_VERSION = '\([0-9][0-9.]*\)';\$/\1/p" "$ROOT/hooks/lib/zensu-cli-version-v1.js" 2>/dev/null)"
  floor_ok "$(cat "$ROOT/README.md")" "$MIN" \
    && ok "every zensu CLI floor README.md names, wrapped across lines or not, is the $MIN that hooks/lib/zensu-cli-version-v1.js enforces" \
    || bad "README.md names a zensu CLI floor other than MIN_VERSION '$MIN' in hooks/lib/zensu-cli-version-v1.js, or lacks a 'Zensu CLI x.y.z or later' or a zensu '(≥ x.y.z)' form"
  DRIFT="9$MIN"
  FLOOR_LINE="**Zensu CLI $MIN or later** drives the [zensu CLI](https://zensu.dev) (≥ $MIN)"
  floor_ok "$FLOOR_LINE${NL}and capture requires Zensu CLI $MIN${NL}or later" "$MIN" \
    && floor_ok "$FLOOR_LINE and the [zensu CLI](https://zensu.dev)${NL}(≥${NL}$MIN)" "$MIN" \
    && floor_ok "$FLOOR_LINE and Zensu CLI (≥ $MIN), next to Kiro CLI (≥ 2.6.0)" "$MIN" \
    && floor_ok "$FLOOR_LINE and the zensu CLI $MIN${NL}or later" "$MIN" \
    && floor_ok "$FLOOR_LINE and zensu-cli $MIN or later, zensu-cli (≥ $MIN)" "$MIN" \
    && floor_ok "$FLOOR_LINE and the [\`zensu\` CLI](https://zensu.dev) $MIN${NL}or later" "$MIN" \
    && ! floor_ok "$FLOOR_LINE and the \`zensu\` CLI (≥ $DRIFT)" "$MIN" \
    && ! floor_ok "$FLOOR_LINE and the [\`zensu\` CLI](https://zensu.dev/) (≥ $DRIFT)" "$MIN" \
    && ! floor_ok "$FLOOR_LINE and \`zensu-cli\` $DRIFT or later" "$MIN" \
    && ! floor_ok "$FLOOR_LINE and [zensu-cli](https://zensu.dev) $DRIFT or later" "$MIN" \
    && ! floor_ok "$FLOOR_LINE${NL}and capture requires Zensu CLI $DRIFT${NL}or later" "$MIN" \
    && ! floor_ok "$FLOOR_LINE and the zensu CLI $DRIFT${NL}or later" "$MIN" \
    && ! floor_ok "$FLOOR_LINE and zensu-cli $DRIFT or later" "$MIN" \
    && ! floor_ok "$FLOOR_LINE and the [\`zensu\` CLI](https://zensu.dev) $DRIFT${NL}or later" "$MIN" \
    && ! floor_ok "$FLOOR_LINE and zensu-cli (≥ $DRIFT)" "$MIN" \
    && ! floor_ok "$FLOOR_LINE and the [zensu CLI](https://zensu.dev)${NL}(≥ $DRIFT)" "$MIN" \
    && ! floor_ok "$FLOOR_LINE and Zensu CLI (≥ $DRIFT)" "$MIN" \
    && ! floor_ok "**Zensu CLI $MIN or later**" "$MIN" \
    && ! floor_ok "the [zensu CLI](https://zensu.dev) (≥ $MIN)" "$MIN" \
    && ok "the floor check passes zensu floors wrapped across lines in every spelling of the CLI name and ignores another tool's (≥ x.y.z), and fails a drifted floor in any of those spellings, a drifted zensu (≥ x.y.z) or a missing form" \
    || bad "the floor check misses a floor wrapped across lines or in another spelling of the CLI name, counts another tool's floor, or misses a drifted floor or a missing form"
else
  bad "README.md missing"
fi

if [ -f "$ROOT/CHANGELOG.md" ]; then
  CL="$(grep -m1 -oE '^## \[[0-9]+\.[0-9]+\.[0-9]+\]' "$ROOT/CHANGELOG.md" | tr -d '#[] ')"
  [ "$CL" = "$V" ] && ok "newest CHANGELOG heading == $V" || bad "CHANGELOG newest '$CL' != '$V'"
else
  bad "CHANGELOG.md missing"
fi

printf 'Result: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
