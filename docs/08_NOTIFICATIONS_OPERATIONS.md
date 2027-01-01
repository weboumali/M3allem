# 08 — تشغيل الإشعارات وعامل المعالجة

- **المالك المرجعي:** إشعارات أحداث الأعمال
- **آخر فحص موثق:** 2027-01-01
- **الحالة:** CORE IMPLEMENTED / DEPLOYED — NOT OPERATIONALLY ENABLED

## 1. فصل القنوات

| القناة | الغرض | المالك |
|---|---|---|
| WhatsApp OTP | تسليم رمز أنشأه Supabase Auth | `whatsapp-auth-hook`؛ الوثيقة 05 |
| WhatsApp business notification | إشعار حرفي بوجود عرض طلب خدمة/فرصة عمل | `notification-worker` |

نجاح OTP لا يثبت تشغيل إشعارات الطلبات، والعكس صحيح.

## 2. البنية

```text
Business transaction
  → notification_jobs (idempotency key)
  → claim_notification_jobs (استلام ذري للمهمة / حجز مؤقت)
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
| Retry | تأخير تصاعدي بين محاولات إعادة المحاولة؛ وفق قواعد DB/worker |
| فشل نهائي | بعد حد المحاولات المحدد في التنفيذ (افتراضي خمس محاولات) |
| Idempotency | مفتاح فريد للحدث |
| Fencing | lease_token يمنع stale worker من الإكمال |
| Cancel | إذا لم يعد العرض actionable |
| Logging | عدادات وحالات تقنية؛ يمنع OTP/phone/token/payload حساس |

لا يعني إنشاء job أو إكمال claim وصول الرسالة للمستلم. دليل التسليم هو إيصال تأكيد الاستلام من مزود الرسائل مع متابعة الحالة حيث تتوفر.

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
6. إثبات إيصال تأكيد الاستلام من المزود، ومعالجة فشل/timeout/retry.
7. مراقبة queue depth وoldest pending age وretry/fail/cancel وprovider errors.
8. اختبار alert وإجراء runbook للتعطيل والتدوير.

أي فشل إشعار لا يغير حالة الطلب أو القبول أو الحصة أو الدفتر.


## 7. عقد قالب إشعار العرض وحدود التسليم

القالب العربي المقترح محايد للعلامة ولا يحتاج إلى رابط أو زر قبول مباشر. يجب اعتماد النص النهائي من Meta ومطابقة ترتيب متغيراته مع payload قبل التفعيل.

**اسم مقترح:** platform_new_offer_ar  
**الفئة المقترحة:** Utility؛ التصنيف النهائي من Meta.  
**Header:** لا يوجد.

**Body المقترح:**

مرحباً {{1}} 👋  
لديك عرض عمل جديد عبر المنصة.  
🔧 الخدمة: {{2}}  
📍 المدينة: {{3}}  
📌 الحي: {{4}}  
🔖 رقم الطلب: {{5}}  
⏳ أمامك 25 دقيقة للاطلاع على العرض واتخاذ قرارك من حسابك.  
افتح حسابك في المنصة لمراجعة التفاصيل والرد. لا تشارك رمز التحقق أو بيانات الدخول مع أي شخص.

| المتغير | القيمة |
|---|---|
| {{1}} | اسم الحرفي |
| {{2}} | اسم الخدمة |
| {{3}} | المدينة |
| {{4}} | الحي أو «غير محدد» |
| {{5}} | مرجع مختصر للطلب |

لا يتضمن القالب اسم العميل أو هاتفه أو وصف الطلب. ولا يتضمن زر قبول مباشر؛ يظل القبول داخل حساب الحرفي ويمر عبر RPC الذري.

### جدولة انتهاء العروض مقابل جدولة العامل

هناك مهمتان مختلفتان يجب عدم الخلط بينهما:

- انتهاء عروض العمل مجدول عبر pg_cron بوظيفة نشطة كل دقيقة تستدعي expire_due_lead_offers وفق آخر فحص موثق.
- notification-worker لا يملك Cron job حتى آخر فحص موثق؛ وجود pg_cron وVault وpg_net لا يعني أن جدولة العامل قد أُنشئت.

عند اعتماد جدولة العامل مستقبلاً، يجب تخزين Project URL وNOTIFICATION_WORKER_SECRET في Supabase Vault، واستدعاء /functions/v1/notification-worker مع x-worker-secret فقط. لا تضف service_role أو مفتاحاً سرياً إلى headers أو SQL أو Git، ولا تضف apikey ما دام handler لا يعتمد عليه. يجب مراجعة صلاحيات net.http_post وبيانات الطابور/headers المخزنة في pg_net قبل الجدولة.

### حد ضمان التسليم

التسليم الخارجي at-least-once وليس exactly-once. إذا قبل Meta الرسالة ثم انقطع الاتصال قبل وصول receipt، فقد تعاد المحاولة وتصل رسالة مكررة. لذلك لا تعد الواجهة بتسليم فريد أو مؤكد للمستلم لمجرد نجاح طلب HTTP؛ سجّل provider message ID وراقب حالات المزود حيث تتوفر. فشل الإشعار لا يغير حالة الطلب أو العرض أو حصة الحرفي أو الدفتر.

