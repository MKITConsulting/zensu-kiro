#!/bin/bash
set -u

PLUGIN_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
. "$PLUGIN_DIR/tests/structure/lib/text-checks.sh"
. "$PLUGIN_DIR/tests/structure/lib/recipe-checks.sh"
SKILL_MD="$PLUGIN_DIR/skills/zensu-ghost-scan/SKILL.md"

if [ ! -f "$SKILL_MD" ]; then
  check "G1 skills/zensu-ghost-scan/SKILL.md exists" FAIL
  echo "----"
  echo "test-ghost-scan-skill: $PASS PASS / $FAIL FAIL"
  exit 1
fi
check "G1 skills/zensu-ghost-scan/SKILL.md exists" PASS

PHASE1="$(section '### Phase 1:' '### Phase 2')"
PHASE4="$(section '### Phase 4:' '### Phase 5')"
PHASE5="$(section '### Phase 5:' '### Phase 6')"
PHASE6="$(section '### Phase 6:' '## CLI Commands Used')"
CLI_TABLE="$(section '## CLI Commands Used' '')"
WHOLE="$(tr -s '[:space:]' ' ' < "$SKILL_MD")"
LIST_CMD='zensu features list --product <product-id> --json'
STEP_CMD='zensu journeys step <journey-id> --product <product-id>'

check "G2 Phase 5 reads the applied features with --json and maps each draft slug to its <feature-uuid>" "$(all \
  "$(has "$PHASE5" 'close that gap here, **after `zensu ghost apply`**, when the features exist.')" \
  "$(has "$PHASE5" "1. Run \`$LIST_CMD\` and build a slug → \`id\` map from the just-applied features: each entry's \`id\` is the feature's UUID, written \`<feature-uuid>\`, the value \`zensu journeys step --feature\` takes.")" \
  "$(has "$PHASE5" "Resolve each draft step's candidate slug to its \`<feature-uuid>\` via the map.")")"

check "G3 Phase 5 names the required --title and --step-order of zensu journeys step and passes --feature <feature-uuid>, after the feature list is read" "$(all \
  "$(has "$PHASE5" "\`$STEP_CMD\` per step (\`--title\` and a 1-based \`--step-order\` are required, \`--feature <feature-uuid>\`,")" \
  "$(before "$PHASE5" "$LIST_CMD" "$STEP_CMD")" \
  "$(before "$PHASE5" "$LIST_CMD" '`--feature <feature-uuid>`')")"

check "G4 Phase 5 builds no ZEN-ID map, reads no --compact list and passes no bare --feature" "$(all \
  "$(lacks "$PHASE5" 'ZEN-ID')" \
  "$(lacks "$PHASE5" 'ZEN IDs')" \
  "$(lacks "$PHASE5" '--compact')" \
  "$(lacks "$PHASE5" '`--feature`,')" \
  "$(lacks "$WHOLE" 'slug → ZEN-ID')" \
  "$(lacks "$WHOLE" 'to a real `feature_id`')")"

check "G5 the CLI table maps each slug to its <feature-uuid> and links journey steps by it" "$(all \
  "$(has "$CLI_TABLE" '| `zensu features list` | 1, 5, 6 | Load existing features (dedup); map each slug to its `<feature-uuid>` after apply |')" \
  "$(has "$CLI_TABLE" '| `zensu journeys step` | 5 | Add ordered steps linking each feature by its `<feature-uuid>` |')")"

check "G6 Phase 2b keeps draft journeys abstract until apply because journey steps need feature UUIDs" \
  "$(has "$WHOLE" 'since `zensu journeys step` needs real feature UUIDs that exist only after Phase 4')"

G7_GOOD="Run \`$LIST_CMD\`, then \`$STEP_CMD\` per step."
G7_LATE="Run \`$STEP_CMD\` per step, then \`$LIST_CMD\`."
G7_NONE="Run \`$STEP_CMD\` per step."
check "G7 the order check passes list-before-step text and fails a late or a missing list read" "$(all \
  "$(before "$G7_GOOD" "$LIST_CMD" "$STEP_CMD")" \
  "$([ "$(before "$G7_LATE" "$LIST_CMD" "$STEP_CMD")" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(before "$G7_NONE" "$LIST_CMD" "$STEP_CMD")" = FAIL ] && echo PASS || echo FAIL)")"

LIST_SPAN_RE='`zensu features list[^`]*`'
GHOST_SPAN_RE='`zensu ghost (candidates|batch|apply) [^`]*`'
compact_free() { spans_lack "$1" "$LIST_SPAN_RE" '--compact'; }
ghost_product() { spans_have "$1" "$GHOST_SPAN_RE" '--product <product-id>'; }

check "G8 Phase 1 step 2 loads the existing slugs with --json, says there is no --compact flag, and names the fields it reads" \
  "$(has "$PHASE1" "2. Run \`$LIST_CMD\` to load existing feature slugs. There is no \`--compact\` flag. The CLI reads every page, so the envelope's \`data\` array holds the whole catalog: each entry's \`slug\` is what Phase 2 dedups candidates against, and its \`title\` is what step 3 shows")"

check "G9 Phase 6 step 1 lists the features with --json and names the fields it reads" \
  "$(has "$PHASE6" "1. List created features via \`$LIST_CMD\` (no \`--compact\` flag), naming each by its \`data\` entry's \`title\` and \`slug\`.")"

check "G10 no zensu features list command in the skill passes --compact" "$(compact_free "$WHOLE")"

check "G11 every ghost candidates, batch and apply call passes --product, and ghost batch names --approve-ids and --reject-ids" "$(all \
  "$(ghost_product "$WHOLE")" \
  "$(has "$PHASE1" 'If they name one, run `zensu ghost candidates <scan-id> --product <product-id>` to check it')" \
  "$(has "$PHASE4" '1. Run `zensu ghost candidates <scan-id> --product <product-id>` to load all candidates')" \
  "$(has "$PHASE4" '4. Run `zensu ghost batch <scan-id> --product <product-id>` with `--approve-ids` and `--reject-ids` (JSON arrays of candidate UUIDs) to process all decisions in a single call. Optionally pass `--reject-reason` for the rejected candidates.')" \
  "$(has "$PHASE4" '5. If at least 1 approved: run `zensu ghost apply <scan-id> --product <product-id> --enrich-existing` if the product already has features')" \
  "$(has "$PHASE4" 'approve, and run `zensu ghost apply <scan-id> --product <product-id> --enrich-existing` — apply matches by slug')" \
  "$(lacks "$WHOLE" '`--approve`')" \
  "$(lacks "$WHOLE" '`--reject`')")"

check "G12 Phase 5 names the required --title of zensu journeys create and its --type and --priority values" \
  "$(has "$PHASE5" '`zensu journeys create --product <product-id>` per approved journey (`--title` required, `--slug`, `--type` ∈ critical|happy_path|edge_case|error_path|onboarding, `--priority` ∈ critical|high|medium|low, `--persona` free text).')"

check "G13 Phase 6 creates planned features with the required --product, --component and --title and reads the component UUIDs from journeys suggest" "$(all \
  "$(has "$PHASE6" "run \`zensu features create --product <product-id> --component <component-uuid> --title '<title>' --status planned\` (the \`components\` array of \`zensu journeys suggest --product <product-id> --json\` holds each component's \`id\`)")" \
  "$(has "$CLI_TABLE" '| `zensu journeys suggest` | 5, 6 | Product context for journey suggestions; component UUIDs for `features create` |')")"

G14_LIST_OK="Run \`$LIST_CMD\` once."
G14_LIST_BAD='Run `zensu features list --product <product-id> --compact` once.'
G14_GHOST_OK='Run `zensu ghost apply <scan-id> --product <product-id> --enrich-existing`.'
G14_GHOST_BAD='Run `zensu ghost candidates <scan-id>`, then `zensu ghost apply <scan-id> --product <product-id>`.'
check "G14 the span checks pass --json and --product text and fail a --compact list, a ghost command without --product (with or without a positional), or text without the command" "$(all \
  "$(compact_free "$G14_LIST_OK")" \
  "$([ "$(compact_free "$G14_LIST_BAD")" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(compact_free 'Run `zensu ghost scan` once.')" = FAIL ] && echo PASS || echo FAIL)" \
  "$(ghost_product "$G14_GHOST_OK")" \
  "$([ "$(ghost_product "$G14_GHOST_BAD")" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(ghost_product 'Run `zensu ghost apply --enrich-existing`.')" = FAIL ] && echo PASS || echo FAIL)" \
  "$([ "$(ghost_product "$G14_LIST_OK")" = FAIL ] && echo PASS || echo FAIL)")"

check "G15 Phase 4 reads each candidate UUID from the candidates JSON and maps every picked row to it before ghost batch" "$(all \
  "$(has "$PHASE4" "It prints a JSON array: each entry's \`id\` is the candidate's UUID, beside its \`candidate_slug\`, \`candidate_title\`, \`component_slug\`, \`confidence_score\` and \`review_status\`")" \
  "$(has "$PHASE4" "Each UUID is the \`id\` of the candidate's step 1 entry: map every row the user picked through its slug (\`candidate_slug\`), and never pass a row number or a slug.")" \
  "$(before "$PHASE4" "each entry's \`id\` is the candidate's UUID" 'zensu ghost batch <scan-id>')")"

RESUME_CALL='run `zensu ghost candidates <scan-id> --product <product-id>` to check it'
check "G16 the Phase 1 resume check runs only for a scan id the user names, resumes a pending review or an approved scan that was never applied, tells the user and moves on when the scan has nothing left or the candidates call fails, and otherwise moves on" "$(all \
  "$(has "$PHASE1" '5. **Resume check:** The CLI has no command that lists scans, so ask whether the user has the id of an earlier scan (`zensu ghost scan` prints it when it creates one, and Phase 3 step 3 shows it).')" \
  "$(has "$PHASE1" "when any entry's \`review_status\` is still \`pending\`, ask the user whether to resume that scan at Phase 4 or start a new scan;")" \
  "$(has "$PHASE1" "when none is pending but an \`approved\` entry's \`created_feature_id\` is still null, its candidates were approved and never applied, so offer to resume at Phase 4 step 5 (\`ghost apply\`);")" \
  "$(has "$PHASE1" "when none is pending and every \`approved\` entry has a \`created_feature_id\`, the scan has nothing left to review or apply, so tell the user and go on to step 6.")" \
  "$(has "$PHASE1" "When \`zensu ghost candidates\` fails, for an unknown id or another product's scan, tell the user that scan cannot be resumed, naming the CLI's error, and go on to step 6.")" \
  "$(before "$PHASE1" "$RESUME_CALL" 'the scan has nothing left to review or apply')" \
  "$(before "$PHASE1" "$RESUME_CALL" 'When `zensu ghost candidates` fails')" \
  "$(before "$PHASE1" 'When `zensu ghost candidates` fails' 'A resumed scan skips Phases 2 and 3')" \
  "$(has "$PHASE1" 'A resumed scan skips Phases 2 and 3, so this session has no Phase 2b draft journeys; Phase 5 step 2 drafts them. Without a scan id, go on to step 6')" \
  "$(lacks "$PHASE1" 'to check an open scan')")"

check "G17 Phase 6 asks the user when no listed component fits a planned feature, after naming where the component UUIDs come from" "$(all \
  "$(has "$PHASE6" 'If no listed component fits a plan item, ask the user which component to use instead of guessing.')" \
  "$(before "$PHASE6" "holds each component's \`id\`" 'If no listed component fits a plan item')")"

PHASE2B="$(section '### Phase 2b:' '### Phase 3')"
PHASE3="$(section '### Phase 3:' '### Phase 4')"

check "G18 Phase 3 shows the scan id and says to keep it for a resume, and the Phase 4 summary repeats it" "$(all \
  "$(has "$PHASE3" '3. Output: "Scan {scan-id} created with {n} candidates')" \
  "$(has "$PHASE3" 'Ready for review. Keep the scan id {scan-id}: Phase 1 step 5 resumes this review from it in a later session."')" \
  "$(has "$PHASE4" '6. Summary: "Scan {scan-id}: {n} features created')")"

check "G19 Phase 4 shows each candidate's review_status and batches only pending candidates unless the user changes an earlier decision" "$(all \
  "$(has "$PHASE4" "2. Present candidates as a confidence-grouped table; the Status column is each entry's \`review_status\`:")" \
  "$(has "$PHASE4" ' # | Slug | Component | Status | Tests | Docs | Source')" \
  "$(has "$PHASE4" 'Every group operation selects `pending` candidates only.')" \
  "$(has "$PHASE4" "\`ghost batch\` overwrites a decision made earlier, so on a resumed scan put an already approved or rejected candidate's \`id\` into \`--approve-ids\` or \`--reject-ids\` only when the user explicitly changes that decision.")" \
  "$(before "$PHASE4" 'Every group operation selects `pending` candidates only.' '4. Run `zensu ghost batch <scan-id>')")"

check "G20 draft journeys carry step titles the user approves, and a resumed scan drafts its journeys in Phase 5" "$(all \
  "$(has "$PHASE2B" '**draft journeys** (persona + ordered steps, each with a short step title and the candidate slug it references')" \
  "$(has "$PHASE5" 'When Phase 2b did not run in this session (a resumed scan), draft them now: run the Phase 2b journey-analyst lens, plus persona-split when the repo')" \
  "$(has "$PHASE5" 'over the repo and the applied features, and tell the user these drafts are new.')" \
  "$(has "$PHASE5" '4. Present the proposed journeys as a table (title, persona, ordered steps with their step titles → features).')")"

check "G21 the workflow passes free text, JSON, the repository URL and the branch as single-quoted arguments, never in double quotes, before Phase 1 runs a command, sends JSON that names a zensu command or reaches 100 KiB through the file-write route to a temporary path outside the project, deleted afterwards, and keeps every --title, --slug, --persona and --reject-reason value free of zensu commands" "$(all \
  "$(has "$WHOLE" 'A `--title`, `--slug`, `--persona` or `--reject-reason` value stays on the command line, so it never names a `zensu` command: describe the command in words instead.')" \
  "$(has "$WHOLE" '**Free text on the command line.** Titles, slugs, personas and rejection reasons come from the scanned repository and its plan documents, and `--candidates` and `--components` carry JSON built from them; the repository URL and the branch come from the repository too.')" \
  "$(has "$WHOLE" 'Pass each such value as one single-quoted argument and write every ')" \
  "$(has "$WHOLE" 'Never put it in double quotes, where the shell runs every backtick span and `$(…)` and expands every `$NAME`.')" \
  "$(has "$WHOLE" 'The Kiro CLI write-gate reads the whole command line as commands, quoted text and heredoc bodies included, so JSON that names a `zensu` command never goes on it: Phase 3 step 1 sends such JSON, and JSON of 100 KiB or more, through `--candidates-file` by the file-write route, to a temporary path outside the project, deleted afterwards.')" \
  "$(lacks "$WHOLE" 'with `--candidates-file`, written through a heredoc')" \
  "$(lacks "$WHOLE" 'reads heredoc text as commands')" \
  "$(before "$WHOLE" '**Free text on the command line.**' '### Phase 1: Setup & Context')")"

G23_RECIPE="$(fenced_bash '### Phase 3:' '### Phase 4' 1)"
G26_RECIPE="$(fenced_bash '### Phase 3:' '### Phase 4' 2)"
G22_MAIN="1. Run \`zensu ghost scan --product <product-id> --repo-url '<url>' --branch '<branch>' --candidates '<json>'\`."
G22_INTRO="Inline \`--candidates\` suits JSON under 100 KiB that names no \`zensu\` command. Such JSON may instead go through a temporary file with \`--candidates-file\`, which spares the \`'\\''\` escaping: write the file in the same shell call, through a heredoc whose delimiter is quoted and carries random hex, and remove it on exit:"
G22_HEREDOC="cat >| \"\$f\" <<'ZENSU_TEXT_<hex>'"
G22_CALL="zensu ghost scan --product <product-id> --repo-url '<url>' --branch '<branch>' \\"
G22_ROUTE='Inline `--candidates` and the quoted heredoc above both put the JSON on the command line, which the Kiro CLI write-gate reads as commands and which the host may pass as one argument, capped at 128 KiB on Linux. So JSON that names a `zensu` command, or reaches 100 KiB, takes the file-write route: run `mktemp -d` and keep the private directory it prints, write the JSON to `candidates.json` inside it with the file-write tool, then run in one shell call:'
G22_TRAP="trap 'rm -f -- \"\$d/candidates.json\"; rmdir -- \"\$d\"' EXIT"
check "G22 Phase 3 step 1 quotes the repository URL and the branch, keeps inline or heredoc JSON under 100 KiB and free of zensu commands, and sends any other JSON through a file the file-write tool writes in a private mktemp -d directory that one shell call removes on exit" "$(all \
  "$(has "$PHASE3" "$G22_MAIN")" \
  "$(has "$PHASE3" "$G22_INTRO")" \
  "$(has "$PHASE3" 'f="$(mktemp)" || exit 1')" \
  "$(has "$PHASE3" "trap 'rm -f \"\$f\"' EXIT")" \
  "$(has "$PHASE3" "$G22_HEREDOC")" \
  "$(before "$PHASE3" "$G22_HEREDOC" '--candidates-file "$f"')" \
  "$(has "$PHASE3" 'Replace `<hex>` with eight random hex digits, new for each call and the same on both lines.')" \
  "$(has "$PHASE3" 'Never write the JSON with `echo` or an unquoted heredoc.')" \
  "$(has "$PHASE3" "$G22_ROUTE")" \
  "$(lacks "$WHOLE" 'Both ways put the JSON on the command line')" \
  "$(has "$G26_RECIPE" "d='<dir>'")" \
  "$(has "$G26_RECIPE" "$G22_TRAP")" \
  "$(has "$G26_RECIPE" '  --candidates-file "$d/candidates.json"')" \
  "$(has "$G23_RECIPE" "$G22_CALL")" \
  "$(has "$G26_RECIPE" "$G22_CALL")" \
  "$(has "$PHASE3" '`--candidates-file` reads up to 4 MiB. `--components` JSON follows the same rules through `--components-file`: on the file-write route, write it to `components.json` in the same directory, pass `--components-file "$d/components.json"`, and remove it in the same trap.')" \
  "$(lacks "$WHOLE" '--repo-url <url>')" \
  "$(lacks "$WHOLE" '--branch <branch>')" \
  "$(lacks "$WHOLE" '(up to 4 MiB)')" \
  "$(before "$PHASE3" "$G22_MAIN" "$G22_INTRO")" \
  "$(before "$PHASE3" "$G22_INTRO" "$G22_ROUTE")" \
  "$(before "$PHASE3" "$G22_ROUTE" '2. **Pre-submit self-check.**')")"

recipe_setup
RECIPE_SESSION=ghost-scan-recipe
RECIPE_UUID='11111111-2222-3333-4444-555555555555'
URL_TEXT='https://example.test/acme/shop.git#$(true)`true`;true|true&true'
BRANCH_TEXT="feat/it's-\$(true)-\`true\`;true|true&true"
ROUTE_DIR=""
J1='[{"slug": "billing", "title": "The team'\''s `true` billing for $HOME and ${HOME}",'
J2=' "description": "Runs $(true), keeps \"double quotes\" and a back\\slash",'
J3=' "detectedSourceFiles": ["src/billing/invoice.ts"], "detectedTestFiles": [], "detectedDocFiles": []}]'
JSON_TEXT="$J1$NL$J2$NL$J3"

fill() {
  fill_recipe "$1" '<candidates-json>' "$JSON_TEXT" \
    '<hex>' 5e1c0a7f '<product-id>' "$RECIPE_UUID" '<url>' "$(sq "$URL_TEXT")" '<branch>' "$(sq "$BRANCH_TEXT")" '<dir>' "$ROUTE_DIR"
}
args_ok() {
  [ "$(cat "$RECIPE_DIR/out/args")" = "ghost scan --product $RECIPE_UUID --repo-url $URL_TEXT --branch $BRANCH_TEXT --candidates-file $1" ]
}
delivers() {
  local f out="$RECIPE_DIR/out"
  run_recipe "$(fill "$1")" || { echo FAIL; return; }
  [ -f "$out/args" ] && [ -f "$out/candidates-file" ] || { echo FAIL; return; }
  f="$(cat "$out/candidates-file")"
  same "$out/candidates-file.text" "$JSON_TEXT" && same "$out/repo-url" "$URL_TEXT" && same "$out/branch" "$BRANCH_TEXT" \
    && in_tmp "$f" && [ ! -e "$f" ] && args_ok "$f" || { echo FAIL; return; }
  echo PASS
}
route_delivers() {
  local out="$RECIPE_DIR/out"
  ROUTE_DIR="$(command mktemp -d "$RECIPE_DIR/tmp/route.XXXXXXXX")" || { echo FAIL; return; }
  printf '%s\n' "$JSON_TEXT" > "$ROUTE_DIR/candidates.json"
  run_recipe "$(fill "$1")" || { echo FAIL; return; }
  [ -f "$out/args" ] && same "$out/candidates-file.text" "$JSON_TEXT" && same "$out/repo-url" "$URL_TEXT" \
    && same "$out/branch" "$BRANCH_TEXT" && [ ! -e "$ROUTE_DIR" ] && args_ok "$ROUTE_DIR/candidates.json" || { echo FAIL; return; }
  echo PASS
}
mutant() {
  local m
  m="$(printf '%s\n' "$2" | sed "$3")"
  if [ -n "$2" ] && [ "$m" != "$2" ] && [ "$("$1" "$m")" = FAIL ]; then echo PASS; else echo FAIL; fi
}

check "G23 run with a stub zensu and no network, the Phase 3 heredoc recipe hands a candidate JSON with backticks, \$NAME, \${NAME}, \$(...), quotes, an apostrophe and a backslash to --candidates-file byte-exact from a mktemp file it removes on exit, and a repository URL and branch carrying an apostrophe, \$(...), a backtick span, ;, | and & arrive unchanged" "$(all \
  "$([ -n "$G23_RECIPE" ] && echo PASS || echo FAIL)" \
  "$(delivers "$G23_RECIPE")")"

check "G24 the recipe check passes the shipped heredoc recipe and fails it once its heredoc delimiter is unquoted, its trap is gone, the JSON is passed inline, the file sits at a fixed path, or the URL or the branch loses its quotes" "$(all \
  "$(delivers "$G23_RECIPE")" \
  "$(mutant delivers "$G23_RECIPE" "s/<<'ZENSU_TEXT_<hex>'/<<ZENSU_TEXT_<hex>/")" \
  "$(mutant delivers "$G23_RECIPE" '/^trap /d')" \
  "$(mutant delivers "$G23_RECIPE" 's/--candidates-file "\$f"/--candidates "$(cat "$f")"/')" \
  "$(mutant delivers "$G23_RECIPE" "s|^f=\"\$(mktemp)\" .*|f=\"$RECIPE_DIR/fixed.json\"|")" \
  "$(mutant delivers "$G23_RECIPE" "s/'<url>'/<url>/")" \
  "$(mutant delivers "$G23_RECIPE" "s/'<branch>'/<branch>/")")"

TOOLS="$(sed -n 's/.*--workflow-begin --tools "\([^"]*\)".*/\1/p' "$SKILL_MD" | head -1)"
GATE_RECIPE="$(fill "$G23_RECIPE")"
GATE_BEFORE="$(gate_rc "$GATE_RECIPE")"
gate_window --workflow-begin --tools "$TOOLS"
GATE_INSIDE="$(gate_rc "$GATE_RECIPE")"
gate_window --workflow-end
GATE_AFTER="$(gate_rc "$GATE_RECIPE")"
check "G25 the Kiro CLI write-gate denies the Phase 3 heredoc recipe outside the skill's workflow window and admits it inside, whatever gate settings the calling shell exports" "$(all \
  "$([ -n "$TOOLS" ] && [ -n "$G23_RECIPE" ] && command -v node >/dev/null 2>&1 && echo PASS || echo FAIL)" \
  "$([ "$GATE_BEFORE" = 2 ] && echo PASS || echo FAIL)" \
  "$([ "$GATE_INSIDE" = 0 ] && echo PASS || echo FAIL)" \
  "$([ "$GATE_AFTER" = 2 ] && echo PASS || echo FAIL)")"

check "G26 run with a stub zensu and no network, the Phase 3 file-write route hands the file the file-write tool wrote to --candidates-file byte-exact and removes the file and its mktemp -d directory on exit, and the check fails once the trap, the rmdir or the file flag is gone" "$(all \
  "$([ -n "$G26_RECIPE" ] && echo PASS || echo FAIL)" \
  "$(route_delivers "$G26_RECIPE")" \
  "$(mutant route_delivers "$G26_RECIPE" '/^trap /d')" \
  "$(mutant route_delivers "$G26_RECIPE" 's/; rmdir -- "\$d"//')" \
  "$(mutant route_delivers "$G26_RECIPE" 's|--candidates-file "\$d/candidates.json"|--candidates "$(cat "$d/candidates.json")"|')")"

ZJSON_TEXT='[{"slug": "docs", "title": "Docs (zensu wiki create)", "detectedSourceFiles": [], "detectedTestFiles": [], "detectedDocFiles": []}]'
INLINE_CMD="zensu ghost scan --product $RECIPE_UUID --repo-url 'https://example.test/acme/shop.git' --branch 'main' --candidates '$(sq "$ZJSON_TEXT")'"
ROUTE_DIR="$RECIPE_DIR/tmp/route.gate"
GATE_ROUTE="$(fill "$G26_RECIPE")"
ROUTE_BEFORE="$(gate_rc "$GATE_ROUTE")"
gate_window --workflow-begin --tools "$TOOLS"
ROUTE_INSIDE="$(gate_rc "$GATE_ROUTE")"
INLINE_INSIDE="$(gate_rc "$INLINE_CMD")"
gate_window --workflow-end
ROUTE_AFTER="$(gate_rc "$GATE_ROUTE")"
check "G27 inside the skill's workflow window the Kiro CLI write-gate denies inline candidate JSON that names a zensu command the skill does not run, and admits the file-write route, which it denies outside the window" "$(all \
  "$([ -n "$G26_RECIPE" ] && echo PASS || echo FAIL)" \
  "$([ "$INLINE_INSIDE" = 2 ] && echo PASS || echo FAIL)" \
  "$([ "$ROUTE_BEFORE" = 2 ] && echo PASS || echo FAIL)" \
  "$([ "$ROUTE_INSIDE" = 0 ] && echo PASS || echo FAIL)" \
  "$([ "$ROUTE_AFTER" = 2 ] && echo PASS || echo FAIL)")"

SKILL_TEXT="$(cat "$SKILL_MD")"
G28_OFF="$(free_text_offenders "$SKILL_TEXT" | sed 's/.*/ [&]/' | tr -d '\n')"
check "G28 every zensu code span and fenced block passes the placeholder after a free-text flag (--title, --name, --slug, --persona, --description, --query, --reason, --reject-reason, --repo-url, --branch, --children, --tiers, --result, --candidates, --components) as one single-quoted argument, never bare or in double quotes${G28_OFF:+ (unquoted:$G28_OFF)}" \
  "$(quoted_free_text "$SKILL_TEXT")"

echo "----"
echo "test-ghost-scan-skill: $PASS PASS / $FAIL FAIL"
[ "$FAIL" -eq 0 ]
