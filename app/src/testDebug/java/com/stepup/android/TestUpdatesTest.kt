package com.stepup.android

import com.stepup.android.core.TestBuild
import com.stepup.android.core.TestUpdates
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

class TestUpdatesTest {
    @Test fun parsesTheReleaseInfoWrittenByCi() {
        val build = TestUpdates.parse("""{"commitTime":1790000000,"commit":"abc1234","version":"1.17.0"}""")
        assertEquals(TestBuild(1_790_000_000, "abc1234", "1.17.0"), build)
    }

    @Test fun rejectsBrokenOrEmptyInfo() {
        assertNull(TestUpdates.parse("Not Found"))
        assertNull(TestUpdates.parse("""{"commit":"abc1234"}"""))
    }

    @Test fun onlyALaterCommitIsAnUpdate() {
        val remote = TestBuild(2_000, "bbbbbbb", "1.17.0")
        assertTrue(TestUpdates.isNewer(remote, localCommitTime = 1_000, localCommit = "aaaaaaa"))
        assertFalse("same build", TestUpdates.isNewer(remote, 2_000, "bbbbbbb"))
        assertFalse("this phone is newer (work-branch build)", TestUpdates.isNewer(remote, 3_000, "ccccccc"))
        assertFalse("same commit even if times disagree", TestUpdates.isNewer(remote, 1_000, "bbbbbbb"))
        assertFalse("unknown local build never nags", TestUpdates.isNewer(remote, 0, ""))
    }

    @Test fun aBuildWithAnOlderDatabaseIsNotOffered() {
        // 데이터베이스 판 18 의 작업 브랜치 빌드(18025) 위에 판 17 의 main 빌드(17025)는 안드로이드가 설치를 막는다
        val older = TestUpdates.parse("""{"commitTime":2000,"commit":"bbbbbbb","version":"1.17.0","versionCode":17025}""")!!
        assertEquals(17025, older.versionCode)
        assertFalse(TestUpdates.isNewer(older, 1_000, "aaaaaaa", localVersionCode = 18025))
        assertTrue("same database", TestUpdates.isNewer(older, 1_000, "aaaaaaa", localVersionCode = 17025))
        assertTrue("newer database", TestUpdates.isNewer(older, 1_000, "aaaaaaa", localVersionCode = 16025))
        assertTrue("old build info without versionCode", TestUpdates.isNewer(TestBuild(2_000, "bbbbbbb", "1.17.0"), 1_000, "aaaaaaa", 18025))
    }

    @Test fun testBuildsCarryTheDatabaseVersionInVersionCode() {
        // app/build.gradle.kts — debug · qa 의 versionCode = 데이터베이스 판 × 1000 + 스토어 versionCode (스토어 빌드는 손으로 올린 값)
        assumeTrue(BuildConfig.BUILD_TYPE != "release")
        val schemas = listOf(File("schemas/com.stepup.android.data.local.AppDatabase"), File("app/schemas/com.stepup.android.data.local.AppDatabase"))
            .first { it.isDirectory }
        val newest = schemas.listFiles().orEmpty().mapNotNull { it.name.removeSuffix(".json").toIntOrNull() }.max()
        assertEquals(newest, BuildConfig.VERSION_CODE / 1000)
        assertTrue(BuildConfig.VERSION_CODE % 1000 in 1..999)
    }

    @Test fun checksAgainWhenTheAppComesBackButNotTooOften() {
        val build = TestBuild(2_000, "bbbbbbb", "1.17.0")
        // 처음 켤 때는 바로
        assertTrue(TestUpdates.shouldCheck(TestUpdates.State.Idle, force = false, sinceLastMs = -1))
        // 돌아올 때는 5분이 지났을 때만 — 최신이었어도, "나중에"를 눌렀어도
        assertFalse(TestUpdates.shouldCheck(TestUpdates.State.UpToDate, false, 60_000))
        assertTrue(TestUpdates.shouldCheck(TestUpdates.State.UpToDate, false, TestUpdates.RECHECK_MS))
        assertTrue(TestUpdates.shouldCheck(TestUpdates.State.Dismissed(build), false, TestUpdates.RECHECK_MS))
        // 받는 중 · 알리는 중에는 묻지 않는다. 설정에서 누르면 바로
        assertFalse(TestUpdates.shouldCheck(TestUpdates.State.Available(build), true, TestUpdates.RECHECK_MS))
        assertFalse(TestUpdates.shouldCheck(TestUpdates.State.Downloading(build, null), true, TestUpdates.RECHECK_MS))
        assertTrue(TestUpdates.shouldCheck(TestUpdates.State.UpToDate, true, 0))
    }

    @Test fun aDismissedBuildStaysQuietUntilANewerOneIsUp() {
        val dismissed = TestUpdates.State.Dismissed(TestBuild(2_000, "bbbbbbb", "1.17.0"))
        val same = TestBuild(2_000, "bbbbbbb", "1.17.0")
        val next = TestBuild(3_000, "ccccccc", "1.17.0")
        assertEquals(dismissed, TestUpdates.afterCheck(dismissed, same, newer = true, force = false))
        assertEquals(TestUpdates.State.Available(next), TestUpdates.afterCheck(dismissed, next, newer = true, force = false))
        assertEquals(TestUpdates.State.Available(same), TestUpdates.afterCheck(dismissed, same, newer = true, force = true))
        assertEquals(TestUpdates.State.UpToDate, TestUpdates.afterCheck(TestUpdates.State.Idle, same, newer = false, force = false))
        assertEquals(dismissed, TestUpdates.afterCheck(dismissed, null, newer = false, force = false))
        assertEquals(TestUpdates.State.CheckFailed, TestUpdates.afterCheck(TestUpdates.State.Idle, null, newer = false, force = true))
    }

    @Test fun installingOrWaitingForPermissionIsNotInterruptedByAnotherCheck() {
        val build = TestBuild(2_000, "bbbbbbb", "1.17.0")
        assertFalse(TestUpdates.shouldCheck(TestUpdates.State.Installing(build), true, TestUpdates.RECHECK_MS))
        assertFalse(TestUpdates.shouldCheck(TestUpdates.State.NeedsPermission(build), false, TestUpdates.RECHECK_MS))
        assertFalse(TestUpdates.shouldCheck(TestUpdates.State.Failed(build, TestUpdates.Failure.SIGNATURE), false, TestUpdates.RECHECK_MS))
    }

    @Test fun anApkThatCannotGoOverThisAppIsRefusedBeforeAndroidSeesIt() {
        val old = "old-debug-key"
        val new = "new-test-key"
        // 같은 키 · 서명 이력(옛 키 → 새 키)으로 넘어가는 키는 덮어 깔린다
        assertNull(TestUpdates.compatibility(19025, 19025, listOf(old), setOf(old)))
        assertNull(TestUpdates.compatibility(19025, 19025, listOf(old, new), setOf(old)))
        assertNull(TestUpdates.compatibility(20025, 19025, listOf(old, new), setOf(new)))
        // 새 키로 올라간 폰에 옛 키만의 APK · 전혀 다른 키
        assertEquals(TestUpdates.Failure.SIGNATURE, TestUpdates.compatibility(19025, 19025, listOf(old), setOf(new)))
        assertEquals(TestUpdates.Failure.SIGNATURE, TestUpdates.compatibility(19025, 19025, listOf("someone-else"), setOf(old)))
        // 데이터베이스가 더 옛 빌드
        assertEquals(TestUpdates.Failure.DOWNGRADE, TestUpdates.compatibility(18025, 19025, listOf(old), setOf(old)))
        // 서명 정보 누락
        assertEquals(TestUpdates.Failure.SIGNATURE, TestUpdates.compatibility(19025, 19025, emptyList(), setOf(old)))
    }

    @Test fun comingBackFromTheInstallerWithoutTheUpdateOffersItAgain() {
        val build = TestBuild(2_000, "bbbbbbb", "1.17.0")
        val installing = TestUpdates.State.Installing(build)
        // 설치 화면이 막 뜨는 사이의 돌아옴은 세지 않는다
        assertEquals(installing, TestUpdates.afterInstallerReturn(installing, 200))
        // 취소 · 거절하고 돌아왔다 — 까닭과 함께 다시 누를 수 있는 창
        assertEquals(
            TestUpdates.State.Failed(build, TestUpdates.Failure.UNFINISHED),
            TestUpdates.afterInstallerReturn(installing, TestUpdates.INSTALLER_SETTLE_MS),
        )
        // 설치 중이 아니면 그대로
        assertEquals(TestUpdates.State.Available(build), TestUpdates.afterInstallerReturn(TestUpdates.State.Available(build), 60_000))
    }

    @Test fun releaseInfoIsBoundToTheFileAndVersion() {
        val pair = java.security.KeyPairGenerator.getInstance("EC").apply { initialize(256) }.generateKeyPair()
        val encoder = java.util.Base64.getEncoder()
        val pub = encoder.encodeToString(pair.public.encoded)
        val file = File.createTempFile("stepup-", ".apk")
        try {
            file.writeText("abc")
            val digest = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
            val signing = java.security.Signature.getInstance("SHA256withECDSA")
            signing.initSign(pair.private)
            signing.update("stepup-qa-v1|123|abc1234|18033|$digest".toByteArray())
            val info = TestBuild(123, "abc1234", "1.0", 18033, digest, encoder.encodeToString(signing.sign()))
            assertTrue(TestUpdates.verifiedInfo(info, pub))
            assertFalse(TestUpdates.verifiedInfo(info))
            assertFalse(TestUpdates.verifiedInfo(info.copy(versionCode = 18034), pub))
            assertFalse(TestUpdates.verifiedInfo(info.copy(signature = ""), pub))
            assertTrue(TestUpdates.matchesFile(file, digest))
            file.writeText("abcd")
            assertFalse(TestUpdates.matchesFile(file, digest))
        } finally { file.delete() }
    }
}
