# وثائق المنصة (اسم العمل الحالي: معلّم)

هذه الوثائق تصف المنتج، قواعد العمل، المعمارية، الأمن، التنفيذ، والاختبارات. الهدف أن تكون مرجعاً عملياً لا مجرد سجل تاريخي.

## ابدأ حسب دورك

- **صاحب المنتج / الإدارة:** اقرأ [القواعد الحاكمة](00_master_rules.md)، [المجال](01_domain.md)، [قواعد العمل](14_business_rules.md)، [النطاق](13_scope_matrix.md)، ثم [حالة التنفيذ](16_implementation_status.md).
- **مطوّر الواجهة:** اقرأ [رحلة العميل](02_client_journey.md)، [دورة الحرفي](03_artisan_lifecycle.md)، [عقد لوحة الحرفي](20_artisan_dashboard_read_api.md)، [بوابات الواجهة](06_UI_Release_Gates.md).
- **مطوّر قاعدة البيانات:** اقرأ [المعمارية الموحدة](12_canonical_architecture.md)، [البيانات والأمن](04_data_security.md)، [خطة التنفيذ](08_technical_execution_plan.md)، [استراتيجية الاختبار](15_test_strategy.md).
- **مسؤول التشغيل:** اقرأ [مصادقة WhatsApp](10_whatsapp_cloud_api_auth.md)، [الأمن](04_data_security.md)، [حالة التنفيذ](16_implementation_status.md)، [بوابات الإطلاق](06_UI_Release_Gates.md).

## خريطة الملفات

| الملف | الغرض | المرجعية |
|---|---|---|
| [00_master_rules](00_master_rules.md) | القواعد الحاكمة وأولوية الوثائق | مرجع حاكم |
| [01_domain](01_domain.md) | الفاعلون والكيانات والحالات | المجال |
| [02_client_journey](02_client_journey.md) | تجربة العميل | UX |
| [03_artisan_lifecycle](03_artisan_lifecycle.md) | التسجيل والتوزيع والقبول والتعيين | تشغيل الحرفي |
| [04_data_security](04_data_security.md) | المخطط وRLS وحدود الثقة | أمن وبيانات |
| [05_financial_policy](05_financial_policy.md) | التسعير والدفتر التجريبي | مالي |
| [06_UI_Release_Gates](06_UI_Release_Gates.md) | الهوية وقواعد الواجهة والإطلاق | UX/QA |
| [07_verification_reviews](07_verification_reviews.md) | التحقق والتقييمات والإدارة | حوكمة |
| [08_technical_execution_plan](08_technical_execution_plan.md) | خارطة التنفيذ | خطة |
| [09_phone_auth_otp](09_phone_auth_otp.md) | ملخص مصادقة الهاتف | إحالة |
| [10_whatsapp_cloud_api_auth](10_whatsapp_cloud_api_auth.md) | إعداد WhatsApp OTP | دليل تشغيل |
| [11_architecture_audit](11_architecture_audit.md) | نتائج التدقيق | تقرير |
| [12_canonical_architecture](12_canonical_architecture.md) | مصادر الحقيقة وحدود الأنظمة | مرجع معماري |
| [13_scope_matrix](13_scope_matrix.md) | نطاق V1 وحالاته | منتج |
| [14_business_rules](14_business_rules.md) | قواعد العمل | مرجع قواعد |
| [15_test_strategy](15_test_strategy.md) | طبقات الاختبار ونتائج CI | QA |
| [16_implementation_status](16_implementation_status.md) | حالة التنفيذ بالأدلة | مصدر الحالة |
| [17_decisions_log](17_decisions_log.md) | سجل القرارات | حوكمة |
| [18_city_catalog](18_city_catalog.md) | المدن والأحياء | بيانات مرجعية |
| [19_artisan_service_areas](19_artisan_service_areas.md) | تغطية الحرفي | ميزة |
| [20_artisan_dashboard_read_api](20_artisan_dashboard_read_api.md) | عقد لوحة الحرفي | API |
| [21_p0_closure_report](21_p0_closure_report.md) | أدلة إغلاق P0 | تقرير إغلاق |
| [22_p1_execution_roadmap](22_p1_execution_roadmap.md) | مراحل P1 وبوابات القبول | خارطة مرحلية |
| [23_p1a_concurrency_test_harness](23_p1a_concurrency_test_harness.md) | harness التزامن وحدود إثبات P1-A | P1-A |
| [24_p1b_customer_journey](24_p1b_customer_journey.md) | تنفيذ رحلة العميل والتتبع الآمن | P1-B |
| [25_p1c_admin_console_contract](25_p1c_admin_console_contract.md) | عقد لوحة الإدارة والأمن والصلاحيات والتدقيق | P1-C |
| [26_p1c_admin_console_implementation](26_p1c_admin_console_implementation.md) | تنفيذ لوحة الإدارة وحالة الاستضافة | P1-C |
| [27_production_readiness_assessment](27_production_readiness_assessment.md) | تقييم جاهزية الإنتاج والأدلة والقيود | تقرير مرحلي |
| [28_production_readiness_gap_register](28_production_readiness_gap_register.md) | سجل فجوات الإطلاق ومعايير الإغلاق | سجل متابعة |
| [29_hosted_verification_addendum](29_hosted_verification_addendum.md) | إعادة تحقق مستضافة لـP1-C وP2-A | أدلة تشغيلية |
| [30_brand_agnostic_architecture](30_brand_agnostic_architecture.md) | فصل الهوية التجارية والنطاق عن منطق المنصة | قرار معماري |
| [32_notification_worker_p2a](32_notification_worker_p2a.md) | نواة عامل الإشعارات، القالب العربي وخطة التشغيل وحالة التفعيل المستضافة | تنفيذ وتشغيل |

## قواعد قراءة الحالة

- **موجود في الكود** لا يعني أنه اختُبر.
- **اختبار mock ناجح** لا يثبت تكامل Auth أو RLS أو قاعدة البيانات.
- **نجاح job** لا يعني نجاح workflow كله.
- **منشور** لا يعني مهيأً أو فعالاً.
- **ledger simulated** لا يعني مالاً محصلاً أو ديناً حقيقياً.

تقرير إغلاق P0: [21_p0_closure_report](21_p0_closure_report.md). خارطة الأولويات التالية: [22_p1_execution_roadmap](22_p1_execution_roadmap.md). للحالة المتغيرة، اعتمد [16_implementation_status](16_implementation_status.md) و[15_test_strategy](15_test_strategy.md). لتغيير قاعدة تجارية، راجع [17_decisions_log](17_decisions_log.md). لأحدث فحص مستضاف للوحة الإدارة وطابور الإشعارات، راجع [29_hosted_verification_addendum](29_hosted_verification_addendum.md).
