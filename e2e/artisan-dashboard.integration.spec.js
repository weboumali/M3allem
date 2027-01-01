const { test, expect } = require('@playwright/test');
const { Client } = require('pg');

const localUrl = process.env.API_URL;
const anonKey = process.env.ANON_KEY;
const phone = process.env.M3ALLEM_E2E_PHONE;
const password = process.env.M3ALLEM_E2E_PASSWORD;
const dbUrl = process.env.DB_URL;
const artisanId = process.env.M3ALLEM_E2E_ARTISAN_ID;

test.beforeEach(async ({ page }) => {
  if (!localUrl || !anonKey || !phone || !password || !dbUrl || !artisanId) {
    throw new Error('Local Supabase integration environment is incomplete.');
  }

  // Preserve browser-side failures in CI output so dashboard initialization
  // errors are actionable instead of appearing only as a hidden element.
  page.on('pageerror', error => console.error('[E2E pageerror]', error.stack || error.message));
  page.on('console', message => {
    if (message.type() === 'error') console.error('[E2E browser console]', message.text());
  });

  await page.addInitScript(({ url, key }) => {
    window.__M3ALLEM_SUPABASE_CONFIG__ = { url, anonKey: key };
  }, { url: localUrl, key: anonKey });
});

async function signInAndOpenDashboard(page) {
  await page.goto('/');
  const result = await page.evaluate(async ({ url, key, phone, password }) => {
    const client = window.supabase.createClient(url, key);
    const { data, error } = await client.auth.signInWithPassword({ phone, password });
    return { signedIn: Boolean(data.session), error: error?.message || null };
  }, { url: localUrl, key: anonKey, phone, password });
  expect(result.error, result.error || 'Supabase Auth sign-in failed').toBeNull();
  expect(result.signedIn).toBe(true);
  await page.reload();
  const dashboardMessage = page.locator('#artisanDashboardStatus');
  try {
    await expect(page.locator('#artisanDashboardContent')).toBeVisible({ timeout: 15000 });
  } catch (error) {
    const diagnostic = await page.evaluate(async () => {
      const status = document.querySelector('#artisanDashboardStatus')?.textContent?.trim() || '(empty)';
      const dashboardHidden = document.querySelector('#artisanDashboardContent')?.classList.contains('hidden') ?? null;
      let session = null;
      let sessionError = null;
      let artisan = null;
      let artisanError = null;
      try {
        const result = await window.supabase.createClient(
          window.__M3ALLEM_SUPABASE_CONFIG__.url,
          window.__M3ALLEM_SUPABASE_CONFIG__.anonKey
        ).auth.getSession();
        session = result.data.session?.user?.id || null;
        sessionError = result.error?.message || null;
      } catch (cause) { sessionError = cause.message; }
      if (session) {
        try {
          const result = await window.supabase.createClient(
            window.__M3ALLEM_SUPABASE_CONFIG__.url,
            window.__M3ALLEM_SUPABASE_CONFIG__.anonKey
          ).from('artisans').select('id,status').eq('user_id', session).maybeSingle();
          artisan = result.data?.id || null;
          artisanError = result.error?.message || null;
        } catch (cause) { artisanError = cause.message; }
      }
      return { status, dashboardHidden, sessionUserId: session, sessionError, artisanId: artisan, artisanError };
    });
    throw new Error(`Dashboard did not initialize after session restore. Diagnostics: ${JSON.stringify(diagnostic)}`, { cause: error });
  }
  await expect(page.locator('#artisanDashboardWelcome')).toContainText('حرفي اختبار تكاملي');
}

test('real Auth, RLS, RPC offer lifecycle, PII boundary and assignment status', async ({ page }) => {
  await signInAndOpenDashboard(page);

  await expect(page.locator('#artisanStatOffers')).toHaveText('2');
  await expect(page.locator('#artisanDashboardOffers')).not.toContainText('+212611122233');

  const anonCheck = await page.evaluate(async ({ url, key }) => {
    const client = window.supabase.createClient(url, key, {
      auth: { persistSession: false, autoRefreshToken: false }
    });
    const { data, error } = await client.from('requests').select('id,customer_phone_e164');
    const { data: dashboard, error: dashboardError } = await client.rpc('get_my_artisan_dashboard');
    return {
      requestRows: data?.length ?? null,
      requestError: error?.code || null,
      dashboardReturned: dashboard !== null,
      dashboardError: dashboardError?.code || null
    };
  }, { url: localUrl, key: anonKey });
  expect(anonCheck.requestError).toBeNull();
  expect(anonCheck.requestRows).toBe(0);
  expect(anonCheck.dashboardReturned).toBe(false);
  expect(anonCheck.dashboardError).not.toBeNull();

  await page.locator('#artisanDashboardOffers').getByRole('button', { name: 'قبول العرض', exact: true }).first().click();
  await expect(page.locator('#artisanDashboardAssignments')).toContainText('+212611122233');
  await expect(page.locator('#artisanStatFreeLeads')).toHaveText('4');
  await expect(page.locator('#artisanStatOffers')).toHaveText('1');

  await page.getByRole('button', { name: 'بدء تنفيذ الطلب' }).click();
  await expect(page.locator('#artisanDashboardAssignments')).toContainText('قيد التنفيذ');
  await page.getByRole('button', { name: 'تأكيد إتمام الطلب' }).click();
  await expect(page.locator('#artisanStatCompleted')).toHaveText('1');

  await page.locator('#artisanDashboardOffers').getByRole('button', { name: 'رفض العرض', exact: true }).click();
  await expect(page.locator('#artisanStatOffers')).toHaveText('0');
  await expect(page.locator('#artisanDashboardOffers')).toContainText('رفضت العرض');
  await expect(page.locator('#artisanStatFreeLeads')).toHaveText('4');

  const db = new Client({ connectionString: dbUrl });
  await db.connect();
  try {
    const verification = await db.query(
      `select
         (select count(*)::int from public.financial_ledger
           where artisan_id=$1 and event_type='free_lead_consumed') as free_events,
         (select free_leads_remaining from public.artisans where id=$1) as quota_remaining,
         (select count(*)::int from public.assignments
           where artisan_id=$1 and status='completed') as completed_assignments,
         (select count(*)::int from public.lead_offers
           where artisan_id=$1 and status='rejected') as rejected_offers,
         (select count(*)::int from public.financial_ledger
           where artisan_id=$1 and event_type='paid_lead_simulated') as simulated_paid_events`,
      [artisanId]
    );
    expect(verification.rows[0]).toEqual({
      free_events: 1,
      quota_remaining: 4,
      completed_assignments: 1,
      rejected_offers: 1,
      simulated_paid_events: 0
    });
  } finally {
    await db.end();
  }
});
