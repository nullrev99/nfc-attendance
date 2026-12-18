# ساخت نسخه‌ی نهایی اندروید (APK / AAB)

این مخزن فقط سورس کد است و فایل APK یا AAB از پیش ساخته‌شده همراه آن نیست. نسخه‌ی نهایی را روی سیستم خودتان یا با گردش کار GitHub Actions بسازید. هیچ keystore، رمز یا کلید امضایی در مخزن نیست و نباید باشد.

## پیش‌نیازها (یک‌بار)

1. Flutter پایدار **۳٫۵۰٫۱** (Dart 3.14 همراه آن است): `flutter --version`
2. Android Studio (یا فقط Android SDK command-line tools) و **JDK 17**.
3. در Android SDK Manager: Android SDK Platform **36**، Build-Tools جدید، و NDK نسخه‌ی موردنیاز Flutter (برای Flutter 3.50.1: `28.2.13676358`؛ اگر نصب نباشد Flutter خودش دانلود می‌کند).
4. `flutter doctor` باید برای بخش Android تیک سبز بدهد (`flutter doctor --android-licenses` برای پذیرش مجوزها).

## ساخت

```bash
flutter pub get
flutter analyze --no-pub                      # انتظار: No issues found
flutter test --no-pub --timeout 180s          # انتظار: همه‌ی ۲۳۷ آزمون سبز
flutter build apk --release --split-per-abi   # APK برای نصب مستقیم
flutter build appbundle --release             # AAB برای Google Play
```

خروجی‌ها:

- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (بیشتر گوشی‌های امروزی)
- `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` (گوشی‌های قدیمی ۳۲ بیتی)
- `build/app/outputs/bundle/release/app-release.aab`

فایل `android/local.properties` عمداً در مخزن نیست؛ Flutter آن را با مسیر SDK سیستم شما می‌سازد.

## امضا

1. یک‌بار keystore بسازید و از آن نسخه‌ی پشتیبان امن نگه دارید؛ گم‌شدنش یعنی دیگر نمی‌توانید به‌روزرسانی منتشر کنید:

   ```bash
   keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. فایل `android/key.properties.example` را به `android/key.properties` کپی کنید و مقادیر واقعی را جایگزین کنید: `storeFile` (مسیر کامل فایل jks)، `storePassword`، `keyAlias` و `keyPassword`.
3. `android/key.properties`، فایل `.jks` و هر کلید خصوصی دیگر را هرگز در گیت، issue یا فایل عمومی نگذارید. این فایل‌ها در `.gitignore` هستند.

اگر `android/key.properties` وجود نداشته باشد، نسخه‌ی release با **کلید debug** امضا می‌شود؛ چنین فایلی فقط برای آزمون شخصی روی گوشی خودتان مناسب است و **نباید توزیع شود**. گردش کار GitHub در صورت نبود Secretها اصلاً build نمی‌گیرد.

## شناسه‌ی برنامه

شناسه‌ی فعلی برنامه (namespace و applicationId) برابر `app.nfcattendance.mobile` است. اگر دامنه‌ی اختصاصی دارید، پیش از اولین انتشار می‌توانید آن را در `android/app/build.gradle.kts` به شناسه‌ی خودتان (مثلاً `ir.example.attendance`) تغییر دهید. بعد از انتشار شناسه دیگر نباید عوض شود، چون گوشی‌ها آن را برنامه‌ی دیگری می‌بینند و داده‌ها منتقل نمی‌شوند.

## ساخت خودکار در GitHub

- **آزمون‌ها (`.github/workflows/ci.yml`):** در هر push به شاخه‌ی `main`، هر pull request و به‌صورت دستی اجرا می‌شود. Flutter 3.50.1 و JDK 17 را نصب می‌کند، `libsqlite3-dev` را روی runner اوبونتو نصب می‌کند و `flutter analyze --no-pub` و همه‌ی ۲۳۷ آزمون را اجرا می‌کند.
- **انتشار اندروید (`.github/workflows/android_release.yml`):** با push تگ‌های `v*` یا اجرای دستی فعال می‌شود. تحلیل و آزمون‌ها را اجرا می‌کند، سپس این چهار Secret مخزن را الزامی می‌داند:
  - `KEYSTORE_BASE64`: خروجی base64 فایل keystore (در ویندوز: `[Convert]::ToBase64String([IO.File]::ReadAllBytes("upload-keystore.jks"))`؛ در لینوکس: `base64 -w0 upload-keystore.jks`)
  - `KEYSTORE_PASSWORD`
  - `KEY_ALIAS`
  - `KEY_PASSWORD`

  اگر هر کدام خالی باشد workflow با خطا متوقف می‌شود و هیچ‌وقت با کلید debug در CI build نمی‌گیرد. در صورت کامل بودن Secretها، فایل `android/key.properties` فقط روی runner ساخته می‌شود، APKهای جدا از هم برای ABI و فایل AAB ساخته و به‌صورت Artifact با نام `nfc-attendance-release` بارگذاری می‌شوند.

این workflowها در محیط محلی اجرا و تأیید نشده‌اند؛ اولین اجرای آن‌ها پس از انتشار مخزن روی GitHub باید بررسی شود.

## بعد از نصب

چک‌لیست کامل بررسی دستی روی گوشی و Excel واقعی در [`TEST_REPORT_FA.md`](TEST_REPORT_FA.md) آمده است: ثبت با کارت‌های واقعی، خاموش/روشن‌کردن NFC وسط اسکن، رفتن به پس‌زمینه و برگشتن، باز کردن هر دو فایل اکسل در Microsoft Excel و Google Sheets، پیش‌نمایش چاپ و بازیابی پشتیبان از Downloads/Drive.
