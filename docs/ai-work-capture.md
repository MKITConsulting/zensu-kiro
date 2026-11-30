# Automatic work capture

## Recover a blocked local receipt

Recovery never uploads a report, accepts a result, repairs attribution or changes
server history. Run these commands in the affected worktree with the exact
capture key supplied by its plugin; do not borrow another conversation's key.

```sh
zensu ai-work recover --session <capture-key>
zensu ai-work recover --session <capture-key> --archive <active-receipt-sha256> --confirm
zensu ai-work recover --session <capture-key> --restore <archived-receipt-sha256> --confirm
```

Inspection is offline and returns the active receipt digest, its reason and the
same session's archives. Archive requires the exact inspected digest and explicit
confirmation. Restore requires an empty active slot, checks the digest and leaves
the archive intact. Its working copy is paused using the existing `capturePaused`
flag, which older plugin versions also honor; only an explicit validated `begin`
can resume reporting. All other JSON values are retained without numeric rounding. All mutations share the capture lock; a held or stale lock is
reported for inspection, never forcibly removed. No OAuth login is needed.

A new, explicitly scoped `begin` preserves an old receipt lacking product or
feature scope before replacing it, including its pending event and unknown fields.
The result's `recoveredReceipt` identifies that local archive. Missing or rejected
new scope leaves the legacy receipt untouched. A fully scoped pending report still
requires its exact retry or explicit CLI archival; it is never silently retargeted.

Archives live at `<git-dir>/zensu-ai-work-v1/recovery/<capture-key>/<sha256>.json`.
They retain the original bytes, event IDs, expected version and any review details.
They are private, outside tracked files, and are never scanned or submitted by Stop.
Restoration does not make legacy scope valid: use a new explicitly confirmed goal
for new work. Every restored valid receipt requires an explicit `begin` for its original
goal before retrying; restoration alone never enables Stop reporting. Archival is not evidence that a previous request
failed at the server; a lost response may already have been recorded. Check that
original work's server history explicitly before any manual resubmission, and keep
its original event ID for retries. Never delete or edit receipts to unblock capture.



## Feature scope per work objective

Automatic capture requires both the confirmed repository product and an explicitly
selected feature for each goal: pass `--feature <feature-uuid>` to `begin`.
The server derives the product from the feature and validates an optional
`--feature-revision <revision-uuid>`. Never infer confirmation from a branch,
repository, title or a previous goal.

For product-wide maintenance, explicitly pass `--maintenance-reason <reason>`
instead of a feature. Cross-product work requires explicit human intent and
`--cross-product-reason <reason>`. These choices are mutually exclusive.
Without a goal scope, capture returns `skipped_missing_feature`; development
continues. A rejected or incomplete goal change pauses the old receipt, including
Stop capture, until an explicit valid `begin` resumes it. Fully scoped pending
reports retain their frozen identity and must be retried under their original
goal or explicitly archived locally. Legacy receipts can be preserved separately
when a new explicitly scoped goal begins, as described above.

Receipts freeze feature, optional revision, exception reason and product.
Legacy receipts without feature scope cannot automatically submit new results.
Historical server records and human acceptance remain unchanged. Upgrade the
feature-scope backend first, then CLI, then plugins; older servers/CLIs fail closed.


## Confirmed product scope

Automatic capture requires an explicitly human-confirmed repository product.
After the user confirms the exact product, run `zensu ai-work bind --product <uuid> --confirm`
in the repository. Never infer confirmation from a folder name, remote, existing
configuration, a prior unassigned record, or permission to implement a task.
The CLI validates the product against the current personal OAuth account and
organization. Its private binding lives in the Git common directory, outside
tracked files, and is shared by worktrees of that repository. It contains IDs and
an origin fingerprint, never credentials or the remote URL.

`zensu ai-work context` revalidates the binding. A host, account, organization,
origin or product-access change requires renewed explicit confirmation. Missing
bindings return `ready=false` and `workScope=unassigned`; the helper returns
`skipped_unassigned` without creating a work entry. Continue authorized coding.
Do not create a placeholder or silently switch to cross-product capture.

Only when the user explicitly requests work spanning products, supply
`--cross-product-reason <specific-reason>` on `begin`. The reason is required for
that goal and cannot be a repository default. Normal product work (including its
tests) keeps the confirmed product; run purpose and product scope are independent.

Receipts freeze product/cross-product scope, reason and authenticated identity
before declaration. Checkpoints revalidate the same scope. A changed binding
cannot retarget a pending report. Legacy receipts without confirmed scope remain
untouched and cannot auto-submit new results: use a new explicitly scoped goal.
Existing unassigned server entries appear in the separate **Unassigned** tab,
excluded from regular result metrics, with history and human acceptance retained.

Requires the product-scope backend and CLI `ai-work bind`, `context --cross-product`,
and `start --product/--cross-product-reason`. Upgrade backend, CLI, then plugins;
missing protocol support is visible incomplete capture. No fallback to an older
unscoped command is allowed. Submission never accepts a result.


A personal `zensu auth login` identifies the reporting account. Use Zensu CLI 0.22.0 or later; capture names that minimum when the CLI is missing or too old. The CLI must
provide `ai-work context/start/get/submit`, and the server must provide the
capture endpoints and CLI provenance migration. Missing prerequisites remain
visible incomplete capture; never borrow credentials or change login automatically.

Record one already agreed implementation goal using a stable task key, a concise
objective (at most 160 characters), and the agreed criteria version or digest.
Reuse all three on retries; changed scope uses a new task key. Do not record work
for startup, greetings or read-only questions. Capture applies in direct mode too
and is independent of private Pulse opt-in.

Only a new clean Git HEAD is submitted. A private receipt in the worktree Git
metadata persists stable IDs before requests, binds API host and reporting account,
and retries the same result after interrupted delivery. Dirty or unchanged work,
identity changes and version conflicts remain incomplete. Do not discard pending
receipts to hide an error. A process crash can leave a lock requiring inspection.

Include the returned exact `reviewUrl` at handoff. Human acceptance and revocation
are explicit authenticated web decisions about that result version. Never accept
from an agent, infer approval from a merge/release/test, or operate the decision
dialog on the human's behalf. Later results do not inherit acceptance. Attribution
identifies an authenticated reporting account, not human code authorship.

No code, transcripts, prompts, diffs, file lists, credentials or token usage are
uploaded. Both dashboard scopes use the same canonical units and credits.

## Kiro CLI and IDE Power

The main CLI agent initializes from `agentSpawn` on legacy hosts and lazily from
`userPromptSubmit` when the host provides a native `session_id`. Repeated native
prompts reuse the same binding; legacy prompts never create new keys. Follow
its exact begin/checkpoint commands; never use `.zensu/state/session-id-current.txt`.
When the host supplies a real session_id, Stop can retry that exact session.
Older hosts without session_id use an independent random conversation key. The
agent retains it and checkpoints automatically before handoff; Stop explicitly
reports that it cannot identify the session. This is not native session proof.

The IDE Power is advisory: if no capture primer was supplied, the main agent runs
`node <installed-runtime>/hooks/kiro/ai-work.js session` once for this conversation
and follows the returned instructions. Keep the key in this conversation, never
borrow another conversation's key or reinitialize to hide a pending result.
The installed runtime is normally `~/.kiro/zensu`; use the configured installation
path. The Power alone does not install a native IDE Stop hook. No human must
re-enter goals or results in the dashboard, but host-independent guaranteed Stop
capture is not claimed.

Current hook documentation describes session_id, while this repository's older
native observations lacked it. Capability is checked from the actual payload,
not assumed from a version number: https://kiro.dev/docs/hooks/types/.

## Validation boundary

On 2026-10-25 (Europe/Berlin), an isolated Kiro CLI 2.34.0 conversation ran
this checkout's unchanged hook adapter and shim against the released Zensu CLI
0.11.0 and the live capture API. Native prompt, tool and Stop events retained the
same session ID. The agent declared the agreed fixture goal, committed its result,
and submitted the exact clean commit with `native-capture-v1` criteria. A second
checkpoint and the native Stop hook both returned `already_submitted`.

Read-back confirmed one authenticated owner/reporter, one submission, version 2,
and no human decision; the CLI could not manage acceptance. Monitored global
settings and installed plugin hashes remained unchanged. See the
[native validation record](validation/2026-10-25-native-ai-work-capture.md).
The Power/IDE path remains advisory and has not been validated as native IDE capture.


## Declared source and run purpose

The reporter supplies its plugin name and packaged version automatically. These
are client declarations; personal OAuth authenticates the reporting account,
not the host or authorship. Use `--run-kind work` (the default) for normal product
implementation, including writing/running tests. Use `--run-kind test` explicitly
when the goal itself is a validation, demo or capture probe. Never guess from the
title, test commands or a green suite. Preserve the agreed purpose on retries.

New receipts freeze source, version and initial purpose before the first request.
An upgrade preserves existing receipt metadata; a receipt without confirmed product scope cannot resume automatic reporting. Historical receipts keep missing
metadata unknown; do not rewrite or delete them to force attribution. Purpose
corrections belong to the current owner/admin in the web UI, with a reason; the
reporter cannot classify, accept or revoke. Both dashboard scopes exclude declared
tests by default but offer an include-tests switch. Unknown records remain visible.
Billing credits stay separately unfiltered because they are not linked to runs.

Requires a CLI supporting the `ai-work start --source --source-version --run-kind`
flags and a backend supporting run metadata. Upgrade backend and CLI before the
plugin. Missing support is an incomplete capture, never a silent fallback. The
internal `--legacy-metadata` flag only replays pre-metadata receipts unchanged.

## Check scope before implementation

Use the same native helper and session/workspace arguments shown above, replacing
`begin` with `preflight` and omitting task/title/criteria. Confirmed per-goal feature
or exception flags are optional for this read-only check. It checks CLI
capabilities before requesting context and returns a precise prerequisite status.
Ask once for missing product/feature confirmation early, reuse a valid product
binding, and continue coding if scope is unavailable. Do not create placeholder
work or infer consent from discovery.

If reporting was explicitly declined, call the same native helper with `pause`
instead, without goal flags. This is local only; it preserves pending receipts,
suppresses preflight/context and Stop submissions, and asks no scope questions.
Only an explicitly authorized, confirmed `begin` clears this pause after success.
A failed or incompatible begin keeps the pause. CLI capability checks run again
before begin/checkpoint writes, so a later downgrade cannot drop required flags.

See [CLI installation and updates](cli-install-update.md), including `zensu update`,
the fallback for older versions, PATH diagnostics and all preflight statuses.

## Typed failure messages

Every `zensu ai-work` call the helper makes passes `--json`. The CLI declares that flag
on `context`, `start`, `get` and `submit` from v0.18.0, and a successful answer stays
unchanged. When a call fails, the CLI writes `error: <text>` and then one JSON line
`{"error":{"status":…,"code":"…","message":"…"}}` to stderr. The helper reads only that
last line, and from it only an integer `status` between 100 and 599 and a `code` that
matches `^[a-z][a-z0-9_]{0,63}$`. A line without a status is also tested, over the first
500 characters of its message, against a fixed pattern of connection, timeout,
host-name and read failures. The CLI's
text, the server's message and every other stderr line are never printed, stored or
passed on. Each failure becomes one internal code with a fixed message:

| Code | Cause | The message asks the user to |
| --- | --- | --- |
| `cli_unavailable` | no `zensu` on `PATH`, an installed `zensu` that fails or times out on `--version`, or a check left no time to run `--version` | install zensu-cli 0.22.0 or later; an installed CLI that did not answer is told to check the `PATH` and update it through the channel that installed it; a check that could not run asks to retry and names the install steps |
| `cli_incompatible` | the CLI's help lacks a required flag, or an `artifactUrl` review file meets a CLI below v0.20.0 | update to zensu-cli 0.22.0 or later |
| `cli_refused` | the error line has no status and names no failed connection: the CLI refused the call itself, for example without a personal OAuth login | check `zensu auth status`, log in, update |
| `cli_failed` | no readable error line, a timeout or an unreadable answer | check the CLI, the login and the connection |
| `login_required` | HTTP 401 or 403, `unauthorized`, `forbidden`, `ai_work_capture_session_required` | run `zensu auth login` with a personal account |
| `server_outdated` | `invalid_body`, `ai_work_contract_unsupported`, HTTP 400 from `context`, HTTP 404 from a `context` call that names no feature, or a server that does not confirm the product or the feature | update the Zensu server |
| `server_unavailable` | HTTP 429 or 5xx | retry later |
| `server_unreachable` | the error line has no status and names a failed connection, a timeout, an unresolved host name or an unreadable answer | check the network, a VPN or proxy and the API host, then retry |
| `reporter_outdated` | `ai_work_reporter_outdated` | update the plugin |
| `scope_required` | `ai_work_scope_required` | run `zensu features list --product <id>` and confirm a feature |
| `feature_unavailable` | `ai_work_feature_unavailable`, HTTP 404 from a `context` call that names the feature | confirm another feature |
| `skipped_missing_feature` | a goal without a confirmed feature or maintenance reason; the message says `paused` | run `zensu features list --product <id>` and confirm a feature |
| `goal_paused` | the receipt's last goal change did not complete; the message says `paused` | confirm the goal's feature and begin it again |
| `unit_scope_missing` | `ai_work_unit_scope_missing`, `ai_work_unit_unassigned`, a receipt without goal scope | begin a new scoped goal |
| `capture_conflict` | HTTP 409, `conflict`, `ai_work_declaration_conflict`, `ai_work_version_conflict` | retry, then use a new task key |
| `binding_mismatch` | `ai_work_scope_conflict`, or a changed product binding or goal scope | confirm the product and begin again |
| `account_mismatch` | the CLI is logged in to another account or organization | log back in or use a new task key |
| `work_order_session` | `cli_refused`, `login_required` or `account_mismatch` while `ZENSU_SESSION_TOKEN` is set: a work-order session, which capture does not accept | nothing to fix; capture stays off in that session and coding continues |
| `host_mismatch` | the CLI uses another server | restore the original host |
| `response_invalid` | the server's answer does not confirm the capture | update the CLI and the server |
| `receipt_invalid` | an unsafe or invalid receipt, pause marker or recovery archive | inspect it with `zensu ai-work recover` |
| `capture_busy` | another capture call holds the lock | retry after it finishes |
| `submission_pending` | an earlier submission is still pending | retry it or archive it |
| `git_failed` | Git cannot read the worktree | check the worktree |
| `invalid_request` | a call the helper refuses; the message names the plugin's own reason | fix the call |
| `server_refused` | any other status or code | check access and retry; the message names only the HTTP status and a valid code |
| `capture_failed` | anything else | retry, with the generic checklist |

A direct `begin`, `checkpoint`, `preflight` or `pause` call that fails prints one line,
`Zensu AI work capture incomplete [<code>]: <message>`, on stderr and exits 1. That
includes a direct `checkpoint` whose workspace is not a readable Git worktree: it fails
with `git_failed`, and only the Stop hook treats such a workspace as `not_started`.
Six codes end by phase: `cli_unavailable`, `cli_incompatible`, `server_outdated`,
`reporter_outdated`, `scope_required` and `feature_unavailable`. From `begin` or
`preflight` they end with `No work was captured; coding can continue.` From
`checkpoint` or the Stop hook they end with `This commit was not submitted; the goal
and its earlier reports are unchanged. No acceptance was recorded.`, because the goal
it reports on may already hold submitted results. While the receipt holds an earlier
submission that is still pending, they end with `An earlier submission of this capture
is still pending and the server may already hold it; retry the same task after the fix
to send or confirm it. No acceptance was recorded.` instead. Every other code ends with
its own fixed text, whatever the phase. When the Stop hook
finds the CLI missing or too old for a goal that began with a compatible CLI, its
message first asks to check which `zensu` the coding host finds on its `PATH`.
`cli_unavailable` and `cli_incompatible` are results, not failures: they carry
`minimumVersion` and `message`, and coding continues. Every other preflight result
names `minimumVersion` too, and `scope_unavailable` adds `code` and `message`. Every
`skipped_missing_feature` reason ends with `zensu features list --product <id>`.

The messages name zensu-cli 0.22.0, the plugin's minimum, although the capability check
still accepts an older release that declares every flag it needs. They name
`zensu update` for a CLI at v0.19.0 or later and the original installer below it. They
leave the installer commands out only for a host the helper knows to be self-hosted,
which is told to update from its Zensu distribution or administrator. The SaaS
default, `https://api.zensu.dev`, gets the installer commands, and a host the helper
does not know yet gets both. The CLI checks of preflight and of a first `begin` run
before a receipt or a context answer names the host, so their refusals name both.


The hook-stop handler prints the message as one plain line on stdout and exits 0.
kiro-cli passes Stop output through the plugin's shim, and whether it shows that line
to the user is not measured. The hook-start and hook-prompt primers reach the model
through `additionalContext`, so the handler also keeps the fixed message of the last
failure in the Git directory's `zensu-ai-work-v1/last-failure.json`, and the next primer
passes it to the model, which tells the user once. A Stop without a host session ID
removes the file too. A later failure replaces the file, and a Stop that submits a commit or has nothing to
report removes it. The primer passes on only a message in the plugin's own fixed
format. The hook stays silent for `not_started`, `no_new_commit`, `uncommitted_work`,
`already_submitted` and `capture_disabled`, and the receipt keeps schema 1.

## Explain the result before human acceptance

Before the final checkpoint, write an explicit review JSON file and pass its path
with `--review-file`. This sends authored result descriptions to the selected API
host in addition to capture metadata; stay within the user's approved disclosure
scope. Never copy transcripts, diffs, credentials or private tool output. State
what changed, the agreed acceptance criteria, actual check results and remaining
limitations. Do not invent a passed check. The file is limited to 32 KiB:

```json
{
  "summary": "Added version-bound review details to the acceptance dialog.",
  "artifactUrl": "https://git.example.test/team/repo/commit/0123456789012345678901234567890123456789",
  "acceptanceCriteria": [
    {"text": "The reviewer sees implementation, criteria and evidence.", "status": "met"},
    {"text": "Manual production validation", "status": "not_checked"}
  ],
  "evidence": [
    {"label": "Focused tests", "description": "18 tests passed locally."},
    {"label": "Pull request", "url": "https://github.com/example/project/pull/123"}
  ],
  "limitations": "Not deployed; production validation is pending."
}
```

Criteria statuses are `met`, `not_met`, or `not_checked`, reported by the agent.
They are never human acceptance. Use at most 20 criteria and 20 evidence entries.
Summary/limitations allow 4000 characters, criteria 1000, evidence labels 200,
and evidence URLs/descriptions 2000. An evidence entry needs a description or
an HTTP(S) URL without embedded credentials. Links are references, not fetched
or independently verified by capture.

Requires a CLI supporting `ai-work submit --review-file` and a backend supporting
`reviewDetails`. Upgrade backend, CLI, then plugin. The helper freezes the content
inside its private pending receipt, passes a temporary private file to the CLI,
and confirms the saved content. A changed file cannot rewrite a pending result;
retry the frozen submission first. A changed report at the same commit creates
a new result version and does not inherit acceptance. Stop can replay a pending
report without the original file. Without an explicit file it preserves legacy
metadata-only capture; the web dialog marks absent information rather than
reconstructing it from earlier conversations.

### Link the immutable artifact to its source system

When the exact source URL is known and its disclosure is authorized, include
optional `artifactUrl` in the explicit review file. For a commit result, use the
source system's commit page for the full checkpoint HEAD, never a branch or
pull-request URL. Keep the actual repository and host; do not infer them from a
product name or unrelated evidence. Omit the field when the URL is unknown.
The helper does not discover or transmit local Git remotes automatically.

The field accepts up to 2000 characters, HTTP(S) only, without URL credentials,
whitespace, backslashes or control characters. Self-hosted systems are supported.
The web dialog and submission history link the artifact reference to this URL;
it remains a reporter assertion, not independent provenance verification.

Upgrade the backend and typed CLI to versions supporting `artifactUrl` before
using it. The helper freezes and confirms it with all other review details;
changing the URL requires a new result and never transfers human acceptance.
Old reports without a URL stay unchanged. An unsupported server/CLI is visible
incomplete capture, never permission to silently omit the field from a retry.
