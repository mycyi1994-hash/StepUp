package com.stepup.android.ui.screens.pup.anim

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.floatOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * 스댕이 로티 목록(assets/pup14/anim/index.json — tools/pup_assets.py 가 03_애니메이션 manifest 에서 만든다).
 * 쓰는 판(status ok)만 담는다: 보류(hold) · 안 쓰는(unused) 판은 없다.
 * 파일 경로는 anim/ 기준(예: "lottie/lv3/bark.json"), [bundles] 는 내려받는 파일 → 묶음 이름(APK 에 든 파일은 없다).
 */
class PupAnimIndex(
    val actions: Map<String, Action>,
    val fx: Map<String, String>,
    val bundles: Map<String, String>,
) {
    class Persona(val file: String?, val speed: Float)
    class Level(val file: String, val frames: Int, val personas: Map<String, Persona>)
    class Action(val id: String, val loop: Boolean, val next: String?, val levels: Map<Int, Level>)

    /** 고른 클립. [file] 은 anim/ 기준, [speed] 는 성격 speed(밤 느림은 부르는 쪽이 곱한다). */
    data class Clip(
        val action: String,
        val stage: Int,
        val file: String,
        val speed: Float,
        val loop: Boolean,
        val frames: Int,
        /** 대체로 고른 것(요청한 단계 · 동작 · 성격 파일이 아님) */
        val fallback: Boolean,
    )

    /** 이 파일이 들어 있는 묶음(APK 에 든 파일이면 null) */
    fun bundleOf(file: String): String? = bundles[file]

    /**
     * 기획서 25.10 「받기 전 대체」: 같은 동작의 그 단계 → 가장 가까운 아래 단계 → 그 단계 idle_loop(같은 차례).
     * 성격 파일이 없거나 아직 안 받았으면 기본 파일 + 성격 speed. [available] 은 파일을 지금 열 수 있는지.
     * 아무것도 없으면 null(1 · 2단계 idle_loop 는 APK 에 있으므로 정상 설치에선 생기지 않는다).
     */
    fun resolve(stage: Int, action: String, persona: String?, available: (String) -> Boolean): Clip? {
        val want = stage.coerceIn(MIN_STAGE, MAX_STAGE)
        pick(want, action, persona, available)?.let { return it }
        if (action != IDLE) pick(want, IDLE, persona, available)?.let { return it.copy(fallback = true) }
        return null
    }

    private fun pick(stage: Int, action: String, persona: String?, available: (String) -> Boolean): Clip? {
        val a = actions[action] ?: return null
        for (lv in stage downTo MIN_STAGE) {
            val l = a.levels[lv] ?: continue
            if (!available(l.file)) continue
            val p = persona?.let { l.personas[it] }
            val speed = p?.speed ?: 1f
            val personaFile = p?.file?.takeIf(available)
            val file = personaFile ?: l.file
            val fallback = lv != stage || (p?.file != null && personaFile == null)
            return Clip(action, lv, file, speed, a.loop, l.frames, fallback)
        }
        return null
    }

    /** 그 성격이 쓰는 파일들의 묶음(그 단계). 같은 파일을 두 성격이 나눠 쓰면 묶음이 다른 성격 이름일 수 있다. */
    fun personaBundles(stage: Int, persona: String): Set<String> = actions.values.mapNotNull { a ->
        a.levels[stage]?.personas?.get(persona)?.file?.let(bundles::get)
    }.toSet()

    companion object {
        const val IDLE = "idle_loop"
        const val MIN_STAGE = 1
        const val MAX_STAGE = 7
        val PERSONAS = listOf("BRAVE", "PLAYFUL", "CALM", "SHY")

        private val json = Json { ignoreUnknownKeys = true }

        fun parse(text: String): PupAnimIndex {
            val root = json.parseToJsonElement(text).jsonObject
            val actions = root["actions"]?.jsonObject.orEmpty().mapValues { (id, el) ->
                val o = el.jsonObject
                val levels = o["lv"]?.jsonObject.orEmpty().mapNotNull { (k, lvEl) ->
                    val lo = lvEl.jsonObject
                    val n = k.toIntOrNull() ?: return@mapNotNull null
                    val file = lo.str("f") ?: return@mapNotNull null
                    val personas = lo["p"]?.jsonObject.orEmpty().mapValues { (_, pe) ->
                        val po = pe.jsonObject
                        Persona(po.str("f"), po["s"]?.jsonPrimitive?.floatOrNull ?: 1f)
                    }
                    n to Level(file, lo["n"]?.jsonPrimitive?.intOrNull ?: 0, personas)
                }.toMap()
                Action(id, o["loop"]?.jsonPrimitive?.booleanOrNull ?: false, o.str("next"), levels)
            }
            val fx = root["fx"]?.jsonObject.orEmpty().mapNotNull { (k, v) -> (v as? JsonPrimitive)?.contentOrNull?.let { k to it } }.toMap()
            val bundles = root["bundles"]?.jsonObject.orEmpty().mapNotNull { (k, v) -> (v as? JsonPrimitive)?.contentOrNull?.let { k to it } }.toMap()
            return PupAnimIndex(actions, fx, bundles)
        }

        private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull
    }
}
