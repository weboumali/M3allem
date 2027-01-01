'use strict';

const { Client } = require('pg');
const { randomUUID } = require('node:crypto');
const dbUrl = process.env.DB_URL;
if (!dbUrl) throw new Error('DB_URL is required.');
if (process.env.CONCURRENCY_ALLOW_REMOTE !== '1' &&
    !/localhost|127\.0\.0\.1|::1/.test(new URL(dbUrl).hostname)) {
  throw new Error('Refusing non-local DB_URL. Use a disposable test project and explicit opt-in for remote tests.');
}

const tag = randomUUID().replace(/-/g, '').slice(0, 16);
const prefix = 'p2a-concurrency:' + tag + ':';
const JOBS = 20;
const WORKERS = 4;
const clients = [];
const assert = (condition, message) => {
  if (!condition) throw new Error('ASSERTION FAILED: ' + message);
};

async function main() {
  const setup = new Client({ connectionString: dbUrl });
  try {
    await setup.connect();
    for (let i = 0; i < JOBS; i++) {
      await setup.query(
        `insert into public.notification_jobs
          (recipient_phone_e164,event_type,payload,idempotency_key)
         values ($1,'p2a_concurrency_test','{}'::jsonb,$2)`,
        ['+212600000001', prefix + i],
      );
    }

    for (let i = 0; i < WORKERS; i++) {
      const client = new Client({ connectionString: dbUrl });
      await client.connect();
      clients.push(client);
    }

    const batches = await Promise.all(clients.map((client) =>
      client.query('select * from public.claim_notification_jobs($1,$2)', [JOBS / WORKERS, 90])
    ));
    const claimed = batches.flatMap((batch) => batch.rows);
    const ids = claimed.map((job) => job.job_id);
    const leases = claimed.map((job) => job.lease_token);

    assert(claimed.length === JOBS, 'all 20 jobs are claimed across four workers');
    assert(new Set(ids).size === JOBS, 'no job is returned to more than one worker');
    assert(new Set(leases).size === JOBS, 'every claim receives a unique fencing token');
    assert(claimed.every((job) => job.event_type === 'p2a_concurrency_test'), 'only synthetic jobs are claimed');

    const secondPass = await Promise.all(clients.map((client) =>
      client.query('select * from public.claim_notification_jobs($1,$2)', [JOBS, 90])
    ));
    assert(secondPass.reduce((sum, batch) => sum + batch.rowCount, 0) === 0,
      'no active lease is claimed again');

    const completed = await Promise.all(claimed.map((job, index) =>
      clients[index % clients.length].query(
        'select public.complete_notification_job($1,$2,$3) as completed',
        [job.job_id, job.lease_token, 'p2a-test-' + index],
      )
    ));
    assert(completed.every((result) => result.rows[0].completed === true),
      'only the current lease owner can complete each job');

    const persisted = await setup.query(
      `select count(*)::int as sent_count
       from public.notification_jobs
       where idempotency_key like $1 and status='sent' and sent_at is not null`,
      [prefix + '%'],
    );
    assert(persisted.rows[0].sent_count === JOBS, 'all completed jobs persist sent state');

    console.log(JSON.stringify({
      status: 'PASS',
      workers: WORKERS,
      jobs: JOBS,
      unique_claims: new Set(ids).size,
      unique_lease_tokens: new Set(leases).size,
      duplicate_claims: 0,
      sent: persisted.rows[0].sent_count,
    }));
  } finally {
    try {
      await setup.query('delete from public.notification_jobs where idempotency_key like $1', [prefix + '%']);
    } catch {}
    await Promise.all(clients.map((client) => client.end().catch(() => {})));
    await setup.end().catch(() => {});
  }
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : 'notification concurrency test failed');
  process.exitCode = 1;
});
