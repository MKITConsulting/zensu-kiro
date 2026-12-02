#!/bin/bash
set -u

PLUGIN_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
. "$PLUGIN_DIR/tests/structure/lib/text-checks.sh"
. "$PLUGIN_DIR/tests/structure/lib/recipe-checks.sh"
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
  "$(has "$STEP1" "Remove horizontal/implementation features that shouldn't be tracked with \`zensu features deprecate <feature-uuid> --reason '<reason>'\`")"

positional_steps() { spans_lack "$1" '`zensu products bootstrap-step[^`]*`' '--step'; }

check "B12 every bootstrap-step call passes the step number positionally, never as --step" "$(all \
  "$(positional_steps "$WHOLE")" \
  "$(has "$STEP1" '- After completion: run `zensu products bootstrap-step <vision-id> 1` (the step is a positional argument, not a `--step` flag)')" \
  "$(has "$STEP2" '- After completion: run `zensu products bootstrap-step <vision-id> 2`')" \
  "$(has "$STEP3" '- After completion: run `zensu products bootstrap-step <vision-id> 3`')" \
  "$(has "$STEP4" '- After completion: run `zensu products bootstrap-step <vision-id> 4` (or `5` if skipping)')" \
  "$(has "$STEP5" '- After completion: run `zensu products bootstrap-step <vision-id> 5`')")"

B13_STORE="3. Run \`zensu products vision-create --product <product-id> --title '<vision-title>' --content-file <plan-file> --source import\`. \`--title\` is required. \`--source\` accepts only \`studio\`, \`import\` or \`claude-code\`, and the server rejects any other value with HTTP 400; a plan document brought in from outside is an \`import\`. \`--content-file\` reads the plan document from its file (up to 256 KiB), so its text never passes through the shell: pass the path of a plan file the user gave."
B13_HEREDOC="cat >| \"\$f\" <<'ZENSU_TEXT_<hex>'"
inline_content_free() { printf '%s' "$1" | grep -qE -- '--content[ =]' && echo FAIL || echo PASS; }
B13_ROUTE='The heredoc puts the plan on the command line, which the Kiro CLI write-gate reads as commands and which the host may pass as one argument, capped at 128 KiB on Linux. So a pasted plan that names a `zensu` command, or reaches 100 KiB, takes the file-write route to a temporary path outside the project, deleted afterwards: run `mktemp -d` and keep the private directory it prints, write the plan to `plan.md` inside it with the file-write tool, then run in one shell call:'
B13_ROUTE_TRAP="trap 'rm -f -- \"\$d/plan.md\"; rmdir -- \"\$d\"' EXIT"
b13() {
  all \
    "$(has "$1" "$B13_STORE")" \
    "$(has "$1" 'Write a plan the user pasted to a temporary file in the same shell call, through a heredoc whose delimiter is quoted and carries random hex, and remove the file on exit:')" \
    "$(has "$1" 'f="$(mktemp)" || exit 1')" \
    "$(has "$1" "trap 'rm -f \"\$f\"' EXIT")" \
    "$(has "$1" "$B13_HEREDOC")" \
    "$(before "$1" "$B13_HEREDOC" '--content-file "$f" --source import')" \
    "$(has "$1" 'Never write the plan with `echo` or an unquoted heredoc.')" \
    "$(has "$1" "$B13_ROUTE")" \
    "$(has "$1" "$B13_ROUTE_TRAP")" \
    "$(before "$1" "$B13_ROUTE_TRAP" '--content-file "$d/plan.md" --source import')" \
    "$(lacks "$1" 'reads heredoc text as commands')" \
    "$(has "$1" '`--content-file` needs zensu-cli 0.22.0 or later: when the CLI rejects it as an unknown flag, create no vision, never fall back to `--content`, and ask the user to upgrade.')" \
    "$(inline_content_free "$2")" \
    "$(lacks "$2" '--source kiro')"
}
check "B13 Phase 1 stores the vision from a file with the required --title and --source import, writes a pasted plan through mktemp, a trap and a quoted heredoc, or by the file-write route into a private mktemp -d directory when it names a zensu command or reaches 100 KiB, and never passes the plan inline or uses --source kiro" "$(b13 "$PHASE1" "$WHOLE")"

check "B14 Phase 1 asks for a product type the CLI documents (public|internal|hybrid) and for the vision title --title requires" "$(all \
  "$(has "$PHASE1" "1. Ask the user for their product name, slug, type (public|internal|hybrid), a vision title (offer the plan document's first heading), and the vision/plan document: the path of its file, or its text")" \
  "$(has "$PHASE1" "2. Run \`zensu products create --name '<name>' --slug '<slug>' --type <public|internal|hybrid>\`")" \
  "$(lacks "$WHOLE" 'public_product')" \
  "$(lacks "$WHOLE" 'internal_product')")"

B15_SPLIT="Split XL-effort features using \`zensu subfeatures add <feature-uuid> --title '<title>'\` or \`zensu features split <feature-uuid> --children '<json>'\` (\`--children\` is a JSON array of \`{\"title\", \"slug\"}\` objects, one per child feature)"
check "B15 Phase 3 Step 1 names the required flags of subfeatures add, features split and features create" "$(all \
  "$(has "$STEP1" "$B15_SPLIT")" \
  "$(has "$STEP1" "Add missing features with \`zensu features create --product <product-id> --component <component-uuid> --title '<title>'\`: the \`components\` array of \`zensu journeys suggest --product <product-id> --json\` holds each component's \`id\`, and the command takes no priority, so set it afterwards with \`zensu features update <feature-uuid> --priority <low|medium|high|critical>\`")")"

B16_TIERS="3. Run \`zensu tiers set-feature <feature-uuid> --tiers '<json>'\` for each feature. \`--tiers\` is a JSON array that replaces the feature's tier assignments: one \`{\"tierId\": \"<tier-uuid>\", \"gatingType\": \"hard|soft|preview\"}\` entry per tier, with an optional \`tierLimits\` object, where each \`<tier-uuid>\` is a \`data\` entry's \`id\` in \`zensu tiers list --product <product-id> --json\`:"
check "B16 Phase 3 Step 4 names the required flags of tiers create and tiers set-feature and reads the tier UUIDs from tiers list" "$(all \
  "$(has "$STEP4" "2. Run \`zensu tiers create --product <product-id> --name '<name>' --slug '<slug>' --tier-order <n>\` for each tier (\`--tier-order\` ascending, 1 = the lowest tier: 1, 2, 3...)")" \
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

check "B21 the workflow passes free text and JSON as single-quoted arguments, never in double quotes, before Phase 1 runs a command, hands the plan to --content-file as the user's plan file or a temporary one and a decomposition JSON that names a zensu command or reaches 100 KiB to --result-file, and keeps every --title, --name, --slug, --persona, --description and --reason value and the --children and --tiers JSON free of zensu commands" "$(all \
  "$(has "$WHOLE" 'A `--title`, `--name`, `--slug`, `--persona`, `--description` or `--reason` value, and the `--children` and `--tiers` JSON, stay on the command line, so none of them names a `zensu` command: describe the command in words instead.')" \
  "$(has "$WHOLE" '**Free text on the command line.** Titles, names, slugs, personas, descriptions and deprecation reasons come from the plan and the user, and `--children`, `--tiers` and `--result` carry JSON built from them.')" \
  "$(has "$WHOLE" 'Pass each such value as one single-quoted argument and write every ')" \
  "$(has "$WHOLE" 'Never put it in double quotes, where the shell runs every backtick span and `$(…)` and expands every `$NAME`.')" \
  "$(has "$WHOLE" 'The plan always reaches `--content-file` as a file: the plan file the user gave, or a temporary file written as Phase 1 step 3 shows. The Kiro CLI write-gate reads the whole command line as commands, quoted text and heredoc bodies included, so Phase 2 step 4 sends a decomposition JSON that names a `zensu` command, or reaches 100 KiB, through `--result-file` instead of `--result`.')" \
  "$(lacks "$WHOLE" 'a large decomposition JSON may go the same way')" \
  "$(lacks "$WHOLE" 'The plan always goes through a temporary file')" \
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

recipe_setup
RECIPE_SESSION=bootstrap-recipe
RECIPE_UUID='11111111-2222-3333-4444-555555555555'
P1='# Plan: `true` and $(true) stay literal'
P2="- \$HOME and \${HOME} stay literal, and so does don't"
P3='- "double quotes" and a back\slash stay too'
PLAN_TEXT="$P1$NL$P2$NL$P3"
TITLE_TEXT="The team's \`true\` plan for \$HOME and \$(true)"
TITLE_ARG="$(printf '%s' "$TITLE_TEXT" | sed "s/'/'\\\\''/g")"

ROUTE_DIR=""
fill() {
  fill_recipe "$1" '<plan-document>' "$PLAN_TEXT" \
    '<hex>' 5e1c0a7f '<product-id>' "$RECIPE_UUID" '<vision-title>' "$TITLE_ARG" '<dir>' "$ROUTE_DIR" '<vision-id>' "$RECIPE_UUID"
}
delivers() {
  local f out="$RECIPE_DIR/out"
  run_recipe "$(fill "$1")" || { echo FAIL; return; }
  [ -f "$out/args" ] && [ -f "$out/content-file" ] || { echo FAIL; return; }
  f="$(cat "$out/content-file")"
  same "$out/content-file.text" "$PLAN_TEXT" && same "$out/title" "$TITLE_TEXT" && in_tmp "$f" && [ ! -e "$f" ] || { echo FAIL; return; }
  [ "$(cat "$out/args")" = "products vision-create --product $RECIPE_UUID --title $TITLE_TEXT --content-file $f --source import" ] || { echo FAIL; return; }
  echo PASS
}
fails() { [ "$(delivers "$1")" = FAIL ] && echo PASS || echo FAIL; }

B23_RECIPE="$(fenced_bash '### Phase 1:' '### Phase 2')"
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

GATE_RECIPE="$(fill "$B23_RECIPE")"
GATE_BEFORE="$(gate_rc "$GATE_RECIPE")"
gate_window --workflow-begin --tools "$TOOLS"
GATE_INSIDE="$(gate_rc "$GATE_RECIPE")"
gate_window --workflow-end
GATE_AFTER="$(gate_rc "$GATE_RECIPE")"
check "B25 the Kiro CLI write-gate denies the Phase 1 recipe outside the skill's workflow window and admits it inside, whatever gate settings the calling shell exports" "$(all \
  "$([ -n "$TOOLS" ] && [ -n "$B23_RECIPE" ] && command -v node >/dev/null 2>&1 && echo PASS || echo FAIL)" \
  "$([ "$GATE_BEFORE" = 2 ] && echo PASS || echo FAIL)" \
  "$([ "$GATE_INSIDE" = 0 ] && echo PASS || echo FAIL)" \
  "$([ "$GATE_AFTER" = 2 ] && echo PASS || echo FAIL)")"

PHASE2="$(section '### Phase 2:' '### Phase 3')"
B26_PLAN="$(fenced_bash '### Phase 1:' '### Phase 2' 2)"
B26_RESULT="$(fenced_bash '### Phase 2:' '### Phase 3' 1)"
B26_STEP4="4. Run \`zensu products bootstrap-apply <vision-id> --result '<json>'\` with the structured JSON containing components and features. When that JSON names a \`zensu\` command, or reaches 100 KiB, take the Phase 1 step 3 file-write route instead: write the JSON to \`result.json\` in a fresh \`mktemp -d\` directory with the file-write tool, then run in one shell call:"
B26_RESULT_TRAP="trap 'rm -f -- \"\$d/result.json\"; rmdir -- \"\$d\"' EXIT"
RESULT_TEXT='{"components": [{"name": "Docs", "slug": "docs", "description": "Runs `zensu wiki create`, $(true) and the team'\''s $HOME"}], "features": []}'
plan_route() {
  local out="$RECIPE_DIR/out"
  ROUTE_DIR="$(command mktemp -d "$RECIPE_DIR/tmp/route.XXXXXXXX")" || { echo FAIL; return; }
  printf '%s\n' "$PLAN_TEXT" > "$ROUTE_DIR/plan.md"
  run_recipe "$(fill "$1")" || { echo FAIL; return; }
  [ -f "$out/args" ] && same "$out/content-file.text" "$PLAN_TEXT" && same "$out/title" "$TITLE_TEXT" && [ ! -e "$ROUTE_DIR" ] \
    && [ "$(cat "$out/args")" = "products vision-create --product $RECIPE_UUID --title $TITLE_TEXT --content-file $ROUTE_DIR/plan.md --source import" ] \
    || { echo FAIL; return; }
  echo PASS
}
result_route() {
  local out="$RECIPE_DIR/out"
  ROUTE_DIR="$(command mktemp -d "$RECIPE_DIR/tmp/route.XXXXXXXX")" || { echo FAIL; return; }
  printf '%s\n' "$RESULT_TEXT" > "$ROUTE_DIR/result.json"
  run_recipe "$(fill "$1")" || { echo FAIL; return; }
  [ -f "$out/args" ] && same "$out/result-file.text" "$RESULT_TEXT" && [ ! -e "$ROUTE_DIR" ] \
    && [ "$(cat "$out/args")" = "products bootstrap-apply $RECIPE_UUID --result-file $ROUTE_DIR/result.json" ] || { echo FAIL; return; }
  echo PASS
}
mutant() {
  local m
  m="$(printf '%s\n' "$2" | sed "$3")"
  if [ -n "$2" ] && [ "$m" != "$2" ] && [ "$("$1" "$m")" = FAIL ]; then echo PASS; else echo FAIL; fi
}
check "B26 Phase 2 step 4 sends a decomposition JSON that names a zensu command or reaches 100 KiB to --result-file by the file-write route, and run with a stub zensu both file-write routes hand the file byte-exact and remove it and its mktemp -d directory on exit, failing once the trap, the rmdir or the file flag is gone" "$(all \
  "$(has "$PHASE2" "$B26_STEP4")" \
  "$(has "$B26_RESULT" "$B26_RESULT_TRAP")" \
  "$(has "$PHASE2" '`--result-file` reads up to 4 MiB.')" \
  "$(before "$PHASE2" "$B26_STEP4" '5. Report the created entities')" \
  "$(plan_route "$B26_PLAN")" \
  "$(result_route "$B26_RESULT")" \
  "$(mutant plan_route "$B26_PLAN" '/^trap /d')" \
  "$(mutant plan_route "$B26_PLAN" 's/; rmdir -- "\$d"//')" \
  "$(mutant plan_route "$B26_PLAN" 's|--content-file "\$d/plan.md"|--content "$(cat "$d/plan.md")"|')" \
  "$(mutant result_route "$B26_RESULT" '/^trap /d')" \
  "$(mutant result_route "$B26_RESULT" 's|--result-file "\$d/result.json"|--result "$(cat "$d/result.json")"|')")"

ZPLAN_TEXT="$P1${NL}zensu wiki create --title Notes$NL$P3"
GATE_ZPLAN="$(fill_recipe "$B23_RECIPE" '<plan-document>' "$ZPLAN_TEXT" '<hex>' 5e1c0a7f '<product-id>' "$RECIPE_UUID" '<vision-title>' "$TITLE_ARG")"
GATE_INLINE_RESULT="zensu products bootstrap-apply $RECIPE_UUID --result '$(sq "$RESULT_TEXT")'"
ROUTE_DIR="$RECIPE_DIR/tmp/route.gate"
GATE_PLAN_ROUTE="$(fill "$B26_PLAN")"
GATE_RESULT_ROUTE="$(fill "$B26_RESULT")"
ROUTES_BEFORE="$(gate_rc "$GATE_PLAN_ROUTE")$(gate_rc "$GATE_RESULT_ROUTE")"
gate_window --workflow-begin --tools "$TOOLS"
ROUTES_INSIDE="$(gate_rc "$GATE_PLAN_ROUTE")$(gate_rc "$GATE_RESULT_ROUTE")"
NAMED_INSIDE="$(gate_rc "$GATE_ZPLAN")$(gate_rc "$GATE_INLINE_RESULT")"
gate_window --workflow-end
ROUTES_AFTER="$(gate_rc "$GATE_PLAN_ROUTE")$(gate_rc "$GATE_RESULT_ROUTE")"
check "B27 inside the skill's workflow window the Kiro CLI write-gate denies a heredoc plan and an inline decomposition JSON that name a zensu command the skill does not run, and admits both file-write routes, which it denies outside the window" "$(all \
  "$([ -n "$B26_PLAN" ] && [ -n "$B26_RESULT" ] && echo PASS || echo FAIL)" \
  "$([ "$NAMED_INSIDE" = 22 ] && echo PASS || echo FAIL)" \
  "$([ "$ROUTES_BEFORE" = 22 ] && echo PASS || echo FAIL)" \
  "$([ "$ROUTES_INSIDE" = 00 ] && echo PASS || echo FAIL)" \
  "$([ "$ROUTES_AFTER" = 22 ] && echo PASS || echo FAIL)")"

SKILL_TEXT="$(cat "$SKILL_MD")"
B28_OFF="$(free_text_offenders "$SKILL_TEXT" | sed 's/.*/ [&]/' | tr -d '\n')"
check "B28 every zensu code span and fenced block passes the placeholder after a free-text flag (--title, --name, --slug, --persona, --description, --query, --reason, --reject-reason, --repo-url, --branch, --children, --tiers, --result, --candidates, --components) as one single-quoted argument, never bare or in double quotes${B28_OFF:+ (unquoted:$B28_OFF)}" \
  "$(quoted_free_text "$SKILL_TEXT")"

B29_GOOD="Run \`zensu tiers create --product <product-id> --name '<name>' --slug '<slug>' --tier-order <n>\` and \`env zensu noun verb --repo-url '<url>' --candidates-file <path>\`; a \`--title\`, \`--persona\` or \`--reason\` value stays on the command line."
B29_FENCE="$NL\`\`\`bash${NL}zensu products vision-create --product <product-id> --title <vision-title> \\$NL  --content-file \"\$f\" --source import$NL\`\`\`"
B29_TICK="$NL\`\`\`bash$NL# the \`title\` comes from the plan${NL}zensu products vision-create --product <product-id> --title <vision-title>$NL\`\`\`"
B29_INFO="$NL\`\`\`shell-session$NL\$ zensu noun verb --name <name>$NL\`\`\`"
B29_PAIR="$NL\`\`\`bash$NL# the \`title\` comes from the plan${NL}zensu products vision-create --product <product-id> --title '<vision-title>'$NL\`\`\`${NL}Then store the plan.$NL\`\`\`bash${NL}zensu products vision-create --product <product-id> --title <vision-title>$NL\`\`\`"
B29_OPEN="$NL\`\`\`bash${NL}zensu noun verb --title <title>"
b29_fails() { [ "$(quoted_free_text "$B29_GOOD $1")" = FAIL ] && echo PASS || echo FAIL; }
B29_MISSED=""
for flag in title name slug persona description query reason reject-reason repo-url branch children tiers result candidates components; do
  [ "$(b29_fails "Then run \`zensu noun verb --$flag <value>\`.")" = PASS ] || B29_MISSED="$B29_MISSED [--$flag]"
done
check "B29 the free-text check passes single-quoted placeholders beside bare placeholders of other flags, a -file flag and flag names in prose, and fails a bare placeholder after each free-text flag, an =-joined or double-quoted one, one behind an env prefix or a wrapper, one in a fenced block with a backtick in its body or another info string, one in a fence after such a block, one in a fence that never closes, or text without a single-quoted free-text placeholder${B29_MISSED:+ (missed:$B29_MISSED)}" "$(all \
  "$(quoted_free_text "$B29_GOOD")" \
  "$([ -z "$B29_MISSED" ] && echo PASS || echo FAIL)" \
  "$(b29_fails 'Then run `zensu noun verb --name=<name>`.')" \
  "$(b29_fails 'Then run `zensu noun verb --slug "<slug>"`.')" \
  "$(b29_fails 'Then run `ZENSU_API_URL=<url> zensu noun verb --title <value>`.')" \
  "$(b29_fails 'Then run `env zensu noun verb --title <value>`.')" \
  "$(b29_fails "$B29_FENCE")" \
  "$(b29_fails "$B29_TICK")" \
  "$(b29_fails "$B29_INFO")" \
  "$(b29_fails "$B29_PAIR")" \
  "$(b29_fails "$B29_OPEN")" \
  "$([ "$(quoted_free_text "Run \`$LIST_CMD\`.")" = FAIL ] && echo PASS || echo FAIL)")"

echo "----"
echo "test-bootstrap-skill: $PASS PASS / $FAIL FAIL"
[ "$FAIL" -eq 0 ]
