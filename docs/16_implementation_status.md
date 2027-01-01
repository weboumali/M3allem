# 16 — حالة التنفيذ الفعلية

- تاريخ الحالة: 2027-01-01 (بعد دمج P1-B وبدء P1-C)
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
| Atomic acceptance | IMPLEMENTED / CI TESTED | قبول ذري وidempotency وتحقق من الملكية؛ اختبارات التزامن الإنتاجي غير مثبتة |
| Offer expiry | IMPLEMENTED / CI TESTED | مهلة 25 دقيقة؛ وقت موحد للعرض والإشعار؛ دورة الانتهاء وإعادة التوزيع ضمن CI |
| FIFO dispatch | IMPLEMENTED / TESTED | حسب أقدمية `artisans.created_at` ثم `id`؛ الاشتراك ليس عامل أولوية |
| Artisan review RPC | IMPLEMENTED | لوحة الإدارة غير موجودة |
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
| Admin dashboard | IMPLEMENTED — CI PENDING | عضوية خاصة + Edge gateway + صفحة عربية أولية؛ تكامل Auth/RLS/E2E قيد التحقق |
| Business notification sender | NOT IMPLEMENTED | notification_jobs queue فقط |
| Database pgTAP in CI | PASS | Run 59 وRun 60؛ job `database-tests` |
| Frontend syntax CI | PASS | Run 59 وRun 60؛ job `frontend-syntax` |
| Concurrency/load | NOT VERIFIED | اختبارات lifecycle لا تعادل اختبار حمل أو سباق جلسات متزامنة |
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

### P1
- P1-C لوحة الإدارة: التنفيذ الأولي في PR #11؛ CI والمراجعة الأمنية قيد الانتظار.
- بناء لوحة العميل.
- تنفيذ عامل إرسال notification_jobs.
- إضافة اختبارات تزامن/حمل وrestore drill ومراقبة تشغيلية.

## 4. قواعد تحديث هذا الملف

- لا ترفع حالة عنصر إلى PASS إلا بنتيجة تشغيل فعلية.
- اذكر رقم workflow run وcommit عند الاستشهاد بـ CI.
- فرّق بين IMPLEMENTED وVERIFIED وE2E PASS.
- عند فشل اختبار، اذكر آخر خطوة نجحت وآخر assertion فشل، ولا تستنتج سبباً غير مثبت.


## 5. إعادة تحقق مستضافة — 2027-01-01
- **P1-A:** harness موجود في PR #14؛ التشغيل السابق Run 53129818966 نجح مرة واحدة. PR #14 يضيف ثلاث دورات مستقلة؛ لم يغلق P1-A بعد، وتبقى تغطية عرضين متنافسين لطلب واحد وFIFO/no-lost-request.
- **P1-C:** admin-api منشورة ACTIVE وverify_jwt=true، لكن عدد auth.users كان صفراً وقت إعادة الفحص رغم وجود عضوية نشطة واحدة. الحالة IMPLEMENTED / DEPLOYED — NOT VERIFIED END-TO-END.
- **P2-A:** notification_jobs موجود وله unique idempotency key وفهرس dispatch، لكن لا يوجد worker منشور ولا jobs موجودة وقت الفحص.
- المرجع التشغيلي الأحدث: [ملحق التحقق المستضاف](29_hosted_verification_addendum.md).
