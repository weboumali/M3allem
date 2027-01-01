const { test, expect } = require('@playwright/test');
const { randomBytes } = require('node:crypto');

const localUrl = process.env.API_URL;
const anonKey = process.env.ANON_KEY;

test.beforeEach(async ({ page }) => {
  if (!localUrl || !anonKey) throw new Error('Local Supabase integration environment is incomplete.');
  page.on('pageerror', error => console.error('[customer E2E pageerror]', error.stack || error.message));
  await page.addInitScript(({ url, key }) => {
    window.__M3ALLEM_SUPABASE_CONFIG__ = { url, anonKey: key };
  }, { url: localUrl, key: anonKey });
});

test('guest creates a request, receives a secret tracking token, and sees real server status', async ({ page }) => {
  await page.goto('/');
  await expect.poll(async () => page.locator('#cCity option[value=\"fes\"]').count()).toBe(1);
  await page.locator('#cName').fill('عميل اختبار رحلة العميل');
  await page.locator('#cPhone').fill('0612345678');
  await page.locator('#cService').selectOption({ label: 'السباكة' });
  await page.locator('#cCity').selectOption('fes');
  await expect.poll(async () => page.locator('#cNeighborhood option').count()).toBeGreaterThan(1);
  await page.locator('#cNeighborhood').selectOption({ index: 1 });
  await page.locator('#cDescription').fill('أحتاج إلى إصلاح تسرب مياه في المطبخ بشكل عاجل.');

  await page.locator('#clientOrderForm').locator('button[type="submit"]').click();
  await expect(page.locator('#clientOrderSuccess')).toBeVisible();
  const reference = await page.locator('#clientRequestReference').textContent();
  const token = await page.locator('#clientTrackingSecret').inputValue();
  expect(reference).toMatch(/^M3-[A-F0-9]{8}$/);
  expect(token).toMatch(/^[a-f0-9]{64}$/);
  await expect(page.locator('#customerTrackingResult')).toBeVisible();
  await expect(page.locator('#trackStatusText')).toContainText('تم استلام الطلب');

  const checks = await page.evaluate(async ({ url, key, token }) => {
    const client = window.supabase.createClient(url, key, {
      auth: { persistSession: false, autoRefreshToken: false }
    });
    const directRead = await client.from('requests').select('id,customer_phone_e164');
    const tracking = await client.rpc('track_customer_request', { p_tracking_token: token });
    const invalid = await client.rpc('track_customer_request', { p_tracking_token: 'f'.repeat(64) });
    return {
      directReadRows: directRead.data?.length ?? null,
      directReadError: directRead.error?.code || null,
      trackingRows: tracking.data?.length ?? null,
      trackingFields: tracking.data?.[0] ? Object.keys(tracking.data[0]).sort() : [],
      leakedPhone: JSON.stringify(tracking.data || []).includes('0612345678'),
      invalidRows: invalid.data?.length ?? null
    };
  }, { url: localUrl, key: anonKey, token });
  expect(checks.directReadError).toBeNull();
  expect(checks.directReadRows).toBe(0);
  expect(checks.trackingRows).toBe(1);
  expect(checks.trackingFields).toEqual([
    'city_name','created_at','neighborhood_name','public_status','request_reference','service_name'
  ]);
  expect(checks.leakedPhone).toBe(false);
  expect(checks.invalidRows).toBe(0);

  const retry = await page.evaluate(async ({ url, key, token }) => {
    const client = window.supabase.createClient(url, key, {
      auth: { persistSession: false, autoRefreshToken: false }
    });
    const catalog = await Promise.all([
      client.from('trades').select('id').eq('slug','plumbing').single(),
      client.from('cities').select('id').eq('slug','fes').single()
    ]);
    const neighborhood = await client.from('neighborhoods').select('id')
      .eq('city_id',catalog[1].data.id).eq('is_active',true).limit(1).single();
    const created = await client.rpc('create_customer_request', {
      p_customer_name:'عميل اختبار رحلة العميل',
      p_customer_phone_e164:'+212612345678',
      p_trade_id:catalog[0].data.id,
      p_city_id:catalog[1].data.id,
      p_neighborhood_id:neighborhood.data.id,
      p_description:'أحتاج إلى إصلاح تسرب مياه في المطبخ بشكل عاجل.',
      p_tracking_token:token
    });
    return { id:created.data, error:created.error?.message || null };
  }, { url: localUrl, key: anonKey, token });
  expect(retry.error).toBeNull();
  expect(retry.id).toBeTruthy();
  expect('M3-' + retry.id.slice(0, 8).toUpperCase()).toBe(reference);
});

test('confirmed request stays successful when local storage and clipboard are unavailable', async ({ page }) => {
  await page.addInitScript(() => {
    const originalSetItem = Storage.prototype.setItem;
    Storage.prototype.setItem = function (key, value) {
      if (key === 'm3allem.customerTrackingToken' && this === window.localStorage) {
        throw new Error('simulated local storage failure');
      }
      return originalSetItem.call(this, key, value);
    };
    Object.defineProperty(navigator, 'clipboard', {
      configurable: true,
      value: { writeText: async () => { throw new Error('simulated clipboard failure'); } }
    });
    document.execCommand = () => false;
  });

  await page.goto('/');
  await expect.poll(async () => page.locator('#cCity option[value="fes"]').count()).toBe(1);
  await page.locator('#cName').fill('عميل اختبار تعذر التخزين');
  await page.locator('#cPhone').fill('0612345678');
  await page.locator('#cService').selectOption({ label: 'السباكة' });
  await page.locator('#cCity').selectOption('fes');
  await expect.poll(async () => page.locator('#cNeighborhood option').count()).toBeGreaterThan(1);
  await page.locator('#cNeighborhood').selectOption({ index: 1 });
  await page.locator('#cDescription').fill('اختبار فصل نجاح الطلب عن التخزين المحلي.');
  await page.locator('#clientOrderForm').locator('button[type="submit"]').click();

  await expect(page.locator('#clientOrderSuccess')).toBeVisible();
  await expect(page.locator('#clientOrderError')).toBeHidden();
  await expect(page.locator('#clientTrackingSecret')).toHaveValue(/^[a-f0-9]{64}$/);
  await expect(page.locator('#customerTrackingStorageStatus')).toContainText('تعذر حفظ الرمز');
  await page.locator('#clientOrderSuccess button[onclick="copyCustomerTrackingToken()"]').click();
  await expect(page.locator('#customerTrackingCopyFeedback')).toContainText('تعذر النسخ تلقائياً');
});
