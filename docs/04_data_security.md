# 04 — البيانات والعقود والأمن (Data, Schema & Security)

- **الإصدار:** 1.0
- **الحالة:** Draft → يحتاج ربطاً خلفياً
- **الغرض:** تعريف الحقيقة في قاعدة البيانات، العقود، وسياسات الوصول.

## الجداول الأساسية

### `requests`

| الحقل | النوع | ملاحظة |
|---|---|---|
| client_name | text | مطلوب |
| client_phone | text | مطلوب · regex مغربي |
| service_type | text | 6 قيم |
| neighborhood | text | المعاريف / الأنفا |
| description | text | اختياري |
| status | text | pending / verified / assigned / completed / cancelled |
| created_at | timestamp | تلقائي |

### `artisans`

| الحقل | النوع | ملاحظة |
|---|---|---|
| full_name | text | مطلوب |
| phone | text | مطلوب · unique |
| profession | text | 6 قيم |
| neighborhood | text | مطلوب |
| years_experience | int | ≥ 0 |
| bio | text | اختياري |
| verification_level | int | 1/2/3 |
| is_active | boolean | false افتراضياً |
| status | text | pending_review / active / suspended / rejected |
| free_requests_remaining | int | 5 افتراضياً |

### `reviews`

| الحقل | النوع | ملاحظة |
|---|---|---|
| rating | int | 1–5 |
| comment | text | اختياري |
| artisan_id | uuid | FK |
| request_id | uuid | FK · **مكتمل فقط** |

### جداول مستقبلية

`lead_offers` · `assignments` · `status_history` · `financial_ledger`

## قاعدة الهاتف المغربي
