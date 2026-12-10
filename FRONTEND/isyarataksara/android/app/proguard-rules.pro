# MediaPipe resolves generated protobuf fields by name at runtime. Keep these
# classes and fields intact when R8 minifies a release APK.
-keep class com.google.mediapipe.** { *; }
-keep class com.google.mediapipe.proto.** { *; }
-keepclassmembers class * extends com.google.protobuf.GeneratedMessageLite { *; }
-keep class com.google.common.flogger.** { *; }
