# MediaPipe resolves generated protobuf fields by name at runtime. Keep these
# classes and fields intact when R8 minifies a release APK.
-keep class com.google.mediapipe.** { *; }
-keep class com.google.mediapipe.proto.** { *; }
-keepclassmembers class * extends com.google.protobuf.GeneratedMessageLite { *; }
-keep class com.google.common.flogger.** { *; }

# These optional profiler/template proto types are referenced by MediaPipe but
# are not packaged in this Android artifact.
-dontwarn com.google.mediapipe.proto.CalculatorProfileProto$CalculatorProfile
-dontwarn com.google.mediapipe.proto.GraphTemplateProto$CalculatorGraphTemplate
