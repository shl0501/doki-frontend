# Kakao SDK model fields must survive serialization.
# Official rules: https://developers.kakao.com/docs/ko/android/getting-started
-keep class com.kakao.sdk.**.model.* { <fields>; }

# Retrofit suspend service interfaces must survive R8 full mode.
-if interface * { @retrofit2.http.* <methods>; }
-keep,allowobfuscation interface <1>
-keep,allowobfuscation,allowshrinking class kotlin.coroutines.Continuation
-if interface * { @retrofit2.http.* public *** *(...); }
-keep,allowoptimization,allowshrinking,allowobfuscation class <3>
-keep,allowobfuscation,allowshrinking class retrofit2.Response

# These optional OkHttp TLS providers are absent on Android.
-dontwarn org.bouncycastle.jsse.**
-dontwarn org.conscrypt.*
-dontwarn org.openjsse.**

# The native WebRTC library calls Java callbacks by their original names.
# Retain JNI entry points alongside the SDK's bundled consumer rules.
-keep class org.webrtc.** { @org.webrtc.CalledByNative <methods>; }
-keepclassmembers class org.webrtc.** { native <methods>; }

# TNK reward offerwall SDK. The official guide requires keeping the whole package.
# https://github.com/tnkfactory/android-sdk-rwd
-keep class com.tnkfactory.** { *;}
