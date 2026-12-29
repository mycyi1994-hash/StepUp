package com.stepup.android.domain

/** One explicit consent bound to the account that gave it on this installation. */
internal object PartyLocationConsent {
    fun appliesTo(currentOwner: String, consentOwner: String?): Boolean =
        RecordingOwner.userId(currentOwner) != null && currentOwner == consentOwner
}
