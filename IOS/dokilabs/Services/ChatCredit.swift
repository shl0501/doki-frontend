import Foundation

/// 텍스트 채팅 메시지 과금(api-svc #185). 메시지 하나에 `price.chat_message_cost` 크레딧을 서버가 뗀다.
///
/// 모자라면 서버는 아무것도 저장하지 않고 402 `INSUFFICIENT_CREDIT`(required·available)로 막는다.
/// 앱은 그 402 를 알아보고, 보낸 말을 입력창으로 돌려 둔 채 충전 길을 보여 준다.
enum ChatMessageCredit {
    /// 메시지 하나의 가격. 서버 원격 설정이 원본이고 0 이면 과금하지 않는다.
    static var cost: Int { PricingConfig.value("chat_message_cost") }

    /// 입력창 위 작은 안내. 가격이 0 이하면 띄우지 않는다(통화 화면의 "1분 N크레딧"과 같은 기준).
    static func hint(cost: Int) -> String? {
        guard cost > 0 else { return nil }
        return LocaleStore.text("메시지 1개 {n}크레딧").replacingOccurrences(of: "{n}", with: "\(cost)")
    }

    /// 어느 경로(스트림·예전 전송)에서 왔든 크레딧 부족이면 그 내용을, 아니면 nil.
    /// 스트림 오류는 금액을 싣지 않으므로 required·available 이 비어 있다.
    static func shortage(from error: Error) -> InsufficientCreditError? {
        if let shortage = error as? InsufficientCreditError { return shortage }
        if case CallSessionError.insufficientCredit(let shortage) = error { return shortage }
        if let stream = error as? ConversationStreamAPI.StreamError, stream.isInsufficientCredit {
            return InsufficientCreditError(required: nil, available: nil)
        }
        return nil
    }

    /// "메시지 1개에 N크레딧". N 은 서버가 알려 준 필요량, 없으면 원격 설정 값.
    /// 둘 다 모르면 nil — 제목("크레딧이 부족해요")만 보인다.
    static func shortageDetail(_ shortage: InsufficientCreditError, fallbackCost: Int) -> String? {
        let amount = shortage.required ?? (fallbackCost > 0 ? fallbackCost : nil)
        guard let amount else { return nil }
        return LocaleStore.text("메시지 1개에 {n}크레딧").replacingOccurrences(of: "{n}", with: "\(amount)")
    }
}
