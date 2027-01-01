# 16 — حالة التنفيذ الفعلية

- تاريخ الحالة: 2027-01-01
- المستودع: `weboumali/M3allem`
- مرجع CI: [run 53069587708](https://github.com/weboumali/M3allem/actions/runs/53069587708)
- commit المرجع: `9303a2a2c5aa2d448515ea6c4eceb492a0ced768`

## 1. لوحة الحالة

| المكوّن | الحالة | الدليل / القيد |
|---|---|---|
| Canonical DB schema | IMPLEMENTED | 17 جدول تطبيق |
| RLS | IMPLEMENTED / STRUCTURALLY VERIFIED | 17/17 و25 سياسة |
| Catalog | IMPLEMENTED | 15 مدينة و58 حياً/منطقة نشطة |
| Composite FK indexes | IMPLEMENTED / VERIFIED | الفهرسان المركبان مطبقان |
| Atomic acceptance | IMPLEMENTED / SCENARIO TESTED | سيناريوهات مباشرة وpgTAP؛ concurrency غير مثبت |
| Offer expiry | IMPLEMENTED / ACTIVE | cron كل دقيقة ومهلة 25 دقيقة |
| FIFO dispatch | IMPLEMENTED | لا أولوية اشتراك |
| Artisan review RPC | IMPLEMENTED | لوحة الإدارة غير موجودة |
| Artisan service areas | IMPLEMENTED | تسجيل/تعديل متعدد الأحياء عبر RPC؛ E2E شامل ما زال مطلوباً |
| Dispute schema/RPC | IMPLEMENTED | واجهة الإدارة غير مكتملة |
| Simulated ledger | IMPLEMENTED | لا تحصيل ولا دين حقيقي |
| Artisan Auth UI | PARTIAL | الواجهة موجودة؛ إعداد WhatsApp Hook غير مكتمل |
| WhatsApp Edge Function | DEPLOYED / NOT CONFIGURED | Meta secrets/Auth Hook/Template غير جاهزة |
| Customer request UI | PARTIAL / NOT VERIFIED | يلزم E2E كامل |
| Customer dashboard | NOT IMPLEMENTED | لا توجد لوحة متابعة مكتملة |
| Artisan dashboard Read API | IMPLEMENTED / SECURITY CHECKED | تحقق من الهوية والملكية وحجب PII قبل التعيين |
| Artisan dashboard UI | IMPLEMENTED / MOCK E2E PASS | الواجهة والعمليات متصلة؛ أربعة اختبارات mock ناجحة |
| Artisan dashboard integration | NOT VERIFIED / FAILING | CI يفشل لأن اللوحة لا تظهر بعد sign-in ثم reload |
| Admin dashboard | NOT IMPLEMENTED | العمليات الإدارية عبر RPC فقط |
| Business notification sender | NOT IMPLEMENTED | notification_jobs queue فقط |
| Database pgTAP in CI | PASS | job database-tests في التشغيل المرجعي |
| Frontend syntax CI | PASS | job frontend-syntax في التشغيل المرجعي |
| Concurrency/load | NOT RUN | لا يوجد دليل |
| Backup restore | NOT RUN | لا يوجد دليل |
| Independent security review | NOT RUN | لا يوجد دليل |
| Real WhatsApp OTP | NOT TESTED | لا يوجد إرسال فعلي مثبت |
| Real payments | OUT OF SCOPE | لا مزود دفع ولا تحصيل |

## 2. تفاصيل اختبار التكامل

الـ workflow يشغّل Supabase محلياً ويزرع مستخدم Auth مؤقتاً وملف حرفي وطلبين وعرضين. تم إصلاح مشكلتين في harness:
- تعارض profile الذي ينشئه Auth trigger مع seed insert، وأصبح upsert.
- عدم تفعيل phone login في البيئة المحلية، وتم التحول إلى حساب بريد إلكتروني مؤكد للاختبار.

في آخر تشغيل مرجعي نجح seed ونجح sign-in، لكن بقيت `#artisanDashboardContent` مخفية بعد reload. لذلك لم تنفذ بقية اختبارات رحلة العرض والـ DB assertions في المتصفح. لا تصف هذا المسار بأنه ناجح.

## 3. الأولويات

### P0
- تشخيص استعادة جلسة Supabase ووضع واجهة الحرفي بعد reload.
- فحص استجابة `get_my_artisan_dashboard` ورسائل Console/Network.
- إصلاح سبب عدم ظهور اللوحة ثم إثبات نجاح رحلة القبول والرفض والتعيين والخصوصية والدفتر.

### P1
- بناء لوحة الإدارة.
- بناء لوحة العميل.
- تنفيذ عامل إرسال notification_jobs.
- إضافة اختبارات تزامن وrestore drill ومراقبة تشغيلية.

### مؤجل
- إعداد Meta/Auth Hook واختبار WhatsApp OTP الفعلي.
- الدفع والتحصيل الحقيقي خارج V1.

## 4. قواعد تحديث هذا الملف

- لا ترفع حالة عنصر إلى PASS إلا بنتيجة تشغيل فعلية.
- اذكر رقم workflow run وcommit عند الاستشهاد بـ CI.
- فرّق بين IMPLEMENTED وVERIFIED وE2E PASS.
- عند فشل اختبار، اذكر آخر خطوة نجحت وآخر assertion فشل، ولا تستنتج سبباً غير مثبت.
