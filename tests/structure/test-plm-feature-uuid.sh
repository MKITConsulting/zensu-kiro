#!/bin/bash
set -u

PLUGIN_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
. "$PLUGIN_DIR/tests/structure/lib/text-checks.sh"
PLM_CLI="$PLUGIN_DIR/agents/prompts/zensu-plm.md"
PLM_IDE="$PLUGIN_DIR/agents/ide/zensu-plm.md"

P1_MISSING=""
for f in "$PLM_CLI" "$PLM_IDE"; do
  [ -f "$f" ] || P1_MISSING="$P1_MISSING ${f#"$PLUGIN_DIR"/}"
done
if [ -n "$P1_MISSING" ]; then
  check "P1 both zensu-plm prompts exist (missing:$P1_MISSING)" FAIL
  echo "----"
  echo "test-plm-feature-uuid: $PASS PASS / $FAIL FAIL"
  exit 1
fi
check "P1 both zensu-plm prompts exist" PASS

CLI_WHOLE="$(tr -s '[:space:]' ' ' < "$PLM_CLI")"
IDE_WHOLE="$(tr -s '[:space:]' ' ' < "$PLM_IDE")"
CLI_IDS="$(grep -F -- '**Feature IDs**' "$PLM_CLI" | tr -s '[:space:]' ' ')"
IDE_IDS="$(grep -F -- '**Feature IDs**' "$PLM_IDE" | tr -s '[:space:]' ' ')"
PRODUCTS_CMD='zensu products list --json'
FEATURES_CMD='zensu features list --product <product-id> --json'

RULE='`KEY-N` is the human-facing id only: every CLI feature argument, written `<feature-uuid>` below, takes the feature **UUID** and rejects a `KEY-N` id or slug with HTTP 400 `invalid feature id`; the `--feature` flag of `zensu journeys step` takes the feature UUID too.'
RESOLVE="Resolve \`KEY-N\` → UUID via \`$PRODUCTS_CMD\` (match \`feature_key\`) → \`$FEATURES_CMD\` (match \`number\` or \`slug\`)."
ASK='A slug carries no `KEY`: when the product is not known yet, ask the user which product the slug belongs to. If no entry or more than one matches, ask the user instead of guessing.'
check "P2 the Feature IDs paragraph of both prompts says every <feature-uuid> argument and the journey step --feature flag take the feature UUID, resolves KEY-N through feature_key, then number or slug, and asks instead of guessing" "$(all \
  "$(has "$CLI_IDS" "$RULE")" \
  "$(has "$IDE_IDS" "$RULE")" \
  "$(has "$CLI_IDS" "$RESOLVE")" \
  "$(has "$IDE_IDS" "$RESOLVE")" \
  "$(has "$CLI_IDS" "$ASK")" \
  "$(has "$IDE_IDS" "$ASK")" \
  "$(before "$CLI_IDS" "$PRODUCTS_CMD" "$FEATURES_CMD")" \
  "$(before "$IDE_IDS" "$PRODUCTS_CMD" "$FEATURES_CMD")")"

GET_LINE='- `zensu features get <feature-uuid>` — Get full feature details. The id must be the feature **UUID**; a slug or KEY-N id is rejected with HTTP 400 `invalid feature id`.'
check "P3 the zensu features get line of both prompts says the id must be the feature UUID" "$(all \
  "$(has "$CLI_WHOLE" "$GET_LINE")" \
  "$(has "$IDE_WHOLE" "$GET_LINE")")"

P4_MISSING=""
for c in 'features get' 'features update' 'features status' 'features revision' 'features history' \
  'features split' 'features merge' 'features deprecate' 'subfeatures add' 'subfeatures list' 'subfeatures promote' \
  'link test' 'link docs' 'link source' 'security classify' 'security analyze' 'security validate' 'security add-test' \
  'security review' 'security suggest-tests' 'security threat-model' 'tiers set-feature' 'doc gen-context'; do
  printf '%s' "$CLI_WHOLE" | grep -qF -- "zensu $c <feature-uuid>" || P4_MISSING="$P4_MISSING [prompts: $c]"
  printf '%s' "$IDE_WHOLE" | grep -qF -- "zensu $c <feature-uuid>" || P4_MISSING="$P4_MISSING [ide: $c]"
done
check "P4 every feature-scoped zensu command in both prompts names <feature-uuid>, none <feature-id>, <id> or another placeholder${P4_MISSING:+ (missing:$P4_MISSING)}" "$(all \
  "$(uuid_args "$CLI_WHOLE" "$FEATURE_CMD_RE")" \
  "$(uuid_args "$IDE_WHOLE" "$FEATURE_CMD_RE")" \
  "$([ -z "$P4_MISSING" ] && echo PASS || echo FAIL)" \
  "$(lacks "$CLI_WHOLE" '<feature-id>')" \
  "$(lacks "$IDE_WHOLE" '<feature-id>')")"

check "P5 the status rule and the positional-id rule of both prompts name <feature-uuid>" "$(all \
  "$(has "$CLI_WHOLE" 'Status changes go through `zensu features status <feature-uuid> <new-status>`')" \
  "$(has "$IDE_WHOLE" 'Status changes go through `zensu features status <feature-uuid> <new-status>`')" \
  "$(has "$CLI_WHOLE" 'IDs that are path segments are positional args (e.g. `zensu features get <feature-uuid>`)')" \
  "$(has "$IDE_WHOLE" 'IDs that are path segments are positional args (e.g. `zensu features get <feature-uuid>`)')")"

P6_GOOD='Run `zensu security classify <feature-uuid>`, then `zensu features status <feature-uuid> <new-status>`.'
P6_ID='Run `zensu security classify <feature-uuid>`, then `zensu features revision <id>`.'
P6_KEY='Run `zensu link test <feature-id>` once.'
P6_NONE='Run `zensu security posture <product-id>` once.'
check "P6 the argument check passes <feature-uuid>-only text and fails a <feature-id>, <id> or other placeholder, or text without a feature call" "$(all \
  "$(uuid_args "$P6_GOOD" "$FEATURE_CMD_RE")" \
  "$([ "$(uuid_args "$P6_ID" "$FEATURE_CMD_RE")" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(uuid_args "$P6_KEY" "$FEATURE_CMD_RE")" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(uuid_args "$P6_NONE" "$FEATURE_CMD_RE")" = FAIL ] && echo PASS || echo FAIL)")"

P7_GOOD="Resolve via \`$PRODUCTS_CMD\` → \`$FEATURES_CMD\`."
P7_LATE="Read \`$FEATURES_CMD\`, then \`$PRODUCTS_CMD\`."
P7_NONE="Read \`$FEATURES_CMD\`."
check "P7 the order check passes products-before-features text and fails a late or a missing products read" "$(all \
  "$(before "$P7_GOOD" "$PRODUCTS_CMD" "$FEATURES_CMD")" \
  "$([ "$(before "$P7_LATE" "$PRODUCTS_CMD" "$FEATURES_CMD")" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(before "$P7_NONE" "$PRODUCTS_CMD" "$FEATURES_CMD")" = FAIL ] && echo PASS || echo FAIL)")"

STEP_LINE='- `zensu journeys step <journey-id> --product <id>` — Add a step to a journey (`--title` and `--step-order` required; `--feature` takes the feature **UUID**; `--interaction-type` action|navigation|input|validation|output|wait)'
check "P8 the zensu journeys step line of both prompts says --feature takes the feature UUID" "$(all \
  "$(has "$CLI_WHOLE" "$STEP_LINE")" \
  "$(has "$IDE_WHOLE" "$STEP_LINE")")"

STEP7="7. **After apply, discover user journeys:** map drafted journeys to the new features' UUIDs (each entry's \`id\` in \`$FEATURES_CMD\`) and create them with \`zensu journeys create\` + \`zensu journeys step --feature <feature-uuid>\`, then \`zensu journeys health\`"
check "P9 the ghost-scan pattern of both prompts links each journey step to a feature by the UUID from the feature list" "$(all \
  "$(has "$CLI_WHOLE" "$STEP7")" \
  "$(has "$IDE_WHOLE" "$STEP7")" \
  "$(lacks "$CLI_WHOLE" 'map drafted journeys to the new feature IDs')" \
  "$(lacks "$IDE_WHOLE" 'map drafted journeys to the new feature IDs')")"

LIST_LINE="- \`zensu features list\` — List features (\`--product\` **required**, optional \`--status\` and \`--json\`). With \`--json\` the CLI reads every page and prints one \`{data, total, page, perPage}\` envelope: each \`data\` entry's \`id\` is the feature **UUID**, beside its \`number\`, \`slug\`, \`title\` and \`status\`."
list_line_compact_free() { grep -F -- '- `zensu features list` —' "$1" | grep -qF -- '--compact' && echo FAIL || echo PASS; }
check "P10 the features list line of both prompts names --json and the envelope fields a UUID lookup reads, and no --compact" "$(all \
  "$(has "$CLI_WHOLE" "$LIST_LINE")" \
  "$(has "$IDE_WHOLE" "$LIST_LINE")" \
  "$(list_line_compact_free "$PLM_CLI")" \
  "$(list_line_compact_free "$PLM_IDE")")"

PROMOTE_LINE="- \`zensu subfeatures promote <feature-uuid> <subfeature-uuid>\` — Promote a subfeature to a standalone feature. \`<subfeature-uuid>\` is the child's \`id\` in \`zensu subfeatures list <feature-uuid> --json\`; a slug or \`KEY-N\` id is rejected with HTTP 400 \`invalid subfeature id\`."
check "P11 the subfeatures promote line of both prompts takes the subfeature UUID from the subfeatures list and names the HTTP 400 for anything else" "$(all \
  "$(has "$CLI_WHOLE" "$PROMOTE_LINE")" \
  "$(has "$IDE_WHOLE" "$PROMOTE_LINE")" \
  "$(lacks "$CLI_WHOLE" '<sub-id>')" \
  "$(lacks "$IDE_WHOLE" '<sub-id>')")"

TYPE_TEXT='Optional: `--type` (`public`|`internal`|`hybrid`)'
check "P12 the products create line of both prompts lists the --type values the CLI documents" "$(all \
  "$(has "$CLI_WHOLE" "$TYPE_TEXT")" \
  "$(has "$IDE_WHOLE" "$TYPE_TEXT")" \
  "$(lacks "$CLI_WHOLE" 'public_product')" \
  "$(lacks "$IDE_WHOLE" 'public_product')")"

CREATE_LINE="- \`zensu features create\` — Create a new feature (\`--product\`, \`--component\` and \`--title\` **required**, optional \`--slug\` and \`--status\`). \`--component\` takes a component **UUID**: an \`id\` in the \`components\` array of \`zensu journeys suggest --product <id> --json\`."
HYBRID_CREATE="run \`zensu features create --product <product-id> --component <component-uuid> --title '<title>' --status planned\` — it is genuinely unbuilt"
HYBRID_SOURCE="Each \`<component-uuid>\` is an \`id\` in the \`components\` array of \`zensu journeys suggest --product <product-id> --json\`. If no listed component fits a plan item, ask the user which component to use instead of guessing."
TRIAGE_ROW="**hybrid** — ghost-scan, then \`zensu features create --product <product-id> --component <component-uuid> --title '<title>' --status planned\` for plan items the scan did not match"
RULE8_APPLY='run `zensu ghost apply <scan-id> --product <product-id> --enrich-existing`'
create_flags() { spans_have "$1" '`zensu features create [^`]*`' '--product <product-id>' '--component <component-uuid>' "--title '<title>'"; }
ghost_flags() { spans_have "$1" '`zensu ghost (candidates|batch|apply) [^`]*`' '--product <'; }
check "P13 both prompts run features create with the required --product, --component and --title, name the component UUID source, ask when no component fits, and run every ghost candidates, batch and apply call with --product" "$(all \
  "$(has "$CLI_WHOLE" "$CREATE_LINE")" \
  "$(has "$IDE_WHOLE" "$CREATE_LINE")" \
  "$(has "$CLI_WHOLE" "$HYBRID_CREATE")" \
  "$(has "$IDE_WHOLE" "$HYBRID_CREATE")" \
  "$(has "$CLI_WHOLE" "$HYBRID_SOURCE")" \
  "$(has "$IDE_WHOLE" "$HYBRID_SOURCE")" \
  "$(has "$CLI_WHOLE" "$TRIAGE_ROW")" \
  "$(has "$IDE_WHOLE" "$TRIAGE_ROW")" \
  "$(has "$CLI_WHOLE" "$RULE8_APPLY")" \
  "$(has "$IDE_WHOLE" "$RULE8_APPLY")" \
  "$(create_flags "$CLI_WHOLE")" \
  "$(create_flags "$IDE_WHOLE")" \
  "$(ghost_flags "$CLI_WHOLE")" \
  "$(ghost_flags "$IDE_WHOLE")")"

check "P14 the create and ghost span checks pass complete commands and fail a create without its required flags or with a bare title, a ghost apply without --product, or text without the command" "$(all \
  "$(create_flags "Run \`zensu features create --product <product-id> --component <component-uuid> --title '<title>' --status planned\`.")" \
  "$([ "$(create_flags 'Run `zensu features create --status planned`.')" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(create_flags "Run \`zensu features create --product <product-id> --title '<title>'\`.")" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(create_flags 'Run `zensu features create --product <product-id> --component <component-uuid> --title <title> --status planned`.')" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(create_flags "Run \`$FEATURES_CMD\`.")" = FAIL ] && echo PASS || echo FAIL)" \
  "$(ghost_flags 'Run `zensu ghost apply <scan-id> --product <id> --enrich-existing`.')" \
  "$([ "$(ghost_flags 'Run `zensu ghost apply --enrich-existing`.')" = FAIL ] && echo PASS || echo FAIL)")"

both() { all "$(has "$CLI_WHOLE" "$1")" "$(has "$IDE_WHOLE" "$1")"; }
P15_SUBADD='- `zensu subfeatures add <feature-uuid>` — Add a child feature (`--title` **required**)'
P15_SPLIT="- \`zensu features split <feature-uuid>\` — Split a feature into multiple children (\`--children\` **required**: a JSON array of \`{\"title\", \"slug\"}\` objects, one per child)"
P15_TIERS='- `zensu tiers create --product <id>` — Create a pricing tier (`--name`, `--slug` and `--tier-order` **required**; `--tier-order` ascends from 1, the lowest tier)'
P15_SETF="- \`zensu tiers set-feature <feature-uuid>\` — Assign features to tiers (\`--tiers\` **required**: a JSON array of \`{\"tierId\", \"gatingType\"}\` entries with hard|soft|preview gating; each \`tierId\` is an \`id\` in \`zensu tiers list --product <id> --json\`)"
P15_JOURNEY='- `zensu journeys create --product <id>` — Create a user journey (`--title` **required**; optional `--slug`, `--type`, `--priority` and `--persona`)'
P15_VISION='- `zensu products vision-create` — Store a vision document (`--title` **required**; the document through `--content-file <path>`; `--source` studio|import|claude-code)'
check "P15 the catalog write lines of both prompts name the required flags of subfeatures add, features split, tiers create, tiers set-feature, journeys create and products vision-create" "$(all \
  "$(both "$P15_SUBADD")" \
  "$(both "$P15_SPLIT")" \
  "$(both "$P15_TIERS")" \
  "$(both "$P15_SETF")" \
  "$(both "$P15_JOURNEY")" \
  "$(both "$P15_VISION")")"

P16_APPROVE="- \`zensu ghost approve <scan-id> <candidate-id> --product <id>\` — Approve a single scan candidate; \`<candidate-id>\` is the entry's \`id\` in \`zensu ghost candidates <scan-id> --product <id>\`, never a slug or a row number"
P16_REJECT="- \`zensu ghost reject <scan-id> <candidate-id> --product <id>\` — Reject a single scan candidate; \`<candidate-id>\` is the entry's \`id\` in \`zensu ghost candidates <scan-id> --product <id>\`, never a slug or a row number"
P16_BATCH="- \`zensu ghost batch <scan-id> --product <id>\` — Batch approve/reject candidates (\`--approve-ids\` and \`--reject-ids\`: JSON arrays of candidate UUIDs, each an entry's \`id\` in \`zensu ghost candidates\`; optional \`--reject-reason\`)"
check "P16 both prompts name the candidate UUID source on ghost approve, reject and batch, and the hybrid step single-quotes the plan title" "$(all \
  "$(both "$P16_APPROVE")" \
  "$(both "$P16_REJECT")" \
  "$(both "$P16_BATCH")" \
  "$(both "Pass the plan item's title as one single-quoted argument and write every ")" \
  "$(both 'never put it in double quotes, where the shell runs every backtick span and `$(…)` and expands every `$NAME`.')")"

CLI_TEXT="$(cat "$PLM_CLI")"
IDE_TEXT="$(cat "$PLM_IDE")"
P17_OFF="$({ free_text_offenders "$CLI_TEXT"; free_text_offenders "$IDE_TEXT"; } | sed 's/.*/ [&]/' | tr -d '\n')"
check "P17 every zensu code span and fenced block of both prompts passes the placeholder after a free-text flag as one single-quoted argument, never bare or in double quotes${P17_OFF:+ (unquoted:$P17_OFF)}" "$(all \
  "$(quoted_free_text "$CLI_TEXT")" \
  "$(quoted_free_text "$IDE_TEXT")")"

P18_RULE="13. **Free text is one single-quoted argument.** Titles, names, slugs, personas, descriptions, reasons and search queries come from the user, the plan and the scanned repository. Pass each such value as one single-quoted argument, as the commands above show, and write every \`'\` inside it as \`'\\''\`; never put it in double quotes, where the shell runs every backtick span and \`\$(…)\` and expands every \`\$NAME\`."
check "P18 both prompts state as Important Rule 13 that every free-text value, a search query included, is one single-quoted argument with every ' written as '\\'' and never double-quoted" "$(both "$P18_RULE")"

echo "----"
echo "test-plm-feature-uuid: $PASS PASS / $FAIL FAIL"
[ "$FAIL" -eq 0 ]
