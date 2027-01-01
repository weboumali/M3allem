# 03 — المعمارية التقنية للنظام

- **المالك المرجعي:** معمارية التطبيق وتدفق البيانات
- **خط الأساس:** main @ `42e7945879f687b41b5464cf2992c1644dffd1c6`
- **آخر مطابقة للمستودع:** 2027-01-01

## 1. ملخص معماري

النظام تطبيق ويب ثابت بواجهات HTML/JavaScript، يعتمد Supabase للخدمات الخلفية وVercel للاستضافة. PostgreSQL/Supabase هو مصدر الحقيقة لحالات الأعمال والملكية والقيود. المتصفح مسؤول عن العرض وجمع المدخلات واستدعاء عقود الخادم، ولا يملك اتخاذ قرارات حساسة.

```text
Browser
 ├─ index.html  (مسار العميل والحرفي)
 └─ admin.html  (واجهة إدارة أولية)
       │
       ├─ Supabase Auth / Data API / RPC
       │        └─ PostgreSQL + RLS + app_private
       │
       └─ Supabase Edge Functions
                ├─ whatsapp-auth-hook → Meta WhatsApp Cloud API
                ├─ admin-api → Auth + admin membership + privileged DB operations
                └─ notification-worker → notification_jobs + Meta WhatsApp Cloud API
Vercel: static hosting / deployments / domain protection
GitHub: source of truth / pull requests / Actions CI
```

هذا رسم حدودي؛ لا يعني أن كل تكامل خارجي مفعل أو أن كل رحلة اكتملت.

## 2. مكونات النظام

| الطبقة | التقنية/المسار | المسؤولية | الحالة الموثقة |
|---|---|---|---|
| واجهة العميل والحرفي | `index.html` | طلب الخدمة، التتبع، Auth، لوحة الحرفي | منفذ جزئياً/اختبارات CI محددة ناجحة |
| واجهة الإدارة | `admin.html` | قراءة وإجراءات إدارية عبر API | أولية؛ التفويض E2E غير مثبت |
| الاستضافة | Vercel | نشر ملفات الواجهة | نشر production موثق؛ محمي بـSSO عند آخر فحص |
| الهوية | Supabase Auth | OTP والجلسات | مكون مستخدم؛ تسليم OTP الفعلي غير مثبت |
| قاعدة البيانات | PostgreSQL / Supabase | الحالة والقيود والمعاملات | مخطط أساسي منفذ |
| وظائف الخادم | Supabase Edge Functions | تكاملات الإدارة والمصادقة والإشعارات | ثلاث وظائف منشورة وفق سجل التحقق |
| الاختبارات | pgTAP / Playwright / Node | قاعدة البيانات والواجهة والتزامن | CI أخضر للنطاق المحدد |

## 3. مصادر الحقيقة والحدود

| المعلومة | المصدر الوحيد المعتمد |
|---|---|
| حالة الطلب/العرض/الإسناد | PostgreSQL |
| هوية المستخدم والجلسة | Supabase Auth |
| حالة الحرفي والتحقق | جداول المجال + عمليات الإدارة الموثوقة |
| الحصص والأحداث المالية التجريبية | `financial_ledger` و`subscriptions` |
| مناطق التغطية | `artisan_service_areas` مع قواعد التوافق القديمة |
| طابور الإشعارات | `notification_jobs` |
| هوية المدير | `app_private.admin_memberships` مع JWT موثق |

لا تنشئ نسخة ثانية من الحالة أو الحصة أو الصلاحية في localStorage أو واجهة الويب.

## 4. واجهات الخادم الأساسية

| الوظيفة | العقد | حد الثقة |
|---|---|---|
| إنشاء طلب عميل | `create_customer_request` | تحقق خادمي + رمز تتبع |
| تتبع طلب | `track_customer_request` | رمز سري، حقول عامة محدودة |
| تسجيل حرفي | `register_artisan_with_service_areas` | Auth + تحقق مدخلات/تغطية |
| لوحة الحرفي | `get_my_artisan_dashboard` | الهوية من `auth.uid()` |
| قبول العرض | `accept_lead_offer` | ذري + idempotency |
| رفض العرض | `reject_lead_offer` | ملكية + حالة |
| تحديث حالة الإسناد | `update_assignment_status` | ملكية وتسلسل حالات |
| مناطق التغطية | `update_my_artisan_service_areas` | ملكية + مدينة/أحياء |
| الإدارة | `admin-api` + RPCs إدارية | JWT مؤكد + عضوية |
| إشعارات الأعمال | `notification-worker` + RPC queue | secret header + service role |

راجع الوثيقة 04 لعقود البيانات والأمن، و05 للمصادقة، و08 للإشعارات.

## 5. هيكل المستودع

| المسار | المحتوى |
|---|---|
| `index.html` | واجهة موحدة لمساري العميل والحرفي |
| `admin.html` | واجهة الإدارة |
| `supabase/config.toml` | إعدادات Supabase المحلية وverify_jwt للوظائف |
| `supabase/migrations/` | تاريخ تغييرات المخطط |
| `supabase/tests/` | اختبارات pgTAP |
| `supabase/functions/` | وظائف Edge |
| `e2e/` | اختبارات Playwright وharness التزامن |
| `.github/workflows/supabase-tests.yml` | CI |
| `package.json` | أوامر الاختبار والتبعيات |
| `docs/` | المراجع الهندسية الاثنا عشر |

## 6. بنية التنفيذ

- لا يوجد framework build pipeline موثق في `package.json`; الملفات الثابتة هي نقطة الدخول.
- Playwright يشغل خادماً ثابتاً محلياً على 127.0.0.1:4173.
- الواجهة تستخدم Supabase JS v2 عبر CDN.
- تبعيات الاختبار مثبتة الإصدارات في package.json؛ Node.js 22 مستخدم في workflow.
- الوظائف الخادمية تعمل على Deno/Supabase Edge Runtime.

## 7. قواعد إضافة مكون

قبل إضافة خدمة أو جدول أو RPC:
1. حدد مالك المجال ومصدر الحقيقة.
2. حدد هل العقد موجود بالفعل.
3. حدد مصفوفة الثقة والصلاحيات.
4. عالج التكرار والذرية والتزامن.
5. أضف اختبارات إيجابية وسلبية.
6. أضف المراقبة والتراجع.
7. حدّث الوثائق المالكة فقط.
