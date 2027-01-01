# 32 — عامل الإشعارات P2-A

## الحالة

هذا التنفيذ يضيف نواة العامل إلى المستودع: حجز ذري، lease مؤقت، fencing token، backoff، استعادة العمل المتروك، وحالات فشل نهائية. لا يعني دمج الشيفرة أن الإرسال الحقيقي أصبح نشطاً.

**الإرسال مغلق افتراضياً.** لن يحجز العامل أي مهمة ما لم تضبط جميع الإعدادات السرية وNOTIFICATIONS_ENABLED=true. لا يتم نشر العامل أو جدولة استدعائه في Supabase المستضاف ضمن هذا التغيير.

## تدفق العمل

1. ينشئ app_private.create_next_offer سجل lead_offer_created داخل معاملة إنشاء العرض، بمفتاح lead-offer:<offer_id>. هذا الجزء موجود مسبقاً ولا نكرر أو نغير dispatch.
2. يستدعي العامل claim_notification_jobs عبر service_role. يحجز RPC المهام بترتيب available_at/created_at مع FOR UPDATE SKIP LOCKED.
3. لكل مهمة lease_token وlease_expires_at. انتهاء lease يسمح لعامل آخر باستعادة المهمة، ويمنع fencing token القديم من إتمامها.
4. يفحص العامل أن العرض ما زال offered وغير منتهي قبل محاولة الإرسال. وإلا يحول المهمة إلى cancelled.
5. عند نجاح المزود يحفظ sent_at وprovider_message_id. عند الخطأ المؤقت يعيد المهمة إلى pending بتأخير تصاعدي (15 ثانية ثم 30 ثم 60... حتى ساعة). بعد خمس محاولات افتراضياً تتحول إلى failed نهائية.
6. لا تُخزن نصوص استجابة Meta أو أرقام الهواتف في logs؛ يسجل فقط عدد النتائج ورموز أخطاء تقنية محدودة.

## قالب WhatsApp عربي محايد العلامة

لا يحتاج القالب إلى نطاق أو رابط CTA. الاسم التجاري ليس جزءاً من القالب، ويمكن تغيير العلامة لاحقاً دون تعديل قاعدة البيانات أو العامل.

- الاسم المقترح: platform_new_offer_ar
- الفئة المقترحة: Utility (Meta هي صاحبة التصنيف النهائي)
- اللغة: اختر Arabic في WhatsApp Manager واضبط رمز اللغة الدقيق الذي تعيده Meta.
- Header: لا شيء
- Body:

مرحباً {{1}} 👋
لديك عرض عمل جديد عبر المنصة.
🔧 الخدمة: {{2}}
📍 المدينة: {{3}}
📌 الحي: {{4}}
🔖 رقم الطلب: {{5}}
⏳ أمامك 25 دقيقة للاطلاع على العرض واتخاذ قرارك من حسابك.
افتح حسابك في المنصة لمراجعة التفاصيل والرد. لا تشارك رمز التحقق أو بيانات الدخول مع أي شخص.

- المتغيرات: اسم الحرفي، اسم الخدمة، المدينة، الحي (أو «غير محدد»)، مرجع مختصر للطلب.
- لا يتضمن القالب اسم العميل أو هاتفه أو وصف الطلب أو أي بيانات شخصية للعميل.
- لا يتضمن زر قبول مباشر. القبول يظل داخل الحساب ويمر عبر RPC الذري الحالي.
- لا ترسل رسائل قبل اعتماد Meta للقالب والتحقق من إعدادات WhatsApp Business.

## إعدادات الخادم المطلوبة قبل التفعيل

Edge Function secrets (لا تضعها في Git أو الواجهة):

| Secret | الغرض |
|---|---|
| NOTIFICATION_WORKER_SECRET | سر داخلي طويل وعشوائي للتحقق من استدعاء العامل |
| NOTIFICATIONS_ENABLED | يجب أن تكون true صراحة بعد اجتياز الاختبارات |
| WHATSAPP_ACCESS_TOKEN | رمز وصول Meta |
| WHATSAPP_PHONE_NUMBER_ID | معرف رقم WhatsApp Business |
| WHATSAPP_OFFER_TEMPLATE_NAME | الاسم الدقيق للقالب المعتمد |
| WHATSAPP_OFFER_TEMPLATE_LANGUAGE | رمز اللغة الدقيق المعتمد من Meta |
| WHATSAPP_GRAPH_API_VERSION | إصدار Graph API المستخدم والمراجع |

تستخدم الوظيفة متغيرات Supabase القياسية SUPABASE_URL وSUPABASE_SERVICE_ROLE_KEY من بيئة Edge Function، ولا تعرضها للعميل.

## الجدولة المستضافة — خطوة تشغيل منفصلة

لا تنفذ الجدولة قبل نشر الوظيفة وضبط secrets واعتماد القالب. عند الجاهزية:
- ثبّت pg_net في schema extensions وفق دليل Supabase، وتأكد من صلاحيات net.http_post على دور مالك cron.
- خزّن Project URL وNOTIFICATION_WORKER_SECRET وSupabase publishable key في Supabase Vault.
- أنشئ cron job كل دقيقة يستدعي /functions/v1/notification-worker مع apikey يحمل publishable key وx-worker-secret يحمل السر الداخلي. لا تستخدم secret/service-role key في headers الخاصة بـ pg_net.
- verify_jwt=false يعطل فحص JWT على مستوى المنصة لهذه الوظيفة فقط؛ المصادقة الفعلية داخل handler تتم بمقارنة x-worker-secret. publishable key ليس وسيلة المصادقة ولا يُعامل كسر.
- راجع تحذير Supabase بأن headers المفكوكة في طابور pg_net قد تكون قابلة للقراءة من أدوار قاعدة البيانات التي تملك تسجيل الدخول؛ قيد صلاحيات الوصول ودوّر السر عند الحاجة.
- لا ترسل service-role key داخل headers الخاصة بـ pg_net. العامل يستخدم مفتاح الخدمة من بيئة Edge Function فقط.

مراجع Supabase: [Scheduling Edge Functions](https://supabase.com/docs/guides/functions/schedule-functions)، [pg_net](https://supabase.com/docs/guides/database/extensions/pg_net)، [Vault](https://supabase.com/docs/guides/database/vault).

## ضمانات وحدود التسليم

- حجز المهمة ذري ويمنع عاملين من امتلاك lease صالح للمهمة نفسها في الوقت نفسه.
- fencing token يمنع عاملاً قديماً من تحديث صف استولى عليه عامل أحدث.
- التسليم الخارجي at-least-once وليس exactly-once: إذا قبل Meta الرسالة ثم انقطع الاتصال قبل وصول receipt، فقد تعاد المحاولة وتصل رسالة مكررة. لا يدعم هذا التنفيذ ادعاء exactly-once.
- failed هي قائمة الفشل النهائية، مع last_error_code وattempts وبيانات التوقيت اللازمة للمراجعة.
- لا تُستهلك حصص الحرفي ولا تتغير حالة العرض بسبب فشل الإشعار؛ الإشعار قناة تنبيه فقط.
- العامل الحالي يرسل قالب WhatsApp لعروض العمل فقط. لا يرسل OTP؛ مسار OTP منفصل تماماً.

## الاختبارات ومعايير الإغلاق

ملف الاختبارات: supabase/tests/notification_worker.test.sql.

يجب أن يثبت CI: الحجز الحصري، إنشاء lease، عدم claim ثانية أثناء lease، الإكمال وحفظ receipt، backoff، الوصول إلى failed بعد الحد، استعادة lease المنتهي، رفض fencing token القديم، الإلغاء، ومنع anon/authenticated من RPC.

لا يغلق P2-A بالكامل حتى:
1. تنجح اختبارات CI.
2. تنشر الوظيفة دون تفعيل إرسال حقيقي.
3. يعتمد قالب Meta العربي وتضبط secrets خارج Git.
4. يختبر الاستدعاء المجدول على بيئة آمنة، ثم تجربة إرسال بمستلم اختباري بموافقة صريحة.
5. تضاف مراقبة queue age، retries، failed jobs، provider latency/errors واختبار تنبيه.
