package com.dokilabs.android

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertArrayEquals
import org.junit.Test
import org.junit.runner.RunWith
import java.nio.FloatBuffer

/** Exercises the release JNI boundary without camera, microphone, models or network requests. */
@RunWith(AndroidJUnit4::class)
class ObservationNativeSmokeTest {
    @Test fun onnxTensorRoundTripSurvivesReleaseOptimization() {
        // Load the target APK classes: the test APK must not provide an unminified replacement.
        val loader = InstrumentationRegistry.getInstrumentation().targetContext.classLoader
        val environmentType = loader.loadClass("ai.onnxruntime.OrtEnvironment")
        val tensorType = loader.loadClass("ai.onnxruntime.OnnxTensor")
        val environment = environmentType.getMethod("getEnvironment").invoke(null)
        val values = floatArrayOf(1f, -2f, 3.5f)
        val tensor = tensorType.getMethod(
            "createTensor", environmentType, FloatBuffer::class.java, LongArray::class.java,
        ).invoke(null, environment, FloatBuffer.wrap(values), longArrayOf(1, 3))
        try {
            val result = tensorType.getMethod("getValue").invoke(tensor) as Array<*>
            assertArrayEquals(values, result[0] as FloatArray, 0f)
        } finally {
            tensorType.getMethod("close").invoke(tensor)
        }
    }
}
