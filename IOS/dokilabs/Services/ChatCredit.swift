import Foundation

/// 텍스트 채팅 메시지 과금(api-svc #185). 메시지 하나에 `price.chat_message_cost` 크레딧을 서버가 뗀다.
///
/// 모자라면 서버는 아무것도 저장하지 않고 402 `INSUFFICIENT_CREDIT`(required·available)로 막는다.
/// 앱은 그 402 를 알아보고, 보낸 말을 입력창으로 돌려 둔 채 충전 길을 보여 준다.
enum ChatMessageCredit {
    /// 어느 경로(턴 스트림·통화 API)에서 왔든 크레딧 부족이면 그 내용을, 아니면 nil.
    /// 스트림 오류는 금액을 싣지 않으므로 required·available 이 비어 있다.
    static func shortage(from error: Error) -> InsufficientCreditError? {
        if let shortage = error as? InsufficientCreditError { return shortage }
        if case CallSessionError.insufficientCredit(let shortage) = error { return shortage }
        if let stream = error as? ConversationStreamAPI.StreamError, stream.isInsufficientCredit {
            return InsufficientCreditError(required: nil, available: nil)
        }
        return nil
    }
}
