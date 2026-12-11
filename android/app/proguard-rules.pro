# Keep Flutter embedding and generated plugins
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Keep Asbapp native activity, Turnstile JS bridge, and FCM service
-keep class ir.asbpub.asbpub_app.MainActivity { *; }
-keep class ir.asbpub.asbpub_app.AsbFirebaseMessagingService { *; }
-keepclassmembers class ir.asbpub.asbpub_app.MainActivity** {
    @android.webkit.JavascriptInterface <methods>;
}
-keepattributes JavascriptInterface,Annotation

# Firebase Cloud Messaging & Google Play Services (SMS User Consent)
-keep class com.google.firebase.messaging.** { *; }
-keep class com.google.android.gms.auth.api.phone.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# SQLite / Drift native bindings & BouncyCastle/PointyCastle
-keep class org.sqlite.** { *; }
-dontwarn org.sqlite.**
-dontwarn javax.naming.**
-dontwarn java.lang.invoke.StringConcatFactory
