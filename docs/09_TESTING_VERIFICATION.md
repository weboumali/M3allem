# 09 — الاختبارات والتحقق والأدلة

- **المالك المرجعي:** CI وE2E والتحقق
- **خط الأساس:** main @ `42e7945879f687b41b5464cf2992c1644dffd1c6`
- **آخر evidence موثق في هذا المرجع:** 2027-01-01

## 1. مبدأ الإثبات

وجود ملف اختبار لا يعني تشغيله. نجاح job يثبت شروط الاختبار التي تحقق منها ذلك job على البيئة المحددة فقط. لا يثبت تلقائياً سلامة الإنتاج أو سعة طويلة المدى أو تكامل مزود خارجي.

كل دليل يجب أن يرتبط بـcommit وrun ID وبيئة ونطاق وقيود.

## 2. طبقات الاختبار

| الطبقة | الأدوات/المسارات | ما تثبته |
|---|---|---|
| Static frontend | HTML parser + Node `--check` | syntax وIDs فريدة |
| Database | Supabase CLI + pgTAP | migrations وقيود SQL وRLS/RPC التي تغطيها شروط الاختبار |
| Browser mock | Playwright | سلوك DOM مع Supabase mock |
| Browser integration | Playwright + Supabase local | Auth/RLS/RPC ودورة UI على بيانات اصطناعية |
| Concurrency | Node `pg` + اتصالات مستقلة | سباقات محددة وinvariants ضمن حمل محلي |
| Hosted verification | قراءات metadata/catalog موثقة | إعدادات مستضافة محددة؛ ليست اختبار اختراق |

## 3. أوامر المشروع

| الأمر | الوظيفة |
|---|---|
| `npm run test:e2e` | تشغيل Playwright suites |
| `npm run test:e2e:integration` | مجموعة تكامل لوحة الحرفي حسب package script |
| `npm run test:concurrency` | تشغيل harness التزامن |
| `supabase test db` | تشغيل pgTAP بعد بدء Supabase المحلي |
| `supabase start` | بدء stack محلي معزول |

الاعتماديات المثبتة في package.json تشمل Playwright 1.58.2 وsupabase-js 2.90.1 وpg 8.16.3. workflow يستخدم Node 22 وSupabase CLI 2.122.1.

## 4. CI

الملف: `.github/workflows/supabase-tests.yml`

| Job | نطاقه |
|---|---|
| `database-tests` | تشغيل Supabase محلي وpgTAP |
| `frontend-syntax` | فحص JavaScript المضمن وتكرار HTML IDs، وdeno check لعامل الإشعارات |
| `artisan-dashboard-e2e` | بيانات اختبار ثابتة محلية وChromium واختبارات Playwright |
| `concurrency-load` | queue concurrency ثم ثلاث دورات harness مستقلة |

## 5. أدلة مرجعية

| الدليل | النتيجة | ما يثبته / لا يثبته |
|---|---|---|
| Run 84 — 53145671735 | 4 jobs PASS | ثلاث دورات محلية؛ 32/32 عملية توزيع؛ قيد عرض واحد؛ FIFO متتابع لأربعة طلبات؛ لا يثبت production capacity |
| Run 92 — 53146894474 | 4 jobs PASS | 23 تحققاً اختبارياً لعامل الإشعارات و20 claim فريداً عبر 4 عمال؛ لا يثبت إرسال Meta |
| PR #27 CI — 53171679680 | جميع الوظائف الأربعة PASS وفق سجل العمل | يشمل إصلاح تسجيل الحرفي واختبارات DB/الواجهة/التزامن؛ لا يثبت WhatsApp حقيقياً |
| UX / customer journey — Run 130 (53163253242) | 4 jobs PASS وفق سجل التحقق | شمل اختبارات واجهة الحرفي ورحلة العميل التكاملية، ومنها فشل localStorage والنسخ الاحتياطي؛ لا يثبت مراجعة بصرية يدوية شاملة أو تسليم OTP/WhatsApp حقيقياً |
| Vercel deployment بعد دمج PR #27 | READY / production وفق فحص النشر | يثبت النشر، لا الإطلاق العام ولا اكتمال تكاملات Supabase |

روابط:
- [GitHub Actions](https://github.com/weboumali/M3allem/actions)
- [Run 84](https://github.com/weboumali/M3allem/actions/runs/53145671735)
- [Run 92](https://github.com/weboumali/M3allem/actions/runs/53146894474)
- [PR #27](https://github.com/weboumali/M3allem/pull/27)
- [CI PR #27](https://github.com/weboumali/M3allem/actions/runs/53171679680)
- [UX / customer journey Run 130](https://github.com/weboumali/M3allem/actions/runs/53163253242)

## 6. قيود الاختبارات الحالية

- Run 84 يستخدم Supabase محلياً معزولاً؛ قياسات latency ليست SLA أو توقع سعة إنتاج.
- FIFO المختبر متتابع لأربعة طلبات، ولا يثبت عدالة التوزيع تحت منافسة مستمرة أو غياب حرمان المهام من التنفيذ.
- لا يوجد النسخ الاحتياطي وتمرين استعادة النسخ الاحتياطية موثق.
- لا توجد مراجعة أمنية مستقلة موثقة.
- لا يوجد إرسال WhatsApp OTP حقيقي مثبت.
- لا يوجد إرسال إشعارات أعمال فعلي مثبت أو جدولة worker.
- اختبارات admin authorization E2E مع مدير مقصود لم تثبت.
- نجاح CI لا يعوض عن اختبار رحلة المستخدم على البيئة المستضافة.

## 7. قواعد تحديث الأدلة

عند تحديث نتيجة:
- اذكر run ID وcommit واسم job والبيئة.
- لا تخلط بين نتائج تاريخية والحالة الحالية.
- لا تعمم PASS على وظائف لم تعمل.
- احتفظ بقيود الدليل.
- لا تستخدم أسرار أو بيانات حقيقية في CI.
