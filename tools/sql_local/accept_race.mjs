// Truly parallel check of the request engine on a real PostgreSQL server
// (embedded-postgres, several connections at the same instant).
//   node accept_race.mjs <repo root> [rounds]
// Proves: with six mechanics accepting one request at once there is exactly
// one winner and the rest are told it was taken; accept racing cancel never
// leaves a pending card; one mechanic accepting two requests at once gets one.
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';
import fs from 'node:fs';
import path from 'node:path';

const here = path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'));
const toolsDir = process.env.ATG_SQL_TOOLS;
if (!toolsDir) { console.error('Set ATG_SQL_TOOLS to the folder where you ran npm install (see README.md).'); process.exit(64); }
const req = createRequire(path.join(toolsDir, 'noop.js'));
const pg = req('pg');
const EmbeddedPostgres = (await import(pathToFileURL(req.resolve('embedded-postgres')).href)).default;

const repo = process.argv[2];
const rounds = parseInt(process.argv[3] ?? '30', 10);
const PORT = 54400 + Math.floor(Math.random() * 400);   // a free-ish port; the server is stopped on exit
const dataDir = fs.mkdtempSync(path.join(toolsDir, 'pgdata-'));
const server = new EmbeddedPostgres({ databaseDir: dataDir, user: 'postgres', password: 'pw', port: PORT, persistent: false, onLog: (m) => process.env.PG_LOG && console.log('[pg]', String(m).trim()), onError: (m) => process.env.PG_LOG && console.log('[pg-err]', String(m).trim()) });

const A = 'aaaaaaaa-0000-0000-0000-00000000000a';
const B = 'bbbbbbbb-0000-0000-0000-00000000000b';
const mech = (i) => `${i}${i}${i}${i}${i}${i}${i}${i}-0000-0000-0000-00000000000${i}`;
const N = parseInt(process.env.MECHS ?? '6', 10);
const MECH = [1, 2, 3, 4, 5, 6].slice(0, N).map(mech);

let failures = 0;
const check = (ok, msg) => { if (!ok) { failures++; console.log('  FAIL:', msg); } };

async function admin() { const c = new pg.Client({ host: '127.0.0.1', port: PORT, user: 'postgres', password: 'pw', database: 'atg' }); c.on('error', (e) => { if (process.env.PG_LOG) console.log('[client error]', e.message); }); await c.connect(); return c; }
async function asUser(uid) {
  const c = await admin();
  await c.query('begin');
  await c.query(`select set_config('request.jwt.claims', $1, true)`, [JSON.stringify({ sub: uid, role: 'authenticated' })]);
  await c.query('set local role authenticated');
  return c;
}
// Runs one statement on an open transaction and commits (or rolls back) as soon as
// it returns, so a winner never holds its row lock while a loser is still waiting.
async function finish(c, sql, params) {
  try { const r = await c.query(sql, params); await c.query('commit'); return r.rows; }
  catch (e) { await c.query('rollback').catch(() => {}); throw e; }
  finally { await c.end().catch(() => {}); }
}
const jitter = (ms) => new Promise((r) => setTimeout(r, Math.random() * ms));
async function rpc(uid, sql, params = []) {
  const c = await asUser(uid);
  try { const r = await c.query(sql, params); await c.query('commit'); return r.rows; }
  catch (e) { await c.query('rollback').catch(() => {}); throw e; }
  finally { await c.end(); }
}

try {
  await server.initialise(); await server.start(); await server.createDatabase('atg');
  const root = await admin();
  await root.query(fs.readFileSync(path.join(here, 'bootstrap.sql'), 'utf8'));
  const migDir = path.join(repo, 'supabase/migrations');
  for (const f of fs.readdirSync(migDir).sort()) await root.query(fs.readFileSync(path.join(migDir, f), 'utf8'));

  await root.query(`insert into auth.users (id, email, raw_user_meta_data) values
    ('${A}', 'a@x.invalid', '{"full_name":"Aarav K"}'), ('${B}', 'b@x.invalid', '{"full_name":"Bela C"}')`);
  for (const [i, id] of MECH.entries()) {
    await root.query(`insert into auth.users (id, email, raw_user_meta_data) values ($1, $2, '{"full_name":"Mech"}')`, [id, `m${i}@x.invalid`]);
    await root.query(`insert into public.mechanic_profiles (user_id, workshop_name, specialities, verification, is_online, lat, lng, rating_avg, jobs_count)
      values ($1, $2, array['flat_tyre'], 'approved', true, $3, 73.7868, 4.5, 10)`, [id, `Garage ${i}`, 18.5590 + 0.002 * (i + 1)]);
  }
  const wipe = () => root.query('delete from public.request_candidates; delete from public.service_requests');
  const newRequest = (uid, lat = 18.5590) => rpc(uid, `select public.create_request('sos', 'flat_tyre', $1, 73.7868) as id`, [lat]).then((r) => r[0].id);

  // 1. Six mechanics accept the same request at once.
  console.log(`1. simultaneous accepts, ${rounds} rounds`);
  let winners = new Map();
  for (let round = 0; round < rounds; round++) {
    await wipe();
    const rid = await newRequest(A);
    const cs = await Promise.all(MECH.map((id) => asUser(id)));       // six open transactions
    const results = await Promise.allSettled(cs.map((c) => finish(c, 'select public.accept_request($1)', [rid])));
    const won = results.map((r, i) => (r.status === 'fulfilled' ? i : -1)).filter((i) => i >= 0);
    check(won.length === 1, `round ${round}: ${won.length} winners instead of 1`);
    for (const r of results) if (r.status === 'rejected') check(/already accepted|no longer open/.test(r.reason.message), `round ${round}: unexpected loser message: ${r.reason.message}`);
    const st = (await root.query('select status, mechanic_id from public.service_requests where id = $1', [rid])).rows[0];
    const cand = (await root.query('select mechanic_id, response from public.request_candidates where request_id = $1', [rid])).rows;
    check(st.status === 'accepted' && st.mechanic_id === MECH[won[0]], `round ${round}: request not owned by the one winner`);
    check(cand.filter((c) => c.response === 'accepted').length === 1 && cand.filter((c) => c.response === 'expired').length === N - 1,
      `round ${round}: candidate rows are not 1 accepted + N-1 expired: ${JSON.stringify(cand.map((c) => c.response))}`);
    winners.set(won[0], (winners.get(won[0]) ?? 0) + 1);
  }
  console.log('   winner spread (index: wins):', [...winners.entries()].map(([k, v]) => `${k}:${v}`).join(' '));

  // 2. Accept races cancel.
  console.log(`2. accept racing cancel, ${rounds} rounds`);
  const outcomes = { cancelledBeforeAccept: 0, acceptedThenCancelled: 0 };
  for (let round = 0; round < rounds; round++) {
    await wipe();
    const rid = await newRequest(A);
    const [m, c] = await Promise.all([asUser(MECH[0]), asUser(A)]);
    const res = await Promise.allSettled([
      jitter(12).then(() => finish(m, 'select public.accept_request($1)', [rid])),
      jitter(12).then(() => finish(c, `select public.cancel_request($1, 'race')`, [rid])),
    ]);
    const st = (await root.query('select status, mechanic_id from public.service_requests where id = $1', [rid])).rows[0];
    const pending = (await root.query(`select count(*)::int n from public.request_candidates where request_id = $1 and response = 'pending'`, [rid])).rows[0].n;
    check(res[1].status === 'fulfilled', `round ${round}: cancel should always succeed (${res[1].reason?.message})`);
    check(st.status === 'cancelled', `round ${round}: final status ${st.status}, expected cancelled`);
    check(pending === 0, `round ${round}: ${pending} pending cards left after cancel`);
    check(res[0].status === 'fulfilled' ? st.mechanic_id === MECH[0] : st.mechanic_id === null, `round ${round}: accept result and mechanic_id disagree`);
    outcomes[res[0].status === 'fulfilled' ? 'acceptedThenCancelled' : 'cancelledBeforeAccept']++;
  }
  console.log('   outcomes:', JSON.stringify(outcomes));

  // 3. One mechanic accepts two different requests at once.
  console.log(`3. one mechanic, two requests at once, ${rounds} rounds`);
  for (let round = 0; round < rounds; round++) {
    await wipe();
    const r1 = await newRequest(A); const r2 = await newRequest(B, 18.5600);
    const [c1, c2] = await Promise.all([asUser(MECH[0]), asUser(MECH[0])]);
    const res = await Promise.allSettled([finish(c1, 'select public.accept_request($1)', [r1]), finish(c2, 'select public.accept_request($1)', [r2])]);
    const active = (await root.query(`select count(*)::int n from public.service_requests where mechanic_id = $1 and status = 'accepted'`, [MECH[0]])).rows[0].n;
    check(active === 1, `round ${round}: mechanic holds ${active} active jobs`);
    for (const r of res) if (r.status === 'rejected') check(/active job/.test(r.reason.message), `round ${round}: unexpected message ${r.reason.message}`);
  }
  await root.end();
} finally {
  await server.stop().catch(() => {});
  fs.rmSync(dataDir, { recursive: true, force: true });
}
console.log(failures ? `FAILED: ${failures} problem(s)` : 'ALL PASSED: parallel accept, cancel race and one-job-per-mechanic hold on real PostgreSQL');
process.exit(failures ? 1 : 0);
