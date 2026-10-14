# 통화 카메라 관찰 모델

`src/main/assets` 의 파일과 출처. 바꿀 때는 이 표와 체크섬을 함께 고친다.

| 파일 | 출처 | SHA-256 |
| --- | --- | --- |
| `hand_landmarker.task` | Google MediaPipe 공식 `hand_landmarker/float16/1` (https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/1/hand_landmarker.task) | `fbc2a30080c3c557093b5ddfc334698132eb341044ccee322ccf8bcf3607cde1` |
| `face_landmarker.task` | Google MediaPipe 공식 `face_landmarker/float16/1` (https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task) | `64184e229b263107bc2b804c6625db1341ff2bb731874b0bcc2fe6544e0bc9ff` |
| `pose_landmarker_lite.task` | Google MediaPipe 공식 `pose_landmarker_lite/float16/1` (https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_lite/float16/1/pose_landmarker_lite.task) | `59929e1d1ee95287735ddd833b19cf4ac46d29bc7afddbbf6753c459690d574a` |
| `hand_gesture_v2.json` | ondevice-observation-handoff `android-lab/src/main/assets/hand_model_mediapipe_v2_candidate.json` (2026-10-13) | `f84b0cbb37b4f5dc468808ad950a1cfc39e5d9e51e5d48c7e7c1bfe8aad1a4c2` |
| `face_expression_v2.json` | ondevice-observation-handoff `android-lab/src/main/assets/face_model_mediapipe_v2_candidate.json` (2026-10-13) | `5ade93372a29310e792c6076ebe2783a4ecf278bb6a4e73879907855b3493b28` |
| `hand_pair_v1.json` | `training/pair_train.py` 로 학습(HaGRID v2 공개 사진의 MediaPipe 좌표, 사람 단위 5겹 교차 검증 평균 99.6%) | 학습할 때마다 바뀜 |
| `siglip2_b16_image_int8.onnx` | open_clip `ViT-B-16-SigLIP2/webli` 이미지 인코더를 ONNX(opset 17)로 내보내고 onnxruntime 동적 int8 양자화. iOS Core ML 8비트와 같은 가중치 — 사진 40장에서 코사인 평균 0.977, 상황 판정 일치 39/40 | `2174ff1276d0414b208065c5ec8eed24673ed1cfd2d733c95c319a693cc44989` |
| `scene_words.json` · `tongue_model.json` | iOS 앱 번들(`IOS/dokilabs/Observation/Models`)과 같은 파일 | iOS 와 같음 |
| `animal_words.json` | SigLIP2 문장 인코더로 만든 고양이·강아지 문장 임베딩(학습 없음). iOS 는 Apple 동물 인식을 쓴다. 문턱은 반려동물 66장·셀카 189장에서 셀카 헛짚음 1.6%, 맞힘 65% | `cec5eb8eb15f17bef505ae505406323790cae086e2e8b1e4369a0bbebab9f48d` |

## 상태

두 분류기(`*_v2.json`)는 **시험 모델**이다. 공개 사진·AI 라벨로 학습했고 실제 폰 영상 정확도는 아직 재지 않았다
(인수인계: `ondevice-observation-handoff/docs/ondevice-observation/2026-10-13-android-product-integration.md`).
그래서 앱은 서버 설정 `android.call.camera_observation` 이 `true` 이거나 디버그 빌드일 때만 카메라 버튼을 띄운다.

실제 폰 라벨 자료로 재학습·검증한 모델이 나오면 같은 이름으로 바꾸고 위 표를 고친다. MediaPipe `.task` 는
분류기가 학습한 좌표·blendshape 와 맞아야 하므로 분류기를 다시 학습하지 않는 한 버전을 올리지 않는다.
