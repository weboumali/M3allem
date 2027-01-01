const { createClient } = require('@supabase/supabase-js');
const { Client } = require('pg');
const crypto = require('node:crypto');
const fs = require('node:fs');

async function main() {
  const apiUrl = process.env.API_URL;
  const anonKey = process.env.ANON_KEY;
  const serviceRoleKey = process.env.SERVICE_ROLE_KEY;
  const dbUrl = process.env.DB_URL;
  if (!apiUrl || !anonKey || !serviceRoleKey || !dbUrl || !process.env.GITHUB_ENV) {
    throw new Error('Local Supabase environment or GITHUB_ENV is missing.');
  }

  const admin = createClient(apiUrl, serviceRoleKey, { auth: { persistSession: false } });
  const db = new Client({ connectionString: dbUrl });
  const phone = '+2126' + crypto.randomInt(10000000, 99999999);
  const password = crypto.randomBytes(24).toString('hex');
  const created = await admin.auth.admin.createUser({ phone, password, phone_confirm: true });
  if (created.error || !created.data.user) throw created.error || new Error('Auth fixture user was not created.');
  const registrationPhone = '+2127' + crypto.randomInt(10000000, 99999999);
  const registrationPassword = crypto.randomBytes(24).toString('hex');
  const registrationUser = await admin.auth.admin.createUser({
    phone: registrationPhone, password: registrationPassword, phone_confirm: true
  });
  if (registrationUser.error || !registrationUser.data.user) {
    await admin.auth.admin.deleteUser(created.data.user.id);
    throw registrationUser.error || new Error('Artisan registration fixture user was not created.');
  }

  try {
    await db.connect();
    const catalog = await db.query(
      `select t.id as trade_id, c.id as city_id,
              (select n.id from public.neighborhoods n where n.city_id=c.id and n.is_active order by n.name_ar limit 1) as neighborhood_id
         from public.trades t cross join public.cities c
        where t.slug='plumbing' and c.slug='fes' and t.is_active and c.is_active`
    );
    if (!catalog.rows[0]?.neighborhood_id) throw new Error('Fes plumbing catalog fixture is missing.');
    const { trade_id, city_id, neighborhood_id } = catalog.rows[0];
    const userId = created.data.user.id;
    const registrationUserId = registrationUser.data.user.id;

    await db.query('begin');
    await db.query(
      `insert into public.profiles(id,full_name,phone_e164)
       values($1,$2,$3)
       on conflict (id) do update
         set full_name = excluded.full_name,
             phone_e164 = excluded.phone_e164`,
      [userId, 'حرفي اختبار تكاملي', phone]
    );
    await db.query(
      `insert into public.profiles(id,full_name,phone_e164)
       values($1,$2,$3)
       on conflict (id) do update
         set full_name = excluded.full_name,
             phone_e164 = excluded.phone_e164`,
      [registrationUserId, 'حساب تسجيل حرفي جديد', registrationPhone]
    );
    const artisan = await db.query(
      `insert into public.artisans(user_id,trade_id,city_id,display_name,status)
       values($1,$2,$3,$4,'approved') returning id`,
      [userId, trade_id, city_id, 'حرفي اختبار تكاملي']
    );
    const artisanId = artisan.rows[0].id;
    await db.query(
      `insert into public.artisan_service_areas(artisan_id,city_id,neighborhood_id)
       values($1,$2,$3)`,
      [artisanId, city_id, neighborhood_id]
    );

    const offerIds = [];
    for (const label of ['قبول', 'رفض']) {
      const request = await db.query(
        `insert into public.requests(customer_name,customer_phone_e164,trade_id,city_id,neighborhood_id,description,status)
         values($1,$2,$3,$4,$5,$6,'offered') returning id`,
        ['عميل اختبار تكاملي', '+212611122233', trade_id, city_id, neighborhood_id,
         'طلب اختبار تكاملي ' + label + ' العرض']
      );
      const offer = await db.query(
        `insert into public.lead_offers(request_id,artisan_id,status,offered_at,expires_at)
         values($1,$2,'offered',clock_timestamp(),clock_timestamp()+interval '20 minutes') returning id`,
        [request.rows[0].id, artisanId]
      );
      offerIds.push(offer.rows[0].id);
    }
    await db.query('commit');

    process.stdout.write(`::add-mask::${password}\n::add-mask::${registrationPassword}\n`);
    fs.appendFileSync(process.env.GITHUB_ENV,
      `M3ALLEM_E2E_PHONE=${phone}\nM3ALLEM_E2E_PASSWORD=${password}\nM3ALLEM_E2E_ARTISAN_ID=${artisanId}\n` +
      `M3ALLEM_E2E_REGISTRATION_USER_ID=${registrationUserId}\n` +
      `M3ALLEM_E2E_REGISTRATION_PHONE=${registrationPhone}\n` +
      `M3ALLEM_E2E_REGISTRATION_PASSWORD=${registrationPassword}\n`);
    process.stdout.write('Seeded isolated local Auth, artisan, two requests and two offers. Credentials were masked from logs.\n');
  } catch (error) {
    try { await db.query('rollback'); } catch {}
    await admin.auth.admin.deleteUser(created.data.user.id);
    await admin.auth.admin.deleteUser(registrationUser.data.user.id);
    throw error;
  } finally {
    await db.end();
  }
}
main().catch(error => { process.stderr.write(String(error.stack || error) + '\n'); process.exit(1); });
