# ONNX JNI uses FindClass/GetMethodID with the original Java names and signatures.
# The 1.22.0 AAR does not ship consumer rules. Preserve its Java/JNI boundary in R8.
-keep class ai.onnxruntime.** { *; }
