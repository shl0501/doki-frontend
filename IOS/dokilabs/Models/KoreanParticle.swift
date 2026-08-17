import Foundation

extension String {
    /// 앞말의 받침 유무에 맞는 조사를 붙인다.
    ///
    /// 캐릭터 이름은 서버가 주는 값이라 "유이"처럼 받침이 없을 수도, "한소민"처럼 있을 수도 있다.
    /// 문장에 조사를 박아 두면 한쪽이 반드시 틀린다 — "유이이 먼저 전화를 걸어요"가 그 예다.
    ///
    ///     "유이".withParticle("이", "가")    // "유이가"
    ///     "한소민".withParticle("이", "가")  // "한소민이"
    ///
    /// - Parameters:
    ///   - withFinal: 받침이 있을 때 붙일 조사(이/은/을/과).
    ///   - withoutFinal: 받침이 없을 때 붙일 조사(가/는/를/와).
    func withParticle(_ withFinal: String, _ withoutFinal: String) -> String {
        guard let last = unicodeScalars.last else { return self }
        // 한글 음절 영역 밖(영문·숫자 등)은 판단할 근거가 없다. 받침 없는 쪽으로 읽는 편이
        // 어색함이 덜하다("Vivian가"보다 "Vivian이"가 더 튄다).
        guard (0xAC00 ... 0xD7A3).contains(last.value) else { return self + withoutFinal }
        // 음절 = ((초성 * 21) + 중성) * 28 + 종성. 나머지가 0이면 종성이 없다.
        return self + ((last.value - 0xAC00) % 28 == 0 ? withoutFinal : withFinal)
    }
}
