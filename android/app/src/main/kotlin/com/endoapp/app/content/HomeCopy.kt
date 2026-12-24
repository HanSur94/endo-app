// Copy for Home. The wording is the iOS wording, except two English lines the claims scan stops
// here (it reads every "take" and "start" as an instruction): iOS says "Take a moment for today" and
// "Tap “Log today” to start.".
package com.endoapp.app.content

import com.endoapp.app.R
import com.endoapp.app.domain.Greeting
import com.endoapp.app.domain.HomeDaySummary
import com.endoapp.app.terminology.BleedingTerm

object HomeCopy : AuditableCopy {
    fun greeting(greeting: Greeting): String = when (greeting) {
        Greeting.MORNING -> str(R.string.home_greeting_morning)
        Greeting.AFTERNOON -> str(R.string.home_greeting_afternoon)
        Greeting.EVENING -> str(R.string.home_greeting_evening)
        Greeting.NIGHT -> str(R.string.home_greeting_night)
    }

    val CYCLE_CHIP: String get() = str(R.string.home_cycle_chip)

    /** Shown in place of an estimated window that would be too wide to be of any help. */
    val CYCLE_WINDOW_WITHHELD: String get() = str(R.string.home_cycle_window_withheld)
    val CHECK_IN_TITLE: String get() = str(R.string.home_check_in_title)
    val CHECK_IN_BODY: String get() = str(R.string.home_check_in_body)
    val OPEN_EDITOR: String get() = str(R.string.home_open_editor)
    val TEASER_CHIP: String get() = str(R.string.home_teaser_chip)
    val TEASER_TITLE: String get() = str(R.string.home_teaser_title)
    val TEASER_BODY: String get() = str(R.string.home_teaser_body)
    val HISTORY: String get() = str(R.string.home_history)
    val HISTORY_EMPTY: String get() = str(R.string.home_history_empty)
    val SHOW_EARLIER: String get() = str(R.string.home_history_show_earlier)
    val EDIT: String get() = str(R.string.home_history_edit)
    val NOTE_ONLY: String get() = str(R.string.home_history_note_only)
    val LOAD_FAILED: String get() = str(R.string.home_history_load_failed)

    /** "1 symptom" / "3 symptoms". */
    fun symptoms(count: Int): String = plural(R.plurals.home_history_symptoms, count)

    /** "1 feeling" / "3 feelings". */
    fun feelings(count: Int): String = plural(R.plurals.home_history_feelings, count)

    /** One neutral line for a logged day: "2 symptoms · bleeding: light · 1 feeling". */
    fun summaryLine(summary: HomeDaySummary, term: BleedingTerm): String {
        val parts = buildList {
            if (summary.symptomCount > 0) add(symptoms(summary.symptomCount))
            summary.flow?.let { flow ->
                val label = TerminologyCopy.midSentence(TrackingCopy.flowIntensityLabels.getValue(flow))
                add("${TerminologyCopy.noun(term)}: $label")
            }
            if (summary.feelingCount > 0) add(feelings(summary.feelingCount))
        }
        return if (parts.isEmpty()) NOTE_ONLY else parts.joinToString(" · ")
    }

    override val auditableStrings: List<String>
        get() = Greeting.entries.map(::greeting) + listOf(
            CYCLE_CHIP, CYCLE_WINDOW_WITHHELD, CHECK_IN_TITLE, CHECK_IN_BODY, OPEN_EDITOR, TEASER_CHIP, TEASER_TITLE,
            TEASER_BODY, HISTORY, HISTORY_EMPTY, SHOW_EARLIER, EDIT, NOTE_ONLY, LOAD_FAILED,
            symptoms(1), symptoms(3), feelings(1), feelings(3),
        )
}
