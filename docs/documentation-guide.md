# Documentation Guide

How to generate feature/component documentation in Zensu so it is **grounded in
the actual source code**, correctly typed, and useful — not a restatement of
feature metadata.

This is the single source of truth referenced by `agents/prompts/zensu-plm.md`,
`skills/zensu-implement/SKILL.md`, and `skills/zensu-ghost-scan/SKILL.md`. Read it before
creating any wiki page or linked doc.

Every feature argument in this guide is the feature **UUID**, written
`<feature-uuid>`: the `id` of the feature's entry in
`zensu features list --product <product-id> --json`. A `KEY-N` id or a slug fails
with HTTP 400 `invalid feature id`.

## What a Zensu doc IS

A Zensu doc explains **real behavior, read from the real source files** — actual
endpoints, function signatures, request/response shapes, config keys, error
codes, data flow. It is written for a specific **audience** and a specific
**doc type** (see below).

`zensu doc gen-context` returns the **map, not the territory**: the feature
title, description, `detectedSourceFiles` paths, security posture, tiers,
journeys, and symbol metadata. It tells you *which* files matter and *what*
security/tier constraints apply. It does **not** contain the source code. You
must open and read those files yourself before writing.

The agent has filesystem access. Reading the real source produces docs that are
*better* than the backend's frontend-only generator (which sees only extracted
symbol metadata, never full source).

## Anti-pattern (forbidden): the metadata dump

The failure this guide exists to prevent: condensing
`zensu doc gen-context` metadata straight into Markdown without reading any
source. It produces generic, templated pages that just re-list feature
attributes — e.g.:

```
## Purpose
<feature.description verbatim>
## Source files
<detectedSourceFiles paths, nothing about what they do>
## Security
Classification: confidential · Security score: 5.5
## Notes / Integrations
Priority high, status planned. Reference docs: …/README.md
```

This is **not documentation** — it is the feature record reformatted. Never
publish it. If you have not opened the source files, you are not ready to write.

## Doc types

Canonical set (8). The **Focus** column is the authoritative description of what
each type must contain — it mirrors the backend doc generator verbatim.

| `doc_type`      | audience            | Focus |
|-----------------|---------------------|-------|
| `user_facing`   | `end_user`          | How end users interact with this feature. Usage examples, prerequisites, step-by-step instructions. |
| `api_reference` | `developer`         | API endpoints, request/response formats, authentication, error codes, integration examples. |
| `tutorial`      | `developer`         | Step-by-step instructions through a concrete task. Prerequisites, expected outcomes, troubleshooting tips. |
| `adr`           | `internal`          | The architectural decision, context, alternatives considered, consequences. ADR format: Status, Context, Decision, Consequences. |
| `release_notes` | `end_user`          | What changed: new features, improvements, bug fixes, breaking changes, migration steps. |
| `internal`      | `internal`          | Architecture decisions, data flow, component interactions, configuration, dependencies, known limitations. |
| `migration_guide` | `developer`       | Breaking changes, step-by-step migration, database migrations, rollback procedures, verification steps. |
| `overview`      | `developer`         | High-level overview of the component/feature: responsibilities, contained features, architecture, API surface. |

Audiences: `end_user`, `developer`, `admin`, `internal`.

## Required doc types (the release gate)

The release gate counts a feature's docs as complete (`docs_complete`) only once
every doc type its `feature_scope` requires has a linked, current doc; until then
a gate that requires docs reports `documentation must be complete before release`.
So the scope picks the type, not the security classification, the kind of code or
the reader who seems likely. Read `feature_scope` and `estimated_effort` from
`zensu features get <feature-uuid>` and author one doc per required type, for the
audience the table gives it:

| `feature_scope` | Required `doc_type`(s) | Audience |
|---|---|---|
| unset (`null`, the default) | `user_facing` | `end_user` |
| `api` | `api_reference` | `developer` |
| `internal_only` | `adr` | `internal` |
| `public_facing` | `user_facing` — **plus** `tutorial` when `estimated_effort` ∈ {L, XL} | `user_facing`→`end_user`; `tutorial`→`developer` |

A response without a `feature_scope` field counts as unset: author `user_facing`
and say so. When a `public_facing` feature's `estimated_effort` is unknown, author
the `user_facing` doc and note that the `tutorial` was skipped for lack of an effort
signal; do not guess. A confidential backend feature with an unset scope still
needs `user_facing`. An `internal` or `api_reference` doc may be worth writing
beside it, but a type the table does not require for the scope never completes the
gate.

## Procedure (read-source-first)

1. **Get the map.** Run `zensu doc gen-context <feature-uuid> --doc-type <type>`
   with a required doc type from the table above. Note the `detectedSourceFiles`,
   symbols, security posture, tiers, and journeys.
2. **Read the territory.** Open the source files named in the context (Read /
   Grep). For `api_reference`, find the real route definitions and DTOs; for
   `internal`, trace the data flow across the files; for `user_facing`, find the
   real entry points and config the user touches.
3. **Author, grounded in code.** Write Markdown that cites real symbols,
   signatures, endpoints, and behavior — matched to the doc type's Focus and the
   audience. No invented APIs; if you did not see it in the source, do not claim
   it.
4. **Publish.** A doc often names `zensu` commands, and the Kiro CLI write-gate
   reads the whole command line as commands, quoted text and heredoc bodies
   included, so the markdown never goes on it. Write it to a temporary path
   outside the project, deleted afterwards: run `mktemp -d` and keep the private
   directory it prints, write the markdown to `doc.md` inside it with the
   file-write tool, then publish in one shell call:

   ```bash
   d='<dir>'
   trap 'rm -f -- "$d/doc.md"; rmdir -- "$d"' EXIT
   zensu wiki create --product <product-id> --title '<title>' --content-file "$d/doc.md" \
     --entity-type feature --entity-id <feature-uuid> --doc-type <doc-type> --audience <audience>
   ```

   `--content-file` reads the markdown from its file (up to 256 KiB), so its
   backtick spans, `$` signs and quotes never pass through the shell. Pass the
   title as one single-quoted argument and write every `'` inside it as `'\''`.
   The title stays on the command line, so it never names a `zensu` command:
   describe the command in words instead.

   An agent with no file-write tool, such as `zensu-plm`, runs without the CLI
   write-gate, so it writes the markdown through a heredoc in the same shell
   call instead, whose delimiter is quoted and carries random hex. The heredoc
   puts the doc on the command line, which the host may pass as one argument,
   capped at 128 KiB on Linux, so such an agent keeps the doc under 100 KiB:

   ```bash
   f="$(mktemp)" || exit 1
   trap 'rm -f "$f"' EXIT
   cat >| "$f" <<'ZENSU_TEXT_<hex>'
   <markdown>
   ZENSU_TEXT_<hex>
   zensu wiki create --product <product-id> --title '<title>' --content-file "$f" \
     --entity-type feature --entity-id <feature-uuid> --doc-type <doc-type> --audience <audience>
   ```

   Replace `<hex>` with eight random hex digits, new for each call and the same
   on both lines, and never write the doc with `echo` or an unquoted heredoc.

   Then `zensu link docs` to update the feature's docs score. Use
   `zensu link docs` alone (no wiki page) only for docs that already live in the
   repo or at an external URL.

## Commands

| Command | Role |
|---------|------|
| `zensu doc gen-context <feature-uuid>` | Fetch the context (the map). Read the named source before writing. |
| `zensu wiki create` / `zensu wiki update <id>` | Publish authored markdown to the wiki (`--content-file` reads the full markdown from the temporary file step 4 writes). |
| `zensu link docs <feature-uuid>` | Register a doc (file path / external URL) against a feature; updates the docs score. |

The rich `POST /api/features/{id}/docs/generate` streaming LLM path is
**frontend-only** — it is not exposed as a `zensu` command. Agents do not call
it; they self-author from real source per the procedure above.

## Quality checklist

Before publishing, confirm:

- [ ] I opened and read the `detectedSourceFiles` — not just their paths.
- [ ] Content cites real signatures / endpoints / config / behavior from those files.
- [ ] It matches the doc type's Focus and is written for the stated audience.
- [ ] It is not the anti-pattern (a reformatted feature record).
- [ ] `doc_type` and `audience` are from the canonical sets above.
- [ ] Every doc type the feature's `feature_scope` requires has its doc (Required doc types).
