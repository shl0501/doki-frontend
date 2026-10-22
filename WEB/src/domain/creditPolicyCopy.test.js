import assert from 'node:assert/strict'
import test from 'node:test'

import { creditPolicyCopy as build } from './creditPolicyCopy.ts'
import { translate } from '../i18n/locale.ts'

const creditPolicyCopy = (locale, months, days) => build((key, params) => translate(locale, key, params), months, days)

// 폴백(12개월·7일)에서는 예전 번역 문구와 글자 그대로 같아야 한다.
test('폴백 값은 예전 네 언어 문구와 같다', () => {
  assert.deepEqual(creditPolicyCopy('ko-KR', 12, 7), {
    validity: '결제일로부터 1년 (이후 소멸)',
    expiry: '충전한 크레딧은 결제한 시점부터 1년 이내에 사용할 수 있으며, 기간 안에 사용하지 않은 크레딧은 소멸됩니다.',
    refund: '사용하지 않은 크레딧은 구매 후 7일 이내 전액 환불되며, 일부 사용한 경우 사용분을 공제하고 환불됩니다.',
  })
  assert.deepEqual(creditPolicyCopy('en-US', 12, 7), {
    validity: 'One year from payment (expires afterwards)',
    expiry: 'Purchased credits can be used within one year of payment. Credits not used within that period expire.',
    refund: 'Unused credits are fully refundable within 7 days of purchase. If partly used, the used portion is deducted from the refund.',
  })
  assert.deepEqual(creditPolicyCopy('ja-JP', 12, 7), {
    validity: '決済日から1年(以後失効)',
    expiry: '購入したクレジットは決済時点から1年以内にご利用いただけます。期間内に使用されなかったクレジットは失効します。',
    refund: '未使用のクレジットは購入後7日以内であれば全額返金されます。一部使用した場合は使用分を差し引いて返金されます。',
  })
  assert.deepEqual(creditPolicyCopy('hi-IN', 12, 7), {
    validity: 'भुगतान से एक वर्ष (इसके बाद समाप्त)',
    expiry: 'खरीदे गए क्रेडिट भुगतान से एक वर्ष के भीतर इस्तेमाल किए जा सकते हैं। इस अवधि में इस्तेमाल न किए गए क्रेडिट समाप्त हो जाते हैं।',
    refund: 'इस्तेमाल न किए गए क्रेडिट पर खरीद के 7 दिनों के भीतर पूरा रिफंड मिलेगा। कुछ क्रेडिट इस्तेमाल होने पर उनके मूल्य को रिफंड से घटाया जाता है।',
  })
})

test('서버 값이 바뀌면 기간이 따라 바뀐다', () => {
  assert.equal(creditPolicyCopy('ko-KR', 6, 14).validity, '결제일로부터 6개월 (이후 소멸)')
  assert.match(creditPolicyCopy('ko-KR', 24, 14).expiry, /2년 이내/)
  assert.match(creditPolicyCopy('ko-KR', 6, 14).refund, /14일 이내/)
  assert.equal(creditPolicyCopy('en-US', 6, 14).validity, '6 months from payment (expires afterwards)')
  assert.match(creditPolicyCopy('en-US', 24, 3).refund, /within 3 days/)
  assert.equal(creditPolicyCopy('ja-JP', 6, 7).validity, '決済日から6か月(以後失効)')
  assert.equal(creditPolicyCopy('hi-IN', 24, 7).validity, 'भुगतान से 2 वर्ष (इसके बाद समाप्त)')
})
