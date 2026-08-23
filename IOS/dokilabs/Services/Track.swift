import FirebaseAnalytics
import Foundation

/// 사용자가 무엇을 했는지 남긴다. Firebase 콘솔 → Analytics 에서 본다.
///
/// `AppTrace` 와 목적이 다르다 — 저건 "코드가 어디까지 갔나"(진단), 이건 "사람이 뭘 눌렀나"(행동).
/// 그래서 이름도 개발자 말이 아니라 제품 말로 짓는다: `call_start`, `confess` 처럼.
///
/// 규칙 두 가지만 지키면 된다.
/// - 이름은 영문 소문자·숫자·밑줄, 40자 이내. `firebase_`/`google_`/`ga_` 로 시작하면 안 된다.
/// - 값은 문자열 100자·숫자만 받는다. 개인정보는 넣지 않는다(캐릭터 id 는 우리 것이라 무방).
enum Track {
    static func event(_ name: String, _ params: [String: Any] = [:]) {
        Analytics.logEvent(name, parameters: params.isEmpty ? nil : params)
    }

    // MARK: - 탐색

    /// 카드를 넘겼다. `direction` 은 like / pass / hold.
    static func swipe(_ direction: String, characterID: String) {
        event("explore_swipe", ["direction": direction, "character_id": characterID])
    }

    static func like(characterID: String, liked: Bool) {
        event("character_like", ["character_id": characterID, "liked": liked ? 1 : 0])
    }

    static func openProfile(characterID: String, from: String) {
        event("profile_open", ["character_id": characterID, "from": from])
    }

    // MARK: - 통화 (핵심 퍼널)

    static func callStart(characterID: String, stage: Int) {
        event("call_start", ["character_id": characterID, "stage": stage])
    }

    /// 통화 중 메시지 한 통. `turn` 으로 몇 번째에서 이탈하는지가 보인다.
    static func callMessage(characterID: String, turn: Int) {
        event("call_message", ["character_id": characterID, "turn": turn])
    }

    /// 특별 영상 재생. 어떤 행동이 실제로 쓰이는지 — 17개를 다 만들 가치가 있는지 판단할 근거다.
    static func callAction(characterID: String, label: String) {
        event("call_action", ["character_id": characterID, "action": label])
    }

    static func confess(characterID: String, turn: Int) {
        event("confess", ["character_id": characterID, "turn": turn])
    }

    static func callResult(characterID: String, success: Bool, turns: Int) {
        event("call_result", [
            "character_id": characterID,
            "result": success ? "success" : "fail",
            "turns": turns,
        ])
    }

    // MARK: - 콘텐츠

    static func shortsPlay(shortsID: Int, characterID: String) {
        event("shorts_play", ["shorts_id": shortsID, "character_id": characterID])
    }

    // MARK: - 과금

    static func morningCall(characterID: String, subscribed: Bool) {
        event("morning_call", ["character_id": characterID, "subscribed": subscribed ? 1 : 0])
    }

    static func openPlans(from: String) {
        event("plans_open", ["from": from])
    }
}
