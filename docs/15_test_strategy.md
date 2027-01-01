# 15 — استراتيجية الاختبارات ونتائج التحقق

- آخر تحديث: 2027-01-01
- مصدر التنفيذ الآلي: [GitHub Actions](https://github.com/weboumali/M3allem/actions)
- تشغيل PR #6: [53123472213](https://github.com/weboumali/M3allem/actions/runs/53123472213) — commit `01e47902f9050a4f687fad7ab0f873017801a984`.
- تشغيل ما بعد الدمج: [53123845297](https://github.com/weboumali/M3allem/actions/runs/53123845297) — merge commit `030dc9047ca754f2a99437bd327ad762d33a762a`.

## 1. مبادئ الإثبات

- وجود ملف اختبار لا يعني أنه نُفذ.
- نجاح job لا يعني نجاح كل jobs في workflow.
- الاختبار المحلي المعزول لا يثبت تكامل الإنتاج.
- كل نتيجة يجب ربطها بـ run ID وcommit ونطاق الاختبار.
- لا تستخدم بيانات أو أسرار الإنتاج في CI.

## 2. طبقات الاختبار

### A. Static frontend
- فحص JavaScript المضمن.
- فحص معرفات HTML المكررة.
- لاحقاً: lint/build وفحص الأسرار والتبعيات.

### B. Database / migrations
- بدء Supabase محلياً باستخدام CLI.
- تطبيق migrations من الصفر.
- تشغيل pgTAP عبر `supabase test db`.
- فحص schema وRLS وGRANT وقيود RPC.

### C. Business lifecycle
- إنشاء طلب والتحقق والتوزيع.
- قبول ذري مع idempotency.
- رفض وانتهاء دون استهلاك حصة أو رسوم.
- إعادة توزيع إلى مرشح مؤهل.
- تحديث assignment بالتسلسل المسموح.
- اشتراك نشط مقابل عدم وجود اشتراك.
- نزاع وتسوية append-only.

### D. Browser mock E2E
تختبر تفاعل DOM مع عميل Supabase mock، ولا تثبت Auth أو RLS أو قاعدة البيانات الحقيقية.

### E. Browser integration E2E
تشغّل Supabase محلياً، وتنشئ مستخدم Auth وبيانات اصطناعية، ثم تختبر:
- تسجيل الدخول واستعادة الجلسة بعد reload.
- تحميل لوحة الحرفي عبر Read API.
- حجب بيانات العميل قبل القبول وإظهارها بعد التعيين.
- قبول عرض واستهلاك حصة واحدة.
- تحديث assignment إلى in_progress ثم completed.
- رفض عرض آخر دون استهلاك حصة.
- منع anon من قراءة requests أو استدعاء Read API.
- التحقق المباشر من حالة قاعدة البيانات والدفتر.

### F. Concurrency / Operations
- قبولان متزامنان لنفس العرض.
- عرضان مختلفان للطلب نفسه.
- قبول مقابل expiry/reject.
- restore drill ومراقبة cron وEdge Functions.
- P1-A harness موجود في main؛ ثلاث دورات محلية مستقلة نجحت في Run 76. لا تزال سباقات عرضين لنفس الطلب وFIFO/no-lost-request بحاجة إلى assertions صريحة.

## 3. نتائج التحقق بعد إغلاق P0

### تشغيل PR #6 — Run 59

[53123472213](https://github.com/weboumali/M3allem/actions/runs/53123472213) على commit `01e47902f9050a4f687fad7ab0f873017801a984`:

| Job | النتيجة | الدلالة |
|---|---|---|
| `frontend-syntax` | PASS | فحوص JavaScript المضمن وHTML IDs نجحت |
| `database-tests` | PASS | Supabase المحلي وpgTAP نجحا |
| `artisan-dashboard-e2e` | PASS | خطوات Supabase المعزول وfixtures وChromium واختبارات المتصفح اكتملت بنجاح |

### تشغيل ما بعد الدمج — Run 60

[53123845297](https://github.com/weboumali/M3allem/actions/runs/53123845297) على merge commit `030dc9047ca754f2a99437bd327ad762d33a762a`:

| Job | النتيجة |
|---|---|
| `frontend-syntax` | PASS |
| `database-tests` | PASS |
| `artisan-dashboard-e2e` | PASS |

اجتازت الوظائف الثلاث في التشغيلين. يثبت ذلك نجاح مجموعة CI المحددة على Supabase محلي معزول، ولا يثبت وحده جاهزية الإنتاج أو اختبارات الحمل والاستعادة أو الإرسال الخارجي.

## 4. تفسير نطاق النجاح

نجاح `artisan-dashboard-e2e` في Run 59 وRun 60 يغلق الفشل السابق عند انتظار ظهور `#artisanDashboardContent` بعد reload. يبقى التشغيل القديم مرجعاً تاريخياً فقط.

لا يثبت CI تلقائياً:
- قبولاً متزامناً تحت حمل إنتاجي أو سباقات متعددة الجلسات.
- إجراء backup/restore موثقاً.
- مراجعة أمنية مستقلة أو اختبار اختراق.
- تهيئة Meta/Auth Hook وإرسال WhatsApp OTP حقيقياً.
- إرسالاً إنتاجياً لعامل `notification_jobs`.
- تحصيلاً مالياً أو ديناً حقيقياً؛ هذه خارج V1.

## 5. التشغيل المحلي

المتطلبات: Node.js وDocker وSupabase CLI مثبت بإصدار متوافق مع workflow.

أوامر المشروع:
- `npm run test:e2e` لتشغيل Playwright suites.
- `npm run test:e2e:integration` لتشغيل مجموعة التكامل حسب إعداد package scripts.
- `supabase test db` لتشغيل pgTAP بعد بدء البيئة المحلية.

راجع workflow لمعرفة خطوات تجهيز متغيرات البيئة والfixtures. لا تشغّل seed integration ضد مشروع الإنتاج.

## 6. بوابة القبول

لا تغلق مجموعة الاختبارات إلا بعد:
- نجاح الاختبار على بيئة معزولة.
- حفظ run ID وcommit والنتيجة.
- مراجعة assertions وليس الاكتفاء بعلامة نجاح عامة.
- عدم وجود بيانات اختبار باقية في بيئة مشتركة.
- توثيق أي اختبارات مستثناة أو غير متاحة.

**الوضع الحالي:** Run 59 وRun 60 اجتازا jobs الثلاثة: فحص الواجهة، واختبارات قاعدة البيانات، واختبارات لوحة الحرفي E2E. اختبارات التزامن/الحمل والاستعادة والمراجعة الأمنية والتشغيل الفعلي للقنوات الخارجية غير مثبتة.


## 7. P1-A repeated concurrency run — Run 76

[Run 53143132938](https://github.com/weboumali/M3allem/actions/runs/53143132938) على commit `f3b7285bcfae2e471f71ad3f584382592cf65bc2` — جميع jobs الأربعة PASS:
- `database-tests`: PASS.
- `frontend-syntax`: PASS.
- `artisan-dashboard-e2e`: PASS.
- `concurrency-load`: PASS؛ شغّل harness ثلاث مرات مستقلة، وجميعها أعادت `status: PASS`.

كل دورة اختبرت 32 طلباً و8 حرفيين، ونجحت في same-offer idempotency وaccept-vs-reject وaccept-vs-expire و32/32 dispatch coverage. p50: 98.35ms / 99.92ms / 103.39ms، وp95: 138.51ms / 143.79ms / 139.05ms. هذه أرقام Supabase محلي معزول وليست SLA أو تقديراً لسعة الإنتاج.

Artifact ID: `18402273576`. يثبت هذا تكرار السيناريوهات الموجودة فقط؛ لا يغلق P1-A قبل اختبار عرضين متنافسين لطلب واحد والتحقق الصريح من FIFO وعدم فقد الطلبات المؤجلة.
