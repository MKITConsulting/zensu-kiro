#!/bin/bash
set -u

PLUGIN_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
. "$PLUGIN_DIR/tests/structure/lib/text-checks.sh"
. "$PLUGIN_DIR/tests/structure/lib/recipe-checks.sh"
SKILL_MD="$PLUGIN_DIR/docs/documentation-guide.md"
GUIDE="$SKILL_MD"
SCOPE_TITLE='Required doc types (the release gate)'

if [ ! -f "$GUIDE" ]; then
  check "G1 docs/documentation-guide.md exists" FAIL
  echo "----"
  echo "test-doc-generation-guidance: $PASS PASS / $FAIL FAIL"
  exit 1
fi
check "G1 docs/documentation-guide.md exists" PASS

NORM_GUIDE="$(tr -s '[:space:]' ' ' < "$GUIDE")"

G2_BAD=""
grep -qxF -- "## $SCOPE_TITLE" "$GUIDE" || G2_BAD="$G2_BAD missing:heading"
for row in '| unset (`null`, the default) | `user_facing` | `end_user` |' \
  '| `api` | `api_reference` | `developer` |' \
  '| `internal_only` | `adr` | `internal` |' \
  '| `public_facing` | `user_facing` — **plus** `tutorial` when `estimated_effort` ∈ {L, XL} |'; do
  grep -qF -- "$row" "$GUIDE" || G2_BAD="$G2_BAD missing-row:[$row]"
done
[ -z "$G2_BAD" ] && check "G2 the guide owns the feature_scope -> doc_type table under '## $SCOPE_TITLE'" PASS \
  || check "G2 the guide lost part of the feature_scope -> doc_type table:$G2_BAD" FAIL

G3_BAD=""
for rule in 'So the scope picks the type, not the security classification' \
  'a gate that requires docs reports `documentation must be complete before release`' \
  'Read `feature_scope` and `estimated_effort` from `zensu features get <feature-uuid>`' \
  'A response without a `feature_scope` field counts as unset: author `user_facing`' \
  'note that the `tutorial` was skipped for lack of an effort signal' \
  'a type the table does not require for the scope never completes the gate' \
  'with a required doc type from the table above' \
  "Every doc type the feature's \`feature_scope\` requires has its doc (Required doc types)."; do
  printf '%s' "$NORM_GUIDE" | grep -qF -- "$rule" || G3_BAD="$G3_BAD missing-rule:[$rule]"
done
[ -z "$G3_BAD" ] && check "G3 the guide keeps the gate text, the unset-scope and unknown-effort rules, and ties its procedure and checklist to the table" PASS \
  || check "G3 the guide lost a rule of the release-gate table:$G3_BAD" FAIL

G4_BAD=""
for advice in 'usually warrants `internal`' 'Pick the type by what the reader needs'; do
  printf '%s' "$NORM_GUIDE" | grep -qF -- "$advice" && G4_BAD="$G4_BAD [$advice]"
done
[ -z "$G4_BAD" ] && check "G4 the guide picks no doc type by security classification or likely reader" PASS \
  || check "G4 the guide still picks a doc type by classification or reader:$G4_BAD" FAIL

SCOPE_ROW_RE='^\| *(unset[^|]*|`(default|api|internal_only|public_facing)`) *\| *`(user_facing|api_reference|adr|tutorial)`'
scope_rows() {
  grep -rnE --include='*.md' --exclude-dir=plans --exclude-dir=validation -- "$SCOPE_ROW_RE" "$@" 2>/dev/null \
    | grep -vF -- "$GUIDE:"
}
G5_ROWS="$(scope_rows "$PLUGIN_DIR/skills" "$PLUGIN_DIR/agents" "$PLUGIN_DIR/docs" "$PLUGIN_DIR/reference" \
  "$PLUGIN_DIR/steering" "$PLUGIN_DIR/POWER.md" "$PLUGIN_DIR/README.md")"
[ -z "$G5_ROWS" ] && check "G5 no skill, agent, steering, reference or other doc keeps its own feature_scope -> doc_type table" PASS \
  || { printf '%s\n' "$G5_ROWS" | sed 's/^/      /'; check "G5 a copy of the feature_scope -> doc_type table outside the guide" FAIL; }

G6_FIX="$(mktemp -d)"
mkdir -p "$G6_FIX/copy" "$G6_FIX/other"
printf '%s\n' '| `api` | `api_reference` | `developer` |' > "$G6_FIX/copy/SKILL.md"
printf '%s\n' '| `default` | `user_facing` | `end_user` |' > "$G6_FIX/copy/rules.md"
printf '%s\n' '| unset (`null`, the default) | `user_facing` | `end_user` |' > "$G6_FIX/copy/steering.md"
printf '%s\n' '| `api` | REST endpoints | `curl` |' '| `api` | status code, response body |' > "$G6_FIX/other/SKILL.md"
G6_COPY="$(scope_rows "$G6_FIX/copy" | wc -l | tr -d ' ')"
G6_OTHER="$(scope_rows "$G6_FIX/other" | wc -l | tr -d ' ')"
rm -rf "$G6_FIX"
[ "$G6_COPY" = 3 ] && [ "$G6_OTHER" = 0 ] && check "G6 the G5 scan flags planted scope table rows and leaves other api tables alone" PASS \
  || check "G6 the G5 scan missed a planted row or flagged another table (copy=$G6_COPY other=$G6_OTHER)" FAIL

GUIDE_LEAD="Every feature argument in this guide is the feature **UUID**, written \`<feature-uuid>\`: the \`id\` of the feature's entry in \`zensu features list --product <product-id> --json\`. A \`KEY-N\` id or a slug fails with HTTP 400 \`invalid feature id\`."
check "G7 the guide defines <feature-uuid> before its first use and names it on doc gen-context and link docs, never <feature-id>" "$(all \
  "$(has "$NORM_GUIDE" "$GUIDE_LEAD")" \
  "$(before "$NORM_GUIDE" "$GUIDE_LEAD" 'from `zensu features get <feature-uuid>`')" \
  "$(before "$NORM_GUIDE" "$GUIDE_LEAD" '## What a Zensu doc IS')" \
  "$(has "$NORM_GUIDE" '1. **Get the map.** Run `zensu doc gen-context <feature-uuid> --doc-type <type>`')" \
  "$(has "$NORM_GUIDE" '| `zensu doc gen-context <feature-uuid>` | Fetch the context (the map).')" \
  "$(has "$NORM_GUIDE" '| `zensu link docs <feature-uuid>` | Register a doc')" \
  "$(lacks "$NORM_GUIDE" '<feature-id>')")"

G8_ROUTE='4. **Publish.** A doc often names `zensu` commands, and the Kiro CLI write-gate reads the whole command line as commands, quoted text and heredoc bodies included, so the markdown never goes on it. Write it to a temporary path outside the project, deleted afterwards: run `mktemp -d` and keep the private directory it prints, write the markdown to `doc.md` inside it with the file-write tool, then publish in one shell call:'
G8_RECIPE="$(fenced_bash '4. **Publish.**' '## Commands' 1)"
G9_RECIPE="$(fenced_bash '4. **Publish.**' '## Commands' 2)"
G8_CALL="zensu wiki create --product <product-id> --title '<title>' --content-file \"\$d/doc.md\" \\"
G8_FLAGS='  --entity-type feature --entity-id <feature-uuid> --doc-type <doc-type> --audience <audience>'
check "G8 the guide publishes through the wiki create flags the CLI lists, from a file the file-write tool writes in a private mktemp -d directory that one shell call removes on exit, with a single-quoted title that names no zensu command, never inline markdown and never the snake_case wire keys" "$(all \
  "$(has "$NORM_GUIDE" "$G8_ROUTE")" \
  "$(has "$G8_RECIPE" "d='<dir>'")" \
  "$(has "$G8_RECIPE" "trap 'rm -f -- \"\$d/doc.md\"; rmdir -- \"\$d\"' EXIT")" \
  "$(has "$G8_RECIPE" "$G8_CALL")" \
  "$(has "$G8_RECIPE" "$G8_FLAGS")" \
  "$(has "$NORM_GUIDE" '`--content-file` reads the markdown from its file (up to 256 KiB), so its backtick spans, `$` signs and quotes never pass through the shell.')" \
  "$(has "$NORM_GUIDE" "Pass the title as one single-quoted argument and write every \`'\` inside it as \`'\\''\`. The title stays on the command line, so it never names a \`zensu\` command: describe the command in words instead.")" \
  "$(has "$NORM_GUIDE" '| `zensu wiki create` / `zensu wiki update <id>` | Publish authored markdown to the wiki (`--content-file` reads the full markdown from the temporary file step 4 writes). |')" \
  "$(lacks "$NORM_GUIDE" 'reads heredoc text as commands')" \
  "$(lacks "$NORM_GUIDE" 'takes it inline')" \
  "$(lacks "$NORM_GUIDE" 'or `--content` carries')" \
  "$(lacks "$NORM_GUIDE" '--content ')" \
  "$(lacks "$NORM_GUIDE" '--content=')" \
  "$(lacks "$NORM_GUIDE" '`entity_type`')" \
  "$(lacks "$NORM_GUIDE" '`entity_id`')" \
  "$(lacks "$NORM_GUIDE" 'with the markdown `content`')")"

G9_INTRO='An agent with no file-write tool, such as `zensu-plm`, runs without the CLI write-gate, so it writes the markdown through a heredoc in the same shell call instead, whose delimiter is quoted and carries random hex. The heredoc puts the doc on the command line, which the host may pass as one argument, capped at 128 KiB on Linux, so such an agent keeps the doc under 100 KiB:'
check "G9 an agent without a file-write tool, such as zensu-plm, publishes through a mktemp file a quoted random heredoc writes and a trap removes, in the same shell call, after the file-write route and before the link step" "$(all \
  "$(has "$NORM_GUIDE" "$G9_INTRO")" \
  "$(has "$G9_RECIPE" 'f="$(mktemp)" || exit 1')" \
  "$(has "$G9_RECIPE" "trap 'rm -f \"\$f\"' EXIT")" \
  "$(has "$G9_RECIPE" "cat >| \"\$f\" <<'ZENSU_TEXT_<hex>'")" \
  "$(has "$G9_RECIPE" "zensu wiki create --product <product-id> --title '<title>' --content-file \"\$f\" \\")" \
  "$(has "$G9_RECIPE" "$G8_FLAGS")" \
  "$(has "$NORM_GUIDE" 'Replace `<hex>` with eight random hex digits, new for each call and the same on both lines, and never write the doc with `echo` or an unquoted heredoc.')" \
  "$(before "$NORM_GUIDE" "$G8_ROUTE" "$G9_INTRO")" \
  "$(before "$NORM_GUIDE" "$G9_INTRO" 'Then `zensu link docs` to update the feature')")"

recipe_setup
RECIPE_UUID='11111111-2222-3333-4444-555555555555'
FEATURE_UUID='66666666-7777-8888-9999-000000000000'
DOC_TEXT="# Publishing${NL}Run \`zensu wiki create\` (or \$(true)) for the team's \$HOME and \${HOME}${NL}zensu link docs <feature-uuid> --doc-type internal"
TITLE_TEXT="The team's \$HOME guide"
ROUTE_DIR=""
fill() {
  fill_recipe "$1" '<markdown>' "$DOC_TEXT" '<hex>' 5e1c0a7f '<dir>' "$ROUTE_DIR" '<product-id>' "$RECIPE_UUID" \
    '<title>' "$(sq "$TITLE_TEXT")" '<feature-uuid>' "$FEATURE_UUID" '<doc-type>' internal '<audience>' developer
}
want_args() {
  printf '%s' "wiki create --product $RECIPE_UUID --title $TITLE_TEXT --content-file $1 --entity-type feature --entity-id $FEATURE_UUID --doc-type internal --audience developer"
}
route_publishes() {
  local out="$RECIPE_DIR/out"
  ROUTE_DIR="$(command mktemp -d "$RECIPE_DIR/tmp/route.XXXXXXXX")" || { echo FAIL; return; }
  printf '%s\n' "$DOC_TEXT" > "$ROUTE_DIR/doc.md"
  run_recipe "$(fill "$1")" || { echo FAIL; return; }
  [ -f "$out/args" ] && same "$out/content-file.text" "$DOC_TEXT" && same "$out/title" "$TITLE_TEXT" && [ ! -e "$ROUTE_DIR" ] \
    && [ "$(cat "$out/args")" = "$(want_args "$ROUTE_DIR/doc.md")" ] || { echo FAIL; return; }
  echo PASS
}
heredoc_publishes() {
  local f out="$RECIPE_DIR/out"
  run_recipe "$(fill "$1")" || { echo FAIL; return; }
  [ -f "$out/args" ] && [ -f "$out/content-file" ] || { echo FAIL; return; }
  f="$(cat "$out/content-file")"
  same "$out/content-file.text" "$DOC_TEXT" && same "$out/title" "$TITLE_TEXT" && in_tmp "$f" && [ ! -e "$f" ] \
    && [ "$(cat "$out/args")" = "$(want_args "$f")" ] || { echo FAIL; return; }
  echo PASS
}
mutant() {
  local m
  m="$(printf '%s\n' "$2" | sed "$3")"
  if [ -n "$2" ] && [ "$m" != "$2" ] && [ "$("$1" "$m")" = FAIL ]; then echo PASS; else echo FAIL; fi
}
check "G10 run with a stub zensu and no network, both step 4 recipes publish a doc that names zensu commands and carries backticks, \$NAME, \$(...) and an apostrophe byte-exact with its single-quoted title and remove what they wrote, and the check fails once a trap, the rmdir, a file flag or the heredoc quoting is gone" "$(all \
  "$([ -n "$G8_RECIPE" ] && [ -n "$G9_RECIPE" ] && echo PASS || echo FAIL)" \
  "$(route_publishes "$G8_RECIPE")" \
  "$(heredoc_publishes "$G9_RECIPE")" \
  "$(mutant route_publishes "$G8_RECIPE" '/^trap /d')" \
  "$(mutant route_publishes "$G8_RECIPE" 's/; rmdir -- "\$d"//')" \
  "$(mutant route_publishes "$G8_RECIPE" 's|--content-file "\$d/doc.md"|--content "$(cat "$d/doc.md")"|')" \
  "$(mutant heredoc_publishes "$G9_RECIPE" "s/<<'ZENSU_TEXT_<hex>'/<<ZENSU_TEXT_<hex>/")" \
  "$(mutant heredoc_publishes "$G9_RECIPE" '/^trap /d')" \
  "$(mutant heredoc_publishes "$G9_RECIPE" "s/--title '<title>'/--title <title>/")")"

echo "----"
echo "test-doc-generation-guidance: $PASS PASS / $FAIL FAIL"
[ "$FAIL" -eq 0 ]
