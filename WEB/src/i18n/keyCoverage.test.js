import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, join, relative } from 'node:path'
import vm from 'node:vm'
import ts from 'typescript'
import { hindi } from './locale.hi.ts'
import { japanese } from './locale.ja.ts'
import { spanish } from './locale.es.ts'
import { SERVER_CODE_MESSAGES, statusFallbackKey } from '../domain/serverErrorMessage.ts'
import * as webDailyLimit from '../domain/webDailyLimit.ts'
import { APP_ONLY_NOTICE } from '../domain/appOnlyFeature.ts'
import { BUILTIN_REPORT_REASONS } from '../domain/reportReasons.ts'
import { CALL_ACTION_CATEGORIES } from '../domain/callActionCategory.ts'
import { GIRLFRIEND_LOCK_MESSAGE, GIRLFRIEND_LOCK_TITLE } from '../domain/callActionAccess.ts'
import { missionObjective } from '../domain/callMission.ts'
import { stageShortLabel } from '../domain/callStage.ts'

// 화면 코드가 t('…') / translate(…, '…') 로 부르는 **문자열 그대로의** 키가 영어·일본어·힌디어 사전에
// 모두 있는지 본다. t(cond ? 'a' : 'b') 처럼 갈래로 나뉜 것도 따라간다. 변수로 넘기는 키(t(view.title))는
// 정적으로 알 수 없어 보지 않는다 — 그런 키는 정의한 곳에서 사전을 함께 고친다.
const here = dirname(fileURLToPath(import.meta.url))
const srcRoot = join(here, '..')

function english() {
  const source = readFileSync(join(here, 'locale.ts'), 'utf8').replace(/^import .*$/gm, '') + '\nexport { english };'
  const context = { hindi, japanese, spanish, exports: {}, navigator: { language: 'en-US' }, document: { documentElement: {} }, window: {} }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText, context)
  return context.exports.english
}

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
        // localized·named 는 API 계층·이야기 문구가 t 대신 쓰는 같은 번역 함수다.
        const argument = ['t', 'localized', 'named'].includes(callee)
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

/** 변수로 건너가 t() 에 닿는 키 — 정의한 모듈에서 직접 모은다. */
function variableKeys() {
  return [
    ...Object.values(SERVER_CODE_MESSAGES),
    ...[401, 404, 422, 502, 500].map(statusFallbackKey),
    webDailyLimit.DAILY_FREE_UNLOCK_LIMIT_TITLE,
    webDailyLimit.DAILY_FREE_UNLOCK_LIMIT_MESSAGE,
    webDailyLimit.DAILY_REPLY_LIMIT_MESSAGE,
    webDailyLimit.TEXT_CHAT_DISABLED_MESSAGE,
    APP_ONLY_NOTICE,
    GIRLFRIEND_LOCK_TITLE,
    GIRLFRIEND_LOCK_MESSAGE,
    ...BUILTIN_REPORT_REASONS.map((reason) => reason.title),
    ...CALL_ACTION_CATEGORIES.flatMap((category) => [category.title, category.description]),
    ...[1, 2, 3].map(missionObjective),
    stageShortLabel(null),
    '스테이지 {n}',
  ]
}

test('변수로 건너가는 번역 키도 세 사전에 모두 있다', () => {
  const dictionaries = { english: english(), japanese, hindi, spanish }
  for (const [name, dictionary] of Object.entries(dictionaries)) {
    const missing = variableKeys().filter((key) => !(key in dictionary))
    assert.deepEqual(missing, [], `${name} 사전에 없는 키`)
  }
})

test('화면이 부르는 번역 키는 영어·일본어·힌디어 사전에 모두 있다', () => {
  const dictionaries = { english: english(), japanese, hindi, spanish }
  const used = usedKeys()
  assert.ok(used.size > 300, `키를 거의 못 찾았다(${used.size}) — 수집 규칙이 깨졌다`)
  for (const [name, dictionary] of Object.entries(dictionaries)) {
    const missing = [...used].filter(([key]) => !(key in dictionary)).map(([key, file]) => `${JSON.stringify(key)} (${file})`)
    assert.deepEqual(missing, [], `${name} 사전에 없는 키 ${missing.length}개`)
  }
})
