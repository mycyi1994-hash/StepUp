package com.stepup.android.domain

/**
 * 커뮤니티 도메인 — 게시판 글, 크루, 랭킹.
 *
 * 게시판은 앱 사용자 전체가 쓰는 열린 공간(crewId 비어 있음)이고,
 * 크루 게시판은 가입한 크루에만 보이는 작은 커뮤니티다.
 */

// ─────────────────────────────────────────────────────────────
// 게시글
// ─────────────────────────────────────────────────────────────

enum class PostCategory(val id: String) {
    /** 번개러닝 — 지금 같이 뛸 사람 모집. 가까운 순으로 정렬한다. */
    FLASH("FLASH"),

    /** 자유 게시판 */
    FREE("FREE"),

    /** 꿀팁 · 정보 공유 */
    TIP("TIP");

    companion object {
        fun of(id: String): PostCategory = entries.firstOrNull { it.id == id } ?: FREE
    }
}

data class Post(
    val id: Long,
    val category: PostCategory,
    /** 빈 문자열이면 전체 게시판 */
    val crewId: String,
    val author: String,
    /** 쓴 사람의 계정 id — 차단할 때 쓴다 */
    val authorId: String = "",
    val title: String,
    val body: String,
    val createdAt: Long,
    val likes: Int,
    val liked: Boolean,
    val commentCount: Int,
    /** 내가 쓴 글 */
    val mine: Boolean,
    /** 공개 장소 이름 — 번개는 모임 장소, 동네 이야기는 글에 붙인 장소([storyPlace]) */
    val place: String,
    // ── 번개러닝 전용 ──
    /** 함께 달릴 거리(km) */
    val distanceKm: Double,
    val meetAt: Long,
    val capacity: Int,
    val joinedCount: Int,
    val joined: Boolean,
    /** 공개 장소의 좌표(번개 모임 장소 · 동네 이야기 장소). 모르면 null */
    val lat: Double? = null,
    val lng: Double? = null,
    /** 공개 장소의 주소(동네 이야기). 모르면 빈 문자열 */
    val placeAddress: String = "",
    /** 글에 붙인 러닝(동네 이야기, 0046) — 거리 · 시간 · 코스 그림. 없으면 null */
    val run: StoryRun? = null,
    /** 원격 뛰기 번개(0076) — 같은 시각에 각자의 자리에서. 모임 장소 · 좌표가 없다 */
    val remote: Boolean = false,
) {
    val isFlash: Boolean get() = category == PostCategory.FLASH

    /** [here] 에서 모임 장소까지(km). 내 위치나 모임 장소를 모르면 null. */
    fun awayKmFrom(here: GeoPoint?): Double? {
        val lat = lat ?: return null
        val lng = lng ?: return null
        here ?: return null
        return haversineMeters(here, GeoPoint(lat, lng)) / 1000.0
    }
    val isFull: Boolean get() = capacity > 0 && joinedCount >= capacity
    val isClosed: Boolean get() = isFlash && meetAt > 0L && meetAt < com.stepup.android.domain.epochMillis()

    /**
     * 번개 대기실에 아직 들어갈 수 있나 — 참가한 사람(쓴 사람)은 모이는 시각이 지나도 [LOBBY_GRACE_MS] 동안 대기실로 간다
     * (모임 시각에 막 모여 출발하는데 버튼이 꺼지던 것). 참가하지 않은 사람에게는 [isClosed] 그대로 마감이다.
     */
    fun lobbyOpen(now: Long = com.stepup.android.domain.epochMillis()): Boolean =
        isFlash && (joined || mine) && (meetAt <= 0L || now < meetAt + LOBBY_GRACE_MS)

    companion object {
        /** 모이는 시각 뒤에도 참가자의 대기실을 열어 두는 시간 — 60분 */
        const val LOBBY_GRACE_MS: Long = 60 * 60 * 1000L
    }
}

/** 번개러닝에 참가한 사람 한 명 */
data class FlashMember(
    val userId: String,
    val name: String,
    val isHost: Boolean,
    val isMe: Boolean,
)

// ─────────────────────────────────────────────────────────────
// 댓글
// ─────────────────────────────────────────────────────────────

data class Comment(
    val id: Long,
    val postId: Long,
    /** 0이면 최상위 댓글, 그 외에는 부모 댓글 id */
    val parentId: Long,
    val author: String,
    /** 쓴 사람의 계정 id — 차단할 때 쓴다 */
    val authorId: String = "",
    val body: String,
    val createdAt: Long,
    val mine: Boolean,
) {
    val isReply: Boolean get() = parentId != 0L
}

/** 댓글 하나와 거기 달린 답글들 */
data class CommentThread(
    val comment: Comment,
    val replies: List<Comment>,
) {
    val size: Int get() = 1 + replies.size
}

/** 평평한 댓글 목록을 부모–답글 묶음으로 정리한다. 고아 답글은 최상위로 올린다. */
fun List<Comment>.toThreads(): List<CommentThread> {
    val byParent = filter { it.isReply }.groupBy { it.parentId }
    val ids = mapTo(mutableSetOf()) { it.id }
    val roots = filter { !it.isReply || it.parentId !in ids }
    return roots.map { root ->
        CommentThread(
            comment = root,
            replies = byParent[root.id].orEmpty().sortedBy { it.createdAt },
        )
    }
}

// ─────────────────────────────────────────────────────────────
// 랭킹
// ─────────────────────────────────────────────────────────────

/**
 * 개인 랭킹 부문.
 *
 * 걸음 수 하나로 줄을 세우면 "많이 걷기"만 남는다. 러닝은 빠르기·지구력·꾸준함이
 * 서로 다른 능력이라, 잘하는 축이 다른 사람이 각자 오를 자리를 갖도록 셋으로 나눴다.
 */
enum class RankBoard {
    /** 쾌속 — 세션 최고 속도(km/h) */
    TOP_SPEED,

    /** 지구력 — 러닝에 쓴 누적 시간 */
    LONGEST_TIME,

    /** 적립 — 누적 SUP */
    TOTAL_SUP,
}

/**
 * 순위를 매길 기간.
 *
 * 전체기간만 있으면 순위표는 일찍 시작한 사람의 명단이 된다. 어제 가입한
 * 사람이 아무리 달려도 3년 치 누적을 따라잡을 수 없고, 따라잡을 수 없는
 * 순위표는 두 번 보지 않는다. 오늘·이번 주·이번 달은 누구에게나 0부터다.
 */
enum class RankPeriod {
    /** 최근 24시간 */
    DAY,

    /** 최근 7일 */
    WEEK,

    /** 최근 30일 */
    MONTH,

    /** 처음부터 지금까지 */
    ALL;

    /**
     * 이 기간이 시작되는 시각(epoch ms). 전체기간은 0 — 시간의 시작이다.
     *
     * "이번 주"를 월요일 0시로 끊지 않고 최근 7일로 잡았다. 월요일 0시로
     * 끊으면 일요일 밤에 올린 기록이 몇 시간 만에 사라지고, 사용자는
     * 기록이 지워졌다고 생각한다.
     */
    fun sinceMillis(now: Long = epochMillis()): Long = when (this) {
        DAY -> now - DAY_MS
        WEEK -> now - 7 * DAY_MS
        MONTH -> now - 30 * DAY_MS
        ALL -> 0L
    }

    private companion object {
        const val DAY_MS = 24L * 60 * 60 * 1000
    }
}

data class RankEntry(
    val rank: Int,
    val name: String,
    val monogram: String,
    /** 역대 최고 속도(km/h) */
    val topSpeedKmh: Double,
    /** 러닝에 쓴 누적 시간(초) */
    val activeSec: Long,
    val sup: Double,
    val isMe: Boolean,
)

// ─────────────────────────────────────────────────────────────
// 크루 랭킹
// ─────────────────────────────────────────────────────────────

/**
 * 크루 순위 한 줄.
 *
 * 개인 순위가 "나 vs 남"이고 종족 순위가 "우리 편 vs 저쪽"이라면, 이건
 * "우리 모임 vs 저 모임"이다. 세는 것은 **크루 러닝으로 달린 거리**뿐이다 —
 * 크루원이 혼자 달린 거리까지 얹으면 사람 많은 크루가 자동으로 1등이 되고,
 * 그러면 크루 러닝을 여는 이유가 사라진다.
 *
 * @param km 크루 러닝으로 달린 거리의 합
 * @param runs 그 거리를 만든 크루 러닝 횟수
 * @param joined 내가 가입한 크루인지
 */
data class CrewRank(
    val rank: Int,
    val crewId: String,
    val name: String,
    val monogram: String,
    val km: Double,
    val runs: Int,
    val joined: Boolean,
)
