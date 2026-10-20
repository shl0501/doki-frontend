package com.dokilabs.android.call

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

class WsVoiceWireTest {
    private fun pcm(vararg samples: Int): ByteArray {
        val out = ByteArray(samples.size * 2)
        samples.forEachIndexed { i, v ->
            out[i * 2] = (v and 0xFF).toByte()
            out[i * 2 + 1] = ((v shr 8) and 0xFF).toByte()
        }
        return out
    }

    @Test
    fun halveAveragesNeighbourPairs() {
        // 48kHz 네 샘플 → 24kHz 두 샘플(이웃 평균). 음수도 부호를 지킨다.
        assertArrayEquals(pcm(150, -300), halve(pcm(100, 200, -200, -400)))
    }

    @Test
    fun halveOfTwentyMillisecondsIsTheWireFrame() {
        // 48kHz 20ms(1920바이트) → 게이트웨이 선로 형식 24kHz 20ms(960바이트)
        assertEquals(960, halve(ByteArray(1920)).size)
    }
}
