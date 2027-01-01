# منصة M3allem — منصة مركزية لدعم الحرفيين في المغرب

> «معلّم» اسم عمل مؤقت؛ العلامة التجارية والنطاق قابلان للتغيير ولا يدخلان في منطق المجال.

منصة رقمية تربط العملاء بالحرفيين حسب الخدمة والمدينة والحي. تعتمد قاعدة البيانات والخدمات الخادمية كمصدر للحقيقة، وتفصل بين مسار العميل والحرفي والإدارة.

## ابدأ من المراجع الهندسية

المرجع المركزي الوحيد هو [فهرس النظام](docs/00_SYSTEM_INDEX.md). يحتوي مجلد docs على 12 مرجعاً موضوعياً:

| # | المرجع | الموضوع |
|---:|---|---|
| 00 | [System Index](docs/00_SYSTEM_INDEX.md) | الفهرس والحوكمة |
| 01 | [Product Domain](docs/01_PRODUCT_DOMAIN.md) | المنتج والكيانات والحالات |
| 02 | [Business Rules](docs/02_BUSINESS_RULES.md) | قواعد العمل والمال والتوزيع |
| 03 | [System Architecture](docs/03_SYSTEM_ARCHITECTURE.md) | المعمارية والتدفقات |
| 04 | [Database & Security](docs/04_DATABASE_SECURITY.md) | Supabase وPostgreSQL والأمن |
| 05 | [Auth & Integrations](docs/05_AUTH_INTEGRATIONS.md) | Auth وOTP والتكاملات |
| 06 | [Platform Configuration](docs/06_PLATFORM_CONFIGURATION.md) | GitHub وVercel والدومين والبيئات |
| 07 | [Frontend Specification](docs/07_FRONTEND_SPECIFICATION.md) | الواجهات والعقود |
| 08 | [Notifications Operations](docs/08_NOTIFICATIONS_OPERATIONS.md) | طابور الإشعارات والعامل |
| 09 | [Testing & Verification](docs/09_TESTING_VERIFICATION.md) | CI والاختبارات والأدلة |
| 10 | [Production Readiness](docs/10_PRODUCTION_READINESS.md) | الجاهزية والفجوات |
| 11 | [Decisions & Changelog](docs/11_DECISIONS_CHANGELOG.md) | القرارات والتغييرات |

## حالة الإطلاق

**NO-GO للإطلاق العام** وفق آخر قرار موثق. تم نشر الواجهة على Vercel مع حماية SSO؛ لا تفتح الوصول العام قبل إغلاق بوابات الوثيقة 10. نشر الكود لا يعني اكتمال OTP أو إشعارات WhatsApp أو تفويض الإدارة أو الاستعادة والمراقبة.

## بنية المستودع

- `index.html` — واجهة العميل والحرفي.
- `admin.html` — واجهة الإدارة الأولية.
- `supabase/migrations/` — تغييرات المخطط.
- `supabase/tests/` — اختبارات قاعدة البيانات.
- `supabase/functions/` — وظائف الخادم.
- `e2e/` — اختبارات Playwright والتزامن.
- `.github/workflows/` — CI.
- `docs/` — 12 مرجعاً هندسياً.

## أوامر الاختبار

- `npm run test:e2e`
- `npm run test:e2e:integration`
- `npm run test:concurrency`
- `supabase test db` (بعد بدء Supabase المحلي)

اختبارات CI تستخدم بيئة محلية معزولة؛ لا توجه اختبارات seed أو الضغط إلى مشروع الإنتاج.

## روابط التشغيل

- [GitHub repository](https://github.com/weboumali/M3allem)
- [GitHub Actions](https://github.com/weboumali/M3allem/actions)
- [Supabase project](https://supabase.com/dashboard/project/svmmvvpnsldkaezkiztr)
- [Vercel project](https://vercel.com/weboumali/m3allem)
