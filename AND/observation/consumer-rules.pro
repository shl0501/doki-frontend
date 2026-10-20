# ONNX JNI uses FindClass/GetMethodID with the original Java names and signatures.
# The 1.22.0 AAR does not ship consumer rules. Preserve its Java/JNI boundary in R8.
-keep class ai.onnxruntime.** { *; }

# MediaPipe Tasks 는 설정(proto)을 protobuf-lite 리플렉션으로 읽는다 — 필드 이름(`platform_` 등)이 줄면
# "Field platform_ for … not found" 로 모델을 못 불러 출시 빌드에서만 "카메라를 켜지 못했어요"가 떴다.
# 그래서 MediaPipe 와 생성된 proto 메시지의 이름·필드를 지킨다.
-keep class com.google.mediapipe.** { *; }
-keep class * extends com.google.protobuf.GeneratedMessageLite { *; }
-dontwarn com.google.mediapipe.**
# MediaPipe 가 쓰는 Flogger 는 호출 위치를 클래스 이름으로 찾는다 — 줄이면 "no caller found on the stack".
-keep class com.google.common.flogger.** { *; }
-dontwarn com.google.common.flogger.**
