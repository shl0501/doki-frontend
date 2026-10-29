import SwiftUI

extension View {
    /// "이 언어로는 아직 통화할 수 없어요" 안내. 통화 화면(서버 409)과 연결 전(프로필 `call_locales`)이 같은 안내를 쓴다.
    ///
    /// 바꿔 걸 언어가 있으면 그 언어로 바꾸고 거는 버튼을, 없으면 나가기만 둔다.
    /// 버튼을 누르면 `block` 은 알림이 닫히며 nil 이 된다 — 이어 걸 통화는 부르는 쪽이 따로 들고 있어야 한다.
    func callLanguageAlert(
        _ block: Binding<CallLanguageBlock?>,
        characterName: String,
        onSwitch: @escaping (_ appLocale: String) -> Void,
        onLeave: @escaping () -> Void
    ) -> some View {
        alert(
            LocaleStore.text("이 언어로는 아직 통화할 수 없어요"),
            isPresented: Binding(
                get: { block.wrappedValue != nil },
                set: { if !$0 { block.wrappedValue = nil } }
            ),
            presenting: block.wrappedValue
        ) { shown in
            if let target = CallVoiceLanguage.suggestion(from: shown.available) {
                Button(LocaleStore.text("{lang}(으)로 바꾸고 통화하기").replacingOccurrences(of: "{lang}", with: target.name)) {
                    onSwitch(target.appLocale)
                }
            }
            Button(LocaleStore.text("돌아가기"), role: .cancel) {
                onLeave()
            }
        } message: { shown in
            if let target = CallVoiceLanguage.suggestion(from: shown.available) {
                Text(LocaleStore.text("{name}은(는) 아직 지금 언어로 말하지 못해요. {lang}(으)로 바꾸면 바로 통화할 수 있어요.")
                    .replacingOccurrences(of: "{name}", with: characterName)
                    .replacingOccurrences(of: "{lang}", with: target.name))
            } else {
                Text(LocaleStore.text("{name}은(는) 아직 지금 언어로 말하지 못해요.")
                    .replacingOccurrences(of: "{name}", with: characterName))
            }
        }
    }
}
