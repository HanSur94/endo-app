// EndoApp (:app) — copy for the logged-days calendar, the daily affirmation and the companions.
// Kotlin port of the iOS `ProgressCopy`, `Affirmations`, `AffirmationCopy` and `AvatarCopy`; the
// English and German wording is the iOS wording (res/values*/strings.xml).
//
// WHAT THE AFFIRMATIONS ARE NOT (the medical-device line): not advice, not a promise, not a claim
// about health. Each line is something a person may say to themself. None tells the reader what to do,
// none says a symptom gets better, none names a condition. All of it is registered in
// [CopyAuditRegistry], so the claims scans read every line in English and in German.
package com.endoapp.app.content

import com.endoapp.app.R
import com.endoapp.app.domain.Avatar
import com.endoapp.app.domain.AvatarRequirement
import java.time.LocalDate

/** Copy for the Home week strip and the progress screen. */
object ProgressCopy : AuditableCopy {
    val WEEK_TITLE: String get() = str(R.string.progress_week_title)
    val SCREEN_TITLE: String get() = str(R.string.progress_screen_title)
    val OPEN_PROGRESS: String get() = str(R.string.progress_open)
    val CURRENT_STREAK: String get() = str(R.string.progress_current_streak)
    val LONGEST_STREAK: String get() = str(R.string.progress_longest_streak)
    val TOTAL_DAYS: String get() = str(R.string.progress_total_days)
    val CALENDAR_TITLE: String get() = str(R.string.progress_calendar_title)
    val LOGGED: String get() = str(R.string.progress_logged)
    val NOT_LOGGED: String get() = str(R.string.progress_not_logged)
    val TODAY: String get() = str(R.string.progress_today)
    val TODAY_OPEN: String get() = str(R.string.progress_today_open)
    val TODAY_DONE: String get() = str(R.string.progress_today_done)

    /** The no-pressure note under the figures. A run is a mirror, not a duty. */
    val GENTLE_NOTE: String get() = str(R.string.progress_gentle_note)
    val AVATAR_TITLE: String get() = str(R.string.progress_avatar_title)
    val CHOOSE_AVATAR: String get() = str(R.string.progress_choose_avatar)
    val NEW_AVATAR: String get() = str(R.string.progress_new_avatar)
    val PREVIOUS_MONTH: String get() = str(R.string.progress_previous_month)
    val NEXT_MONTH: String get() = str(R.string.progress_next_month)

    /** "3 days in a row" / "1 day in a row". */
    fun streakLine(days: Int): String =
        if (days == 1) str(R.string.progress_streak_line_one) else str(R.string.progress_streak_line_many, days)

    /** "12 days logged" / "1 day logged". */
    fun totalLine(days: Int): String =
        if (days == 1) str(R.string.progress_total_line_one) else str(R.string.progress_total_line_many, days)

    /** What a screen reader says for a day dot: "logged" / "not logged", led by "today" on today. */
    fun dayState(logged: Boolean, isToday: Boolean): String {
        val state = if (logged) LOGGED else NOT_LOGGED
        return if (isToday) "$TODAY, $state" else state
    }

    override val auditableStrings: List<String> get() = listOf(
        WEEK_TITLE, SCREEN_TITLE, OPEN_PROGRESS, CURRENT_STREAK, LONGEST_STREAK, TOTAL_DAYS, CALENDAR_TITLE,
        LOGGED, NOT_LOGGED, TODAY, TODAY_OPEN, TODAY_DONE, GENTLE_NOTE, AVATAR_TITLE, CHOOSE_AVATAR, NEW_AVATAR,
        PREVIOUS_MONTH, NEXT_MONTH, streakLine(1), streakLine(7), totalLine(1), totalLine(30),
    )
}

/**
 * The curated affirmations, one shown per day on Home.
 *
 * SELECTION: by calendar day — the same line all day, a different one tomorrow, no stored state. The
 * index is the iOS index (`Calendar.ordinality(of: .day, in: .era)` = epoch day + 719 163), so both
 * apps show the same line on the same day. "Show a different one" steps through the list for the
 * current view only.
 */
object Affirmations : AuditableCopy {
    private val ids: List<Int> = listOf(
        R.string.affirmation_01, R.string.affirmation_02, R.string.affirmation_03, R.string.affirmation_04,
        R.string.affirmation_05, R.string.affirmation_06, R.string.affirmation_07, R.string.affirmation_08,
        R.string.affirmation_09, R.string.affirmation_10, R.string.affirmation_11, R.string.affirmation_12,
        R.string.affirmation_13, R.string.affirmation_14, R.string.affirmation_15, R.string.affirmation_16,
        R.string.affirmation_17, R.string.affirmation_18, R.string.affirmation_19, R.string.affirmation_20,
        R.string.affirmation_21, R.string.affirmation_22, R.string.affirmation_23, R.string.affirmation_24,
        R.string.affirmation_25, R.string.affirmation_26, R.string.affirmation_27, R.string.affirmation_28,
        R.string.affirmation_29, R.string.affirmation_30, R.string.affirmation_31, R.string.affirmation_32,
    )

    /** How many lines there are. */
    val count: Int get() = ids.size

    /** The lines, in list order, in the app language. */
    val all: List<String> get() = ids.map { str(it) }

    /** The position in [all] for [date], stepped on by [offset]. Total over any date and offset. */
    fun index(date: LocalDate, offset: Int = 0): Int {
        val dayNumber = date.toEpochDay() + IOS_DAY_ORDINAL_OF_EPOCH
        return Math.floorMod(dayNumber + offset, count.toLong()).toInt()
    }

    /** The line for [date], optionally stepped on by [offset] ("Show a different one"). */
    fun line(date: LocalDate, offset: Int = 0): String = str(ids[index(date, offset)])

    /** The iOS day ordinal of 1970-01-01 (its `ordinality(of: .day, in: .era)`). */
    private const val IOS_DAY_ORDINAL_OF_EPOCH: Long = 719_163

    override val auditableStrings: List<String> get() = all
}

/** The affirmation card's copy. */
object AffirmationCopy : AuditableCopy {
    val EYEBROW: String get() = str(R.string.affirmation_eyebrow)
    val SHOW_ANOTHER: String get() = str(R.string.affirmation_show_another)
    val SETTINGS_TOGGLE: String get() = str(R.string.affirmation_settings_toggle)
    val SETTINGS_FOOTER: String get() = str(R.string.affirmation_settings_footer)

    override val auditableStrings: List<String> get() = listOf(EYEBROW, SHOW_ANOTHER, SETTINGS_TOGGLE, SETTINGS_FOOTER)
}

/** Companion copy. */
object AvatarCopy : AuditableCopy {
    val PICKER_TITLE: String get() = str(R.string.companion_picker_title)
    val STARTER: String get() = str(R.string.companion_starter)
    val SELECTED: String get() = str(R.string.companion_selected)
    val LOCKED: String get() = str(R.string.companion_locked)
    val INTRO: String get() = str(R.string.companion_intro)

    /** "3 of 7" toward a locked companion. */
    fun progress(reached: Int, needed: Int): String = str(R.string.companion_progress, reached, needed)

    /** The companion's name in the app language. */
    fun name(avatar: Avatar): String = str(avatar.nameRes)

    /** The requirement in words, e.g. "7 logged days" / "7 days in a row". */
    fun requirementText(avatar: Avatar): String = when (val r = avatar.requirement) {
        AvatarRequirement.Starter -> STARTER
        is AvatarRequirement.TotalDays -> str(R.string.companion_requirement_total, r.days)
        is AvatarRequirement.Streak -> str(R.string.companion_requirement_streak, r.days)
    }

    // The names are plain animal names and are scanned in the resource files (StringResourcesTest); as
    // on iOS the rendered-catalog scan reads the sentences, not the names.
    override val auditableStrings: List<String> get() =
        listOf(PICKER_TITLE, STARTER, SELECTED, LOCKED, INTRO, progress(3, 7)) + Avatar.entries.map(::requirementText)
}
