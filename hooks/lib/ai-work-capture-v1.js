'use strict';

// Explicit work goals, not session surveillance. No transcripts, code, diffs,
// credentials or local paths leave this process. A Stop is never acceptance.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cp = require('node:child_process');
const goalScope = require('./ai-work-goal-scope-v1.js');
const recovery = require('./ai-work-recovery-v1.js');
const compatibility = require('./ai-work-preflight-v1.js');
const outcome = require('./ai-work-outcome-v1.js');
const { isDeepStrictEqual } = require('node:util');
let deadline = Infinity;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const SHA = /^(?:[0-9a-f]{40}|[0-9a-f]{64})$/;
const { failure } = outcome;

function text(value, max) {
  return typeof value === 'string' && value.trim().length > 0 && value.length <= max && !/[\x00-\x1f\x7f]/.test(value);
}
function refuse(reason) {
  return failure('invalid_request', reason, { reason });
}
function attempt(facts, fn) {
  try { return fn(); } catch (e) {
    if (e instanceof outcome.CaptureFailure) e.facts = { ...facts, ...e.facts };
    throw e;
  }
}
function sessionFacts(session) {
  return { session, ...(process.env.ZENSU_SESSION_TOKEN ? { tokenSession: true } : {}) };
}
function execute(command, args, cwd) {
  const env = { ...process.env, ZENSU_NO_UPDATE_CHECK: '1' };
  // Git hooks may export discovery variables belonging to another checkout.
  for (const key of Object.keys(env)) if (key.startsWith('GIT_')) delete env[key];
  const remaining = deadline - Date.now();
  if (remaining <= 0) throw failure('cli_failed', 'Capture deadline reached; retry the same task');
  const r = cp.spawnSync(command, args, { cwd, env, encoding: 'utf8', timeout: Math.min(15000, remaining), maxBuffer: 1024 * 1024, windowsHide: true });
  if (command === 'git' && (r.error || r.status !== 0)) throw failure('git_failed', 'Git capture operation failed; capture is incomplete.');
  if (r.error || r.status !== 0) throw outcome.cliFailure(args[0] === 'ai-work' ? args[1] : args[0], r, { feature: args.includes('--feature') });
  return r.stdout.trim();
}
function cli(args, cwd) {
  const raw = execute('zensu', ['ai-work', ...args, '--json'], cwd);
  let value;
  try { value = JSON.parse(raw); } catch { throw failure('cli_failed', 'Invalid capture response'); }
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw failure('cli_failed', 'Invalid capture response');
  return value;
}
function location(workspace, session, create = false) {
  if (!text(workspace, 4096) || !/^awcv1_[0-9a-f]{64}$/.test(session)) throw refuse('A bound workspace and capture key are required');
  let root;
  try { root = fs.realpathSync(workspace); } catch { throw failure('git_failed', 'The capture workspace is not readable'); }
  const gitDir = execute('git', ['rev-parse', '--absolute-git-dir'], root);
  const dir = path.join(gitDir, 'zensu-ai-work-v1');
  if (fs.existsSync(dir) && fs.lstatSync(dir).isSymbolicLink()) throw failure('receipt_invalid', 'Unsafe capture directory');
  if (create) fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  return { root, dir, file: path.join(dir, `${session}.json`) };
}
function read(file) {
  if (!fs.existsSync(file)) return null;
  const st = fs.lstatSync(file);
  if (!st.isFile() || st.isSymbolicLink() || st.size > 98304) throw failure('receipt_invalid', 'Unsafe capture state');
  let s;
  try { s = JSON.parse(fs.readFileSync(file, 'utf8')); } catch { throw failure('receipt_invalid', 'Invalid capture state'); }
  if (!s || typeof s !== 'object' || s.schema !== 1 || !UUID.test(s.id) || !text(s.task, 160) || !text(s.title, 160) || !text(s.criteria, 160) || !text(s.apiUrl, 2048) || !SHA.test(s.startHead)) throw failure('receipt_invalid', 'Invalid capture state');
  if (s.metadata && (!text(s.metadata.source, 32) || !text(s.metadata.sourceVersion, 64) || !['work', 'test'].includes(s.metadata.runKind))) throw failure('receipt_invalid', 'Invalid capture metadata');
  if (s.pending && (!UUID.test(s.pending.id) || !Number.isInteger(s.pending.expectedVersion) || s.pending.expectedVersion < 1 || !/^commit:(?:[0-9a-f]{40}|[0-9a-f]{64})$/.test(s.pending.artifactRef) || s.pending.criteriaVersion !== s.criteria)) throw failure('receipt_invalid', 'Invalid pending submission');
  if (s.pending?.reviewDetails) {
    try { validateReviewDetails(s.pending.reviewDetails); } catch { throw failure('receipt_invalid', 'Invalid explicit review details'); }
  }
  return s;
}
function save(file, state) {
  const tmp = `${file}.${crypto.randomUUID()}.tmp`;
  fs.writeFileSync(tmp, JSON.stringify(state) + '\n', { flag: 'wx', mode: 0o600 });
  fs.renameSync(tmp, file);
}
function lock(file, fn) {
  const lockPath = `${file}.lock`;
  let fd;
  try { fd = fs.openSync(lockPath, 'wx', 0o600); } catch { throw failure('capture_busy', 'Capture already running; retry after it finishes. A crash may leave a lock requiring inspection.'); }
  try { return fn(); } finally { fs.closeSync(fd); fs.unlinkSync(lockPath); }
}
function goalFrom(options) {
  try { return goalScope.fromOptions(options); } catch (e) { throw refuse(e instanceof TypeError ? 'Invalid goal scope' : e.message); }
}
function confirmGoal(context, goal) {
  try { return goalScope.confirm(context, goal); } catch { throw failure(goal ? 'server_outdated' : 'unit_scope_missing', goal ? 'Feature scope was not confirmed; update the CLI and server' : 'Legacy capture has no feature goal scope; begin a new explicitly scoped goal'); }
}
function sameGoal(actual, expected, code) {
  try { goalScope.assertSame(actual, expected); } catch { throw failure(code, 'Feature goal scope changed or was not confirmed; use a new task key', code === 'invalid_request' ? { reason: 'Feature goal scope changed or was not confirmed; use a new task key' } : {}); }
}
function archive(file) {
  try { return recovery.archive(file); } catch (e) { throw failure('receipt_invalid', e instanceof Error && !(e instanceof TypeError) && !e.code ? e.message : 'Recovery archive failed; active receipt retained'); }
}
function skipped(reason, productId, facts, code = 'skipped_missing_feature') {
  const id = typeof productId === 'string' && UUID.test(productId) ? productId : null;
  return { status: 'skipped_missing_feature', ...(id ? { productId: id } : {}), reason: `${reason} To list the product's features, run zensu features list --product ${id ?? '<product-id>'}.`, message: outcome.render(code, { ...facts, productId: id }, compatibility.settings) };
}
function confirmedScope(context, reason = '') {
  if (context.ready === false && context.workScope === 'unassigned') throw failure('binding_mismatch', 'Product confirmation was not verified; update the CLI and server');
  if (context.ready !== true || !UUID.test(context.reportingUserId) || !UUID.test(context.organizationId)) throw failure('server_outdated', 'Product confirmation was not verified; update the CLI and server');
  if (reason) {
    if (context.workScope !== 'cross_product' || context.productId) throw failure('binding_mismatch', 'Invalid explicit cross-product context');
    return { workScope: 'cross_product', productId: null, crossProductReason: reason };
  }
  if (context.workScope !== 'product' || !UUID.test(context.productId)) throw failure('binding_mismatch', 'A confirmed product binding is required');
  return { workScope: 'product', productId: context.productId, crossProductReason: '' };
}
function storedGoal(scope) {
  try {
    return goalScope.fromOptions({ ...(scope.featureId ? { feature: scope.featureId } : {}), ...(scope.featureRevisionId ? { 'feature-revision': scope.featureRevisionId } : {}), ...(scope.maintenanceReason ? { 'maintenance-reason': scope.maintenanceReason } : {}), ...(scope.crossProductReason ? { 'cross-product-reason': scope.crossProductReason } : {}) });
  } catch { throw failure('receipt_invalid', 'Invalid capture state'); }
}
function start(s, root) {
  if (!s.scope) throw failure('unit_scope_missing', 'Legacy capture has no confirmed scope; begin a new explicitly scoped goal');
  if (!s.scope.taskScope) throw failure('unit_scope_missing', 'Legacy capture has no feature goal scope; begin a new explicitly scoped goal');
  const context = cli(goalScope.contextArgs(s.scope), root);
  if (context.apiUrl !== s.apiUrl) throw failure('host_mismatch', 'Capture host changed; restore the original host or begin a new task');
  const scope = { ...confirmedScope(context, s.scope.crossProductReason), ...confirmGoal(context, storedGoal(s.scope)) };
  if (JSON.stringify(scope) !== JSON.stringify(s.scope)) throw failure('binding_mismatch', 'Capture scope or account changed; capture incomplete, explicitly confirm a new goal');
  if (context.reportingUserId !== s.user || context.organizationId !== s.organization) throw failure('account_mismatch', 'Capture scope or account changed; capture incomplete, explicitly confirm a new goal');
  const metadata = s.metadata ? ['--source', s.metadata.source, '--source-version', s.metadata.sourceVersion, '--run-kind', s.metadata.runKind] : ['--legacy-metadata'];
  const scopeArgs = scope.productId ? ['--product', scope.productId] : ['--cross-product-reason', scope.crossProductReason];
  const result = cli(['start', '--id', s.id, '--title', s.title, ...metadata, ...scopeArgs, ...goalScope.startArgs(scope)], root);
  if (result.id !== s.id) throw failure('response_invalid', 'Capture start identity mismatch');
}
function detail(s, root) {
  const d = cli(['get', s.id], root);
  if (d.id !== s.id || !Number.isInteger(d.version) || d.version < 1 || !UUID.test(d.reportingUserId) || !UUID.test(d.organizationId)) throw failure('response_invalid', 'Capture detail identity mismatch');
  if (d.workScope !== s.scope.workScope || (d.productId ?? null) !== s.scope.productId || d.crossProductReason !== s.scope.crossProductReason) throw failure('response_invalid', 'Capture product scope was not confirmed by the server');
  sameGoal(d, s.scope, 'response_invalid');
  if (s.metadata && (d.source !== s.metadata.source || d.sourceVersion !== s.metadata.sourceVersion || !['work', 'test'].includes(d.runKind))) throw failure('response_invalid', 'Capture metadata was not confirmed; update the CLI and server');
  if (s.user && (s.user !== d.reportingUserId || s.organization !== d.organizationId)) throw failure('account_mismatch', 'Capture account changed');
  if (d.result && (!UUID.test(d.result.id) || typeof d.result.artifactRef !== 'string')) throw failure('response_invalid', 'Invalid captured result');
  let review;
  try { review = new URL(d.reviewUrl); } catch { throw failure('response_invalid', 'Invalid review link'); }
  if (!['http:', 'https:'].includes(review.protocol) || review.username || review.password || review.searchParams.get('unit') !== s.id || (d.result && review.searchParams.get('result') !== d.result.id)) throw failure('response_invalid', 'Invalid review link');
  d.reviewUrl = `${review.origin}${review.pathname}?${new URLSearchParams(d.result ? { unit: s.id, result: d.result.id } : { unit: s.id })}`;
  s.user = d.reportingUserId; s.organization = d.organizationId;
  return d;
}
function checkCLI(root, facts) { return compatibility.check(root, Math.max(0, Math.min(8000, deadline - Date.now())), facts); }
function noticeFile(workspace) {
  try {
    const root = fs.realpathSync(workspace);
    const dir = path.join(execute('git', ['rev-parse', '--absolute-git-dir'], root), 'zensu-ai-work-v1');
    if (fs.existsSync(dir) && fs.lstatSync(dir).isSymbolicLink()) return null;
    return path.join(dir, 'last-failure.json');
  } catch {
    return null;
  }
}
function rememberFailure(workspace, message) {
  const file = noticeFile(workspace);
  if (!file) return;
  if (!message) {
    try { fs.unlinkSync(file); } catch (e) { if (e.code !== 'ENOENT') throw e; }
    return;
  }
  fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
  save(file, { schema: 1, message });
}
function lastFailure(workspace) {
  const file = noticeFile(workspace);
  if (!file) return null;
  try {
    const st = fs.lstatSync(file);
    if (!st.isFile() || st.isSymbolicLink() || st.size > 8192) return null;
    const value = JSON.parse(fs.readFileSync(file, 'utf8'));
    return value && value.schema === 1 && typeof value.message === 'string' && value.message.length <= 4000 && /^Zensu AI work capture (?:incomplete|paused) \[[a-z_]{1,64}\]: /.test(value.message) && !/[\x00-\x1f\x7f]/.test(value.message) ? value.message : null;
  } catch {
    return null;
  }
}

function preflight(options) {
  const facts = sessionFacts(options.session);
  const { root, file } = attempt(facts, () => location(options.workspace, options.session));
  if (attempt(facts, () => compatibility.paused(file))) return { status: 'capture_disabled', minimumVersion: compatibility.settings.minimum };
  const support = { ...checkCLI(root, facts), minimumVersion: compatibility.settings.minimum };
  if (support.status !== 'compatible') return support;
  const goal = goalFrom(options);
  try {
    const context = cli(goalScope.contextArgs(goal), root);
    if (context.ready === false && context.workScope === 'unassigned') return { ...support, status: 'product_confirmation_required', reason: 'Ask once for the exact product and this goal\'s feature or maintenance scope before implementation. Bind only after explicit human confirmation; otherwise continue without capture.' };
    const scope = confirmedScope(context, options['cross-product-reason'] ?? '');
    if (!goal) return { ...support, status: 'feature_confirmation_required', productId: scope.productId, reason: 'Reuse the confirmed product. Ask once for this goal\'s exact feature or an explicit maintenance reason; otherwise continue without capture.' };
    confirmGoal(context, goal);
    return { ...support, status: 'ready', ...scope, ...goal };
  } catch (e) {
    const { code, message } = outcome.describe(e, compatibility.settings, { ...facts, cliVersion: support.cliVersion });
    return { ...support, status: 'scope_unavailable', code, message, reason: 'Scope could not be verified. Check CLI authentication, access and server compatibility. No work was captured; coding can continue.' };
  }
}
function pause(options) {
  return attempt(sessionFacts(options.session), () => {
    const { file } = location(options.workspace, options.session, true);
    return lock(file, () => compatibility.pause(file));
  });
}
function begin(options) {
  const facts = sessionFacts(options.session);
  const { root, file } = attempt(facts, () => location(options.workspace, options.session, true));
  return attempt(facts, () => lock(file, () => {
    let s = read(file);
    if (s) { facts.apiUrl = s.apiUrl; facts.productId = s.scope?.productId; }
    compatibility.paused(file); // Validate a local pause before any remote declaration.
    let recoveredReceipt;
    // An attempted goal change must never leave Stop reporting into the old goal.
    // Legacy receipts cannot submit; keep their original bytes for recovery.
    if (s && !recovery.isLegacy(s)) { s.capturePaused = true; save(file, s); }
    const runKind = options['run-kind'] ?? 'work';
    if (!['work', 'test'].includes(runKind)) throw refuse('Run kind must be work or test');
    const reason = options['cross-product-reason'] ?? '';
    if (Object.hasOwn(options, 'cross-product-reason') && !text(reason, 500)) throw refuse('An explicit cross-product reason is required');
    if (!text(options.task, 160) || !text(options.title, 160) || !text(options.criteria, 160)) throw refuse('Task, objective and criteria version are required');
    const goal = goalFrom(options);
    if (s && !goal) return skipped('Choose the feature or explicit exception for this goal. Development can continue without capture.', s.scope?.productId, facts);
    if (s && s.task === options.task && goal) sameGoal(s.scope ?? {}, goal, 'invalid_request');
    if (s && s.task === options.task && s.scope && s.scope.crossProductReason !== reason) throw refuse('A task retry must keep its product scope; use a new task key');
    if (s && s.task === options.task && (s.title !== options.title || s.criteria !== options.criteria)) throw refuse('A task retry must keep its objective and criteria version; use a new task key for a changed goal');
    if (s && s.task === options.task && ((s.metadata && (s.metadata.runKind !== runKind || s.metadata.source !== options.source)) || (!s.metadata && Object.hasOwn(options, 'run-kind')))) throw refuse('A task retry must keep its run purpose and source; use a new task key');
    const support = checkCLI(root, facts);
    facts.cliVersion = support.cliVersion;
    if (support.status !== 'compatible') return support;
    if (!s || s.task !== options.task) {
      if (!text(options.source, 32) || !text(options.sourceVersion, 64)) throw refuse('A reporter source and version are required');
      if (s && s.pending && !recovery.isLegacy(s)) throw failure('submission_pending', 'Previous submission is still pending; retry it or explicitly archive it with zensu ai-work recover before starting another task');
      const head = execute('git', ['rev-parse', 'HEAD'], root);
      if (!SHA.test(head)) throw failure('git_failed', 'A committed starting revision is required');
      const context = cli(goalScope.contextArgs(goal), root);
      if (text(context.apiUrl, 2048)) facts.apiUrl = context.apiUrl;
      if (typeof context.productId === 'string' && UUID.test(context.productId)) facts.productId = context.productId;
      if (!reason && context.ready === false && context.workScope === 'unassigned') return { status: 'skipped_unassigned', reason: 'Explicitly confirm the repository product with zensu ai-work bind --product <id> --confirm. Development can continue without capture.' };
      if (!goal) return skipped('Explicitly choose this goal\'s feature or a maintenance reason. Development can continue without capture.', context.productId, facts);
      const scope = { ...confirmedScope(context, reason), ...confirmGoal(context, goal) };
      if (!text(context.apiUrl, 2048)) throw failure('response_invalid', 'Invalid capture host');
      // Do not detach history until the replacement goal is explicitly scoped
      // and confirmed. A failed archive leaves the old active receipt intact.
      if (recovery.isLegacy(s)) recoveredReceipt = archive(file);
      s = { schema: 1, scope, user: context.reportingUserId, organization: context.organizationId, metadata: { source: options.source, sourceVersion: options.sourceVersion, runKind }, id: crypto.randomUUID(), task: options.task, title: options.title, criteria: options.criteria, apiUrl: context.apiUrl, startHead: head };
      // Persist before the first request, including on a lost response.
      save(file, s);
    }
    start(s, root);
    const d = detail(s, root); delete s.capturePaused; save(file, s);
    compatibility.resume(file);
    return { status: 'recording', id: s.id, reviewUrl: d.reviewUrl, ...(recoveredReceipt ? { recoveredReceipt } : {}) };
  }));
}
function validateReviewDetails(d) {
  const object = (value, keys) => value && typeof value === 'object' && !Array.isArray(value) && Object.keys(value).every(k => keys.includes(k));
  const prose = (value, max, required = true) => typeof value === 'string' && Buffer.from(value, 'utf8').toString('utf8') === value && [...value].length <= max && (!required || value.trim()) && !/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]/.test(value);
  const invalid = () => { throw refuse('Invalid explicit review details'); };
  if (!object(d, ['summary', 'artifactUrl', 'acceptanceCriteria', 'evidence', 'limitations']) || !prose(d.summary, 4000) || (d.limitations !== undefined && !prose(d.limitations, 4000, false)) || !Array.isArray(d.acceptanceCriteria) || d.acceptanceCriteria.length > 20 || !Array.isArray(d.evidence) || d.evidence.length > 20 || Buffer.byteLength(JSON.stringify(d).replace(/[<>&\u2028\u2029]/g, c => '\\u' + c.charCodeAt(0).toString(16).padStart(4, '0'))) > 32768) invalid();
  const validateURL = value => {
    if (value === undefined || value === '') return;
    if (!prose(value, 2000) || /[\s\\]/.test(value) || !/^https?:\/\//.test(value)) invalid();
    let u;
    try { u = new URL(value); } catch { invalid(); }
    if (!u.hostname || u.username || u.password) invalid();
  };
  validateURL(d.artifactUrl);
  for (const c of d.acceptanceCriteria) if (!object(c, ['text', 'status']) || !prose(c.text, 1000) || !['met', 'not_met', 'not_checked'].includes(c.status)) invalid();
  for (const e of d.evidence) {
    if (!object(e, ['label', 'url', 'description']) || !prose(e.label, 200) || /[\n\r\t]/.test(e.label) || (e.url !== undefined && typeof e.url !== 'string') || (e.description !== undefined && !prose(e.description, 2000, false)) || (!e.url && !e.description?.trim())) invalid();
    validateURL(e.url);
  }
}

function checkpoint(options) {
  const facts = { ...sessionFacts(options.session), phase: 'checkpoint' };
  let where;
  try { where = attempt(facts, () => location(options.workspace, options.session)); } catch (e) {
    if (options.hook === true && e instanceof outcome.CaptureFailure && e.code === 'git_failed') return { status: 'not_started' };
    throw e;
  }
  const { root, file } = where;
  if (attempt(facts, () => compatibility.paused(file))) return { status: 'capture_disabled' };
  if (!fs.existsSync(file)) return { status: 'not_started' };
  return attempt(facts, () => lock(file, () => {
    if (compatibility.paused(file)) return { status: 'capture_disabled' };
    const s = read(file);
    facts.apiUrl = s.apiUrl;
    facts.productId = s.scope?.productId;
    if (s.pending) facts.pending = true;
    let support;
    if (!recovery.isLegacy(s)) {
      support = checkCLI(root, { ...facts, existing: true });
      facts.cliVersion = support.cliVersion;
      if (support.status !== 'compatible') return support;
    }
    if (s.capturePaused) return skipped('Resume with an explicit valid goal before capture continues.', s.scope?.productId, facts, 'goal_paused');
    start(s, root);
    let d = detail(s, root);
    let reviewDetails;
    if (Object.hasOwn(options, 'review-file')) {
      if (typeof options['review-file'] !== 'string' || options['review-file'] === '') throw refuse('Unsafe review file');
      const input = path.resolve(root, options['review-file']);
      let st;
      try { st = fs.lstatSync(input); } catch { throw refuse('Unsafe review file'); }
      if (!st.isFile() || st.isSymbolicLink() || st.size > 32768) throw refuse('Unsafe review file');
      try { reviewDetails = JSON.parse(fs.readFileSync(input, 'utf8')); } catch { throw refuse('Invalid explicit review details'); }
      validateReviewDetails(reviewDetails);
      // Match the typed CLI/server representation of optional empty strings.
      if (reviewDetails.limitations === '') delete reviewDetails.limitations;
      if (reviewDetails.artifactUrl === '') delete reviewDetails.artifactUrl;
      for (const evidence of reviewDetails.evidence) {
        if (evidence.url === '') delete evidence.url;
        if (evidence.description === '') delete evidence.description;
      }
    }
    if (s.pending && reviewDetails && !isDeepStrictEqual(s.pending.reviewDetails, reviewDetails)) throw failure('submission_pending', 'Pending submission has different review details; retry the frozen submission first');
    const review = support ? compatibility.reviewSupport(support, s.pending ? s.pending.reviewDetails : reviewDetails, facts) : support;
    if (review && review.status !== 'compatible') return review;
    if (!s.pending) {
      const head = execute('git', ['rev-parse', 'HEAD'], root);
      if (!SHA.test(head)) throw failure('git_failed', 'Invalid commit revision');
      if (execute('git', ['status', '--porcelain', '--untracked-files=normal'], root)) return { status: 'uncommitted_work', id: s.id };
      if (head === s.startHead) return { status: 'no_new_commit', id: s.id };
      if (d.result && d.result.artifactRef === `commit:${head}` && d.result.criteriaVersion === s.criteria && (!reviewDetails || isDeepStrictEqual(d.result.reviewDetails, reviewDetails))) return { status: 'already_submitted', id: s.id, reviewUrl: d.reviewUrl };
      s.pending = { id: crypto.randomUUID(), expectedVersion: d.version, artifactRef: `commit:${head}`, criteriaVersion: s.criteria, ...(reviewDetails ? { reviewDetails } : {}) };
      save(file, s);
    }
    const p = s.pending;
    const args = ['submit', s.id, '--event-id', p.id, '--expected-version', String(p.expectedVersion), '--artifact', p.artifactRef, '--criteria-version', p.criteriaVersion];
    // Retry from the frozen private receipt, never from a changed source file.
    const reviewFile = `${file}.${crypto.randomUUID()}.review.json`;
    let result;
    try {
      if (p.reviewDetails) {
        fs.writeFileSync(reviewFile, JSON.stringify(p.reviewDetails), { flag: 'wx', mode: 0o600 });
        args.push('--review-file', reviewFile);
      }
      result = cli(args, root);
    } finally {
      if (fs.existsSync(reviewFile)) fs.unlinkSync(reviewFile);
    }
    if (result.id !== p.id) throw failure('response_invalid', 'Submission identity mismatch');
    d = detail(s, root);
    if (p.reviewDetails) {
      const recorded = d.result?.id === p.id ? d.result : d.events?.find(e => e.id === p.id);
      if (!isDeepStrictEqual(recorded?.reviewDetails, p.reviewDetails)) throw failure('response_invalid', 'Review details were not confirmed by the server; capture remains incomplete');
    }
    delete s.pending; save(file, s);
    return { status: 'submitted_for_review', id: s.id, reviewUrl: d.reviewUrl };
  }));
}

// Native adapters own identity and transport. The time budget covers the entire
// checkpoint, so an unavailable service cannot consume the host Stop deadline.
function run(action, options, budgetMs = 20000) {
  const operations = { begin, checkpoint, preflight, pause };
  if (!Object.hasOwn(operations, action) || !Number.isInteger(budgetMs) || budgetMs < 1 || budgetMs > 60000) throw refuse('Invalid capture operation');
  const previous = deadline;
  deadline = Math.min(previous, Date.now() + budgetMs);
  try { return operations[action](options); }
  finally { deadline = previous; }
}
module.exports = { begin, checkpoint, preflight, pause, run, describe: (error) => outcome.describe(error, compatibility.settings), notice: (result, facts) => outcome.notice(result, compatibility.settings, facts), rememberFailure, lastFailure };
