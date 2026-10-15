package com.dokilabs.android

import android.app.Activity
import android.app.Instrumentation
import android.os.Bundle
import java.nio.FloatBuffer

/** Standalone runner: avoids AndroidX test dependencies stripped from a minified target. */
class NativeSmokeInstrumentation : Instrumentation() {
    override fun onCreate(arguments: Bundle?) {
        super.onCreate(arguments)
        start()
    }

    override fun onStart() {
        val result = Bundle()
        try {
            val loader = targetContext.classLoader
            val environmentType = loader.loadClass("ai.onnxruntime.OrtEnvironment")
            val tensorType = loader.loadClass("ai.onnxruntime.OnnxTensor")
            val environment = environmentType.getMethod("getEnvironment").invoke(null)
            val values = floatArrayOf(1f, -2f, 3.5f)
            val tensor = tensorType.getMethod(
                "createTensor", environmentType, FloatBuffer::class.java, LongArray::class.java,
            ).invoke(null, environment, FloatBuffer.wrap(values), longArrayOf(1, 3))
            try {
                val resultValues = tensorType.getMethod("getValue").invoke(tensor) as Array<*>
                check(values.contentEquals(resultValues[0] as FloatArray))
            } finally {
                tensorType.getMethod("close").invoke(tensor)
            }
            result.putString("nativeRoundTrip", "passed")
            finish(Activity.RESULT_OK, result)
        } catch (error: Throwable) {
            result.putString("nativeRoundTrip", "failed")
            result.putString("failure", error.stackTraceToString())
            finish(Activity.RESULT_CANCELED, result)
        }
    }
}
