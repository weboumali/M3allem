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
| RLS على `app_private.admin_memberships` | مفعّل مستضافاً؛ لا توجد policies، والوصول المباشر ممنوع |

النتيجة بعد إعادة التحقق المستضاف: migration `20270101140000_p1c_admin_membership_rls_and_auth_confirmation.sql` موجودة في سجل migrations المستضاف. RLS مفعّل على الجدول ولا توجد policies؛ وهذا deny-by-default مقصود لأن القراءة تتم داخل دالة SECURITY DEFINER محددة. تأكدت القراءة المباشرة false لكل من anon وauthenticated، وtrue لـservice_role. صلاحية تنفيذ `is_current_user_admin()` ممنوعة عن anon ومسموحة لـauthenticated. أظهر Security Advisor تنبيه `rls_enabled_no_policy` واحداً على هذا الجدول؛ وهو متوقع مع تصميم المنع الافتراضي، ويجب توثيقه لا إضافة policy تسمح بالقراءة.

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

1. اكتمل تطبيق migration `20270101140000_p1c_admin_membership_rls_and_auth_confirmation.sql` على البيئة المستضافة والتحقق من grants وRLS. يبقى اختبار التفويض بسياقات JWT حقيقية، لأن auth.users لا يحتوي حالياً على أي مستخدم.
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

- P1-A harness مدمج في main عبر PR #14؛ Run 53143132938 اجتاز الوظائف الأربع، ومنها ثلاث دورات مستقلة PASS. PR #17 يضيف تحققاً من قيد العرض المفتوح الواحد لكل طلب واختبار FIFO؛ آخر تعديل استبدل سيناريو عرضين متزامنين غير مسموحين باختبار القيد الفعلي. ينتظر إعادة CI قبل الدمج. تبقى مطالبة FIFO/no-lost-request بحاجة إلى إثبات مستقل واضح.
- P1-C لا يغلق قبل اختبار Auth الحقيقي والـnegative paths والذرية وRLS defense-in-depth.
- P2-A لا يغلق قبل تشغيل worker مع مزود اختباري وإثبات retries/dead-letter/delivery tracking.
- يبقى قرار الإطلاق العام **NO-GO** حتى إغلاق جميع P0 وفجوات P1 المرتبطة بنطاق الإطلاق.

## 4. حدود هذا الفحص

لم يتم تعديل قاعدة الإنتاج، أو تفعيل RLS، أو إنشاء حساب Auth، أو تغيير عضوية المدير، أو قراءة الأسرار، أو نشر/تعديل Edge Functions، أو إرسال رسائل حقيقية.


## 5. تحديثات لاحقة للفحص

- PR #18 دُمج في `main` بعد نجاح الوظائف الأربع في Run `53143681064`. أظهر `list_migrations` أن migration `20270101140000` مطبقة على Supabase المستضاف؛ وأكد استعلام read-only تفعيل RLS ومنع anon/authenticated من قراءة الجدول وعدم وجود مستخدم Auth.
- PR #17 ما زال مفتوحاً. فشل Run `53143809312` لأن harness حاول إنشاء عرضين مفتوحين للطلب نفسه، وهو ما يمنعه القيد الفريد `lead_offers_one_open_offer_per_request`. تم تعديل الاختبار في commit `10291f8bd1caad5902b799edc256bfc6e6c09902` لاختبار منع العرض المكرر. لا يُعلن إغلاق P1-A حتى تنجح إعادة CI وتُراجع نتيجة FIFO.
- لم يتم إنشاء مستخدم Auth إداري، أو إرسال WhatsApp، أو نشر notification worker، أو تعديل بيانات الإنتاج.


## 6. فحص تشغيلي وأمني إضافي — 2027-01-01

### الجدولة والإشعارات

- `pg_cron` مثبت ومفعّل، ويوجد job نشط واحد باسم `m3allem-expire-due-lead-offers` يعمل كل دقيقة لاستدعاء `public.expire_due_lead_offers()`.
- `pg_net` متاح في قائمة الامتدادات لكنه **غير مثبت** حالياً. امتداد Supabase Vault مثبت.
- `notification_jobs` لا يحتوي على أي jobs وقت الفحص، ولا توجد Edge Function worker منشورة. لا يوجد إرسال أحداث عمل مثبت.
- نتيجة ذلك: جدولة انتهاء العروض موجودة، لكن جدولة عامل الإشعارات غير موجودة. قبل إعداد cron للـworker، يلزم تثبيت آلية استدعاء موثوقة وتخزين مفتاح الاستدعاء في Vault وفق [دليل Supabase لجدولة Edge Functions](https://supabase.com/docs/guides/functions/schedule-functions) و[دليل الأسرار](https://supabase.com/docs/guides/functions/secrets)، وعدم وضع service key في نص SQL أو Git.

### Supabase Security Advisor

- تحذير `anon_security_definer_function_executable` يخص `create_customer_request` و`track_customer_request`. كلاهما مقصود أن يكون متاحاً لمسار العميل الضيف، لكن يلزم استمرار اختبار التحقق من المدخلات، entropy رمز التتبع، منع إساءة الاستخدام/rate limiting، وعدم تسريب PII.
- تحذير `authenticated_security_definer_function_executable` يشمل الدالتين السابقتين و`is_current_user_admin()`. الأخيرة متاحة لـauthenticated فقط وتعيد boolean بعد التحقق من Auth confirmation والعضوية النشطة؛ لا تمنح وصولاً مباشراً إلى صف العضوية.
- تنبيه `rls_enabled_no_policy` على `app_private.admin_memberships` مقصود: الجدول deny-by-default، ولا نضيف policy عامة لمجرد إسكات التنبيه.
- Performance Advisor رصد فهرسين متطابقين على `public.assignments`: `assignments_one_active_per_request` و`assignments_one_active_per_request_idx`. الأول أُنشئ في المخطط الأساسي، والثاني أضيف في migration لاحقة كحاجز إضافي؛ يجب الإبقاء على واحد فقط بعد تعديل اختبار pgTAP ومراجعة migration history، عبر migration منفصلة واختبار CI قبل أي تغيير مستضاف.
- رصد Advisor أيضاً 22 فهرساً غير مستخدم. لا تُحذف هذه الفهارس تلقائياً؛ قد يكون سبب عدم الاستخدام قلة الحمل أو قصر فترة الإحصاء. يلزم قياس الاستخدام على مدى أطول وتحليل خطط الاستعلامات قبل أي حذف.

### قرار عدم التغيير

هذا الفحص قرائي فقط. لم يتم تثبيت امتداد، أو تعديل cron، أو حذف فهرس، أو تغيير صلاحيات RPC، أو نشر worker، أو قراءة/تعديل الأسرار.

## 7. تصحيح الحالة بعد PR #23 وتهيئة pg_net — 2027-01-01

هذا القسم هو الأحدث ويصحح أوصاف P2-A القديمة في الأقسام 2 و5 و6 أعلاه. تبقى الأقسام السابقة سجلاً تاريخياً لوقت فحصها.

### P1-A
- PR #17 مدمج في main.
- Run 84 (53145671735) اجتاز jobs الأربعة وثلاث دورات مستقلة؛ أثبت منع العرض المفتوح المكرر، قبولاً idempotent، FIFO متتابعاً لأربعة طلبات، و32/32 dispatch.
- لا يثبت هذا اختبار حمل إنتاجياً أو غياب starvation تحت منافسة طويلة.

### P1-C
- PR #18 وmigration 20270101140000_p1c_admin_membership_rls_and_auth_confirmation.sql مطبقان.
- RLS مفعّل على app_private.admin_memberships بلا policies عمداً (deny-by-default). لا يملك anon أو authenticated قراءة مباشرة للجدول؛ service_role يملك SELECT.
- لم يكن هناك أي حساب في auth.users وقت آخر فحص؛ لا يوجد إثبات لدخول مدير فعلي أو نجاح مسار admin API بحساب إداري حقيقي. تبقى اختبارات JWT/Edge API وPII والـmutations مطلوبة.

### P2-A — worker
- PR #23 مدمج في main (merge commit المختصر 7afa135a).
- migration 20270101160000_add_notification_worker_leases_and_retries مسجلة في سجل migrations المستضاف.
- Edge Function notification-worker منشورة ACTIVE مع verify_jwt=false؛ المصادقة داخل handler عبر x-worker-secret.
- pg_net الإصدار 0.20.4 مثبت في schema extensions. pg_cron وVault متاحان.
- لا يوجد Cron job لعامل الإشعارات، ولا jobs وقت الفحص، ولا دليل على أسرار Meta مهيأة أو قالب معتمد أو إرسال حقيقي.
- لم تُقرأ قيم الأسرار ولم تُنشأ أو تُكشف أي مفاتيح. لم يتم إرسال رسائل.

### قرار الجاهزية
- P1-A: اجتاز مجموعة assertions المحددة في Run 84؛ لا يساوي إثبات سعة إنتاجية.
- P1-C: IMPLEMENTED / DEPLOYED — NOT VERIFIED END-TO-END.
- P2-A: CORE IMPLEMENTED / DEPLOYED — NOT OPERATIONALLY ENABLED.
- قرار الإطلاق العام يبقى **NO-GO** حتى إغلاق فجوات P0 وفجوات P1 المرتبطة بنطاق الإطلاق أو توثيق استثنائها بقرار مخاطر صريح.

### حدود هذا التحديث
هذا تحديث توثيقي مبني على نتائج CI والتحقق المستضاف الموصوفة أعلاه. لم يتم تعديل قاعدة الإنتاج أو أسرارها أو Cron أو Edge Function، ولم يتم إرسال رسائل حقيقية.
