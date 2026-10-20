package com.dokilabs.android.data

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 화면 문구 번역 누락 감시.
 *
 * `LocaleStore.text(ko, en)` 은 ja·hi·es 표에 한국어 키가 없으면 **영어로 떨어진다**. 빌드도
 * 테스트도 통과하니 일본어·힌디어·스페인어 사용자에게만 영어가 섞여 나온다. 그래서 소스를 읽어
 * 헬퍼에 넘긴 한국어 원문을 모으고, 세 표에 모두 있는지 본다.
 *
 * 잡는 형태: `LocaleStore.text("…", …)`, `LocaleStore.text(locale, "…", …)`, 파일 안 래퍼
 * `t("…", …)`·`text("…", …)`·`label("…", …)`, 그리고 첫 인자가 `if (조건) "A" else "B"` 인
 * 삼항. 변수·템플릿(`${'$'}{…}`)을 키로 넘기는 호출은 키를 알 수 없어 건너뛴다.
 */
class TranslationCoverageTest {
    private val sourceRoot: File = listOf("src/main/java", "app/src/main/java", "AND/app/src/main/java")
        .map(::File).first { it.isDirectory }

    private val tables = mapOf(
        "ja" to JapaneseTranslations.values,
        "hi" to HindiTranslations.values,
        "es" to SpanishTranslations.values,
    )

    private val callStart = Regex("""(?<![.\w])(?:LocaleStore\.text|t|text|label)\(""")
    private val hangul = Regex("[\uAC00-\uD7A3]")
    private val placeholder = Regex("""\{[a-zA-Z_]+\}""")

    private data class Use(val key: String, val where: String)

    private fun uses(): List<Use> = sourceRoot.walkTopDown()
        .filter { it.isFile && it.extension == "kt" && !it.name.endsWith("Translations.kt") }
        .flatMap { file ->
            val src = stripComments(file.readText())
            callStart.findAll(src).flatMap { m ->
                val line = src.substring(0, m.range.first).count { it == '\n' } + 1
                firstArgumentKeys(src, m.range.last + 1).map { Use(it, "${file.name}:$line") }
            }
        }
        .filter { hangul.containsMatchIn(it.key) }
        .toList()

    @Test fun everyKoreanKeyHasJapaneseHindiSpanish() {
        val all = uses()
        assertTrue("소스에서 번역 키를 하나도 찾지 못했어요 — 추출기가 깨졌어요", all.size > 300)
        val missing = all.groupBy { it.key }.flatMap { (key, sites) ->
            tables.filter { (_, table) -> key !in table }
                .map { (lang, _) -> "[$lang] \"${key.replace("\n", "\\n")}\" (${sites.first().where})" }
        }
        assertTrue("번역 표에 없는 한국어 키 ${missing.size}개:\n" + missing.joinToString("\n"), missing.isEmpty())
    }

    @Test fun placeholdersMatchKoreanSource() {
        val mismatched = tables.flatMap { (lang, table) ->
            table.filter { (key, value) -> hangul.containsMatchIn(key) && placeholders(key) != placeholders(value) }
                .map { (key, value) -> "[$lang] \"$key\" → \"$value\"" }
        }
        assertTrue("자리표시자({n}·{name} 등)가 원문과 다른 번역:\n" + mismatched.joinToString("\n"), mismatched.isEmpty())
    }

    private fun placeholders(s: String) = placeholder.findAll(s).map { it.value }.toSortedSet()

    /** `(` 바로 뒤 위치에서 첫 인자의 한국어 키(들)를 읽는다. 알 수 없는 형태면 빈 목록. */
    private fun firstArgumentKeys(src: String, start: Int): List<String> {
        var i = skipSpace(src, start)
        // LocaleStore.text(locale, "…", "…") — 앞의 식별자 인자 하나는 건너뛴다.
        Regex("""\G[A-Za-z_][\w.]*\s*,""").find(src, i)?.let { m ->
            if (!src.startsWith("if", i)) i = skipSpace(src, m.range.last + 1)
        }
        if (src.startsWith("\"", i) && !src.startsWith("\"\"\"", i)) {
            val (value, _) = readString(src, i) ?: return emptyList()
            return listOf(value)
        }
        if (Regex("""\Gif\s*\(""").containsMatchIn(src.substring(i, minOf(src.length, i + 8)))) {
            var j = src.indexOf('(', i)
            var depth = 0
            while (j < src.length) {
                when (src[j]) {
                    '(' -> depth++
                    ')' -> { depth--; if (depth == 0) break }
                    '"' -> { j = (readString(src, j)?.second ?: return emptyList()) - 1 }
                }
                j++
            }
            j = skipSpace(src, j + 1)
            val (a, afterA) = readString(src, j) ?: return emptyList()
            j = skipSpace(src, afterA)
            if (!src.startsWith("else", j)) return emptyList()
            j = skipSpace(src, j + 4)
            val (b, _) = readString(src, j) ?: return listOf(a)
            return listOf(a, b)
        }
        return emptyList()
    }

    private fun skipSpace(src: String, from: Int): Int {
        var i = from
        while (i < src.length && src[i].isWhitespace()) i++
        return i
    }

    /** 일반 문자열 리터럴 하나. 템플릿이 들어 있으면 null(키를 정적으로 알 수 없다). */
    private fun readString(src: String, from: Int): Pair<String, Int>? {
        if (from >= src.length || src[from] != '"') return null
        val out = StringBuilder()
        var i = from + 1
        while (i < src.length) {
            val c = src[i]
            when {
                c == '"' -> return out.toString() to i + 1
                c == '\\' -> {
                    val d = src[i + 1]
                    if (d == 'u') { out.append(src.substring(i + 2, i + 6).toInt(16).toChar()); i += 6; continue }
                    out.append(when (d) { 'n' -> '\n'; 't' -> '\t'; 'r' -> '\r'; 'b' -> '\b'; else -> d })
                    i += 2; continue
                }
                c == '$' && i + 1 < src.length && (src[i + 1] == '{' || src[i + 1].isLetter() || src[i + 1] == '_') -> return null
                c == '\n' -> return null
                else -> out.append(c)
            }
            i++
        }
        return null
    }

    /** 주석 안의 `t("…")` 예시를 키로 잡지 않도록 지운다. 문자열 안의 `//`(URL)는 남긴다. */
    private fun stripComments(src: String): String {
        val out = StringBuilder(src.length)
        var i = 0
        while (i < src.length) {
            when {
                src.startsWith("\"\"\"", i) -> {
                    val end = src.indexOf("\"\"\"", i + 3).let { if (it < 0) src.length else it + 3 }
                    out.append(src, i, end); i = end
                }
                src[i] == '"' -> {
                    var j = i + 1
                    while (j < src.length && src[j] != '"' && src[j] != '\n') j += if (src[j] == '\\') 2 else 1
                    j = minOf(j + 1, src.length)
                    out.append(src, i, j); i = j
                }
                src[i] == '\'' && i + 2 < src.length && (src[i + 2] == '\'' || src[i + 1] == '\\') -> {
                    val end = src.indexOf('\'', i + 2).let { if (it < 0) src.length else it + 1 }
                    out.append(src, i, end); i = end
                }
                src.startsWith("//", i) -> {
                    val end = src.indexOf('\n', i).let { if (it < 0) src.length else it }
                    i = end
                }
                src.startsWith("/*", i) -> {
                    val end = src.indexOf("*/", i + 2).let { if (it < 0) src.length else it + 2 }
                    // 줄 번호를 지키려고 줄바꿈은 남긴다.
                    out.append(src.substring(i, end).filter { it == '\n' }); i = end
                }
                else -> { out.append(src[i]); i++ }
            }
        }
        return out.toString()
    }
}
