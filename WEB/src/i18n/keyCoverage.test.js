import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, join, relative } from 'node:path'
import ts from 'typescript'
import { SEMANTIC_KEY } from './locale.ts'
import { korean } from './locale.ko.ts'
import { english } from './locale.en.ts'
import { hindi } from './locale.hi.ts'
import { japanese } from './locale.ja.ts'
import { spanish } from './locale.es.ts'
import { SERVER_ERROR_KEYS } from '../domain/serverErrorMessage.ts'
import { WEB_LIMIT_KEYS } from '../domain/webDailyLimit.ts'
import { APP_ONLY_KEYS } from '../domain/appOnlyFeature.ts'
import { REPORT_REASON_KEYS } from '../domain/reportReasons.ts'
import { ACTION_CATEGORY_KEYS } from '../domain/callActionCategory.ts'
import { ACTION_ACCESS_KEYS } from '../domain/callActionAccess.ts'
import { MISSION_KEYS } from '../domain/callMission.ts'
import { STAGE_LABEL_KEYS } from '../domain/callStage.ts'
import { PROFILE_FACT_KEYS } from '../domain/profileCard.ts'
import { CREDIT_POLICY_KEYS } from '../domain/creditPolicyCopy.ts'
import { TERMS_KEYS } from '../domain/termsDocuments.ts'
import { BUSINESS_KEYS } from '../domain/businessInfo.ts'
import { PROFILE_FAILURE_KEYS } from '../domain/profileAccess.ts'
import { PLAN_KEYS, SETTINGS_KEYS } from '../config/sampleData.ts'
import { CHAT_LOCKED_TOAST } from '../config/constants.ts'
import { LANDING_BANNER_KEYS } from '../domain/landingBanners.ts'

// 설계서(docs/superpowers/specs/2026-10-22-i18n-semantic-keys-design.md) 규칙 5 — 테스트가 막는 것:
//  (a) 화면이 부르는 키는 의미 키 꼴이다(한글·공백 금지)
//  (b) 그 키가 다섯 사전에 모두 있다
//  (c) 다섯 사전의 키 집합이 같다
//  (d) 키마다 자리표시자 집합(`|…` 조사 토큰을 뗀 id)과 줄바꿈 수가 다섯 언어에서 같다
//  (e) 한국어 외 사전 값에 한글이 없다
// 화면 키는 t('…') / translate(…, '…') 의 문자열 그대로의 인자(t(cond ? 'a' : 'b') 갈래 포함)와, 변수로 넘기는 키를
// 정의한 모듈이 내보낸 `*_KEYS` 목록에서 모은다.
const here = dirname(fileURLToPath(import.meta.url))
const srcRoot = join(here, '..')

function sourceFiles(dir) {
  const files = []
  for (const name of readdirSync(dir)) {
    const path = join(dir, name)
    if (statSync(path).isDirectory()) {
      // i18n 은 사전 자체, pages/dev 는 개발용 미리보기 화면이다.
      if (path === here || path === join(srcRoot, 'pages', 'dev')) continue
      files.push(...sourceFiles(path))
    } else if (/\.tsx?$/.test(name)) files.push(path)
  }
  return files
}

/** t(…) 인자 안에서 갈래(삼항·괄호·||·??)를 따라 문자열 그대로의 키를 모은다. */
function literalKeys(expression, out) {
  if (ts.isStringLiteral(expression) || ts.isNoSubstitutionTemplateLiteral(expression)) out.push(expression.text)
  else if (ts.isParenthesizedExpression(expression)) literalKeys(expression.expression, out)
  else if (ts.isConditionalExpression(expression)) {
    literalKeys(expression.whenTrue, out)
    literalKeys(expression.whenFalse, out)
  } else if (ts.isBinaryExpression(expression) && ['||', '??'].includes(expression.operatorToken.getText())) {
    literalKeys(expression.left, out)
    literalKeys(expression.right, out)
  }
}

function usedKeys() {
  const used = new Map()
  for (const file of sourceFiles(srcRoot)) {
    const text = readFileSync(file, 'utf8')
    const source = ts.createSourceFile(file, text, ts.ScriptTarget.Latest, true, file.endsWith('x') ? ts.ScriptKind.TSX : ts.ScriptKind.TS)
    const visit = (node) => {
      if (ts.isCallExpression(node)) {
        const callee = node.expression.getText()
        // localized 는 API 계층이 t 대신 쓰는 같은 번역 함수다.
        const argument = ['t', 'localized'].includes(callee)
          ? node.arguments[0]
          : callee === 'translate' ? node.arguments[1] : undefined
        if (argument) {
          const keys = []
          literalKeys(argument, keys)
          for (const key of keys) if (key.length > 0 && !used.has(key)) used.set(key, relative(srcRoot, file))
        }
      }
      ts.forEachChild(node, visit)
    }
    visit(source)
  }
  return used
}

/** 변수로 건너가 t() 에 닿는 키 — 정의한 모듈이 내보낸 키 목록을 펼친다. */
function variableKeys() {
  return [
    ...SERVER_ERROR_KEYS,
    ...WEB_LIMIT_KEYS,
    ...APP_ONLY_KEYS,
    ...REPORT_REASON_KEYS,
    ...ACTION_CATEGORY_KEYS,
    ...ACTION_ACCESS_KEYS,
    ...MISSION_KEYS,
    ...STAGE_LABEL_KEYS,
    ...PROFILE_FACT_KEYS,
    ...CREDIT_POLICY_KEYS,
    ...TERMS_KEYS,
    ...BUSINESS_KEYS,
    ...PROFILE_FAILURE_KEYS,
    ...SETTINGS_KEYS,
    ...PLAN_KEYS,
    ...LANDING_BANNER_KEYS,
    CHAT_LOCKED_TOAST,
  ]
}

const dictionaries = { korean, english, japanese, hindi, spanish }

/** 한국어 외 사전 값에 한글이 있어도 되는 키와 그 까닭. 지금은 없다(언어 이름 '한국어' 는 사전 밖 `localeLabel` 이 그린다). */
const HANGUL_ALLOWED = new Map([])

function allKeys() {
  const keys = new Map(usedKeys())
  for (const key of variableKeys()) if (!keys.has(key)) keys.set(key, '*_KEYS')
  return keys
}

test('(a) 화면이 부르는 번역 키는 전부 의미 키 꼴이다', () => {
  const keys = allKeys()
  assert.ok(keys.size > 300, `키를 거의 못 찾았다(${keys.size}) — 수집 규칙이 깨졌다`)
  const offenders = [...keys].filter(([key]) => !SEMANTIC_KEY.test(key)).map(([key, file]) => `${JSON.stringify(key)} (${file})`)
  assert.deepEqual(offenders, [], `의미 키 꼴(area.item, lowerCamel)이 아닌 키 ${offenders.length}개 — 새 문구는 의미 키로 넣는다`)
})

test('(b) 화면이 부르는 번역 키는 다섯 사전에 모두 있다', () => {
  const keys = allKeys()
  for (const [name, dictionary] of Object.entries(dictionaries)) {
    const missing = [...keys].filter(([key]) => !Object.hasOwn(dictionary, key)).map(([key, file]) => `${JSON.stringify(key)} (${file})`)
    assert.deepEqual(missing, [], `${name} 사전에 없는 키 ${missing.length}개`)
  }
})

test('(c) 다섯 사전의 키 집합이 같다', () => {
  const expected = Object.keys(korean).sort()
  for (const [name, dictionary] of Object.entries(dictionaries)) assert.deepEqual(Object.keys(dictionary).sort(), expected, `${name} 사전의 키 집합이 한국어와 다르다`)
})

test('(d) 키마다 자리표시자와 줄바꿈 수가 다섯 언어에서 같다', () => {
  // 한국어 값의 조사 토큰 {name|이|가} 는 id(name)만 본다.
  const shape = (value) => ({
    placeholders: [...new Set([...value.matchAll(/\{(\w+)(?:\|[^}]*)?\}/g)].map((match) => match[1]))].sort(),
    newlines: (value.match(/\n/g) ?? []).length,
  })
  const mismatches = []
  for (const [key, value] of Object.entries(korean)) {
    const expected = shape(value)
    for (const [name, dictionary] of Object.entries(dictionaries)) {
      if (!Object.hasOwn(dictionary, key)) continue // (c) 가 잡는다
      const actual = shape(dictionary[key])
      if (JSON.stringify(actual) !== JSON.stringify(expected)) mismatches.push(`${name} ${key}: ${JSON.stringify(actual)} ≠ ${JSON.stringify(expected)}`)
    }
  }
  assert.deepEqual(mismatches, [])
})

test('(e) 한국어 외 사전 값에 한글이 없다', () => {
  const leaks = []
  for (const [name, dictionary] of Object.entries(dictionaries)) {
    if (name === 'korean') continue
    for (const [key, value] of Object.entries(dictionary)) if (/[가-힣]/.test(value) && !HANGUL_ALLOWED.has(key)) leaks.push(`${name} ${key}: ${value}`)
  }
  assert.deepEqual(leaks, [])
})

// 경고만 — 사전에는 있지만 src 어디에서도 문자열로 나오지 않는 키(지워도 되는지 사람이 본다).
test('(참고) src 어디에서도 부르지 않는 사전 키를 알린다', () => {
  const sources = sourceFiles(srcRoot).map((file) => readFileSync(file, 'utf8'))
  const devRoot = join(srcRoot, 'pages', 'dev')
  const devSources = readdirSync(devRoot).filter((name) => /\.tsx?$/.test(name)).map((name) => readFileSync(join(devRoot, name), 'utf8'))
  const all = [...sources, ...devSources]
  const unused = Object.keys(korean).filter((key) => !all.some((text) => text.includes(`'${key}'`) || text.includes(`"${key}"`)))
  if (unused.length > 0) console.warn(`[i18n] 어디서도 부르지 않는 사전 키 ${unused.length}개: ${unused.join(' ')}`)
})
