# 16 — حالة التنفيذ (Implementation Status)

تاريخ الحالة: 2026-12-31. الحالة التالية مبنية على الملفات وفحوص GitHub/Supabase المتاحة؛ لا تعني أن كل مسار اختُبر E2E.

| المكوّن | الحالة | الدليل / الفجوة |
|---|---|---|
| Canonical DB schema | IMPLEMENTED | 17 جدولاً على Supabase |
| RLS | IMPLEMENTED / STRUCTURALLY VERIFIED | 17/17 RLS و25 policy |
| Catalog seed | IMPLEMENTED | 6 trades، 15 مدينة، 58 حياً/منطقة خدمة نشطة |
| Composite FK indexes | IMPLEMENTED / VERIFIED | migration مطبقة؛ كل FK مفهرسة والفحص لا يعرض unindexed_foreign_keys |
| Atomic acceptance | IMPLEMENTED / SCENARIO TESTED | اختبارات سيناريو سابقة موثقة؛ يلزم pgTAP وconcurrency |
| Offer expiry cron | ACTIVE | job نشط كل دقيقة |
| Artisan review RPC | IMPLEMENTED | لا توجد لوحة إدارة |
| Artisan service-area management | IMPLEMENTED / E2E PENDING | اختيار متعدد للأحياء، تعديل ذري، وتوزيع الطلب حسب التغطية؛ اختبار متصفح بحساب حقيقي ما زال مطلوباً |
| Dispute RPC/schema | IMPLEMENTED | لا توجد لوحة إدارة |
| Simulated ledger | IMPLEMENTED | لا تحصيل حقيقي |
| Artisan phone Auth UI | PARTIAL | Send SMS hook يحتاج إعداداً |
| WhatsApp Edge Function | DEPLOYED | ACTIVE v2؛ secrets/Auth Hook/Meta غير مهيأة |
| Customer request UI | PRESENT / E2E PENDING | عقد API يحتاج اختبار رحلة كاملة |
| Customer dashboard | NOT IMPLEMENTED | لا توجد لوحة متابعة كاملة |
| Artisan dashboard read API | IMPLEMENTED / SECURITY CHECKED / SYNTHETIC INTEGRATION TESTED | تحقق الملكية عبر auth.uid()، فصل بيانات العميل قبل القبول، وإظهار التواصل بعد التعيين؛ أضيف اختبار pgTAP |
| Artisan dashboard UI | IMPLEMENTED / MOCKED BROWSER E2E ADDED | أضيفت اختبارات Playwright تغطي تحميل اللوحة، قبول/رفض العرض، تحديث حالة المهمة، إخفاء بيانات العميل قبل القبول، حالة خطأ الخادم وتسجيل الخروج؛ الاختبارات تستخدم Supabase client mock ولا تثبت تكامل Auth/DB الحقيقي |
| Admin dashboard | NOT IMPLEMENTED | الإدارة عبر RPC فقط حالياً |
| Business notification sender | NOT IMPLEMENTED | notification_jobs queue فقط |
| Real payment provider | OUT OF SCOPE | لا يوجد تحصيل فعلي |
| pgTAP execution | NOT VERIFIED IN CI | اختبار لوحة الحرفي أضيف؛ يلزم تشغيل GitHub Actions أو Supabase CLI لإثبات نتائج suite كاملة |
| Playwright browser suite | ADDED / CI RESULT PENDING | 4 اختبارات متصفح مع عميل Supabase اصطناعي؛ لا تمثل اختباراً مع جلسة أو بيانات حقيقية |
| Concurrency/load tests | NOT RUN | غير متوفرة كدليل |
| Backup restore drill | NOT RUN | غير متوفر كدليل |
| Production security review | NOT RUN | لم تنفذ مراجعة مستقلة |

## قاعدة تحديث الحالة

يجب تحديث هذا الملف عند كل PR يغيّر حالة ميزة. استخدم الحالات: IMPLEMENTED, PARTIAL, NOT IMPLEMENTED, DEFERRED, NOT VERIFIED, BLOCKED. لا تحول NOT VERIFIED إلى IMPLEMENTED اعتماداً على وجود الكود فقط.


## تكامل واجهة الحرفي مع Supabase المحلي

أضيف مسار Playwright تكاملي مستقل يستخدم Supabase محلياً مع Auth فعلي وجلسة مستخدم حقيقية وبيانات اختبار اصطناعية تُنشأ لكل تشغيل. يغطي قبول عرض، كشف بيانات العميل بعد القبول فقط، استهلاك الحصة مرة واحدة، تحديث حالة التعيين، رفض عرض آخر، والتحقق من أن دور anon لا يستطيع قراءة بيانات الطلبات أو استدعاء لوحة الحرفي. لا يتصل هذا المسار بقاعدة الإنتاج ولا يحتاج WhatsApp/Meta؛ إنه يختبر طبقة Auth/DB/RLS/RPC محلياً. يظل اختبار WhatsApp OTP الفعلي مع Meta خارج النطاق حتى إعداد مزود الرسائل.
