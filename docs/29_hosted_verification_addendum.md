# 29 — ملحق التحقق المستضاف: P1-C وP2-A

- تاريخ الفحص: 2027-01-01 (إعادة تحقق مباشرة من Supabase المستضاف).
- المشروع: `M3allem` — `svmmvvpnsldkaezkiztr` — الحالة `ACTIVE_HEALTHY`.
- الغرض: تحديث الأدلة التشغيلية بعد دمج PR #11، وتصحيح التعارضات في الوثائق السابقة.
- النطاق: قراءات metadata/catalog فقط؛ لم تُقرأ قيم الأسرار ولم تُنشأ حسابات أو وظائف ولم تُغيّر بيانات الإنتاج.

## 1. P1-C — لوحة الإدارة

### الحالة المستضافة المثبتة

- Migration `20270101130000_p1c_admin_memberships.sql` مطبقة، وجدول `app_private.admin_memberships` موجود.
- يوجد صف عضوية إدارية نشطة واحد في allow-list.
- Edge Function `admin-api` في حالة `ACTIVE`، الإصدار 1، و`verify_jwt=true`.
- المصدر المنشور يتحقق من Bearer JWT بواسطة Supabase Auth `getUser`، ويرفض المستخدم الذي لا يملك بريداً مؤكداً، ثم يستدعي `is_current_user_admin()` ضمن سياق JWT الخاص بالمتصل قبل إنشاء عميل `service_role`.
- لا يقبل Edge Function هوية actor من body؛ يستعمل `user.id` الذي أعاده Auth عند استدعاء `review_artisan` و`resolve_dispute`.
- طلبات القراءة تستخدم projections محددة وpagination بحد أقصى 100. مسار الطلبات يعرض اسم العميل ورقمه ووصفه؛ هذه بيانات PII ويجب أن تبقى خلف التفويض الإداري فقط.

### نتائج grants وRLS

| الفحص | النتيجة |
|---|---|
| `anon` لديه USAGE على `app_private` | لا |
| `authenticated` لديه USAGE على `app_private` | نعم |
| `anon` لديه SELECT على `admin_memberships` | لا |
| `authenticated` لديه SELECT على `admin_memberships` | لا |
| `authenticated` لديه INSERT على `admin_memberships` | لا |
| `service_role` لديه SELECT على `admin_memberships` | نعم |
| RLS على `app_private.admin_memberships` | غير مفعّل |

النتيجة: لا يملك anon أو authenticated صلاحية SQL مباشرة لقراءة أو إنشاء العضويات، وanon لا يستطيع استخدام schema. لكن RLS غير مفعّل على جدول العضويات؛ هذا نقص دفاع متعدد الطبقات يستحق معالجة مستقلة بعد اختبار مسار الدالة ذات `SECURITY DEFINER` وservice_role. لا تُمنح صلاحيات عامة ولا تُنشأ policy واسعة.

### دوال الإدارة والذرية

- `public.is_current_user_admin()` هي دالة SQL ذات `SECURITY DEFINER` و`search_path` فارغ؛ تنفيذها متاح لـauthenticated فقط وليس anon. تعيد boolean ولا تكشف صف العضوية.
- `public.review_artisan` و`public.resolve_dispute` wrappers غير SECURITY DEFINER؛ صلاحية التنفيذ في الكتالوج المستضاف محصورة في postgres وservice_role.
- التنفيذ الداخلي في `app_private` يستخدم `SECURITY DEFINER` مع `search_path` فارغ.
- `review_artisan` يقفل سجل الحرفي `FOR UPDATE` ثم يحدّث الحالة ويضيف `artisan_status_history` و`admin_actions` في استدعاء PL/pgSQL واحد؛ تغييراتها وسجلها ضمن معاملة واحدة.
- `resolve_dispute` يقفل النزاع، ويتحقق من حالة قابلة للحسم، ويضيف credit تجريبياً append-only عند وجود أصل مؤهل، ثم يحدّث النزاع ويكتب `admin_actions` ضمن الاستدعاء نفسه.
- هذا فحص لتعريفات الدوال وامتيازات التنفيذ، وليس بديلاً عن اختبارات rollback/replay فعلية على بيئة معزولة.

### مانع تسجيل الدخول الحقيقي

- استعلام إعادة التحقق على `auth.users` أعاد **0 مستخدمين**.
- allow-list يحتوي على عضوية إدارية نشطة واحدة.
- لذلك لا يوجد حالياً دليل على وجود حساب Auth إداري موثق وقابل للدخول، ولا يمكن إثبات مسار admin = 200 أو تنفيذ E2E دخول حقيقي.
- لا تنشئ حساباً أو تغيّر البريد أو تمنح صلاحية تلقائياً. يلزم أن ينشئ مالك المشروع حساب Auth المقصود ويؤكد بريده عبر مسار Auth المعتمد؛ بعد ذلك نعيد الاختبارات. لا تعتبر وجود العضوية وحده تفعيلًا للوحة.

### بوابات P1-C المتبقية

1. تفعيل RLS على جدول العضويات مع عدم منح أي وصول مباشر للأدوار العامة، بعد إضافة اختبارات تثبت أن دالة التفويض لا تزال تعمل.
2. اختبارات Edge/API: anon بلا token = 401، JWT غير صالح = 401، مستخدم موثق غير إداري = 403، عضوية معطلة/مفقودة = 403، مدير موثق = 200.
3. إثبات أن JWT claim الذي تعتمد عليه الدالة يطابق جلسة Auth موثقة فعلياً، بما في ذلك حالات البريد غير المؤكد.
4. اختبارات تزوير actor، تكرار mutation، انتقالات الحالات، rollback، وسجل التدقيق/ledger.
5. اختبار دخول المدير الحقيقي بعد وجود حساب Auth مؤكد.
6. مراجعة حماية PII من جميع مسارات API والـ logs.

**الحالة:** IMPLEMENTED / DEPLOYED، لكن **NOT VERIFIED END-TO-END**؛ لا تعتمد لوحة الإدارة لتشغيل حي قبل إغلاق هذه البوابات.

## 2. P2-A — طابور الإشعارات

### الحالة المستضافة المثبتة

- جدول `public.notification_jobs` موجود، لكن عدد السجلات وقت الفحص = 0.
- الأعمدة الحالية تشمل recipient، event_type، payload، status، attempts، available_at، processed_at، idempotency_key، created_at.
- الحالات الحالية: `pending / processing / sent / failed / cancelled`.
- يوجد unique constraint على `idempotency_key`، وفهرس dispatch جزئي على `(status, available_at)` للحالات pending/failed.
- `app_private.create_next_offer` ينشئ job من نوع `lead_offer_created` بعد إنشاء العرض، مع idempotency key من الشكل `lead-offer:<offer_id>`، ويضع offer_id/request_id/expires_at في payload.
- لا يوجد Edge Function worker منشور في قائمة الوظائف المستضافة؛ المنشوران هما `admin-api` و`whatsapp-auth-hook`.
- لا يوجد دليل على claim ذري أو lease أو retry schedule أو dead-letter أو provider delivery receipts.

### متطلبات التنفيذ

1. Atomic claim باستخدام `FOR UPDATE SKIP LOCKED` داخل RPC محصورة في service_role، مع lease قابلة للاسترداد عند توقف worker.
2. قيد idempotency دائم على job، ومنع إرسال متكرر بعد timeout/إعادة تشغيل worker قدر الإمكان.
3. محاولات محدودة مع exponential backoff + jitter، وتصنيف أخطاء provider transient/permanent.
4. Dead-letter state وسجل خطأ منقح لا يحتوي على OTP أو tokens أو PII غير لازمة.
5. تتبع provider message ID وحالات accepted/sent/delivered/failed؛ لا تساوِ HTTP 200 بالتسليم النهائي.
6. مراقبة queue depth/oldest age/attempts/failures وalerts.
7. اختبارات مزود وهمي: عدة workers، claim متزامن، crash بعد claim، timeout بعد إرسال provider، retry، permanent failure، delivery webhook duplicate.
8. لا تفعيل إرسال خارجي ولا نشر worker production قبل التأكد من وجود إعداد مزود وقالب/قناة معتمدة وأسرار صالحة دون كشفها.

**الحالة:** QUEUE TABLE IMPLEMENTED؛ WORKER NOT IMPLEMENTED / NOT DEPLOYED.

## 3. قرار الجاهزية

- P1-A harness مدمج في main عبر PR #14؛ Run 53143132938 اجتاز الوظائف الأربع، ومنها ثلاث دورات مستقلة PASS. تبقى تغطية عرضين متنافسين لطلب واحد وFIFO/no-lost-request قبل الإغلاق.
- P1-C لا يغلق قبل اختبار Auth الحقيقي والـnegative paths والذرية وRLS defense-in-depth.
- P2-A لا يغلق قبل تشغيل worker مع مزود اختباري وإثبات retries/dead-letter/delivery tracking.
- يبقى قرار الإطلاق العام **NO-GO** حتى إغلاق جميع P0 وفجوات P1 المرتبطة بنطاق الإطلاق.

## 4. حدود هذا الفحص

لم يتم تعديل قاعدة الإنتاج، أو تفعيل RLS، أو إنشاء حساب Auth، أو تغيير عضوية المدير، أو قراءة الأسرار، أو نشر/تعديل Edge Functions، أو إرسال رسائل حقيقية.
