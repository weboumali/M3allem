# 06 — إعداد المنصة والاستضافة والنطاق والمتغيرات

- **المالك المرجعي:** GitHub وVercel وSupabase configuration
- **آخر فحص خارجي موثق:** 2027-01-01
- **قاعدة:** لا يحتوي هذا الملف على قيم أسرار.

## 1. المستودع ومصدر الشيفرة

| العنصر | القيمة |
|---|---|
| GitHub repository | `weboumali/M3allem` |
| فرع الإنتاج المرجعي | `main` |
| خط الأساس بعد PR #27 | `42e7945879f687b41b5464cf2992c1644dffd1c6` |
| CI workflow | `.github/workflows/supabase-tests.yml` |
| مستودع المهاجرات | `supabase/migrations/` |

## 2. Vercel

| العنصر | القيمة / الحالة |
|---|---|
| Project | `m3allem` |
| Project ID | `prj_kUuV56PI8yHrAYthoyoHqqdIBwt2` |
| لوحة المشروع | https://vercel.com/weboumali/m3allem |
| نطاق نشر موثق | https://m3allem-lwdwrdiy1-weboumali.vercel.app |
| نطاق نشر أقدم | https://m3allem-weboumali.vercel.app (مرجع تاريخي؛ لا تفترض أنه alias حالي) |
| Git integration | `weboumali/M3allem`, branch `main` |
| حماية الوصول | Vercel SSO: `all_except_custom_domains` في آخر فحص |
| قرار الإطلاق | لا تفتح الوصول العام قبل إغلاق بوابات الوثيقة 10 |

لم يوثق هذا الفحص وجود custom domain نهائي معتمد. يجب التحقق من Domains في Vercel ومن DNS لدى المسجل قبل تسجيل اسم نطاق أو تعديل سجلاته. لا تخترع اسم نطاق إنتاجي.

## 3. Supabase

| العنصر | القيمة |
|---|---|
| المشروع | M3allem |
| Project ref | `svmmvvpnsldkaezkiztr` |
| API URL | `https://svmmvvpnsldkaezkiztr.supabase.co` |
| لوحة المشروع | https://supabase.com/dashboard/project/svmmvvpnsldkaezkiztr |
| قاعدة البيانات | PostgreSQL |
| وظائف Edge | `whatsapp-auth-hook`, `admin-api`, `notification-worker` |

لا توثق كلمات مرور DB أو مفاتيح anon/service role أو قيم secrets.

## 4. إعداد الواجهة الحالي

- `index.html` يدعم override اختياري عبر `window.__M3ALLEM_SUPABASE_CONFIG__` ويستخدم fallback مضمن لعنوان المشروع ومفتاح publishable عام.
- `admin.html` يحتوي إعداد Supabase ثابتاً في الشيفرة.
- المفتاح publishable/anon مصمم للاستخدام العام مع RLS، لكنه ليس بديلاً عن ضوابط قاعدة البيانات.
- `package.json` لا يحتوي build script؛ النشر الحالي للملفات الثابتة.
- لا يوجد دليل في المستودع أن متغيرات Vercel Environment Variables تُحقن تلقائياً في HTML. كما لم تكن هناك متغيرات مسجلة في لوحة Vercel وقت آخر فحص.

**لا تضف متغيرات Vercel غير مستهلكة.** إذا تقرر نقل الإعداد إلى البيئة، يجب أولاً إضافة آلية حقن/قراءة صريحة في build أو runtime config، وتوحيد index.html وadmin.html، ثم اختبار Preview وProduction. لا تضع service_role أو أسرار Meta في المتصفح.

## 5. مصفوفة المتغيرات والأسرار

| المتغير / الإعداد | موضعه الصحيح | النوع | ملاحظة |
|---|---|---|---|
| `window.__M3ALLEM_SUPABASE_CONFIG__.url` | تهيئة runtime للواجهة | Public | override اختياري في index |
| `window.__M3ALLEM_SUPABASE_CONFIG__.anonKey` | تهيئة runtime للواجهة | Public | publishable/anon فقط |
| `SUPABASE_URL` | Edge Functions | Server config | متاح للخدمة/بيئة Supabase |
| `SUPABASE_ANON_KEY` | Edge Functions | Public server-side config | admin-api يستخدمه مع JWT المتصل |
| `SUPABASE_SERVICE_ROLE_KEY` | Edge Functions فقط | Secret | ممنوع في المتصفح |
| `SEND_SMS_HOOK_SECRET` | whatsapp-auth-hook | Secret | توقيع Auth Hook |
| `WHATSAPP_ACCESS_TOKEN` | Edge Functions | Secret | لا يوضع في Git أو Vercel public |
| `WHATSAPP_PHONE_NUMBER_ID` | Edge Functions | Server config | معرف مزود، ليس token |
| `WHATSAPP_TEMPLATE_NAME` / `LANGUAGE` | OTP Edge Function | Server config | يجب مطابقة Meta |
| `WHATSAPP_OFFER_TEMPLATE_NAME` / `LANGUAGE` | notification-worker | Server config | قالب إشعارات الأعمال |
| `NOTIFICATION_WORKER_SECRET` | notification-worker + caller | Secret | 32 حرفاً على الأقل وفق الكود |
| `NOTIFICATIONS_ENABLED` | notification-worker | Feature flag | يجب أن يبقى غير مفعل حتى بوابة الوثيقة 08 |

قد تتطلب وظائف Edge متغيرات مدمجة توفرها Supabase؛ تحقق من إعداد الخدمة بدلاً من نسخ قيمها في هذا الملف.

## 6. DNS والدومين

قبل اعتماد نطاق مخصص:
1. يحدد المالك الاسم النهائي ويثبت ملكيته لدى المسجل.
2. يضاف النطاق في Vercel ويُتبع سجل DNS الذي تعرضه Vercel حرفياً.
3. تتحقق حالة النطاق وHTTPS.
4. تُراجع Supabase Auth Site URL وAdditional Redirect URLs.
5. تُراجع CORS origins وredirect/callback URLs والقوالب التي تحمل روابط.
6. تختبر sign-in / sign-out / OTP / tracking / admin على Preview ثم Production.
7. يراجع SSO: الاستثناءات للنطاقات المخصصة قد تغير سطح الوصول؛ لا تعطّل الحماية ضمنياً.

## 7. البيئات والنشر

| البيئة | الاستخدام | ضوابط |
|---|---|---|
| Local | تطوير واختبار | Supabase local + بيانات اصطناعية |
| Preview | معاينة محمية | لا تستخدم أسرار الإنتاج إلا بقرار منفصل |
| Production | الخدمات المستضافة | تغييرات معتمدة، مراجعة، rollback وخطة تحقق |

آخر نشر موثق بعد دمج PR #27 كان READY في Vercel production، لكن المشروع بقي محمياً بـSSO. حالة النشر لا تعني إطلاقاً عاماً.

## 8. إدارة الأسرار

- الأسرار تنشأ وتدار في لوحة الخدمة المعنية أو secret manager.
- لا ترسل في المحادثات أو Issues أو ملفات docs أو Git.
- لا تطبعها في CI logs.
- تدوير السر يحتاج تنسيقاً بين المصدر والمستهلك والتحقق من نجاح التدوير.
- لا تنشئ أو تغير secret أو حساب أو DNS أو SSO دون تفويض صريح.
