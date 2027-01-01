# Keep MainActivity and native bridge methods
-keep class com.hiddenbox.galleryvault.MainActivity { *; }

# Keep Flutter & all plugins
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class * implements io.flutter.embedding.engine.plugins.FlutterPlugin { *; }
-dontwarn io.flutter.embedding.**

# Keep Firebase, Tink (flutter_secure_storage), AndroidX Startup & Biometric
-keep class com.google.firebase.** { *; }
-keep class com.google.crypto.tink.** { *; }
-keep class androidx.startup.** { *; }
-keep class androidx.biometric.** { *; }

# Keep Google Play Billing & Mobile Ads classes
-keep class com.android.billingclient.** { *; }
-keep class com.google.android.gms.ads.** { *; }

-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
