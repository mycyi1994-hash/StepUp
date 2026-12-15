package com.stepup.android

import com.stepup.android.ui.screens.pup.anim.PupAnimIndex
import com.stepup.android.ui.screens.pup.anim.PupAssetStore
import com.stepup.android.ui.screens.pup.anim.PupAssetWorker
import com.stepup.android.ui.screens.pup.anim.PupDress
import com.stepup.android.ui.screens.pup.anim.PupMarkerClock
import com.stepup.android.ui.screens.pup.anim.fxCues
import com.stepup.android.ui.screens.pup.sound.PupFxEngine
import com.stepup.android.ui.screens.pup.sound.PupMarkerName
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.contentOrNull
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.file.Files
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/** 스댕이 로티 · 내려받기 · 꾸미기 · 소리 큐(기획서 25.10 · 31.19 — 0140 확장판 애니메이션 갈래) */
class PupAnimTest {
    private val root = listOf(File("src/main/assets/pup14"), File("app/src/main/assets/pup14")).first { it.isDirectory }
    private val index = PupAnimIndex.parse(File(root, "anim/index.json").readText())
    private val apkOnly = { f: String -> index.bundleOf(f) == null }

    @Test fun `APK 에 든 로티 파일은 모두 있다`() {
        val files = index.actions.values.flatMap { a -> a.levels.values.flatMap { l -> listOf(l.file) + l.personas.values.mapNotNull { it.file } } } + index.fx.values
        val inApk = files.filter { index.bundleOf(it) == null }.toSet()
        assertTrue(inApk.isNotEmpty())
        inApk.forEach { assertTrue("없음 $it", File(root, "anim/$it").isFile) }
        // 3 ~ 7단계 기본 파일은 내려받는다
        assertEquals("lv3", index.bundleOf("lottie/lv3/idle_loop.json"))
        assertNull(index.bundleOf("lottie/lv2/idle_loop.json"))
    }

    @Test fun `받기 전에는 가장 가까운 아래 단계 그 다음 idle_loop`() {
        val eat = index.resolve(5, "eat", null, apkOnly)!!
        assertEquals("lottie/lv2/eat.json", eat.file)
        assertEquals(2, eat.stage)
        assertTrue(eat.fallback)
        // 3단계부터 있는 동작은 아래 단계가 없어 그 단계 idle_loop 의 아래 판
        val bark = index.resolve(3, "bark", null, apkOnly)!!
        assertEquals("idle_loop", bark.action)
        assertEquals("lottie/lv2/idle_loop.json", bark.file)
        // 받은 뒤에는 그 단계 판
        val got = index.resolve(3, "bark", null) { true }!!
        assertEquals("lottie/lv3/bark.json", got.file)
        assertFalse(got.fallback)
        // 모르는 동작도 idle_loop
        assertEquals("idle_loop", index.resolve(1, "nope", null, apkOnly)!!.action)
        // 0단계는 1단계로
        assertEquals(1, index.resolve(0, "idle_loop", null, apkOnly)!!.stage)
    }

    @Test fun `성격 파일이 없으면 기본 파일과 성격 speed`() {
        val withFile = index.resolve(3, "bark", "BRAVE") { true }!!
        assertEquals("lottie/lv3/persona/bark_big.json", withFile.file)
        assertEquals(1.1f, withFile.speed, 0.001f)
        val notYet = index.resolve(3, "bark", "BRAVE") { !it.contains("/persona/") }!!
        assertEquals("lottie/lv3/bark.json", notYet.file)
        assertEquals(1.1f, notYet.speed, 0.001f)
        assertTrue(notYet.fallback)
    }

    @Test fun `내려받기 차례 — 지금 단계는 셀룰러도, 다음 단계와 성격은 와이파이만`() {
        val plan = PupAssetStore.downloadPlan(index, 3, 75, "SHY") { false }
        assertEquals("lv3" to false, plan.first())
        assertTrue(("lv4" to true) in plan)
        assertTrue(plan.drop(2).all { it.second && it.first.startsWith("persona_lv3_") })
        assertEquals(listOf("lv3" to false), PupAssetStore.downloadPlan(index, 3, 69, null) { false })
        assertTrue(PupAssetStore.downloadPlan(index, 2, 10, null) { false }.isEmpty())
        assertTrue(PupAssetStore.downloadPlan(index, 3, 90, null) { true }.isEmpty())
        // 두 성격이 나눠 쓰는 파일의 묶음은 지우지 않는다
        val keep = (1..7).flatMap { index.personaBundles(it, "SHY") }.toSet()
        assertFalse(PupAssetStore.stalePersonaBundle(keep.first(), keep))
        assertFalse(PupAssetStore.stalePersonaBundle("lv3", keep))
    }

    @Test fun `경로 정리와 webp 대체`() {
        assertNull(PupAssetStore.normalize("../x.png"))
        assertEquals("a/b.png", PupAssetStore.normalize("/a/b.png"))
        assertEquals(listOf("a/b.webp", "a/b.png"), PupAssetStore.candidates("a/b.png"))
        assertEquals(listOf("anim/index.json"), PupAssetStore.candidates("anim/index.json"))
        // 납품 이름으로 APK 그림이 열린다
        val rel = "out/pupF_room/rooms/room1.jpg"
        assertTrue(PupAssetStore.candidates(rel).any { File(root, it).isFile })
    }

    @Test fun `목록 읽기 · 풀기 · 파일 수 확인`() {
        val m = PupAssetWorker.parseManifest("""{"version":1,"bundles":[{"name":"lv3","bytes":12,"sha256":"AB","files":["a/b.json","c.webp"]}]}""")
        assertEquals(12L, m["lv3"]!!.bytes)
        assertEquals("ab", m["lv3"]!!.sha256)
        val zip = ByteArrayOutputStream().also { out ->
            ZipOutputStream(out).use { z ->
                z.putNextEntry(ZipEntry("a/b.json")); z.write("{}".toByteArray()); z.closeEntry()
                z.putNextEntry(ZipEntry("c.webp")); z.write(byteArrayOf(1, 2)); z.closeEntry()
            }
        }.toByteArray()
        val dir = Files.createTempDirectory("pupzip").toFile()
        val names = PupAssetWorker.unzip(ByteArrayInputStream(zip), dir)!!
        assertTrue(PupAssetWorker.filesMatch(names, m["lv3"]!!.files))
        assertFalse(PupAssetWorker.filesMatch(names.take(1), m["lv3"]!!.files))
        val evil = ByteArrayOutputStream().also { out ->
            ZipOutputStream(out).use { z -> z.putNextEntry(ZipEntry("../evil.txt")); z.write(1); z.closeEntry() }
        }.toByteArray()
        assertNull(PupAssetWorker.unzip(ByteArrayInputStream(evil), File(dir, "x").apply { mkdirs() }))
        dir.deleteRecursively()
        assertEquals(listOf(30L, 120L, 600L, null), (0..3).map { PupAssetWorker.retryDelaySec(it) })
    }

    @Test fun `marker 시계 — 소리는 1프레임 먼저, 늦은 소리와 진동은 버리고 ui 는 낸다`() {
        val c = PupMarkerClock(listOf(13f to "hap:LevelRise", 2f to "sfx:PupLevelUp.1:0", 13f to "ui:glow", 43f to "ui:title"))
        assertEquals(listOf("sfx:PupLevelUp.1:0"), c.advance(1f))
        assertEquals(emptyList<String>(), c.advance(12f))
        assertEquals(listOf("hap:LevelRise", "ui:glow"), c.advance(13f))
        assertEquals(listOf("ui:title"), c.pendingUi())
        c.reset()
        // 한 번에 크게 건너뛰면 늦은 소리 · 진동은 버리고 ui 는 낸다
        assertEquals(listOf("ui:glow", "ui:title"), c.advance(60f))
        val flush = PupMarkerClock(listOf(30f to "ui:heart", 31f to "ui:hideBowl"))
        assertEquals(listOf("ui:hideBowl"), flush.pendingUi())
    }

    @Test fun `APK 로티의 marker 는 모두 읽힌다`() {
        val names = File(root, "anim/lottie").walk().filter { it.extension == "json" }.flatMap { f ->
            Json.parseToJsonElement(f.readText()).jsonObject["markers"]?.jsonArray.orEmpty().map { it.jsonObject["cm"]!!.jsonPrimitive.contentOrNull!! }
        }.toList()
        assertTrue(names.isNotEmpty())
        val cues = PupFxEngine.CUE_NAMES.toSet()
        names.forEach { raw ->
            val m = PupMarkerName.parse(raw)
            assertNotNull(raw, m)
            if (m is PupMarkerName.Sfx) assertTrue("큐 없음 $raw", m.cue in cues)
        }
        assertEquals(PupMarkerName.Sfx("PupCall", 3, 0f), PupMarkerName.parse("sfx:PupCall.4:0"))
        assertEquals(PupMarkerName.Sfx("PupBallBounce", null, -3.1f), PupMarkerName.parse("sfx:PupBallBounce:-3.1"))
        assertEquals(listOf(4f to "sfx:PupBallPick:0", 4f to "hap:BallPick"), fxCues("fx_ball_hop", null))
    }

    @Test fun `꾸미기 — 리그 널 자식 층 · 같은 slot 은 하나 · cut 마스크 · 다시 입히면 바뀜`() {
        val cfg = Json.parseToJsonElement(File(root, "proto/pupdress_config.json").readText()).jsonObject
        assertEquals(listOf("scarf", "crown"), PupDress.normalize(listOf("hat", "scarf", "crown", "nope"), cfg))
        assertFalse("scarf" in PupDress.available(1, cfg))
        val src = File(root, "anim/lottie/lv2/idle_loop.json").readText()
        val size = { _: String -> 400 to 300 }
        val once = Json.parseToJsonElement(PupDress.dress(src, listOf("hat", "scarf"), 2, cfg, size)).jsonObject
        val dressed = once.layers().filter { it.str("nm")?.startsWith("dress_") == true }
        assertEquals(setOf("dress_hat", "dress_scarf"), dressed.map { it.str("nm") }.toSet())
        val parentInds = once.layers().filter { it.int("ty") == 3 }.map { it.int("ind") }.toSet()
        dressed.forEach { assertTrue(it.int("parent") in parentInds); assertTrue(it.int("ind")!! >= 3000) }
        assertTrue(once.layers().any { l -> l.str("nm") == "head_base" && l["masksProperties"] != null })
        assertTrue(once["assets"]!!.jsonArray.any { it.jsonObject.str("p") == "hat.webp" && it.jsonObject.str("u") == "dress/" })
        // 다시 입히면 앞 소품 · 마스크를 빼고 새로
        val again = Json.parseToJsonElement(PupDress.dress(once.toString(), listOf("crown"), 2, cfg, size)).jsonObject
        assertEquals(listOf("dress_crown"), again.layers().mapNotNull { it.str("nm") }.filter { it.startsWith("dress_") })
        assertEquals(1, again.layers().first { it.str("nm") == "head_base" }["masksProperties"]!!.jsonArray.count { it.jsonObject.str("nm") == "dress_cut" })
        assertEquals(Json.parseToJsonElement(src).jsonObject.layers().size,
            Json.parseToJsonElement(PupDress.dress(src, emptyList(), 2, cfg, size)).jsonObject.layers().size)
    }

    private fun JsonObject.layers() = this["layers"]!!.jsonArray.map { it.jsonObject }
    private fun JsonObject.str(k: String) = this[k]?.jsonPrimitive?.contentOrNull
    private fun JsonObject.int(k: String) = this[k]?.jsonPrimitive?.intOrNull
}
