# مصادقة الحرفيين عبر الهاتف — WhatsApp OTP

> **التنفيذ الحالي:** تم استبدال خطة SMS التقليدية بتكامل WhatsApp Cloud API عبر Supabase Send SMS Auth Hook. راجع الدليل التنفيذي الأحدث: [docs/10_whatsapp_cloud_api_auth.md](10_whatsapp_cloud_api_auth.md).

## ما بقي من واجهة Auth

- إدخال رقم الهاتف المغربي بصيغة E.164.
- طلب OTP من Supabase Auth باستخدام حدث SMS الداخلي الذي يشغّل Send SMS Hook.
- التحقق من الرمز بواسطة Supabase Auth (type: sms)؛ لا ينشئ تكامل WhatsApp الرموز ولا يتحقق منها.
- لا يظهر نموذج الملف المهني قبل التحقق من جلسة المستخدم ورقم هاتفه.
- استعادة الجلسة بعد إعادة تحميل الصفحة وتسجيل الخروج.

## ملاحظة مهمة

لا تضبط Supabase Phone provider على WhatsApp channel المباشر، لأن قناة WhatsApp الأصلية في Supabase تتطلب Twilio/Twilio Verify. هذا المشروع يستخدم Send SMS Hook كقناة نقل مخصصة إلى WhatsApp Cloud API. لذلك تبقى واجهة Supabase Auth على حدث SMS بينما تصل الرسالة للمستخدم في WhatsApp.

إعداد أسرار Meta وSupabase Hook وخطوات الاختبار المجاني والإنتاج موثقة في الدليل الجديد.
