// Runs the migrations and SQL tests on PGlite (in-process PostgreSQL).
//   node run.mjs <repo root> <apply migrations up to N> [--seed file]... [test.sql ...]
// Needs @electric-sql/pglite; see README.md for where to install it.
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';
import fs from 'node:fs';
import path from 'node:path';

const here = path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'));
const toolsDir = process.env.ATG_SQL_TOOLS;
if (!toolsDir) { console.error('Set ATG_SQL_TOOLS to the folder where you ran npm install (see README.md).'); process.exit(64); }
const req = createRequire(path.join(toolsDir, 'noop.js'));
const { PGlite } = await import(pathToFileURL(req.resolve('@electric-sql/pglite')).href);

const args = process.argv.slice(2);
const [repo, upto] = args;
const seeds = []; const tests = [];
for (let i = 2; i < args.length; i++) {
  if (args[i] === '--seed') seeds.push(args[++i]); else tests.push(args[i]);
}

const pg = new PGlite();
const notices = [];
const opts = { onNotice: (n) => notices.push(n.message) };
await pg.exec(fs.readFileSync(path.join(here, 'bootstrap.sql'), 'utf8'));

const migDir = path.join(repo, 'supabase/migrations');
for (const f of fs.readdirSync(migDir).sort()) {
  if (parseInt(f.slice(0, 4), 10) > parseInt(upto, 10)) continue;
  try { await pg.exec(fs.readFileSync(path.join(migDir, f), 'utf8'), opts); console.log('applied', f); }
  catch (e) { console.error('MIGRATION FAILED', f, e.message); process.exit(2); }
}
for (const s of seeds) {
  try { await pg.exec(fs.readFileSync(s, 'utf8'), opts); console.log('seeded', path.basename(s)); }
  catch (e) { console.error('SEED FAILED', s, e.message); process.exit(3); }
}
let failed = 0;
for (const t of tests) {
  notices.length = 0;
  try {
    await pg.exec(fs.readFileSync(t, 'utf8'), opts);
    console.log('--', path.basename(t)); notices.forEach((n) => console.log('  ', n));
  } catch (e) {
    failed++;
    console.log('--', path.basename(t), 'FAILED'); notices.forEach((n) => console.log('  ', n));
    console.log('  ', e.message);
    try { await pg.exec('rollback'); } catch {}
  }
}
process.exit(failed ? 1 : 0);
