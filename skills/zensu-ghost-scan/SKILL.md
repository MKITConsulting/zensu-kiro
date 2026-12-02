---
name: zensu-ghost-scan
description: Scan an existing repository to discover undocumented features, then review and import them into Zensu as tracked features with linked tests, docs, and source files. Use as the brownfield entry point when importing an existing codebase whose features are not yet tracked.
---

# /zensu-ghost-scan

Scan an existing repository to discover undocumented features, then review and import them into Zensu as tracked features with linked tests, docs, and source files.

## When to Use

This is the **brownfield** entry point — an existing codebase whose features are not yet tracked.

- Importing an existing codebase into Zensu for the first time
- Discovering undocumented features in a repository
- Linking tests, docs, and source files to newly created features

**Greenfield instead?** No code yet, just a plan/vision doc → use `/zensu-bootstrap`.

**Hybrid (existing code *and* a forward-looking plan doc)?** Run this scan first to import what is built, then create the plan's not-yet-built items as `planned` features. No separate skill; see Phase 6.

## Prerequisites

- Zensu CLI installed (`curl -fsSL https://zensu.dev/install.sh | sh`) and authenticated (`zensu auth login`)
- Authenticated: check with `zensu auth status`
- Product ID known (create one first with `/zensu-bootstrap` if needed)
- Working in the repository root (or a subdirectory)

Every command accepts `--json` for machine-readable output; run `zensu <noun> <verb> --help` for the full flag set.

## Workflow

Execute these phases in order. Present results to the user after each phase and wait for confirmation before proceeding.

**Workflow gate (first + last action).** As the VERY FIRST action, run `bash "$(cat "$HOME/.zensu/plugin-root")/hooks/lib/zensu-log.sh" --workflow-begin --tools "ghost_scan,ghost_apply,ghost_batch_review,create_feature,add_subfeature,create_user_journey,create_journey_step,split_feature,link_test,generate_claude_md"`. This marks the Zensu product workflow active so the CLI write-gate (`hooks.mcpGate`, default-on) recognizes this skill's `zensu ghost apply` / `zensu features create` commands as workflow-driven rather than freelance and does not block them. As the VERY LAST action (after the final phase, or on early exit), run `bash "$(cat "$HOME/.zensu/plugin-root")/hooks/lib/zensu-log.sh" --workflow-end`.

**Free text on the command line.** Titles, slugs, personas and rejection reasons come from the scanned repository and its plan documents, and `--candidates` and `--components` carry JSON built from them; the repository URL and the branch come from the repository too. Pass each such value as one single-quoted argument and write every `'` inside it as `'\''`. Never put it in double quotes, where the shell runs every backtick span and `$(…)` and expands every `$NAME`. The Kiro CLI write-gate reads the whole command line as commands, quoted text and heredoc bodies included, so JSON that names a `zensu` command never goes on it: Phase 3 step 1 sends such JSON, and JSON of 100 KiB or more, through `--candidates-file` by the file-write route, to a temporary path outside the project, deleted afterwards. A `--title`, `--slug`, `--persona` or `--reject-reason` value stays on the command line, so it never names a `zensu` command: describe the command in words instead.

### Phase 1: Setup & Context

1. Confirm the product ID via `zensu products list`
2. Run `zensu features list --product <product-id> --json` to load existing feature slugs. There is no `--compact` flag. The CLI reads every page, so the envelope's `data` array holds the whole catalog: each entry's `slug` is what Phase 2 dedups candidates against, and its `title` is what step 3 shows
3. Show existing features to the user: "These features already exist and will not be suggested again"
4. Run `zensu journeys list --product <product-id>` to load existing journeys for dedup: "These journeys already exist and will not be re-suggested." This feeds the Phase 2b journey-analyst lens and Phase 5.
5. **Resume check:** The CLI has no command that lists scans, so ask whether the user has the id of an earlier scan (`zensu ghost scan` prints it when it creates one, and Phase 3 step 3 shows it). If they name one, run `zensu ghost candidates <scan-id> --product <product-id>` to check it: when any entry's `review_status` is still `pending`, ask the user whether to resume that scan at Phase 4 or start a new scan; when none is pending but an `approved` entry's `created_feature_id` is still null, its candidates were approved and never applied, so offer to resume at Phase 4 step 5 (`ghost apply`); when none is pending and every `approved` entry has a `created_feature_id`, the scan has nothing left to review or apply, so tell the user and go on to step 6. When `zensu ghost candidates` fails, for an unknown id or another product's scan, tell the user that scan cannot be resumed, naming the CLI's error, and go on to step 6. A resumed scan skips Phases 2 and 3, so this session has no Phase 2b draft journeys; Phase 5 step 2 drafts them. Without a scan id, go on to step 6
6. Confirm the repo path and branch

### Phase 2: Repo Analysis & Candidate Extraction

1. Walk the file tree with periodic feedback: "Analyzing auth/ (15 files)... Analyzing users/ (8 files)..."
2. Skip these directories: `vendor/`, `node_modules/`, `dist/`, `.git/`, `__pycache__/`, `.next/`, `build/`, `target/`
3. Identify file types:
   - **Test files:** `*_test.go`, `*.test.ts`, `*.test.tsx`, `test_*.py`, `*_spec.rb`, `*.spec.ts`
   - **Source files:** `*.go`, `*.ts`, `*.tsx`, `*.py`, `*.java`, `*.rs` (excluding test files)
   - **Doc files:** `README*`, `docs/**/*.md`, `*.rst`, `CHANGELOG*`
4. Group files by module/package and extract feature candidates
5. **Populate each candidate's three detection arrays — `detectedSourceFiles`, `detectedTestFiles`, `detectedDocFiles`.** These arrays are the *only* data the scan apply uses to link artifacts — it links exactly what you pass, so an empty array links zero. Never leave `detectedTestFiles` empty by omission: an empty array must mean "globbed and found none," not "skipped." Note: `detectedDocFiles` links **existing** doc files in the repo (READMEs, `docs/*.md`) — it does not generate new documentation. Authoring new wiki docs for discovered features is a separate, code-grounded task: see the plugin's `docs/documentation-guide.md` under the plugin root (the directory named in `~/.zensu/plugin-root`, normally `~/.kiro/zensu`; read the source, never dump feature metadata).
6. **Tests are co-located — glob them per candidate.** Tests live in the same directories as a feature's source files. For each candidate, after collecting `detectedSourceFiles`, glob the test-file patterns from step 3 within those same directories *and* their sibling test dirs (`test/`, `tests/`, `__tests__/`, `spec/`, `specs/`), and assign every match to that candidate's `detectedTestFiles`. A capability feature spanning multiple modules collects tests from all of its source dirs.
7. **Docs are co-located too — glob them per candidate.** Apply the same rigor to docs as to tests: for each candidate, glob the doc-file patterns from step 3 (`README*`, `docs/**/*.md`, `*.rst`, `CHANGELOG*`) in the candidate's source dirs and the repo root, and assign every match to `detectedDocFiles`. Linking existing docs is first-class scan data, not a bonus — an empty `detectedDocFiles` must mean "globbed and found none," not "skipped."
8. **For large repos (>500 files):** Scan only top-level modules, max 3 directory levels deep. Ask the user if a deeper subdirectory scan is desired. Still glob the test and doc dirs at each scanned level — capping breadth must not silently drop tests or docs.
9. Filter candidates against existing features from Phase 1 to avoid duplicates
10. If a candidate matches an existing feature slug, **reuse the exact existing slug** — this enables enrichment during apply
11. Present candidates to the user as a table — do NOT submit yet, let the user review first
12. The user can edit, remove, or add candidates before submission

#### Candidate Quality Rules

**Feature-level, not function-level:**
- Prefer domain-level grouping: `authentication` instead of `auth-login`, `auth-register`, `auth-logout`
- If multiple packages share a domain concept, propose one feature, not several
- Minimum 3 source files for a feature (otherwise likely a utility)
- When in doubt, fewer and broader features — the user can split later with `zensu features split`

**Test-file completeness (treat like the source-file rule, not a bonus):**
- Every candidate that has source files MUST have its co-located tests detected (Phase 2, step 6). Populate `detectedTestFiles` with the same rigor as `detectedSourceFiles`.
- An empty `detectedTestFiles` is acceptable ONLY after globbing the candidate's source dirs confirms genuinely zero tests — never as a default for "didn't look."
- Shared/helper tests that map to no single feature (e.g. `app.controller.spec.ts`, `helpers/*.spec.ts`) may stay unlinked or attach to a shell/account feature — do not force them onto an unrelated candidate.

**Doc-file completeness (treat like the test-file rule, not a bonus):**
- Every candidate MUST have its co-located docs detected (Phase 2, step 7). Populate `detectedDocFiles` with the same rigor as `detectedTestFiles` — the scan apply links exactly what you pass, so an omitted array links zero docs.
- An empty `detectedDocFiles` is acceptable ONLY after globbing the candidate's source dirs + repo root confirms genuinely zero docs — never as a default for "didn't look."
- `detectedDocFiles` links **existing** docs only (READMEs, `docs/*.md`). It never generates new documentation — authoring docs for a feature with zero docs is a separate task flagged in Phase 6 (see `docs/documentation-guide.md` under the plugin root).

**Never create candidates for:**
- CI/CD configuration (`.github/`, `.gitlab-ci.yml`, `Jenkinsfile`)
- Build tooling (`Makefile`, `Dockerfile`, `docker-compose.yml`)
- Linting/formatting (`.eslintrc`, `.prettierrc`, `golangci.yml`)
- IDE settings (`.vscode/`, `.idea/`)
- Package manager locks (`go.sum`, `package-lock.json`, `yarn.lock`)
- Vendor/dependencies (`vendor/`, `node_modules/`)

#### Confidence Score Heuristic

Confidence scores are heuristic estimates, not ML predictions. Use them to prioritize review, not as ground truth.

| Tier | Range | Criteria |
|------|-------|----------|
| High | >= 0.7 | Dedicated tests + clear module boundary (own package) |
| Medium | 0.4-0.7 | Either tests OR docs present, or clear boundary without tests |
| Low | < 0.4 | No tests, no docs, unclear boundary |

Building blocks:
- Dedicated test files: +0.3
- Documentation present: +0.2
- Clear directory boundary (own package/module, >= 3 source files): +0.3
- README mention or config reference: +0.2
- Single file / unclear boundary: -0.2
- Utils/helpers/infrastructure code: -0.3

#### Security Classification

Classify each candidate by **what data the feature itself reads or writes** — not by its
directory name or the product domain. Path is a weak hint; data sensitivity is the rule.
**Never default to `internal` for un-triaged code.** Present each suggestion to the user for
verification.

- `restricted`: handles credentials, keys, secrets, auth config, health data, or
  regulatory-controlled data (key management, auth/session, security tooling, compliance exports).
- `confidential`: directly reads or writes PII, customer business data, financial records, or
  personal data (user profiles, payments, roadmaps, journeys, product/feature data, org
  membership). **This is the bulk of a typical product** — when a feature touches customer data
  and you are unsure between `internal` and `confidential`, choose `confidential`.
- `internal`: requires standard auth but handles **no** PII or secrets — pure infra/ops surfaces
  (health checks, app shell, log viewers, aggregate-only dashboards). A feature that only displays
  aggregated data is `internal` even if a sibling that writes the underlying records is `confidential`.
- `public`: exposes no sensitive data and needs no auth (landing pages, public docs, blog,
  status pages).

If a candidate is genuinely un-triageable at scan time, leave `securityClassification` unset —
the scan apply fails safe to `confidential` (review-gated), never `internal`.

### Phase 2b: Multi-Perspective Deep Analysis (fan-out)

The single-pass walk in Phase 2 is only a **seed**. A lone heuristic pass misses
features that span modules, live behind entry points, or are only legible from
tests, data models, or docs. Augment it — never replace it — with a parallel
fan-out of read-only analysis lenses, then consolidate in this main thread. This
is the house pattern already used by `/zensu-plan-review` and `/zensu-tdd` Phase 6.

1. **Spawn the lenses in ONE parallel batch.** Use the `Agent` tool with
   `agent: Explore` (read-only — the lenses cannot mutate the repo or the
   scan). Each agent gets: the repo path, the Phase 2 seed candidates, the existing
   features (dedup), the existing journeys (dedup, from Phase 1), its single lens
   focus, and the per-lens output schema below. This is the one sanctioned parallel
   batch of the workflow; everything else stays sequential.
2. **Adaptive lens count (cap 12).** Scale the roster to repo size so small repos
   stay cheap and large repos get full coverage:
   - `< 150 files` → ~4 lenses
   - `150–500 files` → ~8 lenses
   - `> 500 files` → up to the full 12
   Core lenses are ALWAYS cast regardless of size: **domain-boundary**,
   **test-mapper**, **journey-analyst**, **docs-coverage**.
3. **Lens roster (up to 12):**

   | Lens | Looks for |
   |------|-----------|
   | domain-boundary | user-facing domains from READMEs + package structure |
   | test-mapper | behaviors from test names/structure → feature clusters; fills `detectedTestFiles` gaps |
   | cross-module capability | features spanning multiple directories |
   | API/entry-point surface | routes, controllers, CLI commands, events, public exports |
   | data-model | schemas, migrations, domain entities |
   | journey-analyst | entry points + personas → ordered user paths → draft journeys |
   | security-surface | auth/crypto/PII → `securityClassification` |
   | config/integration | external integrations, webhooks, env contracts |
   | docs-coverage | README / `docs/**` near each candidate → `detectedDocFiles` + gap flags |
   | perf/runtime | background jobs, caches, queues → infra features |
   | error-handling/observability | logging, metrics, error paths |
   | persona-split | refine journeys per persona (admin vs end-user vs API consumer) |

4. **Per-lens output schema.** Each agent returns: missed features, merge/split
   suggestions, refined boundaries, per-candidate `detectedSourceFiles` /
   `detectedTestFiles` / `detectedDocFiles` additions, doc gaps, and **draft
   journeys** (persona + ordered steps, each with a short step title and the
   candidate slug it references — abstract until
   apply, since `zensu journeys step` needs real feature UUIDs that exist only after
   Phase 4).
5. **Consolidate in this main thread (not a subagent).** Dedup by slug, reuse the
   exact existing slug on a match (enables enrichment during apply), union the three
   detection arrays per slug, and keep grouping feature-level not function-level.
   Carry the merged draft-journey list forward to Phase 5.
6. **No silent caps.** When repo size trims the roster, `log` (tell the user) how
   many lenses ran and which were skipped — a capped scan must read as "capped on
   purpose," never as "covered everything." Same rule when a `> 500 file` repo is
   scanned at reduced breadth.
7. Present the refined candidate table (mark **seed** vs **fan-out** origin) plus a
   draft-journey preview. The user reviews/edits before you submit the scan.

### Phase 3: Create Ghost Scan

1. Run `zensu ghost scan --product <product-id> --repo-url '<url>' --branch '<branch>' --candidates '<json>'`. Each candidate carries its three detection arrays — populate all of them, and never omit `detectedTestFiles` or `detectedDocFiles`:

   ```json
   {
     "slug": "authentication",
     "title": "Authentication",
     "componentSlug": "auth",
     "confidenceScore": 0.8,
     "detectedSourceFiles": ["src/auth/login.ts", "src/auth/session.ts"],
     "detectedTestFiles": ["src/auth/login.test.ts", "src/auth/session.spec.ts"],
     "detectedDocFiles": ["docs/auth.md"],
     "securityClassification": "restricted"
   }
   ```

   Inline `--candidates` suits JSON under 100 KiB that names no `zensu` command. Such JSON may instead go through a temporary file with `--candidates-file`, which spares the `'\''` escaping: write the file in the same shell call, through a heredoc whose delimiter is quoted and carries random hex, and remove it on exit:

   ```bash
   f="$(mktemp)" || exit 1
   trap 'rm -f "$f"' EXIT
   cat >| "$f" <<'ZENSU_TEXT_<hex>'
   <candidates-json>
   ZENSU_TEXT_<hex>
   zensu ghost scan --product <product-id> --repo-url '<url>' --branch '<branch>' \
     --candidates-file "$f"
   ```

   Replace `<hex>` with eight random hex digits, new for each call and the same on both lines. Never write the JSON with `echo` or an unquoted heredoc. Inline `--candidates` and the quoted heredoc above both put the JSON on the command line, which the Kiro CLI write-gate reads as commands and which the host may pass as one argument, capped at 128 KiB on Linux. So JSON that names a `zensu` command, or reaches 100 KiB, takes the file-write route: run `mktemp -d` and keep the private directory it prints, write the JSON to `candidates.json` inside it with the file-write tool, then run in one shell call:

   ```bash
   d='<dir>'
   trap 'rm -f -- "$d/candidates.json"; rmdir -- "$d"' EXIT
   zensu ghost scan --product <product-id> --repo-url '<url>' --branch '<branch>' \
     --candidates-file "$d/candidates.json"
   ```

   `--candidates-file` reads up to 4 MiB. `--components` JSON follows the same rules through `--components-file`: on the file-write route, write it to `components.json` in the same directory, pass `--components-file "$d/components.json"`, and remove it in the same trap.

2. **Pre-submit self-check.** Sum `detectedTestFiles` **and** `detectedDocFiles` across all candidates. If the Phase 2 walk surfaced test or doc files but either sum is 0 — or far below what you saw — the per-candidate mapping is broken: STOP and re-glob each candidate's source dirs (steps 6–7) before submitting. Importing source without its tests or docs understates real maturity and skews release gates.
3. Output: "Scan {scan-id} created with {n} candidates ({x} high, {y} medium, {z} low confidence), {t} tests and {d} docs mapped across candidates. Ready for review. Keep the scan id {scan-id}: Phase 1 step 5 resumes this review from it in a later session."

### Phase 4: Batch Review & Apply

1. Run `zensu ghost candidates <scan-id> --product <product-id>` to load all candidates. It prints a JSON array: each entry's `id` is the candidate's UUID, beside its `candidate_slug`, `candidate_title`, `component_slug`, `confidence_score` and `review_status`
2. Present candidates as a confidence-grouped table; the Status column is each entry's `review_status`:

```
### High Confidence (>= 0.7) — 12 candidates
 # | Slug              | Component  | Status  | Tests | Docs | Source
 1 | auth-login        | auth       | pending | 3     | 1    | 5
 2 | user-profile      | users      | pending | 2     | 1    | 3

### Medium Confidence (0.4-0.7) — 5 candidates
13 | api-middleware     | middleware | pending | 0     | 0    | 4

### Low Confidence (< 0.4) — 3 candidates
18 | config-loader     | infra      | pending | 0     | 0    | 1
```

   **Scan the Tests column before approving.** If it reads 0 for candidates that clearly own source files, the scan missed test detection — do not approve blindly. Return to Phase 2 step 6, re-glob, and re-create the scan. An all-zero Tests column on a repo that has tests is a detection bug, not a property of the code.

   **Scan the Docs column too.** Same rule: if it reads 0 for candidates whose modules ship READMEs or `docs/*.md`, doc detection was skipped — return to Phase 2 step 7, re-glob, and re-create the scan. An all-zero Docs column on a repo that has docs is a detection bug, not a property of the code.

3. Offer batch operations:
   - "Approve all high confidence" — approve all >= 0.7
   - "Reject all low confidence" — reject all < 0.4
   - "Reject specific: #13, #18" — reject individually
   - "Approve all" / "Reject all"
   - "Tell me more about #13" — detail view for individual decision

   Every group operation selects `pending` candidates only. `ghost batch` overwrites a decision made earlier, so on a resumed scan put an already approved or rejected candidate's `id` into `--approve-ids` or `--reject-ids` only when the user explicitly changes that decision.
4. Run `zensu ghost batch <scan-id> --product <product-id>` with `--approve-ids` and `--reject-ids` (JSON arrays of candidate UUIDs) to process all decisions in a single call. Optionally pass `--reject-reason` for the rejected candidates. Each UUID is the `id` of the candidate's step 1 entry: map every row the user picked through its slug (`candidate_slug`), and never pass a row number or a slug.
5. If at least 1 approved: run `zensu ghost apply <scan-id> --product <product-id> --enrich-existing` if the product already has features (check Phase 1 feature list). Omit `--enrich-existing` only for the very first scan on an empty product.
6. Summary: "Scan {scan-id}: {n} features created, {e} features enriched, {m} components created, {t} tests linked, {d} docs linked, {s} source files linked"
7. **Backfilling a scan that missed tests.** If features were already created with zero linked tests, do NOT re-create them. Re-run Phase 2 with co-located test globbing, create a fresh scan that **reuses the exact existing slugs**, approve, and run `zensu ghost apply <scan-id> --product <product-id> --enrich-existing` — apply matches by slug and attaches the newly detected tests to the existing features, no duplicates. This costs ~2 calls per module (scan + apply) instead of one `zensu link test` per test file.

### Phase 5: Journey Discovery & Creation

User journeys are a release gate (journey health), yet a brownfield import never gets
them — close that gap here, **after `zensu ghost apply`**, when the features exist.
This mirrors `/zensu-bootstrap` Step 2.

1. Run `zensu features list --product <product-id> --json` and build a slug → `id`
   map from the just-applied features: each entry's `id` is the feature's UUID,
   written `<feature-uuid>`, the value `zensu journeys step --feature` takes.
2. Take the draft journeys consolidated in Phase 2b. When Phase 2b did not run in
   this session (a resumed scan), draft them now: run the Phase 2b journey-analyst
   lens, plus persona-split when the repo's size calls for it, over the repo and the
   applied features, and tell the user these drafts are new. Resolve each draft step's
   candidate slug to its `<feature-uuid>` via the map. Drop any step whose slug was
   rejected or not applied, and `log` what was dropped (no silent omission).
3. Dedup against the existing journeys loaded in Phase 1 — do not re-propose a
   journey that already exists.
4. Present the proposed journeys as a table (title, persona, ordered steps with
   their step titles → features). The user edits/approves before creation.
5. On approval, mirror the bootstrap mechanic:
   - `zensu journeys suggest --product <product-id>` for product context.
   - `zensu journeys create --product <product-id>` per approved journey (`--title` required,
     `--slug`, `--type` ∈ critical|happy_path|edge_case|error_path|onboarding,
     `--priority` ∈ critical|high|medium|low, `--persona` free text).
   - `zensu journeys step <journey-id> --product <product-id>` per step (`--title` and a 1-based
     `--step-order` are required, `--feature <feature-uuid>`,
     `--interaction-type` ∈ action|navigation|input|validation|output|wait,
     `--critical`).
   - `zensu journeys health --product <product-id> <journey-id>` on each created journey; report weak links to the user.

> **Build-out baseline (automatic, server-side).** Each newly created feature is
> seated at a `v1` "Discovered baseline" automatically by the scan apply — minted
> backend-side (zensu-monorepo #266), no client step here. Backends predating #266
> simply have no baseline; harmless. Features fan out later into deeper revisions
> and subfeatures.

### Phase 6: Summary & Next Steps

1. List created features via `zensu features list --product <product-id> --json` (no `--compact` flag), naming each by its `data` entry's `title` and `slug`.
2. Report counts: features created/enriched, tests linked, docs linked, journeys
   created, and journey-health weak links from Phase 5.
3. **Doc-gap report.** List the created/enriched features with zero docs (empty
   `detectedDocFiles`). Recommend `/zensu-implement` to author code-grounded docs
   for them — ghost-scan links existing docs but never generates new ones
   (`docs/documentation-guide.md` under the plugin root).
4. Recommend next steps:
   - `/zensu-implement` for feature implementation
   - `/zensu-security-review` for security classification
   - `zensu doc claude-md` for an updated CLAUDE.md
5. **Hybrid — capture planned-but-unbuilt features.** If the repo also has a
   forward-looking plan/vision doc, diff it against the features just created. For
   each plan item with no matching feature, run
   `zensu features create --product <product-id> --component <component-uuid> --title '<title>' --status planned`
   (the `components` array of `zensu journeys suggest --product <product-id> --json` holds each
   component's `id`) — these are genuinely unbuilt (no v1 baseline yet; they get one at
   implement-time). This completes the "built + planned" picture that neither a
   pure scan nor a pure bootstrap captures alone. If no listed component fits a plan
   item, ask the user which component to use instead of guessing.

## CLI Commands Used

| Command | Phase | Purpose |
|---------|-------|---------|
| `zensu products list` | 1 | Validate product |
| `zensu features list` | 1, 5, 6 | Load existing features (dedup); map each slug to its `<feature-uuid>` after apply |
| `zensu journeys list` | 1, 5 | Load existing journeys (dedup) |
| `Agent` (`agent: Explore`) | 2b | Parallel read-only analysis lenses (fan-out) |
| `zensu ghost scan` | 3 | Create scan with candidates |
| `zensu ghost candidates` | 1 (resume), 4 | Load candidates |
| `zensu ghost batch` | 4 | Batch approve/reject candidates in one call |
| `zensu ghost apply` | 4 | Apply approved candidates (use `--enrich-existing` if product has features) |
| `zensu journeys suggest` | 5, 6 | Product context for journey suggestions; component UUIDs for `features create` |
| `zensu journeys create` | 5 | Create a discovered journey |
| `zensu journeys step` | 5 | Add ordered steps linking each feature by its `<feature-uuid>` |
| `zensu journeys health` | 5 | Report weak links on created journeys |
| `zensu features create` | 6 | Hybrid: create planned-but-unbuilt features from a forward plan doc |
| `zensu doc claude-md` | 6 | Update CLAUDE.md (optional) |
