#!/bin/bash

PASS=0; FAIL=0
check() {
  local label="$1" cond="$2"
  if [ "$cond" = "PASS" ]; then echo "  PASS  $label"; PASS=$((PASS+1));
  else echo "  FAIL  $label"; FAIL=$((FAIL+1)); fi
}
all() { for v in "$@"; do [ "$v" = PASS ] || { echo FAIL; return; }; done; echo PASS; }
has() { printf '%s' "$1" | grep -qF -- "$2" && echo PASS || echo FAIL; }
lacks() { printf '%s' "$1" | grep -qF -- "$2" && echo FAIL || echo PASS; }
before() {
  T="$1" A="$2" B="$3" awk 'BEGIN {
    i = index(ENVIRON["T"], ENVIRON["A"]); j = index(ENVIRON["T"], ENVIRON["B"])
    print ((i > 0 && j > i) ? "PASS" : "FAIL")
  }'
}

raw_section() {
  awk -v start="$1" -v stop="$2" 'index($0, start) == 1 {p = 1} p && stop != "" && index($0, stop) == 1 {exit} p' "$SKILL_MD"
}
section() { raw_section "$1" "$2" | tr -s '[:space:]' ' '; }

spans_have() {
  local spans literal
  spans="$(printf '%s\n' "$1" | grep -oE -- "$2")"
  [ -n "$spans" ] || { echo FAIL; return; }
  shift 2
  for literal in "$@"; do
    printf '%s\n' "$spans" | grep -qvF -- "$literal" && { echo FAIL; return; }
  done
  echo PASS
}
spans_lack() {
  local spans literal
  spans="$(printf '%s\n' "$1" | grep -oE -- "$2")"
  [ -n "$spans" ] || { echo FAIL; return; }
  shift 2
  for literal in "$@"; do
    printf '%s\n' "$spans" | grep -qF -- "$literal" && { echo FAIL; return; }
  done
  echo PASS
}

export FEATURE_CMD_RE='zensu (features (get|update|status|revision|history|split|merge|deprecate)|subfeatures (add|list|promote)|security (classify|analyze|validate|add-test|review|score|suggest-tests|threat-model)|tiers set-feature|link (test|docs|source)|mocks (create|get|list)|doc gen-context) <[^>]*>'
export PROMOTE_CMD_RE='zensu subfeatures promote <[^>]*> <[^>]*>'
uuid_offenders() { printf '%s\n' "$1" | grep -oE -- "$2" | grep -vE -- " ${3:-<feature-uuid>}\$"; }
uuid_args() {
  local found
  found="$(printf '%s\n' "$1" | grep -oE -- "$2")"
  [ -n "$found" ] && [ -z "$(uuid_offenders "$1" "$2")" ] && echo PASS || echo FAIL
}

FREE_TEXT_FLAG_RE='--(title|name|slug|persona|description|query|reason|reject-reason|repo-url|branch|children|tiers|result|candidates|components)'
CODE_SPAN_RE='`(([A-Za-z_][A-Za-z0-9_]*=[^ `]*|command|builtin|exec|env|sudo|nohup|nice|time) )*zensu [^`]*`'
zensu_code() {
  printf '%s\n' "$1" | awk '{l = $0; sub(/^[ \t]+/, "", l)} l ~ /^```/ {if (f) print b; f = !f; b = ""; next} f {b = b " " l} END {if (f) print b}'
  printf '%s\n' "$1" | awk '{l = $0; sub(/^[ \t]+/, "", l)} l ~ /^```/ {f = !f; next} !f' | tr -s '[:space:]' ' ' | grep -oE -- "$CODE_SPAN_RE"
}
free_text_offenders() { zensu_code "$1" | grep -oE -- "${FREE_TEXT_FLAG_RE}[ =]+\"?<[^>]*>\"?"; }
quoted_free_text() {
  zensu_code "$1" | grep -qE -- "${FREE_TEXT_FLAG_RE}[ =]+'<" && [ -z "$(free_text_offenders "$1")" ] && echo PASS || echo FAIL
}
