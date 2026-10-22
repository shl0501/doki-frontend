import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
import { korean } from './locale.ko.ts'
import { english } from './locale.en.ts'
import { hindi } from './locale.hi.ts'
import { japanese } from './locale.ja.ts'
import { spanish } from './locale.es.ts'
import { withParticle } from '../domain/korean.ts'

// Evaluate the locale module with a browser stub to exercise persistence and language detection.
// Imports are stripped, so the dictionaries and helpers they would bring in are injected into the context.
function app(language = 'hi-IN', saved) {
  const storage = new Map(saved ? [['dokilabs.locale', saved]] : [])
  const events = []
  const context = {
    korean, english, hindi, spanish, japanese, withParticle, exports: {}, navigator: { language },
    document: { documentElement: { lang: '' } },
    CustomEvent: function CustomEvent(type, init) { return { type, detail: init.detail } },
    window: {
      localStorage: { getItem: k => storage.get(k) ?? null, setItem: (k, v) => storage.set(k, v) },
      dispatchEvent: event => events.push(event),
    },
  }
  const source = readFileSync(new URL('./locale.ts', import.meta.url), 'utf8')
    .replace(/^import .*$/gm, '')
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText, context)
  return { ...context.exports, english, context, events, storage }
}

test('Hindi browser detection, persistence and switching preserve existing languages', () => {
  const state = app('hi-IN')
  assert.equal(state.detectLocale(), 'hi-IN')
  state.setLocale('hi-IN')
  assert.equal(state.storage.get('dokilabs.locale'), 'hi-IN')
  assert.equal(state.context.document.documentElement.lang, 'hi')
  assert.equal(state.events[0].detail, 'hi-IN')
  assert.equal(state.localeLabel('hi-IN'), 'हिन्दी')
  assert.equal(app('hi', 'en-US').detectLocale(), 'en-US')
  assert.equal(app('hi', 'invalid').detectLocale(), 'hi-IN')
  assert.equal(app('ko-KR').detectLocale(), 'ko-KR')
  assert.equal(app('ja-JP').detectLocale(), 'ja-JP')
  assert.equal(app('fr-FR').detectLocale(), 'en-US')
})

// 키 집합·자리표시자·줄바꿈·한글 누출은 keyCoverage.test.js 가 다섯 사전 모두에 대해 막는다.
test('Hindi translations are looked up as-is and written in Devanagari', () => {
  const state = app()
  for (const [key, value] of Object.entries(hindi)) {
    assert.equal(state.translate('hi-IN', key), value)
    // \ud0ed \uc774\ub984 MY \ub294 \ubaa8\ub4e0 \uc5b8\uc5b4\uc5d0\uc11c \ub77c\ud2f4 \uae00\uc790 \uadf8\ub300\ub85c\ub2e4.
    // MBTI 는 고유한 약어라 모든 언어에서 라틴 글자 그대로다.
    if (state.english[key] && key !== 'nav.my' && key !== 'profile.fact.mbti') assert.ok(/[\u0900-\u097f]/.test(value), key)
  }
  assert.equal(state.translate('hi-IN', 'unknown-key'), 'unknown-key')
  assert.equal(state.translate('en-US', 'nav.home'), 'Home')
  assert.equal(state.translate('ko-KR', 'nav.home'), '홈')
})

test('Native Hindi resources preserve English/iOS and Japanese/Android key coverage', () => {
  function quotedPairs(source, separator) {
    const pattern = new RegExp(`"((?:[^"\\\\]|\\\\.)*)"\\s*${separator}\\s*"((?:[^"\\\\]|\\\\.)*)"`, 'g')
    return Object.fromEntries([...source.matchAll(pattern)].map(([, key, value]) => [
      JSON.parse(`"${key.replaceAll('\\$', '$')}"`),
      JSON.parse(`"${value.replaceAll('\\$', '$')}"`),
    ]))
  }
  const root = new URL('../../../', import.meta.url)
  const read = path => readFileSync(new URL(path, root), 'utf8')
  const englishIOS = quotedPairs(read('IOS/dokilabs/en.lproj/Localizable.strings'), '=')
  const hindiIOS = quotedPairs(read('IOS/dokilabs/hi.lproj/Localizable.strings'), '=')
  for (const key of Object.keys(englishIOS)) assert.ok(Object.hasOwn(hindiIOS, key), key)
  const androidPath = 'AND/app/src/main/java/com/dokilabs/android/data/'
  const japaneseAndroid = quotedPairs(read(`${androidPath}JapaneseTranslations.kt`), 'to')
  const hindiAndroid = quotedPairs(read(`${androidPath}HindiTranslations.kt`), 'to')
  for (const key of Object.keys(japaneseAndroid)) assert.ok(Object.hasOwn(hindiAndroid, key), key)
  assert.equal(hindiAndroid.ko, 'hi') // Existing callers also use this entry as a language marker.
  for (const map of [hindiIOS, hindiAndroid]) {
    for (const [key, value] of Object.entries(map)) {
      if (key === 'ko') continue
      assert.ok(/[\u0900-\u097f]/.test(value), key)
      assert.ok(!/[가-힣]/.test(value), key)
    }
  }
  for (const [key, value] of Object.entries(englishIOS)) {
    const placeholders = text => text.match(/%(?:\d+\$)?[@dif]|\$\{[^}]+\}/g) ?? []
    assert.deepEqual(placeholders(hindiIOS[key]), placeholders(value), key)
    assert.equal((hindiIOS[key].match(/\n/g) ?? []).length, (value.match(/\n/g) ?? []).length, key)
  }
})

test('Spanish detection and lookup', () => {
  const state = app('es-MX')
  assert.equal(state.detectLocale(), 'es-ES')
  assert.equal(state.localeLabel('es-ES'), 'Español')
  for (const [key, value] of Object.entries(spanish)) assert.equal(state.translate('es-ES', key), value)
})

test('format fills params, picks Korean particles and leaves unknown tokens visible', () => {
  const { format, translate } = app('ko-KR')
  assert.equal(format('{n}일', { n: 3 }), '3일')
  assert.equal(format('{name|이|가} 왔어요', { name: '유이' }), '유이가 왔어요')
  assert.equal(format('{name|이|가} 왔어요', { name: '한소민' }), '한소민이 왔어요')
  assert.equal(format('{lang|으로|로} 바꾸기', { lang: '영어' }), '영어로 바꾸기')
  assert.equal(format('{name} · {missing}', { name: 'A' }), 'A · {missing}')
  assert.equal(format('{name|이|가}'), '{name|이|가}')
  assert.equal(translate('ko-KR', 'callLanguage.switch', { lang: '일본어' }), '일본어로 바꾸고 통화하기')
  assert.equal(translate('en-US', 'attendance.day', { n: 2 }), 'Day 2')
})
