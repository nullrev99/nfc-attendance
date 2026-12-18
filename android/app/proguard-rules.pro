# Flutter's own rules are added by the Flutter Gradle plugin.
# nfc_manager reads tag technologies through these Android classes.
-keep class android.nfc.** { *; }
-keep class dev.flutter.plugins.nfcmanager.** { *; }
# flutter_secure_storage (Tink) ships consumer rules; keep the plugin entry.
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
