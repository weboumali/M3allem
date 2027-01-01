# 32 — عامل الإشعارات P2-A

## الحالة

هذا التنفيذ يضيف نواة العامل إلى المستودع: حجز ذري، lease مؤقت، fencing token، backoff، استعادة العمل المتروك، وحالات فشل نهائية. دمج الشيفرة ونشر Edge Function لا يعني أن الإرسال الحقيقي أصبح نشطاً.

**الحالة المستضافة:** PR #23 مدمج؛ migration `20270101160000_add_notification_worker_leases_and_retries` مسجلة في Supabase، وEdge Function `notification-worker` منشورة ACTIVE مع `verify_jwt=false`. امتداد pg_net 0.20.4 مثبت في schema `extensions`، وpg_cron وVault متاحان. لم تُنشأ جدولة للـworker، ولم يثبت إعداد أسرار Meta أو اعتماد القالب أو إرسال أي رسالة. الإرسال مغلق افتراضياً.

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

لا تنفذ الجدولة قبل نشر الوظيفة وضبط secrets واعتماد القالب. **في الحالة الحالية pg_net مثبت بالفعل** في schema `extensions` بالإصدار 0.20.4؛ لا تعِد تثبيته لمجرد اتباع هذا الدليل. لم يتم إنشاء Cron job لعامل الإشعارات.

عند الجاهزية:
- تأكد من صلاحيات `net.http_post` على دور مالك Cron، ومن أن أدوار قاعدة البيانات غير المصرح لها لا تستطيع قراءة بيانات الطلبات/headers المخزنة في طابور pg_net.
- خزّن Project URL و`NOTIFICATION_WORKER_SECRET` في Supabase Vault، مع ضبط القيمة نفسها كـ Edge Function Secret. لا حاجة إلى تخزين publishable key لهذا الاستدعاء.
- أنشئ Cron job كل دقيقة يستدعي `/functions/v1/notification-worker` ويرسل فقط header `x-worker-secret` الذي يحمل السر الداخلي المسترجع من Vault. لا تضف `apikey`؛ handler لا يعتمد عليه لأن `verify_jwt=false`، والتحقق يتم داخل handler بمقارنة `x-worker-secret`.
- لا تضع أبداً service-role key أو secret key في headers الخاصة بـ pg_net أو نص SQL أو Git.
- اجعل `NOTIFICATIONS_ENABLED=true` آخر خطوة، بعد اعتماد قالب Meta وضبط جميع الأسرار واختبار الاستدعاء على بيئة آمنة. قبل ذلك يبقى العامل fail-closed.
- راجع صلاحيات الوصول إلى بيانات طابور pg_net ودوّر `NOTIFICATION_WORKER_SECRET` إذا تعرض أو اشتُبه في كشفه.

تنبيه: `verify_jwt=false` يعطل فحص JWT على مستوى المنصة لهذه الوظيفة فقط؛ لا يعني أن endpoint مفتوح بلا حماية، لأن handler يشترط السر الداخلي في `x-worker-secret`.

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

## سجل التحقق المستضاف — 2027-01-01

- PR #23 مدمج في main (merge commit المختصر 7afa135a).
- migration 20270101160000_add_notification_worker_leases_and_retries مسجلة في سجل migrations المستضاف.
- notification-worker منشورة ACTIVE مع verify_jwt=false.
- pg_net 0.20.4 مثبت في schema extensions؛ pg_cron وVault متاحان.
- لم يُنشأ Cron job لعامل الإشعارات؛ لا توجد jobs وقت الفحص ولا رسائل مرسلة مثبتة.
- اختبارات CI في Run 92 (53146894474) نجحت في jobs الأربعة؛ اختبارات worker شملت 23 assertion، واختبار التزامن شغّل 4 workers على 20 job مع 20 claim فريداً و0 duplicate claims.
- هذه الأدلة تثبت نواة التنفيذ والاختبارات، ولا تثبت تكامل Meta أو التسليم الفعلي أو الجاهزية التشغيلية.

**التصنيف الحالي:** CORE IMPLEMENTED / DEPLOYED — NOT OPERATIONALLY ENABLED.
