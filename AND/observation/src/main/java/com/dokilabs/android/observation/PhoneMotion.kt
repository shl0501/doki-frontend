package com.dokilabs.android.observation

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * 폰의 상태를 동작 센서로 읽는다(iOS `PhoneMotionListener`). 권한이 필요 없는 중력·선가속도 센서만 쓴다.
 *   폰을 눕혀 둠(`phone-flat`) · 폰이 많이 흔들림(`phone-shake`)
 */
internal class PhoneMotion(context: Context) : SensorEventListener {
    private val manager = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
    private val lock = Any()
    private var gravityZ = 0.0
    private val accel = ArrayDeque<Double>()

    fun start() {
        val m = manager ?: return
        m.getDefaultSensor(Sensor.TYPE_GRAVITY)?.let { m.registerListener(this, it, 100_000) }
        m.getDefaultSensor(Sensor.TYPE_LINEAR_ACCELERATION)?.let { m.registerListener(this, it, 100_000) }
    }

    fun stop() {
        manager?.unregisterListener(this)
        synchronized(lock) {
            gravityZ = 0.0
            accel.clear()
        }
    }

    fun current(): List<String> {
        val (z, a) = synchronized(lock) { Pair(gravityZ, accel.toList()) }
        val out = ArrayList<String>()
        if (abs(z) > 0.9) out.add("phone-flat")
        if (a.size >= 10 && a.average() > 0.12) out.add("phone-shake")
        return out
    }

    override fun onSensorChanged(event: SensorEvent) {
        val v = event.values
        synchronized(lock) {
            when (event.sensor.type) {
                Sensor.TYPE_GRAVITY -> gravityZ = (v[2] / SensorManager.GRAVITY_EARTH).toDouble()
                Sensor.TYPE_LINEAR_ACCELERATION -> {
                    accel.addLast(sqrt((v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).toDouble()) / SensorManager.GRAVITY_EARTH)
                    while (accel.size > 20) accel.removeFirst()
                }
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}
