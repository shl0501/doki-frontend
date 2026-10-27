package com.dokilabs.android.data

import java.util.UUID
import org.json.JSONObject

/*
 * 채팅방의 잠긴 사진 해제. 서버 창구는 `POST /characters/{id}/photos/{photo_id}/unlock` 하나다.
 *
 * 잠긴 사진은 원본 주소(url)가 오지 않는다. 서버가 흐리게 만든 사본(preview_url)만 온다.
 * 누른 뒤 요청을 보내기 전에 무엇을 할지는 [ChatPhotoUnlockPolicy] 가 정한다 — 확인 창을 띄울지,
 * 바로 크레딧을 쓸지. 요청과 결과 처리는 방식과 상관없이 같다.
 */

/** `messages[].photo` 한 칸. 구버전 서버는 photo_id·preview_url 을 안 보내므로 전부 없어도 된다. */
fun chatPhotoOf(json: JSONObject): ChatPhoto {
    fun string(key: String): String? = json.optString(key).takeIf { it.isNotBlank() && it != "null" }
    fun int(key: String): Int? = if (json.has(key) && !json.isNull(key)) json.optInt(key) else null
    return ChatPhoto(
        url = string("url"),
        title = string("title"),
        locked = json.optBoolean("locked", false),
        unlockCost = int("unlock_cost"),
        photoId = int("photo_id")?.takeIf { it > 0 },
        previewUrl = string("preview_url"),
    )
}

/** 해제 요청 한 건. 키는 누를 때마다 새로 만든다 — 같은 확인 창에서 두 번 눌러도 한 번만 산다. */
data class ChatPhotoUnlockRequest(val photoId: Int, val price: Int, val idempotencyKey: String)

/** 잠긴 사진을 눌렀을 때 화면이 할 일. */
sealed interface ChatPhotoUnlockStep {
    /** 가격을 보여 주고 확인을 받은 뒤 요청한다. */
    data class Confirm(val request: ChatPhotoUnlockRequest) : ChatPhotoUnlockStep

    /** 바로 요청한다. */
    data class Unlock(val request: ChatPhotoUnlockRequest) : ChatPhotoUnlockStep

    /** 열 수 없다 — 이미 열렸거나, 판매가 꺼졌거나, 사진 id·가격을 모른다. */
    data object Unavailable : ChatPhotoUnlockStep
}

/** 잠긴 사진을 눌렀을 때의 방식. 채팅방은 이것만 보고, 구현을 갈아끼우면 방식이 바뀐다. */
interface ChatPhotoUnlockPolicy {
    fun onLockTap(
        photo: ChatPhoto,
        sells: Boolean = StorePolicy.sellsDigitalGoods,
        newKey: () -> String = { UUID.randomUUID().toString() },
    ): ChatPhotoUnlockStep
}

/** 확인 창을 띄운 뒤 연다(지금 쓰는 방식). 쓰는 크레딧이 없는 사진은 묻지 않는다. */
object ConfirmBeforeUnlock : ChatPhotoUnlockPolicy {
    override fun onLockTap(photo: ChatPhoto, sells: Boolean, newKey: () -> String): ChatPhotoUnlockStep {
        val request = unlockRequestOf(photo, sells, newKey) ?: return ChatPhotoUnlockStep.Unavailable
        return if (request.price > 0) ChatPhotoUnlockStep.Confirm(request) else ChatPhotoUnlockStep.Unlock(request)
    }
}

/** 확인 없이 바로 크레딧을 쓴다. */
object UnlockImmediately : ChatPhotoUnlockPolicy {
    override fun onLockTap(photo: ChatPhoto, sells: Boolean, newKey: () -> String): ChatPhotoUnlockStep =
        unlockRequestOf(photo, sells, newKey)?.let { ChatPhotoUnlockStep.Unlock(it) } ?: ChatPhotoUnlockStep.Unavailable
}

/** 열 수 있는 사진이면 요청을 만든다. 가격은 화면이 본 값을 그대로 싣는다 — 바뀌었으면 서버가 409 로 막는다. */
private fun unlockRequestOf(photo: ChatPhoto, sells: Boolean, newKey: () -> String): ChatPhotoUnlockRequest? {
    if (!photo.locked || !sells) return null
    val photoId = photo.photoId ?: return null
    val price = photo.unlockCost?.takeIf { it >= 0 } ?: return null
    return ChatPhotoUnlockRequest(photoId, price, newKey())
}
