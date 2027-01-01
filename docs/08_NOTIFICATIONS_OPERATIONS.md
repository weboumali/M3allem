# 08 — تشغيل الإشعارات وعامل المعالجة

- **المالك المرجعي:** إشعارات أحداث الأعمال
- **آخر فحص موثق:** 2027-01-01
- **الحالة:** CORE IMPLEMENTED / DEPLOYED — NOT OPERATIONALLY ENABLED

## 1. فصل القنوات

| القناة | الغرض | المالك |
|---|---|---|
| WhatsApp OTP | تسليم رمز أنشأه Supabase Auth | `whatsapp-auth-hook`؛ الوثيقة 05 |
| WhatsApp business notification | إشعار حرفي بوجود عرض/فرصة | `notification-worker` |

نجاح OTP لا يثبت تشغيل إشعارات الطلبات، والعكس صحيح.

## 2. البنية

```text
Business transaction
  → notification_jobs (idempotency key)
  → claim_notification_jobs (atomic claim / lease)
  → notification-worker Edge Function
  → Meta WhatsApp Cloud API
  → complete / retry / fail / cancel
```

- إنشاء job مرتبط بحدث الأعمال؛ لا يعتمد على نجاح الواجهة.
- الحجز يستخدم `FOR UPDATE SKIP LOCKED` مع lease وfencing token.
- يفحص العامل أن العرض لا يزال قابلاً للتنفيذ قبل الإرسال.
- لا يجوز لعملية قديمة إكمال job بعد انتهاء lease أو استبدال token.

## 3. حالات الطابور والموثوقية

| السلوك | الضابط الحالي |
|---|---|
| Claim | دفعة حتى 10 jobs، lease افتراضي 90 ثانية |
| Retry | backoff تصاعدي؛ وفق قواعد DB/worker |
| فشل نهائي | بعد حد المحاولات المحدد في التنفيذ (افتراضي خمس محاولات) |
| Idempotency | مفتاح فريد للحدث |
| Fencing | lease_token يمنع stale worker من الإكمال |
| Cancel | إذا لم يعد العرض actionable |
| Logging | عدادات وحالات تقنية؛ يمنع OTP/phone/token/payload حساس |

لا يعني إنشاء job أو إكمال claim وصول الرسالة للمستلم. دليل التسليم هو receipt موفر الرسائل مع متابعة الحالة حيث تتوفر.

## 4. حالة النشر

| العنصر | الحالة الموثقة |
|---|---|
| Migration العامل | مسجلة كمطبقة مستضافاً |
| Edge Function | `notification-worker` ACTIVE |
| Gateway JWT | `verify_jwt=false`؛ الحماية عبر `x-worker-secret` |
| pg_net | الإصدار 0.20.4 مثبت في schema extensions وفق الفحص |
| pg_cron / Vault | متاحان في المشروع وفق الفحص |
| Cron للعامل | لم تُنشأ جدولة |
| قالب Meta | لا يوجد اعتماد/مطابقة مثبتة |
| secrets | لا يوجد إثبات اكتمال |
| إرسال فعلي | لم يثبت |

**لا تفعّل العامل ولا تنشئ Cron الآن.** الإرسال مغلق افتراضياً في الكود.

## 5. متطلبات الإعداد

| الاسم | الغرض | نوعه |
|---|---|---|
| `NOTIFICATIONS_ENABLED` | تفعيل صريح | Feature flag |
| `NOTIFICATION_WORKER_SECRET` | حماية استدعاء العامل | Secret، 32 حرفاً على الأقل |
| `SUPABASE_URL` | اتصال قاعدة البيانات | Server config |
| `SUPABASE_SERVICE_ROLE_KEY` | تنفيذ RPC الطابور | Secret |
| `WHATSAPP_ACCESS_TOKEN` | Meta API | Secret |
| `WHATSAPP_PHONE_NUMBER_ID` | معرف المرسل | Server config |
| `WHATSAPP_OFFER_TEMPLATE_NAME` | قالب إشعار العرض | Server config |
| `WHATSAPP_OFFER_TEMPLATE_LANGUAGE` | لغة القالب | Server config |
| `WHATSAPP_GRAPH_API_VERSION` | إصدار Graph API | Server config؛ default في الكود v27.0 |

لا تحفظ القيم في docs أو Git أو المتصفح. لا تستخدم service_role في headers الخاصة بـpg_net؛ استخدم مساراً آمناً مع secret مخصص.

## 6. بوابة التفعيل

لا يتم التفعيل إلا بعد:
1. اعتماد حساب Meta ورقم الإرسال وقالب الرسائل المطابق للـpayload الحالي.
2. ضبط الأسرار في Supabase Edge Function Secrets.
3. مراجعة سر الاستدعاء والجهة الوحيدة المخولة بتشغيل العامل.
4. إنشاء Cron آمن بجدول معتمد، بعد موافقة المالك.
5. إرسال رسالة إلى مستلم تجريبي موافق.
6. إثبات provider receipt، ومعالجة فشل/timeout/retry.
7. مراقبة queue depth وoldest pending age وretry/fail/cancel وprovider errors.
8. اختبار alert وإجراء runbook للتعطيل والتدوير.

أي فشل إشعار لا يغير حالة الطلب أو القبول أو الحصة أو الدفتر.
