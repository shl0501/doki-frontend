# 윤서아 캐릭터 시안

- [미리보기](preview.html): 프로필과 3단계 이야기를 보는 독립 HTML.
- [캐릭터 데이터](character.json): 프로필, 말투, 관계 변화, 단계별 설정과 첫 대사.
- [프로필 이미지](portrait-v1.png): 생성형 이미지 시안. 생성에는 built-in imagegen을 사용했고 전체 프롬프트는 [portrait-prompt.txt](portrait-prompt.txt)에 있다.
- 웹 앱 탐색 카드 목록의 첫 카드와 `웹에서 먼저 만나는 새 캐릭터` 버튼에서 `/web-characters/yoon-seoa` 소개 화면으로 이동한다. iOS와 Android에는 이 카드와 화면이 없다.

이 디렉터리는 저작 시안이고 웹에는 소개만 연결되어 있다. 제품은 서버의 `characterUid`와 `chapterUid`를 원장에 먼저 발급해야 하며, 이 파일은 임의 UID를 만들거나 실제 캐릭터 목록에 추가하지 않는다. 앱에서 통화할 수 있으려면 chat-svc의 챕터 콘텐츠 발행, 프로필 미디어 업로드, 음성·영상 자산, 서버의 `chatReady` 검증과 활성화가 이어져야 한다. 초안의 `audienceRating`은 `ALL`이다.
