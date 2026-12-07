package com.stepup.android.ui.components

/**
 * 화면 · 알림 · 화면 읽기 · 공유 글에 보이는 여러 사실을 한 줄로 이을 때의 구분 — 쉼표 하나.
 *
 * 가운뎃점(" · ")이나 " — " · " | " 로 조각을 이어 붙이지 않는다(2026-12-01 대표 "· 들어가면 무조건 ai slop").
 * 두 조각이 한 문장이 되면 이것 대신 문장 글(`code_join.xml` 의 `cj_*`)을 쓰고,
 * 따로 떨어진 사실 둘(이름 + 상태)이면 한 줄에 Text 두 개로 둔다.
 */
val SHOWN_SEP: String
    get() = when (androidx.compose.ui.text.intl.Locale.current.language) {
        "ja" -> "、"
        "zh" -> "，"
        else -> ", "
    }

/** 보이는 조각들을 쉼표로 — 빈 조각은 뺀다. */
fun Iterable<String?>.joinShown(): String =
    filterNotNull().filter { it.isNotBlank() }.joinToString(SHOWN_SEP)

/** 보이는 조각들을 쉼표로 — [transform] 으로 글을 만든 뒤 빈 조각은 뺀다(인라인 — 안에서 문구를 읽을 수 있다). */
inline fun <T> Iterable<T>.joinShown(transform: (T) -> String?): String = map(transform).joinShown()

/** 보이는 조각 몇 개를 쉼표로 — null · 빈 조각은 뺀다. */
fun joinShown(vararg parts: String?): String = parts.asList().joinShown()

/**
 * 문장 여럿을 이어 한 덩이로 — [sep] 은 그 언어의 문장 사이(`Res.string.cj_sentence_sep`: ". " · "。").
 * 앞 문장 끝의 마침표는 [sep] 이 대신하므로 떼고, 마지막 문장은 그대로 둔다. null · 빈 문장은 뺀다.
 */
fun joinSentences(sep: String, parts: List<String?>): String {
    val shown = parts.filterNotNull().map { it.trim() }.filter { it.isNotEmpty() }
    return shown.mapIndexed { i, s -> if (i < shown.lastIndex) s.trimEnd('.', '。', '．') else s }.joinToString(sep)
}
