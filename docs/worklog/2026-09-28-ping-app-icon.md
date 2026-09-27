# Ping 앱 아이콘 적용

사용자가 제공한 원본 1254×1254 이미지에서 사방 51px씩 자른 1152×1152 편집본을 사용했다. 얼굴, 로고, 색감을 생성형 도구로 변경하지 않았으며 앞서 생성된 시안은 사용하지 않았다.

- iOS: 불투명 1024×1024 기본 AppIcon 교체. 이전 디자인의 dark/tinted 전용 이미지 제거, 시스템 외형 처리 사용.
- Android: 동일 이미지와 크림색 배경을 adaptive icon에 적용. 108dp 캔버스에서 16.666667% inset으로 기본 72dp 표시 영역에 원본을 배치. 기존 일반/원형 아이콘 참조 유지.
- iOS 시뮬레이터 빌드 성공 및 설치 후 홈 화면 확인.
- Android assembleDebug/bundleRelease 성공 및 기존 앱 데이터 유지 설치 후 원형 런처 아이콘 확인.
- Android 1.0.4 (5) AAB 재생성 및 jarsigner 검증 성공. Play Console 업로드는 하지 않음.
- AAB SHA256: `8005d87aaa4320361c40907cd6ac55d0704e0c336b4411ec746921bf695cc532`
- 로컬 확인 이미지: 저장소 상위 `artifacts/ping-icon/ios-home.png`, `android-launcher.png`.

## 앱 표시 이름 후속 수정

iOS CFBundleDisplayName과 Android app_name을 `핑 PING`으로 설정했다. 두 플랫폼 재빌드·설치 완료. AAB도 새 이름으로 재생성했고 위 SHA256을 갱신했다.
