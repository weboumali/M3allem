# 04 — قاعدة البيانات والأمن

- **المالك المرجعي:** PostgreSQL / Supabase / أمن البيانات
- **خط الأساس:** main @ `42e7945879f687b41b5464cf2992c1644dffd1c6`
- **آخر evidence snapshot:** 2027-01-01

## 1. مبدأ الأمان

PostgreSQL هو مصدر الحقيقة. لا يثق النظام في قيم الحالة أو الملكية أو الحصة أو دور المدير المرسلة من المتصفح. كل عملية حساسة يجب أن تتحقق خادمياً من الهوية والملكية والحالة والانتقالات.

## 2. مخطط البيانات

### جداول public

آخر جرد موثق: 17 جدول تطبيق.

| المجموعة | الجداول |
|---|---|
| الهوية | `profiles` |
| كتالوج | `trades`, `cities`, `neighborhoods` |
| الحرفي | `artisans`, `artisan_service_areas`, `artisan_status_history` |
| الطلبات | `requests`, `request_status_history` |
| التوزيع والتنفيذ | `lead_offers`, `assignments` |
| المال والاعتراض | `subscriptions`, `financial_ledger`, `disputes` |
| الثقة والتشغيل | `reviews`, `admin_actions`, `notification_jobs` |

هوية Auth محفوظة في `auth.users`. جدول عضويات الإدارة `app_private.admin_memberships` خاص ولا يدخل ضمن تعداد public أعلاه.

## 3. سياسات RLS والصلاحيات

| الضابط | آخر نتيجة موثقة | حدود الدليل |
|---|---|---|
| RLS على جداول public | 17/17 مفعّل | فحص بنيوي، وليس إثبات كل سيناريو |
| سياسات RLS | 25 سياسة | العدد يتغير مع migrations |
| `app_private.admin_memberships` | RLS مفعّل بلا policies عمداً | وصول مباشر deny-by-default |
| anon/authenticated SELECT على عضوية الإدارة | ممنوع | وفق فحص grants المستضاف |
| service_role SELECT على العضويات | مسموح | لا يستخدم في المتصفح |
| Security Advisor | `lints: []` في آخر فحص موثق | ليس اختبار اختراق مستقل |

لا تضف policy عامة لجدول العضويات بغرض إزالة تنبيه no-policy؛ غياب policy مقصود مع grants مقيدة. أعد التحقق بعد أي migration.

## 4. حدود التنفيذ المميز

- الوظائف الداخلية الحساسة موجودة في `app_private` مع `search_path = ''` حيث ينطبق.
- واجهات RPC العامة تمنح EXECUTE لأدوار محددة فقط، وتتحقق من `auth.uid()`.
- `get_my_artisan_dashboard()` تستخرج هوية الحرفي من الجلسة ولا تقبل artisan_id من المتصفح.
- `track_customer_request()` تقبل رمز تتبع سرياً وتعيد حقولاً عامة محدودة.
- `accept_lead_offer()` تنفذ القبول والآثار المرتبطة ضمن معاملة ذرية وبمفتاح idempotency.
- `review_artisan` و`resolve_dispute` عمليات إدارية خادمية؛ actor يستخرج من هوية Auth التي تحققت منها Edge Function.
- لا تضع service_role في HTML أو JavaScript أو GitHub.

## 5. المهاجرات (Migrations)

تاريخ المخطط موجود في `supabase/migrations/`. آخر ملفات مضافة في خط الأساس تشمل:
- `20270101090000_harden_request_location_and_active_assignment.sql`
- `20270101100000_harden_offer_lifecycle_locking.sql`
- `20270101120000_secure_customer_request_tracking.sql`
- `20270101130000_p1c_admin_memberships.sql`
- `20270101135531_install_pg_net_for_notification_worker.sql`
- `20270101140000_p1c_admin_membership_rls_and_auth_confirmation.sql`
- `20270101160000_add_notification_worker_leases_and_retries.sql`

القاعدة: migration جديدة لكل تغيير؛ لا تعدل migration مطبقة لإعادة كتابة التاريخ. طبّق التغيير على بيئة محلية أولاً، واختبره، ثم اتبع مسار نشر معتمد.

## 6. القيود والذرية

| invariant | وسيلة الحماية |
|---|---|
| عرض مفتوح واحد لكل طلب | partial unique index |
| إسناد نشط واحد كحد أقصى | partial unique index |
| عدم مضاعفة القبول | idempotency + قيود/قفل |
| صحة المدينة والحي | FK/تحقق RPC وسياسات |
| عدم استهلاك الحصة عند الرفض/الانتهاء | معاملة قبول فقط |
| سجل مالي لا يمحى | append-only وضوابط UPDATE/DELETE |
| حماية PII | RLS + RPC projections محدودة |

## 7. اختبارات قاعدة البيانات

الملفات الحالية في `supabase/tests/`:
`admin_membership.test.sql`, `artisan_dashboard.test.sql`, `canonical_schema_rls.test.sql`, `customer_journey.test.sql`, `lead_offer_acceptance.test.sql`, `notification_worker.test.sql`, `offer_lifecycle.test.sql`.

تشغل عبر `supabase test db` على Supabase محلي معزول. لا تشغّل seed أو اختبارات تدميرية على مشروع الإنتاج.

## 8. فجوات أمنية مفتوحة

- اختبار JWT/عضوية المدير للحالات المصرح وغير المصرح في بيئة آمنة.
- إثبات API denial وحماية PII عبر E2E.
- اختبار ذرية mutations الإدارية وrollback/replay.
- مراجعة أمنية مستقلة.
- النسخ الاحتياطي وتمرين استعادة النسخ الاحتياطية وقياس RPO/RTO.
- مراقبة وتنبيهات تشغيلية.

التفاصيل والبوابات في الوثيقة 10.
