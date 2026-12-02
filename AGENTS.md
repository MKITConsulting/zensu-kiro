# zensu-kiro Repo Conventions

## Language

**English only.** All code, comments, docs, commit messages, prompts, fixture
content, and pattern alternations must be in English. Exemptions: runtime
`.zensu/` artifacts (local-only, gitignored), the German-token detection lists
in `hooks/user-prompt-tdd-reminder.sh` (mirrors upstream's multilingual
user-preference matching verbatim), and the guard's own word list in
`tests/structure/test-english-only.sh`.

## What this repo is

The Kiro port of the zensu Product Lifecycle Manager plugin. Upstream content
base: `zensu-claude-code` (Claude Code plugin). Engine-adaptation precedent:
`zensu-codex` (OpenAI Codex CLI port). One repo serves BOTH hosts:

- **Kiro IDE (>= 0.9)** installs it as a Power (`POWER.md` at the repo root,
  `steering/` shipped with the Power).
- **Kiro CLI (>= 2.6)** has no native plugin system — `install.sh` copies
  skills, agents, and the hook runtime.

Both hosts drive Zensu through the typed `zensu` CLI, installed separately
(`curl -fsSL https://zensu.dev/install.sh | sh`, then `zensu auth login`); the
hosted MCP server stays live for the web app but is no longer wired into the
plugin.

## Architecture invariants

- `hooks/kiro/kiro-shim.sh` is the only OUTPUT-translation layer: it turns the
  engine-neutral hook outputs into Kiro semantics (deny-JSON to exit 2 + stderr,
  Stop `{"decision":"block"}` passthrough, `additionalContext` to plain stdout)
  and never makes policy decisions itself. INPUT-side Kiro awareness lives in
  the hook scripts as enumerated deltas — re-syncing a hook from upstream
  without re-applying its delta strips Kiro support (the structure tests catch
  it). Hook-level deltas vs upstream:
  - `pre-edit-tdd-reminder.sh` — accepts `write`/`fs_write`/`fsWrite`, extracts
    `tool_input.path`, envelope scan only for `apply_patch`/pathless payloads
    (pinned by `test-gate-kiro-payloads.sh`). Path handling is multi-file: one
    batch classification pass (state/zensu/tmp/other, normalized + realpath)
    feeds the ordered checks state-deny (both modes) → vanilla bypass (frozen
    state flag) → zensu exemption → temp exemption → FSM rules (pinned by
    `test-tdd-vanilla-mode.sh`). The temp exemption lets the file-write route
    for skill free text run in every TDD phase: it covers a path outside the
    project under a temp root — the shell's `$TMPDIR` (else `/tmp`), converted
    with `cygpath` like the payload paths on Git Bash, the macOS per-user temp
    directory (`getconf DARWIN_USER_TEMP_DIR`, where macOS `mktemp -d` writes
    whatever `$TMPDIR` says), `os.tmpdir()` and `/tmp` — whose parent
    directory exists and whose leaf is absent or a regular file with one
    link, so a symlink or hard link into the project stays gated. A path with
    a `..` segment never takes the exemption: the check collapses `..` before
    it resolves links, while the kernel follows a link first (pinned by
    `test-gate-kiro-payloads.sh`, whose link cases skip where the platform
    cannot create links, and which checks on every platform that the macOS
    root stays among the temp roots).
  - `pre-bash-zensu-gate.sh` — the CLI write-gate, wired on the `shell`/
    `execute_bash` tool: parses `zensu <noun> <verb>` invocations from the
    command (anchored on `basename == zensu`), maps each via
    `hooks/lib/zensu-cli-map.sh`, and classifies through the same SoT
    (`hooks/lib/zensu-mcp-tools.sh`) — reads and unknown subcommands pass,
    main-thread mutations are denied unless a skill workflow is active (pinned by
    `test-mcp-gate-kiro-names.sh`).
  - `session-start-capture-sid.sh` — synthesizes a session id when the payload
    carries none and persists `session-id-current.txt` (pinned by
    `test-session-resolution.sh`).
  - `session-start-pulse.sh` — a nonempty `KIRO_HOME` suppresses all writes to
    the shared `$HOME/.zensu/plugin-root`, even when Pulse is disabled or the
    override spells the default directory. Normal unset/empty overrides retain
    pointer initialization and refresh (`test-session-start-pulse.sh`). Keep
    this input-side Kiro delta when re-syncing the upstream hook.
  - `post-review-tdd-delegate.sh` — name-field-first reviewer match for the
    `subagent`/`use_subagent` tool, locked round bump (pinned by
    `test-post-review-delegate.sh`).
  - `post-bash-witness.sh` — reads `tool_response.result`, refuses symlinked
    log targets (pinned by `test-witness-log.sh`).
  - All payload extraction streams via stdin (never env vars — execve limits
    would silently disarm the gates on large payloads; pinned by
    `test-large-payload.sh`).
  Load-bearing host assumption: Kiro hook matchers are EXACT tool-name matches;
  the delegate is intentionally wired under both `subagent` and `use_subagent`,
  the TDD edit reminder under `write`/`fs_write`/`fsWrite`, and the CLI
  write-gate under `shell`/`execute_bash` — a host matching aliases transitively
  would double-fire (the round counter is mutex-locked, but budget would count
  double; re-verify via the diagnostics suite on Kiro upgrades).
- `hooks/lib/*.sh` are upstream copies (plus the port-owned `zensu-runtime.sh`).
  Fix bugs upstream first, then re-sync. **Documented lib deltas** (upstream-sync
  candidates, each pinned by a structure test):
  - `zensu-session.sh` — consults the project-scoped
    `.zensu/state/session-id-current.txt` (written by
    `session-start-capture-sid.sh`) directly after an explicit id and BEFORE
    the Claude-transcript helper: Kiro payloads carry no session id and
    model-shell processes have foreign ancestry, and on mixed machines the
    transcript helper would return live-changing Claude ids
    (`test-session-resolution.sh`).
  - `zensu-tdd-phase.sh` — adds `zensu_rounds_counter_file <session>`, the
    single owner of the rounds-counter path consumed by the delegate's bump,
    `--tdd-begin`'s reset, and the edit gate's state-deny set
    (`test-kiro-shim-stop.sh`). Coupling to mind on upstream re-syncs:
    `--phase`/flag writes are preserve-all (unknown keys survive rebuilds —
    that is what keeps the `vanilla` freeze alive), while
    `_tdd_write_clear_critical` resets an ENUMERATED flag list — any new
    per-session flag added upstream must also be added to that clear list or
    it silently survives `--tdd-reset`; and `zensu_rounds_counter_file`'s
    session-id sanitization must stay character-for-character identical to
    `tdd_state_file`'s, or the counter path diverges from the state-file
    naming and silently leaves the gate's deny set.
  - `zensu-log.sh` — `--tdd-begin` clears the previous chain's terminal flags
    (`implComplete`/`chainDone`/`codeReviewDone`/`selfReviewFixed`), deletes
    the `.stopblocks` budget AND the auto-fix rounds counter, so a second TDD
    chain in the same session re-arms the Stop backstop and starts at round 1;
    value-consuming options fail fast on a missing value instead of hanging
    (`test-kiro-shim-stop.sh`). The vanilla-mode freeze (`--tdd-begin` persists
    the `vanilla` flag per `hooks.tddImplementation` and echoes
    `mode: strict|vanilla`) and the `--mode` query verb are upstream-synced
    behavior, not Kiro deltas (`test-tdd-vanilla-mode.sh`). Open upstream-sync
    candidate (deferred by review, cosmetic): combine the freeze+active writes
    into ONE locked critical section in the state lib and echo the mode from
    the computed value instead of a state re-read — closes a
    concurrent-double-begin echo race; today's two-write sequence stays
    coherent (last-freeze-wins) and both partial-failure branches disarm.
- Hooks are wired in `agents/cli/zensu.json` (Kiro hooks live inside agent
  configs). `agents/cli/zensu-plm.json` intentionally has NO CLI write-gate
  hook — that is the per-agent replacement for upstream's `agent_type` exemption.
- Agent prompt bodies live ONCE in `agents/prompts/*.md`; the IDE variants in
  `agents/ide/*.md` must keep identical bodies (pinned by
  `tests/structure/test-agent-prompt-sync.sh`).
- Convention wording is mirrored on three surfaces — CANONICAL source is
  `steering/zensu-conventions.md`; `agents/prompts/zensu-orchestrator.md`
  (CLI system prompt) and the POWER.md steering section are derived mirrors.
  Update order: steering first, then the two mirrors in the same commit.
- A plugin file that a skill, agent prompt, steering file or POWER.md tells the
  model to read must exist in an installed session: `install.sh` ships it under
  the runtime home at its repo-relative path, and the citation names it under
  the plugin root (the directory named in `~/.zensu/plugin-root`, normally
  `~/.kiro/zensu`). A bare `docs/<name>.md` resolves against the user's project,
  where it does not exist. Installed skills and agents are cited at their
  `~/.kiro/skills/` and `~/.kiro/agents/` locations (pinned by
  `tests/structure/test-shipped-doc-citations.sh`).
- Skill free text that a `zensu` file flag reads goes through a quoted heredoc
  upstream. The Kiro CLI write-gate tracks no quoting: it reads the whole
  command line, quoted arguments and heredoc bodies included, splits it at
  newlines, backticks, parentheses, `$(`, `;`, `|` and `&`, and takes every
  piece that starts with `zensu <noun>` as a command of its own. The host may
  also pass the command line as one argument, which Linux caps at 128 KiB. So
  where free text can name a `zensu` command, or reaches 100 KiB, the port
  takes the file-write route: `mktemp -d` makes a private directory, the
  file-write tool writes the file inside it (the TDD edit gate's temp
  exemption admits that path in every phase), and one shell call runs the
  `zensu` command with the file and removes the file and the directory on exit.
  That holds always for a doc (implement Step 6, M5, M20 and M21 of
  `test-implement-skill.sh`; `docs/documentation-guide.md`, G8 and G10 of
  `test-doc-generation-guidance.sh`), and for a plan or JSON that names a
  command or reaches that size (bootstrap Phases 1 and 2, B13, B21, B26 and B27
  of `test-bootstrap-skill.sh`; ghost-scan Phase 3, G21, G22, G26 and G27 of
  `test-ghost-scan-skill.sh`). A value passed as its own argument, such as a
  title, name, slug, persona, description, or a deprecation or rejection
  reason, and JSON the CLI takes only inline (bootstrap `--children` and
  `--tiers`) stay on the command line, so none of them names a `zensu`
  command: the skill or guide describes such a command in words instead (M5
  of `test-implement-skill.sh`, G8 of `test-doc-generation-guidance.sh`, B21
  and G21). The bootstrap and ghost-scan command examples and the zensu-plm
  prompts single-quote the placeholder of every such value, of every search
  query, and of every inline JSON, repository URL and branch; upstream leaves
  several of them bare or in double quotes (B28, G28 and P17 of
  `test-plm-feature-uuid.sh`), and the zensu-plm prompts state once how to
  write a `'` inside such a value (Important Rule 13, P18).
  An agent with no file-write tool, such as
  `zensu-plm`, runs without the CLI write-gate and keeps the quoted heredoc for
  a doc under 100 KiB (G9 of `test-doc-generation-guidance.sh`). The
  security-review skill keeps the heredoc and words such an operation instead
  (M18 of `test-security-review-skill.sh`). Re-apply this delta when
  re-syncing these files from upstream.

## Version bumps

`VERSION`, `POWER.md` frontmatter `metadata.version`, the README badge, and the
newest `## [X.Y.Z]` CHANGELOG heading MUST carry the same value in the same
commit (`chore(release): bump version to X.Y.Z`). Machine-enforced by
`tests/structure/test-version-sync.sh`. The `Release` workflow bumps all four
together; for a manual hotfix follow the invariant by hand.

## Tests

- `bash tests/run-all.sh` — deterministic suites (CI gate; no network, no API).
- `bash tests/run-promptfoo.sh diagnostics|behavior` — live promptfoo evals
  against a real `kiro-cli` (logged-in or `KIRO_API_KEY`); costs credits; never
  part of the deterministic gate.

## CLI command classification

The plugin drives Zensu through the typed `zensu` CLI (the hosted MCP server
still exists for the web app, but is no longer wired into the plugin). Two
upstream-synced libs work together: `hooks/lib/zensu-mcp-tools.sh` is the single
source of truth for read/mutation classification, and `hooks/lib/zensu-cli-map.sh`
maps each `zensu <noun> <verb>` form to its canonical tool name. When the Zensu
backend gains an operation, classify the tool name AND map its CLI verb upstream,
then re-sync; the CLI write-gate (`pre-bash-zensu-gate.sh`) resolves each command
via the map and default-denies anything not on the read allowlist.
