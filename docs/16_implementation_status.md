# 16 — حالة التنفيذ (Implementation Status)

تاريخ الحالة: 2026-12-31. الحالة التالية مبنية على الملفات وفحوص GitHub/Supabase المتاحة؛ لا تعني أن كل مسار اختُبر E2E.

| المكوّن | الحالة | الدليل / الفجوة |
|---|---|---|
| Canonical DB schema | IMPLEMENTED | 17 جدولاً على Supabase |
| RLS | IMPLEMENTED / STRUCTURALLY VERIFIED | 17/17 RLS و25 policy |
| Catalog seed | IMPLEMENTED | 6 trades، 15 مدينة، 58 حياً/منطقة خدمة نشطة |
| Composite FK indexes | IMPLEMENTED / VERIFIED | migration مطبقة؛ كل FK مفهرسة والفحص لا يعرض unindexed_foreign_keys |
| Atomic acceptance | IMPLEMENTED / SCENARIO TESTED | تقارير سابقة موثقة؛ يلزم pgTAP وconcurrency |
| Offer expiry cron | ACTIVE | job نشط كل دقيقة |
| Artisan review RPC | IMPLEMENTED | لا توجد لوحة إدارة |
| Artisan service-area management | IMPLEMENTED / E2E PENDING | اختيار متعدد للأحياء، تعديل ذري، وتوزيع الطلب حسب التغطية؛ اختبار متصفح بحساب حقيقي ما زال مطلوباً |
| Dispute RPC/schema | IMPLEMENTED | لا توجد لوحة إدارة |
| Simulated ledger | IMPLEMENTED | لا تحصيل حقيقي |
| Artisan phone Auth UI | PARTIAL | Send SMS hook يحتاج إعداداً |
| WhatsApp Edge Function | DEPLOYED | ACTIVE v2؛ secrets/Auth Hook/Meta غير مهيأة |
| Customer request UI | PRESENT / E2E PENDING | عقد API يحتاج اختبار رحلة كاملة |
| Customer dashboard | NOT IMPLEMENTED | لا توجد لوحة متابعة كاملة |
| Artisan dashboard read API | IMPLEMENTED / SECURITY CHECKED | `get_my_artisan_dashboard()` تعيد بيانات محدودة للحرفي من خلال RPC مع تحقق `auth.uid()`؛ اختبار مستخدم حقيقي وواجهة اللوحة ما زالا قيد التنفيذ |
| Artisan dashboard UI | IMPLEMENTED / E2E PENDING | استبدال بيانات المعاينة ببيانات RPC؛ قبول/رفض العروض وتحديث حالة التعيين وإظهار التغطية؛ يلزم اختبار متصفح بحساب حقيقي |
| Admin dashboard | NOT IMPLEMENTED | الإدارة عبر RPC فقط حالياً |
| Business notification sender | NOT IMPLEMENTED | notification_jobs queue فقط |
| Real payment provider | OUT OF SCOPE | لا يوجد تحصيل فعلي |
| pgTAP execution | NOT VERIFIED | CLI run غير مثبت؛ GitHub Actions workflow أضيف لكن لا يوجد run ظاهر حتى وقت التدقيق |
| Concurrency/load tests | NOT RUN | غير متوفرة كدليل |
| Backup restore drill | NOT RUN | غير متوفر كدليل |
| Production security review | NOT RUN | لم تنفذ مراجعة مستقلة |

## قاعدة تحديث الحالة

يجب تحديث هذا الملف عند كل PR يغيّر حالة ميزة. استخدم الحالات: IMPLEMENTED, PARTIAL, NOT IMPLEMENTED, DEFERRED, NOT VERIFIED, BLOCKED. لا تحول NOT VERIFIED إلى IMPLEMENTED اعتماداً على وجود الكود فقط.
