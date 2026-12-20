// EndoApp (:app) — a companion to choose, with more to unlock. Kotlin port of the iOS `Avatar`
// (Sources/EndoApp/Domain/Avatar.swift): the same 24 companions, the same order, the same ladder.
//
// UNLOCKING IS DERIVED, NOT STORED: a companion is unlocked when [LoggingProgress] meets its
// requirement. Requirements use only figures that never go down through NOT logging — the total number
// of logged days and the LONGEST run — so a rest day, or a rough week, never takes a companion away
// again. (Deleting logged days can lower the total; [resolved] then falls back to the starter instead
// of showing a companion that is no longer unlocked.)
//
// The only thing persisted is the CHOICE (device-local preferences, see `WellbeingSettings`) — a
// display preference, not health data. It is not part of the export file, as on iOS.
//
// The pictures are the iOS illustrations (`res/drawable-nodpi/companion_<name>.png`, 528 × 528;
// vector masters in `design/companions/svg`).
package com.endoapp.app.domain

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import com.endoapp.app.R

/** What unlocks a companion. */
sealed interface AvatarRequirement {
    /** Available from the first launch. */
    data object Starter : AvatarRequirement

    /** A number of logged days in total. */
    data class TotalDays(val days: Int) : AvatarRequirement

    /** A longest run of consecutive logged days. */
    data class Streak(val days: Int) : AvatarRequirement
}

/**
 * A selectable companion. [raw] is the stored preference value and equals the iOS raw value. The enum
 * order is the unlock ladder, as the picker shows it.
 */
enum class Avatar(
    val raw: String,
    @StringRes val nameRes: Int,
    @DrawableRes val imageRes: Int,
    val requirement: AvatarRequirement,
) {
    SHEEP("sheep", R.string.companion_name_sheep, R.drawable.companion_sheep, AvatarRequirement.Starter),
    GOAT("goat", R.string.companion_name_goat, R.drawable.companion_goat, AvatarRequirement.TotalDays(3)),
    CHICK("chick", R.string.companion_name_chick, R.drawable.companion_chick, AvatarRequirement.TotalDays(5)),
    COW("cow", R.string.companion_name_cow, R.drawable.companion_cow, AvatarRequirement.TotalDays(7)),
    CHICKEN("chicken", R.string.companion_name_chicken, R.drawable.companion_chicken, AvatarRequirement.Streak(3)),
    HAMSTER("hamster", R.string.companion_name_hamster, R.drawable.companion_hamster, AvatarRequirement.TotalDays(10)),
    DUCK("duck", R.string.companion_name_duck, R.drawable.companion_duck, AvatarRequirement.TotalDays(14)),
    SQUIRREL("squirrel", R.string.companion_name_squirrel, R.drawable.companion_squirrel, AvatarRequirement.Streak(5)),
    RABBIT("rabbit", R.string.companion_name_rabbit, R.drawable.companion_rabbit, AvatarRequirement.Streak(7)),
    PIG("pig", R.string.companion_name_pig, R.drawable.companion_pig, AvatarRequirement.TotalDays(21)),
    CAT("cat", R.string.companion_name_cat, R.drawable.companion_cat, AvatarRequirement.TotalDays(30)),
    DOG("dog", R.string.companion_name_dog, R.drawable.companion_dog, AvatarRequirement.Streak(14)),
    DEER("deer", R.string.companion_name_deer, R.drawable.companion_deer, AvatarRequirement.TotalDays(38)),
    HORSE("horse", R.string.companion_name_horse, R.drawable.companion_horse, AvatarRequirement.TotalDays(45)),
    RED_PANDA("redPanda", R.string.companion_name_red_panda, R.drawable.companion_red_panda, AvatarRequirement.Streak(21)),
    DONKEY("donkey", R.string.companion_name_donkey, R.drawable.companion_donkey, AvatarRequirement.TotalDays(60)),
    OTTER("otter", R.string.companion_name_otter, R.drawable.companion_otter, AvatarRequirement.TotalDays(75)),
    ALPACA("alpaca", R.string.companion_name_alpaca, R.drawable.companion_alpaca, AvatarRequirement.Streak(30)),
    HEDGEHOG("hedgehog", R.string.companion_name_hedgehog, R.drawable.companion_hedgehog, AvatarRequirement.TotalDays(90)),
    CAPYBARA("capybara", R.string.companion_name_capybara, R.drawable.companion_capybara, AvatarRequirement.TotalDays(105)),
    FOX("fox", R.string.companion_name_fox, R.drawable.companion_fox, AvatarRequirement.TotalDays(120)),
    OWL("owl", R.string.companion_name_owl, R.drawable.companion_owl, AvatarRequirement.Streak(60)),
    KOALA("koala", R.string.companion_name_koala, R.drawable.companion_koala, AvatarRequirement.TotalDays(150)),
    UNICORN("unicorn", R.string.companion_name_unicorn, R.drawable.companion_unicorn, AvatarRequirement.TotalDays(180)),
    ;

    fun isUnlocked(progress: LoggingProgress): Boolean = when (val r = requirement) {
        AvatarRequirement.Starter -> true
        is AvatarRequirement.TotalDays -> progress.totalDays >= r.days
        is AvatarRequirement.Streak -> progress.longestStreak >= r.days
    }

    /** How far along the requirement is, as (reached, needed). `null` for the starter. */
    fun progressCount(progress: LoggingProgress): Pair<Int, Int>? = when (val r = requirement) {
        AvatarRequirement.Starter -> null
        is AvatarRequirement.TotalDays -> minOf(progress.totalDays, r.days) to r.days
        is AvatarRequirement.Streak -> minOf(progress.longestStreak, r.days) to r.days
    }

    companion object {
        /** The companion everyone starts with — and the fallback for a missing or locked choice. */
        val starter: Avatar = SHEEP

        fun fromRaw(raw: String?): Avatar? = entries.firstOrNull { it.raw == raw }

        /** Every companion the progress unlocks, in ladder order. */
        fun unlocked(progress: LoggingProgress): List<Avatar> = entries.filter { it.isUnlocked(progress) }

        /** The companion to SHOW for a stored choice: the choice when it decodes and is unlocked,
         *  otherwise the starter. Never returns a locked companion. */
        fun resolved(storedRaw: String?, progress: LoggingProgress): Avatar =
            fromRaw(storedRaw)?.takeIf { it.isUnlocked(progress) } ?: starter
    }
}
