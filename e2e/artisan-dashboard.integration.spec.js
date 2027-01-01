const { test, expect } = require('@playwright/test');
const { Client } = require('pg');

const localUrl = process.env.API_URL;
const anonKey = process.env.ANON_KEY;
const email = process.env.M3ALLEM_E2E_EMAIL;
const password = process.env.M3ALLEM_E2E_PASSWORD;
const dbUrl = process.env.DB_URL;
const artisanId = process.env.M3ALLEM_E2E_ARTISAN_ID;

test.beforeEach(async ({ page }) => {
  if (!localUrl || !anonKey || !email || !password || !dbUrl || !artisanId) {
    throw new Error('Local Supabase integration environment is incomplete.');
  }
  await page.addInitScript(({ url, key }) => {
    window.__M3ALLEM_SUPABASE_CONFIG__ = { url, anonKey: key };
  }, { url: localUrl, key: anonKey });
});

async function signInAndOpenDashboard(page) {
  await page.goto('/');
  const result = await page.evaluate(async ({ url, key, email, password }) => {
    const client = window.supabase.createClient(url, key);
    const { data, error } = await client.auth.signInWithPassword({ email, password });
    return { signedIn: Boolean(data.session), error: error?.message || null };
  }, { url: localUrl, key: anonKey, email, password });
  expect(result.error, result.error || 'Supabase Auth sign-in failed').toBeNull();
  expect(result.signedIn).toBe(true);
  await page.reload();
  await expect(page.locator('#artisanDashboardContent')).toBeVisible({ timeout: 15000 });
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

  await page.getByRole('button', { name: 'قبول العرض' }).first().click();
  await expect(page.locator('#artisanDashboardAssignments')).toContainText('+212611122233');
  await expect(page.locator('#artisanStatFreeLeads')).toHaveText('4');
  await expect(page.locator('#artisanStatOffers')).toHaveText('1');

  await page.getByRole('button', { name: 'بدء تنفيذ الطلب' }).click();
  await expect(page.locator('#artisanDashboardAssignments')).toContainText('قيد التنفيذ');
  await page.getByRole('button', { name: 'تأكيد إتمام الطلب' }).click();
  await expect(page.locator('#artisanStatCompleted')).toHaveText('1');

  await page.getByRole('button', { name: 'رفض العرض' }).click();
  await expect(page.locator('#artisanStatOffers')).toHaveText('0');
  await expect(page.locator('#artisanDashboardOffers')).toContainText('مرفوض');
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
