package com.stepup.android.push

import com.stepup.android.domain.minusDaysKx
import com.stepup.ui.res.*
import kotlinx.datetime.number
import org.jetbrains.compose.resources.getString

/**
 * 새로 받은 보상 한 줄 — 홈의 한 줄과 알림이 같은 글을 쓴다(안드로이드 GoalReminderWorker · 공용 홈). 지난날 받은 것은 날을 붙인다
 * ("어제 러닝 상자를 받았어요"). 금액 · 연속 일수는 서버 값 그대로(RewardNews).
 */
suspend fun rewardNewsText(news: com.stepup.android.domain.RewardNews): String =
    news.items.map { item ->
        val body = when (item.kind) {
            com.stepup.android.domain.RecentRewardKind.RUN_BOX ->
                if (item.count > 1) getString(Res.string.dr_news_run_boxes, item.count) else getString(Res.string.dr_news_run_box)
            com.stepup.android.domain.RecentRewardKind.WEEK_BOX -> getString(Res.string.dr_news_week_box)
            com.stepup.android.domain.RecentRewardKind.STREAK_BOX -> getString(Res.string.dr_news_streak_box)
            com.stepup.android.domain.RecentRewardKind.LEVEL_BOX -> getString(Res.string.dr_news_level_box)
            com.stepup.android.domain.RecentRewardKind.GOAL -> {
                val amount = item.amount
                val ago = com.stepup.android.domain.DailyRewardsNews.daysAgo(item, news.today)
                when {
                    amount == null -> getString(Res.string.dr_news_goal_plain)
                    ago == 0L && (news.streak ?: 0) >= 2 -> getString(
                        Res.string.dr_news_goal_streak, com.stepup.android.domain.DailyRewardsBar.supText(amount), news.streak ?: 0,
                    )
                    else -> getString(Res.string.dr_news_goal, com.stepup.android.domain.DailyRewardsBar.supText(amount))
                }
            }
        }
        when (val ago = com.stepup.android.domain.DailyRewardsNews.daysAgo(item, news.today)) {
            0L -> body
            1L -> getString(Res.string.dr_news_yesterday, body)
            else -> {
                val day = item.day ?: news.today.minusDaysKx(ago)
                // DateTimeFormatter.ofPattern("M/d") 와 같다
                getString(Res.string.dr_news_on_day, "${day.month.number}/${day.day}", body)
            }
        }
    }.joinToString(" · ")
