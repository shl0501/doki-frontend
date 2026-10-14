import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
import { hindi } from './locale.hi.ts'
import { spanish } from './locale.es.ts'

// Evaluate the locale module with a browser stub to exercise persistence and language detection.
function app(language = 'hi-IN', saved) {
  const storage = new Map(saved ? [['dokilabs.locale', saved]] : [])
  const events = []
  const context = {
    hindi, spanish, japanese: {}, exports: {}, navigator: { language },
    document: { documentElement: { lang: '' } },
    CustomEvent: function CustomEvent(type, init) { return { type, detail: init.detail } },
    window: {
      localStorage: { getItem: k => storage.get(k) ?? null, setItem: (k, v) => storage.set(k, v) },
      dispatchEvent: event => events.push(event),
    },
  }
  const source = readFileSync(new URL('./locale.ts', import.meta.url), 'utf8')
    .replace(/^import .*$/gm, '') + '\nexport { english };'
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText, context)
  return { ...context.exports, context, events, storage }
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

test('Hindi translations cover every English key and never expose Korean values', () => {
  const state = app()
  assert.deepEqual(Object.keys(hindi).sort(), Object.keys(state.english).sort())
  for (const [key, value] of Object.entries(hindi)) {
    assert.equal(state.translate('hi-IN', key), value)
    assert.ok(!/[가-힣]/.test(value), key)
    if (state.english[key]) assert.ok(/[\u0900-\u097f]/.test(value), key)
  }
  assert.equal(state.translate('hi-IN', 'unknown-key'), 'unknown-key')
  assert.equal(state.translate('en-US', '홈'), 'Home')
  assert.equal(state.translate('ko-KR', '홈'), '홈')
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

test('Spanish detection, coverage, placeholders and no Korean leakage', () => {
  const state = app('es-MX')
  assert.equal(state.detectLocale(), 'es-ES')
  assert.equal(state.localeLabel('es-ES'), 'Español')
  assert.deepEqual(Object.keys(spanish).sort(), Object.keys(state.english).sort())
  const placeholders = text => (text.match(/\{[a-zA-Z_]+\}/g) ?? []).sort()
  for (const [key, value] of Object.entries(spanish)) {
    assert.equal(state.translate('es-ES', key), value)
    assert.ok(!/[가-힣]/.test(value), key)
    assert.deepEqual(placeholders(value), placeholders(state.english[key]), key)
    assert.equal((value.match(/\n/g) ?? []).length, (state.english[key].match(/\n/g) ?? []).length, key)
  }
})
