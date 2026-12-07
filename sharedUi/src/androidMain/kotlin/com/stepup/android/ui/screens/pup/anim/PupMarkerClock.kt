package com.stepup.android.ui.screens.pup.anim

/**
 * 로티 marker 를 그 프레임에 내보내는 시계(기획서 31.19.4 — 납품 FrameCueRunner 와 같은 규칙, 뷰 없이).
 * - sfx:<큐>[.<변형>]:<dB> 는 [soundLead] 프레임 먼저(기기 지연 보정, pup_me.client.sound_lead 0 ~ 3, 기본 1)
 * - hap:<진동> 은 제 프레임. sfx · hap 이 [LATE_SKIP] 프레임 넘게 늦으면 버린다
 * - ui:<사건> 은 늦어도 한 번은 낸다
 * 반복(loop)마다 [reset] 으로 처음부터 다시 센다.
 */
class PupMarkerClock(markers: List<Pair<Float, String>>, private val soundLead: Int = DEFAULT_LEAD) {
    private class M(val frame: Int, val raw: String, val kind: Char)

    private val sounds: List<M>
    private val others: List<M>
    private var nextSound = 0
    private var nextOther = 0

    init {
        val all = markers.map { (f, raw) ->
            val name = raw.trim()
            M(kotlin.math.round(f), name, when { name.startsWith("sfx:") -> 's'; name.startsWith("hap:") -> 'h'; name.startsWith("ui:") -> 'u'; else -> '?' })
        }.filter { it.kind != '?' }
        sounds = all.filter { it.kind == 's' }.sortedBy { it.frame }
        others = all.filter { it.kind != 's' }.sortedBy { it.frame }
    }

    fun reset() { nextSound = 0; nextOther = 0 }

    /** 지금 프레임까지 낼 marker 이름들(차례대로) */
    fun advance(frame: Float): List<String> {
        val out = ArrayList<String>(2)
        while (nextSound < sounds.size && sounds[nextSound].frame - soundLead <= frame) {
            val c = sounds[nextSound++]
            if (frame - c.frame > LATE_SKIP) continue
            out += c.raw
        }
        while (nextOther < others.size && others[nextOther].frame <= frame) {
            val c = others[nextOther++]
            if (c.kind == 'h' && frame - c.frame > LATE_SKIP) continue
            out += c.raw
        }
        return out
    }

    /** 클립이 끝나기 전에 바뀌거나 취소될 때 아직 내지 않은 ui 사건(화면 이동 · 효과 빼고) — 납품 FrameCueRunner.flush 와 같다 */
    fun pendingUi(): List<String> {
        val out = ArrayList<String>()
        while (nextOther < others.size) {
            val c = others[nextOther++]
            if (c.kind == 'u' && c.raw.removePrefix("ui:") !in NO_FLUSH) out += c.raw
        }
        return out
    }

    companion object {
        const val DEFAULT_LEAD = 1
        const val LATE_SKIP = 3
        val NO_FLUSH = setOf("goRun", "heart", "pawPrint")
    }
}
