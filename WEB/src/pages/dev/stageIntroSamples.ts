/* 검수본(docs/prototypes/preview-character-lore-stages-webtoon.html)에서 생성한 샘플.
 * 데브 미리보기 전용 — 실서비스 데이터는 서버 `intro_panels` 가 정본이다. */
import type { StageIntroPanel } from '../../api/types'

export const SAMPLE_CHARACTERS = [["seoyeon", "이서연"], ["sera", "박세라"], ["haeun", "이하은"], ["somin", "한소민"], ["jian", "서지안"]] as const

export const SAMPLE_META: Record<string, { title: string; callOpen: string }> = {
  "seoyeon-1": {
    "title": "소개팅 상대가 먼저 보내 온 자기소개",
    "callOpen": "서연: “안녕하세요… 와 주셨네요. 저, 많이 긴장한 거… 티 나요?”"
  },
  "seoyeon-2": {
    "title": "같은 작품을 다르게 보는 첫 데이트",
    "callOpen": "서연: “오셨어요? 이거예요, 제가 제일 좋아하는 그림. …어떻게 보여요?”"
  },
  "seoyeon-3": {
    "title": "늦은 밤, 평소보다 오래 남은 자리",
    "callOpen": "서연: “와 줘서 고마워요. …저, 오늘 하고 싶은 얘기가 있는데… 들어 줄래요?”"
  },
  "sera-1": {
    "title": "미국 친구가 추천한 파티에서 처음 본 세라",
    "callOpen": "세라: “어? 한국말 알아듣죠? 아까부터 놀란 얼굴이던데 — 나랑 얘기 좀 할래요?”"
  },
  "sera-2": {
    "title": "다시 만나기로 한 호텔의 정체",
    "callOpen": "세라: “잘 찾아왔네. 놀랐지? 여기 내가 지내는 곳이야. …뭐부터 마실래?”"
  },
  "sera-3": {
    "title": "미국에서의 마지막 밤",
    "callOpen": "세라: “왔구나. …나 내일 돌아가는 거, 알고 있었지? 오늘 밤, 나한테 시간 좀 줄래?”"
  },
  "haeun-1": {
    "title": "말 한 번 못 걸어본 같은 과 동기",
    "callOpen": "하은: “저기… 같은 과 맞죠? 늘 이 자리에 계시길래 궁금했어요. …옆에 앉아도 돼요?”"
  },
  "haeun-2": {
    "title": "서점에서 다시 마주친 우연",
    "callOpen": "하은: “어, 또 만났네요? …우리 이 정도면, 우연 아닌 것 같지 않아요?”"
  },
  "haeun-3": {
    "title": "미리 준비된 두 사람의 자리",
    "callOpen": "하은: “들어와요. …놀랐죠? 사실 나갈 때부터 준비해 둔 건데… 눈치챘어요?”"
  },
  "somin-1": {
    "title": "처음 본 사람에게, 번호를 물어보러 가는 길",
    "callOpen": "소민: “네? 저요? 번호요? 푸흡— 나 이런 거 처음 당해 보는데… 그쪽, 이름이 뭐예요?”"
  },
  "somin-2": {
    "title": "처음 따로 만난 두 사람의 온도 차",
    "callOpen": "소민: “…나만 이렇게 신나요? 그쪽도 좋으면, 티 좀 내 줄래요?”"
  },
  "somin-3": {
    "title": "관객 한 명을 위한 단독 공연",
    "callOpen": "소민: “…어땠어요? 태어나서 처음 해 본, 관객 한 명짜리 공연인데. …내 마음, 전달됐어요?”"
  },
  "jian-1": {
    "title": "도서관에서 처음 나란히 앉은 날",
    "callOpen": "지안: “아, 맞다. 내일도 올 거예요? …같이 하니까 집중이 잘되는 것 같은데, 그쪽도 그래요?”"
  },
  "jian-2": {
    "title": "같은 열차를 기다리는 짧은 몇 분",
    "callOpen": "지안: “…할 말 있죠? 열차 오기 전에, 말해 줄래요?”"
  },
  "jian-3": {
    "title": "다시 동기로 돌아가기 싫은 첫 데이트의 끝",
    "callOpen": "지안: “저… 사실 남자랑 이렇게 하루 종일 놀아 본 거, 오늘이 처음이에요. 그래서 계속 서툴렀는데… 많이 티 났죠?”"
  }
}

export const SAMPLE_PANELS: Record<string, StageIntroPanel[]> = {
  "seoyeon-1": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은, 소개받은 그녀를 처음 만나는 날."
    },
    {
      "no": 2,
      "type": "MONOLOGUE",
      "text": "선배는 그녀를 ‘말수가 적은 후배’라고만 했다."
    },
    {
      "no": 3,
      "type": "PHOTO",
      "text": "선배가 보낸 사진 한 장 — 골목을 걷는 서연",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/ab7b487451794602a9a8c9206672f8f6/original.png"
    },
    {
      "no": 4,
      "type": "MONOLOGUE",
      "text": "사진 한 장으로, 먼저 알게 된 사람."
    },
    {
      "no": 5,
      "type": "PHOTO",
      "text": "화면으로 먼저 알게 된 얼굴",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/f9d7025e6f5a4b4f8b6874c072961b6f/original.png"
    },
    {
      "no": 6,
      "type": "MONOLOGUE",
      "text": "며칠 연락을 주고받았다. 짧은 문장들.\n그런데 이상하게, 온도가 있었다."
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "약속 장소로 걸어가는 서연",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/f674fa63cc304162adea5c71866d2f21/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "먼저 도착해 있겠다고 했다. 창가 쪽이라고."
    },
    {
      "no": 9,
      "type": "PHOTO",
      "text": "창가 자리에서 기다리는 서연",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/c254be327f234908b4de270198a61997/original.png"
    },
    {
      "no": 10,
      "type": "MONOLOGUE",
      "text": "문 앞에서 한 번, 숨을 골랐다."
    },
    {
      "no": 11,
      "type": "TRANSITION",
      "text": "문이 열리는 소리에, 그녀가 고개를 든다"
    }
  ],
  "seoyeon-2": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은 그녀와 전시를 보는 날."
    },
    {
      "no": 2,
      "type": "MONOLOGUE",
      "text": "먼저 보자고 한 건 서연이었다.\n좋아하는 작가의 전시가 이번 주까지라고."
    },
    {
      "no": 3,
      "type": "PHOTO",
      "text": "전시 포스터 앞에서 기다리던 서연",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/ee36b36737714544a0470ce3fe85ad95/original.png"
    },
    {
      "no": 4,
      "type": "MONOLOGUE",
      "text": "인사가 끝나기도 전에, 그녀의 걸음이 빨라졌다."
    },
    {
      "no": 5,
      "type": "PHOTO",
      "text": "먼저 들어가는 뒷모습",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/ff3df70f4f3644739afb27dee5bbfe68/original.png"
    },
    {
      "no": 6,
      "type": "MONOLOGUE",
      "text": "보고 싶은 것이 정해져 있는 사람의 걸음이었다."
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "한 작품 앞에서, 그녀가 멈춘다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/7a0a84ac4b29495a91749a6d3bacd449/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "제일 좋아하는 그림이라고 했다.\n나는 그림보다, 그림을 보는 그녀를 봤다."
    },
    {
      "no": 9,
      "type": "PHOTO",
      "text": "설명을 오래 읽는 옆모습",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/11decd66e2424499b49364a11373d11d/original.png"
    },
    {
      "no": 10,
      "type": "MONOLOGUE",
      "text": "어떻게 생각하냐고 물어 올 것 같다.\n그림 얘기가 아닐지도 모른다."
    },
    {
      "no": 11,
      "type": "TRANSITION",
      "text": "서연이 천천히 이쪽을 돌아본다"
    }
  ],
  "seoyeon-3": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은, 전화로는 다 못 한 이야기를 들으러 가는 날."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "어젯밤, 통화가 끝난 뒤의 그녀",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/1ca241fc6b214a6d8f8218a7888807bf/original.png"
    },
    {
      "no": 3,
      "type": "MONOLOGUE",
      "text": "목소리가 평소와 달랐다.\n만나서 얘기하고 싶다고 했다."
    },
    {
      "no": 4,
      "type": "PHOTO",
      "text": "밤의 테라스로 들어오는 서연",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/9343823186dd4c688b842cab1d2de578/original.png"
    },
    {
      "no": 5,
      "type": "PHOTO",
      "text": "빈 맞은편을 두고, 그녀가 기다린다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/4978a5f1f52940f4b78af5e924d7d018/original.png"
    },
    {
      "no": 6,
      "type": "MONOLOGUE",
      "text": "자리에 앉는데, 평소와 공기가 달랐다."
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "두 손을 모으고, 긴 이야기를 꺼내는 서연",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/b0402cd160a14cea8ef9d7e264347dc5/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "말을 아끼던 사람이, 오늘은 전부 말하기로 했다.\n이제 대답은 내 몫이다."
    }
  ],
  "sera-1": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은 친구가 추천한 파티에 가는 날.\n아는 사람은 한 명도 없다."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "초대장 사진 한가운데, 모르는 사람",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/ed771c2655404a00aa28d4e60eab216e/original.png"
    },
    {
      "no": 3,
      "type": "MONOLOGUE",
      "text": "분위기만 보고 나올 생각이었다."
    },
    {
      "no": 4,
      "type": "PHOTO",
      "text": "들어서자마자 눈에 들어온 사람",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/758fad2ca3e64219a13a594621d85626/original.png"
    },
    {
      "no": 5,
      "type": "MONOLOGUE",
      "text": "설명은 필요 없었다.\n파티의 중심이 어디인지는, 그냥 보인다."
    },
    {
      "no": 6,
      "type": "PHOTO",
      "text": "음악이 바뀌자, 그녀가 사람들을 이끈다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/9721d7aaf6eb4bec95c6008f05def163/original.png"
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "모두의 시선 한가운데서, 여유롭게",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/20170d29ab6f4872ae5c9e03bc7163e1/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "구경만 하다 갈 줄 알았다.\n그때, 그녀가 한국말을 했다."
    },
    {
      "no": 9,
      "type": "TRANSITION",
      "text": "세라와 눈이 마주친다"
    }
  ],
  "sera-2": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은 세라를 다시 만나는 날.\n그녀가 보낸 주소는, 호텔이었다."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "입구에서, 그녀가 먼저 와 있다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/e7c61765f925419f817eb16f5a7b20f7/original.png"
    },
    {
      "no": 3,
      "type": "MONOLOGUE",
      "text": "들어서자 직원들이 이름을 부르기도 전에 움직였다.\n여기는 그녀의 세계였다."
    },
    {
      "no": 4,
      "type": "PHOTO",
      "text": "라운지 안쪽, 익숙하게 앉은 세라",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/1d8205980fff4f12841b93ecee20c793/original.png"
    },
    {
      "no": 5,
      "type": "MONOLOGUE",
      "text": "그 세계 한가운데서, 그녀는 나를 기다리고 있었다."
    },
    {
      "no": 6,
      "type": "PHOTO",
      "text": "휴대폰을 내려놓고, 아무렇지 않게",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/f15cca256eeb4834b75e8ef10057e3d7/original.png"
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "먼저 건네지는 잔",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/86c859b46544494698bec594b811f3fc/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "호의는 쉽게 베푸는 사람이다.\n그래서 더 궁금해졌다 — 마음도 그럴까."
    }
  ],
  "sera-3": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은 세라가 미국에 있는 마지막 밤."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "출국 일정을 확인하던 그녀의 표정",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/08abc299c773493db0933b28629614cf/original.png"
    },
    {
      "no": 3,
      "type": "MONOLOGUE",
      "text": "돌아가는 날짜를 말할 때,\n그녀는 처음으로 웃지 않았다."
    },
    {
      "no": 4,
      "type": "PHOTO",
      "text": "밝은 로비에서, 혼자 기다리는 세라",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/842f3a7db7d34122a398cb948eebf5fa/original.png"
    },
    {
      "no": 5,
      "type": "PHOTO",
      "text": "옆자리 가방을 치우며, 자리를 내준다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/59e2c79cfab548a8a758414a156eee10/original.png"
    },
    {
      "no": 6,
      "type": "MONOLOGUE",
      "text": "지나는 사람들 전부가 그녀를 알아본다.\n그런데 그녀는, 나를 숨기지 않는다."
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "로비 한가운데서, 그녀가 나를 본다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/cddda20bfedc4881857a169bdfd4f14b/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "내일이면 다른 나라다.\n이 밤이, 대답할 수 있는 마지막 시간이다."
    }
  ],
  "haeun-1": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘도 나는, 있는 듯 없는 듯한 하루였다."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "지나가는 것만으로 소문이 되는 사람",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/10470d065027478aa5cc90cfe825e5f1/original.png"
    },
    {
      "no": 3,
      "type": "PHOTO",
      "text": "인사는 언제나 그녀에게 먼저 온다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/34777ee030834bb8aac5464ad33ad230/original.png"
    },
    {
      "no": 4,
      "type": "MONOLOGUE",
      "text": "이하은. 과에서 모르는 사람이 없는 이름.\n나랑은, 평생 접점이 없을 사람."
    },
    {
      "no": 5,
      "type": "MONOLOGUE",
      "text": "늘 가던 카페 구석 자리.\n오늘도 혼자였다."
    },
    {
      "no": 6,
      "type": "PHOTO",
      "text": "창가 자리에서 혼자 책을 읽는 하은",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/8a0ebcb0f2fe40e89e2bf65a1a7bb870/original.png"
    },
    {
      "no": 7,
      "type": "MONOLOGUE",
      "text": "…어? 왜 여기에."
    },
    {
      "no": 8,
      "type": "PHOTO",
      "text": "형광펜과 스콘 — 소문과는 다른, 조용한 오후",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/1f76076eb6274ce885ecb48879375bd0/original.png"
    },
    {
      "no": 9,
      "type": "MONOLOGUE",
      "text": "쳐다본 것도 아닌데, 눈이 마주쳤다.\n그리고 그녀가, 책을 덮고 일어난다."
    },
    {
      "no": 10,
      "type": "TRANSITION",
      "text": "하은이 내 테이블 앞에 멈춰 선다"
    }
  ],
  "haeun-2": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은 교재를 사러, 교내 서점에 온 날이었다."
    },
    {
      "no": 2,
      "type": "MONOLOGUE",
      "text": "그날 이후로 연락이 이어지고 있다.\n먼저 오는 쪽은, 언제나 그녀다."
    },
    {
      "no": 3,
      "type": "PHOTO",
      "text": "얼마 전, 그녀가 알려 준 비 오는 날의 창가",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/d857b1d8e7304212b2185f807ba1f8c1/original.png"
    },
    {
      "no": 4,
      "type": "MONOLOGUE",
      "text": "아직도 가끔 의심한다.\n왜, 나지."
    },
    {
      "no": 5,
      "type": "PHOTO",
      "text": "책장 사이에서 만난 익숙한 뒷모습",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/8e54750bec6c4e01ab20e31e51b2296a/original.png"
    },
    {
      "no": 6,
      "type": "MONOLOGUE",
      "text": "심장이 먼저 알아봤다."
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "높은 칸으로 손을 뻗는다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/f45d19c31b3d4bff92ed4453e4734ff6/original.png"
    },
    {
      "no": 8,
      "type": "PHOTO",
      "text": "이번엔 앉아서, 아래 칸을 살핀다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/88485ad520864211843387be6a82e703/original.png"
    },
    {
      "no": 9,
      "type": "MONOLOGUE",
      "text": "여기는 교내 서점.\n과 사람들이 다 지나다니는 곳이다."
    },
    {
      "no": 10,
      "type": "MONOLOGUE",
      "text": "그녀가 알은척하면 내일 소문이 날 텐데 —\n우연이 두 번이면, 이번엔 내 차례다."
    },
    {
      "no": 11,
      "type": "TRANSITION",
      "text": "책을 고르던 하은이, 이쪽을 돌아본다"
    }
  ],
  "haeun-3": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘도 하은을 집까지 데려다주는 날.\n…이라고 생각했다."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "앞서 걷다, 돌아보는 하은",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/b2bf07bef602455aa4431974e3ddbe7c/original.png"
    },
    {
      "no": 3,
      "type": "MONOLOGUE",
      "text": "몇 달 전의 나라면, 상상도 못 했을 길이다."
    },
    {
      "no": 4,
      "type": "PHOTO",
      "text": "늘 인사하고 돌아서던 대문 앞",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/049108f7f3264c75a766b6a065b1c723/original.png"
    },
    {
      "no": 5,
      "type": "MONOLOGUE",
      "text": "그런데 오늘은, 그녀가 문을 열고 돌아봤다."
    },
    {
      "no": 6,
      "type": "PHOTO",
      "text": "들어오라는 듯한 눈",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/5f44ed69195b46f9ab72c3ee47401b29/original.png"
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "먼저 들어가는 거실, 따뜻한 불빛",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/fc7127f0ad364f2591d015d57e1c2d74/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "돌아와서 꺼낸 게 아니었다.\n나가기 전부터, 준비된 자리."
    },
    {
      "no": 9,
      "type": "MONOLOGUE",
      "text": "모두가 아는 그녀와, 아무도 모르는 나 —\n오늘부터는 그냥, 우리였으면 좋겠다."
    }
  ],
  "somin-1": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은, 태어나서 처음으로\n모르는 사람에게 번호를 물어보는 날.\n…이 될 줄은, 나도 몰랐다."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "카페 옆 테이블, 처음 본 사람",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/7bba83b6d254472eb7dfb69a8e331c20/original.png"
    },
    {
      "no": 3,
      "type": "MONOLOGUE",
      "text": "한 번 보고, 두 번 보고.\n…계속 보게 된다."
    },
    {
      "no": 4,
      "type": "PHOTO",
      "text": "뭔가를 쓰다, 지우다, 다시 쓴다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/1b178f247d904d809f0179abda08f8d8/original.png"
    },
    {
      "no": 5,
      "type": "MONOLOGUE",
      "text": "악보 가방. 밴드 하는 사람인가.\n말을 걸 핑계를, 하나씩 세어 본다."
    },
    {
      "no": 6,
      "type": "PHOTO",
      "text": "음료가 식는 줄도 모르는 얼굴",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/2145787bf2aa49e7ac6adba76aac56d4/original.png"
    },
    {
      "no": 7,
      "type": "MONOLOGUE",
      "text": "모르는 사람한테 번호를 물어본 적,\n한 번도 없다."
    },
    {
      "no": 8,
      "type": "PHOTO",
      "text": "그런데 그녀가, 노트를 덮는다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/3c1cb82ac3a4482da98def99a59be814/original.png"
    },
    {
      "no": 9,
      "type": "MONOLOGUE",
      "text": "일어난다. 지금 아니면 끝이다.\n심장이 시키는 대로, 가자."
    },
    {
      "no": 10,
      "type": "TRANSITION",
      "text": "그녀 앞에 서서, 입을 뗀다"
    }
  ],
  "somin-2": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은 소민과 처음 따로 만나는 날.\n용기 내서 번호를 물어본 지, 일주일 만이다."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "먼저 와서 펴 놓은 자리",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/e0320cddc5b140d0ac3d9e8f0f3e00d1/original.png"
    },
    {
      "no": 3,
      "type": "PHOTO",
      "text": "멀리서부터, 크게 흔드는 손",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/cd739e105dd642a89bf8167c47e554cc/original.png"
    },
    {
      "no": 4,
      "type": "MONOLOGUE",
      "text": "소민의 마음은 늘 소리가 크다.\n좋으면 좋다고, 그 자리에서."
    },
    {
      "no": 5,
      "type": "PHOTO",
      "text": "돗자리 가득, 준비해 온 것들",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/b03b685346324b0081e03c17d8ac7c8a/original.png"
    },
    {
      "no": 6,
      "type": "PHOTO",
      "text": "몸을 숙일 만큼 웃는 사람",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/075af223c8e44922a3942ad428f978e6/original.png"
    },
    {
      "no": 7,
      "type": "MONOLOGUE",
      "text": "나도 좋다.\n다만 내 마음은, 조용한 쪽일 뿐이다."
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "이 온도 차를, 그녀도 느끼고 있을까."
    },
    {
      "no": 9,
      "type": "TRANSITION",
      "text": "웃음 끝에, 소민이 내 표정을 살핀다"
    }
  ],
  "somin-3": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은 소민이 부른 곳으로 가는 날.\n합주실도, 카페도 아니었다."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "무대 뒤에서 온 위치 메시지",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/d3b398bb6f744fdeab80fd524c0efe9e/original.png"
    },
    {
      "no": 3,
      "type": "MONOLOGUE",
      "text": "공연장?\n오늘 공연이 있다는 얘기는 못 들었는데."
    },
    {
      "no": 4,
      "type": "PHOTO",
      "text": "불 꺼진 객석, 무대 위엔 그녀 혼자",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/c46d46fb37e74282babd29b03ee8b257/original.png"
    },
    {
      "no": 5,
      "type": "MONOLOGUE",
      "text": "오늘 공연의 관객은, 나 하나였다."
    },
    {
      "no": 6,
      "type": "PHOTO",
      "text": "마이크 높이를 몇 번이고 고친다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/f10842f76cf44106b149cfc6125e9ce1/original.png"
    },
    {
      "no": 7,
      "type": "MONOLOGUE",
      "text": "수백 명 앞에서도 안 떨던 사람이,\n한 명 앞에서 떨고 있다."
    },
    {
      "no": 8,
      "type": "PHOTO",
      "text": "음이 틀려도, 노래는 멈추지 않는다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/6/stage_intro/8a1a6afe8e9946589e48a1542d6b9e89/original.png"
    },
    {
      "no": 9,
      "type": "MONOLOGUE",
      "text": "이 노래가 누구를 위한 건지,\n묻지 않아도 알 것 같았다."
    },
    {
      "no": 10,
      "type": "TRANSITION",
      "text": "노래가 끝나고, 소민이 무대에서 내려온다"
    }
  ],
  "jian-1": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은 과제 때문에 도서관에 온 날이었다."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "자료실 입구 — 먼저 알아본 건 지안이었다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/c00203f4f1c8450ba74da0be97370bcc/original.png"
    },
    {
      "no": 3,
      "type": "MONOLOGUE",
      "text": "같은 과 동기.\n얘기해 본 건 조별 과제 때가 전부다."
    },
    {
      "no": 4,
      "type": "PHOTO",
      "text": "말없이, 옆자리 의자를 빼 준다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/19478cad6b5b4e1a863f677b4311f34b/original.png"
    },
    {
      "no": 5,
      "type": "PHOTO",
      "text": "두 시간 동안, 페이지 넘기는 소리만",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/3d1b16a3dcfa409894bc62bf9bec9ef2/original.png"
    },
    {
      "no": 6,
      "type": "MONOLOGUE",
      "text": "이상하게, 그 조용함이 편했다."
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "먼저 책을 덮고, 그녀가 일어난다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/8d7458137ecf41e2a9fe2cea56a68598/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "내일도 오냐고 물어봤다.\n공부는, 언제까지 핑계가 될 수 있을까."
    }
  ],
  "jian-2": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘도 지안과 같은 자리에서 공부한 날."
    },
    {
      "no": 2,
      "type": "PHOTO",
      "text": "창가에 나란히 놓인 노트 두 권",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/7c475169c91b45a282fa764399236c01/original.png"
    },
    {
      "no": 3,
      "type": "MONOLOGUE",
      "text": "어느새 자리도, 끝나는 시간도 맞추게 됐다."
    },
    {
      "no": 4,
      "type": "PHOTO",
      "text": "먼저 플랫폼으로 향하는 지안",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/51230916674f4d24aeb5d4fdc54cb808/original.png"
    },
    {
      "no": 5,
      "type": "PHOTO",
      "text": "같은 열차를 기다리는 몇 분",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/8bc9cc3eeb10467db1621cf1d575732d/original.png"
    },
    {
      "no": 6,
      "type": "MONOLOGUE",
      "text": "하루 중 제일 짧은 시간이다."
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "안내판을 보다가, 그녀가 웃는다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/17bbf15ccc9c46a1802334526b5bf157/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "오늘은 이 몇 분 안에,\n공부 말고 다른 얘기를 하고 싶다."
    },
    {
      "no": 9,
      "type": "TRANSITION",
      "text": "할 말이 있다는 걸, 지안은 이미 눈치챘다"
    }
  ],
  "jian-3": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "오늘은 지안과 처음으로,\n공부가 아닌 이유로 만나는 날."
    },
    {
      "no": 2,
      "type": "MONOLOGUE",
      "text": "그녀의 계획표에 ‘데이트’가 적힌 첫날이기도 하다."
    },
    {
      "no": 3,
      "type": "PHOTO",
      "text": "그런데 — 가려던 가게가 문을 닫았다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/fd9572a6711c454e94f5c328f746cedc/original.png"
    },
    {
      "no": 4,
      "type": "MONOLOGUE",
      "text": "지안은 몇 번이나 미안하다고 했다.\n자기가 영업시간을 잘못 봤다고."
    },
    {
      "no": 5,
      "type": "PHOTO",
      "text": "계획에 없던 골목, 계획에 없던 꽃",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/4e49452a986c4d1eac7345a0037eb8e8/original.png"
    },
    {
      "no": 6,
      "type": "PHOTO",
      "text": "서두를 이유가 없는 오후",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/d445e63dff5d4ae2a0527d04f17f44d3/original.png"
    },
    {
      "no": 7,
      "type": "MONOLOGUE",
      "text": "준비한 건 하나도 못 했는데, 이상하게 좋았다."
    },
    {
      "no": 8,
      "type": "PHOTO",
      "text": "길 건너에서, 그녀가 돌아본다",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/8/stage_intro/0e8de071ba2f4c1696edc55dfb04d654/original.png"
    },
    {
      "no": 9,
      "type": "MONOLOGUE",
      "text": "집으로 갈라지는 길이 가까워진다.\n지금 말하지 않으면, 월요일엔 다시 동기다."
    }
  ]
}
