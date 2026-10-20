# 2026-10-21 채팅방 메시지 크레딧 (frontend)

## 무엇을 바꿨나

Android 채팅방이 메시지 전송 402 `INSUFFICIENT_CREDIT` 를 다루고 "메시지 1개 N크레딧" 을 보인다 — `f35de22` (브랜치 `feat/chat-message-credit`). 서버는 api-svc #185.

## 왜

대표 지시: 여자친구 채팅방에서 보내는 메시지 한 개마다 10 크레딧(`price.chat_message_cost`). 서버는 모자라면 메시지를 남기지
않으므로 화면도 보내지 않은 것으로 다룬다 — 말풍선을 거두고 글을 입력창에 되돌린다.

## 지금 진행 중인 것

- 웹: 채팅방이 읽기 전용이다(서버 403 `TEXT_CHAT_DISABLED`, `WEB/src/pages/chat/ChatRoomPage.tsx`). 보낼 길이 없어 바꾸지 않았다.
- iOS: 채팅방은 손대지 않았다(사용자 지시 — iOS 는 통화 화면만). 402 면 `ChatViews.swift` 의 send() 가 보낸 말풍선을 남긴 채
  "오류" 알림에 `INSUFFICIENT_CREDIT` 를 그대로 보인다. 고치려면 별도 지시가 필요하다.

## 다음 세션이 알아야 할 것

- 그림은 `AND/.../ChatCreditViews.kt`, 상태는 `MainActivity.kt` 의 `ChatRoomScreen`(creditShort·showChatTopUp).
- 가격 안내·충전 버튼은 `StorePolicy.sellsDigitalGoods`·`canTopUp` 규칙을 따른다(Play 심사 빌드에서는 가격이 안 보인다).
