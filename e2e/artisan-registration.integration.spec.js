const { test, expect } = require('@playwright/test');
const { Client } = require('pg');

const localUrl = process.env.API_URL;
const anonKey = process.env.ANON_KEY;
const phone = process.env.M3ALLEM_E2E_REGISTRATION_PHONE;
const password = process.env.M3ALLEM_E2E_REGISTRATION_PASSWORD;
const userId = process.env.M3ALLEM_E2E_REGISTRATION_USER_ID;
const dbUrl = process.env.DB_URL;

test.beforeEach(async ({ page }) => {
  if (!localUrl || !anonKey || !phone || !password || !userId || !dbUrl) {
    throw new Error('Fresh artisan registration E2E environment is incomplete.');
  }

  page.on('pageerror', error => console.error('[E2E pageerror]', error.stack || error.message));
  page.on('console', message => {
    if (message.type() === 'error') console.error('[E2E browser console]', message.text());
  });
  await page.addInitScript(({ url, key }) => {
    window.__M3ALLEM_SUPABASE_CONFIG__ = { url, anonKey: key };
  }, { url: localUrl, key: anonKey });
});

test('new phone-confirmed user submits artisan profile and reaches pending review', async ({ page }) => {
  await page.goto('/');
  const auth = await page.evaluate(async ({ url, key, phone, password }) => {
    const client = window.supabase.createClient(url, key);
    const { data, error } = await client.auth.signInWithPassword({ phone, password });
    return { userId: data.user?.id || null, phone: data.user?.phone || null, error: error?.message || null };
  }, { url: localUrl, key: anonKey, phone, password });

  expect(auth.error, auth.error || 'Fresh fixture sign-in failed').toBeNull();
  expect(auth.userId).toBe(userId);
  // Supabase Auth canonicalizes Moroccan phone values by stripping the leading '+'.
  // The application normalizes this back to E.164 before populating the registration form.
  expect(auth.phone).toBe(phone.replace(/^\+/, ''));

  await page.reload();
  await page.getByRole('tab', { name: /حرفي/ }).click();
  await expect(page.locator('#artisanAuthenticatedState')).toBeVisible();
  await expect(page.locator('#artisanRegForm')).toBeVisible();
  await expect(page.locator('#aPhone')).toHaveValue(phone);

  await expect.poll(async () => page.locator('#aCity option').count()).toBeGreaterThan(1);
  await page.locator('#aName').fill('حرفي اختبار تسجيل جديد');
  await page.locator('#aProfession').selectOption('سباكة');
  await page.locator('#aCity').selectOption('fes');
  const coverage = page.locator('#aNeighborhoodOptions input[type="checkbox"]');
  await expect(coverage.first()).toBeVisible();
  await coverage.first().check();
  await page.locator('#aExperience').fill('7');
  await page.locator('#aBio').fill('خبرة في إصلاح التسربات وتركيب تجهيزات السباكة.');

  await page.locator('#artisanRegBtn').click();

  // The UI must leave the registration form only after the server confirms
  // the atomic artisan + service-area RPC and then re-reads the pending row.
  await expect(page.locator('#artisanRegForm')).toBeHidden({ timeout: 15000 });
  await expect(page.locator('#artisanAuthStatus')).toContainText('قيد المراجعة');
  await expect(page.locator('#artisanCoverageManager')).toBeVisible();

  const db = new Client({ connectionString: dbUrl });
  await db.connect();
  try {
    const result = await db.query(
      'select a.id as artisan_id, a.status, a.display_name, a.experience_years, ' +
      'a.bio, t.slug as trade_slug, c.slug as city_slug, ' +
      'count(sa.id)::int as coverage_count, ' +
      'count(*) filter (where n.is_active)::int as active_coverage_count, ' +
      'p.full_name, p.phone_e164 ' +
      'from public.artisans a ' +
      'join public.trades t on t.id=a.trade_id ' +
      'join public.cities c on c.id=a.city_id ' +
      'join public.profiles p on p.id=a.user_id ' +
      'left join public.artisan_service_areas sa on sa.artisan_id=a.id ' +
      'left join public.neighborhoods n on n.id=sa.neighborhood_id ' +
      'where a.user_id=$1 ' +
      'group by a.id,t.slug,c.slug,p.full_name,p.phone_e164',
      [userId]
    );
    expect(result.rows).toHaveLength(1);
    expect(result.rows[0]).toMatchObject({
      status: 'pending',
      display_name: 'حرفي اختبار تسجيل جديد',
      experience_years: 7,
      bio: 'خبرة في إصلاح التسربات وتركيب تجهيزات السباكة.',
      trade_slug: 'plumbing',
      city_slug: 'fes',
      coverage_count: 1,
      active_coverage_count: 1,
      full_name: 'حرفي اختبار تسجيل جديد',
      phone_e164: phone
    });
    expect(result.rows[0].artisan_id).toBeTruthy();

    const noPrematureDispatch = await db.query(
      'select count(*)::int as count from public.lead_offers lo ' +
      'join public.artisans a on a.id=lo.artisan_id where a.user_id=$1',
      [userId]
    );
    expect(noPrematureDispatch.rows[0].count).toBe(0);
  } finally {
    await db.end();
  }
});
