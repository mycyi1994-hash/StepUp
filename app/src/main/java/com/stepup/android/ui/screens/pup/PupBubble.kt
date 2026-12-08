package com.stepup.android.ui.screens.pup

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.ui.screens.pup.anim.PupAssetStore
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/*
 * 스댕이 말풍선(기획서 21 · P-14, 대사 out/pup_lines.json · 보충 납품 12-08 의 pup_lines_en · ja · zh). 앱 언어의 파일을 고른다.
 * 규칙: 들어올 때 한 번 · 4초 · 누르면 닫힘 · 한 방문에 6번까지 · 한 번에 하나 · 시트 · 팝업이 열려 있으면 숨김.
 */
enum class PupSit(val key: String) {
    MORNING("morning"), HUNGRY("hungry"), FED("fed"), PLAY("play"), PREWALK("prewalk"), POSTWALK("postwalk"),
    NIGHT("night"), BACK("back"), LEVELUP("levelup"),
}

class PupLines(private val lines: Map<Int, Map<String, List<String>>>) {
    fun pick(stage: Int, sit: PupSit, seed: Int): String? {
        val list = lines[stage.coerceIn(1, 7)]?.get(sit.key).orEmpty()
        return list.takeIf { it.isNotEmpty() }?.let { it[Math.floorMod(seed, it.size)] }
    }

    companion object {
        const val PATH = "out/pup_lines.json"
        const val SHOWN_MS = 4_000L
        const val PER_VISIT = 6

        private val cached = java.util.concurrent.ConcurrentHashMap<String, PupLines>()

        /** 앱 언어 → 대사 파일 꼬리(한국어는 꼬리 없음, 모르는 언어는 영어) */
        fun langSuffix(language: String?): String = when (language) {
            "ko" -> ""
            "ja" -> "_ja"
            "zh" -> "_zh"
            else -> "_en"
        }

        fun pathFor(language: String?): String = "out/pup_lines${langSuffix(language)}.json"

        fun parse(text: String): PupLines? = runCatching {
            val root = Json.parseToJsonElement(text) as JsonObject
            val byStage = root["lines"] as JsonObject
            PupLines(
                byStage.mapNotNull { (k, v) ->
                    val stage = k.toIntOrNull() ?: return@mapNotNull null
                    stage to (v as JsonObject).mapValues { (_, arr) -> (arr as JsonArray).mapNotNull { (it as? JsonPrimitive)?.content } }
                }.toMap(),
            )
        }.getOrNull()

        /** 앱 언어의 대사. 파일이 없으면 null(말풍선을 띄우지 않는다) */
        fun load(context: Context): PupLines? {
            val path = pathFor(context.resources.configuration.locales[0].language)
            cached[path]?.let { return it }
            val stream = runCatching { PupAssetStore.open(context, path) }.getOrNull()
                ?: runCatching { context.assets.open("pup14/$path") }.getOrNull() ?: return null
            return stream.use { s -> parse(s.readBytes().decodeToString()) }?.also { cached[path] = it }
        }

        /** 들어올 때 고를 상황 — 밤 · 산책 뒤 · 사흘 만 · 배고픔 · 아침 차례 */
        fun entrySit(night: Boolean, walked: Boolean, awayDays: Int, hungry: Boolean, hour: Int): PupSit? = when {
            night -> PupSit.NIGHT
            walked -> PupSit.POSTWALK
            awayDays >= 3 -> PupSit.BACK
            hungry -> PupSit.HUNGRY
            hour in 5..11 -> PupSit.MORNING
            else -> null
        }
    }
}

@Composable
fun PupBubble(text: String, modifier: Modifier = Modifier, onClose: () -> Unit) {
    val p = pupPalette()
    Box(
        modifier.widthIn(max = 240.dp).background(p.card, RoundedCornerShape(18.dp)).border(1.dp, p.cardRim, RoundedCornerShape(18.dp))
            .clickable(onClick = onClose).padding(horizontal = 14.dp, vertical = 10.dp).testTag("pup-bubble"),
    ) {
        Text(text, color = p.text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
    }
}
