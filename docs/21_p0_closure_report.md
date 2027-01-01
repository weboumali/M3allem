# 21 — تقرير إغلاق P0: سلامة الطلب ودورة العرض

- التاريخ: 2027-01-01
- المستودع: [weboumali/M3allem](https://github.com/weboumali/M3allem)
- الحالة: **P0 الخاص بـ PR #5 وPR #6 اجتاز CI بعد الدمج**

## PR #5 — سلامة الطلب والتعيين
[Pull request #5](https://github.com/weboumali/M3allem/pull/5) — merge commit `37c947bbd6c17ab00c04f37874ddf077589690ef`.

- تصحيح سياسات INSERT للطلبات للتحقق من تطابق الحي مع مدينة الطلب.
- إضافة partial unique index يمنع أكثر من assignment نشط للطلب.
- توسيع pgTAP واختبارات القبول لمنع قبول منافس لطلب تم تعيينه، ومنع استهلاك الحصة أو كتابة ledger عند رفض القبول المتنافس.

## PR #6 — سلامة دورة العرض
[Pull request #6](https://github.com/weboumali/M3allem/pull/6) — merge commit `030dc9047ca754f2a99437bd327ad762d33a762a`.

- توحيد ترتيب الأقفال في قبول العرض مع مسارات dispatch/expiry لتقليل lock inversion.
- توحيد timestamps لـ offered_at وexpires_at وربط انتهاء الإشعار بوقت انتهاء العرض.
- الحفاظ على FIFO دون أولوية اشتراك.
- إضافة تغطية lifecycle للـ FIFO والمهلة وإعادة التوزيع وidempotency وعدم استهلاك quota أثناء dispatch.

## أدلة CI

| التشغيل | commit | frontend-syntax | database-tests | artisan-dashboard-e2e |
|---|---|---|---|---|
| [Run 59 — PR #6](https://github.com/weboumali/M3allem/actions/runs/53123472213) | `01e47902f9050a4f687fad7ab0f873017801a984` | PASS | PASS | PASS |
| [Run 60 — بعد الدمج](https://github.com/weboumali/M3allem/actions/runs/53123845297) | `030dc9047ca754f2a99437bd327ad762d33a762a` | PASS | PASS | PASS |

اكتملت الوظائف الثلاث في كل تشغيل، بما فيها تشغيل Supabase محلي معزول، وزرع fixtures، وتثبيت Chromium، وتشغيل اختبارات المتصفح.

## ما يعنيه الإغلاق وما لا يعنيه

- فشل التكامل التاريخي عند انتظار ظهور لوحة الحرفي بعد reload لم يعد الحالة الحالية؛ E2E اجتاز التشغيلين.
- اختبارات قاعدة البيانات وفحوص الواجهة ومسار لوحة الحرفي في نطاق workflow اجتازت CI.
- لا تمثل هذه النتائج شهادة جاهزية إنتاج أو اختبار ضغط.

تبقى مفتوحة: اختبارات التزامن/الحمل، backup/restore، مراجعة أمنية مستقلة، لوحة الإدارة، لوحة العميل، sender إنتاجي لـ notification_jobs، تهيئة Meta/Auth Hook وإثبات WhatsApp OTP الفعلي.

## ثوابت المنتج التي لم تتغير

- خمس فرص مجانية مؤهلة؛ الاستهلاك عند القبول الناجح فقط.
- 30 MAD حدث مالي تجريبي بعد نفاد المجاني عند عدم وجود اشتراك نشط.
- اشتراك 199 MAD لمدة 30 يوماً، دون أولوية توزيع.
- FIFO / no_priority، ومهلة عرض 25 دقيقة.
- لا عمولة ولا رسوم عميل ولا تحصيل حقيقي ولا دين حقيقي.
- النزاعات تخضع لمراجعة إدارية؛ والدفتر append-only.

هذا تقرير توثيقي يستند إلى وصف PRs وحالة GitHub Actions. لا يطبق migrations على مشروع Supabase المستضاف ولا يثبت نشر تغييرات المخطط على الإنتاج.