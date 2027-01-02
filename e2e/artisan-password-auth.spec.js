const { test, expect } = require('@playwright/test');

test('artisan auth exposes phone and password only, with no OTP controls', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('tab', { name: /حرفي/ }).click();
  await expect(page.locator('#artisanAuthPhone')).toBeVisible();
  await expect(page.locator('#artisanAuthPassword')).toBeVisible();
  await expect(page.locator('#artisanSignInBtn')).toBeVisible();
  await expect(page.locator('#artisanSignUpBtn')).toBeVisible();
  await expect(page.locator('#artisanAuthOtp')).toHaveCount(0);
  await expect(page.locator('#artisanSendOtpBtn')).toHaveCount(0);
  await expect(page.locator('#artisanVerifyOtpBtn')).toHaveCount(0);
});

test('Moroccan phone normalization rejects invalid phone numbers', async ({ page }) => {
  await page.goto('/');
  const result = await page.evaluate(() => ({
    local: normalizeMoroccanPhone('0612345678'),
    international: normalizeMoroccanPhone('+212612345678'),
    invalidPrefix: normalizeMoroccanPhone('0812345678'),
    tooShort: normalizeMoroccanPhone('061234567')
  }));
  expect(result.local).toBe('+212612345678');
  expect(result.international).toBe('+212612345678');
  expect(result.invalidPrefix).toBeNull();
  expect(result.tooShort).toBeNull();
});

test('single logo click keeps scroll-to-top and triple click opens protected admin route', async ({ page }) => {
  await page.route('**/admin.html', route => route.fulfill({
    status: 200,
    contentType: 'text/html',
    body: '<!doctype html><title>admin-route-test</title>'
  }));
  await page.goto('/');
  await page.evaluate(() => window.scrollTo(0, 800));
  await page.locator('#siteLogo').click();
  await expect.poll(() => page.evaluate(() => window.scrollY)).toBeLessThan(10);
  await page.locator('#siteLogo').click();
  await page.locator('#siteLogo').click();
  await expect(page).toHaveURL(/\/admin\.html$/);
  await expect(page).toHaveTitle('admin-route-test');
});
