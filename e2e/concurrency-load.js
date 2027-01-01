'use strict';

// P1-A isolated concurrency harness. Requires DB_URL from local Supabase.
// Optional: CONCURRENCY_REQUESTS=32, CONCURRENCY_ARTISANS=8, CONCURRENCY_ROUNDS=3.
const { Client } = require('pg');
const { randomUUID } = require('node:crypto');
const dbUrl = process.env.DB_URL;
if (!dbUrl) throw new Error('DB_URL is required.');
if (process.env.CONCURRENCY_ALLOW_REMOTE !== '1' &&
    !/localhost|127\.0\.0\.1|::1/.test(new URL(dbUrl).hostname)) {
  throw new Error('Refusing non-local DB_URL. Use a dedicated disposable test project and explicit opt-in to run remotely.');
}
const REQUESTS = Math.max(1, Math.min(250, Number(process.env.CONCURRENCY_REQUESTS || 32)));
const ARTISANS = Math.max(2, Math.min(50, Number(process.env.CONCURRENCY_ARTISANS || 8)));
const ROUNDS = Math.max(1, Math.min(10, Number(process.env.CONCURRENCY_ROUNDS || 3)));
const tag = randomUUID().replace(/-/g, '').slice(0, 12);
const ids = { users: [], artisans: [], requests: [] };
const connect = async () => { const c = new Client({ connectionString: dbUrl }); await c.connect(); return c; };
const assert = (ok, message) => { if (!ok) throw new Error('ASSERTION FAILED: ' + message); };
const percentile = (xs, p) => {
  const sorted = xs.slice().sort((a,b) => a-b);
  return Number((sorted[Math.min(sorted.length-1, Math.ceil(p*sorted.length)-1)] || 0).toFixed(2));
};
async function authCall(userId, sql, params) {
  const c = await connect();
  try {
    await c.query('begin');
    await c.query('set local role authenticated');
    await c.query("select set_config('request.jwt.claim.sub',$1,true)", [userId]);
    await c.query("select set_config('request.jwt.claim.role','authenticated',true)");
    const r = await c.query(sql, params);
    await c.query('commit');
    return r.rows[0];
  } catch (e) { try { await c.query('rollback'); } catch {} throw e; }
  finally { await c.end(); }
}
async function privileged(sql, params) {
  const c = await connect();
  try { const r = await c.query(sql, params); return r.rows[0]; }
  finally { await c.end(); }
}
// The harness writes accepted-offer events to an append-only financial ledger.
// Those rows intentionally cannot be deleted, and their foreign keys protect the
// associated request/offer/artisan fixtures. Do not bypass the ledger trigger or
// mutate audit history for test cleanup. CI runs against a disposable local stack
// and tears the entire stack down after this process exits.
async function cleanup() {
  process.stdout.write('Cleanup: retained synthetic fixtures in disposable local database; append-only ledger preserved.\\n');
}
async function main() {
  const c = await connect();
  let tradeId, cityId, users = [], artisans = [];
  try {
    await c.query('begin');
    tradeId = (await c.query(
      'insert into public.trades(slug,name_ar) values($1,$2) returning id',
      ['p1a-'+tag+'-trade','اختبار P1-A']
    )).rows[0].id;
    cityId = (await c.query(
      'insert into public.cities(slug,name_ar) values($1,$2) returning id',
      ['p1a-'+tag+'-city','اختبار P1-A']
    )).rows[0].id;
    for (let i=0;i<ARTISANS;i++) {
      const userId = randomUUID();
      const phone = '+2126'+String(Math.floor(Math.random()*1e8)).padStart(8,'0');
      await c.query(
        "insert into auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) values($1,'authenticated','authenticated',$2,'',now(),'{}','{}',now(),now())",
        [userId,'p1a-'+tag+'-'+i+'@example.invalid']
      );
      // Auth may create the profile through the project's auth.users trigger.
      // Match the integration seed's idempotent upsert to avoid profiles_pkey races.
      await c.query(
        `insert into public.profiles(id,full_name,phone_e164) values($1,$2,$3)
         on conflict (id) do update
           set full_name = excluded.full_name,
               phone_e164 = excluded.phone_e164`,
        [userId,'P1A artisan '+i,phone]
      );
      const artisanId = (await c.query(
        "insert into public.artisans(user_id,trade_id,city_id,display_name,status,free_leads_remaining,created_at) values($1,$2,$3,$4,'approved',5,clock_timestamp()+($5::int*interval '1 second')) returning id",
        [userId,tradeId,cityId,'P1A artisan '+i,i]
      )).rows[0].id;
      users.push(userId); artisans.push(artisanId);
      ids.users.push(userId); ids.artisans.push(artisanId);
    }
    await c.query('commit');
  } finally { await c.end(); }

  async function makeRequest(label, status) {
    const x = await privileged(
      'insert into public.requests(customer_name,customer_phone_e164,trade_id,city_id,description,status) values($1,$2,$3,$4,$5,$6) returning id',
      ['P1A customer '+label,'+212611122233',tradeId,cityId,'P1-A isolated concurrency request '+label,status || 'verified']
    );
    ids.requests.push(x.id); return x.id;
  }
  async function makeOffer(requestId, artisanId) {
    return (await privileged(
      "insert into public.lead_offers(request_id,artisan_id,status,offered_at,expires_at) values($1,$2,'offered',clock_timestamp(),clock_timestamp()+interval '25 minutes') returning id",
      [requestId,artisanId]
    )).id;
  }

  try {
    // Race 1: same artisan, same offer, same idempotency key. Both retries must resolve identically.
    const req1 = await makeRequest('same-offer','offered');
    const offer1 = await makeOffer(req1,artisans[0]);
    const idem = randomUUID();
    const t1 = Date.now();
    const accepts = await Promise.all([
      authCall(users[0],'select public.accept_lead_offer($1,$2) as id',[offer1,idem]),
      authCall(users[0],'select public.accept_lead_offer($1,$2) as id',[offer1,idem])
    ]);
    assert(accepts[0].id===accepts[1].id,'idempotent concurrent accept returned different assignment IDs');
    const once = await privileged(
      'select (select count(*)::int from public.assignments where offer_id=$1) assignments,(select count(*)::int from public.financial_ledger where offer_id=$1) ledger,(select free_leads_remaining from public.artisans where id=$2) quota',
      [offer1,artisans[0]]
    );
    assert(once.assignments===1 && once.ledger===1 && once.quota===4,'same-offer race duplicated assignment, ledger, or quota consumption');
    const acceptRaceMs = Date.now()-t1;

    // Race 2: two different offers for one request. The request lock must serialize
    // both accepts so exactly one artisan is assigned and charged/consumed.
    const reqDifferent = await makeRequest('different-offers-same-request','offered');
    const offerA = await makeOffer(reqDifferent,artisans[0]);
    const offerB = await makeOffer(reqDifferent,artisans[1]);
    const differentOffers = await Promise.allSettled([
      authCall(users[0],'select public.accept_lead_offer($1,$2) as id',[offerA,randomUUID()]),
      authCall(users[1],'select public.accept_lead_offer($1,$2) as id',[offerB,randomUUID()])
    ]);
    const competingState = await privileged(
      "select (select count(*)::int from public.lead_offers where request_id=$1 and status='accepted') accepted_offers,(select count(*)::int from public.assignments where request_id=$1 and status in ('assigned','in_progress')) active_assignments,(select count(*)::int from public.financial_ledger where request_id=$1) ledger_events,(select free_leads_remaining from public.artisans where id=$2) artisan_a_quota,(select free_leads_remaining from public.artisans where id=$3) artisan_b_quota",
      [reqDifferent,artisans[0],artisans[1]]
    );
    assert(differentOffers.filter(x=>x.status==='fulfilled').length===1,'two competing offers for one request did not produce exactly one successful acceptance');
    assert(competingState.accepted_offers===1 && competingState.active_assignments===1,'two offers for one request created multiple accepted offers or active assignments');
    assert(competingState.ledger_events===1,'competing offers consumed quota or wrote ledger more than once');

    // Race 3: accept versus reject. Exactly one terminal path wins.
    const req2 = await makeRequest('accept-vs-reject','offered');
    const offer2 = await makeOffer(req2,artisans[1]);
    const outcomes = await Promise.allSettled([
      authCall(users[1],'select public.accept_lead_offer($1,$2) as id',[offer2,randomUUID()]),
      authCall(users[1],'select public.reject_lead_offer($1) as id',[offer2])
    ]);
    const race = await privileged(
      "select (select status from public.lead_offers where id=$1) original_status,(select count(*)::int from public.assignments where request_id=$2 and status in ('assigned','in_progress')) active_assignments,(select count(*)::int from public.lead_offers where request_id=$2 and status='offered') open_offers",
      [offer2,req2]
    );
    assert(['accepted','rejected'].includes(race.original_status),'accept/reject race has invalid terminal status');
    assert(race.active_assignments<=1,'accept/reject race created multiple active assignments');
    if (race.original_status==='accepted') assert(race.active_assignments===1,'accepted offer has no active assignment');
    if (race.original_status==='rejected') assert(race.active_assignments===0 && race.open_offers===1,'rejection did not leave exactly one next offer');
    assert(outcomes.some(x=>x.status==='fulfilled'),'both competing operations failed');

    // Race 3: an already-due offer is accepted while the expiry worker claims it.
    const req3 = await makeRequest('accept-vs-expire','offered');
    const offer3 = await makeOffer(req3,artisans[2]);
    await privileged(
      "update public.lead_offers set offered_at=clock_timestamp()-interval '2 minutes',expires_at=clock_timestamp()-interval '1 second' where id=$1",
      [offer3]
    );
    const expiryRace = await Promise.allSettled([
      authCall(users[2],'select public.accept_lead_offer($1,$2) as id',[offer3,randomUUID()]),
      privileged('select app_private.expire_due_lead_offers() as processed')
    ]);
    const expiredState = await privileged(
      "select (select status from public.lead_offers where id=$1) original_status,(select count(*)::int from public.assignments where request_id=$2 and status in ('assigned','in_progress')) active_assignments,(select count(*)::int from public.lead_offers where request_id=$2 and status='offered') open_offers",
      [offer3,req3]
    );
    assert(expiredState.original_status==='expired','expiry worker did not close the due offer');
    assert(expiredState.active_assignments===0,'expired offer also created an active assignment');
    assert(expiredState.open_offers===1,'expiry did not dispatch exactly one next offer');
    assert(expiryRace.some(x=>x.status==='fulfilled'),'expiry race did not complete either worker or acceptance path');

    // FIFO check: with no lock contention, the oldest eligible artisan must be selected.
    const fifoRequests = [];
    for (let i=0;i<4;i++) {
      const requestId = await makeRequest('fifo-'+i,'verified');
      const created = await privileged('select app_private.create_next_offer($1,NULL) as id',[requestId]);
      const selected = await privileged('select artisan_id from public.lead_offers where id=$1',[created.id]);
      assert(selected.artisan_id===artisans[0],'FIFO dispatch did not choose the oldest eligible artisan');
      fifoRequests.push(requestId);
    }

    // Burst dispatch: requests and artisan rows are locked by independent sessions.
    const burst = [];
    for (let i=0;i<REQUESTS;i++) burst.push(await makeRequest('burst-'+i,'verified'));
    const durations=[];
    for (let round=0;round<ROUNDS;round++) {
      const results=await Promise.all(burst.map(async requestId=>{
        const start=process.hrtime.bigint();
        const x=await privileged('select app_private.create_next_offer($1,NULL) as id',[requestId]);
        durations.push(Number(process.hrtime.bigint()-start)/1e6);
        return {requestId,offerId:x.id};
      }));
      const missing=results.filter(x=>!x.offerId).map(x=>x.requestId);
      if (!missing.length) break;
      // SKIP LOCKED can defer a request during contention. Retry deferred requests explicitly.
      for (const requestId of missing) await privileged('select app_private.create_next_offer($1,NULL)',[requestId]);
    }
    const coverage=await privileged(
      "select count(distinct r.id)::int requests,count(distinct o.request_id)::int offered_requests,count(*) filter(where o.status='offered')::int open_offers,count(*) filter(where o.status='offered' and o.expires_at-o.offered_at=interval '25 minutes')::int valid_expiries from public.requests r left join public.lead_offers o on o.request_id=r.id where r.id=any($1::uuid[])",
      [burst]
    );
    assert(coverage.requests===REQUESTS,'burst fixture count mismatch');
    assert(coverage.offered_requests===REQUESTS && coverage.open_offers===REQUESTS,'one or more requests were not offered exactly once after retry');
    assert(coverage.valid_expiries===REQUESTS,'offer expiry is not exactly 25 minutes');
    const badNotifications=await privileged(
      "select count(*)::int n from public.notification_jobs j join public.lead_offers o on j.idempotency_key='lead-offer:'||o.id::text where o.request_id=any($1::uuid[]) and (j.payload->>'expires_at')::timestamptz<>o.expires_at",
      [burst]
    );
    assert(badNotifications.n===0,'notification expiry differs from persisted offer expiry');
    const badAssignments=await privileged(
      "select count(*)::int n from (select request_id from public.assignments where request_id=any($1::uuid[]) and status in ('assigned','in_progress') group by request_id having count(*)>1) q",
      [[req1,req2,...burst]]
    );
    assert(badAssignments.n===0,'more than one active assignment exists for a request');
    const dupLedger=await privileged(
      'select count(*)::int n from (select idempotency_key from public.financial_ledger where request_id=any($1::uuid[]) group by idempotency_key having count(*)>1) q',
      [[req1,req2,...burst]]
    );
    assert(dupLedger.n===0,'duplicate ledger idempotency key exists');

    process.stdout.write(JSON.stringify({
      status:'PASS',run_id:tag,requests:REQUESTS,artisans:ARTISANS,rounds:ROUNDS,
      same_offer_acceptance:{assignment_id:accepts[0].id,quota_after:once.quota,ledger_events:once.ledger,elapsed_ms:acceptRaceMs},
      competing_offers_same_request:competingState,\n      accept_vs_reject:race,
      accept_vs_expire:expiredState,
      fifo_oldest_artisan:artisans[0],\n      fifo_requests_checked:fifoRequests.length,\n      concurrent_dispatch:coverage,
      latency_ms:{p50:percentile(durations,.50),p95:percentile(durations,.95),p99:percentile(durations,.99),max:Number(Math.max(...durations).toFixed(2))},
      note:'Measurements are from an isolated local database and are not a production capacity claim.'
    },null,2)+'\n');
  } finally {
    await cleanup();
  }
}
main().catch(e=>{process.stderr.write((e.stack||String(e))+'\n');process.exitCode=1;});
