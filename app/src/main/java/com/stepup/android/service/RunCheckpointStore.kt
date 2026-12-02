package com.stepup.android.service

import android.util.AtomicFile
import com.stepup.android.domain.TrackPoint
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** A settling checkpoint must be reconciled with durable receipts, never replayed as a new run. */
enum class RunCheckpointPhase { RECORDING, SETTLING }

data class RunCheckpoint(
    val state: WalkSessionState,
    val goalKm: Double,
    val savedAt: Long,
    val phase: RunCheckpointPhase = RunCheckpointPhase.RECORDING,
) {
    init {
        require(state.isActive && state.startedAt > 0 && state.recordingOwner.isNotBlank())
        require(phase == RunCheckpointPhase.SETTLING || state.saveStatus == RunSaveStatus.IDLE)
        require(state.steps >= 0 && state.elapsedSec >= 0 && state.partySize >= 1)
        require(savedAt >= state.startedAt && goalKm.isFinite() && goalKm > 0)
        require(state.gpsKm.isFinite() && state.gpsKm >= 0)
        require(state.topSpeedKmh.isFinite() && state.topSpeedKmh >= 0)
        require(state.validSegments >= 0 && state.flaggedSegments >= 0)
        require(state.track.size <= 1_000_000 && state.laps.size <= 1_000_000)
        require(state.track.all { it.lat.isFinite() && it.lat in -90.0..90.0 &&
            it.lng.isFinite() && it.lng in -180.0..180.0 && it.at >= state.startedAt })
        require(state.laps.all { it.index > 0 && it.km.isFinite() && it.km >= 0 &&
            it.splitSec in 0..state.elapsedSec })
    }

    /** Downtime is neither exercise time nor distance. Recovery needs an explicit resume. */
    fun pausedForRecovery(): WalkSessionState {
        check(phase == RunCheckpointPhase.RECORDING) { "Settlement needs receipt reconciliation" }
        return state.copy(isPaused = true, gpsFix = false, gpsLost = false)
    }
}

/**
 * One application-owned instance per file. AtomicFile retains the previous committed
 * checkpoint on interrupted writes. Read errors propagate; damaged data is never
 * silently treated as 'no run' or overwritten by an automatic reset.
 * Service integration is gated on idempotent settlement/recovery, not enabled here.
 */
class RunCheckpointStore(file: File) {
    private val storage = AtomicFile(file)
    private val mutex = Mutex()

    suspend fun read(): RunCheckpoint? = withContext(Dispatchers.IO) {
        mutex.withLock { readLocked() }
    }

    suspend fun save(checkpoint: RunCheckpoint) = withContext(Dispatchers.IO) {
        mutex.withLock {
            val existing = readLocked()
            require(existing == null || (existing.state.startedAt == checkpoint.state.startedAt &&
                existing.state.recordingOwner == checkpoint.state.recordingOwner)) {
                "An unresolved run cannot be replaced by another run or account"
            }
            require(existing == null || checkpoint.savedAt >= existing.savedAt) { "Stale checkpoint" }
            require(existing == null || (checkpoint.state.steps >= existing.state.steps &&
                checkpoint.state.elapsedSec >= existing.state.elapsedSec &&
                checkpoint.state.track.size >= existing.state.track.size)) { "Progress cannot move backwards" }
            require(existing?.phase != RunCheckpointPhase.SETTLING ||
                checkpoint.phase == RunCheckpointPhase.SETTLING) { "Cannot undo settlement boundary" }
            val output = storage.startWrite()
            try {
                val data = DataOutputStream(output)
                data.writeInt(VERSION)
                data.writeUTF(checkpoint.phase.name)
                data.writeLong(checkpoint.savedAt)
                data.writeDouble(checkpoint.goalKm)
                with(checkpoint.state) {
                    data.writeLong(startedAt)
                    data.writeUTF(recordingOwner)
                    data.writeBoolean(isPaused)
                    data.writeInt(partySize)
                    data.writeInt(steps)
                    data.writeLong(elapsedSec)
                    data.writeDouble(gpsKm)
                    data.writeDouble(topSpeedKmh)
                    data.writeInt(validSegments)
                    data.writeInt(flaggedSegments)
                    data.writeInt(track.size)
                    track.forEach { data.writeDouble(it.lat); data.writeDouble(it.lng); data.writeLong(it.at) }
                    data.writeInt(laps.size)
                    laps.forEach { data.writeInt(it.index); data.writeDouble(it.km); data.writeLong(it.splitSec) }
                    // 판 2: 가짜 위치 표시도 남긴다 — 빠지면 앱을 죽였다 살려 무효 표시를 지울 수 있다.
                    // 파티런의 크루도 남긴다 — 되살아난 앱에는 로비 상태가 없다.
                    data.writeBoolean(mockLocation)
                    data.writeUTF(partyCrewId)
                    // 판 3: 이 러닝을 연 모임(크루 달리기 · 번개)도 남긴다 — 되살린 크루 달리기가 자유 러닝으로 보이지 않게
                    data.writeUTF(group.name)
                    data.writeUTF(groupCrewId)
                    data.writeUTF(groupName.take(StartGroup.NAME_MAX))
                    // 판 4: 테스트 도구의 걸음 흉내 표시 — 빠지면 앱을 죽였다 되살린 러닝의 흉내 걸음이 그대로 올라간다
                    data.writeBoolean(simulated)
                    // 판 5: 출발 때 신은 신발(서버 번호) — 되살린 러닝도 그 신발로 올린다(서버 0089)
                    data.writeLong(startSneakerId)
                    // 판 6: 러닝을 적은 판(라이트 / 프로)과 라이트 번개 글 — 되살린 라이트 러닝이 프로로 저장 · 정산되지 않게(2026-12-01)
                    data.writeUTF(edition.name)
                    data.writeLong(flashPostId)
                }
                data.flush()
                storage.finishWrite(output)
            } catch (error: Throwable) {
                storage.failWrite(output)
                throw error
            }
        }
    }

    /**
     * 읽을 수 없는 저장본을 지우지 않고 옆 이름으로 옮긴다(사람이 볼 수 있게 남긴다). 새 러닝의 저장을
     * 막지 않게 하려는 것이다. 읽히는 저장본은 건드리지 않는다. 옮겼으면 true.
     */
    suspend fun setAsideUnreadable(): Boolean = withContext(Dispatchers.IO) {
        mutex.withLock {
            val readable = runCatching { readLocked() }.isSuccess
            if (readable) return@withLock false
            val stamp = System.currentTimeMillis()
            // 옮기지 못했으면 치운 것이 아니다 — 그대로 두면 새 러닝의 저장이 모두 이 파일에 막힌다
            listOf(storage.baseFile, File(storage.baseFile.path + ".bak")).filter { it.exists() }
                .all { it.renameTo(File(it.path + ".unreadable-$stamp")) }
        }
    }

    /** Call only after the same run's durable completion/discard has been acknowledged. */
    suspend fun clear(startedAt: Long, recordingOwner: String): Boolean = withContext(Dispatchers.IO) {
        mutex.withLock {
            val current = readLocked() ?: return@withLock false
            if (current.state.startedAt != startedAt || current.state.recordingOwner != recordingOwner) {
                return@withLock false
            }
            storage.delete()
            if (storage.baseFile.exists() || File(storage.baseFile.path + ".bak").exists()) {
                throw IOException("Checkpoint could not be cleared")
            }
            true
        }
    }

    private fun readLocked(): RunCheckpoint? {
        if (!storage.baseFile.exists() && !File(storage.baseFile.path + ".bak").exists()) return null
        return DataInputStream(storage.openRead()).use { input ->
            val version = input.readInt()
            if (version !in 1..VERSION) throw IOException("Unsupported run checkpoint version")
            val phase = RunCheckpointPhase.valueOf(input.readUTF())
            val savedAt = input.readLong()
            val goal = input.readDouble()
            val read = WalkSessionState(
                isActive = true,
                startedAt = input.readLong(), recordingOwner = input.readUTF(),
                isPaused = input.readBoolean(), partySize = input.readInt(),
                steps = input.readInt(), elapsedSec = input.readLong(),
                gpsKm = input.readDouble(), topSpeedKmh = input.readDouble(),
                validSegments = input.readInt(), flaggedSegments = input.readInt(),
                track = List(input.count()) { TrackPoint(input.readDouble(), input.readDouble(), input.readLong()) },
                laps = List(input.count()) { RunLap(input.readInt(), input.readDouble(), input.readLong()) },
                // 판 1 에는 이 값이 없었다 — 그때 저장된 러닝은 가짜 위치를 본 적이 없다고 친다
                mockLocation = version >= 2 && input.readBoolean(),
                partyCrewId = if (version >= 2) input.readUTF() else "",
            )
            val state = if (version >= 3) {
                // 모임 이름은 한 번만 읽는다 — 찾는 식 안에서 읽으면 견줘 보는 모임마다 다음 칸을 읽어
                // 크루 · 번개 러닝의 저장본을 읽지 못했다(되살리기 실패)
                val groupKey = input.readUTF()
                read.copy(
                    group = RunGroup.entries.firstOrNull { it.name == groupKey }
                        ?: throw IOException("Unknown run group"),
                    groupCrewId = input.readUTF(),
                    groupName = input.readUTF(),
                )
            } else {
                // 판 1 · 2 에는 모임이 없었다 — 크루가 적힌 여럿 러닝은 크루 달리기, 크루 없는 여럿 러닝은 번개로 본다.
                // 혼자 출발한 크루 달리기는 그때 적은 것이 없어 알 수 없다(혼자 러닝으로 둔다)
                read.copy(
                    group = when {
                        read.partyCrewId.isNotBlank() -> RunGroup.CREW
                        read.partySize > 1 -> RunGroup.FLASH
                        else -> RunGroup.NONE
                    },
                    groupCrewId = read.partyCrewId,
                )
            }
            // 판 3 까지는 흉내 표시가 없었다 — 그때 저장된 러닝은 흉내 걸음을 쓴 적이 없다고 친다
            val simulatedRead = if (version >= 4) state.copy(simulated = input.readBoolean()) else state
            // 판 4 까지는 출발 신발이 없었다 — 0(모름)이면 되살린 뒤 지금 신은 신발을 다시 읽는다
            val withShoe = if (version >= 5) simulatedRead.copy(startSneakerId = input.readLong().coerceAtLeast(0)) else simulatedRead
            // 판 5 까지는 라이트가 없었다 — 그때 저장된 러닝은 모두 프로다. 모르는 판 이름은 읽지 못한 저장본으로 본다(프로로 짓지 않는다)
            val restored = if (version >= 6) {
                val editionKey = input.readUTF()
                withShoe.copy(
                    edition = com.stepup.android.domain.RunEdition.entries.firstOrNull { it.name == editionKey }
                        ?: throw IOException("Unknown run edition"),
                    flashPostId = input.readLong().coerceAtLeast(0),
                )
            } else {
                withShoe
            }
            if (input.read() != -1) throw IOException("Unexpected checkpoint trailing data")
            RunCheckpoint(restored, goal, savedAt, phase)
        }
    }

    private fun DataInputStream.count(): Int = readInt().also {
        if (it !in 0..1_000_000) throw IOException("Invalid checkpoint collection length")
    }

    private companion object { const val VERSION = 6 }
}
