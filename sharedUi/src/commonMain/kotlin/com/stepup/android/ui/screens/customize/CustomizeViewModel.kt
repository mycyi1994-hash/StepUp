package com.stepup.android.ui.screens.customize

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.repo.AvatarRepository
import com.stepup.android.data.repo.RewardRepository
import com.stepup.android.data.repo.SneakerRepository
import com.stepup.android.domain.AvatarArtCatalog
import com.stepup.android.domain.AvatarGender
import com.stepup.android.domain.AvatarLook
import com.stepup.android.domain.AvatarPose
import com.stepup.android.domain.Outfit
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.experience.ExperienceEvents
import com.stepup.android.ui.experience.FeedbackCue
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.CancellationException

/**
 * 꾸미기 · 러너 마켓이 함께 쓰는 상태.
 *
 * 입히는 일은 모두 이미 있는 길을 탄다. 신발은 [SneakerRepository.equip]
 * (보관함의 장착과 같은 함수), 의상은 [AvatarRepository.equipOutfit]. 여기서
 * 새로 사고파는 일은 없다.
 */
class CustomizeViewModel(
    private val avatars: AvatarRepository,
    private val sneakers: SneakerRepository,
    rewards: RewardRepository,
) : ViewModel() {

    val look: StateFlow<AvatarLook?> = avatars.look
        .map<AvatarLook, AvatarLook?> { it }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    val balance: StateFlow<Double?> = rewards.balance
        .map<Double, Double?> { it }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    /** 가진 신발 — 착용 중인 것이 맨 앞, 그다음 등급 높은 순 */
    val shoes: StateFlow<List<Sneaker>?> = sneakers.inventory
        .map<List<Sneaker>, List<Sneaker>?> { list ->
            list.sortedWith(
                compareByDescending<Sneaker> { it.equipped }
                    .thenByDescending { it.rarity.ordinal }
                    .thenByDescending { it.level },
            )
        }
        // 아직 못 읽었으면 null — "신발이 없어요"를 잠깐이라도 보이지 않는다
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    val demoMode: StateFlow<Boolean> = avatars.demoMode
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    /** 한 번 보여 주고 사라지는 말 */
    val message = MutableStateFlow<org.jetbrains.compose.resources.StringResource?>(null)

    fun ownedOutfits(): List<Outfit> = avatars.owned()

    fun isOwned(outfit: Outfit): Boolean = avatars.isOwned(outfit)

    fun setGender(gender: AvatarGender) {
        saveLook { avatars.setGender(gender) }
    }

    fun equipOutfit(outfit: Outfit) {
        saveLook {
            message.value = if (avatars.equipOutfit(outfit)) {
                ExperienceEvents.emit(FeedbackCue.Equip)
                when {
                    !avatars.isOwned(outfit) -> Res.string.customize_trial_on
                    // 입었지만 그 옷을 입은 캐릭터 그림은 없다 — "장착 완료"라고만 하지 않는다
                    !AvatarArtCatalog.resolve(avatars.look.first(), AvatarPose.IDLE).outfitShown ->
                        Res.string.customize_equipped_art_pending
                    else -> Res.string.customize_equipped
                }
            } else {
                Res.string.customize_not_owned
            }
        }
    }

    fun equipShoe(id: Long) {
        saveLook {
            val shoe = shoes.value?.firstOrNull { it.id == id }
            if (shoe == null) {
                message.value = Res.string.customize_not_owned
                return@saveLook
            }
            // 달리는 중에는 신발을 바꾸지 않는다(서버는 올릴 때 신은 신발을 닳게 한다)
            if (com.stepup.android.data.repo.shoeChangeBlockedByRun()) {
                message.value = Res.string.run_equip_blocked
                return@saveLook
            }
            when (sneakers.equipOnServer(id)) {
                com.stepup.android.data.repo.EconomyOutcome.Ok -> Unit
                com.stepup.android.data.repo.EconomyOutcome.SignInRequired -> {
                    message.value = Res.string.toast_sign_in_required
                    return@saveLook
                }
                com.stepup.android.data.repo.EconomyOutcome.Offline -> {
                    message.value = Res.string.toast_offline
                    return@saveLook
                }
                else -> {
                    message.value = Res.string.feed_save_failed
                    return@saveLook
                }
            }
            val shown = AvatarArtCatalog.resolve(avatars.look.first(), AvatarPose.IDLE).shoeShown
            ExperienceEvents.emit(FeedbackCue.Equip)
            message.value = if (shown) Res.string.customize_equipped else Res.string.customize_equipped_art_pending
        }
    }

    private fun saveLook(action: suspend () -> Unit) {
        viewModelScope.launch {
            try {
                action()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                message.value = Res.string.feed_save_failed
            }
        }
    }

    fun say(id: org.jetbrains.compose.resources.StringResource) {
        message.value = id
    }

    fun consumeMessage() {
        message.value = null
    }

    companion object {
        val Factory = viewModelFactory {
            initializer {
                CustomizeViewModel(
                    AppServices.avatarRepository,
                    AppServices.sneakerRepository,
                    AppServices.rewardRepository,
                )
            }
        }
    }
}
