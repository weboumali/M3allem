# P1-C — التنفيذ الأولي للوحة الإدارة

## ما أُضيف
- `app_private.admin_memberships`: قائمة سماح إدارية خاصة.
- عضوية أولية واحدة مفعلة في allow-list؛ وجودها لا ينشئ حساب Auth ولا يثبت إمكانية الدخول.
- `public.is_current_user_admin()`: دالة boolean تعتمد على claims الجلسة وعضوية allow-list.
- Edge Function `admin-api` مع `verify_jwt = true`: تتحقق من JWT عبر Auth، ثم تفحص العضوية في سياق JWT، ولا تقبل actor من العميل.
- API قراءة محدودة الصفحات للحرفيين والطلبات والنزاعات وسجل `admin_actions`.
- API mutations لمراجعة الحرفي وحسم النزاع؛ actor مأخوذ من `user.id` المستخرج من Auth.
- صفحة `admin.html` عربية أولية مع دخول البريد عبر OTP، قوائم وإجراءات مراجعة وحسم مع سبب/ملاحظات وتأكيد.

## حدود الأمان
- لا service-role في المتصفح.
- لا direct reads على جداول الإدارة من المتصفح؛ القراءة عبر Edge Function.
- لا صلاحية إدارة مستمدة من user_metadata أو body.
- البريد وحده لا يمنح الدخول: يلزم حساب Supabase Auth موثق بنفس البريد وجلسة صالحة.
- لا endpoint لإضافة مديرين من واجهة الإدارة.
- طلبات العملاء لا تُعدل حراً؛ تعرضها الواجهة فقط.
- سجل التدقيق قراءة فقط من الواجهة.
- لا تغيير على قواعد التوزيع أو الرسوم أو ledger.

## حالة الاستضافة بعد إعادة التحقق — 2027-01-01
- Migration `20270101130000_p1c_admin_memberships.sql` مسجلة كمطبقة على Supabase المستضاف.
- `admin-api` منشورة ACTIVE، الإصدار 1، و`verify_jwt=true`.
- يوجد صف عضوية إدارية نشطة واحد، لكن استعلام `auth.users` أعاد صفر حسابات وقت الفحص.
- لذلك لا يوجد إثبات دخول إداري حقيقي حتى الآن. لا تنشئ حساباً أو تمنح صلاحية تلقائياً؛ يلزم وجود حساب Auth مقصود ومؤكد ثم اختبار دخوله.
- anon لا يملك USAGE على `app_private` أو SELECT على جدول العضويات. authenticated لديه USAGE على schema لكنه لا يملك SELECT أو INSERT على الجدول. service_role يملك SELECT.
- **تصحيح مستضاف:** migration `20270101140000_p1c_admin_membership_rls_and_auth_confirmation.sql` مطبقة؛ RLS مفعّل على جدول العضويات بلا policies عمداً (deny-by-default). لا يملك anon أو authenticated قراءة مباشرة للجدول؛ service_role فقط يملك SELECT. لا تضف policy عامة لإزالة تنبيه `rls_enabled_no_policy`.
- الدالتان العامتان `review_artisan` و`resolve_dispute` wrappers غير SECURITY DEFINER وتنفيذهما محصور في service_role؛ التنفيذ الداخلي يقفل السجل ويكتب سجل الحالة/التدقيق ضمن المعاملة ذاتها.

## الاختبارات المتبقية
- Edge/API: anon = 401، JWT غير صالح = 401، authenticated غير admin = 403، disabled/missing membership = 403، admin موثق = 200.
- إثبات JWT claim المستخدم في التفويض مع حساب Auth مؤكد وغير مؤكد.
- اختبارات تزوير actor، rollback، التكرار، الانتقالات، وسجل التدقيق/ledger.
- اختبار دخول المدير الفعلي بعد إنشاء/تأكيد حساب Auth المقصود.
- اختبار منع كشف PII لغير المديرين.

## التفعيل والقرار
الوظيفة منشورة بالفعل، لكن نشرها لا يعني أن رحلة الإدارة جاهزة. تبقى P1-C **IMPLEMENTED / DEPLOYED — NOT VERIFIED END-TO-END** إلى حين إغلاق الاختبارات أعلاه. راجع [ملحق التحقق المستضاف](29_hosted_verification_addendum.md) للتفاصيل والأدلة الحالية.

## تصحيح الحالة المستضافة — 2027-01-01

الفقرة السابقة التي وصفت RLS بأنه غير مفعّل أصبحت تاريخية ومتجاوزة. الحالة الحالية مثبتة في [ملحق التحقق المستضاف](29_hosted_verification_addendum.md): RLS مفعّل على app_private.admin_memberships بلا policies عمداً، مع منع القراءة المباشرة عن anon/authenticated. هذا لا يغلق P1-C؛ ما زالت اختبارات التفويض بسياقات JWT حقيقية ودخول مدير Auth مؤكد واختبارات حماية PII مطلوبة.
