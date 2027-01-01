# P1-A — تقرير تنفيذ اختبارات التزامن والحمل

- الحالة: IMPLEMENTED — REPEATED CI VERIFICATION REQUIRED BEFORE CLOSURE
- الفرع: `p1a/concurrency-load-harness`
- نطاق الاختبار: harness متعدد الاتصالات، سباقات قبول/رفض/انتهاء، ودفعة dispatch متزامنة.
- البيئة: Supabase محلي معزول فقط؛ يمنع توجيه الاختبارات إلى مشروع الإنتاج.

## الملفات

- `e2e/concurrency-load.js`: harness Node.js يستخدم اتصالات PostgreSQL مستقلة.
- `package.json`: أمر `npm run test:concurrency`.
- `.github/workflows/supabase-tests.yml`: job مستقل `concurrency-load` مع تقرير artifact.

## السيناريوهات الحالية

1. قبولان متزامنان للعرض نفسه وبمفتاح idempotency نفسه؛ يجب أن يعيدا assignment واحداً مع ledger event واحد واستهلاك حصة واحدة.
2. سباق قبول/رفض للعرض نفسه؛ يجب أن تنتهي الحالة بقرار واحد، دون assignment مزدوج، وأن يطلق الرفض عرضاً تالياً.
3. سباق قبول مع عامل انتهاء عرض منتهي؛ يجب ألا ينتج assignment من عرض انتهت صلاحيته.
4. دفعة dispatch متزامنة افتراضية من 32 طلباً و8 حرفيين، مع إعادة محاولة الطلبات المؤجلة بسبب `SKIP LOCKED`.
5. فحص عدد العروض المفتوحة، مهلة 25 دقيقة، تطابق expiry في notification payload، عدم تعدد التعيينات النشطة، وعدم تكرار مفاتيح ledger.

## ضوابط السلامة

- يرفض السكربت افتراضياً أي `DB_URL` غير محلي.
- لا ينشئ أو يعدّل migrations ولا يستخدم مفاتيح الإنتاج.
- ينشئ fixtures اصطناعية بمعرفات عشوائية.
- يحتفظ بآثار ledger append-only داخل قاعدة الاختبار؛ GitHub Actions يتخلص من Supabase المحلي كاملاً بعد كل job.
- قياسات latency محلية ولا تمثل SLA أو سعة إنتاجية.

## دليل CI السابق

- Run [53129818966](https://github.com/weboumali/M3allem/actions/runs/53129818966) — commit `8d0c88038057af0a02e3723b7e2bc7f6a453f810`.
- jobs: `concurrency-load`, `artisan-dashboard-e2e`, `frontend-syntax`, `database-tests` — جميعها PASS.
- Artifact: `p1a-concurrency-report`; النتيجة PASS، 32 طلباً و8 حرفيين، assignment واحد في سباق idempotency، ledger event واحد، وحصة متبقية 4.
- قياسات dispatch في ذلك التشغيل: p50 91.64ms، p95 125.36ms، p99 130.38ms؛ هذه أرقام بيئة CI المحلية فقط.
- هذا دليل تشغيل واحد فقط، وليس دليلاً على الاستقرار المتكرر.

## التحقق المطلوب قبل الإغلاق

- تكرار suite ثلاث مرات مستقلة في تشغيل CI واحد؛ يفشل job إذا فشل أي تشغيل.
- مراجعة كل تقرير والتأكد من PASS في الدورات الثلاث.
- مراجعة assertions وinvariants في قاعدة البيانات، لا الاكتفاء بعلامة workflow.
- إكمال/توثيق اختبار قبول عرضين مختلفين لطلب واحد تحت التزامن، وفحص FIFO وعدم فقد الطلبات المؤجلة.
- ترقية التنفيذ إلى `main` بعد نجاح CI ومراجعة diff.

تبقى P1-A مفتوحة حتى تتحقق هذه البوابات. لا يعني نجاح التشغيل المحلي إثبات سعة الإنتاج أو جاهزية الإشعارات الخارجية.
