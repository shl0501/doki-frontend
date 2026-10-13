import type { ExploreCharacter } from '../../api/types'
import portrait from '../../../../docs/character-proposals/yoon-seoa/portrait-v1.png'

/** The negative ID is local to the web deck and must never be sent to the API. */
export const YOON_SEOA_PREVIEW_ID = -1
export const YOON_SEOA_PREVIEW_PATH = '/web-characters/yoon-seoa'

export const yoonSeoaPreview: ExploreCharacter = {
  id: YOON_SEOA_PREVIEW_ID,
  audience_rating: 'ALL',
  name: '윤서아',
  handle: 'yoon-seoa-preview',
  gender: 'female',
  age: '27',
  job: '카페 저녁 마감조',
  height: null,
  description: '늘 같은 메뉴 말고, 오늘의 선택을 물어봐 줘요.',
  hobby: '로스팅 실습',
  likes: null,
  tmi: null,
  profile_video_url: null,
  profile_photo_url: portrait,
  tags: ['카페', '로스팅', '웹 미리보기'],
  call_enabled: false,
}
