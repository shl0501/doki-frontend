package com.dokilabs.android

import android.Manifest
import org.junit.Assert.assertArrayEquals
import org.junit.Test

class PermissionNoticeTest {
    @Test
    fun asksMicrophoneAndNotificationsFromAndroid13() {
        assertArrayEquals(
            arrayOf(Manifest.permission.RECORD_AUDIO, Manifest.permission.POST_NOTIFICATIONS),
            PermissionNotice.permissionsToRequest(33),
        )
    }

    @Test
    fun asksOnlyMicrophoneBeforeAndroid13() {
        // Android 12 이하는 알림이 설치 때 허용돼 있어 물을 게 없다.
        assertArrayEquals(arrayOf(Manifest.permission.RECORD_AUDIO), PermissionNotice.permissionsToRequest(32))
    }
}
