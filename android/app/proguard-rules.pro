# Keep Flutter embedding/plugin classes that are reflectively discovered.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.embedding.engine.plugins.** { *; }

# Keep app camera platform-view bridge classes.
-keep class com.example.nyufaz.MainActivity { *; }
-keep class com.example.nyufaz.facelandmarker.** { *; }

# Keep CameraX and lifecycle classes used by native camera preview/analysis.
-keep class androidx.camera.** { *; }
-keep class androidx.lifecycle.** { *; }

# Keep MediaPipe Tasks Vision classes used by FaceLandmarker.
-keep class com.google.mediapipe.** { *; }
-keepclassmembers class com.google.mediapipe.** { *; }
-keepnames class com.google.mediapipe.**
-dontwarn com.google.mediapipe.**
-keep class com.google.mediapipe.framework.Graph { *; }
-keepclassmembers class com.google.mediapipe.framework.Graph { *; }

# MediaPipe depends on Flogger internals that infer caller class from stack.
# Keep these names/members stable to avoid "no caller found on the stack".
-keep class com.google.common.flogger.** { *; }
-keepclassmembers class com.google.common.flogger.** { *; }
-keepnames class com.google.common.flogger.**
-dontwarn com.google.common.flogger.**

# Preserve stack metadata used by caller inference logic.
-keepattributes SourceFile,LineNumberTable,EnclosingMethod,InnerClasses

# Keep broader Google common runtime classes used under MediaPipe Tasks internals.
-keep class com.google.common.** { *; }
-keepclassmembers class com.google.common.** { *; }
-keepnames class com.google.common.**
-dontwarn com.google.common.**

# Keep JNI signatures used by libraries that resolve native methods by name.
-keepclasseswithmembernames class * {
    native <methods>;
}

# Suppress optional Flutter deferred-components Play Core warnings for apps
# that do not use dynamic feature delivery directly.
-dontwarn com.google.android.play.core.splitcompat.SplitCompatApplication
-dontwarn com.google.android.play.core.splitinstall.SplitInstallException
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManager
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManagerFactory
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest$Builder
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest
-dontwarn com.google.android.play.core.splitinstall.SplitInstallSessionState
-dontwarn com.google.android.play.core.splitinstall.SplitInstallStateUpdatedListener
-dontwarn com.google.android.play.core.tasks.OnFailureListener
-dontwarn com.google.android.play.core.tasks.OnSuccessListener
-dontwarn com.google.android.play.core.tasks.Task
