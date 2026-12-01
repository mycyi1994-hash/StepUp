package com.stepup.android.data.local

import androidx.room.Database
import androidx.room.RoomDatabase
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase

@Database(
    entities = [
        DailyStepsEntity::class,
        WalkSessionEntity::class,
        RewardEntity::class,
        SneakerEntity::class,
        BoostEntity::class,
        EnergyPurchase::class,
        RunSettlement::class,
        ClaimedEventEntity::class,
        CrewMembershipEntity::class,
        CrewEntity::class,
        PostEntity::class,
        CommentEntity::class,
        CourseEntity::class,
        NotificationEntity::class,
        NewsItemEntity::class,
    ],
    version = 24,
    exportSchema = true,
)
abstract class AppDatabase : RoomDatabase() {
    abstract fun stepDao(): StepDao
    abstract fun walkSessionDao(): WalkSessionDao
    abstract fun rewardDao(): RewardDao
    abstract fun sneakerDao(): SneakerDao
    abstract fun boostDao(): BoostDao
    abstract fun energyPurchaseDao(): EnergyPurchaseDao
    abstract fun runSettlementDao(): RunSettlementDao
    abstract fun claimedEventDao(): ClaimedEventDao
    abstract fun crewDao(): CrewDao
    abstract fun crewInfoDao(): CrewInfoDao
    abstract fun postDao(): PostDao
    abstract fun commentDao(): CommentDao
    abstract fun courseDao(): CourseDao
    abstract fun notificationDao(): NotificationDao

    abstract fun newsDao(): NewsDao

    /** 라이트 러닝(2026-12-01) — 같은 walk_sessions 표의 edition = 'LITE' 줄만 읽고 쓴다 */
    abstract fun liteRunDao(): LiteRunDao

    companion object {
        /**
         * 러닝 세션에 GPS 경로와 정산 시점 값을 더한다.
         *
         * 여기서부터는 스키마가 바뀌어도 기록을 버리지 않는다. 지금까지는
         * 데모 데이터뿐이라 새로 만들어도 그만이었지만, 이 열에 담기는 경로는
         * 곧 SUP 청구의 근거가 된다 — 사용자의 러닝 기록을 개발 편의로
         * 지우는 일은 여기서 끝낸다.
         *
         * 기존 행은 경로를 알 수 없으므로 빈 값으로 남는다. 청구 대상이
         * 아니었던 세션이니 그것이 사실에 맞다.
         */
        val MIGRATION_6_7 = object : Migration(6, 7) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN track TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN boostBps INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN partySize INTEGER NOT NULL DEFAULT 1")
            }
        }

        /**
         * 세션에 서버 업로드 상태를 더한다.
         *
         * 기존 행은 PENDING 이 아니라 REJECTED 로 둔다. 그 세션들에는 GPS
         * 경로가 없어서(마이그레이션 6→7 참고) 서버가 판정할 수 없다. PENDING
         * 으로 두면 업로드 일꾼이 영원히 거절당할 요청을 계속 보낸다.
         */
        val MIGRATION_7_8 = object : Migration(7, 8) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL(
                    "ALTER TABLE walk_sessions ADD COLUMN uploadState TEXT NOT NULL DEFAULT 'PENDING'",
                )
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN uploadAttemptedAt INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN uploadAttempts INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN uploadError TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN verdict TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN claimSignature TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN claimSessionHash TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN claimAmount TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN claimDay INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN claimDeadline INTEGER NOT NULL DEFAULT 0")
                db.execSQL(
                    """
                    UPDATE walk_sessions
                       SET uploadState = 'REJECTED',
                           uploadError = '경로가 기록되기 전의 세션입니다'
                     WHERE track = ''
                    """.trimIndent(),
                )
            }
        }

        /**
         * 세션에 정산 시점 종족을 더한다.
         *
         * 기존 행은 빈 값으로 남는다. 그 세션들이 어느 신발로 달린 것인지는
         * 이제 알 수 없고, 모르는 것을 아무 종족에나 얹으면 종족 순위가
         * 지어낸 숫자가 된다.
         */
        val MIGRATION_8_9 = object : Migration(8, 9) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN faction TEXT NOT NULL DEFAULT ''")
            }
        }

        /**
         * 세션에 크루 러닝의 크루 id 를 더한다.
         *
         * 기존 행은 빈 값으로 남는다. 파티런이었는지는 partySize 로 알 수 있지만
         * **어느 크루였는지**는 남아 있지 않다. 모르는 것을 아무 크루에나 얹으면
         * 크루 순위가 지어낸 숫자가 되므로, 크루 순위는 이 열이 생긴 뒤의
         * 러닝부터 센다.
         */
        val MIGRATION_9_10 = object : Migration(9, 10) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN crewId TEXT NOT NULL DEFAULT ''")
            }
        }

        /**
         * 스니커즈에 거래소 번호를, 그리고 소식을 담아 둘 표를 더한다.
         *
         * 기존 신발은 0 으로 남는다 — 아직 거래소가 모르는 신발이라는 뜻이고,
         * 팔려고 내놓는 순간 번호가 붙는다. 갖고 있던 신발이 사라지지 않게
         * 표를 새로 만들지 않고 열만 더한다.
         */
        val MIGRATION_10_11 = object : Migration(10, 11) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE sneakers ADD COLUMN serverId INTEGER NOT NULL DEFAULT 0")
                db.execSQL(
                    """
                    CREATE TABLE IF NOT EXISTS `news_items` (
                        `url` TEXT NOT NULL,
                        `title` TEXT NOT NULL,
                        `source` TEXT NOT NULL,
                        `summary` TEXT NOT NULL,
                        `kind` TEXT NOT NULL,
                        `publishedAt` INTEGER NOT NULL,
                        PRIMARY KEY(`url`)
                    )
                    """.trimIndent()
                )
            }
        }

        val MIGRATION_11_12 = object : Migration(11, 12) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("CREATE TABLE IF NOT EXISTS energy_purchases (id TEXT NOT NULL PRIMARY KEY, createdAt INTEGER NOT NULL, amount REAL NOT NULL, delivered INTEGER NOT NULL)")
            }
        }

        val MIGRATION_12_13 = object : Migration(12, 13) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN recordingOwner TEXT NOT NULL DEFAULT 'legacy'")
            }
        }

        val MIGRATION_13_14 = object : Migration(13, 14) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("CREATE TABLE IF NOT EXISTS run_settlements (recordingOwner TEXT NOT NULL, startedAt INTEGER NOT NULL, energyDay INTEGER NOT NULL, rewardedSteps INTEGER NOT NULL, points REAL NOT NULL, energyUsed REAL NOT NULL, energyApplied INTEGER NOT NULL, PRIMARY KEY(recordingOwner, startedAt))")
            }
        }

        val MIGRATION_14_15 = object : Migration(14, 15) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN mockLocation INTEGER NOT NULL DEFAULT 0")
            }
        }

        /** 서버 신발의 값(효율 · 착화감 · 내구도 …)을 받을 칸 */
        val MIGRATION_15_16 = object : Migration(15, 16) {
            override fun migrate(db: SupportSQLiteDatabase) {
                listOf(
                    "origin TEXT NOT NULL DEFAULT ''",
                    "efficiencyBps INTEGER NOT NULL DEFAULT 0",
                    "comfortBps INTEGER NOT NULL DEFAULT 0",
                    "durabilityPts REAL NOT NULL DEFAULT 100",
                    "maxLevel INTEGER NOT NULL DEFAULT 0",
                    "status TEXT NOT NULL DEFAULT 'OWNED'",
                    "chainState TEXT NOT NULL DEFAULT 'APP'",
                    "canWithdraw INTEGER NOT NULL DEFAULT 0",
                    "serverUpgradeCost REAL NOT NULL DEFAULT 0",
                    "repairCostPerPoint REAL NOT NULL DEFAULT 0",
                    "genesisNo INTEGER NOT NULL DEFAULT 0",
                ).forEach { db.execSQL("ALTER TABLE sneakers ADD COLUMN $it") }
            }
        }

        /** 새 신발 도감(0045) 번호와 체인 토큰 번호 */
        val MIGRATION_16_17 = object : Migration(16, 17) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE sneakers ADD COLUMN modelId INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE sneakers ADD COLUMN tokenId INTEGER NOT NULL DEFAULT 0")
            }
        }

        /**
         * 신발마다 다른 최대 내구도(1 = 10m)와 레벨업 스탯 포인트(서버 0059). 받기 전에는 0 — 화면은 예전처럼
         * 남은 비율(durabilityPts, 100 기준)을 쓰고, 다음 동기화에서 서버 값으로 채워진다.
         */
        val MIGRATION_17_18 = object : Migration(17, 18) {
            override fun migrate(db: SupportSQLiteDatabase) {
                listOf(
                    "durabilityNow INTEGER NOT NULL DEFAULT 0",
                    "durabilityMax INTEGER NOT NULL DEFAULT 0",
                    "durabilityBase INTEGER NOT NULL DEFAULT 0",
                    "efficiencyBaseBps INTEGER NOT NULL DEFAULT 0",
                    "comfortBaseBps INTEGER NOT NULL DEFAULT 0",
                    "pointsTotal INTEGER NOT NULL DEFAULT 0",
                    "pointsFree INTEGER NOT NULL DEFAULT 0",
                    "pointsEfficiency INTEGER NOT NULL DEFAULT 0",
                    "pointsComfort INTEGER NOT NULL DEFAULT 0",
                    "pointsDurability INTEGER NOT NULL DEFAULT 0",
                    "pointsRespec INTEGER NOT NULL DEFAULT 0",
                    "repairCostPerUnit REAL NOT NULL DEFAULT 0",
                ).forEach { db.execSQL("ALTER TABLE sneakers ADD COLUMN $it") }
            }
        }

        /**
         * AI 코칭(2026-10-16)의 1km 구간 — 러닝의 랩을 기록에 남긴다. 그 전의 기록은 랩을 모르므로 빈 글자로 둔다
         * (구간을 지어내지 않는다 — 코칭 화면이 "구간 정보 없음"으로 보인다).
         */
        val MIGRATION_18_19 = object : Migration(18, 19) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN laps TEXT NOT NULL DEFAULT ''")
            }
        }

        /**
         * 출발 때 신은 신발(서버 번호)과 서버가 적은 판정 까닭(서버 0089). 그 전의 러닝은 모르므로 0 · 빈 글자 —
         * 서버는 신발 번호가 없으면 예전처럼 올릴 때 신은 신발을 쓰고, 기록 상세는 까닭을 지어내지 않는다.
         */
        val MIGRATION_19_20 = object : Migration(19, 20) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN sneakerServerId INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN verdictReason TEXT NOT NULL DEFAULT ''")
            }
        }

        /**
         * 신발을 팔 수 있게 되는 거리(2026-11-17) — 무료 뽑기 신발은 그 신발로 잠금 거리를 달려야 판다. 예전 줄은 0 ·
         * 0 으로 두고 다음 동기화가 서버 값으로 채운다(그 전에는 까닭을 숫자 없이 말한다).
         */
        val MIGRATION_20_21 = object : Migration(20, 21) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE sneakers ADD COLUMN kmRun REAL NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE sneakers ADD COLUMN lockKm REAL NOT NULL DEFAULT 0")
            }
        }

        /**
         * 러닝 보상의 운(경제 4판, 서버 0116 reward_luck). 그 전의 러닝은 모르므로 비운다(null) — 결과 · 기록 상세가 운을 짓지 않는다.
         */
        val MIGRATION_21_22 = object : Migration(21, 22) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN rewardLuck REAL")
            }
        }

        /**
         * 강화 경험치 통(2026-11-19, 서버 0118 my_shoe_xp). 예전 줄은 비운다(null) — 다음 동기화가 서버 값으로 채우고, 그 전에는
         * 경험치 줄을 보이지 않는다(퍼센트를 짓지 않는다). 만렙 신발은 통 크기가 계속 null 이다.
         */
        val MIGRATION_22_23 = object : Migration(22, 23) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE sneakers ADD COLUMN forgeXp INTEGER")
                db.execSQL("ALTER TABLE sneakers ADD COLUMN forgeNeed INTEGER")
            }
        }

        /**
         * 라이트 / 프로(2026-12-01) — 러닝을 적은 판과 라이트 번개 글 번호. 예전 줄은 모두 프로 러닝이었으므로 'PRO' · 0 이다 —
         * 프로 화면 · 올리기가 예전 기록을 그대로 읽고, 라이트는 아무것도 물려받지 않는다(두 판의 기록은 섞이지 않는다).
         */
        val MIGRATION_23_24 = object : Migration(23, 24) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN edition TEXT NOT NULL DEFAULT 'PRO'")
                db.execSQL("ALTER TABLE walk_sessions ADD COLUMN flashPostId INTEGER NOT NULL DEFAULT 0")
            }
        }

        val MIGRATIONS = arrayOf(
            MIGRATION_6_7, MIGRATION_7_8, MIGRATION_8_9, MIGRATION_9_10, MIGRATION_10_11, MIGRATION_11_12,
            MIGRATION_12_13, MIGRATION_13_14, MIGRATION_14_15, MIGRATION_15_16, MIGRATION_16_17, MIGRATION_17_18,
            MIGRATION_18_19, MIGRATION_19_20, MIGRATION_20_21, MIGRATION_21_22, MIGRATION_22_23, MIGRATION_23_24,
        )
    }
}
