# 05 — المصادقة والتكاملات الخارجية

- **المالك المرجعي:** Supabase Auth وOTP والتكاملات
- **آخر مطابقة للشيفرة:** 2027-01-01

## 1. هوية المستخدم

Supabase Auth هو مصدر الهوية والجلسة، وهو المسؤول عن توليد OTP والتحقق منه وانتهاء صلاحيته وإصدار الجلسة. قناة تسليم الرسالة لا تصبح جهة تحقق من الرمز.

واجهة الحرفي تستخدم رقم هاتف مغربي بصيغة E.164 (`+212...`) وتستدعي Supabase Auth بنوع قناة `sms`. بعد التحقق تُستعاد الجلسة ويُسمح باستكمال الملف؛ تأكيد الهاتف لا يعني اعتماد الحرفي.

## 2. WhatsApp OTP — التصميم والتنفيذ

التدفق المقصود:

```text
Browser → Supabase Auth signInWithOtp(channel=sms)
        → signed Send SMS Auth Hook
        → whatsapp-auth-hook Edge Function
        → Meta WhatsApp Cloud API
        → WhatsApp recipient
Browser → Supabase Auth verifyOtp(type=sms) → session
```

- وظيفة `whatsapp-auth-hook` منشورة وفق سجل النشر السابق.
- إعداد JWT على مستوى Gateway هو `verify_jwt=false` لأن Auth يستدعيها server-to-server؛ الوظيفة تتحقق من توقيع Standard Webhooks.
- تتحقق الوظيفة من رقم مغربي `+212[5-7]XXXXXXXX` ورمز من ستة أرقام.
- لا تسجل OTP أو الهاتف الكامل أو access token أو payload الخام.
- مهلة استدعاء Meta في الوظيفة 3.5 ثوانٍ لتناسب حد Auth Hook.
- لا يوجد إثبات إرسال حقيقي؛ Meta template والـsecrets وإعداد Auth Hook لم يثبت اكتمالها.

## 3. متغيرات OTP المطلوبة

تُضبط في Supabase Edge Function Secrets، ولا تُحفظ في Git أو الواجهة.

| الاسم | المستهلك | النوع | الحالة المعروفة |
|---|---|---|---|
| `SEND_SMS_HOOK_SECRET` | whatsapp-auth-hook | Secret | مطلوب؛ القيمة/الوجود غير موثقين هنا |
| `WHATSAPP_ACCESS_TOKEN` | whatsapp-auth-hook | Secret | مطلوب؛ لا يوجد إثبات إعداد |
| `WHATSAPP_PHONE_NUMBER_ID` | whatsapp-auth-hook | Secret | مطلوب |
| `WHATSAPP_TEMPLATE_NAME` | whatsapp-auth-hook | إعداد خادمي | مطلوب، اسم معتمد من Meta |
| `WHATSAPP_TEMPLATE_LANGUAGE` | whatsapp-auth-hook | إعداد خادمي | مطلوب، كود اللغة الدقيق من Meta |
| `WHATSAPP_GRAPH_API_VERSION` | الوظيفة | إعداد خادمي | افتراضي الكود الحالي `v27.0` |

لا توثق قيمة أي secret. لا تفعّل auto-confirm للهاتف؛ يجب أن يبقى OTP جزءاً من مسار Auth.

## 4. عدم تطابق يجب حسمه قبل الاختبار الحي

وثيقة WhatsApp القديمة وصفت قالب OTP بزر `COPY_CODE`، لكن الشيفرة الحالية في `supabase/functions/whatsapp-auth-hook/index.ts` ترسل button من النوع `url` مع parameter للرمز. يجب مطابقة نوع الزر ومكونات القالب مع القالب المعتمد فعلياً في Meta قبل أي اختبار إرسال. لا تفترض أن القالب القديم يطابق الشيفرة.

## 5. واجهة الإدارة

`admin-api` تستخدم `verify_jwt=true`. تتحقق من Bearer JWT عبر Supabase Auth `getUser`، وتشترط بريداً مؤكداً، ثم تستدعي `is_current_user_admin()` ضمن سياق JWT للمتصل قبل استخدام عميل خادمي ذي صلاحية مرتفعة. لا تقبل هوية actor من body.

العضوية تُدار في `app_private.admin_memberships`. لا تنشئ حساب مدير أو تمنح عضوية دون موافقة صريحة من مالك المشروع. آخر فحص مستضاف لم يثبت وجود حساب Auth إداري مؤكد، لذلك رحلة الإدارة الحقيقية غير مثبتة.

## 6. تكاملات الإشعارات

إشعارات الطلبات مسار مستقل عن OTP، وتفاصيله في الوثيقة 08. لا تستخدم secrets أو قوالب OTP لإثبات تشغيل إشعارات الأعمال.

## 7. بوابة تشغيل OTP

قبل اعتماد القناة:
1. تأكيد حساب Meta ورقم الإرسال والمستلم التجريبي.
2. اعتماد قالب مطابق تماماً لما ترسله الشيفرة.
3. ضبط الأسرار في Supabase فقط.
4. إعداد Send SMS Auth Hook مع secret مطابق.
5. اختبار وصول الرسالة، الرمز الصحيح والخاطئ والمنتهي، rate limit وإعادة الإرسال.
6. مراجعة logs للتأكد من عدم تسرب PII أو OTP.
7. اختبار شبكات مغربية مختلفة قبل إطلاق التسجيل.

لا ترسل رسائل حقيقية أو تفعّل Hook دون اعتماد المالك ومتطلبات المزود.
