# P1-A — تقرير تنفيذ اختبارات التزامن والحمل

- الحالة: IMPLEMENTED — CI VERIFICATION PENDING
- الفرع: `p1a/concurrency-load-harness`
- النطاق: harness متعدد الاتصالات، سباقات قبول/رفض/انتهاء، ودفعة dispatch متزامنة.
- البيئة المسموحة: Supabase محلي معزول فقط. لا اتصال بمشروع الإنتاج.

## الملفات

- `e2e/concurrency-load.js`: harness Node.js باستخدام اتصالات PostgreSQL مستقلة.
- `package.json`: أمر `npm run test:concurrency`.
- `.github/workflows/supabase-tests.yml`: job مستقل `concurrency-load` يبدأ Supabase محلياً، يشغّل الحمل، ويرفع تقريراً كـ artifact.

## السيناريوهات المنفذة

1. قبولان متزامنان للعرض نفسه بالمفتاح نفسه: يجب أن يعيدا assignment واحداً مع ledger event واحد واستهلاك حصة واحد.
2. سباق قبول/رفض العرض نفسه: يجب أن تنتهي العملية بقبول أو رفض، دون assignment مزدوج؛ والرفض يجب أن يطلق عرضاً تالياً واحداً.
3. سباق قبول مع عامل انتهاء العرض لعرض منتهي: يجب أن ينتهي العرض الأصلي expired دون assignment وأن ينتج عرض تالٍ واحد.
4. دفعة متزامنة افتراضية من 32 طلباً و8 حرفيين، مع إعادة محاولة الطلبات التي لم تجد حرفياً بسبب `SKIP LOCKED`.
5. التحقق من عدد العروض المفتوحة، مهلة 25 دقيقة، تطابق expiry في notification payload، عدم وجود أكثر من تعيين نشط، وعدم تكرار مفاتيح ledger.

## ضوابط السلامة

- يرفض السكربت افتراضياً أي `DB_URL` غير محلي.
- لا ينشئ ولا يعدّل migrations.
- ينشئ بيانات اختبار اصطناعية ذات معرفات عشوائية، ثم يحذف fixtures بعد التشغيل.
- لا يستخدم مفاتيح الإنتاج أو Supabase المستضاف.
- قياسات latency تخص بيئة CI المحلية ولا تمثل SLA أو سعة إنتاجية.

## التحقق المطلوب قبل الإغلاق

- نجاح جميع jobs في PR، وبالأخص `concurrency-load`.
- فحص artifact للتأكد من حالة PASS والأعداد والمقاييس.
- تكرار التشغيل للتأكد من عدم وجود flakiness أو deadlock.
- إذا كشف الاختبار خللاً، لا نغير منطق قاعدة البيانات قبل إضافة حالة إعادة إنتاج واختبار regression.

حتى استكمال CI ومراجعة artifact تبقى بوابة P1-A مفتوحة، ولا تعتبر هذه الإضافة وحدها إثباتاً نهائياً لسلامة التزامن.


### Fixture lifecycle

The harness intentionally retains synthetic fixtures in its disposable local Supabase database. Successful accept scenarios append financial-ledger events; the ledger is protected against UPDATE/DELETE and referenced rows use restrictive foreign keys. Cleanup therefore must not delete these fixtures or bypass ledger protections. GitHub Actions stops and discards the entire local Supabase stack after each run. For repeated local runs, reset the local database between runs.
