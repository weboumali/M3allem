# 16 — حالة التنفيذ الفعلية

- تاريخ الحالة: 2027-01-01 (بعد دمج PR #17 وPR #18 وإعادة التحقق المستضاف)
- المستودع: `weboumali/M3allem`
- PR #5: [دمج سلامة الطلب والتعيين](https://github.com/weboumali/M3allem/pull/5) — merge commit `37c947bbd6c17ab00c04f37874ddf077589690ef`.
- PR #6: [دمج سلامة دورة العرض](https://github.com/weboumali/M3allem/pull/6) — merge commit `030dc9047ca754f2a99437bd327ad762d33a762a`.
- CI PR #6: [53123472213](https://github.com/weboumali/M3allem/actions/runs/53123472213) — 3/3 jobs PASS.
- CI بعد الدمج: [53123845297](https://github.com/weboumali/M3allem/actions/runs/53123845297) — 3/3 jobs PASS.

## 1. لوحة الحالة

| المكوّن | الحالة | الدليل / القيد |
|---|---|---|
| Canonical DB schema | IMPLEMENTED | 17 جدول تطبيق |
| RLS | IMPLEMENTED / STRUCTURALLY VERIFIED | 17/17 و25 سياسة |
| Catalog | IMPLEMENTED | 15 مدينة و58 حياً/منطقة نشطة |
| Composite FK indexes | IMPLEMENTED / VERIFIED | الفهرسان المركبان مطبقان |
| Atomic acceptance | IMPLEMENTED / REPEATED CI TESTED | قبول ذري وidempotency؛ ثلاث دورات تزامن محلية مستقلة في Run 84 |
| Offer expiry | IMPLEMENTED / CI TESTED | مهلة 25 دقيقة؛ وقت موحد للعرض والإشعار؛ دورة الانتهاء وإعادة التوزيع ضمن CI |
| FIFO dispatch | IMPLEMENTED / TESTED | حسب أقدمية `artisans.created_at` ثم `id`؛ الاشتراك ليس عامل أولوية |
| Artisan review RPC | IMPLEMENTED | متاح عبر مسار الإدارة الخادمي؛ استخدامه الحي مشروط بإغلاق بوابات P1-C |
| Artisan service areas | IMPLEMENTED | تسجيل/تعديل متعدد الأحياء عبر RPC؛ E2E شامل ما زال مطلوباً |
| Dispute schema/RPC | IMPLEMENTED | واجهة الإدارة غير مكتملة |
| Simulated ledger | IMPLEMENTED | لا تحصيل ولا دين حقيقي |
| Artisan Auth UI | PARTIAL | الواجهة موجودة؛ إعداد WhatsApp Hook غير مكتمل |
| WhatsApp Edge Function | DEPLOYED / NOT CONFIGURED | Meta secrets/Auth Hook/Template غير جاهزة |
| Customer request UI | IMPLEMENTED / CI VERIFICATION PENDING | إنشاء عبر RPC موثوق مع رمز تتبع سري؛ E2E قيد التحقق |
| Customer tracking | IMPLEMENTED / CI VERIFICATION PENDING | تتبع ضيف آمن عبر رمز 256-bit وRPC محدود الحقول؛ لا يكشف PII |
| Artisan dashboard Read API | IMPLEMENTED / SECURITY CHECKED | تحقق من الهوية والملكية وحجب PII قبل التعيين |
| Artisan dashboard UI | IMPLEMENTED / MOCK E2E PASS | الواجهة والعمليات متصلة؛ أربعة اختبارات mock ناجحة |
| Artisan dashboard integration | PASS IN CI | `artisan-dashboard-e2e` PASS في Run 59 وRun 60 على Supabase محلي معزول |
| Admin dashboard | IMPLEMENTED / DEPLOYED — AUTH E2E PENDING | RLS وgrants deny-by-default متحققة مستضافاً؛ لا يوجد حساب Auth إداري وقت آخر فحص لإثبات الدخول |
| Business notification worker | CORE IMPLEMENTED / DEPLOYED — NOT ACTIVE | PR #23 مدمج؛ migration مطبقة وEdge Function ACTIVE؛ لا توجد جدولة للعامل أو رسالة فعلية مثبتة |
| Database pgTAP in CI | PASS | Run 59 وRun 60؛ job `database-tests` |
| Frontend syntax CI | PASS | Run 59 وRun 60؛ job `frontend-syntax` |
| P1-A concurrency harness | REPEATED CI PASS — Run 84 | ثلاث دورات مستقلة؛ 32/32 dispatch؛ single-open-offer constraint؛ FIFO متتابع لأربعة طلبات؛ ليس اختبار حمل إنتاجياً |
| Backup restore | NOT VERIFIED | لا يوجد restore drill موثق |
| Independent security review | NOT VERIFIED | لا يوجد تقرير مراجعة مستقلة |
| Real WhatsApp OTP | NOT TESTED | لا يوجد إرسال فعلي مثبت |
| Real payments | OUT OF SCOPE | لا مزود دفع ولا تحصيل |

## 2. أدلة إغلاق P0

نجح `artisan-dashboard-e2e` في Run 59 وRun 60، كما نجح `database-tests` و`frontend-syntax` في التشغيلين. لذلك لم يعد فشل ظهور `#artisanDashboardContent` بعد reload هو الحالة الحالية.

PR #5 صحح تحقق ملكية المدينة/الحي في سياسات إدخال الطلبات وأضاف قيداً فريداً جزئياً للتعيينات النشطة. PR #6 وحّد ترتيب الأقفال في دورة العرض، ووحّد timestamps للعرض والإشعار، وحافظ على FIFO دون أولوية اشتراك، وأضاف اختبارات lifecycle.

هذا الإغلاق يخص نطاق سلامة قاعدة البيانات ودورة العرض ومسار لوحة الحرفي الذي يغطيه CI؛ ولا يعني اكتمال المنتج أو التحقق من التشغيل الإنتاجي.

## 3. الأولويات التالية

### P0 — مغلق ضمن نطاق PR #5/#6 بحسب CI الحالي
- المحافظة على اختبارات lifecycle والخصوصية ضمن CI.
- توثيق أي regression جديد برقم run وcommit واسم job.

### P1 / P2 — الأعمال التالية
- P1-C لوحة الإدارة: PR #18 مدمج؛ migration `20270101140000` مطبقة مستضافاً وRLS مفعّل deny-by-default؛ يلزم حساب Auth إداري مقصود ومؤكد، ثم اختبارات JWT/Edge API السلبية والإيجابية واختبارات الذرية وحماية PII.
- بناء لوحة العميل واختبار رحلتها end-to-end.
- P2-A: PR #23 مدمج ونواة العامل منشورة؛ تبقى تهيئة Meta والقالب والأسرار والجدولة واختبار إرسال إلى مستلم تجريبي ومراقبة الطابور. يمكن تأجيل تفعيل الإشعارات إذا لم تعتمد عليها تجربة الإطلاق.
- استكمال backup/restore drill والمراقبة والتنبيهات والمراجعة الأمنية المستقلة واختبارات حمل/عدالة FIFO.

## 4. قواعد تحديث هذا الملف

- لا ترفع حالة عنصر إلى PASS إلا بنتيجة تشغيل فعلية.
- اذكر رقم workflow run وcommit عند الاستشهاد بـ CI.
- فرّق بين IMPLEMENTED وVERIFIED وE2E PASS.
- عند فشل اختبار، اذكر آخر خطوة نجحت وآخر assertion فشل، ولا تستنتج سبباً غير مثبت.


## 5. سجل إعادة تحقق مستضافة تاريخي — 2027-01-01

> هذا القسم يسجل حالة الفحص السابق قبل اكتمال تحديثات P1-A وP2-A. عند التعارض، القسم 6 أدناه هو المرجع الأحدث.
- **P1-A:** harness مدمج في main عبر PR #14. Run 53143132938 اجتاز jobs الأربعة، ومنها ثلاث دورات مستقلة PASS. تبقى تغطية عرضين متنافسين لطلب واحد وFIFO/no-lost-request قبل إغلاق P1-A.
- **P1-C:** admin-api منشورة ACTIVE وverify_jwt=true، لكن عدد auth.users كان صفراً وقت إعادة الفحص رغم وجود عضوية نشطة واحدة. الحالة IMPLEMENTED / DEPLOYED — NOT VERIFIED END-TO-END.
- **P2-A في وقت الفحص السابق:** notification_jobs موجود وله unique idempotency key وفهرس dispatch، ولم يكن worker منشوراً بعد. هذه المعلومة تاريخية؛ PR #23 ونشر العامل موثقان في القسم 6.
- المرجع التشغيلي الأحدث: [ملحق التحقق المستضاف](29_hosted_verification_addendum.md).

## 6. تصحيح الحالة بعد دمج PR #23 — 2027-01-01

هذا القسم أحدث من أوصاف P2-A التاريخية الواردة في الأقسام السابقة، ويجب اعتماده عند قراءة الحالة الحالية.

- **P1-A:** PR #17 مدمج في main؛ Run 84 (53145671735) على commit 10291f8bd1caad5902b799edc256bfc6e6c09902 اجتاز الوظائف الأربع وثلاث دورات مستقلة. شملت كل دورة قيد العرض المفتوح الواحد، قبولاً idempotent، FIFO متتابعاً لأربعة طلبات، و32/32 dispatch. لا يثبت ذلك اختبار إنتاج أو غياب starvation تحت منافسة طويلة.
- **P1-C:** PR #18 مدمج؛ migration 20270101140000_p1c_admin_membership_rls_and_auth_confirmation.sql مطبقة مستضافاً. RLS مفعّل على app_private.admin_memberships بلا policies عمداً (deny-by-default)، وقراءة الجدول المباشرة ممنوعة عن anon/authenticated. لا يوجد حساب Auth وقت آخر فحص؛ لذلك تبقى رحلة دخول المدير والتفويض E2E غير مثبتة.
- **P2-A:** PR #23 مدمج (merge commit المختصر 7afa135a). migration 20270101160000_add_notification_worker_leases_and_retries مسجلة مستضافاً، وEdge Function notification-worker منشورة ACTIVE مع verify_jwt=false. pg_net 0.20.4 مثبت في schema extensions؛ pg_cron وVault متاحان. لم تُنشأ جدولة للـworker، ولم يثبت إعداد أسرار Meta أو اعتماد القالب أو إرسال رسالة.
- **قرار التشغيل:** P2-A = CORE IMPLEMENTED / DEPLOYED — NOT OPERATIONALLY ENABLED. إبقاء NOTIFICATIONS_ENABLED غير مفعّل وعدم إنشاء Cron للـworker إلى أن تكتمل متطلبات Meta والأسرار واختبار المستلم التجريبي.
- **الإطلاق العام:** NO-GO حتى إغلاق فجوات P0 وفجوات P1 المرتبطة بنطاق الإطلاق أو توثيق استثنائها بقرار مخاطر صريح.

تفاصيل الأدلة وحدودها في [docs/29_hosted_verification_addendum.md](29_hosted_verification_addendum.md) و[docs/32_notification_worker_p2a.md](32_notification_worker_p2a.md).
