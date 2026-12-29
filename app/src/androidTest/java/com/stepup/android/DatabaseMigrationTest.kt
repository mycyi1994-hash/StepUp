package com.stepup.android

import android.database.sqlite.SQLiteDatabase
import androidx.room.Room
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.stepup.android.data.local.AppDatabase
import com.stepup.android.data.local.WalkSessionEntity
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class DatabaseMigrationTest {
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Test fun versionThirteenKeepsSignedRunsAndPendingPurchasesWithoutInventingSettlements() = runBlocking {
        val name = "migration-v13-settlement-test.db"
        context.deleteDatabase(name)
        val path = context.getDatabasePath(name).apply { parentFile!!.mkdirs() }
        val fixture = InstrumentationRegistry.getInstrumentation().context.assets
            .open("schema-v13.sql").bufferedReader().use { it.readText() }
        SQLiteDatabase.openOrCreateDatabase(path, null).use { raw ->
            fixture.lineSequence().filter { it.isNotBlank() }.forEach(raw::execSQL)
            raw.execSQL("""INSERT INTO walk_sessions VALUES (
                17, 1000, 3601000, 9000, 3600, 6840.0, 360.0, 62.82,
                'account:runner-a', 'retained-track', 1200, 2, 'WIND', 'crew-A',
                'SIGNED', 456, 2, '', 'CLEAN', 'saved-signature', 'saved-hash', '62820000', 20000, 999999)""")
            raw.execSQL("INSERT INTO rewards VALUES (41, 12345, 'EARN_WALK', 62.82, 'Existing local credit')")
            raw.execSQL("INSERT INTO energy_purchases VALUES ('pending-purchase', 12345, 2.0, 0)")
            raw.version = 13
        }
        val db = Room.databaseBuilder(context, AppDatabase::class.java, name)
            .addMigrations(*AppDatabase.MIGRATIONS).build()
        try {
            val sql = db.openHelper.writableDatabase // Triggers complete Room schema validation.
            sql.query("SELECT recordingOwner, uploadState, claimSignature, claimSessionHash, claimAmount, pointsEarned FROM walk_sessions WHERE id=17").use {
                assertTrue(it.moveToFirst())
                assertEquals("account:runner-a", it.getString(0))
                assertEquals("SIGNED", it.getString(1))
                assertEquals("saved-signature", it.getString(2))
                assertEquals("saved-hash", it.getString(3))
                assertEquals("62820000", it.getString(4))
                assertEquals(62.82, it.getDouble(5), 0.001)
            }
            // 판 19 — 옛 러닝은 랩을 모른다: 빈 글자(코칭이 구간을 지어내지 않는다)
            sql.query("SELECT laps FROM walk_sessions WHERE id=17").use {
                assertTrue(it.moveToFirst())
                assertEquals("", it.getString(0))
            }
            // 판 20 — 옛 러닝은 출발 신발 · 판정 까닭을 모른다: 0 · 빈 글자(서버가 예전처럼 · 기록 상세는 까닭을 짓지 않는다)
            sql.query("SELECT sneakerServerId, verdictReason FROM walk_sessions WHERE id=17").use {
                assertTrue(it.moveToFirst())
                assertEquals(0L, it.getLong(0))
                assertEquals("", it.getString(1))
            }
            // 판 22 — 옛 러닝은 보상의 운을 모른다: null(결과 · 기록 상세가 운을 짓지 않는다)
            sql.query("SELECT rewardLuck FROM walk_sessions WHERE id=17").use {
                assertTrue(it.moveToFirst())
                assertTrue(it.isNull(0))
            }
            // 판 24 — 옛 러닝은 모두 프로 러닝이다(라이트 번개 글 없음). 프로 화면 · 올리기가 그대로 읽고, 라이트는 물려받지 않는다
            sql.query("SELECT edition, flashPostId FROM walk_sessions WHERE id=17").use {
                assertTrue(it.moveToFirst())
                assertEquals("PRO", it.getString(0))
                assertEquals(0L, it.getLong(1))
            }
            assertEquals(1, db.walkSessionDao().countFor("account:runner-a"))
            assertEquals(62.82, db.rewardDao().balanceNow(), 0.001)
            assertEquals("pending-purchase", db.energyPurchaseDao().pending().single().id)
            assertNull(db.runSettlementDao().find("account:runner-a", 1000))
            assertTrue(db.runSettlementDao().pendingEnergy().isEmpty())
        } finally { db.close(); context.deleteDatabase(name) }
    }

    @Test fun versionTwelvePendingRunKeepsItsDataWithoutInventingAnOwner() = runBlocking {
        val name = "migration-v12-owner-test.db"
        context.deleteDatabase(name)
        val path = context.getDatabasePath(name).apply { parentFile!!.mkdirs() }
        val fixture = InstrumentationRegistry.getInstrumentation().context.assets
            .open("schema-v12.sql").bufferedReader().use { it.readText() }
        SQLiteDatabase.openOrCreateDatabase(path, null).use { raw ->
            fixture.lineSequence().filter { it.isNotBlank() }.forEach(raw::execSQL)
            raw.execSQL("""INSERT INTO walk_sessions VALUES (
                17, 1000, 3601000, 9000, 3600, 6840.0, 360.0, 62.82,
                'retained-track', 1200, 1, 'WIND', 'crew-A', 'PENDING', 123, 2,
                'offline', '', '', '', '', 0, 0)""")
            raw.version = 12
        }
        val db = Room.databaseBuilder(context, AppDatabase::class.java, name)
            .addMigrations(*AppDatabase.MIGRATIONS).build()
        try {
            val row = db.walkSessionDao().pendingUploads(10, "legacy").single()
            assertEquals(17L, row.id)
            assertEquals("retained-track", row.track)
            assertEquals("PENDING", row.uploadState)
            assertEquals(2, row.uploadAttempts)
            assertEquals("offline", row.uploadError)
            assertEquals(62.82, row.pointsEarned, 0.001)
            assertTrue(db.walkSessionDao().pendingUploads(10, "account:A").isEmpty())
        } finally { db.close(); context.deleteDatabase(name) }
    }

    @Test fun recordingOwnerSurvivesReopeningAndQueuesDoNotMixAccounts() = runBlocking {
        val name = "recording-owner-test.db"
        context.deleteDatabase(name)
        fun open() = Room.databaseBuilder(context, AppDatabase::class.java, name)
            .addMigrations(*AppDatabase.MIGRATIONS).build()
        var db = open()
        try {
            listOf("legacy", "guest", "account:A", "account:B").forEachIndexed { index, owner ->
                db.walkSessionDao().insert(WalkSessionEntity(
                    id = index + 1L, startedAt = index + 1000L, endedAt = 10000,
                    steps = 100, durationSec = 300, distanceMeters = 76.0,
                    calories = 4.0, pointsEarned = 1.0, track = "retained-track",
                    recordingOwner = owner,
                ))
            }
            db.close(); db = open()
            // The oldest unknown/guest rows must not block or join either account's queue.
            assertEquals(listOf(3L), db.walkSessionDao().pendingUploads(1, "account:A").map { it.id })
            assertEquals(listOf(4L), db.walkSessionDao().pendingUploads(1, "account:B").map { it.id })
            assertEquals(listOf(1L), db.walkSessionDao().pendingUploads(10, "legacy").map { it.id })
            assertEquals(listOf(2L), db.walkSessionDao().pendingUploads(10, "guest").map { it.id })
            val dao = db.walkSessionDao()
            assertTrue(dao.hasArchivedRuns().first())
            assertEquals(listOf(1L), dao.archivedRuns(10).first().map { it.id })
            for ((owner, ownId) in listOf("guest" to 2L, "account:A" to 3L, "account:B" to 4L)) {
                assertEquals(listOf(ownId), dao.observeRecordRows(owner, 0, Long.MAX_VALUE, 10).first().map { it.id })
                assertEquals(1, dao.observeRunTotalsFor(owner).first().runs)
                assertEquals("retained-track", dao.trackOf(owner, ownId))
                assertNull(dao.trackOf(owner, 1))
                assertNull(dao.observeRecord(owner, 1).first())
                assertNull(dao.idForStart(owner, 1000))
                assertEquals(0, dao.deleteRecord(owner, 1))
            }
            assertNull(dao.trackOf("account:B", 3L))
            assertNull(dao.trackOf("legacy", 1L))
            assertTrue(dao.hasArchivedRuns().first())
        } finally { db.close(); context.deleteDatabase(name) }
    }

    @Test fun liteRunsStayOutOfProQueriesAndProRunsStayOutOfLite() = runBlocking {
        // 라이트 / 프로(2026-12-01) — 같은 표에 적어도 프로 질의(내 기록 · 홈 · 순위 · 코칭 · record_session 대기열)는 라이트 줄을 보지 않고,
        // 라이트 질의(lite_record_run 대기열 · 결과)는 프로 줄을 보지 않는다
        val name = "lite-pro-isolation-test.db"
        context.deleteDatabase(name)
        val db = Room.databaseBuilder(context, AppDatabase::class.java, name)
            .addMigrations(*AppDatabase.MIGRATIONS).build()
        try {
            fun run(id: Long, edition: String, crew: String = "") = WalkSessionEntity(
                id = id, startedAt = id + 1000L, endedAt = 10000, steps = 100, durationSec = 300,
                distanceMeters = 1000.0, calories = 4.0, pointsEarned = 0.0, track = "retained-track",
                recordingOwner = "account:A", edition = edition, crewId = crew,
            )
            val pro = db.walkSessionDao()
            pro.insert(run(1, "PRO", crew = "crew-1"))
            pro.insert(run(2, "LITE", crew = "crew-1"))
            assertEquals(listOf(1L), pro.pendingUploads(10, "account:A").map { it.id })
            assertEquals(1, pro.countFor("account:A"))
            assertEquals(1000.0, pro.observeRunTotalsFor("account:A").first().meters, 0.0)
            assertEquals(listOf(1L), pro.observeRecentFor("account:A", 10).first().map { it.id })
            assertEquals(1, pro.crewDistances(0).single().runs)
            assertNull(pro.observeRecord("account:A", 2).first())
            assertEquals(1, pro.observePendingUploadCountFor("account:A").first())
            assertNull(pro.idForStart("account:A", 1002L))
            assertEquals("a lite run is not deleted through the pro records", 0, pro.deleteRecord("account:A", 2))

            val lite = db.liteRunDao()
            assertEquals(listOf(2L), lite.pendingUploads("account:A", 10).map { it.id })
            assertEquals(2L, lite.observeRun("account:A", 1002L).first()?.id)
            assertNull(lite.observeRun("account:A", 1001L).first())
            assertEquals(listOf(2L), lite.observePending("account:A").first().map { it.id })
        } finally { db.close(); context.deleteDatabase(name) }
    }

    @Test fun archivedAndPendingRunsAreKeptFromDeletion() = runBlocking {
        // 미귀속 자료와 본인 업로드 대기 자료를 모두 보호한다.
        val name = "record-delete-owner-test.db"
        context.deleteDatabase(name)
        val db = Room.databaseBuilder(context, AppDatabase::class.java, name)
            .addMigrations(*AppDatabase.MIGRATIONS).build()
        try {
            val dao = db.walkSessionDao()
            fun pending(id: Long, owner: String) = WalkSessionEntity(
                id = id, startedAt = id + 1000L, endedAt = 10000, steps = 100, durationSec = 300,
                distanceMeters = 76.0, calories = 4.0, pointsEarned = 1.0, track = "retained-track",
                recordingOwner = owner,
            )
            dao.insert(pending(1, "legacy"))
            dao.insert(pending(2, "guest"))
            dao.insert(pending(3, "legacy"))
            assertEquals("the guest cannot delete an archived run", 0, dao.deleteRecord("guest", 1))
            assertEquals("the guest's own pending run is kept", 0, dao.deleteRecord("guest", 2))
            assertEquals("legacy run is kept while the current owner uploads it", 0, dao.deleteRecord("legacy", 3))
        } finally { db.close(); context.deleteDatabase(name) }
    }

    @Test fun versionSixUpgradePreservesRecordsBalanceAndInventory() {
        val name = "migration-v6-test.db"
        context.deleteDatabase(name)
        val path = context.getDatabasePath(name).apply { parentFile!!.mkdirs() }
        val fixture = InstrumentationRegistry.getInstrumentation().context.assets
            .open("schema-v6.sql").bufferedReader().use { it.readText() }
        SQLiteDatabase.openOrCreateDatabase(path, null).use { db ->
            fixture.lineSequence().filter { it.startsWith("CREATE TABLE") }.forEach(db::execSQL)
            db.execSQL("INSERT INTO daily_steps VALUES (20000, 12840, 8000, 12345)")
            db.execSQL("INSERT INTO rewards VALUES (41, 12345, 'EARN_WALK', 82.82, 'Retained reward')")
            db.execSQL("INSERT INTO walk_sessions VALUES (17, 1000, 3601000, 9000, 3600, 6840.0, 360.0, 62.82)")
            db.execSQL("INSERT INTO sneakers VALUES (9, 'WIND', 'RARE', 1, 7, 77, 1.15, 1.12, 95, 1, 12345)")
            db.version = 6
        }
        val db = Room.databaseBuilder(context, AppDatabase::class.java, name)
            .addMigrations(*AppDatabase.MIGRATIONS).build()
        try {
            val sql = db.openHelper.writableDatabase // Room validates the complete new schema.
            sql.query("SELECT steps FROM daily_steps WHERE epochDay=20000").use {
                assertTrue(it.moveToFirst()); assertEquals(12840, it.getInt(0))
            }
            sql.query("SELECT amount, description FROM rewards WHERE id=41").use {
                assertTrue(it.moveToFirst()); assertEquals(82.82, it.getDouble(0), 0.001)
                assertEquals("Retained reward", it.getString(1))
            }
            sql.query("SELECT steps, pointsEarned, uploadState, track, recordingOwner FROM walk_sessions WHERE id=17").use {
                assertTrue(it.moveToFirst()); assertEquals(9000, it.getInt(0))
                assertEquals(62.82, it.getDouble(1), 0.001)
                assertEquals("REJECTED", it.getString(2)); assertEquals("", it.getString(3))
                assertEquals("legacy", it.getString(4))
            }
            sql.query("SELECT level, mintNumber, luck, serverId FROM sneakers WHERE id=9").use {
                assertTrue(it.moveToFirst()); assertEquals(7, it.getInt(0)); assertEquals(77, it.getInt(1))
                assertEquals(1.15, it.getDouble(2), 0.001); assertEquals(0L, it.getLong(3))
            }
        } finally { db.close(); context.deleteDatabase(name) }
    }

    @Test fun unsupportedVersionLeavesOriginalDataIntact() {
        val name = "migration-unknown-test.db"
        context.deleteDatabase(name)
        val path = context.getDatabasePath(name).apply { parentFile!!.mkdirs() }
        SQLiteDatabase.openOrCreateDatabase(path, null).use { db ->
            db.execSQL("CREATE TABLE retained_record (value TEXT NOT NULL)")
            db.execSQL("INSERT INTO retained_record VALUES ('do not erase')")
            db.version = 99
        }
        val db = Room.databaseBuilder(context, AppDatabase::class.java, name)
            .addMigrations(*AppDatabase.MIGRATIONS).build()
        try {
            try { db.openHelper.writableDatabase; fail("Unsupported schema must not be reset") }
            catch (_: IllegalStateException) { /* expected: no destructive fallback */ }
        } finally { db.close() }
        SQLiteDatabase.openDatabase(path.path, null, SQLiteDatabase.OPEN_READONLY).use { raw ->
            assertEquals(99, raw.version)
            raw.rawQuery("SELECT value FROM retained_record", null).use {
                assertTrue(it.moveToFirst()); assertEquals("do not erase", it.getString(0))
            }
        }
        context.deleteDatabase(name)
    }
}
