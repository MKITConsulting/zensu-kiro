#!/bin/bash
set -u

PLUGIN_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
. "$PLUGIN_DIR/tests/structure/lib/text-checks.sh"
SKILL_MD="$PLUGIN_DIR/skills/zensu-bootstrap/SKILL.md"

if [ ! -f "$SKILL_MD" ]; then
  check "B1 skills/zensu-bootstrap/SKILL.md exists" FAIL
  echo "----"
  echo "test-bootstrap-skill: $PASS PASS / $FAIL FAIL"
  exit 1
fi
check "B1 skills/zensu-bootstrap/SKILL.md exists" PASS

PHASE1="$(section '### Phase 1:' '### Phase 2')"
STEP1="$(section '**Step 1:' '**Step 2:')"
STEP2="$(section '**Step 2:' '**Step 3:')"
STEP3="$(section '**Step 3:' '**Step 4:')"
STEP4="$(section '**Step 4:' '**Step 5:')"
STEP5="$(section '**Step 5:' '### Phase 4')"
CLI_TABLE="$(section '## CLI Commands Used' '')"
WHOLE="$(tr -s '[:space:]' ' ' < "$SKILL_MD")"
LIST_CMD='zensu features list --product <product-id> --json'

check "B2 Phase 3 Step 1 reads the feature list as the source of every <feature-uuid>, reads it again after a change, and maps a KEY-N id only within this product" "$(all \
  "$(has "$STEP1" "Review the bootstrapped features with the user (\`$LIST_CMD\`).")" \
  "$(has "$STEP1" '`zensu products bootstrap-apply` returns counts, not feature IDs, so this list is the source of every `<feature-uuid>` in Phase 3')" \
  "$(has "$STEP1" "each entry's \`id\` is the feature's UUID")" \
  "$(has "$STEP1" 'Read it again after any change that adds, splits or removes features, before the next feature-scoped command, and skip entries whose `deprecated_at` is set.')" \
  "$(has "$STEP1" "When the user names a feature by its \`KEY-N\` id or its slug, match \`number\` for a \`KEY-N\` id whose \`KEY\` is the product's \`feature_key\` (\`zensu products get <product-id> --json\`), or \`slug\` for a slug, and take that entry's \`id\`.")" \
  "$(has "$STEP1" "If the \`KEY\` is another product's, or no entry or more than one matches, ask the user instead of guessing.")" \
  "$(has "$STEP1" 'A feature-scoped command fails with HTTP 400 `invalid feature id` when it gets a `KEY-N` id or a slug instead of the UUID')" \
  "$(before "$STEP1" "$LIST_CMD" 'zensu subfeatures add <feature-uuid>')")"

check "B3 Phase 3 Step 3 re-reads the feature list before its first security call and picks the features by security_classification and priority" "$(all \
  "$(has "$STEP3" "Re-read \`$LIST_CMD\` first, since Step 1 may have added, split or removed features")" \
  "$(has "$STEP3" "each entry's \`id\` is the \`<feature-uuid>\` below, and its \`security_classification\` and \`priority\` pick the features")" \
  "$(before "$STEP3" "$LIST_CMD" 'zensu security analyze <feature-uuid>')" \
  "$(before "$STEP3" "$LIST_CMD" 'zensu security suggest-tests <feature-uuid>')" \
  "$(before "$STEP3" "$LIST_CMD" 'zensu security threat-model <feature-uuid>')")"

B4_MISSING=""
for c in 'features deprecate' 'subfeatures add' 'features split' 'features update' 'security classify' \
  'security analyze' 'security suggest-tests' 'security threat-model' 'tiers set-feature'; do
  printf '%s' "$WHOLE" | grep -qF -- "zensu $c <feature-uuid>" || B4_MISSING="$B4_MISSING [$c]"
done
check "B4 every feature-scoped zensu command passes <feature-uuid>, none another placeholder${B4_MISSING:+ (missing:$B4_MISSING)}" "$(all \
  "$(uuid_args "$WHOLE" "$FEATURE_CMD_RE")" \
  "$([ -z "$B4_MISSING" ] && echo PASS || echo FAIL)" \
  "$(has "$STEP1" 'zensu features update <feature-uuid>')" \
  "$(has "$STEP4" 'zensu tiers set-feature <feature-uuid>')")"

check "B5 Phase 3 Step 2 re-reads the feature list before a journey step links a feature by its UUID" "$(all \
  "$(has "$STEP2" "Re-read \`$LIST_CMD\` first, since Step 1 may have added, split or removed features: each entry's \`id\` is the \`<feature-uuid>\` a journey step links through \`--feature\`")" \
  "$(has "$STEP2" 'Link to features via `--feature <feature-uuid>`')" \
  "$(before "$STEP2" "$LIST_CMD" 'Link to features via `--feature <feature-uuid>`')")"

check "B6 the CLI table names every step that reads the feature list, and lists the KEY check and the classification setter" "$(all \
  "$(has "$CLI_TABLE" "| \`zensu features list\` | 3.1, 3.2, 3.3 | Review bootstrapped features; each entry's \`id\` is the \`<feature-uuid>\` the feature-scoped commands take |")" \
  "$(has "$CLI_TABLE" "| \`zensu products get\` | 3.1 | Read the product's \`feature_key\` to check the \`KEY\` of a \`KEY-N\` id the user names |")" \
  "$(has "$CLI_TABLE" '| `zensu security classify` | 3.1 | Fix security classifications |')" \
  "$(has "$CLI_TABLE" '| `zensu features deprecate` | 3.1 | Remove features that should not be tracked |')")"

B7_GOOD='Run `zensu security analyze <feature-uuid>`, then `zensu tiers set-feature <feature-uuid>`.'
B7_KEY='Run `zensu security analyze <feature-uuid>`, then `zensu subfeatures add <feature-id>`.'
B7_ID='Run `zensu features update <id>` once.'
B7_NONE='Run `zensu features list --product <product-id> --json` once.'
check "B7 the UUID-argument check passes UUID-only text and fails a <feature-id> or <id> placeholder, or text without a feature call" "$(all \
  "$(uuid_args "$B7_GOOD" "$FEATURE_CMD_RE")" \
  "$([ "$(uuid_args "$B7_KEY" "$FEATURE_CMD_RE")" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(uuid_args "$B7_ID" "$FEATURE_CMD_RE")" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(uuid_args "$B7_NONE" "$FEATURE_CMD_RE")" = FAIL ] && echo PASS || echo FAIL)")"

B8_GOOD="Re-read \`$LIST_CMD\` first, then run \`zensu security analyze <feature-uuid>\`."
B8_LATE="Run \`zensu security analyze <feature-uuid>\`, then re-read \`$LIST_CMD\`."
B8_NONE='Run `zensu security analyze <feature-uuid>`.'
check "B8 the order check passes list-before-security text and fails a late or a missing list read" "$(all \
  "$(before "$B8_GOOD" "$LIST_CMD" 'zensu security analyze <feature-uuid>')" \
  "$([ "$(before "$B8_LATE" "$LIST_CMD" 'zensu security analyze <feature-uuid>')" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(before "$B8_NONE" "$LIST_CMD" 'zensu security analyze <feature-uuid>')" = FAIL ] && echo PASS || echo FAIL)")"

. "$PLUGIN_DIR/hooks/lib/zensu-cli-map.sh"
TOOLS="$(sed -n 's/.*--workflow-begin --tools "\([^"]*\)".*/\1/p' "$SKILL_MD" | head -1)"
check "B9 the --workflow-begin --tools list declares the classification and removal tools Step 1 uses (every skill's full list is pinned by test-skill-declared-tools.sh)" "$(all \
  "$([ "$(zensu_cli_to_tool security classify)" = set_security_classification ] && echo PASS || echo FAIL)" \
  "$([ "$(zensu_cli_to_tool features deprecate)" = deprecate_feature ] && echo PASS || echo FAIL)" \
  "$(has ",$TOOLS," ',set_security_classification,')" \
  "$(has ",$TOOLS," ',deprecate_feature,')")"

check "B10 Phase 3 Step 1 fixes priorities with features update --priority and classifications with security classify --classification" \
  "$(has "$STEP1" 'Fix incorrect priorities with `zensu features update <feature-uuid> --priority <low|medium|high|critical>` and incorrect security classifications with `zensu security classify <feature-uuid> --classification <public|internal|confidential|restricted>`')"

check "B11 Phase 3 Step 1 removes untracked features with features deprecate" \
  "$(has "$STEP1" "Remove horizontal/implementation features that shouldn't be tracked with \`zensu features deprecate <feature-uuid> --reason <reason>\`")"

positional_steps() { spans_lack "$1" '`zensu products bootstrap-step[^`]*`' '--step'; }

check "B12 every bootstrap-step call passes the step number positionally, never as --step" "$(all \
  "$(positional_steps "$WHOLE")" \
  "$(has "$STEP1" '- After completion: run `zensu products bootstrap-step <vision-id> 1` (the step is a positional argument, not a `--step` flag)')" \
  "$(has "$STEP2" '- After completion: run `zensu products bootstrap-step <vision-id> 2`')" \
  "$(has "$STEP3" '- After completion: run `zensu products bootstrap-step <vision-id> 3`')" \
  "$(has "$STEP4" '- After completion: run `zensu products bootstrap-step <vision-id> 4` (or `5` if skipping)')" \
  "$(has "$STEP5" '- After completion: run `zensu products bootstrap-step <vision-id> 5`')")"

B13_STORE='3. Run `zensu products vision-create --product <product-id> --title <vision-title> --content-file <plan-file> --source import`. `--title` is required. `--source` accepts only `studio`, `import` or `claude-code`, and the server rejects any other value with HTTP 400; a plan document brought in from outside is an `import`. `--content-file` reads the plan document from its file (up to 256 KiB), so its text never passes through the shell: pass the path of a plan file the user gave.'
B13_HEREDOC="cat >| \"\$f\" <<'ZENSU_TEXT_<hex>'"
inline_content_free() { printf '%s' "$1" | grep -qE -- '--content[ =]' && echo FAIL || echo PASS; }
b13() {
  all \
    "$(has "$1" "$B13_STORE")" \
    "$(has "$1" 'Write a plan the user pasted to a temporary file in the same shell call, through a heredoc whose delimiter is quoted and carries random hex, and remove the file on exit:')" \
    "$(has "$1" 'f="$(mktemp)" || exit 1')" \
    "$(has "$1" "trap 'rm -f \"\$f\"' EXIT")" \
    "$(has "$1" "$B13_HEREDOC")" \
    "$(before "$1" "$B13_HEREDOC" '--content-file "$f" --source import')" \
    "$(has "$1" 'Never write the plan with `echo` or an unquoted heredoc.')" \
    "$(has "$1" 'when the plan names a `zensu` command, write it with the file-write tool to a temporary path outside the project instead, pass that path, and delete the file afterwards.')" \
    "$(has "$1" '`--content-file` needs zensu-cli 0.22.0 or later: when the CLI rejects it as an unknown flag, create no vision, never fall back to `--content`, and ask the user to upgrade.')" \
    "$(inline_content_free "$2")" \
    "$(lacks "$2" '--source kiro')"
}
check "B13 Phase 1 stores the vision from a file with the required --title and --source import, writes a pasted plan through mktemp, a trap and a quoted heredoc or the file-write tool, and never passes the plan inline or uses --source kiro" "$(b13 "$PHASE1" "$WHOLE")"

check "B14 Phase 1 asks for a product type the CLI documents (public|internal|hybrid) and for the vision title --title requires" "$(all \
  "$(has "$PHASE1" "1. Ask the user for their product name, slug, type (public|internal|hybrid), a vision title (offer the plan document's first heading), and the vision/plan document: the path of its file, or its text")" \
  "$(has "$PHASE1" '2. Run `zensu products create --name <name> --slug <slug> --type <public|internal|hybrid>`')" \
  "$(lacks "$WHOLE" 'public_product')" \
  "$(lacks "$WHOLE" 'internal_product')")"

B15_SPLIT="Split XL-effort features using \`zensu subfeatures add <feature-uuid> --title <title>\` or \`zensu features split <feature-uuid> --children '<json>'\` (\`--children\` is a JSON array of \`{\"title\", \"slug\"}\` objects, one per child feature)"
check "B15 Phase 3 Step 1 names the required flags of subfeatures add, features split and features create" "$(all \
  "$(has "$STEP1" "$B15_SPLIT")" \
  "$(has "$STEP1" "Add missing features with \`zensu features create --product <product-id> --component <component-uuid> --title <title>\`: the \`components\` array of \`zensu journeys suggest --product <product-id> --json\` holds each component's \`id\`, and the command takes no priority, so set it afterwards with \`zensu features update <feature-uuid> --priority <low|medium|high|critical>\`")")"

B16_TIERS="3. Run \`zensu tiers set-feature <feature-uuid> --tiers '<json>'\` for each feature. \`--tiers\` is a JSON array that replaces the feature's tier assignments: one \`{\"tierId\": \"<tier-uuid>\", \"gatingType\": \"hard|soft|preview\"}\` entry per tier, with an optional \`tierLimits\` object, where each \`<tier-uuid>\` is a \`data\` entry's \`id\` in \`zensu tiers list --product <product-id> --json\`:"
check "B16 Phase 3 Step 4 names the required flags of tiers create and tiers set-feature and reads the tier UUIDs from tiers list" "$(all \
  "$(has "$STEP4" '2. Run `zensu tiers create --product <product-id> --name <name> --slug <slug> --tier-order <n>` for each tier (`--tier-order` ascending, 1 = the lowest tier: 1, 2, 3...)')" \
  "$(has "$STEP4" "$B16_TIERS")" \
  "$(before "$STEP4" 'zensu tiers create --product <product-id>' 'zensu tiers set-feature <feature-uuid>')")"

check "B17 Phase 3 Step 2 names the required flags of journeys create and journeys step" "$(all \
  "$(has "$STEP2" '- Create approved journeys with `zensu journeys create --product <product-id>`: `--title` (required), `--slug`, `--type` (critical|happy_path|edge_case|error_path|onboarding), `--priority` (critical|high|medium|low), `--persona` (free text)')" \
  "$(has "$STEP2" '- Name the step via `--title` (required)')" \
  "$(has "$STEP2" '- Set step order (1-based sequential) via `--step-order` (required)')")"

check "B18 the CLI table lists tiers list for the tier UUIDs and journeys suggest for the component UUIDs" "$(all \
  "$(has "$CLI_TABLE" '| `zensu tiers list` | 3.4 | Look up the tier UUIDs for `tiers set-feature` |')" \
  "$(has "$CLI_TABLE" '| `zensu journeys suggest` | 3.1, 3.2 | Read the component UUIDs for `features create`; get context for journey suggestions |')")"

check "B19 the bootstrap-step check passes a positional step and fails a --step flag or text without the command, and the shared span check honors every literal it is given" "$(all \
  "$(positional_steps 'Run `zensu products bootstrap-step <vision-id> 2`.')" \
  "$([ "$(positional_steps 'Run `zensu products bootstrap-step <vision-id> --step 2`.')" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(positional_steps "Run \`$LIST_CMD\`.")" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(spans_lack 'Run `zensu products bootstrap-step <vision-id> --step 2`.' '`zensu products bootstrap-step[^`]*`' '--force' '--step')" = FAIL ] && echo PASS || echo FAIL)")"

check "B20 Phase 3 Step 1 asks the user when no listed component fits a feature, after naming where the component UUIDs come from" "$(all \
  "$(has "$STEP1" 'If no listed component fits a feature, ask the user which component to use instead of guessing')" \
  "$(before "$STEP1" "holds each component's \`id\`" 'If no listed component fits a feature')")"

check "B21 the workflow passes free text and JSON as single-quoted arguments, never in double quotes, before Phase 1 runs a command" "$(all \
  "$(has "$WHOLE" '**Free text on the command line.** Titles, names, slugs and personas come from the plan and the user, and `--children`, `--tiers` and `--result` carry JSON built from them.')" \
  "$(has "$WHOLE" 'Pass each such value as one single-quoted argument and write every ')" \
  "$(has "$WHOLE" 'Never put it in double quotes, where the shell runs every backtick span and `$(…)` and expands every `$NAME`.')" \
  "$(has "$WHOLE" 'The plan always goes through a temporary file with `--content-file`, written as Phase 1 step 3 shows; a large decomposition JSON may go the same way with `--result-file`.')" \
  "$(before "$WHOLE" '**Free text on the command line.**' '### Phase 1: Product & Vision Setup')")"

B22_SPACE="Without a plan file, run \`zensu products vision-create --product <product-id> --title '<vision-title>' --content '<plan-document>' --source import\`."
B22_QUOTED="Without a plan file, run \`zensu products vision-create --product <product-id> --title '<vision-title>' --content='<plan-document>' --source import\`."
B22_BARE="Without a plan file, run \`zensu products vision-create --product <product-id> --title '<vision-title>' --content=<plan-document> --source import\`."
b13_refuses() { [ "$(b13 "$PHASE1 $1" "$WHOLE $1")" = FAIL ] && echo PASS || echo FAIL; }
check "B22 B13 passes the shipped Phase 1 and fails it once a line also passes the plan inline, as --content <text>, --content='<text>' or --content=<text>" "$(all \
  "$(b13 "$PHASE1" "$WHOLE")" \
  "$(b13_refuses "$B22_SPACE")" \
  "$(b13_refuses "$B22_QUOTED")" \
  "$(b13_refuses "$B22_BARE")")"

NL='
'
RECIPE_DIR="$(mktemp -d)"
trap 'rm -rf "$RECIPE_DIR"' EXIT
mkdir -p "$RECIPE_DIR/tmp" "$RECIPE_DIR/empty-cli" "$RECIPE_DIR/gate-home" "$RECIPE_DIR/gate-state"
RECIPE_UUID='11111111-2222-3333-4444-555555555555'
P1='# Plan: `true` and $(true) stay literal'
P2="- \$HOME and \${HOME} stay literal, and so does don't"
P3='- "double quotes" and a back\slash stay too'
PLAN_TEXT="$P1$NL$P2$NL$P3"
TITLE_TEXT="The team's \`true\` plan for \$HOME and \$(true)"
TITLE_ARG="$(printf '%s' "$TITLE_TEXT" | sed "s/'/'\\\\''/g")"
RECIPE_STUB='zensu() {
  printf "%s\n" "$*" > "$ARGS_OUT"
  while [ "$#" -gt 1 ]; do
    case "$1" in
      --title) printf "%s\n" "$2" > "$TITLE_OUT" ;;
      --content-file) printf "%s\n" "$2" > "$PATH_OUT"; cat "$2" > "$TEXT_OUT" ;;
    esac
    shift
  done
}
mktemp() { command mktemp "$MKTEMP_DIR/tmp.XXXXXXXX"; }'

phase1_recipe() {
  raw_section '### Phase 1:' '### Phase 2' | awk '{l = $0; sub(/^   /, "", l)} !p && l == "```bash" {p = 1; next} p && l == "```" {exit} p {print l}'
}
fill() {
  R="$1" T="$PLAN_TEXT" A="$TITLE_ARG" U="$RECIPE_UUID" awk '
    function rep(s, from, to,    out, k) {
      out = ""
      while ((k = index(s, from)) > 0) { out = out substr(s, 1, k - 1) to; s = substr(s, k + length(from)) }
      return out s
    }
    BEGIN {
      n = split(ENVIRON["R"], lines, "\n")
      for (i = 1; i <= n; i++) {
        l = lines[i]
        if (l == "<plan-document>") { print ENVIRON["T"]; continue }
        l = rep(l, "<hex>", "5e1c0a7f")
        l = rep(l, "<product-id>", ENVIRON["U"])
        l = rep(l, "<vision-title>", ENVIRON["A"])
        print l
      }
    }'
}
same() { [ -f "$1" ] && [ "$(cat "$1"; printf x)" = "$2${NL}x" ]; }
in_tmp() { case "$1" in "$RECIPE_DIR/tmp/"*) return 0 ;; *) return 1 ;; esac; }
delivers() {
  local f
  rm -f "$RECIPE_DIR/args" "$RECIPE_DIR/text" "$RECIPE_DIR/path" "$RECIPE_DIR/title"
  ZENSU_CONFIG_DIR="$RECIPE_DIR/empty-cli" ZENSU_API_URL=http://127.0.0.1:9 ZENSU_NO_UPDATE_CHECK=1 MKTEMP_DIR="$RECIPE_DIR/tmp" \
    ARGS_OUT="$RECIPE_DIR/args" TEXT_OUT="$RECIPE_DIR/text" PATH_OUT="$RECIPE_DIR/path" TITLE_OUT="$RECIPE_DIR/title" \
    bash -c "$RECIPE_STUB$NL$(fill "$1")" >/dev/null 2>&1 || { echo FAIL; return; }
  [ -f "$RECIPE_DIR/args" ] && [ -f "$RECIPE_DIR/path" ] || { echo FAIL; return; }
  f="$(cat "$RECIPE_DIR/path")"
  same "$RECIPE_DIR/text" "$PLAN_TEXT" && same "$RECIPE_DIR/title" "$TITLE_TEXT" && in_tmp "$f" && [ ! -e "$f" ] || { echo FAIL; return; }
  [ "$(cat "$RECIPE_DIR/args")" = "products vision-create --product $RECIPE_UUID --title $TITLE_TEXT --content-file $f --source import" ] || { echo FAIL; return; }
  echo PASS
}
fails() { [ "$(delivers "$1")" = FAIL ] && echo PASS || echo FAIL; }

B23_RECIPE="$(phase1_recipe)"
check "B23 run with a stub zensu and no network, the Phase 1 recipe hands a plan with backticks, \$NAME, \$(...), quotes and an apostrophe to --content-file byte-exact from a mktemp file it removes on exit, and the single-quoted title arrives unchanged" "$(all \
  "$([ -n "$B23_RECIPE" ] && echo PASS || echo FAIL)" \
  "$(delivers "$B23_RECIPE")")"

b24_recipe() {
  printf '%s\n' "$1" "trap 'rm -f \"\$f\"' EXIT" "cat >| \"\$f\" <<'ZENSU_TEXT_<hex>'" '<plan-document>' 'ZENSU_TEXT_<hex>' \
    "zensu products vision-create --product <product-id> --title '<vision-title>' \\" '  --content-file "$f" --source import'
}
B24_GOOD="$(b24_recipe 'f="$(mktemp)" || exit 1')"
B24_UNQUOTED="$(printf '%s\n' "$B24_GOOD" | sed "s/<<'ZENSU_TEXT_<hex>'/<<ZENSU_TEXT_<hex>/")"
B24_NO_TRAP="$(printf '%s\n' "$B24_GOOD" | grep -v '^trap ')"
B24_INLINE="$(printf '%s\n' "$B24_GOOD" | sed 's/--content-file "\$f"/--content "$(cat "$f")"/')"
B24_FIXED_PATH="$(b24_recipe "f=\"$RECIPE_DIR/fixed.md\"")"
B24_TITLE_DOUBLE="$(printf '%s\n' "$B24_GOOD" | sed "s/--title '<vision-title>'/--title \"<vision-title>\"/")"
check "B24 the recipe check passes a quoted-heredoc recipe and fails an unquoted delimiter, a missing trap, the plan passed inline, a fixed path or a double-quoted title" "$(all \
  "$(delivers "$B24_GOOD")" \
  "$(fails "$B24_UNQUOTED")" \
  "$(fails "$B24_NO_TRAP")" \
  "$(fails "$B24_INLINE")" \
  "$(fails "$B24_FIXED_PATH")" \
  "$(fails "$B24_TITLE_DOUBLE")")"

gate_env() {
  env -u ZENSU_MCP_GATE -u ZENSU_API_URL -u ZENSU_CONFIG -u ZENSU_PLUGIN_ROOT -u CLAUDE_PROJECT_DIR \
    HOME="$RECIPE_DIR/gate-home" TDD_STATE_DIR="$RECIPE_DIR/gate-state" CLAUDE_PLUGIN_ROOT="$PLUGIN_DIR" "$@"
}
gate_rc() {
  CMD="$1" CWD="$RECIPE_DIR" node -e '
    process.stdout.write(JSON.stringify({
      tool_name: "shell",
      session_id: "bootstrap-recipe",
      cwd: process.env.CWD,
      tool_input: { command: process.env.CMD }
    }));
  ' | gate_env bash "$PLUGIN_DIR/hooks/kiro/kiro-shim.sh" pre-bash-zensu-gate.sh >/dev/null 2>&1
  echo "$?"
}
window() {
  gate_env bash "$PLUGIN_DIR/hooks/lib/zensu-log.sh" "$@" --session bootstrap-recipe >/dev/null 2>&1
}
GATE_RECIPE="$(fill "$B23_RECIPE")"
GATE_BEFORE="$(gate_rc "$GATE_RECIPE")"
window --workflow-begin --tools "$TOOLS"
GATE_INSIDE="$(gate_rc "$GATE_RECIPE")"
window --workflow-end
GATE_AFTER="$(gate_rc "$GATE_RECIPE")"
check "B25 the Kiro CLI write-gate denies the Phase 1 recipe outside the skill's workflow window and admits it inside, whatever gate settings the calling shell exports" "$(all \
  "$([ -n "$TOOLS" ] && [ -n "$B23_RECIPE" ] && command -v node >/dev/null 2>&1 && echo PASS || echo FAIL)" \
  "$([ "$GATE_BEFORE" = 2 ] && echo PASS || echo FAIL)" \
  "$([ "$GATE_INSIDE" = 0 ] && echo PASS || echo FAIL)" \
  "$([ "$GATE_AFTER" = 2 ] && echo PASS || echo FAIL)")"

echo "----"
echo "test-bootstrap-skill: $PASS PASS / $FAIL FAIL"
[ "$FAIL" -eq 0 ]
